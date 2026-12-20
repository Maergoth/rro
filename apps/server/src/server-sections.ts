import {createHash} from "node:crypto";
import {hostFloorTables} from "./floor-visits.js";
import {planSections} from "./section-planner.js";
import {barSections, counterId} from "./dining-tables.js";
import {ApiError,type Database,type FurnitureDefinition,type Snapshot} from "./types.js";

export const npcServerId=(slot:string)=>"npc/"+slot;
type Worker={id:string,name:string,npc:boolean,slot:string,sectionIndex:number};
type Table={tableObjectId:string,seats:number};
type Room={x:number,y:number,width:number,height:number,name:string};
type Fixture=Omit<Room,"name">&{id:string,definitionId:string,rotation:number};

// Slot order is stable even as staff pick up turns and substitute for each other.
function roster(db:Database,shift:string,slots:Snapshot["dutySlots"],role="server"){
  const players=new Map(db.prepare(`SELECT p.character_id,c.name FROM shift_presences p JOIN characters c ON c.id=p.character_id
    WHERE p.service_shift_id=? AND p.role_id=? AND p.kind='employee' AND p.left_at IS NULL
    AND NOT EXISTS(SELECT 1 FROM training_tables t WHERE t.character_id=p.character_id)`).all(shift,role)
    .map(r=>[String(r.character_id),String(r.name)]));
  const servers:Worker[]=[];
  for(const slot of slots){
    const npc=slot.npc as {name:string,roleId:string}|null;
    const id=npc?npcServerId(String(slot.id)):String(slot.occupantCharacterId);
    const name=npc?(npc.roleId===role?npc.name:null):players.get(id);
    if(name)servers.push({id,name,npc:!!npc,slot:String(slot.id),sectionIndex:servers.length});
  }
  return servers;
}

export function serverSections(db:Database,shift:string,slots:Snapshot["dutySlots"],layout:Snapshot["layout"],tables:Table[]){
  const servers=roster(db,shift,slots);
  const workers=new Map(servers.map(s=>[s.slot,s]));
  const stored=db.prepare("SELECT revision,assignments_json FROM shift_sections WHERE shift_id=?").get(shift);
  const saved=stored?.assignments_json?JSON.parse(String(stored.assignments_json)) as
    {slots:string[],assignments:[string,string][]}:null;
  // Keep a manager's choices through a replacement in the same slot. With
  // different staffing levels, rebalance rather than stranding a section.
  const manual=!!saved && saved.slots.length===servers.length && saved.slots.every(id=>workers.has(id));
  const assignments=new Map(manual?saved.assignments:[]);
  const rooms=(layout.rooms??[]) as Room[];
  const objects=new Map((layout.objects as Fixture[]).map(o=>[o.id,o]));
  // Always measure the permanent floor, not the temporary positions of a
  // joined party or the order in which tables happen to fill.
  const grid=tables.map(t=>{
    const o=objects.get(counterId(t.tableObjectId))!;
    const turn=o.rotation%180!==0;
    const x=o.x+(turn?o.height:o.width)/2,y=o.y+(turn?o.width:o.height)/2;
    const room=rooms.find(r=>x>=r.x && x<r.x+r.width && y>=r.y && y<r.y+r.height)?.name??"";
    return {tableObjectId:t.tableObjectId,seats:t.seats,x,y,room,counter:barSections.has(o.definitionId)};
  });
  const dining=grid.filter(t=>!t.counter);
  if(dining.some(t=>!assignments.has(t.tableObjectId))){
    for(const [id,slot] of planSections(dining,[...workers.keys()]))if(!assignments.has(id))assignments.set(id,slot);
  }
  const byTable=new Map(dining.map(t=>[t.tableObjectId,workers.get(assignments.get(t.tableObjectId)??"")]));
  if(dining.length<grid.length){
    const staff=roster(db,shift,slots,"bartender");
    const wells=[...objects.values()].filter(o=>o.definitionId==="bar-well");
    staff.forEach((worker,i)=>worker.sectionIndex=servers.length+i);
    for(const table of grid)if(table.counter){
      const distance=(o:Fixture)=>Math.hypot(table.x-o.x-o.width*.5,table.y-o.y-o.height*.5);
      const nearest=wells.reduce((best,o,i)=>distance(o)<distance(wells[best]!)?i:best,0);
      byTable.set(table.tableObjectId,staff[nearest%staff.length]);
    }
  }
  return {servers,byTable,manual,revision:stored?.revision??0,grid};
}

export type Sections=ReturnType<typeof serverSections>;
export function tableSection(plan:Sections,id:string){
  const worker=plan.byTable.get(id);
  return {serverId:worker?.id??null,serverName:worker?.name??null,sectionIndex:worker?.sectionIndex??-1};
}

// Only the workstation needs the editing version and the printable floor.
export function sectionBoard(db:Database,state:Snapshot,defs:ReadonlyMap<string,FurnitureDefinition>,canEdit:boolean){
  const shiftId=String(state.shift.id),floor=hostFloorTables(state,defs);
  const plan=serverSections(db,shiftId,state.dutySlots,state.layout,floor);
  // A bartender's fixed section is shown on the host map. The manager
  // assigns only the dining room in the server rotation editor.
  const tables=floor.filter((_,i)=>!plan.grid[i]!.counter).map(({tableObjectId,label,seats})=>({tableObjectId,label,seats,...tableSection(plan,tableObjectId)}));
  const servers=plan.servers.map(({id,name,npc,sectionIndex})=>{
    const assigned=tables.filter(t=>t.serverId===id);
    return {id,name,npc,sectionIndex,seats:assigned.reduce((n,t)=>n+t.seats,0),tableCount:assigned.length};
  });
  const {width,height,walls,objects}=state.layout;
  const layout={width,height,walls,objects:(objects as Fixture[]).map(({id,definitionId,x,y,width,height,rotation})=>
    ({id,definitionId,x,y,width,height,rotation}))};
  const grid=plan.grid.sort((a,b)=>a.tableObjectId.localeCompare(b.tableObjectId));
  const version=createHash("sha256").update(JSON.stringify([shiftId,plan.revision,plan.servers,grid])).digest("hex");
  return {board:{shiftId,version,manual:plan.manual,canEdit,servers,tables,layout},plan};
}

export function saveSections(db:Database,current:ReturnType<typeof sectionBoard>,input:Record<string,unknown>){
  const {plan,board}=current;
  if(!board.canEdit)throw new ApiError(403,"Only the owner or a manager can assign tables.");
  if(input.shiftId!==board.shiftId || input.version!==board.version)
    throw new ApiError(409,"The floor or team changed. Refresh the sections.");
  let json=null;
  if(input.action==="assignSections"){
    const slots=new Map(plan.servers.map(s=>[s.id,s.slot]));
    const remaining=new Set(board.tables.map(t=>t.tableObjectId));
    if(!slots.size || !remaining.size || !Array.isArray(input.assignments) || input.assignments.length!==remaining.size)
      throw new ApiError(400,"Assign every table to a server on duty.");
    const assignments=input.assignments.map(entry=>{
      const slot=slots.get(entry?.serverId);
      if(!slot || !remaining.delete(entry?.tableObjectId))throw new ApiError(400,"Check the table and server assignments.");
      return [entry.tableObjectId,slot];
    });
    json=JSON.stringify({slots:[...slots.values()],assignments});
  }
  db.prepare(`INSERT INTO shift_sections(shift_id,revision,assignments_json) VALUES(?,1,?)
    ON CONFLICT(shift_id) DO UPDATE SET revision=revision+1,assignments_json=excluded.assignments_json`)
    .run(board.shiftId,json);
}

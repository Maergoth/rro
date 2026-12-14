import {substitutes,type Assistant} from "./staff.js";
import {ApiError,type Database} from "./types.js";
import {recipeItem,type Board} from "./menu-board.js";

type Seat={id:string,roleId:string,slotIndex:number,staffing:string};
type Assignment={id:string;activityId:string;tableObjectId:string|null;until:number};
export type Worker=Assistant & {slot:string;roleId:string;homeRoleId:string};
type Candidate={id:string;party_id:string|null;activity_id:string;updated_at:number;due_at:number;priority:number;context_json:string;phase_index?:number};

// The same worker can juggle heat and prep, but cannot simultaneously
// complete an entire backlog of fresh tickets on consecutive ticks.
export function workTime(ms:number,level:number){
  return Math.round(ms*(1.48-.1*level));
}
export function coworkerQuality(level:number,modifier:number,pressure:number,late:number,missed:boolean,roll=Math.random()){
  return Math.max(5,Math.min(92,55+level*5+Math.floor(roll*15)+modifier-pressure-late-(missed?30:0)));
}

type Details=Record<string,unknown>;
// Seconds for one skilled NPC. Frozen menu substitutions travel with the
// order. A latte and iced tea use different equipment even at the same bar.
const bar:Record<string,number>={
  soda:20,lime:38,orange:65,berry:65,sunset:130,
  coffee:35,espresso:48,latte:95,mocha:105,"hot-cocoa":65,"black-tea":115,"mint-tea":115,
  "vanilla-shake":75,"chocolate-shake":75,"berry-shake":80,"banana-shake":85,
  "rum-cola":45,"peach-bellini":60,
};
const cold:Record<string,number>={
  garden:95,wedge:70,caprese:90,"shrimp-cocktail":65,"leek-soup":55,gazpacho:45,
  cake:42,sundae:70,"banana-split":95,"vanilla-scoop":35,"lemon-sorbet":35,
  waffle:125,churros:125,"bread-pudding":75,
};

// Only first-person dining runs on this clock. The station remains available
// to a human player until the NPC actually finishes. A partial handoff only
// needs the remaining pours/assembly. The burner already has a physical clock.
export function visitWorkMs(activity:string,c:Details,phase=0,walkCells=12):number|undefined{
  if(c.practice || c.guestChallenge)return;
  const board=c.board as Board|undefined;
  const double=Number(c.quantity)===2;
  switch(activity){
    case "host-busser-arrival-dialogue":return 22_000;
    case "server-contextual-greeting":return phase?9_000:20_000;
    case "server-seat-order":return phase?8_000:double?28_000:18_000;
    case "server-beverage-discovery":{
      const drink=recipeItem(c.drinkId,board);
      const seconds=bar[drink?.id??""]??bar[drink?.base??""]??20;
      const steps=drink?.mix?.length||1;
      return Math.round(seconds*1000*Math.max(1,steps-phase)/steps)+(c.deliverGlass?0:12_000);
    }
    case "cook-knife-prep":return 18_000+9_000*Math.max(1,(Array.isArray(c.prepNeeds)?c.prepNeeds.length:1)-phase);
    case "chef-plate-inspection":{
      if(c.extra){
        const item=recipeItem(c.extra,board);
        return 1000*(cold[item?.id??""]??cold[item?.base??""]??60);
      }
      return c.tomato?8_000:Math.round((double?16_000:11_000)*Math.max(1,3-phase)/3);
    }
    case "server-delivery-seat-match":
      // Add time for loading, walking from the correct counter and setting
      // each place. No second load if a human left a ready tray to carry.
      return (phase || c.drinkCarried?0:c.drinkOnly?3_000:6_000)
        +Math.min(20_000,Math.max(3_000,400*walkCells))+(double?7_000:4_000)+(c.includeDrink?3_000:0);
    case "server-two-bite-check":return 14_000;
    case "server-dessert-check-read":return 20_000;
    case "server-split-payment":return Number(c.partySize)>4?45_000:30_000;
    case "host-busser-reset-sequence":return 38_000;
  }
}

export function visitWindow(activity:string,c:Details,normal:number){
  const ms=visitWorkMs(activity,c);
  // Leave one pickup window even for an inexperienced substitute. Existing
  // recipe deadlines still supersede this ordinary service window.
  return ms===undefined?normal:Math.max(normal,workTime(ms,1)+25_000);
}

export class Coworkers{
  private crews=new Map<string,Map<string,Assistant>>();
  private assignments=new Map<string,Map<string,Assignment>>();
  constructor(private db:Database){}
  close(shift:string){
    this.crews.delete(shift);
    this.assignments.delete(shift);
  }
  roster(shift:string,house:string,slots:Seat[]){
    if(!this.crews.has(shift)){
      const venue=this.db.prepare("SELECT id,is_npc,concept,build_width,build_height FROM restaurants WHERE id=?").get(house);
      this.crews.set(shift,substitutes(venue as Parameters<typeof substitutes>[0],slots));
      this.assignments.set(shift,new Map());
    }
    const roster=this.crews.get(shift)!;
    const workers:Worker[]=[];
    const cover=new Map(this.db.prepare("SELECT id,cover_role FROM duty_slots WHERE service_shift_id=? AND cover_role IS NOT NULL")
      .all(shift).map(r=>[String(r.id),String(r.cover_role)]));
    for(const seat of slots){
      if(seat.staffing!=="npc"){this.assignments.get(shift)!.delete(seat.id);continue;}
      const person=roster.get(seat.roleId+"/"+seat.slotIndex);
      const roleId=cover.get(seat.id)??seat.roleId;
      if(person)workers.push({...person,roleId,homeRoleId:seat.roleId,slot:seat.id,
        level:Math.max(1,person.level-(roleId===seat.roleId?0:1))});
    }
    return workers;
  }
  floor(shift:string,house:string){
    const slots=this.db.prepare("SELECT id,role_id roleId,slot_index slotIndex,staffing FROM duty_slots WHERE service_shift_id=?")
      .all(shift) as Seat[];
    const cooking=new Set(this.db.prepare(`SELECT json_extract(context_json,'$.npcSlot') AS slot FROM service_tasks
      WHERE service_shift_id=? AND state='claimed' AND json_extract(context_json,'$.npcPan')=1`).all(shift).map(r=>r.slot));
    return this.roster(shift,house,slots).filter(p=>p.homeRoleId!=="owner" && p.homeRoleId!=="manager")
      .map(p=>({...p,busy:cooking.has(p.slot)}));
  }
  assign(shift:string,house:string,slot:string,roleId:string){
    const person=this.floor(shift,house).find(p=>p.slot===slot);
    if(!person)throw new ApiError(409,"Choose an NPC on this shift.");
    if(!["server","chef","cook","host-busser","dishwasher"].includes(roleId))throw new ApiError(400,"Choose a floor job.");
    if(person.busy)throw new ApiError(409,"They have food on the grill.");
    if(person.roleId===roleId)throw new ApiError(409,"They are already covering that role.");
    this.db.prepare("UPDATE duty_slots SET cover_role=? WHERE service_shift_id=? AND id=? AND staffing='npc'")
      .run(roleId===person.homeRoleId?null:roleId,shift,slot);
    this.assignments.get(shift)?.delete(slot);
    return {slot,roleId,name:person.name};
  }
  display(shift:string,person:Worker){
    const job=this.assignments.get(shift)?.get(person.slot);
    return {name:person.name,level:person.level,roleId:person.roleId,activityId:job?.activityId??null,tableObjectId:job?.tableObjectId??null};
  }
  // A suggested job is soft. A player can take it up to the tick of completion.
  // Higher skill notices impending deadlines and pickups earlier.
  plan<T extends Candidate>(shift:string,person:Worker,available:T[],now:number,base:(t:T)=>number){
    const team=this.assignments.get(shift)!;
    const current=team.get(person.slot);
    const held=available.find(t=>t.id===current?.id);
    if(current && held && held.updated_at<=now && current.until>=held.updated_at){
      if(now<current.until)return;
      team.delete(person.slot);
      return held;
    }
    team.delete(person.slot);
    const candidates=available.filter(t=>![...team.values()].some(a=>a.id===t.id));
    const urgency=(t:T)=>t.priority+Math.min(50,Math.max(0,(5*person.level-(t.due_at-now)/1000)*2))
      +(t.activity_id==="server-delivery-seat-match"?person.level*5:0);
    const pick=candidates.sort((a,b)=>urgency(b)-urgency(a)||a.due_at-b.due_at)[0];
    if(!pick)return;
    const context=JSON.parse(pick.context_json);
    // Never advertise an unseen reorder through the location of a helper.
    const table=pick.party_id && context.reorderStage!=="call"
      ? this.db.prepare(`SELECT pt.object_id,v.party_id AS visit FROM party_tables pt
          LEFT JOIN dining_visits v ON v.party_id=pt.party_id WHERE pt.party_id=?`).get(pick.party_id):null;
    let walkCells:number|undefined;
    if(table?.visit && pick.activity_id==="server-delivery-seat-match"){
      const distance=this.db.prepare(`SELECT abs(COALESCE(s.x,t.grid_x)-o.grid_x)+abs(COALESCE(s.y,t.grid_y)-o.grid_y) AS cells
        FROM object_instances t JOIN object_instances o ON t.restaurant_id=o.restaurant_id
        LEFT JOIN active_table_slides s ON s.object_id=t.id
        WHERE t.id=? AND o.definition_id=? ORDER BY cells LIMIT 1`)
        .get(table.object_id!,context.drinkOnly?"service-station":"pass");
      if(distance)walkCells=Number(distance.cells);
    }
    const visitMs=table?.visit?visitWorkMs(pick.activity_id,context,pick.phase_index,walkCells):undefined;
    team.set(person.slot,{id:pick.id,activityId:pick.activity_id,tableObjectId:table?String(table.object_id):null,
      // The first input interval has already passed before the worker can
      // act. Count it once, even when the last simulation tick ran late.
      until:Math.max(now-1000,pick.updated_at)+workTime(visitMs??base(pick),person.level)});
  }
}

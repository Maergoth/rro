import {newId} from "./database.js";
import type {VenueFormat} from "./npc-venues.js";
import type {Database} from "./types.js";

// Build real boundaries on the same grid as movement, sight lines and construction.
// Only called inside the initial furnish or the stock, unoccupied hall refit.
function roomPlan(format:VenueFormat){
  const {width:w,height:h,split:s,scale,cuisine}=format;
  const grand=scale==="flagship",compact=scale==="district";
  const walls:{x:number,y:number,edge:string,finish:string,opening:string}[]=[];
  const floors:{surface:string,x:number,end:number,y:number,bottom:number}[]=[];
  function run(edge:"east"|"south",fixed:number,start:number,end:number,finish:string,door=-10,length=2,type="door"){
    for(let n=start;n<end;n++)walls.push({x:edge==="east"?fixed:n,y:edge==="east"?n:fixed,
      edge,finish,opening:n>=door && n<door+length?type:"solid"});
  }
  function floor(surface:string,x:number,end:number,y:number,bottom:number){
    floors.push({surface,x,end,y,bottom});
  }
  // The public washroom opens only onto the dining side. The rear row holds
  // cubicles and basins, the front row is a continuous circulation aisle.
  const span=grand?12:compact?6:8;
  run("east",s+span-1,0,4,"subway-tile");
  run("south",3,s+4,s+span,"subway-tile");
  floor("quarry-tile",s+4,s+span,0,4);
  for(let x=s+(grand?4:2);x<s+span;x+=2)run("east",x-1,1,2,"subway-tile");

  // A screened dining room with a wide guest entry and a second way out for servers.
  const end=grand?13:12;
  const rear=grand?29:compact?19:["supper","garden"].includes(cuisine)?24:29;
  run("south",rear-1,0,end,"oak-panel",4,4,"arch");
  run("east",end-1,rear,h,"oak-panel",rear+4,3,"arch");
  floor("walnut-plank",0,end,rear,h);

  // Desk and manager console share a quiet office off the back corridor.
  run("south",h-7,w-9,w,"painted-plaster",w-6);
  run("east",w-10,h-6,h,"painted-plaster");
  floor("oak-plank",w-9,w,h-6,h);
  // Dirty returns enter by their own crossover. A side exit takes clean
  // racks back to the line without doubling through the dining room.
  run("south",12,s,s+10,"subway-tile");
  run("east",s+9,13,23,"subway-tile",15,2,"service-door");
  run("south",22,s,s+10,"subway-tile",s+7,2,"service-door");
  floor("quarry-tile",s,s+10,13,23);
  run("south",h-5,s,s+7,"subway-tile",s+4);
  if(!compact)run("east",s+6,h-4,h,"subway-tile");
  floor("sealed-concrete",s,s+7,h-4,h);
  return {walls,floors,span,rooms:[
    {name:"Private dining",x:0,y:rear,width:end,height:h-rear,door:{x:6,y:rear}},
    {name:"Office",x:w-9,y:h-6,width:9,height:6,door:{x:w-5,y:h-6}},
    {name:"Dish return",x:s,y:13,width:10,height:10,door:{x:s,y:15}},
    {name:"Janitor",x:s,y:h-4,width:7,height:4,door:{x:s+5,y:h-4}}
  ]};
}

export function venueRooms(format:VenueFormat){
  return roomPlan(format).rooms;
}

export function roomValue(format:VenueFormat,front:string,walls:Map<string,number>,surfaces:Map<string,number>){
  const plan=roomPlan(format);
  // Four of the original restroom wall panels move out to the new boundary.
  let cost=-4*(walls.get("subway-tile")??0);
  for(const wall of plan.walls)cost+=walls.get(wall.finish)??0;
  for(const f of plan.floors){
    const before=f.x<format.split?front:"rubber-kitchen";
    cost+=(f.end-f.x)*(f.bottom-f.y)*((surfaces.get(f.surface)??0)-(surfaces.get(before)??0));
  }
  return cost;
}

export function applyVenueRooms(db:Database,id:string,now:number,format:VenueFormat){
  const s=format.split;
  const plan=roomPlan(format);
  db.prepare("DELETE FROM wall_edges WHERE restaurant_id=? AND edge='east' AND grid_x=? AND grid_y<4").run(id,s+3);
  const add=db.prepare(`INSERT INTO wall_edges (id,restaurant_id,grid_x,grid_y,edge,wall_style_id,opening_type,rotation,updated_at)
    VALUES (?,?,?,?,?,?,?,?,?)`);
  for(const wall of plan.walls)add.run(newId("wall"),id,wall.x,wall.y,wall.edge,wall.finish,wall.opening,wall.edge==="east"?90:180,now);
  const floor=db.prepare(`UPDATE floor_cells SET surface_id=?,updated_at=? WHERE restaurant_id=?
    AND grid_x>=? AND grid_x<? AND grid_y>=? AND grid_y<?`);
  for(const f of plan.floors)floor.run(f.surface,now,id,f.x,f.end,f.y,f.bottom);
  db.prepare(`UPDATE floor_cells SET room_tag='restroom',walkable=(grid_y>0),updated_at=?
    WHERE restaurant_id=? AND grid_x>=? AND grid_x<? AND grid_y<4`).run(now,id,s,s+plan.span);
}

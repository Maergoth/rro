import test from "node:test";
import assert from "node:assert/strict";
import {loadContent} from "../dist/server/content.js";
import {venueFormat} from "../dist/server/npc-venues.js";
import {roomPlan} from "../dist/server/room-plans.js";
import {planSections} from "../dist/server/section-planner.js";
import {venueRooms} from "../dist/server/venue-rooms.js";

const table=(tableObjectId,seats,x,y=0,room)=>({tableObjectId,seats,x,y,room});
const capacity=tables=>tables.reduce((sum,t)=>sum+t.seats,0);

test("empty floors, uncovered shifts and excess staff do not create phantom sections",()=>{
  const tables=[table("T1",2,0),table("T2",4,4)];
  assert.equal(planSections([],["a"]).size,0);
  assert.equal(planSections(tables,[]).size,0);
  assert.deepEqual(planSections(tables,["a"]),new Map([["T1","a"],["T2","a"]]));
  assert.deepEqual(planSections(tables,["b","b","a","c"]),new Map([["T1","b"],["T2","a"]]));
});

test("one eight-top balances a cluster of three smaller tables, regardless of discovery order",()=>{
  const tables=Object.freeze([table("T1",2,10),table("T2",8,0),table("T3",2,12),table("T4",4,10,3)]);
  const expected=new Map([["T2","a"],["T1","b"],["T3","b"],["T4","b"]]);
  assert.deepEqual(planSections(tables,["a","b"]),expected);
  assert.deepEqual(planSections(tables.toReversed(),["a","b"]),expected);
});

test("room boundaries separate equally sized sections even if their tables are close together",()=>{
  const tables=[table("A",4,0),table("B",4,3,3),table("C",4,3,0,"Private"),table("D",4,0,3,"Private")];
  const plan=planSections(tables,["a","b"]);
  assert.equal(plan.get("A"),plan.get("B"));
  assert.equal(plan.get("C"),plan.get("D"));
  assert.notEqual(plan.get("A"),plan.get("C"));
});

test("Harbor Light distributes its 256 seats across ten neighboring sections",()=>{
  const format=venueFormat("rr-harbor-light"),reg=loadContent();
  const rooms=venueRooms(format);
  const tables=roomPlan("","",format).objects.flatMap(([sku,x,y,rotation],i)=>{
    const def=reg.furnitureById.get(sku);
    if(def.category!=="Dining" || !def.stats.seats || sku.includes("chair"))return [];
    const cx=x+(rotation%180?def.height:def.width)/2,cy=y+(rotation%180?def.width:def.height)/2;
    const room=rooms.find(r=>cx>=r.x && cx<r.x+r.width && cy>=r.y && cy<r.y+r.height);
    return [table("T"+i,def.stats.seats,cx,cy,room?.name)];
  });
  const servers=Array.from({length:format.staff.server},(_,i)=>"server-"+i);
  assert.equal(capacity(tables),256);
  assert.equal(servers.length,10);
  const plan=planSections(tables,servers);
  assert.deepEqual(plan,planSections(tables.toReversed(),servers));
  assert.equal(plan.size,tables.length);
  const target=capacity(tables)/servers.length;
  for(const server of servers){
    const section=tables.filter(t=>plan.get(t.tableObjectId)===server);
    assert.ok(Math.abs(capacity(section)-target)<=4,server+" should be within one four-top of target");
    // Tables sit 5–7 cells apart. All neighbors, including across a diagonal
    // aisle, should be reachable without skipping a row of other staff's tables.
    const reached=new Set([section[0]]);
    for(const a of reached)for(const b of section)
      if(Math.hypot(a.x-b.x,a.y-b.y)<=9)reached.add(b);
    assert.equal(reached.size,section.length,server+" has a disconnected table");
  }
});

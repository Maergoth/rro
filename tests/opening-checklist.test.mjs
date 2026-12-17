import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {generatePlots} from "../dist/server/plots.js";
import {editLot,foundRestaurant,getLayout,placeObject,sellObject} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";

const registry=loadContent();
function property(t,structure){
  // A real rank-six mop offer in the morning rotation.
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,17,8)});
  const db=createDatabase(":memory:",registry);
  const live=new LiveService(db,registry,10,5,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,registry,{username:"Reese",displayName:"Reese",email:"owner@example.invalid",password:randomUUID()});
  const lot=generatePlots(account.characterId).find(p=>p.area==="Rural" && p.structure===structure);
  const {id}=foundRestaurant(db,registry,account,{name:"Blue Pond",regionId:"us-mid-atlantic",plotId:lot.id,ownerOptIn:true,finance:true});
  const layout=()=>getLayout(db,registry,id);
  const open=()=>live.openShift(id,account);
  const buy=(definitionId,x,y,rank=1)=>{
    const before=layout();
    const offer=before.equipmentShop.offers.find(o=>o.definitionId===definitionId && o.rank===rank);
    assert.ok(offer,"Missing offer for "+definitionId);
    const placed=placeObject(db,registry,account,id,{definitionId,x,y,rotation:0,rank,offerId:offer.offerId});
    assert.equal(before.treasuryCents-placed.layout.treasuryCents,offer.costCents);
    assert.equal(placed.costCents,offer.costCents);
    return placed.layout;
  };
  return {db,live,account,id,layout,open,buy};
}

test("a furnished owner's working setup can open without optional purchases and must replace a sold station",t=>{
  const {db,account,id,layout,open,buy}=property(t,"Furnished");
  const first=layout();
  assert.equal(first.openingChecklist.ready,true);
  assert.ok(first.openingChecklist.items.some(i=>i.level==="recommended" && !i.have));
  assert.ok(first.openingChecklist.items.some(i=>i.level==="optional" && !i.have));
  assert.equal(first.toolBays.mop.rank,1);
  const stand=first.objects.find(o=>o.definitionId==="host-stand");
  const update=db.prepare("UPDATE object_instances SET state=?, wear=? WHERE id=?");
  update.run("broken",100,stand.id);
  const host=()=>layout().openingChecklist.items.find(row=>row.id==="host");
  assert.deepEqual(host().fix,{id:stand.id,issue:"repair"});
  assert.match(host().detail,/Repair/);
  update.run("operational",0,stand.id);
  assert.equal(host().fix,undefined);
  sellObject(db,registry,account,id,stand.id);
  assert.equal(host().fix,undefined);
  assert.equal(layout().openingChecklist.ready,false);
  assert.throws(open,/Host stand/);
  assert.ok(buy(stand.definitionId,stand.x,stand.y).openingChecklist.ready);
  assert.equal(open().state,"open");
});

test("an empty shell needs funded purchases, then its ranked mop can be taken at its bay and used on a real spill",t=>{
  const {db,live,account,id,layout,open,buy}=property(t,"Empty shell");
  assert.equal(layout().openingChecklist.ready,false);
  assert.throws(open,/Opening checklist.*Guest table.*Mop/);
  // Borrow through the studio, using only the original build fund plus these draws.
  for(let i=0;i<3;i++)editLot(db,registry,account,id,{action:"borrow"});
  for(const args of [["host-stand",0,2],["table-two",4,4],["service-station",6,1],
    ["prep",8,5],["range",9,1],["pass",5,8],["dish-machine",1,8]])buy(...args);
  const missing=layout().openingChecklist.items.filter(i=>i.level==="required" && i.have<i.need);
  assert.deepEqual(missing.map(i=>i.id),["mop"]);
  assert.throws(open,/Mop & bucket/);
  const stocked=buy("mop-bucket",11,7,6);
  assert.equal(stocked.openingChecklist.ready,true);
  assert.equal(stocked.toolBays.mop.rank,6);
  assert.equal(stocked.toolBays.vacuum,undefined);
  const shiftId=open().id;
  live.join(account,shiftId,{kind:"employee",roleId:"dishwasher"});
  const read=()=>live.view(live.snapshot(shiftId),account.characterId);
  const send=(type,payload)=>live.handleCommand(account,{id:randomUUID(),type,shiftId,payload});
  const move=({x,y})=>db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
    .run(x,y,shiftId,account.characterId);
  const tool=(operation,tool="mop")=>send("floor.tool",{operation,tool});
  const claim=taskId=>send("task.claim",{taskId,visual:true});
  t.mock.timers.tick(301000);
  live.advancePrep(Date.now());
  const room=read().layout,bay=room.toolBays.mop;
  const drinks=room.objects.find(o=>o.definitionId==="service-station");
  const [bar]=room.interactionPoints[drinks.id],[front]=room.interactionPoints[bay.objectId];
  move(bar);
  const source=live.createTask(shiftId,"server-beverage-discovery",null,null,{});
  claim(source);
  live.maybeCreateIncident(shiftId,null,source,"Overflowing drink",40);
  send("task.release",{taskId:source});
  const spill=read().tasks.find(task=>task.challengeKind==="spill");
  assert.throws(()=>tool("take"),/cleaning station/);
  move({x:front.x,y:2*bay.y-front.y});
  assert.throws(()=>tool("take"),/cleaning station/);
  move(front);
  assert.throws(()=>tool("take","vacuum"),/vacuum/);
  tool("take");
  move(bar);
  assert.equal(claim(spill.id).challenge.scrubRadius,40); // 32 base plus 25% from rank six.
  assert.equal(read().tasks.find(task=>task.id===spill.id).challenge.scrubRadius,40);
  send("task.release",{taskId:spill.id});
  assert.throws(()=>tool("return"),/cleaning station/);
  move(front);
  tool("return");
  assert.deepEqual(read().layout.tools,[]);
});

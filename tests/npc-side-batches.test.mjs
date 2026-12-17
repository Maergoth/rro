import assert from "node:assert/strict";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {makeSide,sideStatus} from "../dist/server/side-batches.js";

const salad={sideId:"salad",label:"Salad",hot:false,needed:1};
const fries={sideId:"fries",label:"Fries",hot:true,needed:1};
const potatoes={sideId:"potatoes",label:"Potatoes",hot:true,needed:1};
function line(t,required){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const house="rr-bellwether",shift=live.openShift(house,null).id;
  t.mock.timers.tick(300000);
  live.advancePrep(Date.now());
  // Stress a single hob, so each hot side must physically come off before the next can start.
  reg.furnitureById.set("range",{...reg.furnitureById.get("range"),burners:1});
  const party=db.prepare("SELECT id FROM parties WHERE service_shift_id=? LIMIT 1").get(shift).id;
  db.prepare("UPDATE party_orders SET guest_voice='{}',menu_id='house',quantity=1 WHERE party_id=?").run(party);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(shift);
  const ticket=live.createTask(shift,"chef-plate-inspection",party,null,{menuId:"house",quantity:1,course:1});
  db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.sideOrders',json(?)) WHERE id=?")
    .run(JSON.stringify(required),ticket);
  const read=()=>db.prepare("SELECT state FROM service_tasks WHERE id=?").get(ticket).state;
  const next=()=>{
    t.mock.timers.tick(1000);
    live.simulateNpc(shift,Date.now()-1000);
    return live.snapshot(shift);
  };
  const pans=()=>sideStatus(db,shift).sidePans;
  const grill=db.prepare("SELECT id FROM object_instances WHERE restaurant_id=? AND definition_id='range'").get(house).id;
  return {db,reg,live,shift,grill,read,next,pans};
}

test("NPCs use prep and the actual grill, freeing a single burner between sides and plating only when ready",t=>{
  const {live,shift,grill,read,next,pans}=line(t,[fries,potatoes,salad]);
  const prep=new Set(),heat=new Set(),batches=new Set(),ready=new Set();
  for(let i=0;i<200 && read()==="open";i++){
    const frame=next();
    assert.equal(frame.kitchen.capacity,1);
    assert.ok(frame.kitchen.occupied<=1);
    for(const {id,npc} of frame.dutySlots){
      if(npc?.activityId==="kitchen.side-prep" && live.paths.at(shift,id,"prep"))prep.add(id);
      if(npc?.activityId==="kitchen.side-heat" && live.paths.at(shift,id,grill))heat.add(id);
    }
    for(const pan of pans()){
      assert.match(pan.workerId,/^npc:/);
      const worker=pan.workerId.slice(4);
      assert.ok((pan.hot?heat:prep).has(worker));
      batches.add(pan.id);
      if(pan.state==="holding")ready.add(pan.sideId);
    }
    if(ready.size<3)assert.equal(read(),"open");
    // Once the cold work is done, skip only unattended simmer time.
    const hot=pans().find(p=>p.hot && p.state==="cooking");
    if(ready.has("salad") && hot?.readyAt>Date.now())t.mock.timers.tick(hot.readyAt-Date.now());
  }
  assert.deepEqual(ready,new Set(["fries","potatoes","salad"]));
  assert.equal(batches.size,3);
  assert.equal(read(),"completed");
  assert.equal(pans().length,0);
});

test("a player can beat the NPC to the grill, and only an abandoned pan is rescued",t=>{
  const {db,reg,live,shift,grill,next,pans,read}=line(t,[fries]);
  assert.ok(next().dutySlots.some(s=>s.npc?.activityId==="kitchen.side-heat"));
  const pan=makeSide(db,reg,shift,"player",{action:"start",sideId:"fries",count:1,applianceId:grill,position:1},Date.now());
  t.mock.timers.tick(pan.readyAt-Date.now());
  for(let i=0;i<14;i++){
    next();
    assert.equal(pans().length,1);
    assert.equal(pans()[0].state,"cooking");
    assert.equal(read(),"open");
  }
  const at=live.paths.at.bind(live.paths);
  live.paths.at=(s,id,stop)=>stop!==grill && at(s,id,stop);
  for(let i=0;i<15;i++)next();
  assert.equal(pans()[0].state,"cooking");
  live.paths.at=at;
  for(let i=0;i<100 && read()==="open";i++)next();
  assert.equal(read(),"completed");
  assert.equal(pans().length,0);
});

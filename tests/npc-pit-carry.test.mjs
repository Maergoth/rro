import assert from "node:assert/strict";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {exteriorDoors,nearExteriorDoor} from "../dist/server/trash-bags.js";

const registry=loadContent();

test("trash needs a real exterior opening within reach on the same side of a wall",()=>{
  const layout={width:9,height:6,walls:[
    {x:2,y:0,edge:"north",openingType:"door"},
    {x:2,y:0,edge:"south",openingType:"solid"},
    {x:1,y:3,edge:"east",openingType:"service-door"},
    {x:0,y:4,edge:"west",openingType:"window"},
    {x:7,y:5,edge:"south",openingType:"arch"},
    {x:8,y:2,edge:"east",openingType:"service-door"}]};
  const doors=exteriorDoors(layout);
  assert.deepEqual(doors.map(d=>d.edge),["east","north","south"]);
  const near=(x,y,door)=>nearExteriorDoor({position_x:x,position_y:y},layout,door);
  assert.equal(near(2.5,.5),true);
  assert.equal(near(2.5,.5,doors[0]),false);
  assert.equal(near(2.5,1.5),false);
  assert.equal(near(2.5,.5,{x:2,y:0}),false);
  assert.equal(near(1,4),false);
  assert.equal(near(7.5,2.5,doors[0]),true);
  assert.equal(near(7.5,5.1),true);
});

function pit(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry),live=LiveService.career(db,registry);
  t.after(()=>{live.stop();db.close()});
  const venue="rr-bellwether",shift=live.openShift(venue,null).id;
  t.mock.timers.tick(300000);
  live.advancePrep(Date.now());
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(shift);
  const create=(activity,context)=>live.createTask(shift,activity,null,null,context,100);
  const status=id=>db.prepare("SELECT state FROM service_tasks WHERE id=?").get(id).state;
  const frame=()=>live.snapshot(shift);
  const next=()=>{
    t.mock.timers.tick(1000);
    live.simulateNpc(shift,Date.now()-1000);
    return frame();
  };
  return {db,live,venue,shift,create,status,frame,next};
}

for(const destination of ["pass","service-station"]){
  test("a coworker lifts a clean load at the machine, carries it and stores it at the "+destination,t=>{
    const {db,live,venue,shift,create,status,frame,next}=pit(t);
    if(destination==="service-station"){
      db.prepare("DELETE FROM object_instances WHERE restaurant_id=? AND definition_id='pass'").run(venue);
      db.prepare("UPDATE object_instances SET definition_id='dish-machine-high-temp' WHERE restaurant_id=? AND definition_id='dish-machine'").run(venue);
    }
    const cleanLoad=[1,2,0],task=create("dishwasher-clean-distribution",{cleanLoad,cleanup:"storage"});
    frame();
    let pickup=false,carried=false,atShelf=false;
    for(let tick=0;tick<90 && status(task)==="open";tick++){
      const {dutySlots}=next();
      const worker=dutySlots.find(slot=>slot.npc?.activityId==="dishwasher-clean-distribution");
      if(!worker)continue;
      const {id,npc}=worker;
      if(npc.pickup){
        assert.equal(npc.pickup,"dish-machine");
        assert.equal(npc.cleanLoad,undefined);
        pickup||=live.paths.at(shift,id,"dish-machine");
      }else{
        assert.equal(pickup,true);
        assert.equal(live.coworkers.carrying(shift,task),true);
        assert.equal(npc.cleanTaskId,task);
        assert.deepEqual(npc.cleanLoad,cleanLoad);
        assert.equal(npc.returnTo,destination);
        carried=true;
        atShelf||=live.paths.at(shift,id,destination);
      }
    }
    assert.ok(pickup && carried && atShelf);
    assert.equal(status(task),"completed");
    assert.equal(live.coworkers.carrying(shift,task),false);
  });
}

test("bag pickup happens at the originating can and disposal only after walking to an exit",t=>{
  const {live,shift,create,status,frame,next}=pit(t);
  const layout=frame().layout;
  const worldPosition={x:6.5,y:5.5};
  const task=create("dishwasher-scrape-waste",{trashBag:true,canId:"dining",worldPosition});
  let pickup=false,atDoor=false;
  const positions=new Set();
  for(let tick=0;tick<100 && status(task)==="open";tick++){
    const {dutySlots,layout:floor}=next();
    const worker=dutySlots.find(slot=>slot.npc?.activityId==="dishwasher-scrape-waste");
    if(!worker)continue;
    const {id,npc}=worker;
    const {x,y}=floor.crewPositions.find(p=>p.id===id);
    assert.equal(npc.canId,"dining");
    if(npc.pickup){
      assert.equal(npc.pickup,"trash-can");
      assert.equal(npc.trashBag,undefined);
      if(live.paths.at(shift,id,task)){
        assert.ok(Math.hypot(x-worldPosition.x,y-worldPosition.y)<=2.35);
        pickup=true;
      }
    }else{
      assert.ok(pickup && npc.trashBag);
      assert.equal(npc.trashTaskId,task);
      assert.equal(npc.returnTo,"trash-exit");
      positions.add(x+","+y);
      if(live.paths.at(shift,id,"trash-exit")){
        assert.ok(nearExteriorDoor({position_x:x,position_y:y},layout));
        atDoor=true;
      }
    }
  }
  assert.ok(positions.size>2);
  assert.equal(atDoor,true);
  assert.equal(status(task),"completed");
});

test("a sealed building forces a bag back to the same can until an exit opens",t=>{
  const {db,live,shift,venue,create,status,frame,next}=pit(t);
  const {width,height}=frame().layout;
  db.prepare(`UPDATE wall_edges SET opening_type='solid' WHERE restaurant_id=? AND
    ((edge='north' AND grid_y=0) OR (edge='south' AND grid_y=?) OR (edge='west' AND grid_x=0) OR (edge='east' AND grid_x=?))`)
    .run(venue,height-1,width-1);
  const task=create("dishwasher-scrape-waste",{trashBag:true,canId:"dining",worldPosition:{x:6.5,y:5.5}});
  let blocked=false,returned=false;
  for(let tick=0;tick<100;tick++){
    const slot=next().dutySlots.find(s=>s.npc?.trashTaskId===task);
    assert.equal(status(task),"open");
    if(!slot){
      if(returned)break;
      continue;
    }
    blocked||=slot.npc.returnTo==="trash-exit";
    returned||=blocked && slot.npc.stop===task && live.paths.at(shift,slot.id,task);
  }
  assert.ok(blocked && returned);
  assert.equal(live.coworkers.carrying(shift,task),false);
  db.prepare("UPDATE wall_edges SET opening_type='door' WHERE restaurant_id=? AND edge='north' AND grid_x=2 AND grid_y=0").run(venue);
  for(let tick=0;tick<90 && status(task)==="open";tick++)next();
  assert.equal(status(task),"completed");
});

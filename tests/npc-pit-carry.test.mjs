import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {mopStation} from "../dist/server/floor-work.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {exteriorDoors,nearExteriorDoor} from "../dist/server/trash-bags.js";
import {atDumpster} from "../dist/server/recovery-spots.js";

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

function pit(t,venue="rr-bellwether"){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry),live=LiveService.career(db,registry);
  t.after(()=>{live.stop();db.close()});
  const shift=live.openShift(venue,null).id;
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

test("a busy pit shares full loads and an idle busser carries dishes while the stand stays covered",t=>{
  const {db,live,shift,frame,next}=pit(t,"rr-harbor-light");
  const add=db.prepare("INSERT INTO shift_dishware(shift_id,location,plated_at,residue) VALUES (?,'pit',?,?)");
  for(let i=0;i<9;i++)add.run(shift,Date.now(),i<3?"pan":"sauce");
  db.prepare("UPDATE shift_cleanup SET dishes=9,pans=3 WHERE shift_id=?").run(shift);
  live.refillCleanup(shift);
  const initial=frame();
  const washing=initial.tasks.filter(job=>job.context.cleanup==="dishes");
  assert.equal(washing.length,3);
  assert.equal(washing.filter(job=>job.challengeKind==="rack").length,1);
  let helped=false;
  for(let tick=0;tick<180;tick++){
    const now=next(),p=now.cleanup.pit;
    const hosts=now.dutySlots.filter(slot=>slot.npc?.roleId==="host-busser");
    if(hosts.some(slot=>slot.npc.cleanLoad))helped=true;
    assert.ok(hosts.some(slot=>!slot.npc.cleanLoad));
    assert.equal(now.cleanup.dishes+p.clean+p.stored,9);
    if(p.stored===9)break;
  }
  assert.ok(helped);
  assert.equal(frame().cleanup.pit.stored,9);
  assert.equal(frame().cleanup.pit.storedPans,3);
});

test("one scrap stays sortable without an immediate NPC bag trip, then a busy can gets emptied",t=>{
  const {db,live,shift,frame,next}=pit(t);
  db.prepare("UPDATE shift_cleanup SET trash=1 WHERE shift_id=?").run(shift);
  db.prepare("INSERT INTO shift_trash_cans(shift_id,can,count) VALUES (?, 'prep', 1)").run(shift);
  live.refillCleanup(shift);
  assert.ok(frame().tasks.some(job=>job.context.cleanup==="trash"));
  for(let i=0;i<40;i++)assert.equal(next().cleanup.trash,1);
  db.prepare("UPDATE shift_cleanup SET trash=8 WHERE shift_id=?").run(shift);
  db.prepare("UPDATE shift_trash_cans SET count=8 WHERE shift_id=? AND can='prep'").run(shift);
  for(let i=0;i<75 && frame().cleanup.trash;i++)next();
  assert.equal(frame().cleanup.trash,0);
  assert.ok(frame().tasks.some(job=>job.context.trashBag));
});

test("an NPC grill and dishwasher pass one real pan through the pit to storage",t=>{
  const {db,shift,create,status,frame,next}=pit(t);
  const grill=create("cook-heat-control",{menuId:"house",board:{variations:{},prices:{}}});
  const pans=()=>db.prepare("SELECT COUNT(*) n FROM shift_dishware WHERE shift_id=? AND residue='pan'").get(shift).n;
  assert.equal(pans(),0);
  frame();
  for(let i=0;i<700 && status(grill)!=="completed";i++)next();
  assert.equal(status(grill),"completed");
  assert.equal(pans(),1);
  assert.equal(frame().cleanup.pans,1);
  assert.equal(frame().cleanup.pit.clean,0);
  let carried=false;
  for(let i=0;i<160 && !frame().cleanup.pit.stored;i++){
    const state=next();
    const carrier=state.dutySlots.find(slot=>slot.npc?.cleanLoad);
    if(carrier){
      assert.deepEqual(carrier.npc.cleanLoad,[3]);
      carried=true;
    }
    assert.equal(pans()+state.cleanup.pit.clean+state.cleanup.pit.stored,1);
  }
  assert.ok(carried);
  assert.equal(frame().cleanup.pit.stored,1);
  assert.equal(frame().cleanup.pit.storedPans,1);
  assert.equal(pans(),0);
});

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

test("bag pickup happens at the originating can and disposal only after walking onto the dumpster pad",t=>{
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
        assert.ok(atDumpster({position_x:x,position_y:y},layout));
        atDoor=true;
      }
    }
  }
  assert.ok(positions.size>2);
  assert.equal(atDoor,true);
  assert.equal(status(task),"completed");
});

function wetFloor(t){
  const pitShift=pit(t),{db,live,venue,shift,create,frame}=pitShift;
  const {account}=signup(db,registry,{username:"Porter",displayName:"Porter",email:"porter@test.invalid",password:randomUUID()});
  db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
    .run(randomUUID(),account.characterId,venue,"us-mid-atlantic","server",Date.now());
  live.join(account,shift,{kind:"employee",roleId:"server"});
  const layout=frame().layout;
  const bay=layout.toolBays.mop;
  const point=bay.objectId?layout.interactionPoints[bay.objectId][0]:bay;
  db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
    .run(point.x,point.y,shift,account.characterId);
  const player=operation=>live.handleCommand(account,{id:randomUUID(),type:"floor.tool",shiftId:shift,payload:{operation,tool:"mop"}});
  const spill={x:6.5,y:5.5};
  db.prepare("UPDATE shift_cleanup SET spills=1 WHERE shift_id=?").run(shift);
  const task=create("dishwasher-breakage-containment",{cleanup:"spills",worldPosition:spill});
  return {...pitShift,task,player,bay,spill};
}

test("wet spills require picking up a real mop, keeping it through cleanup and returning it to the bay",t=>{
  const {db,live,shift,task,player,bay,spill,status,next}=wetFloor(t);
  assert.equal(mopStation(db,registry,shift,{toolBays:{}}),undefined);
  assert.equal(mopStation(db,registry,shift,{toolBays:{mop:{...bay,objectId:"missing"}},interactionPoints:{}}),undefined);
  const stages=new Set();
  let slot;
  for(let tick=0;tick<135;tick++){
    const {layout,dutySlots}=next();
    const crew=dutySlots.filter(s=>s.npc?.activityId==="dishwasher-breakage-containment");
    assert.ok(crew.length<=1);
    if(!crew.length){
      if(stages.has("back")){
        assert.equal(layout.tools.length,0);
        player("take");player("return");
        stages.add("docked");break;
      }
      continue;
    }
    const {npc,id}=crew[0];
    slot??=id;
    assert.equal(slot,id);
    const p=layout.crewPositions.find(r=>r.id===slot);
    if(npc.pickup){
      assert.equal(npc.pickup,"mop");
      assert.equal(layout.tools.length,0);
      if(live.paths.at(shift,id,"mop")){
        assert.ok(Math.hypot(p.x-bay.x,p.y-bay.y)<=3);
        stages.add("pickup");
      }
      continue;
    }
    assert.equal(layout.tools.length,1);
    const [held]=layout.tools;
    assert.equal(held.worker,"npc/"+id);
    assert.equal(held.tool,"mop");
    if(!stages.has("carrying"))assert.throws(()=>player("take"),/using the mop/);
    stages.add("carrying");
    if(held.mopping){
      assert.equal(npc.stop,task);
      assert.equal(status(task),"open");
      assert.ok(live.paths.at(shift,id,task));
      assert.ok(Math.hypot(p.x-spill.x,p.y-spill.y)<2.4);
      stages.add("cleaning");
    }else if(npc.stop==="mop"){
      assert.equal(status(task),"completed");
      stages.add("return");
      if(live.paths.at(shift,id,"mop"))stages.add("back");
    }
  }
  assert.deepEqual([...stages],["pickup","carrying","cleaning","return","back","docked"]);
});

test("a player reaching the bay first gets priority and an interrupted NPC takes the mop back",t=>{
  const {db,shift,task,player,status,next}=wetFloor(t);
  const walking=next();
  assert.ok(walking.dutySlots.some(s=>s.npc?.pickup==="mop"));
  player("take");
  for(let i=0;i<30;i++){
    const s=next();
    assert.equal(s.layout.tools.length,1);
    assert.equal(s.dutySlots.some(slot=>slot.npc?.activityId==="dishwasher-breakage-containment"),false);
  }
  assert.equal(status(task),"open");
  player("return");
  let mopping=false;
  for(let i=0;i<65&&!mopping;i++)mopping=!!next().layout.tools[0]?.mopping;
  assert.ok(mopping);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE id=?").run(task);
  const returning=next();
  assert.equal(returning.layout.tools[0]?.mopping,false);
  assert.ok(returning.dutySlots.some(s=>s.npc?.stop==="mop"));
  assert.throws(()=>player("take"),/using the mop/);
  for(let i=0;i<60&&next().layout.tools.length;i++){}
  player("take");
  assert.equal(status(task),"expired");
  assert.equal(db.prepare("SELECT spills FROM shift_cleanup WHERE shift_id=?").get(shift).spills,1);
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

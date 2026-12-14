import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {setMenu} from "../dist/server/menu.js";
import {near,workStop} from "../dist/server/floor-work.js";
import {dirtyHands,hands,WASH_MS} from "../dist/server/hygiene.js";
import {walk,INPUT_HZ} from "../dist/server/movement.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {PREBUS} from "../dist/server/host-service.js";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent(),delivery="server-delivery-seat-match";
const worker=({x,y})=>({position_x:x,position_y:y});
const distance=(a,b)=>Math.hypot(a.x-b.x,a.y-b.y);

// Walk the current collision map, including the other employees, using the
// same cardinal 60 Hz inputs a client can send. No DB position writes.
function route(layout,start,stop){
  const map={...layout.collision,people:layout.crewPositions};
  const frames=Math.ceil(INPUT_HZ/map.speed),axis=INPUT_HZ/(frames*map.speed);
  const todo=[{pos:start,runs:[]}],seen=new Set();
  const key=p=>Math.round(p.y*10)*10000+Math.round(p.x*10);
  for(const {pos,runs} of todo){
    if(near(worker(pos),stop,layout))return runs;
    seen.add(key(pos));
    for(const [dx,dy] of [[1,0],[0,1],[-1,0],[0,-1]]){
      const target={x:pos.x+dx,y:pos.y+dy};
      if(seen.has(key(target)))continue;
      const run=[axis*dx,axis*dy,frames];
      const next=walk(map,pos.x,pos.y,...run);
      if(distance(target,next)>1e-5)continue;
      seen.add(key(next));
      todo.push({pos:next,runs:[...runs,run]});
    }
  }
  throw new Error("No clear approach to "+JSON.stringify(stop)+" from "+JSON.stringify(start));
}

function shift(t,roleId="server"){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,21)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"NewHire",displayName:"New Hire",email:"hire@example.invalid",password:randomUUID()});
  const region="us-mid-atlantic";
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 AND region_id=? ORDER BY id LIMIT 1").get(region).id;
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),account.characterId,house,region,roleId,Date.now());
  const id=live.openShift(house,account).id;
  live.join(account,id,{kind:"employee",roleId});
  const send=(type,payload={})=>live.handleCommand(account,{id:randomUUID(),shiftId:id,type,payload});
  const view=()=>live.view(live.snapshot(id),account.characterId);
  const pos=()=>db.prepare("SELECT position_x x,position_y y FROM shift_presences WHERE service_shift_id=? AND character_id=?").get(id,account.characterId);
  const wait=ms=>{t.mock.timers.tick(ms);live.heartbeat(account,id)};
  const tick=ms=>{wait(ms);live.tick()};
  let seq=0;
  const go=stop=>{
    const layout=view().layout;
    assert.ok(stop?.reach,"a work ticket should have an actual location");
    for(const run of route(layout,pos(),stop)){
      seq+=run[2];
      wait(Math.ceil(run[2]*1000/INPUT_HZ)+1);
      const result=send("move",{seq,runs:[run]});
      assert.equal(result.moveSeq,seq);
      assert.equal(result.impact,undefined);
    }
    assert.ok(near(worker(pos()),stop,layout),"server-side traversal reached "+stop.label);
  };
  const job=(activity,party)=>view().tasks.find(r=>r.activityId===activity && (!party || r.partyId===party));
  const play=(activity,party)=>{
    const ticket=job(activity,party);
    assert.ok(ticket,"expected "+activity);
    const taskId=ticket.id;
    go(ticket.stop);
    send("task.claim",{taskId,visual:true});
    let result;
    for(let phase=0;phase<ticket.phaseCount;phase++){
      const {challenge}=live.snapshot(id).tasks.find(r=>r.id===taskId);
      if(challenge.kind==="pour")wait(challenge.target);
      result=send("task.action",{taskId,phase,inputs:visualAnswer(challenge)});
      assert.ok(result.success,activity);
    }
    return result;
  };
  return {id,db,house,account,view,go,send,job,tick,play,pos,wait,live};
}

test("a hired employee can reach every staffed station, all eight tables and both wash areas on an NPC floor",t=>{
  const {id,db,account,view,go,send,tick,pos}=shift(t);
  const opening=view();
  assert.ok(opening.layout.walkToWork);
  assert.equal(opening.shift.openingQueue.length,1);
  assert.ok(opening.layout.crewPositions.length);
  tick(180000);
  assert.equal(view().shift.openingQueue.length,2);
  tick(PREP_MS-180001);
  assert.equal(view().parties.length,0);
  tick(1);
  const {layout,parties}=view();
  assert.equal(parties[0].id,opening.shift.openingQueue[0].id);
  const stop=(kind,ctx={},phase=0,obj)=>workStop(layout,reg,kind,ctx,phase,obj);
  for(const kind of ["seat","pour","prep","sear","inspect","rack","scrub","trash","maintenance"])go(stop(kind));
  const restroom=stop("scrub",{surface:"restroom"});
  const pit=stop("rack");
  // A worker on the kitchen side of the restroom wall is within touching
  // distance of the basin. Both the station and handwashing gate need LOS.
  const otherSide={x:16.5,y:4.5};
  assert.ok(distance(otherSide,restroom)<restroom.reach);
  assert.equal(near(worker(otherSide),restroom,layout),false);
  const pass=stop("inspect");
  assert.ok(distance({x:13.5,y:6.5},pass)<=pass.reach);
  assert.equal(near(worker({x:13.5,y:6.5}),pass,layout),false);
  assert.equal(near(worker({x:13.5,y:7.5}),pass,layout),true);
  for(const sink of [restroom,pit]){
    go(sink);
    dirtyHands(db,id,account.characterId,"Dirty dishes",Date.now());
    send("hygiene.wash");
    tick(WASH_MS);
    assert.equal(hands(db,id,account.characterId,Date.now()).dirty,false);
  }
  go({...layout.janitorDock,reach:2.55,label:"cleaning station"});
  for(const tool of ["mop","broom","vacuum"]){
    send("floor.tool",{tool,operation:"take"});
    send("floor.tool",{tool,operation:"return"});
  }
  const tables=layout.objects.filter(o=>["table-two","table-four","booth","banquette"].includes(o.definitionId));
  assert.equal(tables.length,8);
  for(const table of tables){
    const seat=stop("order",{},0,table.id);
    assert.deepEqual(stop("tray",{},1,table.id),seat);
    assert.deepEqual(stop("reset",{},0,table.id),seat);
    assert.deepEqual(stop("staff",{},0,table.id),seat);
    go(seat);
  }
  assert.equal(near(worker(pos()),pit,layout),false);
  assert.throws(()=>send("hygiene.wash"),/Walk to/);
});

test("on a joined table, drinks travel from the bar, mixed sides from the pass and empties to the dish pit",t=>{
  const {id,db,house,account,live,view,go,send,job,tick,play}=shift(t,"chef");
  setMenu(db,house,account.characterId,{mains:["house"],sides:["fries","salad"],drinks:["soda"],bulk:false,starters:[],desserts:[]});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,16);
  assert.ok(party);
  db.prepare("UPDATE parties SET special_guest='regular' WHERE id=?").run(party);
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.trays[0].places[0].side','fries',
    '$.trays[0].places[1].side','salad') WHERE party_id=?`).run(party);
  play("host-busser-arrival-dialogue",party);
  assert.ok(view().layout.tableSlides.length);
  play("server-contextual-greeting",party);
  play("server-beverage-discovery",party);
  const drink=job(delivery,party);
  assert.equal(drink.stop.label,"the drinks station");
  assert.throws(()=>send("task.claim",{taskId:drink.id,visual:true}),/Pick up/);
  send("floor.pickup",{taskId:drink.id});
  assert.equal(job(delivery,party).stop.label,"the table");
  assert.throws(()=>send("task.claim",{taskId:drink.id,visual:true}),/Walk to the table/);
  play(delivery,party);

  // Stage plated food and used appetizer dishes, leaving carrying,
  // collision and every claim and action to the production command path.
  db.prepare("UPDATE parties SET unbussed_covers=2 WHERE id=?").run(party);
  live.createTask(id,"chef-plate-inspection",party,null,{menuId:"house",course:2,courses:2,part:"main",
    dinnerTray:1,quantity:2,tomato:false,targetSeconds:900,orderedAt:Date.now()});
  play("chef-plate-inspection",party);
  const tray=job(delivery,party);
  assert.equal(tray.stop.label,"the pass");
  const taskId=tray.id;
  send("task.claim",{taskId,visual:true});
  const challenge=()=>live.snapshot(id).tasks.find(r=>r.id===taskId).challenge;
  assert.deepEqual(challenge().parts.map(item=>item.side),["Fries","Side salad"]);
  assert.equal(send("task.action",{taskId,phase:0,inputs:visualAnswer(challenge())}).completed,false);
  const carrying=job(delivery,party);
  assert.equal(carrying.stop.label,"the table");
  const drop={taskId,phase:1,inputs:visualAnswer(challenge())};
  assert.throws(()=>send("task.action",drop),/Walk to the table/);
  go(carrying.stop);
  assert.equal(send("task.action",drop).completed,true);
  const before=view().cleanup.dishes;
  assert.deepEqual(job(PREBUS).stop,carrying.stop);
  assert.equal(play(PREBUS).bussed,4);
  assert.equal(view().cleanup.dishes,before);
  assert.throws(()=>send("floor.unload"),/Walk to the dish pit/);
  go(workStop(view().layout,reg,"scrub",{},0));
  assert.equal(send("floor.unload").pieces,4);
  assert.equal(view().cleanup.dishes,before+4);
});

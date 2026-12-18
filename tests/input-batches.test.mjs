import { visualAnswer } from "./visual-inputs.mjs";
import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {loadConfig} from "../dist/server/config.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {walk,collisionMap} from "../dist/server/movement.js";

function open(t,walkToWork=false) {
  t.mock.timers.enable({apis:["Date"],now:Date.now()});
  const content=loadContent(),db=createDatabase(":memory:",content);
  const live=new LiveService(db,content,1,1,false,true,walkToWork);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,content,{username:"input_crew",displayName:"Lee",email:"lee@example.invalid",password:randomUUID()+"Ab1!"});
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("INSERT INTO employments(id, character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),account.characterId,house.id,house.region_id,"chef",Date.now());
  const shiftId=live.openShift(house.id,null).id;
  live.join(account,shiftId,{kind:"employee",roleId:"chef"});
  const send=commands=>live.handleBatch(account,shiftId,commands);
  const input=(type,payload,ageMs=0)=>({id:randomUUID(),type,payload,shiftId,ageMs});
  const view=()=>live.view(live.snapshot(shiftId),account.characterId);
  return {content,db,live,account,house,shiftId,input,send,view};
}

test("a single 1 Hz input packet can claim and resolve three local steps with one payout and one update",t=>{
  const config=loadConfig();
  assert.equal(config.tickRate,1);
  assert.equal(config.snapshotRate,1);
  const {db,live,shiftId,input,send,view}=open(t);
  const taskId=live.createTask(shiftId,"chef-plate-inspection",null,null,{orderCents:2500});
  const task=view().tasks.find(t=>t.id===taskId);
  assert.equal(task.state,"open");
  assert.equal(task.steps.length,3);
  t.mock.timers.tick(1000);
  let snapshots=0;
  live.on("snapshot",()=>snapshots++);
  const commands=[input("task.claim",{taskId,visual:true},900),
    ...task.steps.map(({challenge,actions},phase)=>input("task.action",{taskId,phase,action:actions[0],inputs:visualAnswer(challenge)},700-300*phase))];
  const answers=send(commands);
  assert.equal(snapshots,1);
  assert.deepEqual(answers.map(a=>a.commandId),commands.map(c=>c.id));
  assert.ok(answers.slice(1).every(r=>r.result.success));
  assert.ok(answers.at(-1).result.growth.amount>0);
  const row=()=>db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId);
  assert.deepEqual(JSON.parse(row().history_json).map(s=>Date.now()-s.at),[700,400,100]);
  assert.deepEqual(send(commands),answers);
  assert.equal(JSON.parse(row().history_json).length,3);
  assert.throws(()=>send([commands.at(-1),commands[0]]),{status:400});
  assert.throws(()=>send([input("move",{},1001)]),{status:400});
  assert.throws(()=>send(Array(33).fill(commands[0])),{status:400});
  assert.throws(()=>send([{...commands[0],shiftId:"another"}]),{status:400});
});

test("only adjacent reservations reuse a work floor and every ticket is checked",t=>{
  const {live,shiftId,input,send}=open(t);
  const claim=()=>input("task.claim",{taskId:live.createTask(shiftId,"chef-plate-inspection",null,null,{orderCents:2500}),visual:true});
  const floors=t.mock.method(live,"workLayout");
  const batch=[claim(),claim(),input("task.claim",{taskId:"gone"}),claim(),
    input("move",{seq:1,runs:[[0,0,1]]}),claim()];
  const replies=send(batch);
  assert.deepEqual(replies.map(r=>r.error?.status??200),[200,200,404,200,200,200]);
  assert.equal(send([claim()])[0].error,undefined);
  const seen=floors.mock.calls.map(c=>c.result);
  assert.equal(seen.length,5);
  assert.equal(seen[0],seen[1]);
  assert.notEqual(seen[1],seen[2],"rejection clears the cached floor");
  assert.notEqual(seen[2],seen[3],"movement separates the runs");
  assert.notEqual(seen[3],seen[4],"a new frame starts with a clean layout");
});

test("movement uses server travel credit, ordered directions and collision after a rejected action",t=>{
  const {content,db,account,house,input,send,view}=open(t);
  db.prepare("DELETE FROM object_instances WHERE restaurant_id=?").run(house.id);
  db.prepare("DELETE FROM wall_edges WHERE restaurant_id=?").run(house.id);
  db.prepare("UPDATE shift_presences SET position_x=2.5,position_y=2.5 WHERE character_id=?").run(account.characterId);
  const map=view().layout.collision;
  assert.equal(map.speed,content.walkCellsPerSecond);
  t.mock.timers.tick(1000);
  const move=input("move",{seq:60,runs:[[1,0,30],[0,1,29],[0,0,1]]});
  const [failure,ok]=send([input("task.claim",{taskId:"unknown"}),move]);
  assert.equal(failure.error.status,404);
  assert.equal(ok.result.moveSeq,60);
  const actor=()=>view().presences.find(p=>p.characterId===account.characterId);
  const start=actor();
  assert.ok(Math.abs(start.x-2.5-content.walkCellsPerSecond/2)<.00001);
  assert.ok(Math.abs(start.y-2.5-content.walkCellsPerSecond*29/60)<.00001);
  assert.equal(start.directionX,0);
  assert.equal(start.directionY,0);
  assert.deepEqual(start.movePath,[[30,2.5+content.walkCellsPerSecond/2,2.5]]);
  send([move]);
  assert.deepEqual(actor(),start);
  const burst=()=>input("move",{seq:actor().moveSeq+60,runs:[[1,0,60]]});
  send([burst()]);
  send([burst()]);
  assert.ok(actor().x-start.x<.11,"instant follow-up packets have no fresh travel credit");
  assert.equal(send([input("move",{seq:181,runs:[[2,0,1]]})])[0].error.status,400);
  assert.equal(send([input("move",{seq:9000,runs:[[1,0,1]]})])[0].error.status,409);
  t.mock.timers.tick(1000);
  db.prepare("UPDATE floor_cells SET walkable=0 WHERE restaurant_id=? AND grid_x=4 AND grid_y=3").run(house.id);
  send([burst()]);
  assert.ok(actor().x<4,"server uses the changed floor even with stale client geometry");
  assert.equal(view().layout.collision.cells[3*map.width+4]&16,16);
});

test("two delayed movement segments settling together retain their separate travel budgets",t=>{
  const {content,db,account,house,input,live,shiftId}=open(t);
  db.prepare("DELETE FROM object_instances WHERE restaurant_id=?").run(house.id);
  db.prepare("DELETE FROM wall_edges WHERE restaurant_id=?").run(house.id);
  db.prepare("UPDATE floor_cells SET walkable=1 WHERE restaurant_id=?").run(house.id);
  db.prepare("UPDATE shift_presences SET position_x=2.5,position_y=2.5 WHERE character_id=?").run(account.characterId);
  const start=Date.now(),speed=content.walkCellsPerSecond;
  const packet=(elapsed,seq,runs)=>({account,commands:[{
    ...input("move",{seq,runs},Date.now()-start-elapsed),issuedAt:start+elapsed
  }]});
  t.mock.timers.tick(2150);
  const [[east],[south]]=live.resolveFrame(shiftId,[
    packet(1000,60,[[1,0,60]]),packet(2000,120,[[0,1,60]])
  ]);
  assert.equal(east.result.moveSeq,60);
  assert.equal(south.result.moveSeq,120);
  assert.ok(Math.abs(south.result.x-2.5-speed)<1e-6);
  assert.ok(Math.abs(south.result.y-2.5-speed)<1e-6);
  assert.equal(db.prepare("SELECT last_seen_at FROM shift_presences WHERE character_id=?").get(account.characterId).last_seen_at,Date.now());
  // Spend the three startup frames. Neither a stale timestamp nor the
  // settlement delay should grant travel again at the same accepted time.
  live.resolveFrame(shiftId,[packet(1500,123,[[0,0,3]])]);
  const [[burst]]=live.resolveFrame(shiftId,[packet(2000,183,[[1,0,60]])]);
  assert.equal(burst.result.x,south.result.x);
  t.mock.timers.tick(5000);
  const [[stored],[extra]]=live.resolveFrame(shiftId,[
    packet(7150,258,[[-1,0,75]]),packet(7150,318,[[-1,0,60]])
  ]);
  assert.ok(Math.abs(stored.result.x-(burst.result.x-speed*75/60))<1e-6);
  assert.equal(extra.result.x,stored.result.x);
});

test("two walkers share a roster and the second hits the first at their new position",t=>{
  const {content,db,account,house,input,live,shiftId}=open(t,true);
  const {account:second}=signup(db,content,{username:"other_crew",displayName:"Kai",email:"kai@example.invalid",password:randomUUID()+"Ab1!"});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),second.characterId,house.id,house.region_id,"server",Date.now());
  live.join(second,shiftId,{kind:"employee",roleId:"server"});
  db.prepare("DELETE FROM object_instances WHERE restaurant_id=?").run(house.id);
  db.prepare("DELETE FROM wall_edges WHERE restaurant_id=?").run(house.id);
  db.prepare("UPDATE floor_cells SET walkable=1 WHERE restaurant_id=?").run(house.id);
  const place=db.prepare("UPDATE shift_presences SET position_x=?,position_y=4.5 WHERE character_id=?");
  place.run(2.5,account.characterId);
  place.run(5.5,second.characterId);
  const reads=t.mock.method(live,"people");
  t.mock.timers.tick(1200);
  const packet=(actor,dx,age)=>({account:actor,commands:[{
    ...input("move",{seq:60,runs:[[dx,0,60]]},age),issuedAt:Date.now()-age
  }]});
  // Arrival order is deliberately the opposite of movement order.
  const [[west],[east]]=live.resolveFrame(shiftId,[packet(second,-1,0),packet(account,1,10)],false);
  assert.equal(reads.mock.callCount(),1);
  assert.ok(east.result.x>4.4);
  assert.ok(west.result.x-east.result.x>=.8-1e-8);
  assert.ok(west.result.x>5.2);
});

test("shared collision covers both wall faces, openings, nonwalkable tiles, rotated furniture and diagonal sliding",()=>{
  const registry={walkCellsPerSecond:2,furnitureById:new Map([["bench",{width:2,height:1}]])};
  const layout={width:8,height:8,cells:Array.from({length:64},(_,i)=>({x:i%8,y:Math.floor(i/8),walkable:i!==63})),
    walls:[{x:3,y:2,edge:"west",openingType:"window"}],objects:[{definitionId:"bench",x:4,y:4,rotation:90}]};
  const map=collisionMap(layout,registry);
  assert.ok(walk(map,2.5,2.5,1,0,60).x<=2.601);
  assert.ok(walk(map,3.5,2.5,-1,0,60).x>=3.399);
  assert.ok(walk(map,6.5,7.5,1,0,60).x<7);
  assert.ok(walk(map,3.5,5.5,1,0,60).x<=3.8);
  assert.ok(walk(map,5.5,3.5,0,1,60).y>5);
  assert.ok(walk(map,3.5,4.2,1,1,60).y>5);
  layout.walls[0].openingType="door";
  assert.ok(walk(collisionMap(layout,registry),2.5,2.5,1,0,60).x>4);
})

test("sprinting and sliding clear both sides of walls and doorposts without sealing a single-tile doorway",()=>{
  for(const horizontal of [false,true])for(const reverse of [false,true]){
    const wall=(i,openingType)=>({x:horizontal?i:reverse?4:3,y:horizontal?reverse?4:3:i,
      edge:horizontal?(reverse?"north":"south"):(reverse?"west":"east"),openingType});
    const map=collisionMap({width:8,height:8,objects:[],walls:[wall(2,"solid"),wall(3,"door"),wall(4,"window")],
      cells:Array.from({length:64},(_,i)=>({x:i%8,y:i>>3,walkable:true}))},{walkCellsPerSecond:4.8});
    const move=(x,y,dx,dy,n=60)=>{
      if(!horizontal)return walk(map,x,y,dx,dy,n);
      const p=walk(map,y,x,dy,dx,n);
      return {x:p.y,y:p.x};
    };
    assert.ok(move(2.5,2.5,1,0).x<=3.601 && move(5.5,2.5,-1,0).x>=4.399);
    const end=move(2.5,3.23,1,0);
    assert.ok(end.x<4 && Math.hypot(4-end.x,end.y-3)>=.399);
    assert.ok(move(2.5,3.5,1,0).x>5 && move(5.5,3.5,-1,0).x<3);
    const slide=move(3.6,2.1,1,1,12);
    assert.ok(slide.x<=3.601 && slide.y>2.65);
    assert.ok(move(3.95,2.5,-1,0).x<2);
  }
});

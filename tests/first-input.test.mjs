import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {setTimeout as delay} from "node:timers/promises";
import test from "node:test";
import WebSocket from "ws";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService, nextInputTick} from "../dist/server/live-service.js";
import {attachRealtime,timedInputs,movementDeadline} from "../dist/server/realtime.js";

const shift="night";
const command=(id,issuedAt)=>({id,type:"task.claim",shiftId:shift,payload:{taskId:"table",visual:true},issuedAt});
const message=(...commands)=>({type:"commands",sentAt:5000,shiftId:shift,commands});

test("movement spreads between world ticks without extending the final settlement deadline",()=>{
  const slots=new Set();
  for(let received=5150;received<6150;received++){
    const due=movementDeadline(received);
    assert.ok(due>received && due<=received+250);
    assert.ok(due<=nextInputTick(received));
    slots.add(due);
  }
  assert.deepEqual([...slots],[5400,5650,5900,6150]);
});

test("the settlement clock bounds skew, rejects out-of-order actions and keeps late arrivals out of a closed tick",()=>{
  assert.equal(nextInputTick(5149),5150);
  assert.equal(nextInputTick(5150),6150);
  const stamp=(when,received=5050,previous=3000)=>timedInputs(message(command("x",when)),shift,received,previous,true)[0].issuedAt;
  assert.equal(stamp(4100),4100);
  assert.equal(stamp(3900,5075),3925);
  assert.equal(stamp(4100,5080,4750),4750);
  assert.equal(stamp(4999,4970),4970);
  assert.throws(()=>stamp(5002),{status:400});
  assert.throws(()=>stamp(3100),{status:400});
  assert.throws(()=>stamp(4800,4500),{status:400});
  assert.throws(()=>timedInputs(message(command("a",4700),command("b",4600)),shift,5050,0,true),{status:400});
  assert.throws(()=>timedInputs(message(command("a",4700)), "wrong",5050,0,true),{status:400});
  assert.equal(timedInputs(message(command("legacy",4920)),shift,5080,0,false)[0].issuedAt,5080);
});

function read(socket,type) {
  return new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>reject(Error("No "+type)),5000);
    function onData(bytes) {
      const item=JSON.parse(bytes);
      if(item.type!==type && item.type!=="error")return;
      socket.off("message",onData);
      clearTimeout(timer);
      if(item.type==="error")reject(Error(item.error.message));
      else resolve(item);
    }
    socket.on("message",onData);
  });
}

test("compact room updates only split moving objects for opted-in clients",async t=>{
  const reg=loadContent(), db=createDatabase(":memory:",reg);
  const live=new LiveService(db,reg,1,1,false,true,true), server=createHttpServer(db,reg,live);
  const ws=attachRealtime(server,db,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const socket=new WebSocket("ws://127.0.0.1:"+server.address().port+"/v1/realtime");
  t.after(async()=>{
    socket.close();
    await ws.close();
    await new Promise(done=>server.close(done));
    db.close();
  });
  await once(socket,"open");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  const shiftId=live.openShift(house.id,null).id;
  const {account,sessionToken}=signup(db,reg,{username:"walker",email:"walker@example.invalid",displayName:"Walker",password:randomUUID()});
  db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
    .run(randomUUID(),account.characterId,house.id,house.region_id,"cook",Date.now());
  live.join(account,shiftId,{kind:"employee",roleId:"cook"});
  socket.send(JSON.stringify({type:"auth",token:sessionToken}));
  await read(socket,"ready");
  const subscribe=async options=>{
    socket.send(JSON.stringify({type:"subscribe",shiftId,...options}));
    const {data}=await read(socket,"snapshot");
    assert.ok(data.layout.collision);
    assert.equal(data.liveLayout,undefined);
  };
  const state=live.snapshot(shiftId);
  const frame=async()=>{
    const received=read(socket,"snapshot");
    live.emit("snapshot",shiftId,state);
    return (await received).data;
  };
  await subscribe({compact:true,liveLayout:true});
  state.layout.restroomTrip={guest:"walking"};
  state.layout.restroomTrips=[{guest:"walking",stallIndex:0},{guest:"washing",stallIndex:1}];
  state.layout.impacts=[{x:3,y:1}];
  const moving=await frame();
  assert.equal(moving.layout,undefined);
  for(const key of ["crewPositions","tools","impacts","restroomTrip","restroomTrips"])
    assert.deepEqual(moving.liveLayout[key],JSON.parse(JSON.stringify(state.layout[key])));
  const size=data=>Buffer.byteLength(JSON.stringify(data));
  assert.ok(size(moving.liveLayout)<size(state.layout));
  t.diagnostic(`Moving frame sends ${size(moving.liveLayout)} bytes of room data instead of ${size(state.layout)}`);
  delete state.layout.restroomTrip;
  state.layout.restroomTrips=[];
  state.layout.impacts=[];
  const cleared=await frame();
  assert.equal(cleared.layout,undefined);
  assert.ok(!("restroomTrip" in cleared.liveLayout));
  assert.deepEqual(cleared.liveLayout.restroomTrips,[]);
  assert.deepEqual(cleared.liveLayout.impacts,[]);
  await subscribe({compact:true,liveLayout:true});
  const collision=state.layout.collision;
  state.layout.collision={changed:true};
  // Simulate a renderer stalled on a cold shader compilation. A missed
  // periodic update must neither disconnect nor advance the layout cache.
  const backlog=t.mock.getter(WebSocket.prototype,"bufferedAmount",()=>2*1024*1024);
  const views=t.mock.method(live,"view");
  live.emit("snapshot",shiftId,state);
  assert.equal(views.mock.callCount(),0);
  backlog.mock.restore();
  views.mock.restore();
  state.layout.impacts=[{x:1,y:4}];
  const fresh=await frame();
  assert.deepEqual(fresh.layout.impacts,[{x:1,y:4}]);
  assert.deepEqual(fresh.layout.collision,{changed:true});
  await subscribe({compact:true});
  state.layout.collision=collision;
  state.layout.restroomTrip={guest:"walking"};
  assert.deepEqual((await frame()).layout.restroomTrip,{guest:"walking"});
  const unchanged=await frame();
  assert.equal(unchanged.layout,undefined);
  assert.equal(unchanged.liveLayout,undefined);
  await subscribe({liveLayout:true});
  assert.ok((await frame()).layout.collision);
  // A replacement connection can finish authenticating before the previous
  // transport's close arrives. Only the last close may release the job.
  const replacement=new WebSocket(socket.url);
  t.after(()=>replacement.terminate());
  await once(replacement,"open");
  replacement.send(JSON.stringify({type:"auth",token:sessionToken}));
  await read(replacement,"ready");
  replacement.send(JSON.stringify({type:"subscribe",shiftId,compact:true}));
  assert.ok((await read(replacement,"snapshot")).data.layout);
  const departed=t.mock.method(live,"leave");
  socket.close();
  await once(socket,"close");
  replacement.send(JSON.stringify({type:"subscribe",shiftId,compact:true}));
  assert.ok((await read(replacement,"snapshot")).data.presences.some(p=>p.characterId===account.characterId));
  assert.equal(departed.mock.callCount(),0);
  const released=once(live,"snapshot");
  replacement.close();
  const [,empty]=await released;
  assert.equal(departed.mock.callCount(),1);
  assert.equal(empty.presences.length,0);
});

test("looking around is optional and relays only the authenticated worker's pose without moving them",async t=>{
  const reg=loadContent(), db=createDatabase(":memory:",reg);
  const live=new LiveService(db,reg,1,1,false,true,true), server=createHttpServer(db,reg,live);
  const ws=attachRealtime(server,db,live), sockets=[];
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(async()=>{
    for(const socket of sockets)socket.close();
    await ws.close();
    await new Promise(done=>server.close(done));
    db.close();
  });
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  const shiftId=live.openShift(house.id,null).id;
  const ids=[];
  for(const [i,role] of ["chef","cook","server"].entries()){
    const username="observer_"+i;
    const {account,sessionToken}=signup(db,reg,{username,email:username+"@example.invalid",displayName:username,password:randomUUID()});
    ids.push(account.characterId);
    db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,house.id,house.region_id,role,Date.now());
    live.join(account,shiftId,{kind:"employee",roleId:role});
    const socket=new WebSocket("ws://127.0.0.1:"+server.address().port+"/v1/realtime");
    sockets.push(socket);
    await once(socket,"open");
    socket.send(JSON.stringify({type:"auth",token:sessionToken,look:i<2}));
    assert.equal((await read(socket,"ready")).look,i<2?true:undefined);
    socket.send(JSON.stringify({type:"subscribe",shiftId}));
    await read(socket,"snapshot");
  }
  const before=structuredClone(live.snapshot(shiftId).presences);
  const counts=[0,0,0];
  sockets.forEach((socket,i)=>socket.on("message",bytes=>{if(JSON.parse(bytes).type==="look")counts[i]++;}));
  const incoming=read(sockets[1],"look");
  const send=overrides=>sockets[0].send(JSON.stringify({type:"look",shiftId,characterId:ids[1],yaw:.4,pitch:-.2,...overrides}));
  send({shiftId:"another"});
  send({pitch:"not a number"});
  send({yaw:42});
  send({});
  assert.deepEqual(await incoming,{type:"look",shiftId,characterId:ids[0],yaw:.4,pitch:-.2});
  const frames=sockets.map(s=>read(s,"snapshot"));
  const after=live.snapshot(shiftId);
  live.emit("snapshot",shiftId,after);
  await Promise.all(frames);
  assert.deepEqual(counts,[0,1,0]);
  assert.deepEqual(after.presences,before);
});

test("two sockets contest tickets on the real 1 Hz host, ordered by click rather than packet arrival",{timeout:12000},async t=>{
  const reg=loadContent(), db=createDatabase(":memory:",reg);
  const live=new LiveService(db,reg,1,1,false,true), server=createHttpServer(db,reg,live);
  const ws=attachRealtime(server,db,live), sockets=[];
  live.start(false);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(async()=>{
    for(const s of sockets)s.close();
    await ws.close();
    await new Promise(done=>server.close(done));
    live.stop();
    db.close();
  });
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  const shiftId=live.openShift(house.id,null).id;
  const ids=[];
  for(const [i,role] of ["chef","cook"].entries()) {
    const username="actor_"+i;
    const {account,sessionToken}=signup(db,reg,{username,email:username+"@example.invalid",displayName:username,password:randomUUID()});
    ids.push(account.characterId);
    db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,house.id,house.region_id,role,Date.now());
    const pushed=[];
    const capture=id=>pushed.push(id);
    live.on("snapshot",capture);
    const welcome=live.join(account,shiftId,{kind:"employee",roleId:role});
    live.off("snapshot",capture);
    assert.ok(welcome.snapshot.presences.some(p=>p.characterId===account.characterId));
    assert.deepEqual(pushed,[],"other players receive arrivals at the scheduled broadcast");
    const s=new WebSocket("ws://127.0.0.1:"+server.address().port+"/v1/realtime");
    sockets.push(s);
    await once(s,"open");
    s.send(JSON.stringify({type:"auth",token:sessionToken,clocked:true,clientSentMs:42}));
    const ready=await read(s,"ready");
    assert.equal(ready.clientSentMs,42);
    assert.equal(ready.tickMs,1000);
    s.send(JSON.stringify({type:"subscribe",shiftId,compact:true}));
    assert.ok((await read(s,"snapshot")).data.layout.collision);
  }
  // Begin just after a real tick. Both clients have seen the same tickets.
  const first=live.createTask(shiftId,"chef-plate-inspection",null,null,{},999);
  const second=live.createTask(shiftId,"chef-plate-inspection",null,null,{},998);
  await Promise.all(sockets.map(s=>read(s,"snapshot")));
  const action=(taskId,issuedAt,type="task.claim")=>({id:randomUUID(),type,shiftId,issuedAt,payload:{taskId,visual:true}});
  const time=Date.now();
  const slowClicks=[action(first,time),action(first,time+110,"task.release"),action(second,time+180)];
  const fastClicks=[action(first,time+45),action(second,time+140)];
  const owner=id=>db.prepare("SELECT claimed_by_character_id FROM service_tasks WHERE id=?").get(id).claimed_by_character_id;
  await delay(350);
  const pending=sockets.map(s=>read(s,"commands.ack"));
  const send=(s,commands)=>s.send(JSON.stringify({type:"commands",shiftId,sentAt:Date.now(),commands}));
  send(sockets[1],fastClicks);
  // A lost room baseline does not alter the first cook's original click.
  const refresh=read(sockets[0],"snapshot");
  sockets[0].send(JSON.stringify({type:"subscribe",shiftId,compact:true}));
  assert.ok((await refresh).data.layout.collision);
  await delay(45);
  assert.equal(owner(first),null,"no award before settlement");
  send(sockets[0],slowClicks);
  const [slow,fast]=await Promise.all(pending);
  assert.equal(slow.serverTime,fast.serverTime);
  assert.ok(Number.isInteger(slow.serverMs)&&slow.serverMs>=0);
  for(const reply of [slow,fast]){
    assert.ok(Number.isInteger(reply.overrunMs)&&reply.overrunMs>=0&&reply.overrunMs<=reply.serverMs);
  }
  assert.ok(fast.serverMs>=slow.serverMs+20,"timing covers the earlier packet's extra wait for settlement");
  assert.ok(slow.replies[0].result.claimed);
  assert.ok(slow.replies[1].result.released);
  assert.equal(fast.replies[0].error.status,409);
  assert.ok(fast.replies[1].result.claimed,"a rejected claim cannot block a different ticket");
  assert.equal(slow.replies[2].error.status,409,"the earlier packet does not win all races");
  assert.equal(owner(first),null);
  assert.equal(owner(second),ids[1]);
  const settled=read(sockets[0],"commands.ack");
  send(sockets[0],[action(second,Date.now()-250)]);
  assert.equal((await settled).replies[0].error.status,409,"a settled award cannot be rewound");
  assert.equal(owner(second),ids[1]);
});

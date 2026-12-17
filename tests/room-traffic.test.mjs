import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {setTimeout as wait} from "node:timers/promises";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {signup} from "../dist/server/auth.js";
import {LiveService} from "../dist/server/live-service.js";
import {Capacity,capacity} from "../dist/server/capacity.js";
import {attachRealtime} from "../dist/server/realtime.js";
import {StaffPackets} from "../dist/server/staff-packets.js";
import {createServer} from "node:http";
import {on,once} from "node:events";
import {gunzipSync} from "node:zlib";
import WebSocket from "ws";
import {occupants,sightLines,RoomTraffic,diningRoom,dinerView} from "../dist/server/room-traffic.js";

const employee=(characterId,x=1)=>({characterId,kind:"employee",x,y:1});
const frame=(...presences)=>({layout:{objects:[]},parties:[],presences});

test("staff gzip keeps the exact filtered view, including private check-ins, permissions and multibyte notes",()=>{
  const batch=new StaffPackets();
  const shared={dutySlots:[],hostStand:{tables:Array.from({length:90},(_,i)=>({label:"Café "+i,section:i%3}))},
    parties:[{id:"one",canCheckIn:true}],shift:{id:"house",version:3}};
  function check(view,compressed=true,max=2*1024*1024){
    const bytes=batch.encode(view,max);
    assert.equal(Buffer.isBuffer(bytes),compressed);
    // A normal gzip decoder checks the CRC and size. The bytes on either
    // side of the block boundary may include non-ASCII text.
    const decoded=JSON.parse(compressed?gunzipSync(bytes):bytes);
    assert.deepEqual(decoded,JSON.parse(JSON.stringify({type:"snapshot",data:view})));
  }
  check({...shared,social:{messages:["Lunch at José’s? 🍲"]},posChecks:[{amount:950}]});
  check({...shared,social:{messages:["Договорились"]},tasks:[{id:"private",challenge:{line:"tea"}}]});
  check({...shared,parties:[{id:"one",canCheckIn:false,checkInRequest:"water"}]});
  check({...shared,hostStand:{...shared.hostStand,blocked:[1]},checkSpots:[{id:"2"}]});
  check({...shared,managerFloor:{staff:["shop"]},posChecks:undefined});
  check({...shared,shift:{...shared.shift,lightLevel:0.25}},false,64);
  check({parties:[],dutySlots:[],shift:{id:"house"}},false);
});

test("unpublished roster changes do not survive a skipped or refreshed staff subscription",()=>{
  const room=new RoomTraffic(),peer={},view=frame(employee("A"),employee("B"));
  view.dutySlots=[];
  view.hostStand={tables:[{note:"seat".repeat(650)}]};
  view.shift={id:"room"};
  room.join(peer,view,"A",true);
  const next=()=>{
    const packet=new StaffPackets().encode(room.project(peer,view,true),2*1024*1024);
    return JSON.parse(gunzipSync(packet)).data;
  };
  room.refresh(view);
  const old=next();
  room.refresh(view); // Receiver is backlogged, skip the whole send.
  view.hostStand.tables[0].note="closed".repeat(650);
  view.presences=[employee("A",3),employee("C")];
  room.refresh(view);
  const fresh=next();
  assert.equal(fresh.rosterRemoved,undefined);
  assert.deepEqual(fresh.presences.map(p=>p.characterId),["A","C"]);
  assert.notEqual(fresh.presences[1].poseKey,old.presences[1].poseKey);
  assert.equal(fresh.hostStand.tables[0].note,view.hostStand.tables[0].note);
  room.refresh(view);
  assert.deepEqual(next().rosterRemoved,[]);
  room.join(peer,view,"A",true);
  room.refresh(view);
  assert.equal(next().rosterRemoved,undefined);
  room.close();
});

test("seated observers see nearby workers, with a hard bound even in a packed corner",()=>{
  const data=frame(...Array.from({length:30},(_,i)=>employee("e"+i,3+i/10)),
    ...Array.from({length:270},(_,i)=>({...employee("v"+i,300),kind:"guest"})));
  data.layout.objects=[{id:"table",x:1,y:0,width:2,height:2}];
  data.parties=data.presences.slice(30).map(p=>({guestCharacterId:p.characterId,tableObjectId:"table",state:"dining"}));
  const people=occupants(data),peers=sightLines(people);
  assert.equal(people[30].x,2);
  assert.equal(peers.size,300);
  for(const [id,ids] of peers){
    assert.equal(ids.length,16);
    assert.ok(!ids.includes(id));
    assert.ok(ids.slice(0,8).every(i=>i.startsWith("e")));
    if(id.startsWith("v"))assert.ok(ids.every(i=>i.startsWith("e")));
  }
  data.parties[0].state="waiting";
  assert.deepEqual(sightLines(occupants(data)).get("v0"),[]);
});

test("snapshot differences recover after a skipped tick, a departure and a new subscription",()=>{
  const room=new RoomTraffic(),a=frame(employee("A"),employee("B")),b=frame(employee("A",2),employee("B"));
  room.join(1,a,"A",true);
  room.refresh(a);
  assert.equal(room.project(1,a),a);
  room.refresh(b);
  assert.deepEqual(room.project(1,b).presences,[employee("A",2)]);
  const c=frame(employee("A",2));
  room.refresh(c);
  assert.deepEqual(room.project(1,c),{...c,presences:[],rosterRemoved:["B"]});
  room.refresh(a);
  room.refresh(b);
  assert.equal(room.project(1,b),b);
  room.leave(1,"A");
  room.join(1,a,"A",true);
  room.refresh(a);
  assert.equal(room.project(1,a),a);
  room.close();
});

test("public dining rows retain order and restart after slow receivers or a layout change",()=>{
  const room=new RoomTraffic();
  const state={...frame(employee("A")),parties:[{id:"one",order:{main:"tea"}},{id:"two"}],dutySlots:[{id:"s"}]};
  for(const id of [1,2])room.join(id,state,"A",true);
  room.refresh(state);
  for(const id of [1,2])assert.deepEqual(room.diningPatch(id,state),{generation:1});
  state.parties[0].order.main="cake";
  room.refresh(state);
  assert.deepEqual(room.diningPatch(1,state),{base:1,generation:2,parties:[state.parties[0],null],dutySlots:[null]});
  state.parties.shift();
  room.refresh(state);
  assert.deepEqual(room.diningPatch(1,state),{base:2,generation:3,parties:[state.parties[0]],dutySlots:[null]});
  assert.deepEqual(room.diningPatch(2,state),{generation:3});
  room.refresh(state);
  room.refresh(state);
  assert.deepEqual(room.diningPatch(1,state),{generation:5});
  room.close();
});

test("compact looks are tied to the delivered roster, including after a slot is reused",()=>{
  const room=new RoomTraffic();
  const a=frame(employee("A"),employee("B")),b=frame(employee("B"),employee("C"));
  room.join(1,a,"B",true);
  room.refresh(a);
  const angles=[["A",1.123456,-.12342]];
  assert.equal(room.poses(1,angles),undefined);
  const first=room.project(1,a,true);
  assert.deepEqual(room.poses(1,angles),[first.presences[0].poseKey,11235,-1234]);
  assert.ok(!("poseKey" in a.presences[0]));
  room.refresh(b);
  assert.equal(room.poses(1,[["B",0,0]]),undefined);
  const update=room.project(1,b,true);
  assert.deepEqual(update.rosterRemoved,["A"]);
  assert.equal(room.poses(1,angles),undefined);
  assert.ok(!first.presences.some(row=>row.poseKey===update.presences[0].poseKey));
  assert.deepEqual(room.poses(1,[["B",0,0]]),[first.presences[1].poseKey,0,0]);
  b.presences[0].x++;
  b.presences[1].roleId="chef";
  room.refresh(b);
  const changes=room.project(1,b,true).presences;
  assert.equal(changes[0].x,b.presences[0].x);
  assert.equal(changes[0].poseKey,first.presences[1].poseKey);
  assert.ok(!("characterId" in changes[0]));
  assert.equal(changes[1].characterId,"C");
  assert.equal(changes[1].roleId,"chef");
  room.close();
});

test("glances coalesce, ignore departed senders and throttle guest motion only",async()=>{
  const data=frame(employee("A"),employee("B"),{...employee("C"),kind:"guest"},employee("D"));
  const room=new RoomTraffic();
  for(const p of data.presences)room.join(p.characterId,data,p.characterId,true);
  const seen=[];
  const glance=(id,x)=>room.look(id,[id,x,0],x*10,s=>s==="D"?undefined:s,(peer,angles)=>{if(peer==="A")seen.push(...angles);});
  for(const id of ["B","C","D"]){glance(id,1);glance(id,2);}
  await wait(140);
  assert.deepEqual(seen,[["B",2,0],["C",1,0]]);
  room.close();
});

function diningPair(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  const region="us-mid-atlantic";
  const [other,venue]=live.listRestaurants(region).filter(r=>r.isNpc);
  let shift;
  const visitors=["June","April"].map(username=>{
    const {account,sessionToken}=signup(db,reg,{username,displayName:username,email:username+"@example.invalid",password:randomUUID()});
    const id=account.characterId;
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),id,other.id,region,"server",Date.now());
    shift??=live.visitNpc(venue.id,account).id;
    const {partyId}=live.join(account,shift,{kind:"guest",partySize:1});
    return {id,partyId,sessionToken};
  });
  return {db,live,shift,visitors};
}

test("the shared room omits private choices, receipts and messages while a real visit retains them",t=>{
  const {db,live,shift,visitors}=diningPair(t);
  t.after(()=>{live.stop();db.close();});
  const state=live.snapshot(shift);
  const common=diningRoom(db,{...state,visit:{balance:456},social:{secret:true},vitals:{secret:true}});
  for(const key of ["visit","social","vitals"])assert.ok(!(key in common));
  for(const t of common.tasks)assert.ok(!t.challenge && !t.context.senseRoll && !t.context.panAt);
  for(const {id,partyId} of visitors){
    const own=dinerView(live,state,id).data;
    const full=live.view(state,id);
    assert.deepEqual(own.visit,full.visit);
    assert.deepEqual(own.social,full.social);
    assert.equal(own.visit.partyId,partyId);
    assert.deepEqual(own.parties.map(p=>p.id),[partyId]);
    assert.ok(own.tasks.every(t=>t.partyId===partyId));
    assert.ok(!("canReorder" in common.parties.find(p=>p.id===partyId).order));
  }
});

test("a slow dining socket keeps receipts and recovers privately while another receives continuous deltas",{timeout:12000},async t=>{
  const {db,live,shift,visitors}=diningPair(t);
  const server=createServer(),channel=attachRealtime(server,db,live),sockets=[];
  t.after(async()=>{
    for(const socket of sockets)socket.terminate();
    await channel.close();
    await new Promise(resolve=>server.close(resolve));
    live.stop();
    db.close();
  });
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const connect=async visitor=>{
    const socket=new WebSocket("ws://127.0.0.1:"+server.address().port+"/v1/realtime");
    sockets.push(socket);
    const messages=on(socket,"message",{signal:t.signal});
    const read=async type=>{
      const {value:[bytes,binary]}=await messages.next();
      const packet=JSON.parse(binary?gunzipSync(bytes):bytes);
      assert.equal(packet.type,type);
      return packet;
    };
    const send=data=>socket.send(JSON.stringify(data));
    await once(socket,"open");
    send({type:"auth",token:visitor.sessionToken});
    await read("ready");
    send({type:"subscribe",shiftId:shift,dining:true,diningRows:true,gzip:true,compact:true,liveLayout:true,roster:true});
    assert.equal((await read("snapshot")).data.visit.partyId,visitor.partyId);
    return {send,read,async pair(){
      const room=await read("dining"),personal=await read("diner");
      assert.equal(room.data.serverTime,personal.serverTime);
      assert.equal(personal.data.visit.partyId,visitor.partyId);
      assert.ok(!room.data.social && !room.data.visit);
      return {room:room.data,own:personal.data};
    }};
  };
  const [slow,other]=await Promise.all(visitors.map(connect));
  live.emitSnapshot(shift);
  for(const c of [slow,other])assert.equal((await c.pair()).room.generation,1);
  // Simulate the exact server-side high-water mark for just one recipient.
  const pressure=t.mock.getter(WebSocket.prototype,"bufferedAmount",function(){
    return this.account?.characterId===visitors[0].id?65536:0;
  });
  capacity.sample(db,1);
  slow.send({type:"commands",shiftId:shift,commands:[{id:"mute",type:"social.mute",shiftId:shift,
    payload:{targetId:visitors[1].id,muted:true}}]});
  const ack=await slow.read("commands.ack");
  assert.equal(ack.replies[0].result.muted,true);
  assert.equal((await other.pair()).room.base,1);
  const summary=capacity.sample(db,1);
  assert.equal(summary.maxBufferedBeforeSnapshot,65536);
  assert.equal(summary.bytes.backlogSkips,1);
  pressure.mock.restore();
  live.emitSnapshot(shift);
  const fresh=await slow.pair(),delta=await other.pair();
  assert.equal(fresh.room.generation,3);
  assert.equal(fresh.room.base,undefined);
  assert.equal(fresh.room.rosterRemoved,undefined);
  assert.ok(fresh.room.parties.every(Boolean));
  assert.equal(delta.room.base,2);
  assert.deepEqual(fresh.own.social.mutedIds,[visitors[1].id]);
  assert.deepEqual(delta.own.social.mutedIds,[]);
  live.emitSnapshot(shift);
  for(const c of [slow,other])assert.equal((await c.pair()).room.base,3);
});

test("arrivals preserve nearest-door order, skip occupied tiles and read furniture once",t=>{
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close();});
  const house="rr-harbor-light";
  const {account}=signup(db,reg,{username:"Arrival",displayName:"Arrival",email:"entry@example.invalid",password:randomUUID()});
  const shift=live.openShift(house,null).id;
  const doors=db.prepare(`SELECT DISTINCT grid_x+.5 x,grid_y+.5 y FROM wall_edges
    WHERE restaurant_id=? AND opening_type IN ('door','service-door','arch')`).all(house);
  const rank=p=>Math.min(...doors.map(d=>Math.abs(d.x-p.x)+Math.abs(d.y-p.y)));
  const cells=db.prepare("SELECT grid_x+.5 x,grid_y+.5 y FROM floor_cells WHERE restaurant_id=? AND walkable=1")
    .all(house).map(({x,y})=>({x,y})).sort((a,b)=>rank(a)-rank(b)||a.y-b.y||a.x-b.x);
  const first=cells.find(p=>!live.collides(house,p.x,p.y));
  const second=cells.find(p=>p!==first&&!live.collides(house,p.x,p.y));
  db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,position_x,position_y,joined_at,last_seen_at)
    VALUES(?,?,'guest',?,?,?,?)`).run(shift,account.characterId,first.x,first.y,Date.now(),Date.now());
  const reads=t.mock.method(live,"obstacles");
  assert.deepEqual(live.findSafeSpawn(house,"next"),second);
  assert.equal(reads.mock.callCount(),1);
  assert.deepEqual(live.findSafeSpawn(house,account.characterId),first);
  db.prepare("UPDATE floor_cells SET walkable=0 WHERE restaurant_id=?").run(house);
  assert.throws(()=>live.findSafeSpawn(house,"next"),{status:409});
});

test("capacity windows flag degraded service without retaining accounts or prior samples",t=>{
  const reg=loadContent(),db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const metrics=new Capacity();
  const stages={view:180,compress:34};
  metrics.tick(530,87,stages);
  stages.view=0;
  metrics.tick(245,40,{view:100,compress:49});
  metrics.beforeSnapshot(1048576);
  metrics.beforeSnapshot(0);
  for(let i=0;i<100;i++)metrics.receipt(true,i);
  metrics.http(600,503,25);
  metrics.receipt(false,1234);
  metrics.receipt(false,255,true);
  metrics.inputBatch(13.5);
  metrics.network("wsOut",16384);
  metrics.network("backlogSkips",1);
  const first=metrics.sample(db,1);
  for(const key of ["slow-receivers","tick-budget","event-loop-stall","slow-http","server-errors"])assert.ok(first.flags.includes(key));
  assert.equal(first.tick.meanStagesMs.view,140);
  assert.equal(first.receiptMs.actions.p95Ms,1234);
  assert.equal(first.receiptMs.quickActions.p95Ms,255);
  assert.equal(first.inputBatchMs.maxMs,13.5);
  assert.ok(first.flags.includes("slow-actions"));
  assert.equal(first.maxBufferedBeforeSnapshot,1048576);
  assert.deepEqual(first.tick.worstTickStagesMs,{view:180,compress:34});
  assert.equal(first.receiptMs.movement.maxMs,99);
  assert.equal(first.receiptMs.movement.p95Ms,94);
  assert.equal(first.receiptMs.movement.p99Ms,98);
  assert.ok(first.flags.includes("late-receipts"));
  assert.equal(first.bytes.httpIn,25);
  assert.equal(first.bytes.wsOut,16384);
  const next=metrics.sample(db,1);
  assert.equal(next.tick.samples,0);
  assert.equal(next.inputBatchMs.samples,0);
  assert.equal(next.receiptMs.quickActions.samples,0);
  assert.ok(!next.flags.includes("slow-actions"));
  assert.equal(next.tick.p95Ms,0);
  assert.equal(next.tick.p99Ms,0);
  assert.deepEqual(next.tick.worstTickStagesMs,{});
  assert.equal(next.maxBufferedBeforeSnapshot,0);
  assert.equal(next.bytes.wsOut,0);
  assert.equal(next.http.samples,0);
  assert.ok(!next.flags.includes("server-errors")&&!next.flags.includes("slow-receivers"));
});

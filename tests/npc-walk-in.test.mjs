import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {recordEstimate,regionalMarket} from "../dist/server/market.js";
import {PREP_MS} from "../dist/server/shift-prep.js";

const reg=loadContent(),region="us-mid-atlantic";
async function fixture(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true);
  const server=createHttpServer(db,reg,live);
  t.after(()=>{server.close();live.stop();db.close();});
  live.start();
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const register=username=>signup(db,reg,{username,displayName:username,email:username+"@example.invalid",password:randomUUID()+"9A"});
  const guest=register("WalkInPat"),worker=register("HouseSam");
  async function api(user,path,body,code=200){
    const headers={"Content-Type":"application/json"};
    if(user)headers.Authorization="Bearer "+user.sessionToken;
    const res=await fetch("http://127.0.0.1:"+server.address().port+"/v1/"+path,
      {method:body?"POST":"GET",headers,body:JSON.stringify(body)});
    const result=await res.json();
    assert.equal(res.status,code,path+" "+JSON.stringify(result.error));
    return result;
  }
  const list=async()=>(await api(guest,"regions/"+region+"/restaurants")).restaurants;
  const [home,other]=await list();
  const apply=(who,house)=>api(who,"restaurants/"+house.id+"/apply",{roleId:house.jobOpenings[0]},201);
  const visit=(house,code=201,user=guest)=>api(user,"restaurants/"+house+"/visit",{partySize:2},code);
  const join=(id,code=200,user=guest)=>api(user,"shifts/"+id+"/join",{kind:"guest",roleId:"",partySize:2},code);
  const leave=id=>api(guest,"shifts/"+id+"/leave",{});
  const open=async()=>{
    await apply(worker,home);
    const shift=await api(worker,"restaurants/"+home.id+"/shifts",{},201);
    // An empty NPC shift retires after 90 seconds, before five-minute prep
    // finishes. Keep the hire on duty when the simulated clock advances.
    await api(worker,"shifts/"+shift.id+"/join",{kind:"employee",roleId:home.jobOpenings[0]});
    return shift;
  };
  return {db,live,guest,worker,api,list,home,other,apply,visit,join,leave,open};
}

test("a walk-in requires authentication and active local employment, and cannot open a player venue",async t=>{
  const {db,guest,home,other,apply,visit,api}=await fixture(t);
  await visit(home.id,401,null);
  await visit(home.id,403);
  await apply(guest,other);
  const remote=db.prepare("SELECT id FROM restaurants WHERE region_id<>? AND is_npc=1 LIMIT 1").get(region);
  await visit(remote.id,403);
  const player=db.prepare("SELECT id FROM restaurants WHERE region_id=? AND id NOT IN (?,?) LIMIT 1").get(region,home.id,other.id);
  db.prepare("UPDATE restaurants SET is_npc=0 WHERE id=?").run(player.id);
  await visit(player.id,403);
  await api(guest,"character/quit-job",{});
  await visit(home.id,403);
  assert.equal(db.prepare("SELECT count(*) n FROM service_shifts").get().n,0);
});

test("the first walk-in can start an empty district but its shift ID does not grant guest access",async t=>{
  const {db,guest,worker,home,other,apply,visit,join,leave,list,api}=await fixture(t);
  await apply(guest,other);
  assert.ok((await list()).every(h=>!h.liveShift));
  const {id}=await visit(home.id);
  await join(id,401,null);
  await join(id,403,worker);
  const remote=db.prepare("SELECT region_id region FROM restaurants WHERE region_id<>? AND is_npc=1 LIMIT 1").get(region);
  const [job]=(await api(worker,"regions/"+remote.region+"/restaurants")).restaurants;
  await apply(worker,job);
  await join(id,403,worker);
  assert.equal((await join(id)).restaurantId,home.id);
  assert.equal(db.prepare("SELECT count(*) n FROM shift_presences").get().n,1);
  await leave(id);
  assert.ok((await list()).every(h=>!h.liveShift));
});

test("an NPC hire's prep blocks both visit paths, then guests join the active shift directly",async t=>{
  const {db,live,guest,worker,home,other,apply,visit,join,leave,open,api,list}=await fixture(t);
  await apply(guest,other);
  const shift=await open();
  assert.equal(shift.prepUntil,Date.now()+PREP_MS);
  t.mock.timers.tick(PREP_MS-1);
  live.heartbeat(worker.account,shift.id);
  live.tick();
  await visit(home.id,409);
  await join(shift.id,409);
  assert.equal(db.prepare("SELECT count(*) n FROM parties").get().n,0);
  t.mock.timers.tick(1);
  live.tick();
  const active=(await list()).find(h=>h.id===home.id);
  assert.equal(active.serving,true);
  assert.equal((await join(active.liveShift.id)).shiftId,shift.id);
  assert.equal((await visit(home.id)).id,shift.id,"a stale map must not open another service");
  await leave(shift.id);
  assert.equal((await api(guest,"restaurants/"+home.id)).liveShift.id,shift.id,"the employee is still working");
  assert.equal(db.prepare("SELECT count(*) n FROM service_shifts").get().n,1);
});

test("last seating blocks new NPC walk-ins and direct arrivals while seated guests can reconnect",async t=>{
  const {db,live,guest,worker,home,other,apply,visit,join,list}=await fixture(t);
  await apply(guest,other);
  await apply(worker,home);
  const {id}=await visit(home.id);
  // A visit opens the shift but only joining keeps it alive. An empty
  // NPC shift retires after 90 seconds on the next service tick.
  const prior=await join(id);
  t.mock.timers.tick(30*60_000-1);
  live.heartbeat(guest.account,id);
  live.tick();
  const active=(await list()).find(h=>h.id===home.id);
  assert.equal(active.lastSeatingReached,false);
  assert.equal((await visit(home.id,201,worker)).id,id);
  t.mock.timers.tick(1);
  const finishing=(await list()).find(h=>h.id===home.id);
  assert.equal(finishing.liveShift.id,id);
  assert.equal(finishing.serving,true);
  assert.equal(finishing.lastSeatingReached,true);
  await visit(home.id,409);
  await join(id,409,worker);
  assert.equal((await join(id)).partyId,prior.partyId);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM parties WHERE service_shift_id=? AND party_kind='player'").get(id).n,1);
});

test("a table for two turns an idle rival live, then the last guest's departure returns it to estimates",async t=>{
  const {db,live,guest,worker,other,apply,visit,join,leave,open,list}=await fixture(t);
  await apply(guest,other);
  // A real nearby shift keeps the neighborhood competition active after the visit.
  const anchor=await open();
  t.mock.timers.tick(PREP_MS);
  live.heartbeat(worker.account,anchor.id);
  // Settle the opening arrival pulse before measuring estimates. The
  // neighborhood may already have sent an NPC party to this same rival.
  live.tick();
  const market=()=>regionalMarket(db,reg,region,Date.now(),true);
  const initial=market();
  const rival=initial.places.find(h=>h.estimated && h.id!==other.id).id;
  const prior=initial.estimated.get(rival)??0;
  const listing=async()=>(await list()).find(h=>h.id===rival);
  assert.ok(recordEstimate(db,region,rival,2,Date.now()));
  const idle=await listing();
  assert.equal(idle.liveShift,null);
  assert.equal(idle.serving,false);
  assert.equal(idle.market.estimatedCovers,prior+2);
  assert.equal(idle.market.covers,0);
  const {id}=await visit(rival);
  // Read regional totals and the neighboring opening queue from the same
  // response. A service tick can run before the HTTP promise resolves.
  const otherCovers=venues=>venues.reduce((n,h)=>h.id===rival?n:n+h.market.covers+h.market.estimatedCovers,0);
  const beforeList=await list();
  const active=beforeList.find(h=>h.id===rival);
  assert.equal(active.liveShift.id,id);
  assert.equal(active.serving,true);
  assert.equal(market().places.find(h=>h.id===rival).estimated,false);
  assert.equal(db.prepare("SELECT count(*) n FROM shift_presences WHERE service_shift_id=?").get(id).n,0);
  const seated=await join(id);
  assert.equal(seated.kind,"guest");
  assert.equal(seated.restaurantId,rival);
  assert.equal(db.prepare("SELECT size FROM parties WHERE id=? AND guest_character_id=?")
    .get(seated.partyId,guest.account.characterId).size,2);
  assert.equal((await join(id)).partyId,seated.partyId);
  await leave(id);
  assert.equal((await listing()).liveShift,null);
  assert.equal(market().places.find(h=>h.id===rival).estimated,true);
  assert.ok(recordEstimate(db,region,rival,3,Date.now()));
  const afterList=await list();
  const after=afterList.find(h=>h.id===rival);
  assert.equal(after.market.estimatedCovers,prior+5);
  assert.equal(after.market.covers,active.market.covers);
  assert.equal(after.market.remaining,active.market.remaining-3-(otherCovers(afterList)-otherCovers(beforeList)));
});

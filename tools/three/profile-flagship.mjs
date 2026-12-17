// Build the server, then run node tools/three/profile-flagship.mjs [ticks] [replay.json].
// Disposable peak-occupancy fixture. Optional --paired adds a loopback client.
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mock} from "node:test";
import {writeFileSync} from "node:fs";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {diningTables} from "../../dist/server/floor-visits.js";
import {getFurnitureEffects} from "../../dist/server/layout-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {snapshotPacket} from "../../dist/server/realtime.js";
import {serverTiming} from "../../dist/server/server-timing.js";
import {PREP_MS} from "../../dist/server/shift-prep.js";

const ticks=Number(process.argv[2]??30);
assert.ok(Number.isInteger(ticks) && ticks>=1,"Pass a positive integer tick count.");
const stats=values=>{
  const sorted=[...values].sort((a,b)=>a-b);
  const percentile=p=>+sorted[Math.ceil(p*sorted.length)-1].toFixed(2);
  return {median:percentile(.5),p95:percentile(.95),max:percentile(1)};
};

// Query once after timing. A fast tick may still be starving a whole stage
// of service. Include private tasks omitted from the manager's public queue.
function serviceStats(db,shift,start,frame){
  const tasks=db.prepare(`WITH work AS (
      SELECT state,created_at,completed_at,CASE activity_id
        WHEN 'server-contextual-greeting' THEN 'greet'
        WHEN 'server-seat-order' THEN 'order'
        WHEN 'server-delivery-seat-match' THEN CASE WHEN json_extract(context_json,'$.drinkOnly')=1 THEN 'drink' ELSE 'food' END
        WHEN 'cook-knife-prep' THEN 'prep'
        WHEN 'cook-heat-control' THEN 'cook'
        WHEN 'chef-plate-inspection' THEN 'plate'
        WHEN 'dishwasher-soil-treatment' THEN 'scrub'
        WHEN 'dishwasher-rack-geometry' THEN 'rack'
        WHEN 'dishwasher-clean-distribution' THEN 'store'
      END stage FROM service_tasks WHERE service_shift_id=?
    )
    SELECT stage,COUNT(*) FILTER (WHERE state='open') waiting,
      COUNT(*) FILTER (WHERE state='claimed') active,COUNT(*) FILTER (WHERE state='completed') completed,
      MIN(completed_at) FILTER (WHERE state='completed') first,
      MIN(created_at) FILTER (WHERE state='open') oldest
    FROM work WHERE stage IS NOT NULL GROUP BY stage ORDER BY stage`).all(shift);
  const stages=Object.fromEntries(tasks.map(({stage,waiting,active,completed,first,oldest})=>
    [stage,{waiting,active,completed,firstCompletedSec:first==null?null:(first-start)/1000,
      oldestWaitingSec:oldest==null?null:(Date.now()-oldest)/1000}]));
  const {parties,kitchen,bar,cleanup}=frame;
  return {
    tablesWithDrinks:parties.filter(p=>p.servedDrinks?.some(Boolean)).length,
    tablesWithFood:parties.filter(p=>p.servedMeals?.some(Boolean)).length,
    busyBurners:kitchen.occupied,heldMains:kitchen.heldMains?.length??0,
    barTickets:bar?.tickets.length??0,barReady:bar?.ready.length??0,
    dirtyPieces:cleanup.dishes,dirtyPans:cleanup.pans??0,trash:cleanup.trash,
    cleanAwaitingStorage:cleanup.pit?.clean??0,stored:cleanup.pit?.stored??0,stages
  };
}

mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
try{
  const house="rr-harbor-light";
  const {account,sessionToken}=signup(db,reg,{username:"Profile",displayName:"Profile",email:"profile@example.invalid",password:randomUUID()});
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'manager',? FROM restaurants WHERE id=?`).run(randomUUID(),account.characterId,Date.now(),house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:"manager"});
  const limit=db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?");
  limit.run(0,shift);
  mock.timers.tick(PREP_MS);
  live.heartbeat(account,shift);
  live.advancePrep(Date.now());
  limit.run(8,shift);
  const empty=live.snapshot(shift);
  const tables=diningTables(empty.layout,reg.furnitureById);
  const capacity=tables.reduce((n,t)=>n+t.seats,0);
  assert.equal(capacity,256);
  const effects=getFurnitureEffects(db,reg,house);
  const host=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'");
  // Bypass only the wait for arrivals and escort travel. Admission, stock
  // reservations, party preferences, seating, rotation and tickets are real.
  const start=performance.now();
  for(const table of tables.sort((a,b)=>b.seats-a.seats)){
    const id=live.createParty(shift,"npc",null,table.seats,.1);
    assert.ok(id,"Failed admission for a "+table.seats+"-top at "+table.label);
    live.finishNpcWork(host.get(id),house,effects,5);
  }
  assert.equal(live.createParty(shift,"npc",null,1,.1),null,"Full room admitted another guest");
  const fillMs=+(performance.now()-start).toFixed(2);
  const peak=live.snapshot(shift);
  assert.equal(peak.parties.length,tables.length);
  assert.equal(new Set(peak.parties.map(p=>p.tableObjectId)).size,tables.length);
  assert.equal(peak.parties.reduce((n,p)=>n+p.size,0),capacity);
  assert.ok(peak.parties.every(p=>p.state!=="waiting"));
  const durations=[],snapshots=[],bytes=[],fullBytes=[],samples=[];
  const socket={compact:true,liveLayout:true};
  // Collect every production timing stage in memory, including fast frames
  // which wouldn't reach the slow-tick log. Exclude time spent in children.
  let stage="tick",at=0,span;
  serverTiming.stage=name=>{
    const now=performance.now();
    if(span)span[stage]=(span[stage]??0)+now-at;
    stage=name;
    at=now;
  };
  serverTiming.measure=(name,fn)=>{
    const parent=stage;
    serverTiming.stage(name);
    try{return fn();}finally{serverTiming.stage(parent);}
  };
  const snapshot=live.snapshot.bind(live);
  let frame,wire,fullFrames=0;
  live.snapshot=id=>{
    const before=performance.now(),data=snapshot(id);
    if(id===shift)snapshots.push(performance.now()-before);
    return data;
  };
  const observe=(id,data)=>{
    if(id!==shift)return;
    frame=live.view(data,account.characterId);
    const payload=snapshotPacket(socket,frame);
    if(payload.data.layout)fullFrames++;
    wire=serverTiming.encode(payload);
  };
  live.on("snapshot",observe);
  live.on("error",err=>{throw err;});
  const serviceStart=Date.now();
  for(let i=0;i<ticks;i++){
    mock.timers.tick(1000);
    if(i%30===0)live.heartbeat(account,shift);
    frame=undefined;
    span={};
    const before=performance.now();
    at=before;
    live.tick();
    durations.push(performance.now()-before);
    samples.push(span);
    span=undefined;
    assert.ok(frame,"No live snapshot at tick "+(i+1));
    bytes.push(Buffer.byteLength(wire));
    fullBytes.push(Buffer.byteLength(JSON.stringify({type:"snapshot",data:frame})));
  }
  const stagesMs=Object.fromEntries([...new Set(samples.flatMap(row=>Object.keys(row)))].map(name=>
    [name,stats(samples.map(row=>row[name]??0))]));
  if(process.argv[3] && !process.argv[3].startsWith("--"))writeFileSync(process.argv[3],JSON.stringify(frame));
  console.log(JSON.stringify({house,capacity,tables:tables.length,staff:peak.dutySlots.length,
    burners:peak.kitchen.capacity,unblockedParking:peak.layout.parking.filter(b=>b.space&&!b.blocked).length,
    fillMs,ticks,snapshots:snapshots.length,tickIncludingSnapshotMs:stats(durations),
    snapshotMs:stats(snapshots),stagesMs,compactBytes:stats(bytes),fullFrames,fullBytes:stats(fullBytes),
    finalGuests:frame.parties.reduce((n,p)=>n+p.size,0),finalTasks:frame.tasks.length,
    service:serviceStats(db,shift,serviceStart,frame)},null,2));
  if(process.argv.includes("--paired")){
    live.off("snapshot",observe);
    live.snapshot=snapshot;
    delete serverTiming.stage;
    delete serverTiming.measure;
    const {profilePair}=await import("./profile-pair.mjs");
    await profilePair(live,db,shift,sessionToken,mock.timers,stats);
  }
}finally{
  live.stop();
  db.close();
  mock.timers.reset();
}

import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {recordGreeting} from "../dist/server/host-rotation.js";
import {LiveService} from "../dist/server/live-service.js";
import {PREP_MS} from "../dist/server/shift-prep.js";

const reg=loadContent();
function fixture(t) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,21)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const region="us-mid-atlantic";
  const venue=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 AND region_id=? ORDER BY id LIMIT 1").get(region).id;
  function worker(name) {
    const {account}=signup(db,reg,{username:"stand_"+name,displayName:name,email:name+"@test.invalid",password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,venue,region,"server",Date.now());
    return account;
  }
  const a=worker("Erin"),b=worker("Jo");
  const {id:shift}=live.openShift(venue,a);
  for(const account of [a,b])live.join(account,shift,{kind:"employee",roleId:"server"});
  const view=(who=a)=>live.view(live.snapshot(shift),who.characterId);
  const layout=view().layout;
  const stand=layout.objects.find(o=>o.definitionId==="host-stand");
  const pos=layout.interactionPoints[stand.id][0];
  const go=(worker,point)=>db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
    .run(point.x,point.y,shift,worker.characterId);
  go(a,pos);go(b,pos);
  const mark=(tableObjectId,blocked,worker=a,id=randomUUID())=>
    live.handleCommand(worker,{id,type:"host.block",shiftId:shift,payload:{tableObjectId,blocked}});
  const floor=who=>view(who).hostStand.floorTables;
  return {a,b,db,live,shift,view,go,mark,floor,stand};
}

test("any employee at the stand can mark tables during prep, with a shared idempotent result",t=>{
  const {a,b,view,floor,mark,go,stand}=fixture(t);
  assert.equal(view().shift.serviceMode,"prep");
  const {tableObjectId:id,sectionIndex}=floor()[0];
  const version=view().version;
  const request=randomUUID();
  const receipt=mark(id,true,a,request);
  assert.deepEqual(receipt,{tableObjectId:id,blocked:true});
  assert.ok(view(b).version>version);
  assert.equal(floor(b)[0].blocked,true);
  assert.equal(floor(b)[0].held,false);
  assert.equal(floor(b)[0].sectionIndex,sectionIndex);
  assert.deepEqual(mark(id,true,b),receipt);
  mark(id,false,b);
  assert.deepEqual(mark(id,true,a,request),receipt);
  assert.equal(floor()[0].blocked,false,"a stale retry does not overwrite another host");
  assert.throws(()=>mark(stand.id,true),/Select a table/);
  assert.throws(()=>mark(id,"false"),/Select a table/);
  go(a,{x:100,y:100});
  assert.throws(()=>mark(id,true),/host stand/);
  assert.ok(floor().every(row=>!row.blocked));
  assert.equal(view({characterId:"outsider"}).hostStand,undefined);
});

test("joined tables share occupancy, retain separate marks and keep section colors after greeting",t=>{
  const {a,b,db,live,shift,view,floor,mark}=fixture(t);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(shift);
  t.mock.timers.tick(PREP_MS+1);
  for(const who of [a,b])live.heartbeat(who,shift);
  live.tick();
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(shift);
  const party=live.createParty(shift,"npc",null,9);
  const group=()=>floor(b).filter(row=>row.partyId===party);
  const pending=group();
  assert.ok(pending.length>1 && pending.every(row=>row.held && !row.sat));
  live.advanceParty(party,"host-busser-arrival-dialogue");
  assert.ok(group().every(row=>row.sat && !row.blocked));
  const id=pending[1].tableObjectId;
  mark(id,true);
  const sat=group();
  assert.deepEqual(sat.filter(row=>row.blocked).map(row=>row.tableObjectId),[id]);
  recordGreeting(db,party,b.characterId);
  assert.deepEqual(group(),sat);
  const board=view().hostStand;
  assert.ok(board.floorTables.every(row=>row.sectionIndex===board.rotation.find(s=>s.id===row.serverId).sectionIndex));
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),party);
  const empty=floor().find(row=>row.tableObjectId===id);
  assert.ok(!empty.sat && !empty.held && empty.blocked);
});

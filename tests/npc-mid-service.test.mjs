import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {orderTotals} from "../dist/server/guest-experience.js";
import {recordEstimate,regionalMarket,WAVE_MS} from "../dist/server/market.js";
import {posHistory} from "../dist/server/pos-history.js";

const reg=loadContent(),region="us-mid-atlantic",house="rr-harbor-light";
function venue(t,hour=16){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,hour)});
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"Traveler",displayName:"Traveler",email:"visit@test.invalid",password:randomUUID()});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),account.characterId,"rr-common-table",region,"server",Date.now());
  // A soft-drink-only menu makes the handoff and kitchen stages repeatable.
  db.prepare(`UPDATE restaurant_menus SET mains_json='["house","special","tasting"]',drinks_json='["soda"]',
    starters_json='[]',board_json=json_set(board_json,'$.variations.soda','soda') WHERE restaurant_id=?`).run(house);
  const market=()=>regionalMarket(db,reg,region);
  const visit=()=>live.visitNpc(house,account).id;
  return {db,live,account,market,visit};
}

test("a spun-down dining room resumes seated tables, real orders and a free host",t=>{
  const {db,live,account,market,visit}=venue(t);
  const shift=visit(),snap=live.snapshot(shift),guests=snap.parties;
  assert.ok(snap.shift.openedAt<Date.now());
  assert.equal(snap.shift.closesAt,Date.now()+3_600_000);
  assert.equal(db.prepare("SELECT opened_at FROM service_shifts WHERE id=?").get(shift).opened_at,Date.now());
  assert.ok(guests.length>=3 && guests.length<=6);
  assert.equal(new Set(guests.map(p=>p.tableObjectId)).size,guests.length);
  assert.ok(guests.every(p=>p.kind==="npc" && p.state!=="waiting" && p.admittedAt<Date.now()));
  assert.ok(guests.some(p=>p.drinksServed));
  assert.ok(guests.some(p=>!p.drinksServed));
  assert.ok(snap.tasks.some(t=>t.partyId && t.ownerRoleId==="cook"));
  assert.ok(!snap.tasks.some(t=>t.activityId==="host-busser-arrival-dialogue"));
  assert.ok(posHistory(db,shift).some(line=>line.orderedAt<Date.now()));
  const hosts=db.prepare("SELECT * FROM host_rotation WHERE shift_id=?").all(shift);
  assert.equal(hosts.length,guests.length);
  assert.ok(hosts.every(h=>h.greeter_id.startsWith("npc/") && h.greeter_name));
  assert.equal(orderTotals(db,shift).sales,0);
  assert.equal(db.prepare("SELECT count(*) n FROM server_tips WHERE shift_id=?").get(shift).n,0);
  const covers=guests.reduce((sum,p)=>sum+p.size,0);
  assert.equal(market().served.get(house),covers);
  assert.equal(visit(),shift);
  assert.deepEqual(live.snapshot(shift).parties.map(p=>p.id),guests.map(p=>p.id));
  const join=()=>live.join(account,shift,{kind:"guest",partySize:2});
  const diner=join();
  assert.equal(join().partyId,diner.partyId);
  assert.equal(market().served.get(house),covers);
  let sitting;
  for(let seconds=0;seconds<180;seconds+=3){
    t.mock.timers.tick(3000);
    live.heartbeat(account,shift);
    live.tick();
    sitting=live.view(live.snapshot(shift),account.characterId).visit;
    if(sitting.takingOrder && sitting.serverPresent)break;
  }
  assert.ok(sitting.takingOrder && sitting.serverPresent);
  assert.equal(sitting.stage,"drink");
});

test("existing demand is counted once across a wave boundary and an unjoined preview can retire",t=>{
  const {db,live,market,visit}=venue(t,7);
  assert.ok(recordEstimate(db,region,house,2));
  const before=market();
  const shift=visit(),parties=live.snapshot(shift).parties;
  assert.ok(parties.length>0 && parties.length<6);
  const covers=parties.reduce((sum,p)=>sum+p.size,0);
  assert.equal(market().used,before.used+covers);
  live.retireEmptyNpcShifts(Date.now()+89_999);
  assert.equal(live.shiftSummary(shift).state,"open");
  live.retireEmptyNpcShifts(Date.now()+90_001);
  assert.equal(live.shiftSummary(shift).state,"closed");
  assert.equal(market().used,before.used+covers);
  t.mock.timers.tick(WAVE_MS);
  assert.equal(market().used,0);
});

test("no demand is invented when the region is full",t=>{
  const {db,live,market,visit}=venue(t);
  assert.ok(recordEstimate(db,region,house,market().budget));
  const shift=visit();
  assert.equal(live.snapshot(shift).parties.length,0);
  assert.equal(market().used,market().budget);
});

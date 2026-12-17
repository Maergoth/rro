import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {setMenu} from "../dist/server/menu.js";
import {orderProteins} from "../dist/server/protein-stock.js";
import {PREP_MS} from "../dist/server/shift-prep.js";

test("a career café serves its opening two-top, returns both pans and settings, then settles once",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"CafeLead",displayName:"Rory",email:"lead@test.invalid",password:randomUUID()});
  const house="rr-bellwether";
  db.prepare("UPDATE restaurants SET is_npc=0,npc_staff=1,owner_character_id=? WHERE id=?").run(account.characterId,house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:"manager"});
  const cmd=(type,payload={},id=randomUUID())=>live.handleCommand(account,{id,type,payload,shiftId:shift});
  const tick=ms=>{t.mock.timers.tick(ms);live.heartbeat(account,shift);live.tick()};
  const snap=()=>live.snapshot(shift);
  setMenu(db,house,account.characterId,{mains:["house"],drinks:["soda"],sides:["fries"],starters:[],desserts:[],pricing:"value",bulk:false});
  orderProteins(db,house,account.characterId,{requestId:randomUUID(),firstOrder:true,items:[{protein:"patty",portions:10}]});
  // Keep seat preferences, walk routes and order details stable across runs.
  db.prepare("UPDATE opening_line SET id='two-top' WHERE shift_id=? AND size=2").run(shift);
  const [first]=snap().shift.openingQueue;
  assert.equal(first.size,2);
  assert.equal(snap().cleanup.pit.stored,0);
  t.mock.timers.tick(PREP_MS);
  live.heartbeat(account,shift);
  live.advancePrep(Date.now());
  const [party]=snap().parties;
  assert.equal(party.id,first.id);
  cmd("shift.door",{locked:true});
  // Isolate one regular meal. Unplanned extra plates and friend visits have
  // separate regressions and would change the number of pieces going to dish.
  db.prepare("UPDATE parties SET special_guest='regular',traits_json='[\"quiet\"]' WHERE id=?").run(party.id);
  db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan.refill','','$.plan.pace.mainMs',480000) WHERE party_id=?").run(party.id);
  db.prepare("UPDATE guest_standards SET standards=20 WHERE party_id=?").run(party.id);
  const review=db.prepare("SELECT COUNT(*) n FROM restaurant_reviews WHERE party_id=?");
  const cleanupWork=db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=?
    AND state IN ('open','claimed') AND json_extract(context_json,'$.cleanup') IS NOT NULL LIMIT 1`);
  // A washed pan can free a row ID before the plate from that same
  // cooking batch is served. Both can share the original plating time.
  const pieces=db.prepare("SELECT plated_at || '/' || (residue='pan') || '/' || id AS piece,location,residue,party_id FROM shift_dishware WHERE shift_id=?");
  const atTable=new Set(),atPit=new Set(),pans=new Set();
  let dinner;
  // The simulation runs on a test clock. A full service hour is the limit
  // for a diner, not for the shift. Do not jump straight to the close.
  for(let elapsed=0;elapsed<3600;elapsed+=4){
    tick(4000);
    for(const item of pieces.all(shift)){
      if(item.location==="table"){
        assert.equal(item.party_id,party.id);
        atTable.add(item.piece);
      }
      if(item.location==="pit")atPit.add(item.piece);
      if(item.residue==="pan")pans.add(item.piece);
    }
    if(!dinner && atTable.size===4)dinner=snap().parties.find(p=>p.id===party.id);
    if(elapsed%20===0 && review.get(party.id).n===1 && !cleanupWork.get(shift) && snap().cleanup.pit.stored>=7)break;
  }
  const history=db.prepare(`SELECT activity_id FROM service_tasks WHERE party_id=? AND state='completed' ORDER BY rowid`)
    .all(party.id).map(row=>row.activity_id);
  assert.deepEqual(history,[
    "host-busser-arrival-dialogue","server-contextual-greeting","server-beverage-discovery",
    "server-delivery-seat-match","server-seat-order","cook-knife-prep","cook-heat-control",
    "chef-plate-inspection","server-delivery-seat-match","server-two-bite-check",
    "server-dessert-check-read","server-split-payment","host-busser-reset-sequence"
  ]);
  assert.equal(review.get(party.id).n,1);
  assert.deepEqual(dinner.servedDrinks.map(d=>d.id),["soda","soda"]);
  assert.deepEqual(dinner.servedMeals.map(m=>[m.id,m.side]),[["house","fries"],["house","fries"]]);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM parties WHERE service_shift_id=?").get(shift).n,1);
  // One prep piece, a main pan, a fries pan and two pieces for each place setting.
  assert.equal(atTable.size,4);
  assert.equal(pans.size,2);
  for(const item of [...atTable,...pans])assert.ok(atPit.has(item));
  assert.equal(atPit.size,7);
  assert.equal(pieces.all(shift).length,0);
  const {cleanup,balance}=live.view(snap(),account.characterId);
  assert.equal(cleanup.pit.stored,atPit.size);
  assert.equal(cleanup.pit.clean,0);
  assert.equal(cleanup.dishes,0);
  assert.equal(cleanup.trash,0);
  assert.equal(cleanupWork.get(shift),undefined);
  assert.equal(balance.covers,2);
  assert.ok(balance.salesCents>0 && balance.wagesCents>0 && balance.npcWagesCents>0);
  const key=randomUUID();
  const closing=cmd("shift.close",{},key);
  assert.deepEqual(cmd("shift.close",{},key),closing);
  live.leave(account,shift);
  assert.equal(live.shiftSummary(shift).state,"closed");
  const ledger=db.prepare("SELECT category,amount_cents FROM ledger_entries WHERE reference_id=? AND reference_type='shift'").all(shift);
  const amounts=kind=>ledger.filter(row=>row.category===kind).map(row=>row.amount_cents);
  assert.deepEqual(amounts("closing-relief"),[]);
  assert.deepEqual(amounts("shift-revenue"),[balance.salesCents]);
  assert.deepEqual(amounts("staff-wages"),[-balance.wagesCents]);
  assert.deepEqual(amounts("npc-wages"),[-balance.npcWagesCents]);
  assert.equal(ledger.reduce((sum,row)=>sum+row.amount_cents,balance.cashCents),balance.cashAfterCents);
  assert.equal(db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house).treasury_cents,balance.cashAfterCents);
});

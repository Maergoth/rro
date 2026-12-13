import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { foundRestaurant } from "../dist/server/layout-service.js";
import {ServiceAfterPrep} from "./serving.mjs";
import { schedule } from "../dist/server/operations.js";
import { recoverService, recoveryStatus } from "../dist/server/service-recovery.js";

const registry = loadContent();
const reject = (status, fn) => assert.throws(fn, error => error.status === status);

function service(t) {
  t.mock.timers.enable({ apis:["Date"], now:Date.UTC(2027,0,7,18) });
  const db = createDatabase(":memory:",registry);
  const live = new ServiceAfterPrep(db,registry,10,5,false,true);
  t.after(() => { live.stop(); db.close(); });
  const account = username => signup(db,registry,{
    username, displayName:username, email:username+"@test.invalid", password:randomUUID()
  }).account;
  const owner = account("Casey");
  const house = foundRestaurant(db,registry,owner,{
    name:"The Walkway", regionId:"us-mid-atlantic", finance:true
  }).id;
  const shiftId = live.openShift(house,owner).id;
  live.join(owner,shiftId,{kind:"employee",roleId:"manager"});
  const [first,second] = live.snapshot(shiftId).parties;
  const id = first.id;
  const evidence = (dimension,delta,partyId=id) => db.prepare(`INSERT INTO review_evidence
    (id,service_shift_id,party_id,dimension,delta,fact,created_at) VALUES(?,?,?,?,?,'Recorded service',?)`)
    .run(randomUUID(),shiftId,partyId,dimension,delta,Date.now());
  const status = (partyId=id) => recoveryStatus(db,shiftId,partyId);
  const recover = (choice,commandId=randomUUID(),partyId=id) =>
    recoverService(db,shiftId,owner.characterId,{partyId,choice},commandId);
  const balance = () => db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house).treasury_cents;
  const wallet = () => db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(owner.characterId).cash_cents;
  const ledger = () => db.prepare(`SELECT * FROM ledger_entries WHERE reference_type='shift'
    AND reference_id=? AND category='service-recovery'`).all(shiftId);
  return { db,live,account,owner,house,shiftId,id,second:second.id,evidence,status,recover,balance,wallet,ledger };
}

test("manager recovery requires an active, unreviewed party with a genuine loss and a manager on duty", t => {
  const { db,live,owner,shiftId,id,second,evidence,status,recover,balance,ledger } = service(t);
  const before = balance();
  assert.equal(status().eligible,false);
  assert.equal(status("missing").eligible,false);
  reject(400, () => recover("unknown"));
  reject(409, () => recover("dish"));
  evidence("food",-4);
  evidence("food",3);
  reject(409, () => recover("apology"));
  evidence("food",-2);
  assert.equal(status().eligible,true);
  live.join(owner,shiftId,{kind:"employee",roleId:"server"});
  reject(403, () => recover("dish"));
  live.leave(owner,shiftId);
  reject(403, () => recover("dish"));
  live.join(owner,shiftId,{kind:"employee",roleId:"manager"});
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),id);
  reject(409, () => recover("dish"));
  evidence("cleanliness",-8,second);
  live.finalizeReview(second);
  reject(409, () => recover("dish",randomUUID(),second));
  const third = live.createParty(shiftId,"npc",null,2);
  evidence("value",-6,third);
  t.mock.timers.tick(3600000);
  assert.equal(status(third).eligible,false);
  reject(409, () => recover("dish",randomUUID(),third));
  assert.equal(balance(),before);
  assert.deepEqual(ledger(),[]);
});

test("gross harm selects the complaint. Positive evidence caps the offer to half its remaining deficit, rounded down", t => {
  const { db,id,evidence,status,recover,balance,wallet,ledger } = service(t);
  evidence("service",-8);
  evidence("food",-6);
  evidence("food",-5);
  evidence("food",6);
  const preview = status();
  assert.equal(preview.dimension,"food");
  assert.equal(preview.grossLoss,11);
  assert.equal(preview.loss,5);
  assert.deepEqual(preview.options.map(x=>[x.id,x.costCents,x.offset]),
    [["apology",0,1],["dish",1200,2],["comp",3000,2]]);
  const before = balance(), personal = wallet();
  db.prepare("UPDATE parties SET satisfaction=99 WHERE id=?").run(id);
  const offer = recover("dish","bill-1");
  assert.equal(offer.offset,2);
  assert.match(offer.message,/capped/);
  assert.equal(balance(),before-1200);
  assert.equal(wallet(),personal);
  assert.equal(ledger().length,1);
  assert.equal(ledger()[0].amount_cents,-1200);
  assert.equal(status().eligible,false);
  assert.equal(status().recovered,2);
  assert.equal(status().choice,"dish");
  assert.equal(status().loss,3);
  assert.equal(db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(id).satisfaction,100);
  assert.deepEqual(db.prepare("SELECT delta FROM review_evidence WHERE party_id=? AND dimension='food' ORDER BY rowid")
    .all(id).map(row=>row.delta),[-6,-5,6,2]);
  assert.deepEqual(recover("dish","bill-1"),{...offer,replayed:true});
  reject(409, () => recover("comp","bill-1"));
  reject(409, () => recover("apology","bill-2"));
  assert.equal(balance(),before-1200);
  assert.equal(ledger().length,1);
});

test("unaffordable offers do not consume the recovery. An apology still works without money", t => {
  const { db,house,evidence,status,recover,balance,ledger } = service(t);
  db.prepare("UPDATE restaurants SET treasury_cents=-500 WHERE id=?").run(house);
  evidence("ambience",-8);
  assert.deepEqual(status().options.map(x=>x.affordable),[true,false,false]);
  reject(409, () => recover("comp"));
  assert.equal(status().eligible,true);
  assert.equal(recover("apology").offset,1);
  assert.equal(balance(),-500);
  assert.deepEqual(ledger(),[]);
  assert.equal(status().loss,7);
});

function previewComp({live,owner,shiftId,id}) {
  const table = live.view(live.snapshot(shiftId),owner.characterId).parties.find(p=>p.id===id);
  const {dimension,options} = table.recovery;
  const {offset,costCents} = options.find(o=>o.id==="comp");
  return {id:randomUUID(),type:"manager.recover",shiftId,ageMs:750,
    payload:{partyId:id,choice:"comp",preview:{dimension,offset,costCents}}};
}

test("manager batch keeps the confirmed benefit and complaint, then accepts one fresh offer", t => {
  const fixture = service(t);
  const {live,owner,shiftId,evidence,balance,ledger,status} = fixture;
  const send = action=>live.handleBatch(owner,shiftId,[action])[0];
  const start = balance();
  evidence("food",-12);
  const first = previewComp(fixture);
  assert.deepEqual(first.payload.preview,{dimension:"food",offset:6,costCents:3000});
  evidence("food",4);
  const reduced = send(first);
  assert.equal(reduced.error?.status,409,JSON.stringify(reduced));
  const next = previewComp(fixture);
  assert.equal(next.payload.preview.offset,4);
  evidence("service",-14);
  evidence("service",6);
  assert.equal(status().dimension,"service");
  assert.equal(status().options.find(o=>o.id==="comp").offset,4);
  const changed = send(next);
  assert.equal(changed.error?.status,409,JSON.stringify(changed));
  const mispriced = previewComp(fixture);
  mispriced.payload.preview.costCents = 1200;
  assert.equal(send(mispriced).error?.status,409);
  assert.equal(balance(),start);
  assert.deepEqual(ledger(),[]);
  assert.equal(status().eligible,true);
  const fresh = previewComp(fixture);
  const response = send(fresh);
  assert.equal(response.result.offset,4);
  assert.equal(response.result.dimension,"service");
  assert.deepEqual(send(fresh),response);
  assert.equal(balance(),start-3000);
  assert.equal(ledger().length,1);
});

test("the house cannot pay for an offer tied with a cheaper response, even on an older client", t => {
  const fixture = service(t);
  const {live,owner,shiftId,evidence,balance,ledger,recover,status} = fixture;
  const start = balance();
  evidence("food",-12);
  const first = previewComp(fixture);
  evidence("food",10);
  const [reply] = live.handleBatch(owner,shiftId,[first]);
  assert.equal(reply.error?.status,409,JSON.stringify(reply));
  assert.equal(status().loss,2);
  reject(409,()=>recover("comp"));
  reject(409,()=>recover("dish"));
  evidence("food",-4);
  reject(409,()=>recover("comp"));
  assert.equal(balance(),start);
  assert.deepEqual(ledger(),[]);
  assert.equal(recover("dish").offset,3);
  assert.equal(balance(),start-1200);
  assert.equal(ledger().length,1);
});

test("a complaint already resolved by the crew does not hide a smaller outstanding issue", t => {
  const { evidence,status,recover } = service(t);
  evidence("service",-8);
  evidence("service",8);
  evidence("food",-5);
  evidence("food",4);
  evidence("value",-2);
  assert.equal(status().dimension,"value");
  assert.equal(status().eligible,true);
  assert.equal(recover("apology").offset,1);
  assert.equal(status().dimension,"value");
  assert.equal(status().loss,1);
  assert.equal(status().eligible,false);
});

test("receipt, treasury, ledger and satisfaction roll back on evidence failure", t => {
  const { db,id,evidence,status,recover,balance,ledger } = service(t);
  const before = balance();
  const satisfaction = () => db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(id).satisfaction;
  const initial = satisfaction();
  evidence("value",-8);
  evidence("value",-8);
  db.exec("CREATE TEMP TRIGGER deny_repair BEFORE INSERT ON review_evidence BEGIN SELECT RAISE(ABORT,'refused credit'); END");
  assert.throws(() => recover("comp","offer"),/refused credit/);
  assert.equal(balance(),before);
  assert.equal(satisfaction(),initial);
  assert.deepEqual(ledger(),[]);
  assert.equal(status().eligible,true);
  db.exec("DROP TRIGGER deny_repair");
  assert.equal(recover("comp","offer").offset,6);
  assert.equal(balance(),before-3000);
  assert.equal(status().loss,10);
});

test("live manager commands expose recovery on the party and post one expense across a command retry and day close", t => {
  const { db,live,owner,house,shiftId,id,evidence,balance,ledger } = service(t);
  const before = balance();
  evidence("food",-7);
  const projection = () => live.view(live.snapshot(shiftId),owner.characterId).balance;
  const opening = projection();
  const party = () => live.snapshot(shiftId).parties.find(p=>p.id===id);
  assert.equal(party().recovery.eligible,true);
  const action = { id:randomUUID(), type:"manager.recover", shiftId,
    payload:{ partyId:id, choice:"dish", costCents:0, offset:100, dimension:"value" } };
  const result = live.handleCommand(owner,action);
  assert.equal(result.costCents,1200);
  assert.equal(result.offset,3);
  assert.equal(result.dimension,"food");
  assert.deepEqual(live.handleCommand(owner,action),result);
  const adjusted = projection();
  assert.equal(adjusted.serviceCents,opening.serviceCents-1200);
  assert.equal(opening.recoveryCents,0);
  assert.equal(adjusted.recoveryCents,1200);
  assert.equal(adjusted.cashCents,opening.cashCents-1200);
  assert.equal(adjusted.cashAfterCents,opening.cashAfterCents-1200);
  assert.equal(adjusted.prepaidCents,opening.prepaidCents);
  assert.equal(party().recovery.eligible,false);
  assert.equal(party().recovery.recovered,3);
  live.leave(owner,shiftId);
  t.mock.timers.tick(24*3600000);
  live.updateCalendar();
  const day = schedule(db,house).recent[0];
  assert.equal(day.source,"crew");
  assert.equal(before+day.revenue-day.expenses-day.passive,balance());
  assert.equal(ledger().length,1);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_recoveries WHERE party_id=?").get(id).n,1);
});

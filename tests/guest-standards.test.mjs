import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {guestReview,seatGuests,standardsFor} from "../dist/server/guest-standards.js";
import {useStation,wipeStation} from "../dist/server/sanitation.js";
import {recoveryStatus} from "../dist/server/service-recovery.js";

const registry=loadContent();
function setup(t) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,4,10,15)});
  const db=createDatabase(":memory:",registry);
  const live=new LiveService(db,registry,1,1,false,true);
  t.after(()=>{live.stop();db.close()});
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get().id;
  const shift=live.openShift(house,null).id;
  function visit(kind="npc") {
    const id=live.createParty(shift,kind,null,2);
    assert.ok(id);
    const table=db.prepare("SELECT object_id FROM party_tables WHERE party_id=?").get(id).object_id;
    const station="chairs:"+table;
    const profiles=()=>db.prepare("SELECT * FROM guest_standards WHERE party_id=? ORDER BY seat").all(id);
    const draws=(standards,roll)=>db.prepare("UPDATE guest_standards SET standards=?,attention_roll=? WHERE party_id=?")
      .run(standards,roll,id);
    const soil=()=>useStation(db,house,station,()=>{},42);
    const clean=()=>wipeStation(db,house,station);
    const seat=()=>live.advanceParty(id,"host-busser-arrival-dialogue");
    const evidence=(dimension,delta)=>db.prepare(`INSERT INTO review_evidence
      (id,service_shift_id,party_id,dimension,delta,fact,created_at) VALUES(?,?,?,?,?,'Visit',?)`)
      .run(randomUUID(),shift,id,dimension,delta,Date.now());
    const recover=()=>recoveryStatus(db,shift,id);
    const review=()=>{
      live.finalizeReview(id);
      const r=db.prepare("SELECT * FROM restaurant_reviews WHERE party_id=?").get(id);
      return {summary:r.summary,dimensions:JSON.parse(r.dimensions_json),rating:r.rating};
    };
    return {id,profiles,draws,soil,clean,seat,evidence,recover,review};
  }
  return {db,live,house,shift,visit};
}

test("the size of the guest's budget nudges standards, and individual tastes dominate",()=>{
  assert.equal(standardsFor(0,50),40);
  assert.equal(standardsFor(4800,50),60);
  assert.ok(standardsFor(0,100)>standardsFor(9000,0));
});

test("seats have private, persistent draws and only a guest who notices triggers a complaint",t=>{
  const {db,live,house,shift,visit}=setup(t);
  const a=visit();
  assert.equal(a.profiles().length,2);
  assert.ok(a.profiles().every(r=>r.chair_noticed===null));
  a.soil();
  a.draws(0,30);
  db.prepare("UPDATE guest_standards SET standards=100 WHERE party_id=? AND seat=2").run(a.id);
  const before=a.profiles();
  const frames=()=>JSON.stringify([live.snapshot(shift),live.getRestaurant(house)]);
  assert.doesNotMatch(frames(),/guest_standards|standards|attention_roll|chair_noticed|sensitivity|crumbs on my chair/i);
  assert.deepEqual(a.profiles(),before);
  a.seat();
  assert.deepEqual(a.profiles().map(x=>x.chair_noticed),[0,1]);
  assert.equal(a.recover().eligible,true);
  assert.equal(a.recover().loss,6);
  assert.match(a.recover().complaint,/crumbs on my chair/);
  a.clean();
  seatGuests(db,a.id);
  assert.equal(a.recover().loss,6,"cleaning after the complaint cannot clear or duplicate it");
  const review=a.review();
  assert.match(review.summary,/crumbs on my chair/);
  assert.equal(live.getRestaurant(house).reviews[0].summary,review.summary);
  assert.doesNotMatch(frames(),/guest_standards|standards|attention_roll|chair_noticed|sensitivity/i);
});

test("a wipe before seating still works, undetected crumbs stay silent and multiple notices cost once",t=>{
  const {visit}=setup(t);
  const wiped=visit(),unnoticed=visit(),seen=visit();
  for(const v of [wiped,unnoticed,seen]){
    v.soil();
    v.draws(50,v===unnoticed?99:0);
    if(v===wiped)v.clean();
    v.seat();
  }
  for(const v of [wiped,unnoticed]){
    assert.equal(v.recover().loss,0);
    assert.equal(v.recover().complaint,undefined);
    assert.doesNotMatch(v.review().summary,/crumbs/);
  }
  assert.deepEqual(seen.profiles().map(x=>x.chair_noticed),[1,1]);
  assert.equal(seen.recover().loss,6);
  assert.equal(seen.review().dimensions.cleanliness,wiped.review().dimensions.cleanliness-.6);
});

test("standards amplify unresolved mistakes after recovery, preserving praise and legacy neutrality",t=>{
  const {db,visit}=setup(t);
  const relaxed=visit(),critical=visit(),legacy=visit();
  relaxed.draws(0,99);
  critical.draws(100,99);
  db.prepare("DELETE FROM guest_standards WHERE party_id=?").run(legacy.id);
  assert.deepEqual(guestReview(db,legacy.id),{sensitivity:1,dirtyChair:false});
  for(const v of [relaxed,critical,legacy]){
    v.evidence("food",2);
    v.evidence("service",-12);
    v.evidence("service",2);
  }
  const a=relaxed.review(),b=critical.review(),c=legacy.review();
  assert.equal(a.dimensions.food,b.dimensions.food);
  assert.ok(a.dimensions.service>c.dimensions.service && c.dimensions.service>b.dimensions.service);
  assert.equal(Math.round((a.dimensions.service-b.dimensions.service)*100),60);
  assert.ok(a.rating>b.rating);
});

test("a visiting player bypasses hidden guest draws, dirty seats and NPC review influence",t=>{
  const {visit}=setup(t);
  const v=visit("player");
  assert.equal(v.profiles().length,0);
  v.soil();
  v.seat();
  assert.equal(v.recover().eligible,false);
  assert.doesNotMatch(v.review().summary,/crumbs/);
});

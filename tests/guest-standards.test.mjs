import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {arriveGuests,guestReview,seatGuests,standardsFor,drawSpecialGuest,friendChanceBp,
  guestRating,reputationAfterVisit,growFriendNetwork,EXTRAORDINARY} from "../dist/server/guest-standards.js";
import {nextReputation} from "../dist/server/guest-experience.js";
import {useStation,wipeStation} from "../dist/server/sanitation.js";
import {turnTables,tableChoices} from "../dist/server/host-service.js";
import {recoveryStatus} from "../dist/server/service-recovery.js";

const registry=loadContent();
function setup(t) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,4,10,15)});
  const db=createDatabase(":memory:",registry);
  const live=new LiveService(db,registry,1,1,false,true);
  t.after(()=>{live.stop();db.close()});
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get().id;
  const shift=live.openShift(house,null).id;
  function visit(kind="npc",special="regular") {
    const id=live.createParty(shift,kind,null,2);
    assert.ok(id);
    const table=db.prepare("SELECT object_id FROM party_tables WHERE party_id=?").get(id).object_id;
    const station="chairs:"+table;
    const profiles=()=>db.prepare("SELECT * FROM guest_standards WHERE party_id=? ORDER BY seat").all(id);
    db.prepare("UPDATE parties SET special_guest=? WHERE id=?").run(special,id);
    if(special==="friend")db.prepare("DELETE FROM guest_standards WHERE party_id=?").run(id);
    if(kind==="npc" && !profiles().length)arriveGuests(db,id,2,1500);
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
    return {id,profiles,draws,soil,clean,seat,evidence,recover,review,table};
  }
  return {db,live,house,shift,visit};
}

test("one NPC party draw gives 2% critics plus 1% friends, with independent friend growth capped at 10%",()=>{
  for(const [bonus,friends] of [[-1,100],[0,100],[1,101],[357,457],[900,1000],[2000,1000]]) {
    assert.equal(friendChanceBp(bonus),friends);
    const count={friend:0,critic:0,regular:0};
    for(let i=0;i<10000;i++)count[drawSpecialGuest(bonus,i)]++;
    assert.deepEqual(count,{critic:200,friend:friends,regular:9800-friends});
  }
});

test("critics care most about food and a favorable review lifts reputation, with the usual rush scaling",()=>{
  const weak={food:2,service:5,cleanliness:5,value:5,ambience:5};
  const strong={food:5,service:3,cleanliness:3,value:3,ambience:3};
  assert.equal(guestRating("regular",weak),4.4);
  assert.equal(guestRating("critic",weak),3.2);
  assert.equal(guestRating("regular",strong),3.4);
  assert.equal(guestRating("critic",strong),4.2);
  assert.equal(reputationAfterVisit("regular",4,4.2),nextReputation(4,4.2));
  assert.equal(reputationAfterVisit("critic",4,4.1),nextReputation(4,4.1));
  assert.equal(reputationAfterVisit("critic",4,3.2),nextReputation(4,3.2));
  assert.equal(reputationAfterVisit("critic",4,4.2),4.21);
  assert.equal(reputationAfterVisit("critic",4,4.2,true),4.14);
  assert.equal(reputationAfterVisit("critic",4.5,4.2),4.7);
  assert.equal(reputationAfterVisit("critic",4.95,5),5);
  assert.equal(guestRating("friend",weak),5);
  assert.equal(guestRating("friend",strong),4.5);
});

test("each extraordinarily happy diner adds 0.1 percentage points here, excluding friends, players and old visits",t=>{
  const {db,house,visit}=setup(t);
  const chance=()=>friendChanceBp(db.prepare("SELECT friend_bonus_bp AS bp FROM restaurants WHERE id=?").get(house).bp);
  const depart=(kind,special,rating)=>{
    const {id}=visit(kind,special);
    db.prepare("UPDATE parties SET state='departed',departed_at=? WHERE id=?").run(Date.now(),id);
    db.prepare(`INSERT INTO restaurant_reviews(id,restaurant_id,party_id,rating,dimensions_json,summary,created_at)
      VALUES(?,?,?,?,'{}','Visit',?)`).run(randomUUID(),house,id,rating,Date.now());
    return id;
  };
  const first=depart("npc","regular",EXTRAORDINARY);
  assert.equal(growFriendNetwork(db,"another restaurant",first,EXTRAORDINARY),0);
  assert.equal(growFriendNetwork(db,house,first,EXTRAORDINARY),20);
  assert.equal(chance(),120);
  assert.equal(growFriendNetwork(db,house,depart("npc","critic",5),5),20);
  assert.equal(chance(),140);
  const old=depart("npc","regular",5);
  db.prepare("DELETE FROM guest_standards WHERE party_id=?").run(old);
  for(const id of [old,depart("npc","regular",4.3),depart("npc","critic",4.2),
    depart("npc","friend",5),depart("player","regular",5)])
    assert.equal(growFriendNetwork(db,house,id,5),0);
  assert.equal(chance(),140);
  for(const [stars,firstSeat,secondSeat,expected] of [
    [4.3,0,0,0],[4.4,5,6,10],[4.5,15,16,10],[4.6,25,26,10],[4.7,35,100,20]
  ]){
    const id=depart("npc","regular",stars);
    db.prepare("UPDATE guest_standards SET standards=CASE seat WHEN 1 THEN ? ELSE ? END WHERE party_id=?")
      .run(firstSeat,secondSeat,id);
    const before=chance();
    assert.equal(growFriendNetwork(db,house,id,stars),expected);
    assert.equal(chance(),before+expected);
    assert.equal(db.prepare("SELECT rating FROM restaurant_reviews WHERE party_id=?").get(id).rating,stars);
  }
  db.prepare("UPDATE restaurants SET friend_bonus_bp=890 WHERE id=?").run(house);
  assert.equal(growFriendNetwork(db,house,depart("npc","regular",5),5),10);
  assert.equal(chance(),1000);
  assert.equal(growFriendNetwork(db,house,depart("npc","regular",5),5),0);
});

test("replaying a settled review cannot grow a location a second time",t=>{
  const {db,live,house,visit,shift}=setup(t);
  const v=visit();
  assert.equal(live.snapshot(shift).friendGrowth,null);
  for(const dimension of ["service","food","ambience","cleanliness","value"])v.evidence(dimension,25);
  live.advanceParty(v.id,"host-busser-reset-sequence");
  const after=()=>db.prepare("SELECT rating,friend_bonus_bp AS bonus FROM restaurants WHERE id=?").get(house);
  const settled=after();
  assert.equal(settled.bonus,20);
  const view=live.snapshot(shift);
  assert.equal(view.restaurant.friendChanceBp,120);
  assert.equal(view.friendGrowth.gainBp,20);
  assert.equal(view.friendGrowth.at,Date.now());
  assert.equal(view.friendGrowth.label,db.prepare("SELECT table_label FROM parties WHERE id=?").get(v.id).table_label);
  assert.deepEqual(Object.keys(view.friendGrowth).sort(),["at","gainBp","label"]);
  assert.equal(v.review().rating,5);
  assert.deepEqual(after(),settled);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM restaurant_reviews WHERE party_id=?").get(v.id).n,1);
});

test("a friend has no hidden standards or chair complaints",t=>{
  const {db,visit}=setup(t);
  const f=visit("npc","friend");
  assert.deepEqual(f.profiles(),[]);
  f.soil();
  f.seat();
  assert.equal(f.recover().eligible,false);
  assert.deepEqual(guestReview(db,f.id),{sensitivity:1,dirtyChair:false});
});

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
  assert.equal(Math.round(100*(wiped.review().dimensions.cleanliness-seen.review().dimensions.cleanliness)),60);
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

test("an unfinished table is visible to the host and only the next party suffers",t=>{
  const {db,live,house,shift,visit}=setup(t);
  const first=visit();
  db.prepare("UPDATE service_shifts SET service_mode='open' WHERE id=?").run(shift);
  const score=v=>db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(v.id).satisfaction;
  first.seat();
  const start=score(first);
  db.prepare("UPDATE parties SET unbussed_covers=2 WHERE id=?").run(first.id);
  live.expireVisits(Date.now(),shift,first.id);
  assert.equal(score(first),start);
  const table={tableObjectId:first.table,label:"T1",seats:2};
  const dirty=()=>tableChoices(db,house,2,[[table]]).choices[0].dirtyTable;
  assert.equal(dirty(),true);
  const task=()=>live.snapshot(shift).tasks.find(t=>t.context.surface==="table:"+first.table);
  assert.ok(task());
  const next=visit();
  db.prepare("UPDATE party_tables SET object_id=? WHERE party_id=?").run(first.table,next.id);
  next.draws(0,99);
  const before=score(next);
  next.seat();
  assert.equal(score(next),before-20);
  assert.equal(next.recover().loss,20);
  assert.match(next.recover().complaint,/table was still dirty/);
  assert.equal(task(),undefined);
  seatGuests(db,next.id);
  assert.equal(score(next),before-20);
  turnTables(db,next.id,house,table,()=>{},"clean");
  assert.equal(dirty(),undefined);
  assert.match(next.review().summary,/table was still dirty/);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_tasks WHERE party_id IS NULL AND state='open' AND json_extract(context_json,'$.surface')=?").get("table:"+first.table).n,0);
});

test("wiping before seating helps, friends stay forgiving and joined tables cost only once",t=>{
  const {db,house,visit}=setup(t);
  const friend=visit("npc","friend"),clean=visit(),joined=visit();
  for(const v of [friend,clean,joined])useStation(db,house,"table:"+v.table,()=>{});
  wipeStation(db,house,"table:"+clean.table);
  const add=db.prepare("INSERT INTO party_group_tables(party_id,ordinal,object_id,table_label,seats) VALUES(?,?,?,?,1)");
  add.run(joined.id,0,joined.table,"T1");
  add.run(joined.id,1,friend.table,"T2");
  for(const v of [friend,clean,joined])v.seat();
  assert.equal(friend.recover().loss,0);
  assert.equal(clean.recover().loss,0);
  assert.equal(joined.recover().loss,20);
});

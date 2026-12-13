import test from "node:test";
import assert from "node:assert/strict";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {regionalTime} from "../dist/server/regional-time.js";
import {lateness,nextReputation,orderTotals,serviceWindow,ticketReaction} from "../dist/server/guest-experience.js";

const registry=loadContent();
function fixture(t) {
  const db=createDatabase(":memory:",registry);
  const live=new LiveService(db,registry,10,5);
  t.after(()=>{live.stop();db.close()});
  const venue=db.prepare("SELECT * FROM restaurants WHERE is_npc=1 ORDER BY id LIMIT 1").get();
  const shift=live.openShift(venue.id,null).id;
  const party=()=>live.createParty(shift,"player",null,2);
  function deliver(id,score,cents=0,misses=0,late=0) {
    const activity="server-split-payment";
    const taskId=live.createTask(shift,activity,id,null,{guestChallenge:true,orderCents:cents});
    const history=Array.from({length:3},(_,i)=>({score,visual:{success:i>=misses}}));
    db.prepare(`UPDATE service_tasks SET state='completed', action_count=3, score_total=?,
      due_at=?, history_json=? WHERE id=?`).run(3*score,Date.now()-late,JSON.stringify(history),taskId);
    const task=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(taskId);
    live.finishTask(task,registry.activityById.get(activity),null,score,false);
    return db.prepare("SELECT delta FROM review_evidence WHERE source_task_id=?").get(taskId).delta;
  }
  function review(id){
    live.finalizeReview(id);
    return db.prepare("SELECT rating FROM restaurant_reviews WHERE party_id=?").get(id).rating;
  }
  return {db,live,venue,shift,party,deliver,review};
}

test("one losing star costs three times an equally large gain and reviews never exceed the scale",()=>{
  assert.equal(nextReputation(4,3),3.85);
  assert.equal(nextReputation(4,5),4.05);
  assert.equal(nextReputation(1,1),1);
  assert.equal(nextReputation(5,5),5);
});

test("each full second matters at a table, unrelated house work keeps the ordinary clock",()=>{
  assert.deepEqual([999,1000,2999,15000,99999].map(ms=>lateness(ms,true)),[0,2,4,30,30]);
  assert.deepEqual([4999,5000,99999].map(ms=>lateness(ms,false)),[0,3,28]);
  assert.deepEqual(["patient","quiet","time-sensitive","high-touch","menu-curious"].map(t=>serviceWindow(t,"server")),[90000,75000,45000,60000,55000]);
  assert.equal(serviceWindow("menu-curious","chef"),75000);
  assert.equal(serviceWindow("visitor","cook"),75000);
  assert.equal(ticketReaction(96,[],999,0).delta,2);
  assert.equal(ticketReaction(96,[],1000,0).delta,-2);
  assert.equal(ticketReaction(95,[],2000,2500).delta,-8);
});

test("premium orders magnify actual misses, not successful work or the visitor's difficulty markup",()=>{
  const miss=[{visual:{success:false}}];
  assert.deepEqual([0,500,800,1200,1800,2500].map(c=>ticketReaction(84,miss,0,c).delta),[-3,-3,-5,-5,-6,-6]);
  assert.equal(ticketReaction(84,[],0,2500).delta,1);
  assert.equal(ticketReaction(61,miss,1000,2500).delta,-8);
  assert.equal(ticketReaction(5,miss,30000,2500).delta,-18);
});

test("seven good steps cannot wash out a severe failure in one review dimension",t=>{
  const {party,deliver,review,db,live,venue}=fixture(t);
  const guest=party();
  for(let i=0;i<7;i++)assert.equal(deliver(guest,85),i<4?1:0);
  assert.equal(deliver(guest,20),-18);
  assert.equal(db.prepare("SELECT SUM(delta) n FROM review_evidence WHERE party_id=?").get(guest).n,-14);
  const rating=review(guest);
  assert.ok(rating<3.8);
  const current=()=>db.prepare("SELECT rating FROM restaurants WHERE id=?").get(venue.id).rating;
  const arrival=db.prepare("SELECT created_at FROM parties WHERE id=?").get(guest).created_at;
  assert.equal(current(),nextReputation(venue.rating,rating,regionalTime(venue.region_id,arrival).rush));
  const after=current();
  live.finalizeReview(guest);
  assert.equal(current(),after);
});

test("only the completed performance drives a visiting player's rating, independent of décor or chosen satisfaction",t=>{
  const {party,deliver,review,db,venue}=fixture(t);
  const a=party(),b=party();
  deliver(a,76);
  deliver(b,76,2500);
  db.prepare("UPDATE parties SET satisfaction=0,patience=0 WHERE id=?").run(a);
  assert.equal(review(a),3.8);
  db.prepare("UPDATE object_instances SET wear=100,state='broken' WHERE restaurant_id=?").run(venue.id);
  db.prepare("UPDATE parties SET satisfaction=100,patience=100 WHERE id=?").run(b);
  assert.equal(review(b),3.8);
});

test("one lost premium sale consumes supplies and a good plate is credited only after checkout",t=>{
  const {party,deliver,db,shift}=fixture(t);
  const guest=party();
  deliver(guest,90,2500,1);
  deliver(guest,90,800);
  assert.deepEqual(orderTotals(db,shift),{sales:0,supplies:2640});
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),guest);
  assert.deepEqual(orderTotals(db,shift),{sales:800,supplies:2640});
});

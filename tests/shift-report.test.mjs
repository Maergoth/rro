import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {lastShiftReport} from "../dist/server/shift-report.js";
import {earnShiftLoot} from "../dist/server/shift-loot.js";

function setup(t) {
  const reg=loadContent(),db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account:{characterId:me}}=signup(db,reg,{
    username:"Evening",email:"evening@test.invalid",displayName:"Lee",password:randomUUID()
  });
  db.exec("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES('s','rr-bellwether','open',1,3600001)");
  db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,role_id,joined_at,last_seen_at)
    VALUES('s',?,'employee','server',1,2)`).run(me);
  const report=()=>lastShiftReport(db,me);
  const leave=()=>db.exec("UPDATE shift_presences SET left_at=100 WHERE service_shift_id='s'");
  function visit(id,rating,history) {
    db.prepare(`INSERT INTO parties(id,service_shift_id,size,state,service_phase,table_label,created_at)
      VALUES(?,'s',2,'departed','departed',?,2)`).run(id,id);
    db.prepare(`INSERT INTO service_tasks(id,service_shift_id,party_id,activity_id,owner_role_id,lane,priority,state,
      history_json,created_at,due_at,updated_at) VALUES(?,'s',?,'server-delivery-seat-match','server','service',5,
      'completed',?,3,5,6)`).run(id,id,JSON.stringify(history));
    if(rating)db.prepare(`INSERT INTO restaurant_reviews(id,restaurant_id,party_id,rating,dimensions_json,summary,created_at)
      VALUES(?,'rr-bellwether',?,?,'{}',?,9)`).run(id,id,rating,"Review of "+id);
  }
  return {db,me,leave,report,visit};
}

test("only a clocked-out worker sees their own performance, including failures and duty changes",t=>{
  const {db,me,leave,report}=setup(t);
  leave();
  assert.equal(report(),null);
  db.exec("UPDATE shift_presences SET left_at=NULL");
  earnShiftLoot(db,"s",me,"server","server",99);
  earnShiftLoot(db,"s",me,"bartender","bartender",92);
  earnShiftLoot(db,"s",me,"cook","cook",5,true);
  assert.equal(report(),null);
  leave();
  assert.equal(report().score,65);
  assert.equal(report().steps,3);
  assert.deepEqual(report().reviews,[]);
  db.exec("UPDATE shift_presences SET left_at=NULL");
  assert.equal(report(),null);
  db.exec("UPDATE shift_presences SET kind='guest',left_at=105");
  assert.equal(report(),null);
});

test("reports follow actual party handoffs, later reviews, and guest evidence without leaking task grades",t=>{
  const {db,me,leave,report,visit}=setup(t);
  earnShiftLoot(db,"s",me,"server","server",82);
  const mine={characterId:me},other={characterId:"someone-else"};
  visit("T1",3.2,[mine,other]);
  visit("T2",1,[other,{characterId:me+"-lookalike"}]);
  visit("T3",2.1,[mine]);
  visit("T4",null,[mine]);
  visit("T5",4.9,[]);
  db.prepare("INSERT INTO host_rotation(party_id,shift_id,greeter_id) VALUES('T5','s',?)").run(me);
  db.exec(`INSERT INTO review_evidence VALUES
    ('e','s','T1','service',-7,'Served the wrong guest · 82/100 · risky','T1',5),
    ('f','s','T3','service',-2,'Had to repeat an order',NULL,6),
    ('g','s','T4','food',-2,'Food sat too long under the lamp',NULL,7);
    INSERT INTO order_refusals VALUES('T3','T3',1,2,'Chowder',3,1800003,400)`);
  leave();
  const first=report();
  assert.equal(first.score,82);
  assert.deepEqual(first.reviews.map(r=>r.table),["T3","T1","T5"]);
  assert.match(first.reviews[0].detail,/Seat 2.*refund.*Chowder/);
  assert.match(first.reviews[1].detail,/plate went to someone else/);
  assert.equal(first.reviews[1].summary,"Review of T1");
  assert.equal(first.reviews[1].rating,3.2);
  assert.doesNotMatch(JSON.stringify(first),/risky|82\/100|someone-else|T2/);
  db.exec(`INSERT INTO restaurant_reviews(id,restaurant_id,party_id,rating,dimensions_json,summary,created_at)
    VALUES('T4','rr-bellwether','T4',3.5,'{}','Review of T4',110)`);
  assert.match(report().reviews.find(r=>r.table==="T4").detail,/heat lamp/);
  assert.equal(report().score,82);
});

test("bartenders see their mix tickets and only completed visits, with specific service feedback",t=>{
  const {db,me,leave,report,visit}=setup(t);
  earnShiftLoot(db,"s",me,"bartender","bartender",91);
  visit("T7",3.2,[]);
  visit("T8",2.6,[]);
  db.prepare(`INSERT INTO bar_glasses(id,shift_id,party_id,seat,recipe,price,ordered_at,due_at,mixer,mixed_at)
    VALUES('done','s','T7',1,'lime',600,1,6,?,4),('unmixed','s','T8',1,'lime',600,1,6,?,NULL)`).run(me,me);
  db.exec(`INSERT INTO review_evidence VALUES
    ('e','s','T7','service',-4,'Tray · 48/100 · 9s late','T7',7)`);
  leave();
  assert.equal(report().reviews.length,1);
  assert.equal(report().reviews[0].table,"T7");
  assert.match(report().reviews[0].detail,/waited a long time/);
});

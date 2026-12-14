import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {closet} from "../dist/server/closet.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {getLayout} from "../dist/server/layout-service.js";
import {Movement} from "../dist/server/movement.js";
import {practice} from "../dist/server/practice.js";
import {orderProteins} from "../dist/server/protein-stock.js";
import {supplier} from "../dist/server/supplier.js";
import {condition,requireFit,spend} from "../dist/server/vitals.js";

const reg=loadContent();
const locked=/five-minute break/;

function fixture(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,0,7,15)});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"Worker",displayName:"River",email:"worker@test.invalid",password:randomUUID()});
  const id=account.characterId;
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get().id;
  const layout=getLayout(db,reg,house,false);
  const join=shift=>{
    db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES(?,?,'open',?,?)")
      .run(shift,house,Date.now(),Date.now()+3600000);
    db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,role_id,position_x,position_y,joined_at,last_seen_at)
      VALUES(?,?,'employee','manager',2.5,2.5,?,?)`).run(shift,id,Date.now(),Date.now());
  };
  join("one");
  const place=(spot,shift="one")=>{
    const room=layout[spot];
    const x=room?room.x+room.width/2:2.5,y=room?room.y+room.height/2:2.5;
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
      .run(x,y,shift,id);
    return {x,y};
  };
  const view=(shift="one")=>condition(db,shift,id,Date.now(),Date.now(),layout);
  const worker=()=>db.prepare("SELECT * FROM shift_presences WHERE service_shift_id='one' AND character_id=?").get(id);
  return {db,id,account,house,join,place,view,worker};
}

for(const spot of ["walkIn","dumpster"]){
  test("zero "+(spot==="walkIn"?"focus":"physical health")+" requires five uninterrupted minutes at "+spot,t=>{
    const {db,id,place,view}=fixture(t);
    const [body,mind]=spot==="walkIn"?[20,100]:[100,20];
    spend(db,"one",id,Date.now(),body,mind);
    t.mock.timers.tick(600000);
    assert.equal(view().physical,100-body);
    assert.equal(view().mental,100-mind);
    assert.equal(view().recoveryUntil,0);
    assert.throws(()=>requireFit(db,"one",id),locked);
    place(spot);
    const end=Date.now()+300000;
    assert.equal(view().recoverySpot,spot);
    assert.equal(view().recoveryUntil,end);
    t.mock.timers.tick(299999);
    db.prepare("UPDATE shift_presences SET last_seen_at=?,direction_x=1 WHERE character_id=?").run(Date.now(),id);
    assert.equal(view().recoveryUntil,end);
    assert.throws(()=>requireFit(db,"one",id),locked);
    t.mock.timers.tick(1);
    requireFit(db,"one",id);
    assert.equal(view().physical,100);
    assert.equal(view().mental,100);
    assert.equal(view().exhausted,false);
    assert.equal(view().recoverySpot,null);
  });
}

test("movement resets the break even if a packet ends where it began, and cannot sprint on zero focus",t=>{
  const {db,id,house,place,view,worker}=fixture(t);
  const {x}=place("walkIn");
  spend(db,"one",id,Date.now(),0,100);
  assert.ok(view().recoveryUntil);
  t.mock.timers.tick(299999);
  const motion=new Movement(db,reg);
  const result=motion.apply(worker(),house,{seq:20,runs:[[1,0,10,true],[-1,0,10,true]]});
  assert.ok(Math.abs(result.x-x)<1e-8);
  assert.equal(view().recoveryUntil,Date.now()+300000);
  t.mock.timers.tick(1000);
  const next=motion.apply(worker(),house,{seq:30,runs:[[1,0,10,true]]});
  assert.ok(Math.abs(next.x-x-reg.walkCellsPerSecond*10/60)<1e-8);
  assert.equal(view().physical,100);
  assert.equal(view().mental,0);
  assert.equal(view().recoveryUntil,Date.now()+300000);
});

test("speed walking can exhaust a worker midway through a movement packet exactly once",t=>{
  const {db,id,house,place,view,worker}=fixture(t);
  const {x}=place("walkIn");
  spend(db,"one",id,Date.now(),99.95,0);
  t.mock.timers.tick(500);
  const motion=new Movement(db,reg);
  const packet={seq:30,runs:[[1,0,30,true]]};
  const result=motion.apply(worker(),house,packet);
  assert.equal(result.exhausted,true);
  assert.ok(Math.abs(result.x-x-reg.walkCellsPerSecond*(5*1.55+25)/60)<1e-8);
  assert.equal(view().physical,0);
  assert.equal(view().exhausted,true);
  assert.equal(motion.apply(worker(),house,packet).exhausted,undefined);
  t.mock.timers.tick(500);
  assert.equal(motion.apply(worker(),house,{seq:60,runs:[[-1,0,30,true]]}).exhausted,undefined);
  assert.equal(view().physical,0);
});

test("walking away and clocking out restart the break, changing shift does not clear the lock",t=>{
  const {db,id,place,view,join}=fixture(t);
  spend(db,"one",id,Date.now(),100,5);
  place("walkIn");
  assert.ok(view().recoveryUntil);
  t.mock.timers.tick(200000);
  place(null);
  assert.equal(view().recoveryUntil,0);
  place("dumpster");
  assert.equal(view().recoveryUntil,Date.now()+300000);
  t.mock.timers.tick(290000);
  db.prepare("UPDATE shift_presences SET left_at=? WHERE character_id=?").run(Date.now(),id);
  db.prepare("UPDATE service_shifts SET state='closed' WHERE id='one'").run();
  t.mock.timers.tick(600000);
  join("two");
  assert.equal(view("two").physical,0);
  assert.equal(view("two").mental,95);
  assert.throws(()=>requireFit(db,"two",id),locked);
  place("walkIn","two");
  assert.equal(view("two").recoveryUntil,Date.now()+300000);
  t.mock.timers.tick(300000);
  assert.equal(view("two").exhausted,false);
});

test("training and supplies respect recovery, with exits and read-only access left available",t=>{
  const {db,id,house,account}=fixture(t);
  db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0 WHERE id=?").run(id,house);
  spend(db,"one",id,Date.now(),0,100);
  const shiftId="one";
  assert.throws(()=>practice(db,reg,id,{shiftId,kind:"scrub"}),locked);
  assert.equal(practice(db,reg,id,{shiftId,leave:true}).left,true);
  assert.throws(()=>closet(db,reg,id,{shiftId,action:"borrow"}),locked);
  assert.doesNotThrow(()=>closet(db,reg,id,{shiftId}));
  assert.throws(()=>supplier(db,reg,account,{restaurantId:house,action:"buy"}),locked);
  assert.doesNotThrow(()=>supplier(db,reg,account,{restaurantId:house,action:"view"}));
  assert.throws(()=>orderProteins(db,house,id,{requestId:randomUUID(),items:[{protein:"steak",portions:1}]}),locked);
});

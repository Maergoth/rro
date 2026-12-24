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
import {condition,requireFit,spend,CARE_MS,DAY_MS,FAST_DRAIN} from "../dist/server/vitals.js";
import {healthCare} from "../dist/server/health-care.js";
import {markWorkPoints} from "../dist/server/floor-work.js";

const reg=loadContent();
const locked=/mental break|first aid kit/;

function fixture(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,0,7,15)});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"Worker",displayName:"River",email:"worker@test.invalid",password:randomUUID()});
  const id=account.characterId;
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get().id;
  const layout=getLayout(db,reg,house,false);
  markWorkPoints(layout,reg);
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
  const care=(action,shiftId="one")=>healthCare(db,reg,id,"",{action,shiftId}).vitals;
  return {db,id,account,house,join,place,view,worker,care};
}

for(const spot of ["walkIn","dumpster"]){
  test("mental care requires an explicit request at "+spot+" with no passive refill",t=>{
    const {db,id,place,view,care}=fixture(t);
    spend(db,"one",id,Date.now(),20,100);
    assert.throws(()=>care("mental","wrong"),{status:403});
    assert.throws(()=>care("mental"),{status:409});
    assert.throws(()=>requireFit(db,"one",id),locked);
    place(spot);
    t.mock.timers.tick(600000);
    assert.equal(view().physical,80);
    assert.equal(view().mental,0);
    assert.equal(view().recoverySpot,spot);
    const first=care("mental");
    assert.equal(first.careUntil,Date.now()+CARE_MS);
    assert.equal(first.mental,5);
    assert.equal(first.physical,80);
    assert.throws(()=>care("mental"),{status:409});
    requireFit(db,"one",id);
    t.mock.timers.tick(CARE_MS);
    assert.equal(care("mental").mental,10);
    assert.equal(view().exhausted,false);
  });
}

test("a depleted worker can walk but cannot sprint, including after a long wait",t=>{
  const {db,id,house,place,view,worker}=fixture(t);
  const {x}=place("walkIn");
  spend(db,"one",id,Date.now(),0,100);
  t.mock.timers.tick(300000);
  const motion=new Movement(db,reg);
  const result=motion.apply(worker(),house,{seq:20,runs:[[1,0,10,true],[-1,0,10,true]]});
  assert.ok(Math.abs(result.x-x)<1e-8);
  t.mock.timers.tick(1000);
  const next=motion.apply(worker(),house,{seq:30,runs:[[1,0,10,true]]});
  assert.ok(Math.abs(next.x-x-reg.walkCellsPerSecond*10/60)<1e-8);
  assert.equal(view().physical,100);
  assert.equal(view().mental,0);
});

test("speed walking can exhaust a worker midway through a movement packet exactly once",t=>{
  const {db,id,house,place,view,worker}=fixture(t);
  const {x}=place("walkIn");
  spend(db,"one",id,Date.now(),100-5*FAST_DRAIN/60,0);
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

test("changing shifts preserves injury, first aid requires the kit and restores only five physical points",t=>{
  const {db,id,place,view,join,care}=fixture(t);
  spend(db,"one",id,Date.now(),100,5);
  place("walkIn");
  assert.throws(()=>care("first-aid"),{status:409});
  db.prepare("UPDATE shift_presences SET left_at=? WHERE character_id=?").run(Date.now(),id);
  db.prepare("UPDATE service_shifts SET state='closed' WHERE id='one'").run();
  assert.throws(()=>care("first-aid"),{status:403});
  t.mock.timers.tick(600000);
  join("two");
  assert.equal(view("two").physical,0);
  assert.equal(view("two").mental,95);
  assert.throws(()=>requireFit(db,"two",id),locked);
  const kit=view("two").firstAid;
  assert.ok(kit);
  const move=db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id='two' AND character_id=?");
  move.run(kit.x-kit.dx*.5,kit.y-kit.dy*.5,id);
  assert.throws(()=>care("first-aid","two"),{status:409});
  move.run(kit.x+kit.dx*.5,kit.y+kit.dy*.5,id);
  const recovered=care("first-aid","two");
  assert.equal(recovered.physical,5);
  assert.equal(recovered.mental,95);
  assert.equal(recovered.exhausted,false);
  place("walkIn","two");
  assert.throws(()=>care("mental","two"),{status:409});
  t.mock.timers.tick(CARE_MS);
  assert.equal(care("mental","two").mental,100);
  t.mock.timers.tick(CARE_MS);
  assert.throws(()=>care("mental","two"),{status:409});
});

test("recovery compounds once per elapsed day, including when the player is away",t=>{
  const {db,id,view}=fixture(t);
  spend(db,"one",id,Date.now(),100,60);
  t.mock.timers.tick(DAY_MS-1);
  assert.equal(view().physical,0);
  t.mock.timers.tick(1);
  requireFit(db,"one",id);
  assert.equal(view().physical,10);
  assert.equal(view().mental,46);
  t.mock.timers.tick(DAY_MS);
  assert.equal(view().physical,19);
  assert.ok(Math.abs(view().mental-51.4)<1e-8);
  spend(db,"one",id,Date.now(),4,0);
  assert.equal(view().physical,15);
  assert.equal(view().recoveryAt,Date.now()+DAY_MS);
  t.mock.timers.tick(DAY_MS);
  assert.equal(view().physical,23.5);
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

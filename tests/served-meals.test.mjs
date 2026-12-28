import test from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { servedMeals } from "../dist/server/service-pass.js";

test("the seated dish changes only after handoff, keeps the recipe, and leaves with the bus tub", t => {
  const db=new DatabaseSync(":memory:");
  t.after(()=>db.close());
  db.exec(`
    CREATE TABLE parties(id,size,unbussed_covers,service_shift_id,departed_at,party_kind);
    CREATE TABLE service_tasks(party_id,state,completed_at,activity_id,context_json);
    INSERT INTO parties VALUES('party',2,0,'shift',NULL,'npc');
  `);
  const meal=()=>servedMeals(db,"shift").get("party");
  const add=(at,c,state="completed")=>db.prepare(`INSERT INTO service_tasks
    VALUES('party',?,?,'server-delivery-seat-match',?)`).run(state,at,JSON.stringify(c));
  const delivered={course:"main",id:"smash",slot:"house",temperature:"medium",
    modifiers:["no-tomato"],sideSlot:"fries",side:"onion-rings",sideModifiers:[]};
  add(0,{menuId:"special",sentBack:true});
  db.exec("UPDATE parties SET unbussed_covers=1");
  assert.deepEqual(meal(),[null,null]);
  add(1,{extra:"garden",part:"starter"});
  db.exec("UPDATE parties SET unbussed_covers=2");
  add(2,{menuId:"special"},"claimed");
  assert.deepEqual(meal(),[{menuId:"garden",side:""},{menuId:"garden",side:""}]);
  add(3,{dinnerTray:1,quantity:1,seatPlan:{targets:[2]},servingDetails:{...delivered,guestVoice:"private"}});
  assert.deepEqual(meal(),[{menuId:"garden",side:""},delivered]);
  add(4,{menuId:"special",quantity:1,dinnerTray:2,orderSide:"Salad",seatPlan:{targets:[1]}});
  add(5,{drinkOnly:true,menuId:"house"});
  add(6,{spilled:true,menuId:"house"});
  add(7,{sentBack:true,menuId:"house"});
  assert.deepEqual(meal(),[{menuId:"special",side:"Salad"},delivered]);
  add(8,{quantity:2,seatPlan:{targets:[2,1]},servingDetails:delivered,orderSide:"Onion rings",secondSide:"Side salad"});
  const second={...delivered,sideSlot:"salad",side:"salad",modifiers:[]};
  assert.deepEqual(meal(),[second,delivered]);
  add(null,{partialDelivery:true,servedAt:9,quantity:2,servedPlaces:[2],menuId:"special",seatPlan:{targets:[1,2]}},"expired");
  assert.equal(meal()[1].menuId,"special");
  assert.deepEqual(meal()[0],second);
  add(10,{recook:true,replacing:[2],quantity:1,seatPlan:{targets:[1]},servingDetails:delivered,orderSide:"Side salad"});
  assert.deepEqual(meal()[0],second);
  db.exec("UPDATE parties SET unbussed_covers=0");
  assert.equal(meal(),undefined);
});

test("player tables show actual partial placements and finish, then keep accepted plates through eating",t=>{
  const db=new DatabaseSync(":memory:");
  t.after(()=>db.close());
  db.exec(`
    CREATE TABLE parties(id,size,unbussed_covers,service_shift_id,departed_at,party_kind);
    CREATE TABLE service_tasks(party_id,state,completed_at,activity_id,context_json);
    INSERT INTO parties VALUES('party',4,0,'shift',NULL,'player');
  `);
  const add=(state,at,c)=>db.prepare("INSERT INTO service_tasks VALUES('party',?,?,'server-delivery-seat-match',?)")
    .run(state,at,JSON.stringify(c));
  const main={menuId:"house",dinnerTray:1,quantity:2,seatPlan:{targets:[3,1]},cookFinishes:["overdone","underdone"]};
  add("claimed",null,{...main,firstHandoffAt:12,handedOut:[4,0]});
  const meal=()=>servedMeals(db,"shift").get("party");
  const counts=new Map();
  const showing=servedMeals(db,"shift","party",counts).get("party");
  assert.equal(counts.get("party"),1);
  assert.deepEqual(showing.map(p=>p?.cookFinish??null),[null,null,null,"overdone"]);
  assert.ok(!JSON.stringify(showing).includes("targets"));
  db.exec("UPDATE service_tasks SET state='open'");
  assert.deepEqual(meal(),showing);
  db.prepare("UPDATE service_tasks SET state='completed',completed_at=15,context_json=?")
    .run(JSON.stringify({...main,returnedIndices:[2],sentBack:true}));
  db.exec("UPDATE parties SET unbussed_covers=1");
  assert.deepEqual(meal().map(p=>p?.cookFinish??null),[null,null,"overdone",null]);
  add("completed",19,{menuId:"house",quantity:1,recook:true,replacing:[2],seatPlan:{targets:[1]},cookFinishes:["on-target"]});
  db.exec("UPDATE parties SET unbussed_covers=2");
  const dinner=meal();
  assert.deepEqual(dinner.map(p=>p?.cookFinish??null),["on-target",null,"overdone",null]);
  add("completed",21,{drinkOnly:true});
  assert.deepEqual(meal(),dinner);
  db.exec("UPDATE parties SET departed_at=30");
  assert.equal(meal(),undefined);
});

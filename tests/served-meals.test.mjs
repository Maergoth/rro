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

import assert from "node:assert/strict";
import test from "node:test";
import {DatabaseSync} from "node:sqlite";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {boardDraft,recipeItem} from "../dist/server/menu-board.js";
import {restaurantMenu} from "../dist/server/menu.js";
import {recipeProtein} from "../dist/server/protein-cuts.js";
import {availableMains} from "../dist/server/protein-stock.js";
import {servedDrinks,servedMeals,servicePass,trayContents} from "../dist/server/service-pass.js";
import {applyPreferences,newPreferences} from "../dist/server/table-conversation.js";

test("local menus are stable across reads, fit their cooking slots and respect authored overrides",t=>{
  const db=createDatabase(":memory:",loadContent());
  t.after(()=>db.close());
  const mains=new Set(),drinks=new Set();
  for(const {id,concept} of db.prepare("SELECT id,concept FROM restaurants WHERE is_npc=1").all()){
    const menu=restaurantMenu(db,id);
    assert.deepEqual(restaurantMenu(db,id).variations,menu.variations);
    boardDraft(menu,menu);
    for(const slot of menu.mains)mains.add(recipeItem(slot,menu).id);
    for(const slot of menu.drinks)drinks.add(recipeItem(slot,menu).id);
    if(concept==="Breakfast Counter")assert.match(recipeItem("house",menu).id,/pancakes|french-toast|egg-muffin|avocado-toast/);
    if(concept==="Seafood House")assert.match(recipeItem("house",menu).id,/salmon|tuna|fish-sandwich/);
  }
  assert.ok(mains.size>=35 && drinks.size>=20);
  const venue="rr-us-mid-atlantic-01";
  db.prepare("INSERT INTO restaurant_menus(restaurant_id,mains_json,drinks_json) VALUES(?,?,?)")
    .run(venue,'["special"]','["berry"]');
  const edited=restaurantMenu(db,venue);
  assert.deepEqual(edited.mains,["special"]);
  assert.deepEqual(edited.variations,{});
});

test("a four-top reserves each meal, and its real recipes follow the trays to the right seats",t=>{
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const venue="rr-us-mid-atlantic-01",shift=live.openShift(venue).id;
  const before=availableMains(db,venue,shift,true);
  // The seed picks separate dishes, independently of the lead budget roll.
  const id=live.createParty(shift,"npc",null,4,0,"test");
  const {guest_voice}=db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(id);
  const {trays,board}=JSON.parse(guest_voice);
  const after=availableMains(db,venue,shift,true);
  assert.equal(trays.flatMap(t=>t.places).length,4);
  assert.ok(new Set(trays.map(t=>t.menuId)).size>1);
  const expected=Array(4).fill(null);
  for(const [i,tray] of trays.entries()){
    const {menuId,places}=tray;
    // A single egg carton supplies muffins, breakfast hash and omelets.
    const reserved=trays.filter(t=>recipeProtein(t.menuId,board)===recipeProtein(menuId,board))
      .reduce((sum,t)=>sum+t.places.length,0);
    assert.equal(before.get(menuId)-after.get(menuId),reserved);
    const task=live.createTask(shift,"server-delivery-seat-match",id,null,
      {part:"main",course:1,tomato:false,dinnerTray:i+1},50);
    const c=JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(task).context_json);
    const pass=servicePass(db,shift).find(row=>row.taskId===task);
    assert.deepEqual(pass.meals,trayContents(c).meals);
    for(const [j,{index,side}] of places.entries()){
      const dish=pass.meals[j];
      assert.equal(dish.id,recipeItem(menuId,board).id);
      assert.equal(dish.side,recipeItem(side,board).id);
      assert.equal(c.seatPlan.targets[j],index+1);
      expected[index]=dish;
    }
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(i+1,task);
    db.prepare("UPDATE parties SET unbussed_covers=unbussed_covers+? WHERE id=?").run(places.length,id);
    assert.deepEqual(servedMeals(db,shift).get(id),expected);
  }
  assert.ok(!servicePass(db,shift).some(r=>r.partyId===id));
});

test("only a handoff fills glasses, each seat drinks at its own pace and refills stay at their seat",t=>{
  const db=new DatabaseSync(":memory:");
  t.after(()=>db.close());
  db.exec(`
    CREATE TABLE parties(id,size,service_shift_id,departed_at,state);
    CREATE TABLE party_orders(party_id,drink_id);
    CREATE TABLE service_tasks(party_id,state,completed_at,activity_id,context_json);
    INSERT INTO parties VALUES('p',3,'s',NULL,'dining');
    INSERT INTO party_orders VALUES('p','soda');
  `);
  const load=()=>servedDrinks(db,"s").get("p");
  const add=(at,c,activity="server-delivery-seat-match")=>db.prepare(
    "INSERT INTO service_tasks VALUES('p','completed',?,?,?)").run(at,activity,JSON.stringify(c));
  const board={variations:{soda:"black-tea"},prices:{}};
  add(1,{board,deliverGlass:true},"server-beverage-discovery");
  add(2,{board,drinkOnly:true,spilled:true});
  assert.equal(load(),undefined);
  add(3,{board,drinkOnly:true,drinkId:"soda",servingDetails:{
    course:"drink",slot:"soda",id:"black-tea",temperature:"warm",modifiers:["lemon"],guestVoice:"private"}});
  const first=load();
  assert.deepEqual(first,load());
  assert.equal(new Set(first.map(d=>d.emptyAt)).size,3);
  for(const cup of first){
    assert.equal(cup.servedAt,3);
    assert.ok(cup.emptyAt>60_000);
    assert.equal(cup.id,"black-tea");
    assert.equal(cup.temperature,"warm");
    assert.deepEqual(cup.modifiers,["lemon"]);
    assert.ok(!("guestVoice" in cup));
  }
  const person=newPreferences("p","T1",["fries"],false,3);
  const refill={part:"refill",refillSeat:2,drinkOnly:true,drinkId:"soda"};
  applyPreferences(refill,"server-delivery-seat-match",JSON.stringify(person),"p");
  assert.deepEqual(refill.seatPlan.targets,[3]);
  assert.equal(trayContents(refill,3).drinks.length,1);
  add(600_000,refill);
  assert.deepEqual(load().slice(0,2),first.slice(0,2));
  assert.equal(load()[2].servedAt,600_000);
  assert.equal(load()[2].id,"soda");
  db.exec("UPDATE parties SET departed_at=610000");
  assert.equal(load(),undefined);
});

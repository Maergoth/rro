import { visualAnswer, pourTime, practicePour } from "./visual-inputs.mjs";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import { once } from "node:events";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { createHttpServer } from "../dist/server/http-server.js";
import {catalog as menuCatalog} from "../dist/server/menu-board.js";
import {audience as menuAudience} from "../dist/server/menu-demand.js";
import { foundRestaurant } from "../dist/server/layout-service.js";
import {ServiceAfterPrep,secondGrill} from "./serving.mjs";
import { drawOrder, restaurantMenu, setMenu, menuDraft } from "../dist/server/menu.js";
import {softDrinkOptions} from "../dist/server/soft-drinks.js";
import {drinkMenu} from "../dist/server/drink-service.js";
import { visualChallenge, judgeStep } from "../dist/server/visual-tasks.js";
import { practice } from "../dist/server/practice.js";
import { checkCents } from "../dist/server/server-tips.js";

const registry = loadContent();
function fixture(t) {
  const db = createDatabase(":memory:", registry);
  t.after(() => db.close());
  const player = username => signup(db, registry, {
    username, displayName: username, email: username + "@example.invalid", password: "Meals4All!",
  }).account.characterId;
  const owner = player("Owner");
  const [id, other] = db.prepare("SELECT id FROM restaurants WHERE status = 'active' LIMIT 2").all().map(row => row.id);
  db.prepare("UPDATE restaurants SET owner_character_id = ?, is_npc = 0 WHERE id = ?").run(owner, id);
  return { db, id, other, owner, player };
}

test("owners can sell 18 distinct entrées with their own prices and prep targets",t=>{
  const {db,id,owner}=fixture(t);
  const dishes=menuCatalog.filter(item=>item.kind==="main" && !item.original);
  const mains=dishes.slice(0,18).map(item=>item.id);
  const draft={mains,bulk:false,prices:{[mains[17]]:745},dailySales:{[mains[17]]:29}};
  setMenu(db,id,owner,draft);
  const menu=restaurantMenu(db,id);
  assert.deepEqual(menu.mains,mains);
  assert.equal(menu.dailySales[mains[17]],29);
  assert.equal(menu.choices.find(c=>c.id===mains[17]).cents,745);
  assert.throws(()=>menuDraft(db,id,owner,{...draft,mains:[...mains,dishes[18].id]}),/18/);
  assert.throws(()=>menuDraft(db,id,owner,{...draft,mains:[dishes[0].base,dishes[0].id],
    variations:{[dishes[0].base]:dishes[0].id}}),/only once/);
  assert.deepEqual(restaurantMenu(db,id).mains,mains);
});

test("owners choose a nonempty menu, and malformed edits cannot overwrite a saved selection", t => {
  const { db, id, other, owner } = fixture(t);
  const initial = restaurantMenu(db, id);
  const otherInitial = restaurantMenu(db, other);
  assert.deepEqual(initial.mains, ["house", "special", "tasting"]);
  assert.equal(initial.bulk, false);
  assert.deepEqual(initial.choices.map(dish => [dish.id, dish.cents, dish.kind]), [
    ["house", 0, "main"], ["special", 800, "main"], ["tasting", 2500, "main"],
  ]);
  const valid = { mains: ["tasting", "special"], bulk: true };
  const saved = setMenu(db, id, owner, valid);
  assert.deepEqual(saved.mains, ["special", "tasting"]);
  assert.equal(saved.bulk, true);
  for (const mains of [undefined, "house", [], ["special", "special"], ["house", "soup"], [1], [{ id: "special" }]]) {
    assert.throws(() => setMenu(db, id, owner, { mains, bulk: false }), { status: 400 });
  }
  for (const bulk of [undefined, 1, "false", null]) {
    assert.throws(() => setMenu(db, id, owner, { mains: ["house"], bulk }), { status: 400 });
  }
  assert.throws(() => setMenu(db, other, owner, valid), { status: 403 });
  assert.throws(() => setMenu(db, "missing", owner, valid), { status: 404 });
  assert.deepEqual(restaurantMenu(db, id), saved);
  assert.deepEqual(restaurantMenu(db, other), otherInitial);
});

test("drinks must be available, unique and nonempty, and old clients preserve the bar menu",t=>{
  const {db,id,owner}=fixture(t);
  assert.deepEqual(restaurantMenu(db,id).drinks,["orange","berry","lime","soda","sunset"]);
  const body={mains:["tasting"],bulk:false};
  setMenu(db,id,owner,{...body,drinks:["lime"]});
  for(const drinks of [null,[],false,"lime",["water"],["lime","lime"],[1]]) {
    assert.throws(()=>setMenu(db,id,owner,{...body,drinks}),{status:400});
  }
  assert.deepEqual(setMenu(db,id,owner,body).drinks,["lime"]);
  assert.deepEqual(restaurantMenu(db,id).drinkChoices.map(d=>d.ml),[320,240,350,300,150]);
});

test("starter fountains have four distinct free pours across house menus and all original ticket slots stay intact",t=>{
  const {db,id,owner}=fixture(t);
  for(const row of db.prepare("SELECT id FROM restaurants WHERE status='active'").all()){
    const menu=restaurantMenu(db,row.id);
    const options=softDrinkOptions(menu.drinks,menu);
    assert.equal(options.length,4);
    assert.equal(new Set(options.map(d=>d.id)).size,4);
    const pours=drinkMenu(menu,[]);
    for(const d of options){
      assert.equal(pours.get(d.id).slot,d.slot);
      assert.ok(d.ml>0 && d.msPerMl>0 && d.color);
    }
  }
  const old=setMenu(db,id,owner,{mains:["house"],bulk:false,drinks:["soda","berry"],variations:{soda:"cola"}});
  const current=setMenu(db,id,owner,{mains:["house"],bulk:false,drinks:["tap-water","tap-iced-tea"]});
  assert.deepEqual(softDrinkOptions(current.drinks,current).map(d=>d.id),["water","iced-tea"]);
  const choices=drinkMenu(current,[{drinkId:"soda",board:old,deliverGlass:true}]);
  assert.equal(choices.get("cola").slot,"soda");
  assert.equal(choices.size,3);
  const challenge=visualChallenge({id:"cup",owner_role_id:"server",activity_id:"server-pour-setup",phase_index:0},
    {menuId:"house",drinkId:"tap-iced-tea",board:current});
  assert.equal(challenge.recipe.drink,choices.get("iced-tea").label);
  assert.equal(challenge.recipe.ml,310);
});

test("sides are included with any main and cannot be replaced by a garnish or an empty selection",t=>{
  const {db,id,owner}=fixture(t);
  const menu=restaurantMenu(db,id);
  assert.deepEqual(menu.sideChoices.map(s=>s.label),["Fries","Side salad","Roasted potatoes","Seasonal vegetables"]);
  assert.deepEqual(menu.sides,["fries","salad","potatoes","vegetables"]);
  const draft={mains:["tasting","house"],drinks:["lime"],bulk:true,pricing:"premium"};
  const preview=menuDraft(db,id,owner,{...draft,sides:["salad"]});
  assert.deepEqual(restaurantMenu(db,id),menu);
  assert.deepEqual(setMenu(db,id,owner,{...draft,sides:["salad"]}),preview);
  assert.deepEqual(preview.choices.map(d=>d.side),Array(3).fill("Side salad"));
  const set=preview.choices.find(d=>d.id==="tasting");
  assert.equal(set.firstCourse.side,"");
  assert.equal(set.secondCourse.side,"Side salad");
  for(const sides of [[],null,{},1,"fries",["salad","salad"],["salad","tomato"],["Herb butter"],["Fries"]]){
    assert.throws(()=>setMenu(db,id,owner,{...draft,sides}),{status:400});
  }
  assert.deepEqual(setMenu(db,id,owner,draft),preview);
  assert.deepEqual(restaurantMenu(db,id),preview);
});

test("optional courses may be disabled separately, with a solo steak when tomato is off",t=>{
  const {db,id,owner}=fixture(t);
  const menu=restaurantMenu(db,id);
  assert.deepEqual(menu.starters,["tomato","garden"]);
  assert.deepEqual(menu.desserts,["cake","sundae"]);
  assert.deepEqual(menu.starterChoices.map(d=>[d.label,d.cents]),[["Grilled tomato",500],["Garden salad",600]]);
  assert.deepEqual(menu.dessertChoices.map(d=>[d.label,d.cents]),[["Chocolate cake",800],["Berry sundae",700]]);
  const base={mains:["tasting"],bulk:false};
  const saved=setMenu(db,id,owner,{...base,starters:["garden"],desserts:[]});
  const steak=selection=>selection.choices.find(d=>d.id==="tasting");
  assert.equal(steak(saved).courses,1);
  assert.equal(steak(saved).label,"Onion steak");
  assert.equal(steak(saved).firstCourse,undefined);
  assert.equal(steak(saved).cents,steak(menu).cents);
  for(const bad of [{starters:null},{starters:["cake"]},{starters:["garden","garden"]},
    {desserts:"sundae"},{desserts:["sundae","sundae"]},{desserts:["garden"]}]){
    assert.throws(()=>setMenu(db,id,owner,{...base,...bad}),{status:400});
  }
  assert.deepEqual(restaurantMenu(db,id),saved);
  assert.deepEqual(setMenu(db,id,owner,base),saved);
  assert.deepEqual(setMenu(db,id,owner,{...base,starters:[],desserts:["cake"]}).starters,[]);
  const restored=setMenu(db,id,owner,{...base,starters:["tomato"]});
  assert.deepEqual(restored.desserts,["cake"]);
  assert.equal(steak(restored).firstCourse.label,"Grilled tomato");
  assert.equal(steak(restored).firstCourse.phaseCounts.inspect,1);
  assert.ok(restored.choices.every(d=>d.phaseCounts.inspect===3));
  assert.equal(steak(restored).courses,2);
});

test("existing restaurant menus gain side and course choices without losing their food, drink or price settings",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-side-menu-")),path=join(dir,"data.sqlite");
  let db=createDatabase(path,registry);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true})});
  const {id}=db.prepare("SELECT id FROM restaurants WHERE status='active' LIMIT 1").get();
  for(const column of ["sides_json","starters_json","desserts_json"])db.exec("ALTER TABLE restaurant_menus DROP COLUMN "+column);
  db.prepare("INSERT INTO restaurant_menus (restaurant_id,mains_json,drinks_json,bulk,pricing) VALUES (?,?,?,1,'premium')")
    .run(id,'["special"]','["soda"]');
  for(let i=0;i<2;i++){
    db.close();
    db=createDatabase(path,registry);
    const menu=restaurantMenu(db,id);
    assert.deepEqual(menu.sides,["fries","salad","potatoes","vegetables"]);
    assert.deepEqual(menu.starters,["tomato","garden"]);
    assert.deepEqual(menu.desserts,["cake","sundae"]);
    assert.deepEqual([menu.mains,menu.drinks,menu.bulk,menu.pricing],[["special"],["soda"],true,"premium"]);
  }
});

test("menu practice honors enabled sides across order taking, plating and service",t=>{
  const {db,id,owner}=fixture(t);
  db.prepare("UPDATE characters SET xp=5 WHERE id=?").run(owner);
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES ('practice',?,'open',?,?)")
    .run(id,Date.now(),Date.now()+3600000);
  db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,role_id,joined_at,last_seen_at)
    VALUES('practice',?,'employee','manager',?,?)`).run(owner,Date.now(),Date.now());
  setMenu(db,id,owner,{mains:["special"],drinks:["soda"],bulk:false,sides:["vegetables","salad"]});
  const exercise={shiftId:"practice",restaurantId:id,roleId:"server",kind:"order",phase:1,
    requestId:randomUUID(),menuId:"special",drinkId:"soda",sideId:"vegetables"};
  const start=options=>practice(db,registry,owner,{...exercise,requestId:randomUUID(),...options});
  const first=start(exercise);
  assert.deepEqual(first.challenge.recipe.options,["Side salad","Seasonal vegetables"]);
  assert.equal(first.challenge.target,1);
  assert.equal(start(exercise).example,first.example);
  assert.throws(()=>start({...exercise,sideId:"salad"}),{status:409});
  for(const sideId of ["fries","potatoes","tomato",null,123])assert.throws(()=>start({sideId}),{status:409});
  assert.equal(start({sideId:undefined}).challenge.recipe.side,"Side salad");
  assert.equal(start({kind:"inspect",roleId:"chef"}).challenge.parts[0].label,"Seasonal vegetables");
  assert.equal(start({kind:"tray",phase:0}).challenge.recipe.side,"Seasonal vegetables");
});

test("all six menu drills and live work share the same pictured recipe and judge",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const {db,id,owner}=fixture(t);
  db.prepare("UPDATE characters SET xp=5 WHERE id=?").run(owner);
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES ('study',?,'open',?,?)")
    .run(id,Date.now(),Date.now()+3*3600000); // One live-length sear for every food/drink pairing.
  db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,role_id,joined_at,last_seen_at)
    VALUES('study',?,'employee','manager',?,?)`).run(owner,Date.now(),Date.now());
  const game={order:["server","seat-order"],prep:["cook","prep"],sear:["cook","heat-control"],
    inspect:["chef","plate-inspection"],pour:["server","pour-setup"],tray:["server","delivery-seat-match"]};
  const {menu}=practice(db,registry,owner,{shiftId:"study"});
  const duo=menu.choices.find(row=>row.id==="tasting");
  assert.deepEqual([duo.firstCourse,duo.secondCourse].map(row=>[row.label,row.targetSeconds]),
    [["Grilled tomato",480],["Onion steak duo",900]]);
  for(const dish of menu.choices)for(const drink of menu.drinkChoices){
    const selection={restaurantId:id,menuId:dish.id,drinkId:drink.id};
    for(const [kind,[roleId,activity]] of Object.entries(game)){
      const input={shiftId:"study",requestId:randomUUID(),roleId,kind,...selection};
      const sample=practice(db,registry,owner,input);
      const {example,challenge,started}=sample;
      const recipe=challenge.recipe;
      assert.equal(recipe.name,dish.label);
      assert.equal(recipe.drink,drink.label);
      assert.deepEqual(recipe.garnish,dish.garnish);
      assert.equal(challenge.kind,kind);
      const answer=kind==="pour"?practicePour(sample):visualAnswer(challenge);
      if(kind==="sear"){
        const pan=practice(db,registry,owner,{...input,example,startCooking:true});
        t.mock.timers.tick(Math.ceil(challenge.target*pan.panScale));
      }else t.mock.timers.tick(kind==="pour"?15000:3000);
      assert.equal(practice(db,registry,owner,{...input,example,started,inputs:answer}).success,true);
      const count=kind==="pour"?drink.mix.length:kind==="order"?3:dish.phaseCounts[kind];
      assert.throws(()=>practice(db,registry,owner,{...input,phase:count,requestId:randomUUID()}),{status:400});
      for(let phase_index=0;phase_index<count;phase_index++){
        const step=visualChallenge({id:example,owner_role_id:roleId,activity_id:roleId+"-"+activity,phase_index},
          {...selection,board:menu});
        assert.equal(step.recipe.id,recipe.id);
        assert.equal(step.recipe.phase,phase_index);
        assert.deepEqual(step.recipe.heat,recipe.heat);
        assert.deepEqual(step.recipe.phaseCounts,recipe.phaseCounts);
        if(!phase_index && kind!=="sear")assert.equal(step.target,challenge.target);
        if(kind==="prep")assert.deepEqual(step.ingredients,dish.garnish);
        if(kind==="order"){
          assert.equal(step.recipe.orderPart,["main","side","drink"][phase_index]);
          assert.equal(step.recipe.optionIds[step.target],phase_index===2?drink.id:dish.id);
          assert.equal(step.recipe.options.length,phase_index===2?5:3);
          const missed=judgeStep(step,[(step.target+1)%3],3000,0);
          assert.equal(missed.outcome,"Guest wanted "+[dish.label,dish.side,drink.label][phase_index]);
        }
        if(kind==="tray")assert.equal(step.parts[0].label,[dish.label,drink.label,dish.label][phase_index]);
        if(kind==="inspect"){
          const finish={house:"Tomato",special:"Herb butter",tasting:"Caramelized onion"}[dish.id];
          assert.equal(step.parts[0].label,[dish.cut,dish.side,finish][phase_index]);
        }
        if(kind==="tray" || kind==="inspect"){
          const sample=practice(db,registry,owner,{...input,phase:phase_index,requestId:randomUUID()});
          assert.deepEqual(sample.challenge.parts,step.parts);
          assert.deepEqual(sample.challenge.sequence,step.sequence);
        }
        if(kind==="pour"){
          const part=drink.mix[phase_index];
          assert.deepEqual(step.mix.parts,drink.mix);
          assert.deepEqual(step.mix.slots,challenge.mix.slots);
          const labels=step.mix.slots.map(i=>step.mix.parts[i].label);
          assert.deepEqual(labels,[...labels].sort((a,b)=>a.localeCompare(b,"en")));
          assert.equal(step.target,part.ml*part.msPerMl);
          assert.deepEqual(step.sequence,[step.mix.slots.indexOf(phase_index),step.target]);
        }
        if(kind==="sear"){
          assert.equal(step.recipe.action,dish.heat[phase_index]);
          if(phase_index===0){
            assert.equal(challenge.target,dish.sear);
            assert.equal(challenge.recipe.portion.thicknessPct,0);
            assert.equal(challenge.recipe.portion.doneness,"Medium");
            assert.equal(step.target,step.recipe.portion.heat);
          }else assert.equal(step.target,[dish.sear,3500,3900][phase_index]);
        }
        assert.equal(judgeStep(step,visualAnswer(step),5000,0).success,true);
      }
    }
  }
  setMenu(db,id,owner,{mains:["tasting"],drinks:["lime"],bulk:false});
  for(const course of [1,2]){
    const tomato=course===1;
    const plate={shiftId:"study",restaurantId:id,menuId:"tasting",drinkId:"lime",course};
    for(const [kind,roleId] of [["prep","cook"],["sear","cook"],["inspect","chef"],["tray","server"]]){
      const {challenge}=practice(db,registry,owner,{...plate,kind,roleId,requestId:randomUUID()});
      assert.equal(challenge.recipe.course,course);
      assert.equal(challenge.recipe.tomato,tomato);
      assert.equal(challenge.recipe.name,tomato?"Grilled tomato":"Onion steak duo");
      assert.equal(challenge.recipe.targetSeconds,tomato?480:900);
      if(kind==="prep")assert.deepEqual(challenge.ingredients,tomato?[0]:[2,3,1]);
      if(kind==="sear")assert.equal(!!challenge.recipe.portion,!tomato);
      if(kind==="inspect")assert.equal(challenge.parts[0].label,tomato?"Grilled tomato":"Steak");
      if(kind==="tray")assert.equal(challenge.parts[0].label,challenge.recipe.name);
    }
  }
  assert.throws(()=>practice(db,registry,owner,{shiftId:"study",requestId:randomUUID(),restaurantId:id,menuId:"house",drinkId:"lime",roleId:"server",kind:"pour"}),{status:409});
  assert.equal(db.prepare("SELECT xp FROM characters WHERE id=?").get(owner).xp,5);
});

test("individual tasting requests and additional orders stay single steaks",()=>{
  for(const request of [{guestChallenge:"tasting-menu"},{reorderStage:"cook"}]){
    const ticket={id:randomUUID(),activity_id:"cook-heat-control",owner_role_id:"cook",phase_index:0};
    const {recipe}=visualChallenge(ticket,{menuId:"tasting",course:1,quantity:1,...request});
    assert.equal(recipe.courses,1);
    assert.equal(recipe.tomato,false);
    assert.equal(recipe.cut,"Steak");
    assert.equal(recipe.targetSeconds,900);
    assert.deepEqual(recipe.heat,["grill","baste","onion"]);
    assert.ok(recipe.portion);
  }
});

test("owners can set daily plans, preserve them across old clients and reject malformed quantities",t=>{
  const {db,id,owner}=fixture(t);
  const basic={mains:["house","special"],bulk:false};
  assert.equal(restaurantMenu(db,id).dailySales.house,10);
  const plan={house:12,special:0,tasting:999,tomato:5};
  const draft=menuDraft(db,id,owner,{...basic,dailySales:plan});
  assert.equal(draft.dailySales.house,12);
  assert.equal(restaurantMenu(db,id).dailySales.house,10);
  setMenu(db,id,owner,{...basic,dailySales:plan});
  setMenu(db,id,owner,basic);
  for(const dailySales of [[],null,3,{missing:4},{house:-1},{special:1000},{house:2.5},{house:"5"}])
    assert.throws(()=>setMenu(db,id,owner,{...basic,dailySales}),{status:400});
  const saved=restaurantMenu(db,id);
  for(const [slot,count] of Object.entries(plan))assert.equal(saved.dailySales[slot],count);
});

test("only an on-duty chef or manager can change another player's menu", t => {
  const { db, id, other, player } = fixture(t);
  const chef = player("Mira");
  const change = (restaurant = id,count=22) => setMenu(db, restaurant, chef, { mains: ["tasting"], bulk: false,dailySales:{tasting:count} });
  db.prepare(`INSERT INTO service_shifts (id, restaurant_id, state, opened_at, closes_at)
    VALUES ('lunch', ?, 'open', ?, ?)`).run(id, Date.now(), Date.now() + 3600000);
  db.prepare(`INSERT INTO shift_presences (service_shift_id, character_id, kind, role_id, joined_at, last_seen_at)
    VALUES ('lunch', ?, 'employee', 'cook', ?, ?)`).run(chef, Date.now(), Date.now());
  assert.throws(change, { status: 403 });
  db.exec("UPDATE shift_presences SET role_id = 'chef' WHERE service_shift_id = 'lunch'");
  assert.deepEqual(change().mains, ["tasting"]);
  assert.equal(restaurantMenu(db,id).dailySales.tasting,22);
  db.exec("UPDATE shift_presences SET role_id = 'manager' WHERE service_shift_id = 'lunch'");
  assert.equal(change(id,7).dailySales.tasting,7);
  assert.throws(() => change(other), { status: 403 });
  db.exec("UPDATE shift_presences SET left_at = 1 WHERE service_shift_id = 'lunch'");
  assert.throws(change, { status: 403 });
  db.exec("UPDATE shift_presences SET left_at = NULL, kind = 'guest' WHERE service_shift_id = 'lunch'");
  assert.throws(change, { status: 403 });
  db.exec("UPDATE shift_presences SET kind = 'employee' WHERE service_shift_id = 'lunch'");
  db.exec("UPDATE service_shifts SET state = 'closed' WHERE id = 'lunch'");
  assert.throws(change, { status: 403 });
});

test("draws rescale the enabled weights and 20% of bulk rolls double the count at the same unit price", t => {
  const { db, id, owner } = fixture(t);
  let roll = 0;
  t.mock.method(Math, "random", () => roll);
  function counts(total) {
    const result = {};
    for (let i = 0; i < total; ++i) {
      roll = (i + 0.5) / total;
      const order = drawOrder(db, id);
      assert.equal(order.quantity, 1);
      result[order.menuId] = (result[order.menuId] || 0) + 1;
    }
    return result;
  }
  assert.deepEqual(counts(100), { house: 70, special: 22, tasting: 8 });
  setMenu(db, id, owner, { mains: ["special", "tasting"], bulk: false });
  assert.deepEqual(counts(30), { special: 22, tasting: 8 });
  setMenu(db, id, owner, { mains: ["tasting"], bulk: true });
  for (let i = 0; i < 100; ++i) {
    roll = i / 100;
    assert.deepEqual(drawOrder(db, id), { menuId: "tasting", orderCents: 2500, quantity: i < 20 ? 2 : 1 });
  }
});

function kitchen(t) {
  const db = createDatabase(":memory:", registry);
  const live = new ServiceAfterPrep(db, registry, 10, 5, false, true);
  t.after(() => { live.stop(); db.close(); });
  const register = username => signup(db, registry, {
    username, displayName: username, email: username + "@example.invalid", password: "Meals4All!",
  });
  const { account: owner, sessionToken } = register("Owner");
  const second = register("River");
  const regionId = "us-mid-atlantic";
  const { id } = foundRestaurant(db, registry, owner, { name: "Twin Plates", regionId, finance: true });
  return { db, live, id, owner, sessionToken, second, regionId };
}

test("the pass reports holding time separately from plating accuracy before delivery",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,14,18)});
  const {db,live,id,owner}=kitchen(t);
  setMenu(db,id,owner.characterId,{mains:["house"],drinks:["soda"],bulk:true});
  const shiftId=live.openShift(id,owner).id;
  live.join(owner,shiftId,{kind:"employee",roleId:"chef"});
  const send=(type,payload)=>live.handleCommand(owner,{id:randomUUID(),type,shiftId,payload});
  const view=()=>live.view(live.snapshot(shiftId),owner.characterId);
  t.mock.timers.tick(45000);
  const tables=view().parties.slice(0,2);
  assert.equal(tables.length,2);
  const results=tables.map(({id:party},i)=>{
    // Two equally good doubles. Only the age of the first cooked plate differs.
    const age=i?45000:2000;
    const ctx={menuId:"house",quantity:2,course:1,unitCents:0};
    // A randomly generated single burger can request no tomato and skip the garnish step.
    db.prepare(`UPDATE party_orders SET quantity=2,order_cents=0,
      guest_voice=json_remove(guest_voice,'$.npcChoice') WHERE party_id=?`).run(party);
    for(const plate of [1,2]){
      const heat=live.createTask(shiftId,"cook-heat-control",party,null,{...ctx,plate});
      db.prepare("UPDATE service_tasks SET state='completed',score_total=95,action_count=1,completed_at=? WHERE id=?")
        .run(Date.now()-(plate===1?age:1000),heat);
    }
    const taskId=live.createTask(shiftId,"chef-plate-inspection",party,null,{...ctx,chainIndex:6});
    send("task.claim",{taskId,visual:true});
    const entry=view().pass.find(r=>r.taskId===taskId);
    assert.equal(Date.now()-entry.oldestReadyAt,age);
    assert.deepEqual(entry.plates[0].lamp,{graceMs:12000,fadeMs:120000,maxLoss:30});
    let result;
    for(const [phase,part] of ["main","side","garnish"].entries()){
      const {challenge}=view().tasks.find(t=>t.id===taskId);
      assert.equal(challenge.parts[0].kind,part);
      result=send("task.action",{taskId,phase,inputs:visualAnswer(challenge)});
      assert.equal(result.completed,phase===2);
    }
    assert.equal(result.assessment.match,100);
    assert.equal(result.assessment.plates.length,2);
    const pickup=view().pass.find(r=>r.partyId===party);
    assert.equal(pickup.stage,"ready");
    assert.equal(pickup.oldestReadyAt,entry.oldestReadyAt);
    return result.assessment.plates;
  });
  assert.deepEqual(results[0],results[1]);
});

test("one plate returned from a double starts its own lamp clock and retains no superseded pan",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,14,18)});
  const {db,live,id,owner}=kitchen(t);
  const shift=live.openShift(id,owner).id;
  live.join(owner,shift,{kind:"employee",roleId:"chef"});
  const view=()=>live.view(live.snapshot(shift),owner.characterId);
  const party=view().parties[0].id;
  const ctx={menuId:"house",course:1,quantity:2,orderedAt:Date.now()};
  const task=(activity,extra={})=>live.createTask(shift,activity,party,null,{...ctx,...extra});
  const finish=id=>db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),id);
  const rows=()=>view().pass.filter(row=>row.partyId===party);
  for(const plate of [1,2])finish(task("cook-heat-control",{plate}));
  assert.equal(rows()[0].readyCount,2);
  const remake={quantity:1,plate:1,recook:true,originalCookMs:14000};
  const returned=task("cook-heat-control",remake);
  // The old delivery may sort after the replacement cook in the same tick.
  finish(task("server-delivery-seat-match",{sentBack:true}));
  assert.deepEqual(rows(),[]);
  t.mock.timers.tick(18000);
  finish(returned);
  assert.equal(rows()[0].oldestReadyAt,Date.now());
  const retry=task("cook-heat-control",remake);
  assert.deepEqual(rows(),[]);
  t.mock.timers.tick(12000);
  finish(retry);
  const next=task("server-delivery-seat-match",remake);
  const [order,...others]=rows();
  assert.equal(order.taskId,next);
  assert.deepEqual(others,[]);
  assert.equal(order.recook,true);
  assert.equal(order.quantity,1);
  assert.equal(order.oldestReadyAt,Date.now());
  assert.deepEqual(order.plates,[{number:1,ready:true,readyAt:Date.now(),lamp:{graceMs:12000,fadeMs:28000,maxLoss:30}}]);
  assert.doesNotMatch(JSON.stringify(order),/standards|threshold|refire/i);
  finish(next);
  assert.deepEqual(rows(),[]);
});

test("the authenticated restaurant menu endpoint saves edits and rejects an unauthorised writer", async t => {
  const { db, live, id, sessionToken, second } = kitchen(t);
  const server = createHttpServer(db, registry, live);
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  try {
    const url = "http://127.0.0.1:" + server.address().port + "/v1/restaurants/" + id + "/menu";
    const request = (token, body, path="") => fetch(url+path, {
      method: body ? "POST" : "GET",
      headers: { authorization: "Bearer " + token, "content-type": "application/json" },
      body: JSON.stringify(body),
    });
    const first = await request(sessionToken);
    assert.equal(first.status, 200);
    const rates={includedRecipes:6,extraRecipeCents:1500,includedDressings:4,dressingUpkeepCents:500};
    assert.deepEqual(await first.json(), {...restaurantMenu(db, id),catalog:menuCatalog,baseCents:menuAudience(db,id,registry).base,
      ...rates,menuUpkeepCents:15000});
    const trial=await request(sessionToken,{mains:["special"],drinks:["soda"],sides:["fries"],starters:[],desserts:[],bulk:false},"/preview");
    assert.equal(trial.status,200);
    const estimate=await trial.json();
    assert.equal(estimate.menuUpkeepCents,0);
    assert.ok(estimate.plans.every(p=>p.menuUpkeepCents===0 && p.menuShareCents===0));
    assert.equal(typeof estimate.customOrderChance,"number");
    assert.equal(typeof estimate.varietyHappiness,"number");
    assert.equal((await (await request(sessionToken)).json()).menuUpkeepCents,15000);
    const save = await request(sessionToken, { mains: ["special"], sides:["fries","vegetables"], bulk: true });
    assert.equal(save.status, 200);
    const updated = await save.json();
    assert.deepEqual(updated.mains, ["special"]);
    assert.deepEqual(updated.sides,["fries","vegetables"]);
    assert.equal(updated.bulk, true);
    assert.equal(updated.menuUpkeepCents,9000);
    assert.equal((await request(second.sessionToken, { mains: ["tasting"], bulk: false })).status, 403);
    assert.equal((await request(sessionToken, { mains: [], bulk: true })).status, 400);
    assert.deepEqual(await (await request(sessionToken)).json(), updated);
  } finally {
    server.close();
  }
});

test("a seated party keeps its duo, each course starts a fresh clock and two cooks share one main inspection", t => {
  t.mock.timers.enable({ apis: ["Date"], now: Date.UTC(2027, 3, 16, 16) });
  const { db, live, id, owner, second, regionId } = kitchen(t);
  // A double tasting requires a high-spending table even with a value cover.
  db.prepare("UPDATE restaurants SET rating=5 WHERE id=?").run(id);
  setMenu(db, id, owner.characterId, { mains: ["tasting"],drinks:["lime"],sides:["salad","potatoes"], bulk: true, pricing:"value" });
  const random = t.mock.method(Math, "random", () => 0);
  const shiftId = live.openShift(id, owner).id;
  random.mock.restore();
  secondGrill(db,shiftId);
  const partyId = live.snapshot(shiftId).parties[0].id;
  const order = () => live.snapshot(shiftId).parties.find(party => party.id === partyId).order;
  const saved = () => db.prepare("SELECT * FROM party_orders WHERE party_id = ?").get(partyId);
  // Isolate the fixed-price duo from optional purchases and paid add-ins.
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(json_remove(guest_voice,'$.npcChoice','$.npcDrinks'),
    '$.plan.refill','','$.plan.after','','$.plan.dessert','') WHERE party_id=?`).run(partyId);
  const atSeating = saved();
  assert.equal(JSON.parse(atSeating.guest_voice).plan.starter,"tomato");
  const baseCheck=checkCents(db,partyId);
  assert.equal(atSeating.order_cents, 2500);
  assert.equal(atSeating.drink_id,"lime");
  assert.equal(atSeating.price_delta,-200);
  assert.deepEqual(order(), { canReorder:false, reorder:null, mains: ["tasting"], main: "tasting", quantity: 2, bulk: true });
  setMenu(db, id, owner.characterId, { mains: ["house"],drinks:["soda"],sides:["fries"], bulk: false, pricing:"premium" });
  assert.deepEqual(saved(), atSeating);
  assert.deepEqual(order(), { canReorder:false, reorder:null, mains: ["tasting"], main: "tasting", quantity: 2, bulk: true });

  db.prepare(`INSERT INTO employments (id, character_id, restaurant_id, region_id, role_id, hired_at)
    VALUES (?, ?, ?, ?, 'cook', ?)`).run(randomUUID(), second.account.characterId, id, regionId, Date.now());
  const cooks = [owner, second.account];
  for (const cook of cooks) live.join(cook, shiftId, { kind: "employee", roleId: "cook" });
  const tasks = () => live.snapshot(shiftId).tasks.filter(task => task.partyId === partyId);
  const send = (who, type, payload) => live.handleCommand(who, { id: randomUUID(), type, shiftId, payload });
  const start = (who, taskId) => send(who, "task.claim", { taskId, visual: true });
  let chosenTone,rapport;
  const play = (who, task) => {
    const inputs=visualAnswer(task.challenge);
    if(task.challenge.conversation?.part==="tone")chosenTone=task.challenge.target;
    const result = send(who, "task.action", {
      taskId: task.id, phase: task.phaseIndex, inputs,
    });
    if(task.challenge.conversation?.part==="tone")rapport=result.rapport;
    assert.equal(result.success, true);
    return result;
  };
  for (const activity of ["host-busser-arrival-dialogue", "server-contextual-greeting",
    "server-beverage-discovery", "server-seat-order", "cook-knife-prep"]) {
    const [next] = tasks();
    assert.equal(next.activityId, activity);
    const drinksServed=()=>live.snapshot(shiftId).parties.find(p=>p.id===partyId).drinksServed;
    if(activity==="server-beverage-discovery"){
      assert.ok(next.priority>110);
      assert.equal(drinksServed(),false);
    }
    start(owner, next.id);
    assert.equal(next.phaseCount,({"host-busser-arrival-dialogue":1,"server-contextual-greeting":2,"server-beverage-discovery":2,"server-seat-order":1,"cook-knife-prep":1})[activity]??3);
    if(activity==="host-busser-arrival-dialogue"){
      const p=live.snapshot(shiftId).parties.find(p=>p.id===partyId);
      assert.equal(next.context.seating.guests,p.size);
      assert.equal(next.context.seating.table,p.tableLabel);
      assert.ok(next.context.seating.capacity>=p.size);
    }
    for (let step = 0; step < next.phaseCount; ++step) {
      const [current] = tasks();
      if(activity==="cook-knife-prep"){
        assert.equal(current.context.tomato,true);
        assert.equal(current.context.course,1);
        assert.equal(current.context.targetSeconds,480);
        assert.equal(current.challenge.recipe.cut,"Grilled tomato");
        assert.deepEqual(current.challenge.ingredients,[0]);
      }
      if(current.challenge.conversation){
        const line=current.challenge.conversation;
        const parts=activity==="server-contextual-greeting"?["tone","drink"]:["starter"];
        assert.equal(line.part,parts[step]);
        if(line.part==="drink")assert.deepEqual(line.ids,["lime"]);
        if(line.part==="starter")assert.ok(line.ids.includes("tomato"));
      }
      if(current.challenge.kind==="pour")assert.equal(current.challenge.recipe.drink,"Lime soda");
      if(current.challenge.kind==="pour")t.mock.timers.tick(pourTime(current.challenge));
      play(owner, current);
    }
    if(activity==="server-beverage-discovery"){
      assert.equal(drinksServed(),false);
      const [glass]=tasks();
      assert.ok(glass.context.drinkOnly);
      start(owner,glass.id);
      play(owner,tasks()[0]);
      assert.equal(drinksServed(),true);
      assert.equal(tasks().length,0);
      t.mock.timers.tick(120000);
      for(const cook of cooks)live.heartbeat(cook,shiftId);
      live.tick();
    }
  }
  const plates = () => tasks().sort((a, b) => a.context.plate - b.context.plate);
  const pass=()=>live.view(live.snapshot(shiftId),owner.characterId).pass.filter(row=>row.partyId===partyId);
  assert.deepEqual(pass(),[]);
  const initialOrder=Date.now();
  let orderedAt=initialOrder,firstReadyAt;
  const stock=()=>db.prepare("SELECT SUM(portions) n FROM protein_lots WHERE restaurant_id=? AND protein='medallion'").get(id).n;
  const before=stock();
  const checkClock=(task,course)=>{
    assert.equal(task.context.course,course);
    assert.equal(task.context.tomato,course===1);
    assert.equal(task.context.orderedAt,orderedAt);
    assert.equal(task.context.targetSeconds,course===1?480:900);
  };
  const serve=course=>{
    for(const [activity,stage] of [["chef-plate-inspection","plating"],["server-delivery-seat-match","ready"]]){
      const [task]=tasks();
      assert.equal(task.activityId,activity);
      checkClock(task,course);
      const [entry]=pass();
      assert.equal(entry.stage,stage);
      assert.equal(entry.course,course);
      assert.equal(entry.courses,2);
      assert.equal(entry.cut,course===1?"Grilled tomato":"Steak");
      assert.equal(entry.taskId,task.id);
      assert.ok(entry.plates.every(p=>p.ready && p.readyAt!==null));
      assert.equal(entry.readyCount,2);
      assert.deepEqual(entry.missing,[]);
      assert.equal(entry.oldestReadyAt,firstReadyAt);
      assert.equal(entry.drink,null);
      if(stage==="plating"){
        start(second.account,task.id);
        t.mock.timers.tick(1500);
        send(second.account,"task.release",{taskId:task.id});
        assert.equal(pass()[0].oldestReadyAt,firstReadyAt);
        assert.ok(Date.now()-pass()[0].oldestReadyAt>=1500);
      }
      start(owner,task.id);
      for(let phase=0;phase<task.phaseCount;phase++){
        const [current]=tasks();
        assert.equal(current.challenge.recipe.quantity,2);
        assert.equal(current.challenge.parts.length,2);
        assert.ok(current.challenge.parts.every(part=>part.kind!=="drink"));
        assert.equal(current.challenge.recipe.tomato,course===1);
        const result=play(owner,current);
        if(stage==="ready" && result.completed){
          assert.equal(result.returnedPlates,0);
          const elapsed=Date.now()-orderedAt;
          assert.equal(result.mealWaitPenalty,0);
          if(course===1){
            assert.ok(elapsed>480000 && elapsed<540000);
            assert.equal(result.mealLateSeconds,Math.floor((elapsed-480000)/1000));
            assert.equal(result.mealInGrace,1);
          }else{
            assert.ok(elapsed<900000 && Date.now()-initialOrder>990000);
            assert.equal(result.mealLateSeconds,0);
            assert.equal(result.mealInGrace,0);
          }
        }
      }
    }
  };
  // Hold the order before firing. The starter will reach the table just
  // inside its grace period while both plates are still fresh.
  t.mock.timers.tick(250000);
  assert.equal(plates().length,2);
  const starters=plates().map((plate,i)=>{
    checkClock(plate,1);
    assert.equal(plate.context.orderCents,0);
    const who=cooks[i];
    const {challenge}=start(who,plate.id);
    assert.equal(plate.phaseCount,1);
    assert.equal(challenge.recipe.cut,"Grilled tomato");
    assert.equal(challenge.recipe.tomato,true);
    assert.equal(challenge.recipe.portion,undefined);
    const payload={taskId:plate.id,phase:0};
    const {panScale}=send(who,"kitchen.start",payload);
    assert.equal(Math.round(challenge.target*panScale),240000);
    return {who,payload};
  });
  t.mock.timers.tick(240000);
  for(const {who,payload} of starters){
    assert.equal(send(who,"kitchen.turn",payload).success,true);
    if(pass()[0].readyCount===1){
      assert.deepEqual(pass()[0].missing,[2]);
      firstReadyAt=pass()[0].oldestReadyAt;
    }
  }
  assert.equal(stock(),before);
  assert.equal(pass()[0].cut,"Grilled tomato");
  serve(1);
  assert.equal(stock(),before);
  assert.equal(checkCents(db,partyId),baseCheck+200,"only the lime soda has been sold");
  assert.deepEqual(pass(),[]);
  const [mainOrder]=tasks();
  assert.equal(mainOrder.activityId,"server-seat-order");
  assert.equal(mainOrder.phaseCount,3);
  start(owner,mainOrder.id);
  for(const part of ["main","side","side"]){
    const [task]=tasks();
    const line=task.challenge.conversation;
    assert.equal(line.part,part);
    if(part==="main")assert.deepEqual(line.ids,["tasting"]);
    else {
      assert.deepEqual(line.ids,["salad","potatoes"]);
      assert.ok(line.ids.includes(JSON.parse(atSeating.guest_voice).side));
    }
    play(owner,task);
  }
  orderedAt=Date.now();
  const [prep]=tasks();
  assert.equal(prep.activityId,"cook-knife-prep");
  checkClock(prep,2);
  start(owner,prep.id);
  assert.equal(prep.phaseCount,1);
  for(let phase=0;phase<prep.phaseCount;phase++){
    const [step]=tasks();
    assert.equal(step.challenge.kind,"prep");
    assert.equal(step.challenge.recipe.cut,"Steak");
    assert.deepEqual(step.challenge.ingredients,[2,3,1]);
    play(owner,step);
  }
  // The main's wait plus even the fastest steak spans the original deadline.
  t.mock.timers.tick(170000);
  assert.deepEqual(plates().map(p => [p.activityId, p.context.menuId, p.context.orderCents, p.context.plate]), [
    ["cook-heat-control", "tasting", 2500, 1], ["cook-heat-control", "tasting", 2500, 2],
  ]);
  plates().forEach((plate, i) => start(cooks[i], plate.id));
  const inspections = () => db.prepare(`SELECT id FROM service_tasks WHERE party_id = ?
    AND activity_id = 'chef-plate-inspection' AND json_extract(context_json,'$.course')=2`).all(partyId);
  for (let step = 0; step < 3; ++step) {
    const [first, secondPlate] = plates();
    assert.equal(first.claimedByCharacterId, owner.characterId);
    assert.equal(secondPlate.claimedByCharacterId, second.account.characterId);
    // Independent normal-heat pans. Neither unlocks an inspection alone.
    const cooking = [first,secondPlate].map((plate,i)=>{
      checkClock(plate,2);
      assert.equal(plate.challenge.recipe.cut,"Steak");
      assert.equal(plate.challenge.recipe.tomato,false);
      const payload={taskId:plate.id,phase:step,rotation:visualAnswer(plate.challenge)[1]};
      const { panScale }=send(cooks[i],"kitchen.start",payload);
      return {payload,cook:cooks[i],readyAt:Date.now()+Math.ceil(panScale*plate.challenge.target)};
    }).sort((a,b)=>a.readyAt-b.readyAt);
    for (const [index,pan] of cooking.entries()) {
      t.mock.timers.tick(pan.readyAt-Date.now());
      const result=send(pan.cook,"kitchen.turn",pan.payload);
      assert.equal(result.success,true);
      assert.equal(result.assessment.match,100);
      assert.equal(result.assessment.action,["Sear","Butter baste","Finish onions"][step]);
      assert.equal(result.completed,step===2);
      if (index===0) {
        assert.equal(inspections().length,0);
        if(step===2){
          assert.ok(Date.now()>firstReadyAt,"a new course starts its own pass age");
          firstReadyAt=Date.now();
          assert.equal(pass()[0].stage,"waiting");
          assert.equal(pass()[0].taskId,"");
          assert.equal(pass()[0].plates.filter(p=>p.ready).length,1);
          assert.equal(pass()[0].readyCount,1);
          assert.deepEqual(pass()[0].missing,[pan.cook===owner?2:1]);
          assert.equal(pass()[0].oldestReadyAt,firstReadyAt);
        }
      }
    }
  }
  assert.equal(inspections().length, 1);
  assert.deepEqual(tasks().map(task => task.activityId), ["chef-plate-inspection"]);
  assert.equal(stock(),before-2);
  serve(2);
  assert.equal(checkCents(db,partyId),baseCheck+5200,"the same bill adds precisely two steaks");
  assert.deepEqual(pass(),[]);
  for(const cook of cooks)live.heartbeat(cook,shiftId);
  assert.equal(tasks().length,0,"The guests eat before the two-bite check");
  t.mock.timers.tick(120000);
  for(const cook of cooks)live.heartbeat(cook,shiftId);
  live.tick();
  assert.equal(tasks()[0].activityId,"server-two-bite-check");
  const extras=db.prepare(`SELECT SUM(json_extract(context_json,'$.orderCents')) total FROM service_tasks WHERE party_id=?`).get(partyId);
  assert.equal(extras.total,5200);
  assert.ok([0,1,2,3].includes(chosenTone));
  const after=saved();
  assert.ok(rapport>=65);
  assert.deepEqual(JSON.parse(after.guest_voice),{...JSON.parse(atSeating.guest_voice),tone:chosenTone,rapport});
  assert.deepEqual({...after,guest_voice:atSeating.guest_voice},{...atSeating});
});

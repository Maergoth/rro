import assert from "node:assert/strict";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {restaurantMenu} from "../dist/server/menu.js";
import {recipeItem} from "../dist/server/menu-board.js";
import {venueFormat} from "../dist/server/npc-venues.js";
import {recipeProtein} from "../dist/server/protein-cuts.js";
import {availableMains,totalCuts,receive} from "../dist/server/protein-stock.js";

const reg=loadContent();

test("NPC menus scale with the venue and preserve the chef's total number of planned covers",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const sizes={small:[7,10],district:[10,12],hall:[13,14],flagship:[16,16]};
  const breakfasts=new Set();
  for(const {id,concept,build_width} of db.prepare("SELECT id,concept,build_width FROM restaurants WHERE is_npc=1").all()){
    const menu=restaurantMenu(db,id);
    const venue=venueFormat(id,build_width);
    const [min,max]=sizes[venue?.scale??"small"];
    assert.ok(menu.mains.length>=min && menu.mains.length<=max,id);
    assert.deepEqual(restaurantMenu(db,id,false).mains,menu.mains,id+" changed with bar availability");
    const dishes=menu.mains.map(key=>recipeItem(key,menu));
    assert.equal(new Set(dishes.map(d=>d.id)).size,dishes.length,id+" repeated a recipe");
    assert.equal(new Set(dishes.map(d=>d.label)).size,dishes.length,id+" repeated a name");
    assert.ok(dishes.every(d=>d.kind==="main" && d.stageSeconds.length>0 && recipeProtein(d.id)),id);
    assert.ok(menu.mains.every(key=>menu.dailySales[key]>0 && menu.choices.some(c=>c.id===key)),id);
    assert.equal(menu.mains.reduce((n,key)=>n+menu.dailySales[key],0),venue?.covers??30,id);
    if(/Breakfast|Bakery|Brunch/.test(concept)){
      assert.ok(dishes.filter(d=>d.family==="Breakfast").length>=4,id);
      breakfasts.add(dishes.map(d=>d.id).sort().join(" "));
    }
    if(/Seafood House|Coastal Grill/.test(concept)){
      assert.ok(dishes.filter(d=>["fish","seafood"].includes(d.protein)).length>=4,id);
    }
  }
  assert.ok(breakfasts.size>=10);
});

test("expanded options have the right cuts on hand and share reservations across recipes",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  for(const id of ["rr-harbor-light","rr-cascade","rr-junction","rr-us-mid-atlantic-01","rr-bellwether"]){
    const menu=restaurantMenu(db,id);
    const available=availableMains(db,id,"no-guests",true,menu);
    const lots=totalCuts(db,id);
    for(const key of menu.mains){
      const cut=recipeProtein(key,menu);
      const stocked=lots.filter(row=>row.protein===cut).reduce((n,row)=>n+row.portions,0);
      assert.ok(stocked>0,id+" has no "+cut+" for "+key);
      assert.equal(available.get(key),stocked,id+" "+key);
    }
  }
});

test("today's existing delivery gains the new proteins just once without restoring sold-out originals",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const id="rr-harbor-light",now=Date.now();
  receive(db,id,now);
  const menu=restaurantMenu(db,id);
  const originals=menu.mains.slice(0,3).map(key=>recipeProtein(key,menu));
  const extra=totalCuts(db,id).find(c=>!originals.includes(c.protein)).protein;
  const sold=originals[0];
  const empty=()=>db.prepare("DELETE FROM protein_lots WHERE restaurant_id=? AND protein IN (?,?)").run(id,sold,extra);
  const available=cut=>totalCuts(db,id).some(c=>c.protein===cut);
  empty();
  db.prepare("UPDATE npc_protein_deliveries SET menu_seeded=1 WHERE restaurant_id=?").run(id);
  receive(db,id,now);
  assert.equal(available(extra),true);
  assert.equal(available(sold),false);
  empty();
  receive(db,id,now);
  assert.equal(available(extra),false);
  assert.equal(available(sold),false);
});

test("a custom board on the flagship keeps its recipes, prices and sales plan after reopening",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const id="rr-harbor-light";
  const row=db.prepare("SELECT board_json FROM restaurant_menus WHERE restaurant_id=?").get(id);
  const board=JSON.parse(row.board_json);
  board.prices.special=250;
  board.dailySales.tasting=5;
  db.prepare("UPDATE restaurant_menus SET board_json=? WHERE restaurant_id=?").run(JSON.stringify(board),id);
  const menu=restaurantMenu(db,id);
  assert.deepEqual(menu.mains,["house","special","tasting"]);
  assert.equal(menu.prices.special,250);
  assert.equal(menu.dailySales.tasting,5);
});

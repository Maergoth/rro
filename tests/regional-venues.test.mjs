import assert from "node:assert/strict";
import test from "node:test";
import {mkdtempSync,rmSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {restaurantMenu} from "../dist/server/menu.js";
import {boardDraft,recipeItem} from "../dist/server/menu-board.js";
import {availableMains} from "../dist/server/protein-stock.js";

const content=loadContent();
test("regional lunch specials are distinct, stocked and costed in real service slots",t=>{
  const db=createDatabase(":memory:",content);
  t.after(()=>db.close());
  const regions=new Map(),songs=new Set();
  for(const {id,region_id,playlist} of db.prepare("SELECT * FROM restaurants WHERE concept='Lunch Bar' AND is_npc=1").all()){
    const menu=restaurantMenu(db,id,false);
    boardDraft(menu,menu);
    const stocked=availableMains(db,id,"no-guests",true,menu);
    for(const key of menu.mains)assert.ok(stocked.get(key)>0,id+" missing stock for "+key);
    assert.equal(menu.mains.reduce((n,key)=>n+menu.dailySales[key],0),30);
    const signature=["house","special","tomato","potatoes","soda","cake"].map(key=>recipeItem(key,menu).id).join(" ");
    regions.set(region_id,signature);
    songs.add(playlist);
  }
  assert.equal(regions.size,13);
  assert.equal(new Set(regions.values()).size,13);
  assert.equal(regions.get("jp-kanto"),"tuna teriyaki-bowl dumplings rice black-tea cheesecake");
  assert.equal(regions.get("mx-yucatan"),"quesadilla fish-tacos peppers coconut-rice orange-juice flan");
  assert.ok(songs.size>=8);
});

test("opening a saved district leaves chef edits, music and unseeded legacy menus alone",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-local-venues-")),file=join(dir,"world.sqlite");
  let db=createDatabase(file,content);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true});});
  const edited="rr-jp-kanto-04",legacy="rr-fr-idf-06";
  db.prepare("UPDATE restaurants SET playlist='off' WHERE id=?").run(edited);
  db.prepare(`UPDATE restaurant_menus SET mains_json='["house"]', board_json='{"variations":{"house":"pancakes"},"prices":{"house":325}}' WHERE restaurant_id=?`).run(edited);
  db.prepare("DELETE FROM restaurant_menus WHERE restaurant_id=?").run(legacy);
  const before=restaurantMenu(db,legacy);
  db.close();
  db=createDatabase(file,content);
  assert.equal(db.prepare("SELECT playlist FROM restaurants WHERE id=?").get(edited).playlist,"off");
  const menu=restaurantMenu(db,edited);
  assert.deepEqual(menu.mains,["house"]);
  assert.equal(menu.prices.house,325);
  assert.equal(recipeItem("house",menu).id,"pancakes");
  assert.deepEqual(restaurantMenu(db,legacy),before);
  assert.equal(db.prepare("SELECT 1 FROM restaurant_menus WHERE restaurant_id=?").get(legacy),undefined);
});

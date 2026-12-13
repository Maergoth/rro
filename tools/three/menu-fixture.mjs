// Build the server, stage the Godot project, then run with GODOT set.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {randomUUID} from "node:crypto";
import {mkdirSync,mkdtempSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {signup} from "../../dist/server/auth.js";
import {createDatabase} from "../../dist/server/database.js";
import {loadContent} from "../../dist/server/content.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {LiveService} from "../../dist/server/live-service.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {restaurantMenu} from "../../dist/server/menu.js";
import {grantShiftLoot} from "../../dist/server/inventory-service.js";
const reg=loadContent();
const db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,10,5,false,true);
const http=createHttpServer(db,reg,live);
const ws=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-menu-"));
try {
  const {account,sessionToken}=signup(db,reg,{
    username:"fixture_menu",displayName:"Reese",email:"reese@example.invalid",password:randomUUID()+"Z9!"});
  const id=account.characterId;
  train(db,reg,id,{starter:true,points:1,strengths:["intellect","intellect","luck","intellect","intellect"],
    skills:["chef-expo-1"]});
  buyStartingCar(db,reg,id,{walk:true});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id,"solo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0 WHERE id=?").run(id,house.id);
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),id,house.id,house.region_id,"server",Date.now());
  const balance=()=>db.prepare("SELECT xp,cash_cents FROM characters WHERE id=?").get(id);
  const gear=process.argv.includes("--gear");
  if(gear)for(let i=0;i<2;i++)grantShiftLoot(db,reg,account,"server-orbit-tray","server",4900);
  const initial=balance();
  live.start(false);
  const shift=live.openShift(house.id,null).id;
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"menu.log"),"--script","../../tools/three/check-menu.gd"
  ],{windowsHide:true,timeout:85000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_TEST_SHIFT:shift,RRO_CHECK_GEAR:gear?"1":"0",RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  assert.equal(code,0);
  assert.doesNotMatch(output,/ERROR|WARNING/);
  assert.match(output,/Six stations verified/);
  if(gear){
    assert.match(output,/Off-clock shop verified/);
    assert.match(output,/World shop purchase verified/);
    const receipts=db.prepare("SELECT * FROM character_inventory_events WHERE character_id=? AND json_extract(metadata_json,'$.source')='world'").all(id);
    assert.equal(receipts.length,1);
    assert.equal(receipts[0].quantity_delta,1);
    assert.equal(receipts[0].cash_delta_cents,-reg.roleEquipmentById.get(receipts[0].item_id).priceCents);
    initial.cash_cents+=receipts[0].cash_delta_cents;
    initial.cash_cents-=reg.roleEquipmentById.get("server-click-pen").priceCents;
    const worn=db.prepare("SELECT item_id FROM character_role_loadouts WHERE character_id=? ORDER BY item_id").all(id);
    assert.deepEqual(worn.map(i=>i.item_id),["server-click-pen","server-orbit-tray"]);
  }
  assert.deepEqual(balance(),initial);
  assert.deepEqual(restaurantMenu(db,house.id).drinks,["berry"]);
  assert.deepEqual(restaurantMenu(db,house.id).mains,["special"]);
  assert.equal(restaurantMenu(db,house.id).pricing,"premium");
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM ledger_entries WHERE category='training'").get().n,0);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM training_months WHERE restaurant_id=?").get(house.id).n,1);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM parties WHERE service_shift_id=?").get(shift).n,0);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM training_tables").get().n,0);
  assert.equal(db.prepare("SELECT remaining FROM rested_xp WHERE character_id=?").get(id).remaining,1000);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM training_rewards WHERE character_id=?").get(id).n,1);
  console.log("Training used and released one table. One rested refill, no immediate XP or training charges.");
} finally {
  live.stop();
  ws.close();
  http.close();
  db.close();
}

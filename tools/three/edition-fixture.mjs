// Build the server and stage Godot, then run with --render to save the item cards.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../../dist/server/auth.js";
import {worldDate} from "../../dist/server/calendar.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {equipInventoryItem,grantShiftLoot} from "../../dist/server/inventory-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {gradeChances} from "../../dist/server/shift-loot.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";

const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,10,5,false,true);
const http=createHttpServer(db,reg,live),ws=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-editions-"));
const render=process.argv.includes("--render");
try{
  const {account,sessionToken}=signup(db,reg,{
    username:"fixture_Kai",displayName:"Kai",email:"kai@example.invalid",password:randomUUID()+"Z9!"});
  const id=account.characterId;
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
    skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{walk:true});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id,"solo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),id,house.id,house.region_id,"cook",Date.now());
  const shift=live.openShift(house.id,null);
  const items=reg.content.roleEquipment.items.filter(x=>x.edition?.roleId==="cook");
  const legendary=items.find(x=>x.rarity==="orange");
  const set=items.filter(x=>x.rarity==="purple" && !x.restaurantOnly);
  const second=set.find(x=>x.edition.slotLabel===legendary.edition.slotLabel);
  const [first,...extra]=set.filter(x=>x!==second);
  // Two copies of one piece must not turn on the set until a different one is worn.
  for(const item of [first,first,...extra])grantShiftLoot(db,reg,account,item.id,"cook",0);
  equipInventoryItem(db,reg,account,{itemId:first.id,roleId:"cook",slotId:first.equipSlots[0]});
  const details=JSON.stringify({hours:1,quality:99,tables:0,tipCents:0,basis:"quality",...gradeChances(99)});
  db.prepare("INSERT INTO shift_loot(shift_id,character_id,hour,role_id,offer_id,item_id,price_cents,discount_percent,details_json,state) VALUES(?,?,1,'cook',?,?,?,0,?,'open')")
    .run(shift.id,id,randomUUID(),second.id,second.priceCents,details);
  db.prepare("INSERT INTO world_shop_days(day,item_id,price_cents,stock_limit) VALUES(?,?,?,3)")
    .run(worldDate().ordinal,legendary.id,legendary.priceCents);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"editions.log"),"--script","../../tools/three/check-editions.gd"
  ],{windowsHide:true,timeout:36000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,RRO_TEST_FIRST:first.id,
    RRO_TEST_EXTRA:extra.map(item=>item.id).join(","),RRO_CAREER_TOKEN:sessionToken,
    RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  assert.equal(code,0);
  assert.doesNotMatch(output,/ERROR|WARNING/);
  assert.match(output,/Gear editions verified/);
  const rows=db.prepare("SELECT role_id,item_id FROM character_role_loadouts WHERE character_id=?").all(id);
  assert.deepEqual(rows.filter(x=>x.role_id==="cook").map(x=>x.item_id).sort(),[first.id,legendary.id].sort());
  assert.deepEqual(rows.filter(x=>x.role_id!=="cook").map(x=>x.item_id).sort(),[first.id,second.id].sort());
}finally{
  live.stop();
  ws.close();
  http.close();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}

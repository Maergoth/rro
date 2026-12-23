// Build server and stage Godot. Run with --chef to exercise the hired Chef.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,mkdtempSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../../dist/server/auth.js";
import {createDatabase} from "../../dist/server/database.js";
import {loadContent} from "../../dist/server/content.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {LiveService} from "../../dist/server/live-service.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";

const reg=loadContent(), db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,10,5,false,true);
const http=createHttpServer(db,reg,live), ws=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-stock-"));
const chef=process.argv.includes("--chef"),render=process.argv.includes("--render");
try{
  const hire=name=>signup(db,reg,{username:name,displayName:name,email:name+"@test.invalid",password:randomUUID()+"Z9!"});
  const {account,sessionToken}=hire("Avery");
  const id=account.characterId,owner=chef?hire("Morgan").account.characterId:id;
  train(db,reg,id,{starter:true,points:1,strengths:["intellect","intellect","luck","intellect","intellect"],skills:["chef-expo-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,1,'{}')").run(id);
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id,"solo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0,treasury_cents=120000 WHERE id=?").run(owner,house.id);
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),id,house.id,house.region_id,"chef",Date.now());
  const balance=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents;
  const before=balance();
  live.start(false);
  const shift=live.openShift(house.id,null).id;
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"stock.log"),"--script","../../tools/three/check-stock.gd"
  ],{windowsHide:true,timeout:42000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,RRO_STOCK_ROLE:chef?"chef":"owner",
    RRO_TEST_SHIFT:shift,RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  assert.equal(code,0);
  assert.doesNotMatch(output,/SCRIPT ERROR|WARNING|ERROR:(?! Failed to read the root certificate store\.)/);
  assert.match(output,/Kitchen stock verified/);
  // Closing the test client clocks the chef out. Only restaurant funds pay for deliveries.
  const wages=db.prepare("SELECT wage_cents FROM shift_work WHERE shift_id=? AND character_id=?").get(shift,id);
  assert.equal(balance(),before+(wages?.wage_cents??0));
  assert.equal(db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house.id).treasury_cents,76815);
  const receipts=db.prepare("SELECT * FROM protein_orders WHERE restaurant_id=? ORDER BY rowid").all(house.id);
  assert.equal(receipts.length,3);
  assert.deepEqual(receipts.map(row=>row.subtotal_cents),[26235,11825,125]);
  assert.deepEqual(receipts.map(row=>row.shipping_cents),[0,1500,3500]);
  assert.deepEqual(receipts.map(row=>JSON.parse(row.items_json).length),[14,12,1]);
  const mixed=JSON.parse(receipts[1].items_json);
  assert.equal(mixed.find(item=>item.protein==="steak" && item.whole).whole,2);
  assert.equal(mixed.find(item=>item.protein==="steak" && item.portions).portions,10);
  assert.equal(mixed.find(item=>item.ingredient==="tomato" && item.whole).unitCents,100);
  assert.equal(mixed.find(item=>item.ingredient==="tomato" && item.portions).unitCents,25);
}finally{
  live.stop();
  ws.close();
  http.close();
  db.close();
}

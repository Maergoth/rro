// Test editor inputs against the real HTTP API, using a temporary account.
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
import {LiveService} from "../../dist/server/live-service.js";
import {restaurantMenu} from "../../dist/server/menu.js";
const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,10,5,false,true);
const http=createHttpServer(db,reg,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-price-"));
try{
  const {account,sessionToken}=signup(db,reg,{username:"menu_pricing",displayName:"Alex",email:"menu@example.invalid",password:randomUUID()+"AA9!"});
  const {id}=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0 WHERE id=?").run(account.characterId,id);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync"]:["--headless","--audio-driver","Dummy"]),
    "--path","apps/client-godot","--log-file",join(scratch,"prices.log"),"--script","../../tools/three/check-prices.gd"
  ],{windowsHide:true,timeout:24000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_MENU_ID:id,RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let log="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{log+=chunk;process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  assert.equal(code,0);
  assert.doesNotMatch(log,/ERROR|WARNING/);
  assert.match(log,/Price book verified/);
  const menu=restaurantMenu(db,id);
  assert.equal(menu.pricing,"premium");
  assert.deepEqual(menu.variations,{house:"smash",soda:"coffee",potatoes:"baked-potato"});
  assert.equal(menu.prices.house,325);
  assert.equal(menu.prices.soda,239);
  assert.equal(menu.prices["tap-cola"],135);
  assert.deepEqual(menu.drinks.slice(-4),["tap-cola","tap-lemonade","tap-iced-tea","tap-water"]);
  assert.equal(menu.prices.potatoes,undefined);
  assert.equal(menu.choices.find(m=>m.id==="house").cents,325);
  assert.equal(menu.choices.find(m=>m.id==="salmon").cents,635);
  assert.equal(menu.dailySales.salmon,47);
  assert.ok(menu.mains.includes("trout"));
  assert.equal(menu.mains.length,18);
  assert.equal(new Set(menu.mains.map(id=>menu.variations[id]??id)).size,18);
}finally{
  http.close();
  db.close();
}

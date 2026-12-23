// Run with GODOT set. Populate an in-memory worker and capture live presence,
// inventory and condition as seen by that player's authenticated client.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {randomUUID} from "node:crypto";
import {mkdirSync,mkdtempSync,writeFileSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {signup} from "../../dist/server/auth.js";
import {createDatabase} from "../../dist/server/database.js";
import {loadContent} from "../../dist/server/content.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {spend} from "../../dist/server/vitals.js";
import {earn,specialize} from "../../dist/server/mastery.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {earnShiftLoot} from "../../dist/server/shift-loot.js";
const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,10,5,false,true);
const http=createHttpServer(db,reg,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-character-"));
try{
  const {account,sessionToken}=signup(db,reg,{username:"duty_profile",displayName:"Reese",email:"profile@example.invalid",password:randomUUID()+"AA9!"});
  const {id,region_id}=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  const who=account.characterId;
  train(db,reg,who,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("dexterity")});
  buyStartingCar(db,reg,who,{bike:true});
  db.prepare("UPDATE characters SET xp=1460 WHERE id=?").run(who);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),who,id,region_id,"server",Date.now());
  for(let i=0;i<47;i++)earn(db,who,"server-beverage-discovery",true);
  specialize(db,reg,who,{node:"server/timing",perk:"drink-forgiveness",level:0});
  db.prepare("UPDATE character_attributes SET value=8 WHERE character_id=? AND attribute_id='dexterity'").run(who);
  db.prepare("INSERT INTO style_items VALUES(?,'lucky-coin',1600,'coin',0,0),(?,'socks',1400,'socks',0,0)").run(who,who);
  db.prepare("INSERT INTO character_inventory VALUES(?,'server-click-pen',1,0,0)").run(who);
  db.prepare("INSERT INTO character_role_loadouts VALUES(?,'server','server-order','server-click-pen',0)").run(who);
  const shift=live.openShift(id,null).id;
  live.join(account,shift,{kind:"employee",roleId:"server"});
  earnShiftLoot(db,shift,who,"server","server",92);
  spend(db,shift,who,Date.now(),10,31);
  spend(db,shift,who,Date.now(),2,1);
  const snapshot=live.view(live.snapshot(shift),who);
  const path=join(scratch,"snapshot.json");
  writeFileSync(path,JSON.stringify(snapshot));
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"profile.log"),"--script","../../tools/three/check-duty-character.gd"
  ],{windowsHide:true,timeout:18000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_PROFILE_STATE:path,RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let log="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{log+=chunk;process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  assert.equal(code,0);
  assert.doesNotMatch(log,/ERROR|WARNING/);
  assert.match(log,/Character checked/);
  assert.deepEqual({...db.prepare("SELECT level,skill_points FROM characters WHERE id=?").get(who)},{level:11,skill_points:0});
  assert.equal(db.prepare("SELECT sum(spent) AS n FROM action_progress WHERE character_id=? AND node GLOB 'server/*'").get(who).n,9);
  assert.equal(db.prepare("SELECT ranks FROM action_perks WHERE character_id=? AND perk='drink-forgiveness'").get(who).ranks,2);
  assert.deepEqual(db.prepare("SELECT perk FROM action_perks WHERE character_id=? AND perk GLOB 'web-*' ORDER BY perk").all(who).map(row=>row.perk),
    ["web-bartender-mixing-large","web-bartender-mixing-small","web-bartender-mixing-tiny",
      "web-chef-leadership-ornate","web-chef-leadership-small","web-chef-leadership-tiny"]);
  assert.equal(db.prepare("SELECT count(*) n FROM shift_presences WHERE left_at IS NULL").get().n,1);
}finally{
  http.close();
  live.stop();
  db.close();
}

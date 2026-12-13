// Disposable account and restaurant. No production session or saves touched.
import {spawn} from "node:child_process";
import {once} from "node:events";
import {randomUUID} from "node:crypto";
import {mkdirSync} from "node:fs";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {signup} from "../../dist/server/auth.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,10,5);
const http=createHttpServer(db,reg,live);
http.listen(0,"127.0.0.1");
await once(http,"listening");
try {
  const {account,sessionToken}=signup(db,reg,{username:"testowner",displayName:"River",email:"river@example.invalid",password:randomUUID()});
  // An established character can afford the premium roadster used by this scene.
  db.prepare("UPDATE characters SET cash_cents=2750000 WHERE id=?").run(account.characterId);
  train(db,reg,account.characterId,{starter:true,points:1,strengths:["intellect","charisma","dexterity","luck","stamina"],
    skills:["server-timing-1"]},"test01"); // Sample a lot containing the Riviera used by this garage test.
  buyStartingCar(db,reg,account.characterId,{sku:"riviera-open-speedster-00"});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(account.characterId);
  db.prepare("UPDATE restaurants SET owner_character_id=?,treasury_cents=2000000 WHERE id=(SELECT id FROM restaurants LIMIT 1)").run(account.characterId);
  mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    "--path","apps/client-godot",...(process.argv.includes("--render")?["--resolution","1600x900","--disable-vsync"]:["--headless"]),
    "--script","../../tools/three/check-owner.gd","--","http://127.0.0.1:"+http.address().port
  ],{windowsHide:true,env:{...process.env,RRO_TEST_TOKEN:sessionToken},timeout:45000});
  let verified=false,failed=false;
  game.stdout.on("data",buf=>{process.stdout.write(buf);if(String(buf).includes("Verified owner session"))verified=true;});
  game.stderr.on("data",buf=>{process.stderr.write(buf);if(String(buf).includes("SCRIPT ERROR"))failed=true;});
  const [status]=await once(game,"exit");
  if(!verified||failed||status!==0)process.exitCode=1;
}finally{
  http.close();live.stop();db.close();
}

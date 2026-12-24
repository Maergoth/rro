// Headless only. Synthetic images and voice samples, two temporary accounts,
// and a real in-memory server. No retained credentials or hardware inputs.
import {spawn} from "node:child_process";
import {once} from "node:events";
import {mkdirSync} from "node:fs";
import {resolve} from "node:path";
import assert from "node:assert/strict";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {signup} from "../../dist/server/auth.js";

const root=resolve("run/phone-comms-"+process.pid);
mkdirSync(root,{recursive:true});
const reg=loadContent(),db=createDatabase(":memory:",reg);
const [a,b]=["Alma","Bruno"].map((name,index)=>{
  const {sessionToken,account}=signup(db,reg,{username:"test_phone_"+name,email:name+"@example.invalid",password:"Testing123",displayName:name});
  db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,?,'{}')").run(account.characterId,index?5:1);
  db.prepare("UPDATE characters SET home_region_id='us-mid-atlantic',cash_cents=1000000 WHERE id=?").run(account.characterId);
  return sessionToken;
});
const live=new LiveService(db,reg,1,1),server=createHttpServer(db,reg,live),ws=attachRealtime(server,db,live);
server.listen(0,"127.0.0.1");
await once(server,"listening");
try{
  const child=spawn(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy","--path","apps/client-godot",
    "--script","../../tools/three/check-phone-comms.gd"],{windowsHide:true,timeout:45000,
    env:{...process.env,APPDATA:root,LOCALAPPDATA:root,XDG_DATA_HOME:root,
      RRO_PHONE_URL:"http://127.0.0.1:"+server.address().port,RRO_PHONE_A:a,RRO_PHONE_B:b}});
  let log="";
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",chunk=>{log+=chunk;process.stdout.write(chunk);});
  const [code]=await once(child,"close");
  assert.equal(code,0);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)/i);
  assert.match(log,/Phone communication checks passed/);
}finally{
  await ws.close();
  live.stop();
  server.close();
  db.close();
}

// Run after build:server with GODOT set to a console executable.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {basename,dirname,join,resolve} from "node:path";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {train} from "../../dist/server/training.js";

const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,1,1);
const http=createHttpServer(db,reg,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-practice-"));
try{
  const {account,sessionToken}=signup(db,reg,{username:"fixture_practice",displayName:"Avery",
    email:"avery@example.invalid",password:randomUUID()+"Q9!"});
  const id=account.characterId;
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  train(db,reg,id,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("luck")});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),id,house.id,house.region_id,"server",Date.now());
  const shift=live.openShift(house.id,null).id;
  live.join(account,shift,{kind:"employee",roleId:"server"});
  const balance=()=>db.prepare("SELECT xp,cash_cents FROM characters WHERE id=?").get(id);
  const before=balance();
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const child=spawn(process.env.GODOT||"godot",["--headless","--audio-driver","Dummy","--path","apps/client-godot",
    "--log-file",join(scratch,"practice.log"),"--script","../../tools/three/check-practice.gd"],
    {windowsHide:true,timeout:60000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
      XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,RRO_TEST_HOUSE:house.id,
      RRO_TEST_SHIFT:shift,RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [child.stdout,child.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [code]=await once(child,"close");
  assert.equal(code,0);
  assert.doesNotMatch(output,/ERROR(?!: Failed to read the root certificate store\.)|WARNING/);
  assert.match(output,/Table interruptions and retry verified/);
  assert.deepEqual(balance(),before);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM training_tables WHERE character_id=?").get(id).n,1);
}finally{
  http.close();
  live.stop();
  db.close();
  if(dirname(resolve(scratch))===resolve(tmpdir()) && basename(scratch).startsWith("rro-practice-"))
    rmSync(scratch,{recursive:true,force:true});
}

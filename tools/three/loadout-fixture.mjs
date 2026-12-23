// One off-duty cook and a clean profile in a temporary, in-memory world.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {chooseStartingHome} from "../../dist/server/housing.js";

const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,10,5,false,true);
const http=createHttpServer(db,reg,live),ws=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-loadout-")),render=process.argv.includes("--render");
const starter=process.argv.includes("--starter");
try{
  const {account,sessionToken}=signup(db,reg,{
    username:"fixture_Lee",displayName:"Lee",email:"lee@example.invalid",password:randomUUID()+"Z9!"});
  const id=account.characterId;
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
    skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("UPDATE style_profiles SET pending=? WHERE character_id=?").run(Number(starter),id);
  const regionId=db.prepare("SELECT region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get().region_id;
  chooseStartingHome(db,id,{action:"family",regionId});
  if(!starter){
    db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id,"solo");
    const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
    db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,id);
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),id,house.id,house.region_id,"cook",Date.now());
  }
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"loadout.log"),"--script","../../tools/three/check-loadout.gd"
  ],{windowsHide:true,timeout:35000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,RRO_CAREER_TOKEN:sessionToken,RRO_BAG_STARTER:String(Number(starter)),
    RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  assert.equal(code,0);
  assert.doesNotMatch(output,/SCRIPT ERROR|ERROR:(?! Failed to read the root certificate store\.)|WARNING/);
  assert.match(output,/Loadout verified/);
  const rows=db.prepare("SELECT item_id,slot,x,y FROM style_items WHERE character_id=?").all(id);
  const belt=rows.find(row=>row.item_id==="canvas-belt"),fancy=rows.find(row=>row.item_id==="star-belt");
  assert.equal(belt.slot,null);
  assert.equal(fancy.slot,"belt");
  assert.equal(fancy.x,-1);
  const towel=rows.find(row=>row.item_id==="towel");
  assert.deepEqual([towel.x,towel.y],[2,1]);
  assert.equal(rows.find(row=>row.item_id==="earring-pair").slot,null);
  assert.equal(rows.find(row=>row.item_id==="timer").slot,null);
  assert.equal(rows.find(row=>row.item_id==="lucky-coin").x,0);
  const hangers=db.prepare("SELECT item_id,wardrobe_id,hanger FROM home_wardrobe_slots WHERE character_id=? ORDER BY hanger").all(id);
  assert.deepEqual(hangers.map(row=>row.item_id),["top-2","legs-2","shoes-1","top-3","top-4","legs-1"]);
  assert.deepEqual(hangers.map(row=>row.hanger),[0,1,2,3,4,5]);
  assert.equal(hangers.every(row=>row.wardrobe_id.startsWith("family-")),true);
  assert.equal(rows.some(row=>row.item_id==="top-5"),false);
  assert.equal(db.prepare("SELECT creator_json FROM characters WHERE id=?").get(id).creator_json,null);
  assert.equal(db.prepare("SELECT count(*) AS n FROM character_role_loadouts WHERE character_id=? AND item_id='economy-nonslip-shoes'").get(id).n,1);
}finally{
  live.stop();
  ws.close();
  http.close();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}

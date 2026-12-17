// Build the server, stage Godot and point GODOT at the executable.
// node tools/three/portion-fixture.mjs [--render]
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
import {drawerStock,wholeStock} from "../../dist/server/protein-stock.js";
import {ensureDrawers,drawerView} from "../../dist/server/drawers.js";

const reg=loadContent(),db=createDatabase(":memory:",reg);
// Real sockets still resolve on the server's input clock. Leave the NPC
// simulation paused so no other cook can take the prepared cuts or ticket.
const live=new LiveService(db,reg,10,5,false,true);
const http=createHttpServer(db,reg,live),ws=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-portion-"));
const render=process.argv.includes("--render");
try{
  const {account,sessionToken}=signup(db,reg,{
    username:"fixture_Reese",displayName:"Reese",email:"reese@example.invalid",password:randomUUID()+"Z9!"});
  const id=account.characterId;
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
    skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id,"solo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),id,house.id,house.region_id,"cook",Date.now());
  const shift=live.openShift(house.id,null);
  const taskId=live.createTask(shift.id,"cook-heat-control",null,null,{menuId:"special",unitCents:0},110);
  const packages=()=>wholeStock(db,house.id).find(row=>row.protein==="steak")?.units??0;
  const before=packages();
  assert.ok(before>0);
  // Remove ready steaks only inside this disposable database, after the daily delivery.
  db.prepare("DELETE FROM protein_lots WHERE restaurant_id=? AND protein='steak'").run(house.id);
  // This fixture uses station controls without navigation. Initialize the
  // same limited drawers as a walking shift before the first knife stroke.
  ensureDrawers(db,house.id);
  const ready=()=>drawerStock(db,house.id).filter(row=>row.protein==="steak");
  assert.deepEqual(ready(),[]);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"portion.log"),
    "--script","../../tools/three/check-portion.gd","--",shift.id,taskId
  ],{windowsHide:true,timeout:42000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [status]=await once(game,"close");
  assert.equal(status,0);
  assert.doesNotMatch(output,/SCRIPT ERROR|WARNING|ERROR:(?! Failed to read the root certificate store\.)/);
  assert.match(output,/Verified portioning from swipe to grill/);
  const commands=db.prepare(`SELECT command_type,payload_json,result_json FROM command_log WHERE character_id=?
    AND command_type IN ('kitchen.portion','task.claim','kitchen.start') ORDER BY id`).all(id);
  assert.deepEqual(commands.map(row=>row.command_type),["kitchen.portion","kitchen.portion","task.claim","kitchen.start"]);
  const [prep,discard,,pan]=commands;
  const result=JSON.parse(prep.result_json);
  assert.equal(result.protein,"steak");
  assert.deepEqual(result.thicknesses,[-12,12,0,6,-6]);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM protein_prep_runs WHERE character_id=?").get(id).n,2);
  assert.deepEqual(JSON.parse(discard.result_json).thicknesses,[null,null,0,0,0]);
  assert.equal(JSON.parse(discard.result_json).discarded,2);
  const veg=db.prepare("SELECT result_json FROM ingredient_prep_runs WHERE character_id=?").get(id);
  const {date,expiresOn}=JSON.parse(veg.result_json);
  assert.match(date,/^\d{4}-\d{2}-\d{2}$/);
  assert.ok(expiresOn>date);
  assert.equal(JSON.parse(veg.result_json).portions,5);
  assert.equal(JSON.parse(veg.result_json).dutyBonus,1);
  assert.equal(packages(),before-1);
  assert.equal(JSON.parse(pan.payload_json).taskId,taskId);
  assert.equal(JSON.parse(pan.payload_json).handCut,true);
  assert.equal(JSON.parse(pan.payload_json).protein,"steak");
  assert.equal(JSON.parse(pan.result_json).portion.thicknessPct,-12);
  assert.deepEqual(ready().map(row=>[row.thickness,row.portions]),[[-6,1],[0,1],[6,1],[12,1]]);
  const drawer=drawerView(db,house.id).find(d=>d.kind==="protein");
  assert.ok(drawer.used<=drawer.capacity);
  assert.equal(drawer.items.find(item=>item.id==="steak").ready,4);
  console.log("One whole strip loin made five steaks. Only the 12% thinner steak went onto the grill.");
}finally{
  await ws.close();
  http.close();
  live.stop();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}

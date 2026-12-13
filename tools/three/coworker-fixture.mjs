// Snapshot replay only. No connection to a running game or account.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {mock} from "node:test";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {LiveService} from "../../dist/server/live-service.js";

mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true);
const scratch=mkdtempSync(join(tmpdir(),"rro-coworkers-"));
try{
  const {account}=signup(db,reg,{username:"test_crew",displayName:"Rory",email:"crew@test.invalid",password:"Morning$Shift12"});
  const venue="rr-bellwether";
  db.prepare("UPDATE restaurants SET is_npc=0,npc_staff=1,owner_character_id=? WHERE id=?").run(account.characterId,venue);
  const shift=live.openShift(venue,account);
  live.join(account,shift.id,{kind:"employee",roleId:"manager"});
  const snap=()=>live.view(live.snapshot(shift.id),account.characterId);
  mock.timers.tick(240000);
  const prep=snap();
  assert.equal(prep.shift.openingQueue.length,2);
  db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents) VALUES (?,'patty',0,30,125)").run(venue);
  mock.timers.tick(70000);
  live.advancePrep(Date.now());
  const active=snap();
  for(const data of [prep,active]){
    assert.ok(data.dutySlots.some(s=>s.npc&&s.roleId==="server"));
  }
  // Stage the visual transition to a delivery without forcing a diner to buy it.
  const runner=active.dutySlots.find(s=>s.npc&&s.roleId==="server");
  Object.assign(runner.npc,{activityId:"server-delivery-seat-match",tableObjectId:active.parties[0].tableObjectId});
  const file=join(scratch,"staff.json");
  writeFileSync(file,JSON.stringify({prep,active,runner:runner.id}));
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawnSync(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","4000,4000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"staff.log"),
    "--script","../../tools/three/check-coworkers.gd","--",file,
  ],{windowsHide:true,timeout:30000,encoding:"utf8",env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch}});
  const log=game.stdout+"\n"+game.stderr;
  assert.equal(game.status,0,log.slice(0,1800));
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:/);
  assert.match(log,/Verified coworkers/);
  console.log(log);
}finally{
  live.stop();
  db.close();
  mock.timers.reset();
  rmSync(scratch,{recursive:true,force:true});
}

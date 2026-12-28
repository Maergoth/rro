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
import {CrewPaths} from "../../dist/server/crew-paths.js";

mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,true);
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
  Object.assign(runner.npc,{activityId:"server-delivery-seat-match",tableObjectId:active.parties[0].tableObjectId,
    tray:{id:"sodas",meal:{},ctx:{drinkOnly:true,npcGlasses:2,drinkId:"soda"}}});
  // Re-evaluate the mocked assignment using the same path solver as live play.
  const paths=new CrewPaths();
  const frame=(snapshot,ms)=>paths.update(shift.id,snapshot.layout,snapshot.dutySlots,snapshot.presences,ms);
  // Four minutes in, the host may be checking a table or chatting with a
  // coworker. Keep the actual rounds for a second replay, and use stationary
  // posts for the deterministic desk orientation and carry-route checks.
  const rounds=prep.layout.crewPositions;
  prep.layout.crewPositions=frame(prep,0);
  assert.deepEqual(rounds.map(p=>p.id).sort(),prep.layout.crewPositions.map(p=>p.id).sort());
  assert.ok(rounds.some(p=>p.round));
  assert.ok(rounds.some(p=>!prep.layout.crewPositions.some(q=>q.id===p.id&&q.x===p.x&&q.y===p.y)));
  for(let i=1;i<=12;i++)active.layout.crewPositions=frame(active,i*1000);
  const output=process.argv.indexOf("--snapshot");
  const file=output<0?join(scratch,"staff.json"):process.argv[output+1];
  writeFileSync(file,JSON.stringify({prep,active,rounds,runner:runner.id}));
  if(output<0)replay(file);
}finally{
  live.stop();
  db.close();
  mock.timers.reset();
  rmSync(scratch,{recursive:true,force:true});
}

function replay(file){
  const render=process.argv.includes("--render");
  const scale=process.argv.includes("--scale"),hud=process.argv.includes("--hud"),bar=process.argv.includes("--bar");
  const interiors=process.argv.includes("--interiors");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawnSync(process.env.GODOT||"godot",[
    ...(process.argv.includes("--verbose")?["--verbose"]:[]),
    ...(render?["--resolution","1600x900","--position","4000,4000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"staff.log"),
    "--audio-driver","Dummy","--script",interiors?"../../tools/three/check-interiors.gd":bar?"../../tools/three/check-shift-bar.gd":hud?"../../tools/three/check-hud.gd":scale?"../../tools/three/check-room-scale.gd":"../../tools/three/check-coworkers.gd","--",file,
  ],{windowsHide:true,timeout:30000,encoding:"utf8",env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch}});
  const log=game.stdout+"\n"+game.stderr;
  console.log(log);
  assert.equal(game.status,0,log.slice(0,1800));
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:(?! Failed to read the root certificate store\.)/);
  assert.match(log,interiors?/Verified interiors/:bar?/Verified shift bar/:hud?/Verified floor HUD/:scale?/Verified room scale/:/Verified coworkers/);
}

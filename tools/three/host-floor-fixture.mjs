// A private restaurant replay, using a real joined reservation and floor.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {mock} from "node:test";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {recordGreeting} from "../../dist/server/host-rotation.js";
import {staffMenu} from "../../dist/server/staff-menu.js";
import {LiveService} from "../../dist/server/live-service.js";

mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,21)});
const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,true);
const scratch=mkdtempSync(join(tmpdir(),"rro-plan-"));
try{
  const {account}=signup(db,reg,{username:"test_host",displayName:"Rory",email:"host@test.invalid",password:"Morning$Shift12"});
  const region="us-mid-atlantic";
  const harbor=process.argv.includes("--harbor");
  const venue=harbor?"rr-harbor-light":db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 AND region_id=? ORDER BY id LIMIT 1").get(region).id;
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run("crew",account.characterId,venue,region,"server",Date.now());
  const {id}=live.openShift(venue,account);
  live.join(account,id,{kind:"employee",roleId:"server"});
  const limit=n=>db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?").run(n,id);
  limit(0);
  mock.timers.tick(310000);
  live.heartbeat(account,id);
  live.tick();
  limit(8);
  for(const size of [9,2,3,2]){
    const party=live.createParty(id,"npc",null,size);
    assert.ok(party);
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE party_id=? AND activity_id=?")
      .run(Date.now(),party,"host-busser-arrival-dialogue");
    live.advanceParty(party,"host-busser-arrival-dialogue");
    if(size>2)recordGreeting(db,party,account.characterId);
  }
  const active=live.view(live.snapshot(id),account.characterId);
  if(harbor){
    const stools=active.layout.objects.find(o=>o.definitionId==="bar-pair");
    assert.equal(active.hostStand.floorTables.filter(t=>t.tableObjectId.startsWith(stools.id)).length,2);
    assert.equal(active.hostStand.floorTables.length,51); // 49 tables and two individual stools
    assert.equal(active.hostStand.rotation.length,10);
  }
  const joined=active.parties.find(p=>p.tables?.length>1);
  assert.ok(joined);
  // Stable seat allocations for both the terminal and handheld POS.
  const other=active.parties.find(p=>p.id!==joined.id && p.tableObjectId);
  const tab=(p,lines=[])=>{
    const seatCents=Array(p.size).fill(1100);
    for(const line of lines)seatCents[line.seat-1]+=line.totalCents;
    return {partyId:p.id,lines,seatCents,totalCents:seatCents.reduce((a,b)=>a+b),
      coverCents:p.size*1100,creditCents:0,percent:0,discountCents:0,locked:false,editable:true};
  };
  active.posChecks=[tab(joined,[
    {label:"Lemonade",quantity:1,lineId:"a",revision:0,seat:1,totalCents:200},
    {label:"Grilled salmon",quantity:2,lineId:"b",revision:0,seat:1,totalCents:900,modifier:"No onions"},
    {label:"House salad",quantity:1,lineId:"c",revision:0,seat:3,totalCents:400}
  ]),tab(other)];
  const furniture=[...reg.furnitureById.values()].map(({id,width,height})=>({id,width,height}));
  const file=join(scratch,"floor.json");
  const menu=staffMenu(db,reg,venue,account.characterId);
  writeFileSync(file,JSON.stringify({active,furniture,menu,joined:joined.tables.map(t=>t.tableObjectId)}));
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawnSync(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","-32000,-32000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"floor.log"),"--audio-driver","Dummy",
    "--script","../../tools/three/check-host-floor.gd","--",file
  ],{windowsHide:true,timeout:30000,encoding:"utf8",env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch}});
  const log=game.stdout+"\n"+game.stderr;
  assert.equal(game.status,0,log.slice(0,1800));
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:(?! Failed to read the root certificate store\.)/);
  assert.match(log,/Verified host and POS/);
  console.log(log);
}finally{
  live.stop();
  db.close();
  mock.timers.reset();
  rmSync(scratch,{recursive:true,force:true});
}

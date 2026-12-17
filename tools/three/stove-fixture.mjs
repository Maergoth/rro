// Replay real server receipts and one-second views through the live Godot HUD.
// The fixture is isolated from local careers and never connects to a running game.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {fileURLToPath} from "node:url";
import {mock} from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {LiveService} from "../../dist/server/live-service.js";
import {near,workStop} from "../../dist/server/floor-work.js";
import {stockPrepared} from "../../dist/server/drawers.js";

if(fileURLToPath(import.meta.url)===process.argv[1])runStove();

export function runStove(fillRange){
mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
const dir=mkdtempSync(join(tmpdir(),"rro-stove-"));
try{
  const {account}=signup(db,reg,{username:"cooktest",displayName:"Rory",email:"line@test.invalid",password:randomUUID()});
  const venue="rr-bellwether";
  db.prepare("UPDATE restaurants SET is_npc=0,npc_staff=0,owner_character_id=? WHERE id=?").run(account.characterId,venue);
  const shiftId=live.openShift(venue,account).id;
  live.join(account,shiftId,{kind:"employee",roleId:"cook"});
  // The shift has already stocked its drawers. Place one of each sample
  // thickness on the line, leaving the rest of each lot in the walk-in.
  const provision=db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents) VALUES (?,?,?,10,125)");
  for(const protein of ["patty","steak","medallion"])for(const thick of [-6,0,6]){
    const lot=provision.run(venue,protein,thick);
    assert.equal(stockPrepared(db,venue,"protein",Number(lot.lastInsertRowid),1),1);
  }
  mock.timers.tick(300000);
  live.advancePrep(Date.now());
  const view=()=>live.view(live.snapshot(shiftId),account.characterId);
  const {layout}=view(),stop=workStop(layout,reg,"sear",{},0);
  const position=layout.cells.filter(c=>c.walkable && !layout.collision.boxes.some(([l,t,r,b])=>c.x+.5>l && c.x+.5<r && c.y+.5>t && c.y+.5<b))
    .map(c=>({position_x:c.x+.5,position_y:c.y+.5})).find(p=>near(p,stop,layout));
  assert.ok(position);
  db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(position.position_x,position.position_y,account.characterId);
  const command=(type,payload)=>live.handleCommand(account,{id:randomUUID(),type,shiftId,payload});
  const order=menuId=>live.createTask(shiftId,"cook-heat-control",null,null,{menuId,orderSide:"Fries",unitCents:0},110);
  const applianceId=view().kitchen.appliances[0].id;
  const first=order("house");
  command("task.claim",{taskId:first,visual:true});
  command("kitchen.start",{taskId:first,phase:0,applianceId,position:1,thicknessPct:0,handCut:false});
  command("kitchen.leave",{taskId:first,phase:0});
  mock.timers.tick(120000);
  const taskId=order("special"),data={applianceId,first,taskId,id:account.characterId,opening:view()};
  data.claim=command("task.claim",{taskId,visual:true});
  data.selected=view();
  data.start=command("kitchen.start",{taskId,phase:0,applianceId,position:3,thicknessPct:0,handCut:false});
  mock.timers.tick(1000);
  data.hot=view();
  assert.equal(data.claim.challenge.grillMarks,"crosshatch");
  assert.equal(data.claim.challenge.recipe.sideCooking.id,"fries");
  data.side=command("kitchen.side",{taskId,phase:0});
  assert.equal(data.side.sideStarted,true);
  data.probe=command("kitchen.check",{taskId,phase:0});
  assert.equal(data.probe.readyToFlip,false);
  assert.throws(()=>command("kitchen.check",{taskId,phase:0}),/thermometer/);
  data.flips=[1,2].map(()=>command("kitchen.flip",{taskId,phase:0,rotation:0}));
  assert.equal(data.flips[1].flipCount,2);
  command("kitchen.leave",{taskId,phase:0,rotation:90});
  mock.timers.tick(1000);
  data.away=view();
  assert.equal(data.away.kitchen.occupied,2);
  // Exercise the actual contention and takeover responses. Never fabricate
  // another worker by rewriting the first cook's snapshot on the client.
  const {account:alma}=signup(db,reg,{username:"Alma",displayName:"Alma",email:"alma@test.invalid",password:randomUUID()});
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'cook',? FROM restaurants WHERE id=?`).run(randomUUID(),alma.characterId,Date.now(),venue);
  live.join(alma,shiftId,{kind:"employee",roleId:"cook"});
  db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(position.position_x,position.position_y,alma.characterId);
  const partner=(type,payload)=>live.handleCommand(alma,{id:randomUUID(),type,shiftId,payload});
  if(fillRange)fillRange({command,partner,order,view,data});
  const handoff={taskId,phase:0};
  partner("kitchen.focus",handoff);
  data.other=view();
  assert.throws(()=>command("kitchen.focus",handoff),{status:409});
  partner("kitchen.leave",{...handoff,rotation:90});
  data.released=view();
  data.focus=command("kitchen.focus",{taskId,phase:0});
  assert.equal(data.focus.challenge.recipe.sideCooking.startedAt,data.side.sideStartedAt);
  data.back=view();
  if(fillRange){
    data.swap=command("kitchen.focus",{taskId:first,phase:0,from:taskId,fromPhase:0,rotation:90});
    data.swapped=view();
    data.resume=command("kitchen.focus",{taskId,phase:0,from:first,fromPhase:0,rotation:0});
    data.resumed=view();
    assert.equal(data.resume.rotation,90);
    assert.equal(data.resume.heatedMs,data.focus.heatedMs);
    assert.equal(data.resumed.kitchen.occupied,6);
    assert.equal(db.prepare("SELECT COUNT(*) AS n FROM egg_timers").get().n,0);
  }
  if(process.argv.includes("--host")){
    command("kitchen.leave",{taskId,phase:0});
    const party=live.createParty(shiftId,"npc",null,4);
    const host=()=>view().tasks.find(t=>t.partyId===party);
    const walk=()=>{
      const stop=host().stop;
      const p=layout.cells.filter(c=>c.walkable).map(c=>({position_x:c.x+.5,position_y:c.y+.5}))
        .filter(p=>near(p,stop,layout)).sort((a,b)=>Math.hypot(a.position_x-stop.x,a.position_y-stop.y)-Math.hypot(b.position_x-stop.x,b.position_y-stop.y))[0];
      assert.ok(p,"host needs a reachable stop");
      db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(p.position_x,p.position_y,account.characterId);
    };
    walk();
    const held={taskId:host().id,phase:0};
    const place=(escort,opts={})=>command("task.action",{...held,escort,...opts});
    data.idle=view();
    data.party=party;
    data.arrival=command("task.claim",{taskId:held.taskId,visual:true});
    data.lead=place("lead",{tableCode:data.arrival.challenge.seating.choices[0].code});
    data.depart=view();
    mock.timers.tick(3000);
    walk();
    data.there=view();
    data.sit=place("seat");
    data.seating=view();
    data.drops=[];
    for(const [i,time] of data.sit.escort.sittingAt.entries()){
      mock.timers.tick(time+220-Date.now());
      data.drops.push({response:place("menu",{inputs:[i,0,0,true]}),snapshot:view()});
    }
  }
  const file=join(dir,"stove.json");
  writeFileSync(file,JSON.stringify(data));
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawnSync(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","4000,4000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(dir,"stove.log"),"--audio-driver","Dummy",
    "--script",fillRange?"../../tools/three/check-pan.gd":"../../tools/three/check-world-stove.gd","--",file,
  ],{windowsHide:true,timeout:40000,encoding:"utf8",env:{...process.env,APPDATA:dir,LOCALAPPDATA:dir,HOME:dir,
    XDG_DATA_HOME:dir,XDG_CACHE_HOME:dir,XDG_CONFIG_HOME:dir}});
  const log=game.stdout+"\n"+game.stderr;
  console.log(log.slice(0,2500));
  assert.equal(game.status,0);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:(?! Failed to read the root certificate store\.)/);
  assert.match(log,/Verified world stove/);
  if(fillRange)assert.match(log,/Verified shared burners/);
}finally{
  live.stop();
  db.close();
  mock.timers.reset();
  rmSync(dir,{recursive:true,force:true});
}
}

// Replay real server receipts and one-second views through the live Godot HUD.
// The fixture is isolated from local careers and never connects to a running game.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {mock} from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {LiveService} from "../../dist/server/live-service.js";
import {near,workStop} from "../../dist/server/floor-work.js";

mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
const dir=mkdtempSync(join(tmpdir(),"rro-stove-"));
try{
  const {account}=signup(db,reg,{username:"cooktest",displayName:"Rory",email:"line@test.invalid",password:randomUUID()});
  const venue="rr-bellwether";
  db.prepare("UPDATE restaurants SET is_npc=0,npc_staff=0,owner_character_id=? WHERE id=?").run(account.characterId,venue);
  const shiftId=live.openShift(venue,account).id;
  live.join(account,shiftId,{kind:"employee",roleId:"cook"});
  for(const protein of ["patty","steak","medallion"])for(const thick of [-6,0,6])
    db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents) VALUES (?,?,?,10,125)").run(venue,protein,thick);
  mock.timers.tick(300000);
  live.advancePrep(Date.now());
  const view=()=>live.view(live.snapshot(shiftId),account.characterId);
  const {layout}=view(),stop=workStop(layout,reg,"sear",{},0);
  const position=layout.cells.filter(c=>c.walkable && !layout.collision.boxes.some(([l,t,r,b])=>c.x+.5>l && c.x+.5<r && c.y+.5>t && c.y+.5<b))
    .map(c=>({position_x:c.x+.5,position_y:c.y+.5})).find(p=>near(p,stop,layout));
  assert.ok(position);
  db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(position.position_x,position.position_y,account.characterId);
  const command=(type,payload)=>live.handleCommand(account,{id:randomUUID(),type,shiftId,payload});
  const order=menuId=>live.createTask(shiftId,"cook-heat-control",null,null,{menuId,unitCents:0},110);
  const applianceId=view().kitchen.appliances[0].id;
  const first=order("house");
  command("task.claim",{taskId:first,visual:true});
  command("kitchen.start",{taskId:first,phase:0,applianceId,position:1});
  command("kitchen.leave",{taskId:first,phase:0});
  mock.timers.tick(120000);
  const taskId=order("special"),data={applianceId,first,taskId,id:account.characterId,opening:view()};
  data.claim=command("task.claim",{taskId,visual:true});
  data.selected=view();
  data.start=command("kitchen.start",{taskId,phase:0,applianceId,position:3,thicknessPct:0});
  mock.timers.tick(1000);
  data.hot=view();
  command("kitchen.leave",{taskId,phase:0,rotation:90});
  mock.timers.tick(1000);
  data.away=view();
  assert.equal(data.away.kitchen.occupied,2);
  data.focus=command("kitchen.focus",{taskId,phase:0});
  data.back=view();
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
    "--script","../../tools/three/check-world-stove.gd","--",file,
  ],{windowsHide:true,timeout:40000,encoding:"utf8",env:{...process.env,APPDATA:dir,LOCALAPPDATA:dir,HOME:dir,
    XDG_DATA_HOME:dir,XDG_CACHE_HOME:dir,XDG_CONFIG_HOME:dir}});
  const log=game.stdout+"\n"+game.stderr;
  console.log(log.slice(0,2500));
  assert.equal(game.status,0);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:(?! Failed to read the root certificate store\.)/);
  assert.match(log,/Verified world stove/);
}finally{
  live.stop();
  db.close();
  mock.timers.reset();
  rmSync(dir,{recursive:true,force:true});
}

// Render and inspect the actual 16-place reservation and facilities from
// a disposable live restaurant. No account, network or saved game needed.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {setMenu} from "../../dist/server/menu.js";
import {orderProteins} from "../../dist/server/protein-stock.js";

const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true);
const dir=resolve("run/playtest/host-stations"),input=resolve(dir,"host-room.json");
mkdirSync(dir,{recursive:true});
try{
  const {account}=signup(db,reg,{username:"RoomHost",displayName:"Host",email:"host@example.invalid",password:"Restaurant123!"});
  const id=foundRestaurant(db,reg,account,{name:"Hearth",regionId:"us-mid-atlantic",finance:true}).id;
  setMenu(db,id,account.characterId,{mains:["house"],drinks:["soda"],bulk:false,pricing:"standard"});
  const shift=live.openShift(id,account,1);
  live.join(account,shift.id,{kind:"employee",roleId:"host-busser"});
  orderProteins(db,id,account.characterId,{requestId:"dining-room-test",firstOrder:true,items:[{protein:"patty",portions:25}]});
  const cap=n=>db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?").run(n,shift.id);
  cap(0);
  live.advancePrep(shift.prepUntil);
  cap(8);
  const party=live.createParty(shift.id,"npc",null,16);
  assert.ok(party);
  const start=live.snapshot(shift.id);
  live.advanceParty(party,"host-busser-arrival-dialogue");
  const seated=live.snapshot(shift.id);
  assert.ok(seated.layout.tableSlides.length>=2);
  assert.ok(seated.layout.restroom);
  console.log("Live reservation",seated.parties[0].tableLabel,seated.layout.tableSlides.map(s=>[s.x,s.y]));
  writeFileSync(input,JSON.stringify({start,seated}));
}finally{
  live.stop();db.close();
}
const game=spawnSync(process.env.GODOT||"godot",["--resolution","1600x900","--position","5000,5000","--disable-vsync","--quit-after","300",
  "--path","apps/client-godot","--log-file",resolve(dir,"host-room.log"),"--script","../../tools/playtest/host-room.gd",
  "--",input,dir],{windowsHide:true,timeout:25000,encoding:"utf8",
  env:{...process.env,APPDATA:dir,LOCALAPPDATA:dir,HOME:dir,XDG_DATA_HOME:dir,XDG_CACHE_HOME:dir,XDG_CONFIG_HOME:dir}});
const log=game.stdout+game.stderr;
console.log(log);
assert.equal(game.status,0,game.error?.message);
assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:/);
assert.match(log,/Verified 16 diners/);

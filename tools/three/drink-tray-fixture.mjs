// Exercise the actual loading and serving controls, then grade their output.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,mkdtempSync,readFileSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {tableParty,judgeSeats} from "../../dist/server/seat-service.js";
import {judgeTray} from "../../dist/server/tray.js";
import {visualChallenge} from "../../dist/server/visual-tasks.js";

const rounds=[1,4,16,16,16].map((size,index)=>{
  const seats=tableParty(Buffer.alloc(16),size,[],"").diners;
  const targets=index===4?[16]:seats.map(s=>s.seat).slice(index===3?8:0,index===3?16:8);
  const context={menuId:"house",drinkId:"orange",drinkOnly:true,drinkTray:targets.length,
    seatPlan:{seats,targets,sides:[]}};
  const challenge=phase_index=>visualChallenge({id:"round-"+index,activity_id:"server-delivery-seat-match",
    owner_role_id:"server",phase_index},context);
  const serve=challenge(1);
  if(size===4)Object.assign(context,{freePour:true,seatPlan:{seats:[],targets:[],sides:[]}});
  const load=challenge(0);
  assert.ok(load.balance && !load.recipe.serving);
  assert.equal(load.parts.length,targets.length);
  assert.equal(serve.recipe.serving.seats.length,size);
  return {load,serve,targets};
});
const dir=mkdtempSync(join(tmpdir(),"rro-drink-tray-"));
try{
  const file=join(dir,"drinks.json"),output=join(dir,"served.json");
  writeFileSync(file,JSON.stringify(rounds));
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawnSync(process.env.GODOT||"godot",[
    ...(render?["--resolution","960x460","--position","5000,5000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(dir,"drinks.log"),"--audio-driver","Dummy",
    "--script","../../tools/three/check-drink-tray.gd","--",file,output,
  ],{windowsHide:true,timeout:30000,encoding:"utf8",env:{...process.env,APPDATA:dir,LOCALAPPDATA:dir,HOME:dir,
    XDG_DATA_HOME:dir,XDG_CACHE_HOME:dir,XDG_CONFIG_HOME:dir}});
  const log=game.stdout+"\n"+game.stderr;
  console.log(log.slice(0,1600));
  assert.equal(game.status,0);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:(?! Failed to read the root certificate store\.)/);
  const results=JSON.parse(readFileSync(output,"utf8"));
  assert.equal(results.length,rounds.length);
  for(const [i,{load,serve,targets}] of rounds.entries()){
    assert.equal(judgeTray(load.balance,results[i].positions).accuracy,100);
    assert.equal(judgeSeats(serve.recipe.serving.seats,targets,serve.parts,results[i].seats).accuracy,100);
  }
  console.log("Perfect balance and delivery for 1 and 4 guests, two trays for 16 guests and a seat 16 refill.");
}finally{rmSync(dir,{recursive:true,force:true});}

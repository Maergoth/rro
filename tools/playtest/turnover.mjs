// Render the live Host boards with Godot. Feed its gestures back to the server judge.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,readFileSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";
import {judgeStep,visualChallenge} from "../../dist/server/visual-tasks.js";

const make=(table,guests,covers,spotless=false)=>visualChallenge({
  id:table,owner_role_id:"host-busser",activity_id:"host-busser-reset-sequence",phase_index:0,
},{turnover:{table,guests,covers,spotless}});
const boards={cleared:make("T3",3,0),late:make("T8",2,2),friend:make("T4",1,0,true)};
const dir=resolve("run/playtest/turnover"),input=resolve(dir,"boards.json"),output=resolve(dir,"results.json");
mkdirSync(dir,{recursive:true});
mkdirSync("run/models",{recursive:true});
writeFileSync(input,JSON.stringify(boards));
const game=spawnSync(process.env.GODOT||"godot",["--resolution","1024x1572","--position","5000,5000","--disable-vsync",
  "--path","apps/client-godot","--log-file",resolve(dir,"godot.log"),"--script","../../tools/playtest/turnover.gd",
  "--",input,resolve("run/models/career-host-turnover.png"),output],{windowsHide:true,timeout:25000,encoding:"utf8",
  env:{...process.env,APPDATA:dir,LOCALAPPDATA:dir,HOME:dir,XDG_DATA_HOME:dir,XDG_CACHE_HOME:dir,XDG_CONFIG_HOME:dir}});
const log=game.stdout+game.stderr;
console.log(log);
assert.equal(game.status,0,game.error?.message);
assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:/);
assert.match(log,/Verified Host turnover/);
const results=JSON.parse(readFileSync(output,"utf8"));
for(const [name,board] of Object.entries(boards)){
  const judged=judgeStep(board,results[name],60000,0);
  assert.equal(judged.success,true);
  console.log(name,judged.outcome);
}

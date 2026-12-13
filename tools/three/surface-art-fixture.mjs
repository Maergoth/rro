// Build the server, set GODOT to a local binary and add --render for the sheet.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,mkdtempSync,readFileSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {visualChallenge,judgeStep} from "../../dist/server/visual-tasks.js";

const areas={prep:"Prep counter",grill:"Grill",pass:"Kitchen pass",drinks:"Drink station",
  host:"Host stand","chairs:table1":"T1 chairs",floor:"Dining floor",sink:"Dish station"};
const cases=Object.entries(areas).map(([surface,surfaceName])=>visualChallenge({
  id:"area-"+surface,activity_id:"dishwasher-clean-inspection",owner_role_id:"dishwasher",
  party_id:null,phase_index:0,
},{surface,surfaceName}));
const scratch=mkdtempSync(join(tmpdir(),"rro-wipe-"));
try {
  writeFileSync(join(scratch,"surfaces.json"),JSON.stringify(cases));
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawnSync(process.env.GODOT || "godot",[
    ...(render?["--resolution","1600x900","--position","4000,4000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"surface-art.log"),
    "--script","../../tools/three/check-surface-art.gd","--",scratch,
  ],{windowsHide:true,encoding:"utf8",timeout:24000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,
    HOME:scratch,XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch}});
  assert.equal(game.status,0,game.error?.message || game.stderr?.slice(0,800));
  assert.doesNotMatch(game.stderr,/SCRIPT ERROR|ERROR:/);
  const receipts=JSON.parse(readFileSync(join(scratch,"receipts.json"),"utf8"));
  for(const c of cases){
    const result=judgeStep(c,receipts[c.surface],4800,0);
    assert.equal(result.success,true);
    assert.equal(result.outcome,"Station clean");
  }
  console.log("Verified a complete wipe on all",cases.length,"surfaces through Godot and the service judge.");
} finally {rmSync(scratch,{recursive:true,force:true})}

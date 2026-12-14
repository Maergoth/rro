// Replay the actual seating, serving, split check, and busser boards against
// server adjudication. Only fixture files and an isolated Godot user dir.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,writeFileSync,readFileSync} from "node:fs";
import {resolve} from "node:path";
import {visualChallenge,judgeStep} from "../../dist/server/visual-tasks.js";
import {tableParty} from "../../dist/server/seat-service.js";
const dir=resolve("run/playtest/host-stations"),input=resolve(dir,"sample.json");
mkdirSync(dir,{recursive:true});
const make=(id,activity_id,context,owner_role_id="host-busser",phase_index=0)=>
 visualChallenge({id,phase_index,activity_id,owner_role_id},context);
const choice=(table,code,dirty=false)=>({table,capacity:16,code,dirty,object:"obj"+code});
const table="T2+T4+T6+T8";
const host=make("host","host-busser-arrival-dialogue",{seating:{table,guests:16,capacity:16,
  choices:[choice(table,-1,true),choice("T1+T3+T5+T7",-2)]}});
const seats=tableParty(new Uint8Array(16),16,["fries","potatoes"],"fries").diners;
const serving=make("server","server-delivery-seat-match",{menuId:"special",course:1,quantity:2,includeDrink:true,drinkId:"lime",
  seatPlan:{seats,targets:[8,16,16],sides:["Fries","Roasted potatoes"]}},"server",1);
assert.equal(seats.length,16);
const checks=Array.from({length:12},(_,i)=>make("party"+i,"server-split-payment",
  {menuId:"house",partySize:16,checkCents:81919},"server"));
const bill=checks.find(b=>b.service.checks);
const equal=checks.find(b=>!b.service.checks);
const prebus=make("busser","host-busser-prebus-circuit",{prebus:{party:"abc"},
  turnover:{table:"T3",guests:6,covers:4,spotless:false,prebus:true,piles:[1,2,4,5]}});
const reset=make("busser","host-busser-reset-sequence",{turnover:{table,guests:16,covers:4,spotless:false,piles:[0,1,2,3]}});
const plating=make("dinner","chef-plate-inspection",{menuId:"special",course:1,quantity:2,
  orderSide:"Fries",secondSide:"Roasted potatoes",dinnerTray:2,dinnerTrays:8},"chef",1);
assert.deepEqual(plating.parts.map(p=>p.label),["Fries","Roasted potatoes"]);
const boards={host,serving,bill,equal,prebus,reset,plating};
writeFileSync(input,JSON.stringify(boards));
const proc=spawnSync(process.env.GODOT||"godot",["--resolution","1600x900","--position","5000,5000","--disable-vsync","--quit-after","250",
  "--path","apps/client-godot","--log-file",resolve(dir,"godot.log"),"--script","../../tools/playtest/host-stations.gd",
  "--",input,dir],{windowsHide:true,timeout:25000,encoding:"utf8",
  env:{...process.env,APPDATA:dir,LOCALAPPDATA:dir,HOME:dir,XDG_DATA_HOME:dir,XDG_CACHE_HOME:dir,XDG_CONFIG_HOME:dir}});
const log=proc.stdout+proc.stderr;
console.log(log);
assert.equal(proc.status,0,proc.error?.message);
assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:/);
assert.match(log,/Verified host choices/);
const inputs=JSON.parse(readFileSync(resolve(dir,"answers.json"),"utf8"));
for(const [k,b] of Object.entries(boards)){
  const result=judgeStep(b,inputs[k],2000,0);
  assert.equal(result.success,true,k);
  assert.ok(!result.servingCorrection);
}
assert.equal(inputs.host[0],-2);
console.log("Server accepted all seven real input traces.");

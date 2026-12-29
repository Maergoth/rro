// Build real furnished and expanded floor records and compare the
// server's room coordinates with the Godot walking solver.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,writeFileSync} from "node:fs";
import {dirname,resolve} from "node:path";
import {cityHouses,getCity} from "../../dist/server/city-world.js";
import {address,expanded,locations} from "./city-lateral-fixture.mjs";
const target=resolve("run/world-pass/city-lateral");
mkdirSync(target,{recursive:true});
const cases=[];
const lots=getCity("us-gulf-coast").ordinary;
for(const facing of [-1,1]){
  const narrow=lots.find(s=>s.lateral&&s.homePlan==="terrace"&&s.facing===facing&&s.setback<=3);
  assert.ok(narrow,"Missing narrow side-street terrace");
  for(const site of [address(false,facing),address(true,facing),narrow]){
    const custom=expanded(site);
    cases.push({site,custom,stockPoints:locations(site,cityHouses.terrace),customPoints:locations(site,custom)});
  }
}
const file=resolve(target,"fixture.json");
const tower=getCity("jp-kanto").ordinary.find(s=>s.address==="17 Shiro Way");
assert(tower?.tower&&tower.stories===20,"Missing Shiro Way tower");
writeFileSync(file,JSON.stringify({cases,houses:cityHouses,tower}));
const run=spawnSync(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy","--path","apps/client-godot",
  "--script","../../tools/three/check-city-lateral.gd"],{env:{...process.env,APPDATA:target,LOCALAPPDATA:target,
  XDG_DATA_HOME:target,RRO_LATERAL:file,RRO_TRACE_UPLOAD:process.argv.includes("--uploads")?"1":"0"},encoding:"utf8",windowsHide:true,timeout:60000});
process.stdout.write(run.stdout??"");
process.stderr.write(run.stderr??"");
assert.equal(run.status,0);
assert.match(run.stdout,/Lateral walk passed/);
assert.doesNotMatch(run.stdout+run.stderr,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);

// The normal regression stays headless. Only run this additional review on request.
if(process.argv.includes("--capture-stairs")){
  const out=resolve(target,"stair-review");
  mkdirSync(out,{recursive:true});
  const env=Object.fromEntries(Object.entries(process.env).filter(([key])=>!key.startsWith("RRO_")));
  for(const k of ["APPDATA","LOCALAPPDATA","XDG_DATA_HOME","XDG_CACHE_HOME","HOME","USERPROFILE","TEMP","TMP"])env[k]=out;
  Object.assign(env,{RRO_STAIR_OUT:out,
    RRO_LATERAL:file});
  assert(process.env.GODOT_VULKAN,"Supply the Vulkan executable path via GODOT_VULKAN");
  const exe=resolve(process.env.GODOT_VULKAN);
  const child=spawnSync(exe,["--position","-25000,-25000","--resolution","1600x900","--max-fps","40",
    "--rendering-method","forward_plus","--rendering-driver","vulkan","--audio-driver","Dummy","--path",resolve("apps/client-godot"),
    "--log-file",resolve(out,"godot.log"),"--script",resolve("tools/three/review-home-stairs.gd")],{cwd:dirname(exe),env,encoding:"utf8",windowsHide:true,timeout:75000});
  const log=(child.stdout??"")+(child.stderr??"");
  writeFileSync(resolve(out,"run.log"),log);
  console.log(log);
  assert.equal(child.status,0);
  assert.match(log,/Stair captures 12/);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
}

// Build real furnished and expanded floor records and compare the
// server's room coordinates with the Godot walking solver.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";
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
writeFileSync(file,JSON.stringify({cases,houses:cityHouses}));
const run=spawnSync(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy","--path","apps/client-godot",
  "--script","../../tools/three/check-city-lateral.gd"],{env:{...process.env,APPDATA:target,LOCALAPPDATA:target,
  XDG_DATA_HOME:target,RRO_LATERAL:file},encoding:"utf8",windowsHide:true,timeout:60000});
process.stdout.write(run.stdout??"");
process.stderr.write(run.stderr??"");
assert.equal(run.status,0);
assert.match(run.stdout,/Lateral walk passed/);
assert.doesNotMatch(run.stdout+run.stderr,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);

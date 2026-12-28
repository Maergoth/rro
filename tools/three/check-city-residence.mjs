// Compare the server's saved and tour finishes with unsold client shells.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";
import {cityHouses} from "../../dist/server/city-world.js";
import {addressBooks} from "../../dist/server/city-addresses.generated.js";
import {modelFacade} from "../../dist/server/exterior.js";
import {address} from "./city-lateral-fixture.mjs";
const target=resolve("run/world-pass/city-residence"),file=resolve(target,"fixture.json");
mkdirSync(target,{recursive:true});
const checks=[],plans={};
for(const kind of ["studio","cottage","terrace"])plans[kind]={snapshot:cityHouses[kind].snapshot};
for(const region of Object.keys(addressBooks)){
  const variants=new Set();
  for(let i=0;i<36;i++){
    const plan=Object.keys(plans)[i%3],flat=plan==="studio";
    const lot={...address(i%4<2,i%2?1:-1),region,id:region+"/home/"+i+"/1",model:flat?"studio":"house",
      stories:flat?4:plans[plan].snapshot.levels.length,homePlan:plan};
    const expected=modelFacade(lot.model,lot);
    variants.add(JSON.stringify(expected));
    checks.push({lot,expected});
  }
  assert.ok(variants.size>=3,region);
}
writeFileSync(file,JSON.stringify({plans,checks}));
const run=spawnSync(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy","--path","apps/client-godot",
  "--script","../../tools/three/check-city-residence.gd"],{env:{...process.env,APPDATA:target,LOCALAPPDATA:target,
  XDG_DATA_HOME:target,RRO_RESIDENCE:file},encoding:"utf8",windowsHide:true,timeout:45000});
process.stdout.write(run.stdout??"");
process.stderr.write(run.stderr??"");
assert.equal(run.status,0);
assert.ok(run.stdout.includes("Regional homes passed "+checks.length));
assert.doesNotMatch(run.stdout+run.stderr,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);

// Use actual deeds and stock floor plans, with no network, GPU or window.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";
import {cityHouses,getCity} from "../../dist/server/city-world.js";

const target=resolve("run/world-pass/tokyo-frontage");
mkdirSync(target,{recursive:true});
const fixtures=[];
for(const region of ["jp-kanto","jp-kansai","us-gulf-coast"]){
  const towers=getCity(region).ordinary.filter(lot=>lot.tower);
  const focus=region==="jp-kanto"?towers.find(lot=>lot.address==="18 Haruno Crossing Way"):towers[0];
  assert(focus,region);
  const lots=towers.filter(lot=>Math.hypot(lot.centerX-focus.centerX,lot.centerZ-focus.centerZ)<=185);
  if(region==="jp-kanto"){
    assert(lots.some(l=>l.address==="6 Takada Station Avenue" && l.lateral));
    assert(lots.some(l=>l.stories===20));
  }
  fixtures.push({region,ordinary:lots,venues:[]});
}
const file=resolve(target,"deeds.json");
writeFileSync(file,JSON.stringify({fixtures,studio:cityHouses.studio}));
// A packaged run must not be able to resolve imports in the source tree.
const pack=process.argv.find(s=>s.startsWith("--pack="))?.slice(7);
const project=pack?["--main-pack",resolve(pack)]:["--path",resolve("apps/client-godot")];
const run=spawnSync(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy",...project,
  "--script",resolve("tools/three/check-tokyo-frontage.gd")],{cwd:pack?target:process.cwd(),encoding:"utf8",windowsHide:true,timeout:60000,
  env:{...process.env,APPDATA:target,LOCALAPPDATA:target,XDG_DATA_HOME:target,RRO_FACADES:file}});
console.log(run.stdout,run.stderr);
assert.equal(run.status,0);
assert.doesNotMatch(run.stdout+run.stderr,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
assert.match(run.stdout,/Verified tower frontages/);

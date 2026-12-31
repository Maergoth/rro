// Use current server parcels. Old planning exports lack the paving field
// used to place signals, street trees and the utility strip.
import {getCity} from "../../dist/server/city-world.js";
import {spawnSync} from "node:child_process";
import {tmpdir} from "node:os";
import {join,resolve} from "node:path";
import {mkdirSync,mkdtempSync,rmSync,writeFileSync} from "node:fs";
import assert from "node:assert/strict";

const dir=mkdtempSync(join(tmpdir(),"rro-street-life-"));
try{
  const project=getCity("jp-kanto");
  const profile=join(dir,"profile");
  mkdirSync(profile);
  assert.ok(project.ordinary.some(p=>p.paved));
  writeFileSync(join(dir,"jp-kanto.json"),JSON.stringify(project));
  writeFileSync(join(dir,"jp-kanto.route"),JSON.stringify(project.trip));
  for(const [script,marker] of [["check-street-companions","STREET_ANIMALS_OK"],["check-city-traffic","surveys. Failures 0"]]){
    const run=spawnSync(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy","--path","apps/client-godot",
      "--script",resolve("tools/three/"+script+".gd"),"--","--tokyo"],{
      env:{...process.env,APPDATA:profile,LOCALAPPDATA:profile,XDG_DATA_HOME:profile,RRO_TRAFFIC_ATLAS:dir},
      timeout:155000,encoding:"utf8",windowsHide:true});
    const text=run.stdout+"\n"+run.stderr;
    console.log(text.slice(-1600));
    if(run.error)throw run.error;
    assert.ok(run.status===0&&text.includes(marker)&&!/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i.test(text));
  }
}finally{
  rmSync(dir,{recursive:true,force:true,maxRetries:4});
}

// Run after npm run build:server. No connection to a live world or player save.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {getCity} from "../../dist/server/city-world.js";

const dir=mkdtempSync(join(tmpdir(),"tokyo-density-"));
try{
  const city=join(dir,"tokyo.json");
  writeFileSync(city,JSON.stringify(getCity("jp-kanto")));
  const check=spawnSync(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy",
    "--path","apps/client-godot","--script","../../tools/three/check-tokyo-density.gd"],{
    env:{...process.env,RRO_DENSITY_CITY:city,APPDATA:dir,LOCALAPPDATA:dir,XDG_DATA_HOME:dir},
    encoding:"utf8",windowsHide:true,timeout:60000
  });
  if(check.error)throw check.error;
  const log=check.stdout+check.stderr;
  console.log(log);
  assert.equal(check.status,0);
  assert.match(log,/Tokyo 200x150/);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
}finally{
  rmSync(dir,{recursive:true,force:true});
}

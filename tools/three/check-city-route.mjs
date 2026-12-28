// Exercise the furnished one-metre layouts. No player profile or running
// server is used. A successful Godot exit alone cannot certify a full trip.
import {spawnSync} from "node:child_process";
import {mkdirSync,readFileSync,readdirSync} from "node:fs";
import {resolve} from "node:path";
import assert from "node:assert/strict";

const directory=resolve("run/city-elevation/proposals");
const profile=resolve("run/city-elevation/checks");
mkdirSync(profile,{recursive:true});
const requested=process.argv.slice(2);
const all=readdirSync(directory).filter(p=>p.endsWith(".route")).map(file=>file.slice(0,-6)).sort();
assert.equal(all.length,13,"Run node tools/three/city-parcels.mjs to build all 13 cities");
for(const id of requested)assert.ok(all.includes(id),"Unknown city "+id);

function check(script,success,args=[]){
  const run=spawnSync(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy",
    "--path","apps/client-godot","--script",resolve("tools/three/"+script+".gd"),"--",...args],{
    env:{...process.env,APPDATA:profile,LOCALAPPDATA:profile,XDG_DATA_HOME:profile,GODOT_SILENCE_ROOT_WARNING:"1"},
    encoding:"utf8",timeout:script==="check-city-terrain"?420000:180000,maxBuffer:4*1024*1024
  });
  if(run.error)throw run.error;
  const output=run.stdout+"\n"+run.stderr;
  if(run.status!==0||/(?:ERROR|WARNING):/.test(output)||!output.includes(success))
    throw Error([script,...args,"failed",output.slice(-2500)].join(" "));
  console.log(output.split(/\r?\n/).find(line=>line.includes(success)));
}

check("check-city-terrain","City terrain 13 regions");
check("check-city-directions","Checked projections, bends, overpasses");
check("check-city-map","Checked travel maps for 13 regions");
check("check-city-frontage","walk-ups on all four frontages");
check("check-city-garden","garage clearance passed");
check("check-city-tour","reversible stair flights passed");
check("check-city-walk","driveways and bay-to-host walks in 13 cities");
check("check-city-traffic","city lanes across 13 surveys. Failures 0");
for(const id of requested.length?requested:all){
  const route=JSON.parse(readFileSync(resolve(directory,id+".route"),"utf8"));
  assert.ok(route.estate.startsWith(id+"/")&&route.shore.startsWith(id+"/"));
  check("try-city","Drove to the manor and coast in "+id,["--test","--journey",id]);
}

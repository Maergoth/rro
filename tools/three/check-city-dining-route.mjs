// Two real surveyed restaurant layouts and a controlled, full public roster.
// No network endpoint, account, saved profile or launcher is involved.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,mkdtempSync,readFileSync,writeFileSync} from "node:fs";
import {dirname,resolve} from "node:path";
import {cityBusinesses,cityHouses,cityRestaurant,getCity} from "../../dist/server/city-world.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {streetDiningRoom} from "../../dist/server/layout-service.js";

const render=process.argv.includes("--rendered");
const walk=process.argv.includes("--walk-through");
const target=resolve("run/world-pass/dining-route");
mkdirSync(target,{recursive:true});
const out=mkdtempSync(resolve(target,render?"vulkan-":"headless-"));
const registry=loadContent(),db=createDatabase(":memory:",registry);
const region="us-gulf-coast",project=getCity(region),trip=cityRestaurant(db,region);
const walks=cityBusinesses(db,region).walks.filter(w=>w.built);
const second=walks.find(w=>w.name==="Cypress Quay");
assert(second && second.restaurantId!==trip.restaurantId);
trip.room=streetDiningRoom(db,registry,trip.restaurantId);
const other=streetDiningRoom(db,registry,second.restaurantId);
db.close();
const file=resolve(out,"scene.json");
writeFileSync(file,JSON.stringify({project:{...project,walks},trip,second,other,houses:cityHouses}));
const env=Object.fromEntries(Object.entries(process.env).filter(([key])=>!key.startsWith("RRO_")));
for(const key of ["APPDATA","LOCALAPPDATA","XDG_DATA_HOME","XDG_CACHE_HOME","HOME","USERPROFILE","TEMP","TMP"])env[key]=out;
Object.assign(env,{RRO_CITY_ACCESS:file,RRO_DINING_OUT:out,RRO_DINING_RENDER:render?"1":"0",RRO_DINING_WALK:walk?"1":"0"});
if(render&&process.argv.includes("--compare-culling"))env.RRO_COMPARE_CULLING="1";
const exe=render?process.env.GODOT_VULKAN:process.env.GODOT;
assert(exe,render?"Set GODOT_VULKAN to the staged Vulkan executable":"Set GODOT to the staged engine");
const flags=render?["--position","-25000,-25000","--resolution","3840x2160","--max-fps","240",
  "--disable-vsync","--rendering-method","forward_plus","--rendering-driver","vulkan"]:["--headless"];
if(walk&&!render)flags.push("--fixed-fps","20");
console.log(out);
const proc=spawnSync(resolve(exe),[...flags,"--audio-driver","Dummy","--path",resolve("apps/client-godot"),
  "--log-file",resolve(out,"godot.log"),"--script",resolve("tools/three/check-city-dining-route.gd")],
  {cwd:dirname(resolve(exe)),env,encoding:"utf8",windowsHide:true,timeout:walk?900000:180000});
const log=(proc.stdout??"")+(proc.stderr??"");
writeFileSync(resolve(out,"run.log"),log);
console.log(log.slice(-4500));
assert.equal(proc.status,0,String(proc.error??""));
assert.match(log,/City dining route passed/);
if(walk)assert.match(log,/Continuous sidewalk round trip passed/);
assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
if(render){
  const frames=JSON.parse(readFileSync(resolve(out,"frames.json")));
  const summary={};
  for(const [key,rows] of Object.entries(Object.groupBy(frames,f=>f.phase))){
    const sorted=rows.map(f=>f.us).sort((a,b)=>a-b);
    const peak=k=>Math.max(...rows.map(f=>f[k]??f.stages[k]??0));
    const average=a=>a.reduce((x,y)=>x+y,0)/a.length;
    summary[key]={frames:rows.length,avgFps:Math.round(1e6/average(sorted)),slowestPercentFps:Math.round(1e6/average(sorted.slice(-Math.ceil(sorted.length*.01)))),
      p99:sorted[Math.ceil(sorted.length*.99)-1],peak:sorted.at(-1),traffic:peak("traffic"),walkers:peak("walkers"),
      host:peak("crew_spawn"),plate:peak("guest_plate"),actors:peak("front_room_actors"),handoff:peak("city_restaurant"),
      stream:peak("stream_us"),tick:peak("tick_us"),gpuMs:peak("gpu_ms"),pipelines:rows.reduce((p,f)=>p+f.pipelines,0)};
    if(key==="first"||key.endsWith("-cast")){
      summary[key].firstHostFrame=rows.find(r=>r.actors===1)?.us;
      summary[key].firstDinerFrame=rows.find(r=>r.actors===2)?.us;
    }
  }
  writeFileSync(resolve(out,"summary.json"),JSON.stringify(summary,null,2));
  console.table(summary);
}

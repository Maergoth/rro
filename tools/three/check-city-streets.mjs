// Build the server first. By default only check the streamed scene, headlessly.
// With permission: node tools/three/check-city-streets.mjs --render --preset=High gb-london
// Add --all for every region. Each region writes camera positions and scene counts.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join,resolve} from "node:path";
import {parseArgs} from "node:util";
import {getCity,cityHouses,cityRestaurant,cityRestaurants,CITY_REVISION} from "../../dist/server/city-world.js";
import {doorstep} from "../../dist/server/city-presence.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {streetDiningRoom} from "../../dist/server/layout-service.js";

const {values:{render,preset,all},positionals}=parseArgs({allowPositionals:true,options:{
  all:{type:"boolean"},render:{type:"boolean"},preset:{type:"string",default:"High"}
}});
assert(["Performance","Balanced","High","Ultra"].includes(preset),"Unknown street preset");
assert(!all||!positionals.length,"Use --all or a list of region IDs");

// Choose the urban street from the permanent market catchment and
// building height. The comparison cameras are independent of new players.
function sampleSites(city,spawn){
  const candidates=city.ordinary.filter(l=>l.model==="house"||l.tower);
  const distance=l=>Math.hypot(l.centerX-spawn.x,l.centerZ-spawn.z);
  const types={
    urban:l=>l.tower&&l.paved,
    suburban:l=>l.hasGarage&&l.width<40,
    rural:l=>l.width>=55&&!l.paved
  };
  return Object.entries(types).map(([type,accept])=>{
    let home,best=Infinity;
    for(const lot of candidates){
      if(!accept(lot))continue;
      const r=distance(lot);
      const score=r-(type==="urban"?lot.stories*4:0);
      if(r>20&&score<best){best=score;home=lot;}
    }
    assert(home,city.region+" missing "+type+" street sample");
    return {...doorstep(home),type,id:home.id,address:home.address,stories:home.stories};
  });
}

const base=mkdtempSync(join(tmpdir(),"city-streets-"));
const out=resolve("run/world-pass/streets",CITY_REVISION,render?preset:"headless");
const content=loadContent(),db=createDatabase(":memory:",content);
try{
  const regions=db.prepare("SELECT id FROM regions ORDER BY id").all().map(r=>r.id);
  const ids=all?regions:positionals.length?[...new Set(positionals)]:["us-gulf-coast","jp-kanto","us-mid-atlantic"];
  for(const id of ids)assert(regions.includes(id),"Unknown region "+id);
  mkdirSync(out,{recursive:true});
  writeFileSync(join(base,"houses.json"),JSON.stringify(cityHouses));
  writeFileSync(join(base,"audit.json"),JSON.stringify({ids,preset,out,revision:CITY_REVISION,render:!!render}));
  for(const id of ids){
    const city=getCity(id),walks=cityRestaurants(db,id),trip=cityRestaurant(db,id);
    trip.room=streetDiningRoom(db,content,trip.restaurantId);
    const spawn=doorstep(trip.unit);
    writeFileSync(join(base,id+".city"),JSON.stringify({...city,walks,trip,spawn,sites:sampleSites(city,spawn)}));
  }
  const mode=render?["--rendering-driver","vulkan","--rendering-method","forward_plus",
    "--position","-32000,-32000","--resolution","1280x720"]:["--headless"];
  const check=spawnSync(process.env.GODOT??"godot",[...mode,"--audio-driver","Dummy","--path","apps/client-godot",
    "--script","../../tools/three/check-city-streets.gd"],{env:{...process.env,APPDATA:base,LOCALAPPDATA:base,
    XDG_DATA_HOME:base,RRO_STREET_TEST:base},timeout:60000*(ids.length+1),windowsHide:true,encoding:"utf8"});
  if(check.error)throw check.error;
  const log=check.stdout+check.stderr;
  console.log(log);
  assert.equal(check.status,0);
  assert(log.includes("Checked "+ids.length+" streets on "+CITY_REVISION));
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
  console.log(out);
}finally{
  db.close();
  rmSync(base,{recursive:true,force:true});
}

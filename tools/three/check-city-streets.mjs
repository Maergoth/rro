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
import {cityDealers,cityPiers,cityServices} from "../../dist/server/city-services.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {streetDiningRoom} from "../../dist/server/layout-service.js";

const {values:{render,preset,all,pairs,activity,relay,approaches,out:output,pack,resolution},positionals}=parseArgs({allowPositionals:true,options:{
  activity:{type:"boolean"},relay:{type:"boolean"},approaches:{type:"boolean"},
  all:{type:"boolean"},render:{type:"boolean"},preset:{type:"string",default:"High"},
  pairs:{type:"boolean"},out:{type:"string"},pack:{type:"string"},resolution:{type:"string",default:"1920x1080"}
}});
assert(/^\d{3,4}x\d{3,4}$/.test(resolution));
assert(["Performance","Balanced","High","Ultra"].includes(preset),"Unknown street preset");
assert(!all||!positionals.length,"Use --all or a list of region IDs");
assert(!relay||activity&&pairs,"Compare Relay with --pairs --activity --relay");
assert(!approaches||relay,"Use --approaches with --relay to review just the forecourt approaches");

// Choose the urban street from the permanent market catchment and
// building height. The comparison cameras are independent of new players.
function sampleSites(city,spawn){
  const candidates=city.ordinary.filter(l=>l.model==="house"||l.tower);
  const distance=l=>Math.hypot(l.centerX-spawn.x,l.centerZ-spawn.z);
  const types={
    urban:l=>l.tower&&l.paved,
    suburban:l=>l.hasGarage&&l.width<40&&!l.paved,
    rural:l=>l.width>=55&&!l.paved
  };
  // A garage on the edge of a paved block is a poor suburban sample.
  // Measure the surrounding street as well as the individual property.
  const blocks=new Map();
  for(const home of city.ordinary){
    if(home.model==="plot")continue;
    const k=Math.floor(home.centerX/128)+","+Math.floor(home.centerZ/128);
    if(!blocks.has(k))blocks.set(k,[]);
    blocks.get(k).push(home);
  }
  function surroundings(lot){
    const x=Math.floor(lot.centerX/128),z=Math.floor(lot.centerZ/128);
    let count=0,tall=0,paved=0;
    for(let i=x-1;i<=x+1;i++)for(let j=z-1;j<=z+1;j++){
      for(const home of blocks.get(i+","+j)??[]){
        if((lot.centerX-home.centerX)**2+(lot.centerZ-home.centerZ)**2>120**2)continue;
        count++;
        if(home.tower)tall++;
        if(home.paved)paved++;
      }
    }
    return {count,tall,paved};
  }
  return Object.entries(types).map(([type,accept])=>{
    let home,best=Infinity;
    for(const lot of candidates){
      if(!accept(lot))continue;
      const r=distance(lot);
      let score=r-(type==="urban"?lot.stories*4:0);
      if(r<=20||score>=best)continue;
      if(type!=="urban"){
        const {count,tall,paved}=surroundings(lot);
        if(tall||paved>count*.1)continue;
        score+=type==="suburban"?Math.abs(count-22)*80:count*120;
      }
      if(score<best){best=score;home=lot;}
    }
    assert(home,city.region+" missing "+type+" street sample");
    const nearby=surroundings(home);
    if(type==="urban"){
      assert(nearby.paved>=nearby.count*.85,city.region+" too many lawns along the dense street");
      assert(nearby.tall>=3,city.region+" isolated high-rise");
    }
    return {...doorstep(home),type,id:home.id,address:home.address,stories:home.stories,nearby};
  });
}

const base=mkdtempSync(join(tmpdir(),"city-streets-"));
const out=output?resolve(output):resolve("run/world-pass/streets",CITY_REVISION,render?preset:"headless",pairs?"paired":"");
const content=loadContent(),db=createDatabase(":memory:",content);
try{
  const regions=db.prepare("SELECT id FROM regions ORDER BY id").all().map(r=>r.id);
  const ids=all?regions:positionals.length?[...new Set(positionals)]:["us-gulf-coast","jp-kanto","us-mid-atlantic"];
  for(const id of ids)assert(regions.includes(id),"Unknown region "+id);
  mkdirSync(out,{recursive:true});
  writeFileSync(join(base,"houses.json"),JSON.stringify(cityHouses));
  writeFileSync(join(base,"audit.json"),JSON.stringify({ids,preset,out,revision:CITY_REVISION,render:!!render,pairs:!!pairs,activity:!!activity,relay:!!relay,approaches:!!approaches}));
  for(const id of ids){
    const city=getCity(id),walks=cityRestaurants(db,id),trip=cityRestaurant(db,id);
    trip.room=streetDiningRoom(db,content,trip.restaurantId);
    const spawn=doorstep(trip.unit);
    const stops=activity?{services:cityServices(db,id),piers:cityPiers(city),dealers:cityDealers(db,id)}:{};
    writeFileSync(join(base,id+".city"),JSON.stringify({...city,...stops,walks,trip,spawn,sites:sampleSites(city,spawn)}));
  }
  const mode=render?["--rendering-driver","vulkan","--rendering-method","forward_plus",
    "--position","-32000,-32000","--resolution",pairs?resolution:"1280x720","--max-fps","48"]:["--headless"];
  const project=pack?["--main-pack",resolve(pack)]:["--path",resolve("apps/client-godot")];
  const check=spawnSync(process.env.GODOT??"godot",[...mode,"--audio-driver","Dummy",...project,
    "--script",resolve("tools/three/check-city-streets.gd")],{cwd:pack?base:process.cwd(),env:{...process.env,APPDATA:base,LOCALAPPDATA:base,
    XDG_DATA_HOME:base,RRO_STREET_TEST:base},timeout:100000*(ids.length+1),windowsHide:true,encoding:"utf8"});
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

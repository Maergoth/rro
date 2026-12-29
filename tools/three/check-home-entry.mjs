// One fresh process per address. Only --render uses a graphics device.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,writeFileSync} from "node:fs";
import {dirname,resolve} from "node:path";
import {parseArgs} from "node:util";
import {cityHouses,cityRestaurant,getCity} from "../../dist/server/city-world.js";
import {homeSnapshot} from "../../dist/server/home-snapshot.js";
import {furnitureById} from "../../dist/server/home-layout.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {streetDiningRoom} from "../../dist/server/layout-service.js";

const {values:{render,out,rooms,venue,frontage}}=parseArgs({options:{render:{type:"boolean"},out:{type:"string"},rooms:{type:"boolean"},venue:{type:"boolean"},frontage:{type:"boolean"}}});
assert(!(rooms&&venue),"Use --venue for timing and --rooms for visual review separately");
assert(!frontage||venue,"Use --frontage together with --venue");
const target=resolve(out??"run/world-pass/home-entry/"+(render?"vulkan":"headless"));
if(render)assert(process.env.GODOT_VULKAN,"Set GODOT_VULKAN to the approved test executable");
const exe=render?resolve(process.env.GODOT_VULKAN):process.env.GODOT??"godot";
const backend=render?["--windowed","--position","-32000,-32000","--resolution","1600x900",
  "--rendering-method","forward_plus","--rendering-driver","vulkan","--disable-vsync"]:["--headless"];
const first=rooms?["us-gulf-coast","151 Danneel Street"]:["us-mid-atlantic","12 Coral Road"];
const registry=venue?loadContent():null;
const db=registry?createDatabase(":memory:",registry):null;
for(const [region,address] of [first,["jp-kanto","17 Shiro Way"]]){
  const lot=getCity(region).ordinary.find(l=>l.address===address);
  assert(lot && (region==="jp-kanto" ? lot.tower && lot.stories===20 : lot.homePlan===(rooms?"terrace":"cottage")));
  const houses=structuredClone(cityHouses);
  if(rooms&&lot.homePlan==="terrace"){
    // Use the same edited bathroom as the two-client household test.
    const plan=houses.terrace;
    plan.layout.objects=plan.layout.objects.filter(item=>item.definitionId!=="shower");
    plan.layout.objects.push({id:"new-bath",definitionId:"brook-bath",x:8,y:0,rotation:0});
    plan.furniture.push(furnitureById.get("brook-bath"));
    plan.snapshot=homeSnapshot(plan.layout,true);
  }
  const folder=resolve(target,region);
  mkdirSync(folder,{recursive:true});
  const source=resolve(folder,"fixture.json");
  const trip=db?cityRestaurant(db,region):undefined;
  const restaurant=trip?streetDiningRoom(db,registry,trip.restaurantId):undefined;
  const approach=frontage?{access:trip.access,venue:trip.venue}:undefined;
  writeFileSync(source,JSON.stringify({lot,houses,render:!!render,restaurant,approach}));
  const env=Object.fromEntries(Object.entries(process.env).filter(([key])=>!key.startsWith("RRO_")));
  for(const k of ["APPDATA","LOCALAPPDATA","XDG_DATA_HOME","XDG_CACHE_HOME","HOME","USERPROFILE","TEMP","TMP"])env[k]=folder;
  env.RRO_ENTRY=source;
  const run=spawnSync(exe,[...backend,"--max-fps","240","--audio-driver","Dummy","--path",resolve("apps/client-godot"),
    "--log-file",resolve(folder,"godot.log"),"--script",resolve(rooms?"tools/three/review-home-rooms.gd":"tools/three/check-home-entry.gd")],
    {cwd:render?dirname(exe):process.cwd(),env,encoding:"utf8",windowsHide:true,timeout:90000});
  if(run.error)throw run.error;
  const log=(run.stdout??"")+(run.stderr??"");
  console.log(log);
  assert.equal(run.status,0);
  assert(log.includes("Entry passed "+address));
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
}
db?.close();

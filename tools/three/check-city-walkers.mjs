// Feed Godot the same surveys and floor plans returned on city start.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {getCity,cityHouses,cityRestaurant,cityRestaurants} from "../../dist/server/city-world.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {streetDiningRoom} from "../../dist/server/layout-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {publicCrew} from "../../dist/server/street-dining.js";

const base=mkdtempSync(join(tmpdir(),"city-walkers-"));
const content=loadContent(),db=createDatabase(":memory:",content);
const service=LiveService.career(db,content);
try{
  writeFileSync(join(base,"houses.json"),JSON.stringify(cityHouses));
  for(const {id} of db.prepare("SELECT id FROM regions ORDER BY id").all()){
    const city=getCity(id),walks=cityRestaurants(db,id),trip=cityRestaurant(db,id);
    trip.room=streetDiningRoom(db,content,trip.restaurantId);
    const shift=service.openShift(trip.restaurantId,null);
    const crew=[...publicCrew(service.snapshot(shift.id)).display.values()].map(npc=>({npc}));
    assert.ok(crew.length);
    const [x,z]=trip.access.path.at(-1);
    const ordinary=city.ordinary.filter(lot=>Math.hypot(lot.centerX-x,lot.centerZ-z)<450);
    writeFileSync(join(base,id+".city"),JSON.stringify({...city,ordinary,walks,trip,crew}));
  }
  for(const [script,expected] of [
    ["check-city-walkers.gd",/Checked 13 city walks/],
    ["check-city-walker-animation.gd",/City pedestrian cadence, terrain, stair sampling, instant turns and mirror views passed/]
  ]){
    const check=spawnSync(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy","--path","apps/client-godot",
      "--script","../../tools/three/"+script,"--quit-after","120"],{env:{...process.env,APPDATA:base,LOCALAPPDATA:base,XDG_DATA_HOME:base,
      RRO_WALK_TEST:base},timeout:120000,windowsHide:true,encoding:"utf8"});
    const log=check.stdout+check.stderr;
    console.log(log);
    if(check.error)throw check.error;
    assert.equal(check.status,0);
    assert.match(log,expected);
    assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
  }
}finally{
  service.stop();
  db.close();
  rmSync(base,{recursive:true,force:true});
}

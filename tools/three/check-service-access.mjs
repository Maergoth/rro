// Run after building the server. Use the actual reserved sites, street
// projection and parcel stock without connecting to a player account.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join,resolve} from "node:path";
import {getCity} from "../../dist/server/city-world.js";
import {cityDealers,cityServices} from "../../dist/server/city-services.js";
import {streetParking} from "../../dist/server/city-ground.js";
import {createDatabase} from "../../dist/server/database.js";
import {loadContent} from "../../dist/server/content.js";

const dir=mkdtempSync(join(tmpdir(),"rro-drive-"));
const db=createDatabase(":memory:",loadContent());
try{
  for(const {id} of db.prepare("SELECT id FROM regions ORDER BY id").all()){
    const city=getCity(id),services=cityServices(db,id),dealers=cityDealers(db,id);
    assert.equal(services.length+dealers.length,city.facilities.length);
    for(const site of [...services,...dealers]){
      const [x,z]=site.entrance;
      site.spots=streetParking(city,{x,z},1,32);
    }
    // Keep the entire connected street and shore survey, with only the
    // deeds / private walks on the tiles near a service forecourt.
    const near=p=>city.facilities.some(f=>p.x<f.x+65 && p.x+p.width>f.x-65 && p.z<f.z+65 && p.z+p.depth>f.z-65);
    const ordinary=city.ordinary.filter(near);
    writeFileSync(join(dir,id+".json"),JSON.stringify({...city,ordinary,services,dealers}));
  }
  const result=spawnSync(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy",
    "--path","apps/client-godot","--script",resolve("tools/three/check-service-access.gd"),"--",dir],{
    env:{...process.env,APPDATA:dir,LOCALAPPDATA:dir,XDG_DATA_HOME:dir},
    encoding:"utf8",windowsHide:true,timeout:180000
  });
  if(result.error)throw result.error;
  const log=result.stdout+result.stderr;
  console.log(log);
  assert.equal(result.status,0);
  assert.match(log,/Checked 13 regions/);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
}finally{
  db.close();
  rmSync(dir,{recursive:true,force:true});
}

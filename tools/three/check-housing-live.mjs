// Headless Godot against the real API, with no dependency on a desktop save.
import {spawn} from "node:child_process";
import {once} from "node:events";
import {mkdirSync} from "node:fs";
import {resolve} from "node:path";
import assert from "node:assert/strict";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {signup} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {housing,housingParcels} from "../../dist/server/housing.js";
import {foundRestaurant,getLayout} from "../../dist/server/layout-service.js";

const root=resolve(process.env.RRO_HOUSING_TEST_ROOT??"run/housing-test/live");
mkdirSync(root,{recursive:true});
const content=loadContent(),db=createDatabase(":memory:",content);
const {account,sessionToken}=signup(db,content,{username:"test_housing",password:"TestingHomes123",email:"test@example.invalid",displayName:"Willow"});
const id=account.characterId;
train(db,content,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
buyStartingCar(db,content,id,{bike:true});
db.prepare("UPDATE characters SET cash_cents=2500000,home_region_id='us-mid-atlantic' WHERE id=?").run(id);
const house=foundRestaurant(db,content,account,{name:"Studio test",regionId:"us-mid-atlantic",finance:true});
const plan=getLayout(db,content,house.id);
const live=new LiveService(db,content,10,5);
const server=createHttpServer(db,content,live);
server.listen(0,"127.0.0.1");
await once(server,"listening");
try{
  const start=housing(db,id);
  const child=spawn(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy","--path","apps/client-godot",
    "--script","../../tools/three/check-housing-live.gd"],{env:{...process.env,APPDATA:root,LOCALAPPDATA:root,XDG_DATA_HOME:root,
    RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,RRO_TEST_TOKEN:sessionToken},timeout:25000,windowsHide:true});
  let log="";
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",data=>{log+=data;process.stdout.write(data);});
  const [code]=await once(child,"close");
  assert.equal(code,0);
  assert.match(log,/Housing round trip complete/);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
  const result=housing(db,id);
  assert.equal(result.home.tenure,"own");
  assert.equal(result.home.layout.objects.length,1);
  assert.equal(result.home.layout.upperFloors.length,19);
  assert.equal(result.home.layout.upperFloors.at(-1).cells[0].surfaceId,"ink-checker");
  const quote=housingParcels(db,start.regionId,start.area,"wide").listings[0];
  assert.equal(result.home.parcel.shape,"wide");
  const finishes=2*start.construction.walls["lagoon-zellige"]+5*start.construction.floors["ink-checker"];
  assert.equal(result.cashCents,start.cashCents-quote.priceCents-quote.rentCents-7500-finishes-19*start.construction.stairsCents);
  assert.deepEqual(result.bonuses,{dexterity:.1});
  const updated=getLayout(db,content,house.id);
  const offer=plan.equipmentShop.offers.find(o=>o.definitionId==="mop-bucket" && o.rank===1);
  assert.equal(updated.objects.length,plan.objects.length+1);
  assert.equal(updated.treasuryCents,plan.treasuryCents-offer.costCents);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_shifts").get().n,0);
}finally{
  server.close();
  live.stop();
  db.close();
}

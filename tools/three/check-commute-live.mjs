// Temporary account and HTTP server. No launcher, active save or network needed.
import {spawn} from "node:child_process";
import {once} from "node:events";
import {mkdirSync} from "node:fs";
import {resolve} from "node:path";
import assert from "node:assert/strict";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {signup} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar,previewNewCars} from "../../dist/server/starting-car.js";
import {changeHousing} from "../../dist/server/housing.js";
import {startingDevice} from "../../dist/server/personal-devices.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";
import {currentPresence} from "../../dist/server/home-visits.js";
import {businessLots,dealerLots,location,areaAt,width} from "../../dist/server/district-lots.js";

const root=resolve(process.env.RRO_COMMUTE_CAPTURE_DIR||"run/commute-live");
mkdirSync(root,{recursive:true});
const reg=loadContent(),db=createDatabase(":memory:",reg),regionId="us-mid-atlantic";
const {account,sessionToken}=signup(db,reg,{username:"BayTraveler",password:"TestingTrip123",email:"trip@test.invalid",displayName:"Morgan"});
const id=account.characterId;
train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
buyStartingCar(db,reg,id,{bike:true});
db.prepare("INSERT INTO career_paths VALUES(?,'solo')").run(id);
db.prepare("UPDATE characters SET home_region_id=?,cash_cents=9000000 WHERE id=?").run(regionId,id);
db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?, 'boardwalk-surf-wagon-00',1)").run(id);
changeHousing(db,id,{action:"buy",area:"city",listingId:"townhouse",regionId,version:0});
foundRestaurant(db,reg,account,{name:"Maple Terrace",regionId,finance:true});
const diner=signup(db,reg,{username:"TripDiner",password:"TestingTrip123",email:"diner@test.invalid",displayName:"Sam"});
const guest=diner.account.characterId;
train(db,reg,guest,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
buyStartingCar(db,reg,guest,{bike:true});
for(const key of [id,guest])startingDevice(db,key);
db.prepare("INSERT INTO career_paths VALUES(?,'solo')").run(guest);
db.prepare("UPDATE characters SET home_region_id=?,cash_cents=9000000 WHERE id=?").run(regionId,guest);
db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
  SELECT 'job-test',?,id,region_id,'server',? FROM restaurants WHERE is_npc=1 AND region_id=? LIMIT 1`).run(guest,Date.now(),regionId);
// Legacy character with no home should receive the family fallback.
const live=LiveService.career(db,reg),server=createHttpServer(db,reg,live);
const sockets=attachRealtime(server,db,live);
server.listen(0,"127.0.0.1");
await once(server,"listening");
// Advance the NPC's work only. The client must request its own check, receive
// the paid snapshot over the socket and leave via the normal HTTP endpoint.
const visit=db.prepare(`SELECT v.stage,v.party_id,p.service_shift_id FROM dining_visits v
  JOIN parties p ON p.id=v.party_id WHERE p.guest_character_id=?`);
const service=setInterval(()=>{
  const row=visit.get(guest);
  if(!row||row.stage==="paid"||row.stage==="closed")return;
  const task=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND state='open' ORDER BY rowid LIMIT 1").get(row.party_id);
  if(task){
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),task.id);
    live.finishTask(task,reg.activityById.get(task.activity_id),null,92);
  }
  live.emitSnapshot(row.service_shift_id);
},150);
async function checkClient(name,env){
  const profiling=name==="street-loading"||name==="street-materials";
  const rendered=profiling&&process.argv.includes("--rendered");
  const mode=profiling?[...(rendered?["--rendering-driver","vulkan","--rendering-method","forward_plus","--position","-32000,-32000"]:["--headless"]),
    "--resolution","3840x2160",...(process.argv.includes("--verbose")?["--verbose"]:[])]:
    process.argv.includes("--capture")?["--rendering-method","forward_plus","--rendering-driver","vulkan","--position","-32000,-32000","--resolution","1600x900"]:["--headless"];
  const path=rendered?"run/rtx-test/client":"apps/client-godot";
  const prefix=rendered?"res://../../../tools/three/":"../../tools/three/";
  const options=rendered?["--rendered",...(process.argv.includes("--settings")?["--settings"]:[])]:[];
  const child=spawn(process.env.GODOT??"godot",[...mode,"--audio-driver","Dummy","--path",path,
    "--script",prefix+"check-"+name+".gd","--",root,...options],{env:{...process.env,APPDATA:root,LOCALAPPDATA:root,XDG_DATA_HOME:root,...env},
    timeout:65000,windowsHide:true});
  let log="";
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",data=>{log+=data;process.stdout.write(data);});
  const [code]=await once(child,"close");
  assert.equal(code,0);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)/i);
  return log;
}
try{
  if(process.argv.includes("--walk-in")){
    const venue=db.prepare("SELECT id FROM restaurants WHERE owner_character_id=?").get(id).id;
    const restaurant=db.prepare(`SELECT id FROM restaurants WHERE region_id=? AND is_npc=1 AND status='active'
      AND id NOT IN (SELECT restaurant_id FROM employments WHERE character_id=?) LIMIT 1`).get(regionId,guest).id;
    const shift=live.visitNpc(restaurant,diner.account).id;
    if(!db.prepare("SELECT 1 FROM parties WHERE service_shift_id=?").get(shift))live.createParty(shift,"npc",null,2);
    const other=signup(db,reg,{username:"TripPatron",password:"TestingTrip123",email:"patron@test.invalid",displayName:"Avery"}).account;
    train(db,reg,other.characterId,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,other.characterId,{bike:true});
    db.prepare("UPDATE characters SET home_region_id=?,cash_cents=9000000,primary_color='94332d' WHERE id=?").run(regionId,other.characterId);
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
      .run("job-patron",other.characterId,venue,regionId,Date.now());
    live.join(other,shift,{kind:"guest",partySize:1});
    const heartbeat=setInterval(()=>live.heartbeat(other,shift),2000);
    heartbeat.unref();
    live.snapshot(shift);
    const log=await checkClient("commute-live",{
      RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,RRO_TEST_TOKEN:sessionToken,RRO_TEST_DINER:diner.sessionToken,
      RRO_TEST_WALK:venue,RRO_TEST_TABLE:restaurant});
    assert.match(log,/Restaurant walk-in complete/);
    assert.equal(visit.get(guest).stage,"paid");
    assert.equal(db.prepare("SELECT count(*) n FROM service_shifts").get().n,2);
    clearInterval(heartbeat);
    assert.deepEqual(db.prepare("SELECT character_id FROM shift_presences WHERE left_at IS NULL").all().map(p=>p.character_id),[other.characterId]);
    live.leave(other,shift);
    assert.equal(db.prepare("SELECT count(*) n FROM shift_presences WHERE left_at IS NULL").get().n,0);
  }else if(process.argv.includes("--profile-street")){
    // Keep the same server-supplied neighbourhood for both cold entries.
    // Place a keyed, furnished neighbour and a private home on the block.
    const materials=process.argv.includes("--materials");
    const neighbors=materials||process.argv.includes("--neighbors");
    if(neighbors){
      const capacity=db.prepare("SELECT capacity FROM regions WHERE id=?").get(regionId).capacity;
      const reserved=new Set([...businessLots(regionId,capacity),...dealerLots(db,regionId,capacity)]);
      const homeLot=db.prepare("SELECT lot FROM residential_sites WHERE character_id=?").get(id).lot;
      const {x,z}=location(homeLot);
      const cols=width/20;
      const sites=[];
      for(let row=-3;row<=3;row++)for(let col=-3;col<=3;col++){
        const lot=homeLot+col+row*cols;
        const pos=location(lot);
        if(lot!==homeLot&&!reserved.has(lot)&&areaAt(pos.x,pos.z)==="city")sites.push(lot);
      }
      const distance=lot=>Math.hypot(location(lot).x-x,location(lot).z-z);
      sites.sort((a,b)=>distance(a)-distance(b));
      for(let i=0;i<2;i++){
        const owner=i===0?guest:signup(db,reg,{username:"BlockResident",password:"TestingTrip123",email:"block@test.invalid",displayName:"River"}).account.characterId;
        if(i){
          train(db,reg,owner,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
          buyStartingCar(db,reg,owner,{bike:true});
          db.prepare("INSERT INTO career_paths VALUES(?,'solo')").run(owner);
        }
        db.prepare("UPDATE characters SET home_region_id=?,cash_cents=9000000 WHERE id=?").run(regionId,owner);
        changeHousing(db,owner,{action:"buy",area:"city",listingId:"townhouse",regionId,version:0});
        db.prepare("UPDATE residential_sites SET lot=? WHERE character_id=?").run(sites[i],owner);
        if(!i)db.prepare("INSERT INTO home_access VALUES(?,?,NULL,0)").run(owner,id);
      }
    }
    // Run the isolated material pass in its own process. No probe work or
    // counters run during the normal home and rejoin timing samples.
    for(const kind of materials?["materials"]:["rejoin","home"]){
      const timing=await checkClient(kind==="materials"?"street-materials":"street-loading",{RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,
        RRO_TEST_TOKEN:sessionToken,RRO_TEST_STREET:kind,RRO_TEST_NEIGHBORS:neighbors?"1":""});
      assert.match(timing,materials?/Outdoor materials complete/:/Cold load /);
    }
  }else{
  const offers=previewNewCars(reg,40000,"first-lot");
  assert.equal(offers[0].priceCents,40000);
  assert.match(await checkClient("first-cars",{RRO_FIRST_CARS:JSON.stringify(offers)}),/First dealership errors \[\]/);
  const log=await checkClient("commute-live",{
    RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,RRO_TEST_TOKEN:sessionToken,RRO_TEST_DINER:diner.sessionToken});
  assert.match(log,/Commute round trip complete/);
  assert.equal(currentPresence(db,id),null);
  assert.equal(currentPresence(db,guest),null);
  assert.equal(visit.get(guest).stage,"paid");
  assert.equal(db.prepare("SELECT count(*) n FROM service_shifts").get().n,2);
  assert.equal(db.prepare("SELECT count(*) n FROM shift_presences WHERE left_at IS NULL").get().n,0);
  assert.equal(db.prepare("SELECT count(*) n FROM street_parking WHERE character_id=?").get(id).n,2);
  const purchased = log.match(/Bought and boarded ([\w-]+)/)?.[1];
  // The six-hour lot rotates through model and finish pairs (00, 01,
  // 10, 11, 20, 21). Verify against the actual car's catalogue.
  const compact=reg.supplies.find(item=>item.bay==="personal"&&item.id==="puddlejumper-city-car");
  assert.ok(compact.variants.some(v=>v.key===purchased),"Unexpected first showroom vehicle "+purchased);
  assert.deepEqual(db.prepare("SELECT sku FROM personal_vehicles WHERE character_id=? AND selected=1").all(id).map(row=>row.sku),[purchased]);
  assert.equal(db.prepare("SELECT count(*) n FROM property_exteriors").get().n,1);
  }
}finally{
  clearInterval(service);
  await sockets.close();
  server.close();
  live.stop();
  db.close();
}

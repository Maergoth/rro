// Compare independent driver and pedestrian clients using loopback city
// presence. They share a survey, sequence barriers and no NPC simulation.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {existsSync,mkdirSync,mkdtempSync,readFileSync,writeFileSync} from "node:fs";
import {rm} from "node:fs/promises";
import {tmpdir} from "node:os";
import {resolve} from "node:path";
import {setTimeout as wait} from "node:timers/promises";
import {signup} from "../../dist/server/auth.js";
import {getCity,cityHouses,cityRestaurant,cityRestaurants} from "../../dist/server/city-world.js";
import {ensureCityPresence,saveCar,saveReturn} from "../../dist/server/city-presence-store.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {streetDiningRoom} from "../../dist/server/layout-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {publicCrew} from "../../dist/server/street-dining.js";

const base=mkdtempSync(resolve(tmpdir(),"commuters-"));
const content=loadContent(),db=createDatabase(":memory:",content),service=LiveService.career(db,content);
const region="jp-kanto",sku="boardwalk-surf-wagon-00",city=getCity(region);
const server=createHttpServer(db,content,service);
const clients=[];
const varied=process.argv.includes("--varied");
const during=process.argv.includes("--during")?6:0;
const join=!!during||process.argv.includes("--join"),missed=process.argv.includes("--missed");
const releaseTicks=missed?8:process.argv.includes("--late")?6:0;
const read=file=>JSON.parse(readFileSync(resolve(base,file),"utf8"));
function start(role){
  const {account:{characterId:id},sessionToken}=signup(db,content,{username:role+"View",password:"TestCommute123",displayName:role,email:role+"@test.invalid"});
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(region,id);
  if(role==="driver")db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected) VALUES(?,?,1)").run(id,sku);
  const profile=resolve(base,role);
  mkdirSync(profile);
  const child=spawn(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy","--path","apps/client-godot","--script",resolve("tools/three/check-city-commuters.gd")],{
    windowsHide:true,timeout:45000,env:{...process.env,APPDATA:profile,LOCALAPPDATA:profile,XDG_DATA_HOME:profile,
      RRO_COMMUTE_ROOT:base,RRO_COMMUTE_ROLE:role,RRO_COMMUTE_TOKEN:sessionToken,RRO_COMMUTE_PORT:String(server.address().port)}});
  const client={role,id,child,log:"",exit:once(child,"close")};
  clients.push(client);
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",data=>{
    client.log+=data;
    if(/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)/i.test(client.log))
      for(const peer of clients)peer.child.kill();
  });
  return client;
}
try{
  ensureCityPresence(db);
  const trip=cityRestaurant(db,region);
  trip.room=streetDiningRoom(db,content,trip.restaurantId);
  const shift=service.openShift(trip.restaurantId,null);
  const crew=[...publicCrew(service.snapshot(shift.id)).display.values()];
  const [x,z]=trip.access.path.at(-1);
  const ordinary=city.ordinary.filter(lot=>Math.hypot(lot.centerX-x,lot.centerZ-z)<450);
  writeFileSync(resolve(base,"city.json"),JSON.stringify({...city,ordinary,walks:cityRestaurants(db,region),trip,crew,houses:cityHouses,sku,releaseTicks,varied,join,missed,during}));
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const driver=start("driver"),observer=start("observer");
  const deadline=Date.now()+24000;
  while(!clients.every(c=>existsSync(resolve(base,c.role+".ready")))){
    await wait(40);
    assert.ok(Date.now()<deadline&&clients.every(c=>c.child.exitCode===null&&!c.child.signalCode),"Both clients must finish route planning");
  }
  const plan=read("driver.json");
  assert.deepEqual(plan,read("observer.json"));
  const {car,foot,yaw}=plan;
  saveCar(db).run(driver.id,sku,region,city.revision,car.x,car.z,yaw);
  saveReturn(db).run(driver.id,region,city.revision,car.x+1.7*Math.cos(yaw),car.y,car.z-1.7*Math.sin(yaw),yaw);
  saveReturn(db).run(observer.id,region,city.revision,foot.x,foot.y,foot.z,yaw);
  writeFileSync(resolve(base,"start"),"");
  const status=await Promise.all(clients.map(c=>c.exit));
  for(const [code] of status)assert.equal(code,0);
  for(const {log} of clients)assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
  const a=read("driver-result.json"),b=read("observer-result.json");
  assert.deepEqual(a.names,b.names);
  // Some people live farther away. A local worker may cover two services.
  assert.ok(a.names.length>0&&a.names.every(name=>crew.some(npc=>npc.name===name)));
  assert.equal(a.worker,b.worker);
  const difference=(x,y)=>Math.max(...Array.from({length:Math.max(x.length,y.length)},(_,i)=>
    Math.abs((x[i]??x.at(-1))-(y[i]??y.at(-1)))));
  if(during){
    // Only compare history shared by both clients. The ordinary car joined
    // later too, so compare that car from the time both are stationary.
    assert.ok(b.distance.length>30-during&&a.distance.slice(0,during).every(n=>n<.01));
    b.distance.unshift(...Array(during).fill(0));
    b.following.unshift(...Array(during).fill(0));
    a.following.fill(0,0,30);
    b.following.fill(0,0,30);
  }
  const drift=Math.max(difference(a.distance,b.distance),difference(a.following,b.following));
  console.log(`Tokyo, ${a.worker} among ${a.names.length} commutes, ${a.distance.length} / ${b.distance.length} samples, max queue difference ${drift.toFixed(3)} m, arrival delay ${a.delay.toFixed(2)} / ${b.delay.toFixed(2)} s`);
  assert.equal(a.arrival,b.arrival,"The roster scheduled different arrivals");
  if(releaseTicks){
    const latency=releaseTicks*.05;
    const shifted=x=>x.slice(0,30).concat(x.slice(30+releaseTicks));
    const residual=Math.max(difference(a.distance,shifted(b.distance)),difference(a.following,shifted(b.following)));
    console.log(`Observer release ${missed?"missed and refreshed after":"held"} ${releaseTicks} ticks, aligned difference ${residual.toFixed(3)} m, scheduled arrival ${a.arrival}s, actual ${(a.arrival+a.delay).toFixed(2)} / ${(b.arrival+b.delay).toFixed(2)}s`);
    assert.ok(drift<=a.speed*latency+.5&&Math.abs(b.delay-a.delay-latency)<.11&&residual<.5,
      "A late release affected the queue beyond the missing report interval");
  }else assert.ok(drift<.5&&Math.abs(a.delay-b.delay)<.11,"Resuming the queue split the two clients");
}finally{
  for(const c of clients)if(c.child.exitCode===null&&!c.child.signalCode)c.child.kill();
  await Promise.allSettled(clients.map(c=>c.exit));
  for(const c of clients)console.log(c.role,c.log.slice(-1600));
  service.stop();
  if(server.listening){server.close();server.closeAllConnections();}
  db.close();
  await rm(base,{recursive:true,force:true,maxRetries:3});
}

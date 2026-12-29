// Start a shift on the previous Windows build. End it, shut down both sides,
// patch two isolated installs and reopen the SQLite world on development.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,mkdtempSync,writeFileSync} from "node:fs";
import {rm} from "node:fs/promises";
import {resolve} from "node:path";
import {createInterface} from "node:readline";
import {pathToFileURL} from "node:url";
import {buildDeed} from "./deed-fixture.mjs";
import {prepareHostUpgrade} from "./service-update-local.mjs";

const [source,baseline,flag]=process.argv.slice(2);
assert(source&&baseline&&(!flag||flag==="--rendered"),"Provide an unpacked client beside its index, the matching built server and optionally --rendered");
const rendered=!!flag;
const folder=resolve("run/world-pass");
mkdirSync(folder,{recursive:true});
const base=mkdtempSync(resolve(folder,"service-update-"));
console.log(base);
let now=Date.UTC(2027,3,16,16);
Date.now=()=>now;
const database=resolve(base,"world.sqlite");
const regionId="us-mid-atlantic",vehicle="boardwalk-surf-wagon-00";

async function world(path){
  const api={};
  for(const mod of ["auth","content","database","http-server","live-service","realtime","training","starting-car","layout-service",
    "city-world","city-presence","city-presence-store","housing","menu","protein-stock","sanitation","shift-prep"]){
    Object.assign(api,await import(pathToFileURL(resolve(path,"dist/server",mod+".js"))));
  }
  const reg=api.loadContent(resolve(path,"packages/game-data"));
  const db=api.createDatabase(database,reg);
  api.ensureCityPresence(db);
  const live=api.LiveService.career(db,reg);
  const server=api.createHttpServer(db,reg,live),channel=api.attachRealtime(server,db,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  return {...api,db,reg,server,live,async close(){
    await channel.close();
    await new Promise(done=>server.close(done));
    live.stop();
    db.close();
  }};
}

function create(w){
  const {reg,db}=w;
  const {account,sessionToken}=w.signup(db,reg,{username:"TableLead",displayName:"TableLead",email:"host@example.invalid",password:randomUUID()});
  const me=account.characterId;
  w.train(db,reg,me,{starter:true,points:1,skills:[reg.roleById.get("manager").skills[4].id],
    strengths:["intellect","charisma","stamina","dexterity","luck"]});
  const house=w.foundRestaurant(db,reg,account,{regionId,name:"Busy Corner",finance:true}).id;
  w.setMenu(db,house,me,{mains:["house"],drinks:["soda"],bulk:false,pricing:"standard"});
  w.orderProteins(db,house,me,{requestId:randomUUID(),firstOrder:true,items:[{protein:"patty",portions:25}]});
  w.buyStartingCar(db,reg,me,{bike:true});
  db.prepare("UPDATE characters SET cash_cents=200000000,home_region_id=? WHERE id=?").run(regionId,me);
  db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?,?,1)").run(me,vehicle);
  const {sessionId}=w.authenticateSession(db,sessionToken);
  const city=w.getCity(regionId),plot=city.lots.find(p=>p.model==="plot");
  const presence=(body,time)=>w.cityPresence(db,me,sessionId,{regionId,revision:city.revision,...body},time);
  presence({action:"start"},now-1700000);
  presence({action:"presence",mode:"foot",x:plot.sign[0],z:plot.sign[1],y:plot.padCm*.01,yaw:0},now);
  const quote=w.housing(db,me,regionId,undefined,undefined,"single",plot.lot);
  const buy=w.housingCheckout(db,me,sessionId,{action:"buy",parcel:quote.streetParcel,version:quote.version,
    regionId,area:plot.area,move:true,listingId:plot.model,expectedCents:-quote.listings[0].priceCents},now);
  const layout=buildDeed(buy.home.layout);
  now+=120000;
  presence({action:"presence",mode:"foot",x:plot.x+1,z:plot.z+plot.depth-2,y:plot.padCm*.01,yaw:0},now);
  w.housingCheckout(db,me,sessionId,{action:"save",layout,version:buy.version,regionId},now);
  w.leaveCity(db,me);
  return {house,me,sessionToken,site:buy.home.siteId,plotId:plot.id};
}

function open(w,player,stage){
  const {db,live,reg,server}=w;
  const {house,sessionToken,me,site,plotId}=player;
  const {account}=w.authenticateSession(db,sessionToken);
  assert.equal(account.characterId,me);
  const project=w.getCity(regionId),trip=w.cityRestaurant(db,regionId);
  trip.room=w.streetDiningRoom(db,reg,trip.restaurantId);
  const saved=w.cityResidences(db,regionId,me,now);
  const {home}=w.housing(db,me);
  assert.equal(home.siteId,site);
  assert.deepEqual(home.layout.garage,{x:0,y:14});
  writeFileSync(resolve(base,"garage.json"),JSON.stringify({project,trip,houses:w.cityHouses,saved,plot:project.lots.find(p=>p.id===plotId)}));
  const shift=live.openShift(house,account,1,1);
  const {id}=shift;
  live.join(account,id,{kind:"employee",roleId:"host-busser"});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  now+=w.PREP_MS;
  live.heartbeat(account,id);
  live.advancePrep(now);
  if(stage==="package"){
    w.useBasin(db,house,live.offerWipe(id));
    w.useRestroom(db,house,live.offerWipe(id),16);
    player.left=live.snapshot(id).sanitation.restroom;
    assert.deepEqual([player.left.paper,player.left.towels,player.left.soap],[8,7,7]);
    assert(player.left.cleanliness<100);
    player.first=id;
  }else assert.notEqual(id,player.first);
  const left=live.snapshot(id).sanitation.restroom;
  assert.deepEqual(left,player.left);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,2,.1,stage==="package"?"04f192c8-8b99-4935-bb9e-b97f44fb8c71":"04f192c8-8b99-4935-bb9e-b97f44fb8c72");
  assert(party);
  db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'").run(now,party);
  live.advanceParty(party,"host-busser-arrival-dialogue");
  const {layout}=live.view(live.snapshot(id),me);
  const host=layout.objects.find(o=>o.definitionId==="host-stand").id;
  const position=db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=? AND service_shift_id=?");
  function place(spot){
    position.run(spot.x,spot.y,me,id);
    live.heartbeat(account,id);
    live.emitSnapshot(id);
  }
  const furniture=[...reg.furnitureById.values()].map(({id,width,height})=>({id,width,height}));
  writeFileSync(resolve(base,"shift.json"),JSON.stringify({furniture,left,id,party,me,vehicle}));
  return {account,id,sessionToken,server,live,layout,place,host,closesAt:shift.closesAt};
}

async function check(stage,client,shift){
  const {size,env}=client;
  const {account,id,sessionToken,server,live,layout,place,host}=shift;
  const {exe,project}=client.install(stage);
  const label=stage+"-"+size;
  live.join(account,id,{kind:"employee",roleId:"host-busser"});
  place(layout.interactionPoints[host][0]);
  const child=spawn(exe,[...(rendered?["--position","-25000,-25000","--disable-vsync","--rendering-driver","vulkan",
    "--rendering-method","forward_plus"]:["--headless"]),"--resolution",size,"--audio-driver","Dummy","--max-fps","60",
    "--path",project,"--log-file",resolve(base,label+".log"),"--script",resolve("tools/three/check-service-update.gd")],
    {cwd:base,env:{...env,RRO_HUD_UPDATE:base,RRO_HUD_LABEL:label,RRO_TEST_TOKEN:sessionToken,
      RRO_TEST_URL:"http://127.0.0.1:"+server.address().port},windowsHide:true,timeout:75000});
  let passed=false,failed=false;
  const faces={};
  for(const stream of [child.stdout,child.stderr])createInterface({input:stream}).on("line",line=>{
    const face=/^Hovered (crew|guest) (.+)$/.exec(line);
    if(face)faces[face[1]]=face[2];
    if(line==="CHECK SINK")place(layout.restroom.sinks?.[0]??layout.restroom.sink);
    if(line==="HOST PASS")passed=true;
    if(/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i.test(line))failed=true;
    console.log(label,line);
    if(/SCRIPT ERROR|Assertion failed/.test(line))child.kill();
  });
  const [exit]=await once(child,"close");
  assert.equal(exit,0);
  assert(passed&&!failed);
  assert(faces.crew&&faces.guest,"Both kinds of names must be visible");
  return faces;
}
try{
  const clients=prepareHostUpgrade(source,base);
  let player;
  for(const stage of ["package","updated"]){
    const w=await world(stage==="package"?baseline:".");
    try{
      if(!player)player=create(w);
      const shift=open(w,player,stage);
      const start=performance.now();
      Date.now=()=>now+Math.floor(performance.now()-start);
      const faces=[];
      for(const client of clients)faces.push(await check(stage,client,shift));
      // The same party must present the same identity after reconnecting.
      // A different worker can be the first to walk into view.
      assert.equal(faces[0].guest,faces[1].guest);
      Date.now=()=>now;
      // Closing the realtime socket already signed the host out.
      now=shift.closesAt;
      w.live.endStore(shift.id,now);
      assert.equal(w.live.snapshot(shift.id).shift.state,"closed");
    }finally{await w.close();}
  }
}finally{
  assert(base.startsWith(resolve(folder,"service-update-")));
  for(const name of ["800x450","3840x2160","candidate.zip","candidate.index.gz","packages.json","shift.json","garage.json",
    "world.sqlite","world.sqlite-wal","world.sqlite-shm"]){
    await rm(resolve(base,name),{recursive:true,force:true,maxRetries:10,retryDelay:500});
  }
}

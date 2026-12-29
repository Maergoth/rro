// Two independent clients of the same staged project. Only the profiles,
// ephemeral local server and test accounts belong to this run.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {existsSync,mkdirSync,mkdtempSync,writeFileSync} from "node:fs";
import {setTimeout as delay} from "node:timers/promises";
import {resolve} from "node:path";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {authenticateSession,signup} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {startingDevice} from "../../dist/server/personal-devices.js";
import {getCity} from "../../dist/server/city-world.js";
import {cityPlayer,cityPresence,leaveCity} from "../../dist/server/city-presence.js";
import {ensureCityPresence,saveReturn,resumeCity} from "../../dist/server/city-presence-store.js";
import {cityWakePoint} from "../../dist/server/city-home-frame.js";
import {housing,housingCheckout,retrofitStockHomes} from "../../dist/server/housing.js";
import {homeVisit,visitDirectory,currentPresence} from "../../dist/server/home-visits.js";

const content=loadContent();
const root=resolve("run/world-pass/home-pair");
mkdirSync(root,{recursive:true});
const cases={"us-gulf-coast":"151 Danneel Street","jp-kanto":"17 Shiro Way"};
const fixtures=process.argv.find(arg=>arg==="--fixtures"||arg.startsWith("--fixtures="));
// Stay offline through presence expiry, then reconnect while the other
// player holds the fixture. Keep the existing quick-reconnect check too.
const offline=process.argv.find(arg=>arg.startsWith("--offline="));
const dropped=offline?.slice("--offline=".length)??"";
if(offline)assert(fixtures&&["guest","host"].includes(dropped),"Use --fixtures --offline=guest or --fixtures --offline=host");
const regions=process.argv.slice(2).filter(r=>r!==fixtures&&r!==offline);
for(const region of regions.length?regions:Object.keys(cases)){
  assert(Object.hasOwn(cases,region));
  const checks=region==="jp-kanto"?["shower","studio"]:["breakfast","lounge","laundry","bath"];
  const soak=region==="jp-kanto"?"shower":"bath";
  const only=fixtures?.split("=")[1]||(offline?soak:"");
  if(offline)assert.equal(only,soak);
  if(only)assert(checks.includes(only));
  for(const check of only?[only]:fixtures?checks:["doors"])await exercise(region,cases[region],check);
}

// Exercise the upgraded version of the formerly shipped studio over HTTP.
function checkRetrofit(db,id){
  const read=db.prepare("SELECT version,layout_json,storage_json FROM player_housing WHERE character_id=?");
  const current=read.get(id),old=JSON.parse(current.layout_json);
  assert.equal(old.objects.pop().definitionId,"counter");
  db.prepare("UPDATE player_housing SET layout_json=? WHERE character_id=?").run(JSON.stringify(old),id);
  db.prepare("DELETE FROM application_meta WHERE key='fitted_kitchens_v2'").run();
  retrofitStockHomes(db);
  assert.equal(read.get(id).layout_json,current.layout_json);
}

async function exercise(regionId,address,check){
  const shared=mkdtempSync(resolve(root,regionId+"-"));
  const disconnectRole=dropped||(["breakfast","studio"].includes(check)?"host":"guest");
  const db=createDatabase(":memory:",content),city=getCity(regionId);
  ensureCityPresence(db);
  const lot=city.ordinary.find(l=>l.address===address);
  assert(lot&&lot.facing===1&&!lot.lateral);
  const live=LiveService.career(db,content),server=createHttpServer(db,content,live);
  const sockets=attachRealtime(server,db,live),running=new Set();
  function player(username){
    const {account,sessionToken}=signup(db,content,{username,password:"HouseTesting123!",email:username+"@test.invalid",displayName:username});
    const id=account.characterId,{sessionId}=authenticateSession(db,sessionToken);
    train(db,content,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,content,id,{bike:true});
    startingDevice(db,id);
    db.prepare("INSERT INTO career_paths VALUES(?,'solo')").run(id);
    db.prepare("UPDATE characters SET home_region_id=?,cash_cents=200000000 WHERE id=?").run(regionId,id);
    db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?, 'boardwalk-surf-wagon-00',1)").run(id);
    return {id,sessionId,sessionToken};
  }
  try{
    const host=player("Taylor"),guest=player("Drew"),now=Date.now();
    const floor=lot.tower?1:0;
    const post=(request,at)=>cityPresence(db,host.id,host.sessionId,{regionId,revision:city.revision,...request},at);
    post({action:"start"},now-1700000);
    post({action:"presence",mode:"foot",x:lot.sign[0],z:lot.sign[1],y:lot.padCm*.01,yaw:0},now);
    const quote=housing(db,host.id,regionId,undefined,undefined,"single",lot.lot);
    const offer=quote.listings.find(x=>x.id===lot.model);
    const {home,version}=housingCheckout(db,host.id,host.sessionId,{action:"buy",parcel:quote.streetParcel,version:quote.version,
      regionId,area:lot.area,move:true,listingId:offer.id,apartmentFloor:floor||undefined,expectedCents:-offer.priceCents},now);
    if(check==="studio")checkRetrofit(db,host.id);
    if(check==="bath"){
      const layout=structuredClone(home.layout);
      layout.objects=layout.objects.filter(item=>item.definitionId!=="shower");
      layout.objects.push({id:"new-bath",definitionId:"brook-bath",x:8,y:0,rotation:0});
      housingCheckout(db,host.id,host.sessionId,{action:"save",regionId,version,layout,expectedCents:-17500},now);
    }
    leaveCity(db,host.id);
    const code=visitDirectory(db,guest.id).code;
    const access=access=>homeVisit(db,host.id,host.sessionId,{action:"grant",code,access});
    access("key");
    const plan=home.layout;
    for(const who of [guest,host]){
      const offset=who===host?-1.5:1.4;
      const start={doors:{x:plan.width*.5+.5,y:plan.height+offset},shower:{x:8.55,y:3.35},bath:{x:9.5,y:3.5},
        studio:{x:6.5,y:5.5},breakfast:{x:14.5,y:3.5},lounge:{x:14.5,y:13.75},laundry:{x:12.5,y:3.5}}[check];
      const p=cityWakePoint(lot,{...start,yaw:0,floor:check==="laundry"?1:0},floor,
        JSON.stringify([plan.width,plan.height,!!plan.buildSite,plan.upperFloors?.length??0]),"{}");
      saveReturn(db).run(who.id,regionId,city.revision,p.x,p.y,p.z,p.yaw);
      resumeCity(db).run(who.id,regionId);
    }
    server.listen(0,"127.0.0.1");
    await once(server,"listening");
    async function launch(who,again=false){
      const role=who===host?"host":"guest",profile=resolve(shared,role);
      mkdirSync(profile,{recursive:true});
      const env=Object.fromEntries(Object.entries(process.env).filter(([key])=>!key.startsWith("RRO_TEST_")));
      Object.assign(env,{APPDATA:profile,LOCALAPPDATA:profile,XDG_DATA_HOME:profile,XDG_CACHE_HOME:profile,
        USERPROFILE:profile,HOME:profile,TEMP:profile,TMP:profile,PAIR_OFFLINE:dropped,
        RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,RRO_TEST_TOKEN:who.sessionToken,
        PAIR_CHECK:check,PAIR_ROLE:role,PAIR_DIR:shared,PAIR_HOST:host.id,PAIR_GUEST:guest.id,PAIR_LOT:lot.id,PAIR_ADDRESS:address,PAIR_RETURN:again?"1":""});
      const child=spawn(process.env.GODOT??"godot",["--headless","--max-fps","60","--audio-driver","Dummy",
        "--path",resolve("apps/client-godot"),"--script",resolve(fixtures?"tools/three/check-home-fixtures-pair.gd":"tools/three/check-home-pair.gd")],{env,windowsHide:true,timeout:84000});
      running.add(child);
      let log="",cut=false,edited=false,editFailed;
      for(const stream of [child.stdout,child.stderr])stream.on("data",chunk=>{
        log+=chunk;
        process.stdout.write(chunk);
        if(log.includes("SCRIPT ERROR:"))child.kill();
        if(!edited&&log.includes("HOME_EDIT_NOW")){
          edited=true;
          try{
            const layout=structuredClone(plan);
            const i=layout.objects.findIndex(p=>p.definitionId===(lot.tower?"rug":"plants"));
            assert(i>=0);
            layout.objects.splice(i,1);
            housingCheckout(db,host.id,host.sessionId,{action:"save",regionId,version,layout},Date.now());
          }catch(error){editFailed=error;child.kill();}
        }
        if(!cut&&log.includes("HOME_DROP_NOW")){
          cut=true;
          child.kill();
        }
      });
      const [status]=await once(child,"close");
      running.delete(child);
      if(editFailed)throw editFailed;
      assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
      if(role===disconnectRole&&!again){
        assert(cut);
        assert.equal(currentPresence(db,guest.id),host.id);
        if(offline){
          const occupant=cityPlayer(db,who.id)?.homePose;
          assert.equal(occupant?.kind,check);
          writeFileSync(resolve(shared,"offline"),"");
          const deadline=performance.now()+28000;
          while(!existsSync(resolve(shared,"reclaimed"))){
            assert(running.size&&performance.now()<deadline,"Observer could not reclaim the fixture");
            await delay(50);
          }
          assert(!cityPlayer(db,who.id),"Disconnected bather is still active");
          const held=cityPlayer(db,who===guest?host.id:guest.id)?.homePose;
          assert.equal(held?.objectId,occupant.objectId);
          assert.equal(held.kind,check);
        }
        if(lot.tower&&!fixtures)access("none");
        return launch(who,true);
      }
      assert.equal(status,0);
      assert(log.includes(role+" complete"));
    }
    await Promise.all([launch(host),launch(guest)]);
    console.log("Paired home check passed",address,check,dropped&&dropped+" offline");
  }finally{
    await Promise.all([...running].map(async child=>{const closed=once(child,"close");child.kill();await closed;}));
    await sockets.close();
    server.close();
    live.stop();
    db.close();
  }
}

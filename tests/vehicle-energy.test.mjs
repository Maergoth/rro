import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {signup} from "../dist/server/auth.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {commute} from "../dist/server/commute.js";
import {ensureResidence} from "../dist/server/housing.js";
import {homeVisit} from "../dist/server/home-visits.js";
import {location,fuelSites} from "../dist/server/district-lots.js";
import {energyShop} from "../dist/server/energy-shop.js";
import {streetPresence,leaveStreet} from "../dist/server/street-presence.js";

const reg=loadContent(),regionId="us-mid-atlantic";
const gas="boardwalk-surf-wagon-00",ev="comet-electric-fastback-11";
function fixture(t,sku=gas,disk=false){
  const dir=disk&&mkdtempSync(join(tmpdir(),"rro-energy-"));
  const file=dir?join(dir,"world.sqlite"):":memory:";
  let db=createDatabase(file,reg);
  t.after(()=>{if(db.isOpen)db.close();if(dir)rmSync(dir,{recursive:true,force:true});});
  const {account,sessionToken}=signup(db,reg,{username:"nighttrip",password:"Roadside2026!",email:"shop@test.invalid",displayName:"Quinn"});
  const id=account.characterId,session=db.prepare("SELECT id FROM sessions WHERE character_id=?").get(id).id;
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("UPDATE characters SET home_region_id=?,cash_cents=6000000 WHERE id=?").run(regionId,id);
  if(sku!=="bike")db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected) VALUES(?,?,1)").run(id,sku);
  const station=fuelSites(db,regionId)[0];
  const {x,z}=station;
  const act=(action,extra={})=>energyShop(db,id,session,{action,sku,regionId,stationId:station.id,x,z,revision:0,meters:0,...extra});
  const view=()=>act("view").energy;
  const report=(mode,at={})=>streetPresence(db,id,{regionId,mode,vehicle:sku,outside:true,stopped:true,x,z,...at},Date.now(),session);
  const travel=(extra={})=>commute(db,id,{action:"start",regionId,...extra});
  return {db,id,account,session,sessionToken,act,view,report,travel,station,
    reopen(){db.close();db=createDatabase(file,reg);return db;}};
}

test("authenticated fuel readings accumulate per car, survive restart and reject stale or remote purchases",async t=>{
  const {db,id,sessionToken,report,station,travel,reopen,view}=fixture(t,gas,true);
  const first=travel();
  assert.equal(first.vehicle,first.energy.sku);
  assert.equal(first.energy.percent,100);
  assert.equal(first.energy.rangeMeters,24000);
  const live=new LiveService(db,reg,1,1),server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const request=async(body,expected=200,token=sessionToken)=>{
    const res=await fetch("http://127.0.0.1:"+server.address().port+"/v1/character/energy",{
      headers:{authorization:"Bearer "+token,"content-type":"application/json"},
      ...(body?{method:"POST",body:JSON.stringify(body)}:{})});
    const data=await res.json();
    assert.equal(res.status,expected,JSON.stringify(data));
    return data;
  };
  try{
    await request(null,401,"bad-token");
    const {energy}=await request();
    const reading={sku:gas,meters:6000,revision:0,action:"consume"};
    await request({...reading,sku:ev},409);
    await request({...reading,meters:-1},400);
    await request({...reading,meters:1.5},400);
    await request({...reading,meters:24001},400);
    assert.equal((await request(reading)).energy.percent,75);
    assert.equal((await request({...reading,meters:120})).energy.meters,6000);
    const fill={...reading,action:"fill",regionId,stationId:station.id,x:station.x,z:station.z,priceCents:1140};
    await request(fill,409);
    report("foot");
    await request(fill,409);
    report("car",{stopped:false});
    await request(fill,409);
    report("car",{x:station.x+14});
    await request(fill,409);
    report("car");
    await request({...fill,stationId:"fuel-fake"},409);
    await request({...fill,priceCents:1},409);
    await request({...fill,action:"charge"},409);
    const tank=await request(fill);
    assert.equal(tank.paidCents,1140);
    assert.equal(tank.energy.cashCents,energy.cashCents-1140);
    assert.equal(tank.energy.revision,1);
    assert.equal(tank.energy.meters,0);
    await request(fill,409);
    await request(reading,409);
    const slot={action:"park",vehicle:gas,kind:"street",x:10,z:2.8,yaw:0};
    const parked=travel({...slot,revision:1,meters:348});
    assert.equal(parked.energy.meters,348);
    assert.equal(travel({...slot,revision:0,meters:6000}).energy.meters,348);
  }finally{server.close();live.stop();}
  const restored=reopen();
  assert.equal(travel().energy.meters,348);
  assert.equal(view().revision,1);
  restored.prepare("UPDATE personal_vehicles SET selected=0 WHERE character_id=?").run(id);
  restored.prepare("INSERT INTO personal_vehicles(character_id,sku,selected) VALUES(?,?,1)").run(id,ev);
  assert.equal(view().meters,0);
  assert.equal(view().kind,"electric");
  restored.prepare("DELETE FROM personal_vehicles WHERE character_id=? AND sku=?").run(id,gas);
  assert.equal(restored.prepare("SELECT count(*) AS n FROM vehicle_energy WHERE character_id=?").get(id).n,0);
});

test("charging at home checks the EV, owner location and car position indoors and outdoors",t=>{
  const {db,id,act,view,report,travel,session}=fixture(t,ev);
  ensureResidence(db,id,Date.now());
  const home=location(db.prepare("SELECT lot FROM residential_sites WHERE character_id=?").get(id).lot);
  const route=travel();
  assert.equal(route.energy.kind,"electric");
  assert.equal(route.energy.capacity,60);
  const quarter={meters:4500};
  report("car");
  assert.equal(act("fill",quarter).paidCents,525);
  const half={meters:9000,revision:1};
  act("consume",half);
  assert.throws(()=>act("charge",half),{status:409});
  report("car",{x:home.x,z:home.z,stopped:false});
  assert.equal(view().canCharge,false);
  report("car",{x:home.x,z:home.z});
  assert.equal(view().canCharge,true);
  assert.equal(act("charge",half).paidCents,480);
  const spent={meters:1800,revision:2};
  const slot={action:"park",vehicle:ev,kind:"street",x:home.x,z:home.z+home.facing*7.2,yaw:0};
  travel({...slot,...spent});
  report("foot");
  assert.equal(view().canCharge,false);
  report("foot",{x:home.x,z:home.z});
  assert.equal(view().canCharge,true);
  leaveStreet(db,id);
  homeVisit(db,id,session,{action:"enter",ownerId:id});
  assert.equal(view().canCharge,true);
  assert.throws(()=>act("tow",spent),{status:409});
  assert.equal(act("charge",spent).paidCents,96);
  assert.equal(view().percent,100);
});

test("emergency energy adds 15 percent and an on-foot tow preserves damage, fuel and location",t=>{
  const {db,id,act,report,travel,view}=fixture(t);
  ensureResidence(db,id,Date.now());
  travel();
  const home=location(db.prepare("SELECT lot FROM residential_sites WHERE character_id=?").get(id).lot);
  db.prepare("INSERT INTO vehicle_contracts(character_id,sku,price,damage) VALUES(?,?,20000,17)").run(id,gas);
  assert.throws(()=>act("rescue"),{status:409});
  const empty={meters:24000};
  act("consume",empty);
  db.prepare("UPDATE characters SET cash_cents=5000 WHERE id=?").run(id);
  const rescue=act("rescue",empty);
  assert.equal(rescue.energy.towDestination,"home");
  assert.equal(rescue.energy.percent,15);
  assert.equal(rescue.energy.cashCents,3800);
  const reading={revision:1,meters:rescue.energy.meters};
  report("car");
  assert.throws(()=>act("tow",reading),{status:409});
  leaveStreet(db,id);
  assert.throws(()=>act("tow",reading),{status:409});
  report("foot");
  leaveStreet(db,id);
  const back=()=>db.prepare("SELECT * FROM district_returns WHERE character_id=?").get(id);
  const before=back();
  const tow=act("tow",reading);
  assert.deepEqual(back(),before);
  assert.equal(tow.energy.cashCents,3050);
  assert.equal(tow.energy.percent,15);
  assert.equal(tow.regionId,regionId);
  assert.ok(Math.hypot(home.x-tow.parking.x,home.z-tow.parking.z)<10);
  assert.deepEqual(travel().parking,tow.parking);
  assert.equal(travel().damage,17);
  assert.throws(()=>act("tow",reading),{status:409});
});

test("a stranded driver can recover at zero cash with limited range and cannot repeat a rescue while moving",t=>{
  const {db,id,act,view}=fixture(t);
  for(const [revision,cash] of [0,450].entries()){
    db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(cash,id);
    const reading={meters:24000,revision};
    const quote=act("consume",reading).energy;
    assert.equal(quote.rescueCents,cash);
    assert.equal(quote.rescuePercent,5);
    assert.equal(quote.towDestination,"Motor Row");
    assert.throws(()=>act("rescue",{...reading,priceCents:1200}),{status:409});
    assert.throws(()=>act("rescue",{...reading,rescuePercent:15}),{status:409});
    const {energy,paidCents}=act("rescue",reading);
    assert.equal(energy.percent,5);
    assert.equal(paidCents,cash);
    assert.equal(view().cashCents,0);
    assert.throws(()=>act("rescue",{revision:energy.revision,meters:energy.meters}),{status:409});
  }
});

test("a cyclist's one snack applies once to personal XP on the next employee shift",t=>{
  const {db,id,act,view,report,account}=fixture(t,"bike");
  const live=new LiveService(db,reg,1,1);
  t.after(()=>live.stop());
  assert.equal(view().kind,"none");
  const snack={snackId:"trail-mix"};
  report("bike");
  assert.throws(()=>act("snack",snack),{status:409});
  report("foot");
  assert.throws(()=>act("snack",{snackId:"fake"}),{status:400});
  const cash=view().cashCents;
  const receipt=act("snack",snack);
  assert.equal(receipt.energy.cashCents,cash-350);
  assert.equal(receipt.energy.snack.xp,40);
  assert.throws(()=>act("snack",{snackId:"oat-bar"}),{status:409});
  assert.equal(view().cashCents,cash-350);
  const venue=db.prepare("SELECT id FROM restaurants WHERE region_id=? AND is_npc=1 LIMIT 1").get(regionId);
  db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
    .run(randomUUID(),id,venue.id,regionId,"server",Date.now());
  const shift=live.openShift(venue.id,null,1,4).id;
  const xp=()=>db.prepare("SELECT xp FROM characters WHERE id=?").get(id).xp;
  const before=xp();
  live.join(account,shift,{kind:"employee",roleId:"server"});
  assert.equal(view().snack,null);
  assert.equal(xp(),before);
  for(const amount of [40,0]){
    const key=live.createTask(shift,"server-contextual-greeting",null,null,{});
    const task=live.snapshot(shift).tasks.find(o=>o.id===key);
    const start=xp();
    let result;
    for(const phase of reg.activityById.get(task.activityId).phases){
      const command={id:randomUUID(),type:"task.action",shiftId:shift,payload:{taskId:key,action:phase.actions[0],snackBonus:999}};
      result=live.handleCommand(account,command);
      assert.deepEqual(live.handleCommand(account,command),result);
    }
    assert.ok(result.completed);
    assert.equal(result.snackBonus??0,amount);
    assert.equal(xp()-start,result.personalXp);
  }
});

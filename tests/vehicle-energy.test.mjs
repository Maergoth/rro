import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdtempSync,rmSync,readFileSync} from "node:fs";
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
import {changeHousing,housing,housingParcels} from "../dist/server/housing.js";
import {homeVisit} from "../dist/server/home-visits.js";
import {location,fuelSites} from "../dist/server/district-lots.js";
import {energyShop} from "../dist/server/energy-shop.js";
import {streetPresence,leaveStreet,nearbyStreetPlayers} from "../dist/server/street-presence.js";
import {servicePort,bodySize} from "../dist/server/vehicle-geometry.js";
import {towDueCars} from "../dist/server/street-parking.js";

const reg=loadContent(),regionId="us-mid-atlantic";
const gas="boardwalk-surf-wagon-00",ev="comet-electric-fastback-11";
function fixture(t,sku=gas,disk=false,shared){
  const dir=disk&&mkdtempSync(join(tmpdir(),"rro-energy-"));
  const file=dir?join(dir,"world.sqlite"):":memory:";
  let db=shared??createDatabase(file,reg);
  if(!shared)t.after(()=>{if(db.isOpen)db.close();if(dir)rmSync(dir,{recursive:true,force:true});});
  const username=shared?"daytrip":"nighttrip";
  const {account,sessionToken}=signup(db,reg,{username,password:"Roadside2026!",email:username+"@test.invalid",displayName:shared?"Jules":"Quinn"});
  const id=account.characterId,session=db.prepare("SELECT id FROM sessions WHERE character_id=?").get(id).id;
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("UPDATE characters SET home_region_id=?,cash_cents=6000000 WHERE id=?").run(regionId,id);
  if(sku!=="bike")db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected) VALUES(?,?,1)").run(id,sku);
  const station=fuelSites(db,regionId)[0];
  const {x,z}=station;
  const act=(action,extra={},now=Date.now())=>energyShop(db,id,session,{action,sku,regionId,stationId:station.id,x,z,revision:0,meters:0,...extra},now);
  const view=()=>act("view").energy;
  const report=(mode,at={},now=Date.now())=>streetPresence(db,id,{regionId,mode,vehicle:sku,outside:true,stopped:true,x,z,...at},now,session);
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
    const reading={sku:gas,meters:120,revision:0,action:"consume"};
    await request({...reading,sku:ev},409);
    await request({...reading,meters:-1},400);
    await request({...reading,meters:1.5},400);
    await request({...reading,meters:24001},400);
    assert.equal((await request(reading)).energy.percent,99.5);
    assert.equal((await request({...reading,meters:100})).energy.meters,120);
    const fill={...reading,action:"fill",regionId,stationId:station.id,x:station.x+1.8,z:station.z+1.2,
      lane:1,connector:"gas",addMeters:120,priceCents:23};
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
    await request({...fill,action:"nozzle"},409);
    travel({...reading,action:"park",vehicle:gas,kind:"street",stopped:true,x:station.x+3.7,z:station.z,yaw:0});
    report("foot",{x:fill.x,z:fill.z});
    fill.lease=(await request({...fill,action:"nozzle"})).lease;
    await request(fill,409);
    await request({...fill,action:"pump"});
    await new Promise(resolve=>setTimeout(resolve,110));
    await request({...fill,priceCents:1},409);
    const tank=await request(fill);
    assert.equal(tank.paidCents,23);
    assert.equal(tank.energy.cashCents,energy.cashCents-23);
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

test("physical port geometry follows the fleet, including short compacts and long cruisers",()=>{
  const vehicles=JSON.parse(readFileSync(new URL("../apps/client-godot/runtime3d/data/vehicles.bin",import.meta.url),"utf8"));
  for(const item of vehicles.items.filter(v=>v.bay==="personal")){
    for(const trim of item.variants){
      const {length,width}=bodySize(trim.key);
      assert.ok(Math.abs(length-trim.size[0])<.001&&Math.abs(width-trim.size[1])<.001,trim.key);
    }
  }
});

test("a free forecourt stop keeps its pose without a tow and only a reachable port can take fuel",t=>{
  for(const sku of ["puddlejumper-city-car-00","stardust-finned-cruiser-00",ev]){
    const {db,id,station,report,act,travel}=fixture(t,sku);
    const now=Date.now(),electric=sku===ev;
    const {x,z}=station;
    const read=()=>db.prepare("SELECT x,z,yaw,tow_at,towed_at FROM street_parking WHERE character_id=? AND sku=?").get(id,sku);
    const park=(p)=>travel({action:"park",vehicle:sku,kind:"street",stopped:true,meters:6000,revision:0,...p});
    assert.throws(()=>park({x,z,yaw:0}),{status:409});
    for(const lane of [-1,1]){
      for(const yaw of [0,Math.PI,Math.PI*.5,-Math.PI*.5,.63]){
        const p={x:x+3.7*lane,z,yaw};
        assert.equal(park(p).towAt,undefined);
        towDueCars(db,now+601000);
        assert.deepEqual({...read()},{...p,tow_at:null,towed_at:null});
        const {px,pz,side}=servicePort(p,sku,station,lane,electric);
        const visit={meters:6000,lane,connector:electric?"electric":"gas",x:px+side*.98,z:pz};
        report("foot",visit,now);
        const first=act("nozzle",visit,now).lease;
        const fresh=act("nozzle",visit,now+1).lease;
        assert.notEqual(first,fresh);
        act("return-handle",{lease:first},now+2);
        act("return-handle",{lease:fresh},now+3);
        act("return-handle",{lease:fresh},now+4);
        assert.throws(()=>act("pump",visit,now+5),/Pick up the handle/);
      }
      // Move along a clear aisle to just either side of the 3D hose limit.
      // Face away from the market so the port reaches the limit before
      // the front bumper reaches the shop wall on a long-wheelbase car.
      const p={x:x+lane*3.7,z,yaw:0};
      let low=0,high=8;
      for(let i=0;i<25;i++){
        const mid=(low+high)/2;
        if(servicePort({...p,z:z+mid},sku,station,lane,electric).reach<=5.45)low=mid;
        else high=mid;
      }
      for(const offset of [low-.01,high+.01]){
        p.z=z+offset;
        assert.equal(park(p).towAt,undefined);
        const {px,pz,side}=servicePort(p,sku,station,lane,electric);
        const visit={meters:6000,lane,connector:electric?"electric":"gas",x:px+side*.98,z:pz};
        report("foot",visit,now);
        if(offset<low)assert.ok(act("nozzle",visit,now).lease);
        else assert.throws(()=>act("nozzle",visit,now),/Hose out of reach/);
      }
    }
  }
});

test("two drivers see the parked vehicle and share one handle safely across interruptions",t=>{
  for(const [sku,second] of [["stardust-finned-cruiser-00","puddlejumper-city-car-00"],[ev,ev]]){
    const first=fixture(t,sku),{db,station}=first,other=fixture(t,second,false,db),now=Date.now();
    const electric=sku===ev,lane=1,forecourt=station.id;
    const setup=(player,vehicle,offset)=>{
      const yaw=offset>0?Math.PI:0;
      const p={x:station.x+3.7,z:station.z+offset,yaw};
      player.travel({action:"park",vehicle,kind:"street",stopped:true,meters:6000,revision:0,...p});
      const {px,pz,side,dx,fx,fz}=servicePort(p,vehicle,station,lane,electric);
      const pickup={lane,connector:electric?"electric":"gas",meters:6000,forecourt,x:px+side*.95,z:pz};
      const port={...pickup,x:fx+dx*Math.cos(yaw)*.8,z:fz-dx*Math.sin(yaw)*.8};
      player.report("foot",pickup,now);
      return {pickup,port,p};
    };
    const a=setup(first,sku,-2.8),b=setup(other,second,2.8);
    const observe=(player,time=now)=>nearbyStreetPlayers(db,player.id,regionId,station.x,station.z,[],time)[0]?.forecourt;
    const cash=first.view().cashCents;
    assert.deepEqual(observe(other),{...a.p,vehicle:sku,paintSeed:0,damage:0});
    assert.equal(observe(first).vehicle,second);
    const old=first.act("nozzle",a.pickup,now).lease;
    assert.equal(observe(other).handle.connected,false);
    assert.throws(()=>other.act("nozzle",b.pickup,now),/Another driver/);
    first.act("return-handle",{lease:old},now);
    assert.equal(observe(other).handle,undefined);
    const lease=first.act("nozzle",a.pickup,now).lease;
    first.report("foot",{...a.port,connected:true,trigger:true},now);
    assert.throws(()=>first.act("pump",a.port,now),/Pick up/);
    assert.throws(()=>first.act("pump",{...a.port,lease:old},now),/Pick up/);
    first.act("pump",{...a.port,lease},now);
    assert.deepEqual(observe(other).handle,{station:forecourt,lane,electric,connected:true,pumping:true});
    const fill={...a.port,lease,addMeters:electric?750:1200,priceCents:electric?88:228};
    const paid=first.act("fill",fill,now+1000);
    assert.equal(observe(other,now+1000).handle.pumping,false);
    assert.throws(()=>first.act("fill",fill,now+1001),/Fuel reading changed/);
    assert.equal(first.view().cashCents,cash-fill.priceCents);
    assert.equal(first.view().meters,6000-fill.addMeters);
    assert.equal(paid.energy.revision,1);
    // Disconnect with the hose attached, then let the waiting driver pick it up.
    leaveStreet(db,first.id);
    assert.equal(observe(other,now+1002),undefined);
    const newLease=other.act("nozzle",b.pickup,now+1002).lease;
    first.report("foot",{...a.port,connected:true},now+1003);
    assert.equal(observe(other,now+1003).handle,undefined);
    assert.equal(observe(first,now+1003).handle.connected,false);
    assert.throws(()=>first.act("pump",{...a.port,lease,revision:1,meters:paid.energy.meters},now+1003),/Pick up/);
    other.act("return-handle",{lease:newLease},now+1004);
    other.report("car",b.p,now+1005);
    assert.equal(observe(first,now+1005),undefined);
    assert.equal(nearbyStreetPlayers(db,other.id,regionId,0,0,[],now+1005).length,0);
  }
});

test("a pump matches the lane, fuel type and parked car and charges only metered holds",t=>{
  const {db,id,station,report,act,travel,view}=fixture(t);
  const start=Date.now(),{x,z}=station;
  const visit={meters:6000,lane:-1,connector:"gas",x:x-1.9,z:z-.4};
  const refill={...visit,addMeters:1200,priceCents:228};
  const cash=view().cashCents;
  report("foot",visit,start);
  assert.throws(()=>act("nozzle",visit,start),{status:409});
  const park={action:"park",vehicle:gas,kind:"street",stopped:true,x:x-3.7,z,yaw:Math.PI,meters:6000,revision:0};
  travel(park);
  report("foot",visit,start);
  assert.throws(()=>act("nozzle",{...visit,lane:1},start),{status:409});
  assert.throws(()=>act("nozzle",{...visit,connector:"electric"},start),{status:409});
  assert.throws(()=>act("pump",visit,start),{status:409});
  const quote=act("nozzle",visit,start);
  assert.equal(quote.energy.fillCents,1140);
  visit.lease=refill.lease=quote.lease;
  report("foot",{x:x-5.8,z},start);
  assert.throws(()=>act("pump",{...visit,x:x-5.8},start),{status:409});
  report("foot",visit,start);
  act("pump",visit,start);
  assert.throws(()=>act("fill",refill,start+998),{status:409});
  assert.throws(()=>act("fill",{...refill,addMeters:-1},start+1000),{status:409});
  assert.throws(()=>act("fill",{...refill,addMeters:0.3},start+1000),{status:409});
  assert.throws(()=>act("fill",{...refill,priceCents:1},start+1000),{status:409});
  assert.equal(view().cashCents,cash);
  const result=act("fill",refill,start+1000);
  assert.equal(result.energy.meters,4800);
  assert.equal(result.energy.cashCents,cash-228);
  assert.throws(()=>act("fill",refill,start+1100),{status:409});
  const next={...refill,revision:1,meters:4800};
  assert.throws(()=>act("fill",next,start+2000),{status:409});
  act("pump",next,start+2000);
  db.prepare("UPDATE characters SET cash_cents=100 WHERE id=?").run(id);
  assert.throws(()=>act("fill",next,start+3000),{status:409});
  assert.equal(view().meters,4800);
  assert.equal(view().cashCents,100);
  assert.equal(act("fill",{...next,addMeters:500,priceCents:95},start+3000).energy.meters,4300);
  report("foot",visit,start+130000);
  assert.throws(()=>act("pump",{...next,revision:2,meters:4300},start+130000),{status:409});
  // A crosswise stop still accepts the line if the port is close enough.
  travel({...park,yaw:Math.PI/2,revision:2,meters:4300});
  const turned={...next,revision:2,meters:4300,x:x-2.4,z:z-1.6};
  turned.lease=act("nozzle",{...turned,x:visit.x,z:visit.z},start+130000).lease;
  report("foot",turned,start+130100);
  act("pump",turned,start+130100);
  assert.equal(act("fill",{...turned,addMeters:25,priceCents:5},start+130200).energy.meters,4275);
});

test("EV charging reaches a rear garage on an expanded plot but excludes the neighbouring corner",t=>{
  const {db,id,report,view,act,travel}=fixture(t,ev);
  const shape="deep",area="country";
  db.prepare("UPDATE characters SET cash_cents=90000000 WHERE id=?").run(id);
  const page=housingParcels(db,regionId,area,shape);
  const lot=page.vacant[0],offer=page.listings.find(row=>row.id==="plot");
  const buy={action:"buy",listingId:"plot",parcel:{lot,shape},area,regionId,version:housing(db,id).version,expectedCents:-offer.priceCents};
  const state=changeHousing(db,id,buy);
  const layout=state.home.layout;
  const fit=Math.min(1,28/layout.width,54/layout.height);
  const span=Math.ceil(8/fit),length=Math.ceil(14/fit);
  layout.garage={x:Math.floor((layout.width-span)/2),y:length};
  for(const tile of layout.cells)if(tile.x>=layout.garage.x&&tile.x<layout.garage.x+span&&tile.y<length){
    tile.surfaceId="white-hex";
    delete tile.unfinished;
  }
  const saved=changeHousing(db,id,{action:"save",regionId,layout,version:state.version,expectedCents:-span*length*state.construction.floors["white-hex"]});
  const site=state.home.siteId;
  const expected={...layout.garage,...(fit<1?{width:span,depth:length}:{})};
  assert.deepEqual(saved.home.layout.garage,expected);
  const {origin,frontages}=travel({originId:site});
  assert.deepEqual(origin.garage,expected);
  assert.deepEqual(frontages[site].garage,expected);
  const {x,z,facing}=location(lot),inward=x%40===10?1:-1;
  const depth=1.5+(.5*layout.height-.25*length)*fit;
  const rear={x:x+inward*3,z:z-facing*depth};
  assert.ok(depth>12);
  report("car",{...rear,x:x+20*inward});
  assert.equal(view().canCharge,false);
  report("car",rear);
  assert.equal(view().canCharge,true);
  travel({action:"park",vehicle:ev,kind:"garage",placeId:site,x:x+inward*5,z,yaw:facing>0?Math.PI:0});
  report("foot",rear);
  assert.equal(view().canCharge,true);
  assert.equal(act("charge",{meters:1800}).paidCents,96);
});

test("charging at home checks the EV, owner location and car position indoors and outdoors",t=>{
  const {db,id,act,view,report,travel,session,station}=fixture(t,ev);
  // This fixture exercises compact street parking. New family homes are
  // on city streets and covered separately in city-services.test.mjs.
  changeHousing(db,id,{version:0,regionId,action:"rent",listingId:"loft"});
  const home=location(db.prepare("SELECT lot FROM residential_sites WHERE character_id=?").get(id).lot);
  const route=travel();
  assert.equal(route.energy.kind,"electric");
  assert.equal(route.energy.capacity,60);
  const quarter={meters:4500,x:station.x+5.75,z:station.z+1,lane:1,connector:"electric"};
  travel({action:"park",vehicle:ev,kind:"street",stopped:true,x:station.x+3.7,z:station.z,yaw:0,meters:4500,revision:0});
  const now=Date.now();
  report("foot",quarter,now);
  quarter.lease=act("nozzle",quarter,now).lease;
  act("pump",quarter,now);
  report("foot",quarter,now+6000);
  assert.equal(act("fill",{...quarter,addMeters:4500,priceCents:525},now+6000).paidCents,525);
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
  changeHousing(db,id,{version:0,regionId,action:"rent",listingId:"loft"});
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

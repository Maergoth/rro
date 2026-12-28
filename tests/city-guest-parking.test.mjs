import assert from "node:assert/strict";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {commitLayoutDraft,foundRestaurant,getLayout} from "../dist/server/layout-service.js";
import {reserve} from "../dist/server/parking.js";
import {cityBusinesses,cityRestaurant,getCity} from "../dist/server/city-world.js";
import {cityGuestParking,cityGuestBodies,privateSpaces} from "../dist/server/city-guest-parking.js";
import {ensureCityPresence,saveCar} from "../dist/server/city-presence-store.js";
import {cityCarGround} from "../dist/server/city-ground.js";
import {overlaps,vehicleAt} from "../dist/server/vehicle-geometry.js";

const reg=loadContent(),regionId="us-mid-atlantic",city=getCity(regionId);
function restaurant(t){
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"guest_test",email:"guest@example.invalid",displayName:"Owner",password:"Park_here123!"});
  const {id}=foundRestaurant(db,reg,account,{regionId,name:"Hillside Cafe",finance:true});
  const visit=()=>cityRestaurant(db,regionId,id);
  const [x,z]=visit().access.path.at(-1);
  const layout=getLayout(db,reg,id);
  const site={floors:[{cells:layout.cells,walls:layout.walls}],stairs:[],outside:[],
    bays:layout.parking.filter(b=>b.space).map(({index,space,front,side})=>({
      index,space,front,side,x:index*8,y:layout.lot.height-17,rotation:0
    }))};
  function save(){
    const {draftVersion}=getLayout(db,reg,id);
    return commitLayoutDraft(db,reg,account,id,{draftVersion,site}).layout;
  }
  const now=Date.now();
  function lunch(){
    db.prepare(`INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at)
      VALUES('lunch',?,'open',?,?)`).run(id,now-5000,now+600000);
    const add=db.prepare(`INSERT INTO parties(id,service_shift_id,party_kind,size,state,service_phase,created_at)
      VALUES(?,'lunch','npc',3,'dining','eating',?)`);
    for(let i=0;i<5;i++)add.run("arriving"+i,now-500+i);
  }
  return {db,id,site,visit,save,lunch,now,owner:account.characterId,
    spaces:()=>privateSpaces(db,visit(),id),seen:()=>cityGuestParking(db,regionId,id,{x,z},now)};
}

function checkBodies(w,cars){
  const bodies=cars.map(p=>vehicleAt(p,p.vehicle));
  const physics=cityGuestBodies(w.db,regionId,w.now);
  assert.equal(physics.length,bodies.length);
  for(const body of bodies){
    assert.ok(physics.some(b=>b.x===body.x&&b.z===body.z&&b.yaw===body.yaw));
    cityCarGround(city,body,true);
    assert.ok(!bodies.some(other=>body!==other&&overlaps(body,other)));
  }
}

test("a saved lot projects marked stalls into the survey and invalidates changed bays even within one tick",t=>{
  const w=restaurant(t);
  assert.equal(w.visit().planRevision,undefined);
  assert.deepEqual(w.spaces(),[]);
  const layout=w.save();
  const original=w.visit().planRevision;
  assert.ok(original);
  w.lunch();
  const first=w.seen();
  assert.equal(first.filter(c=>c.bayIndex!==undefined).length,2);
  const publicCars=first.filter(c=>c.bayIndex===undefined);
  assert.ok(publicCars.length);
  w.site.bays=w.site.bays.map((b,i)=>({...b,x:8,y:layout.height-8-i*8,rotation:i?270:90}));
  w.save();
  const changed=w.visit();
  assert.notEqual(changed.planRevision,original);
  assert.equal(cityBusinesses(w.db,regionId).walks.find(v=>v.restaurantId===w.id).planRevision,changed.planRevision);
  const cars=w.seen();
  for(const c of publicCars)assert.deepEqual(cars.find(p=>p.id===c.id),c);
  const {doorNormal:[nx,nz],path}=changed.access,[x,z]=path.at(-1);
  const near=(a,b)=>assert.ok(Math.abs(a-b)<1e-6,`${a} != ${b}`);
  for(const b of w.site.bays){
    const pose=cars.find(p=>p.bayIndex===b.index);
    assert.ok(pose);
    const dx=pose.x-x,dz=pose.z-z;
    // Project back into lot metres. Each rotated stripe is 8.5 m wide and
    // its car points at its own wheel stop after the clockwise studio turn.
    near(dx*nz-dz*nx,b.x*.5+4.25-layout.width*.25);
    near(dx*nx+dz*nz,b.y*.5+2-layout.height*.5-2);
    near(Math.sin(pose.yaw)*nz-Math.cos(pose.yaw)*nx,b.rotation===90?-1:1);
  }
  checkBodies(w,cars);
  w.site.bays=[];
  w.save();
  const cleared=w.seen();
  assert.equal(cleared.length,cars.length);
  assert.ok(cleared.every(c=>c.bayIndex===undefined));
  checkBodies(w,cleared);
});

test("player parking and fleet reservations block private bays without moving unaffected diners",t=>{
  const w=restaurant(t);
  w.save();
  const [one,two]=w.spaces();
  const sku="puddlejumper-city-car-00";
  ensureCityPresence(w.db);
  w.db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected,paint_seed) VALUES(?,?,1,27)").run(w.owner,sku);
  saveCar(w.db).run(w.owner,sku,regionId,city.revision,two.x,two.z,two.yaw);
  w.lunch();
  const before=w.seen();
  const diner=before.find(c=>c.bayIndex===one.bayIndex);
  assert.ok(diner);
  assert.ok(!before.some(c=>c.bayIndex===two.bayIndex));
  const revision=w.visit().planRevision;
  assert.ok(reserve(w.db,w.id,"fleet"));
  assert.equal(w.visit().planRevision,revision);
  const after=w.seen();
  assert.ok(after.some(c=>c.id===diner.id));
  assert.ok(after.every(c=>c.bayIndex===undefined));
  for(const c of before)if(c!==diner)assert.deepEqual(after.find(p=>p.id===c.id),c);
  for(const c of after)assert.ok(!overlaps(vehicleAt(two,sku),vehicleAt(c,c.vehicle)));
  checkBodies(w,after);
  w.site.bays=[];
  assert.throws(()=>w.save(),/Release the parked vehicle/);
  assert.equal(w.visit().planRevision,revision);
  assert.deepEqual(w.spaces(),[two]);
});

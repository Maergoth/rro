import assert from "node:assert/strict";
import test from "node:test";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {getLayout} from "../dist/server/layout-service.js";
import {markWorkPoints} from "../dist/server/floor-work.js";
import {floorAccess} from "../dist/server/floor-visits.js";
import {healthCare} from "../dist/server/health-care.js";
import {condition,spend,DAY_MS,DOCTOR_CENTS} from "../dist/server/vitals.js";

const reg=loadContent(),regionId="us-mid-atlantic";
function profile(db){
  const user=signup(db,reg,{username:"healthcare",password:"TestingTrip123",email:"care@example.invalid",displayName:"Casey"});
  const id=user.account.characterId;
  db.prepare("UPDATE characters SET home_region_id=?,cash_cents=20000 WHERE id=?").run(regionId,id);
  return {...user,id};
}

test("private clinic care checks street position, clock-out and available funds, and debits only once",async t=>{
  const db=createDatabase(":memory:",reg);
  const {id,sessionToken}=profile(db);
  const live=new LiveService(db,reg,1,1);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop();db.close();});
  async function request(path,body,expected=200,token=sessionToken){
    const response=await fetch("http://127.0.0.1:"+server.address().port+"/v1/"+path,{
      headers:{authorization:"Bearer "+token,"content-type":"application/json"},
      ...(body?{method:"POST",body:JSON.stringify(body)}:{})});
    const result=await response.json();
    assert.equal(response.status,expected,JSON.stringify(result.error));
    return result;
  }
  const route="character/vitals";
  await request(route,null,401,"no-key");
  await request(route,{action:"first-aid",shiftId:"remote"},403);
  const first=await request("commute",{action:"start",regionId});
  const clinic=first.places.find(place=>place.kind==="clinic");
  assert.ok(clinic);
  const {x,z}=clinic;
  const report=extra=>request("commute",{action:"presence",mode:"foot",regionId,x,z,...extra});
  const care={action:"doctor",clinicId:clinic.id,regionId,x,z,priceCents:DOCTOR_CENTS};
  spend(db,"",id,Date.now(),55,100);
  const injured=(await request(route)).vitals;
  assert.equal(injured.exhausted,true);
  assert.equal(injured.mental,0);
  assert.deepEqual((await request("bootstrap")).vitals,injured);
  await request(route,care,409);
  await report({mode:"bike",vehicle:"bike"});
  await request(route,care,409);
  await report({x:x+9});
  await request(route,care,409);
  await report({});
  await request(route,{...care,clinicId:"absent"},409);
  await request(route,{...care,priceCents:1},409);
  const eligible=db.prepare("SELECT id FROM restaurants WHERE region_id=? AND is_npc=1 LIMIT 1").get(regionId);
  const shift=live.openShift(eligible.id,null,1,4).id;
  db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,role_id,joined_at,last_seen_at)
    VALUES(?,?,'employee','server',?,?)`).run(shift,id,Date.now(),Date.now());
  await request(route,care,409);
  db.prepare("UPDATE shift_presences SET left_at=? WHERE character_id=?").run(Date.now(),id);
  db.prepare("UPDATE characters SET cash_cents=100 WHERE id=?").run(id);
  await request(route,care,409);
  assert.deepEqual((await request(route)).vitals,injured);
  db.prepare("UPDATE characters SET cash_cents=9000 WHERE id=?").run(id);
  const saved=await request(route,care);
  assert.equal(saved.paidCents,DOCTOR_CENTS);
  assert.equal(saved.cashCents,9000-DOCTOR_CENTS);
  assert.equal(saved.vitals.exhausted,false);
  assert.equal(saved.vitals.physical,saved.vitals.physicalMax);
  assert.equal(saved.vitals.mental,saved.vitals.mentalMax);
  await request(route,care,409);
  assert.equal((await request(route)).cashCents,saved.cashCents);
  assert.deepEqual((await request("commute",{action:"start",regionId})).vitals,saved.vitals);
});

test("old exhausted saves migrate once, recover offline and preserve later changes",t=>{
  const folder=mkdtempSync(join(tmpdir(),"rro-vitals-")),file=join(folder,"vitals.sqlite");
  let db=createDatabase(file,reg);
  t.after(()=>{if(db.isOpen)db.close();rmSync(folder,{recursive:true,force:true});});
  const {id}=profile(db);
  const now=Date.now();
  db.prepare("INSERT INTO worker_recovery(worker,body,focus,depleted_at) VALUES(?,?,?,?)").run(id,0,30,now);
  db.exec("DROP TABLE character_vitals");
  db.close();
  db=createDatabase(file,reg);
  assert.equal(condition(db,"",id,now).exhausted,true);
  const away=condition(db,"",id,now+DAY_MS);
  assert.equal(away.physical,10);
  assert.equal(away.mental,37);
  spend(db,"",id,now+DAY_MS,4,2);
  db.close();
  db=createDatabase(file,reg);
  const resumed=condition(db,"",id,now+DAY_MS);
  assert.equal(resumed.physical,6);
  assert.equal(resumed.mental,35);
});

test("the first aid kit can be reached from an accessible cell, even in a wall-free legacy plan",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {id}=profile(db);
  const {id:house}=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 ORDER BY build_width LIMIT 1").get();
  const layout=getLayout(db,reg,house,false);
  const fallback={...layout,walls:[]};
  markWorkPoints(fallback,reg);
  const kit=fallback.firstAid;
  assert.ok(kit);
  assert.deepEqual([kit.dx,kit.dy],[0,0]);
  const floor=floorAccess(fallback,reg.furnitureById);
  assert.ok(floor.reached[floor.index(Math.floor(kit.x),Math.floor(kit.y))]);
  const shift="kit";
  const now=Date.now();
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES(?,?,'open',?,?)").run(shift,house,now,now+300000);
  db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,role_id,joined_at,last_seen_at)
    VALUES(?,?,'employee','server',?,?)`).run(shift,id,now,now);
  const use=(action)=>healthCare(db,reg,id,"",{action,shiftId:shift},now);
  const mount=use("view").vitals.firstAid;
  assert.ok(mount);
  db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(mount.x+mount.dx*.5,mount.y+mount.dy*.5,id);
  spend(db,shift,id,now,7,0);
  assert.equal(use("first-aid").vitals.physical,98);
});

import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../dist/server/auth.js";
import {startOver} from "../dist/server/career.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {closeNpcJobs,employerClosure,employmentDetails,promotion} from "../dist/server/npc-jobs.js";

const reg=loadContent(),harbor="rr-harbor-light",region="us-mid-atlantic";
const register=db=>signup(db,reg,{username:"HostSam",displayName:"Sam",email:"sam@example.invalid",password:randomUUID()});
function hire(db,character,house=harbor){
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    VALUES (?,?,?,?,'server',?)`).run("job-"+house,character,house,region,Date.now());
}

test("NPC failure clears the current employer and explains it until the next hire",async t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  const server=createHttpServer(db,reg,live);
  t.after(()=>{server.close();live.stop();db.close()});
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const {account,sessionToken}=register(db);
  const id=account.characterId;
  async function api(path,body,expected=200){
    const response=await fetch("http://127.0.0.1:"+server.address().port+"/v1/"+path,{
      method:body?"POST":"GET",headers:{Authorization:"Bearer "+sessionToken,"Content-Type":"application/json"},
      body:JSON.stringify(body)});
    const result=await response.json();
    assert.equal(response.status,expected,path+" "+JSON.stringify(result.error));
    return result;
  }
  hire(db,id);
  const before=await api("bootstrap");
  assert.equal(before.employment.restaurantId,harbor);
  assert.equal(before.employerClosure,null);
  db.prepare("UPDATE restaurants SET rating=2 WHERE id=?").run(harbor);
  live.runNpcEcology();
  const closed=await api("bootstrap");
  assert.equal(closed.employment,null);
  assert.equal((await api("character/employment")).employment,null);
  assert.deepEqual(closed.employerClosure,{restaurantName:before.employment.restaurantName,reason:"Guest ratings fell below 2.1."});
  assert.equal(closed.character.xp,before.character.xp);
  assert.equal(closed.career.accountCents,before.career.accountCents);
  t.mock.timers.tick(1000);
  const next=live.listRestaurants(region).find(r=>r.isNpc && r.seats===256);
  assert.ok(next.jobOpenings.includes("server"));
  const {employment}=await api("restaurants/"+next.id+"/apply",{roleId:"server"},201);
  assert.equal(employment.restaurantId,next.id);
  assert.ok((await api("restaurants/"+next.id+"/wages")).rates.server>0);
  await api("restaurants/"+next.id+"/crew");
  assert.equal((await api("bootstrap")).employerClosure,null);
  await api("character/quit-job",{});
  assert.equal((await api("bootstrap")).employerClosure,null);
});

test("reopening an older save repairs orphaned jobs once, preserving reviews through a reset",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-closure-")),file=join(dir,"career.sqlite");
  let db=createDatabase(file,reg);
  t.after(()=>{db.close();rmSync(dir,{recursive:true,force:true})});
  const id=register(db).account.characterId;
  hire(db,id);
  db.prepare("INSERT INTO npc_job_reviews VALUES(?,'old-review',250,99,?,1)").run("job-"+harbor,Date.now());
  const ended=Date.now()+100;
  db.prepare("UPDATE restaurants SET status='failed',closed_at=?,sanitation=15 WHERE id=?").run(ended,harbor);
  assert.equal(employmentDetails(db,id),null);
  for(let i=0;i<2;i++){
    db.close();
    db=createDatabase(file,reg);
    const job=db.prepare("SELECT * FROM employments WHERE character_id=?").get(id);
    assert.equal(job.status,"closed");
    assert.equal(job.quit_at,ended);
    assert.equal(promotion(db,job.id).xp,250);
    assert.equal(employerClosure(db,id).reason,"Sanitation fell below 18.");
    const halls=db.prepare("SELECT id FROM restaurants WHERE region_id=? AND is_npc=1 AND status='active' AND build_width=68").all(region);
    assert.deepEqual(halls.map(r=>r.id),["rr-harbor-light-2"]);
  }
  startOver(db,reg,id,{confirm:"START OVER",generation:1});
  assert.equal(employerClosure(db,id),null);
  assert.equal(promotion(db,"job-"+harbor).xp,250);
});

test("cleanup is idempotent and affects only jobs, pending applications and parking at failed NPCs",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const id=register(db).account.characterId;
  const [other,owner]=db.prepare("SELECT id FROM restaurants WHERE region_id=? AND id<>? LIMIT 2").all(region,harbor).map(r=>r.id);
  for(const house of [harbor,other,owner]){
    hire(db,id,house);
    db.prepare(`INSERT INTO employment_applications(id,character_id,restaurant_id,role_id,submitted_at)
      VALUES(?,?,?,'cook',?)`).run(house,id,house,Date.now());
    db.prepare("INSERT INTO personal_vehicles(character_id,sku,parked_at) VALUES(?,?,?)").run(id,house,house);
    db.prepare("INSERT INTO parking_reservations VALUES(?,0,?)").run(house,"driver:"+id);
  }
  db.prepare(`INSERT INTO employment_applications(id,character_id,restaurant_id,role_id,submitted_at,status)
    VALUES('declined',?,?,'server',?,'declined')`).run(id,harbor,Date.now());
  db.prepare("UPDATE restaurants SET status='failed',is_npc=0 WHERE id=?").run(owner);
  db.prepare("UPDATE restaurants SET status='failed',treasury_cents=-260000 WHERE id=?").run(harbor);
  const at=Date.now();
  closeNpcJobs(db);
  t.mock.timers.tick(1000);
  closeNpcJobs(db);
  assert.equal(employmentDetails(db,id).restaurantId,other);
  assert.equal(db.prepare("SELECT quit_at FROM employments WHERE restaurant_id=?").get(harbor).quit_at,at);
  const application=db.prepare("SELECT status,decided_at FROM employment_applications WHERE id=?");
  assert.equal(application.get(harbor).status,"closed");
  assert.equal(application.get(harbor).decided_at,at);
  assert.equal(application.get("declined").status,"declined");
  for(const house of [harbor,other,owner]){
    assert.equal(db.prepare("SELECT parked_at FROM personal_vehicles WHERE sku=?").get(house).parked_at,house===harbor?null:house);
    assert.equal(!!db.prepare("SELECT 1 FROM parking_reservations WHERE restaurant_id=?").get(house),house!==harbor);
    if(house!==harbor){
      assert.equal(application.get(house).status,"pending");
      assert.equal(db.prepare("SELECT status FROM employments WHERE restaurant_id=?").get(house).status,"active");
    }
  }
});

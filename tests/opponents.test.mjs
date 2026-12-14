import {test} from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {signup} from "../dist/server/auth.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {district,opposition,protectedHouse,houseChallenge} from "../dist/server/opponents.js";
import {WAVE_MS} from "../dist/server/market.js";

const reg=loadContent(),regionId="us-mid-atlantic";
function create(db,username){
  return signup(db,reg,{username,email:username+"@example.invalid",password:randomUUID(),displayName:username}).account;
}
test("shared district has unique stable addresses and rejects stale purchases atomically",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-sites-"));
  const filename=join(dir,"world.db");
  let db=createDatabase(filename,reg);
  t.after(()=>{db.close();rmSync(dir,{recursive:true,force:true});});
  const a=create(db,"first"),b=create(db,"second");
  const live=new ServiceAfterPrep(db,reg,10,5);
  const regions=live.listWorld().countries.flatMap(c=>c.regions);
  assert.equal(regions.length,13);
  assert.equal(regions.flatMap(r=>r.sites).length,130);
  assert.equal(regions.reduce((n,r)=>n+r.capacity,0),650);
  for(const r of regions){
    assert.equal(new Set(r.sites.map(h=>h.cell)).size,r.capacity/5);
    assert(r.sites.every(h=>h.npc && !h.serving && h.cell>=0 && h.cell<r.capacity));
  }
  live.ensureNpcShifts();
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_shifts WHERE state='open'").get().n,39);
  const buy=(user,site)=>foundRestaurant(db,reg,user,{name:"Corner Table",regionId,site,finance:true});
  const market=regions.find(r=>r.id===regionId).market;
  const [left,right]=market.cells.filter(c=>c.forSale);
  const first=buy(a,right.cell);
  const money=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(b.characterId).cash_cents;
  const start=money();
  for(const choice of [right.cell,1,-1,70,2.5,"4",null]){
    assert.throws(()=>buy(b,choice),e=>e.status===409 && /Site unavailable/.test(e.message));
    assert.equal(money(),start);
    assert.equal(db.prepare("SELECT COUNT(*) n FROM restaurants WHERE owner_character_id=?").get(b.characterId).n,0);
  }
  const second=buy(b,left.cell);
  for(const [house,origin] of [[second,left],[first,right]]){
    const distance=p=>Math.hypot((p.x-origin.x)*market.widthKm,(p.y-origin.y)*market.heightKm);
    const nearest=regions.find(r=>r.id===regionId).sites.map(r=>r.location)
      .sort((a,b)=>distance(a)-distance(b)||a.cell-b.cell).slice(0,3);
    assert.deepEqual(opposition(db,regionId,house.id).nearby.map(n=>n.cell),nearest.map(p=>p.cell));
  }
  live.openShift(first.id,a);
  const before=district(db,regionId);
  for(const rival of opposition(db,regionId,first.id).nearby)assert.equal(before.find(h=>h.id===rival.id).serving,1);
  live.stop();
  db.close();
  db=createDatabase(filename,reg);
  assert.deepEqual(district(db,regionId),before);
  assert.equal(district(db,regionId).filter(h=>!h.npc).length,2);
  db.prepare("UPDATE restaurants SET status='failed' WHERE id=?").run(first.id);
  assert.equal(district(db,regionId).some(h=>h.cell===right.cell),false);
});

test("only reviewed human work clears a frozen opponent and three different wins lift protection",t=>{
  t.mock.timers.enable({apis:["Date"],now:Math.floor(Date.now()/WAVE_MS)*WAVE_MS+50});
  const db=createDatabase(":memory:",reg),live=new ServiceAfterPrep(db,reg,10,5);
  t.after(()=>{live.stop();db.close();});
  const owner=create(db,"captain");
  const {id}=foundRestaurant(db,reg,owner,{name:"Olive Branch",regionId,finance:true});
  const plan=()=>opposition(db,regionId,id);
  function finish(quality,review=true,worker=true){
    const target=plan().target;
    const shift=live.openShift(id,owner).id;
    assert.equal(live.openShift(id,owner).id,shift);
    const attempt=houseChallenge(db,id);
    assert.equal(attempt.record.name,target.name);
    assert.equal(attempt.record.quality,target.quality);
    assert.equal(attempt.record.won,null);
    live.createTask(shift,"manager-comp-void-control",null,null,{});
    const changes=db.prepare(`UPDATE service_tasks SET state='completed',action_count=3,score_total=?,
      claimed_by_character_id=?,completed_at=? WHERE id IN
      (SELECT id FROM service_tasks WHERE service_shift_id=? ORDER BY rowid LIMIT 3)`)
      .run(quality*3,worker?owner.characterId:null,Date.now(),shift).changes;
    assert.equal(changes,3);
    if(review){
      const party=db.prepare("SELECT id FROM parties WHERE service_shift_id=?").get(shift);
      db.prepare(`INSERT INTO restaurant_reviews(id,restaurant_id,party_id,rating,dimensions_json,summary,created_at)
        VALUES(?,?,?,4,'{}','Finished',?)`).run(randomUUID(),id,party.id,Date.now());
    }
    live.closeShift(shift);
    live.closeShift(shift);
    t.mock.timers.tick(WAVE_MS);
    return houseChallenge(db,id);
  }
  const first=plan().target;
  assert.equal(first.quality,70);
  assert.equal(finish(69).wins,0);
  assert.equal(finish(100,false).wins,0);
  assert.equal(finish(100,true,false).wins,0);
  assert.deepEqual(plan().target,first);
  assert.equal(finish(70).wins,1);
  assert.notEqual(plan().target.id,first.id);
  assert.equal(finish(74).wins,1);
  assert.equal(finish(75).wins,2);
  assert.equal(protectedHouse(db,id),true);
  assert.equal(finish(80).wins,3);
  assert.equal(protectedHouse(db,id),false);
  assert.equal(plan().target.quality,85);
  assert.equal(finish(90).wins,4);
  assert.equal(plan().target.quality,85);
});

test("map population does not increase worker or visitor capacity on a career shift",t=>{
  const db=createDatabase(":memory:",reg),live=new ServiceAfterPrep(db,reg,10,5);
  t.after(()=>{live.stop();db.close();});
  const owner=create(db,"hoster");
  const {id}=foundRestaurant(db,reg,owner,{name:"City Lights",regionId,finance:true});
  const shift=live.openShift(id,owner);
  const employer=district(db,regionId).find(r=>r.npc).id;
  const guests=["faye","fred","elio"].map(name=>{
    const p=create(db,name);
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),p.characterId,employer,regionId,"dishwasher",Date.now());
    return p;
  });
  const enter=g=>live.join(g,shift.id,{kind:"guest"});
  const first=enter(guests[0]);
  assert.match(first.guestRestriction,/three local NPC/);
  enter(guests[1]);
  assert.equal(enter(guests[0]).partyId,first.partyId);
  assert.throws(()=>enter(guests[2]),/visiting seats/);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM parties WHERE party_kind='player' AND service_shift_id=?").get(shift.id).n,2);
  for(let i=0;i<5;i++)live.listWorld();
  assert.equal(db.prepare("SELECT COUNT(*) n FROM duty_slots WHERE service_shift_id=?").get(shift.id).n,9);
  live.leave(guests[0],shift.id);
  assert.ok(enter(guests[2]).partyId);
  // A former worker can return as a visitor without evicting a replacement.
  const jobs=live.openShift(employer,null);
  // Dishwasher is a single-seat job available without a promotion.
  const work=user=>live.join(user,jobs.id,{kind:"employee",roleId:"dishwasher"});
  work(guests[0]);
  live.leave(guests[0],jobs.id);
  const occupied=work(guests[1]);
  live.join(guests[0],jobs.id,{kind:"guest"});
  assert.equal(db.prepare("SELECT occupant_character_id id FROM duty_slots WHERE id=?").get(occupied.dutySlotId).id,guests[1].characterId);
  assert.throws(()=>work(guests[2]),/player-staffed/);
});

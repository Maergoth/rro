import assert from "node:assert/strict";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {recordEstimate,regionalMarket,WAVE_MS} from "../dist/server/market.js";
import {addressPoint,distanceSquared} from "../dist/server/market-sites.js";

const reg=loadContent(),region="us-mid-atlantic",now=Date.UTC(2027,2,12,17,0,20);
const market=(db,at=now)=>regionalMarket(db,reg,region,at,true);
const sites=db=>db.prepare("SELECT restaurant_id AS id,cell FROM district_sites WHERE region_id=? ORDER BY cell")
  .all(region).map(r=>({id:r.id,...addressPoint(region,r.cell)}));
function open(db,id,mode="open",state="open"){
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,service_mode,opened_at,closes_at) VALUES(?,?,?,?,?,?)")
    .run("shift-"+id,id,state,mode,now,now+3600000);
}

test("only serving restaurants draw up to three nearest idle NPCs each, without simulating extra shifts",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const [first,second,prep,training,closing,calling,privateHouse,...idle]=sites(db);
  db.prepare("UPDATE restaurants SET is_npc=0 WHERE id=?").run(privateHouse.id);
  open(db,prep.id,"prep");
  open(db,training.id,"training");
  open(db,closing.id,"open","closing");
  open(db,calling.id,"open","crew-call");
  assert.deepEqual(market(db).places,[]);
  for(const {id} of [prep,training,closing,calling,privateHouse])
    assert.equal(recordEstimate(db,region,id,2,now),false);
  const nearest=(venue,pool=idle)=>pool.slice().sort((a,b)=>distanceSquared(a,venue)-distanceSquared(b,venue)).slice(0,3).map(r=>r.id);
  open(db,first.id);
  // Compare actual furniture, menu and other heavyweight reads to live-only allocation.
  const queries=[];
  // Count executions, including reads that reuse a prepared statement.
  const tracked={prepare(sql){
    const stmt=db.prepare(sql);
    if(!/object_instances|restaurant_plots|restaurant_menus|service_tasks|parties/.test(sql))return stmt;
    return Object.fromEntries(["get","all","iterate"].map(method=>[method,(...args)=>{
      queries.push(sql);
      return stmt[method](...args);
    }]));
  }};
  const plain=regionalMarket(tracked,reg,region,now);
  const reads=queries.splice(0);
  assert.deepEqual(plain.places.map(p=>p.id),[first.id]);
  const one=market(tracked);
  // The idle cohort loads menu summaries in one regional query. Adding
  // neighbors must never load their individual rooms or service history.
  const summaries=queries.filter(sql=>sql.includes("LEFT JOIN restaurant_menus") && sql.includes("ORDER BY d.cell"));
  assert.equal(summaries.length,1);
  assert.deepEqual(queries.filter(sql=>!summaries.includes(sql)),reads);
  const predicted=m=>m.places.filter(p=>p.estimated);
  assert.deepEqual(predicted(one).map(p=>p.id).sort(),nearest(first,[second,...idle]).sort());
  assert.ok(predicted(one).every(p=>p.shift==="" && p.eligible && p.share>0));
  assert.equal(one.budget,plain.budget);
  assert.equal(one.places.find(p=>p.id===first.id).estimated,false);
  open(db,second.id);
  const pair=market(db);
  assert.deepEqual(predicted(pair).map(p=>p.id).sort(),[...new Set([...nearest(first),...nearest(second)])].sort());
  assert.equal(new Set(pair.places.map(p=>p.id)).size,pair.places.length);
  assert.equal(db.prepare("SELECT count(*) n FROM service_shifts").get().n,6);
  for(const table of ["service_tasks","parties","duty_slots","market_estimates"])
    assert.equal(db.prepare("SELECT count(*) n FROM "+table).get().n,0);
});

test("estimated visits and actual arrivals count once across opening, closing, restart and the wave boundary",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-rivals-")),file=join(dir,"market.sqlite");
  let db=createDatabase(file,reg);
  t.after(()=>{if(db?.isOpen)db.close();rmSync(dir,{recursive:true,force:true});});
  const first=sites(db)[0].id;
  open(db,first);
  const rival=market(db).places.find(p=>p.estimated).id;
  const record=(size,time=now)=>recordEstimate(db,region,rival,size,time);
  assert.equal(recordEstimate(db,"fr-idf",rival,2,now),false);
  for(const invalid of [0,-1,1.5])assert.equal(record(invalid),false);
  assert.throws(()=>transaction(db,()=>{assert.equal(record(2),true);throw Error("undo");}),/undo/);
  assert.equal(market(db).used,0);
  const check=(estimated,actual)=>{
    const m=market(db),total=estimated+actual;
    assert.equal(m.estimated.get(rival),estimated);
    assert.equal(m.served.get(rival),total);
    assert.equal(m.places.find(p=>p.id===rival).covers,total);
    assert.equal(m.used,total);
    assert.equal(m.remaining,m.budget-total);
    assert.equal(regionalMarket(db,reg,region,now).used,total,"turning estimation off cannot refill the pool");
  };
  assert.ok(record(2));
  assert.ok(record(3));
  check(5,0);
  open(db,rival);
  assert.equal(record(1),false);
  const active=market(db).places.filter(p=>p.id===rival);
  assert.equal(active.length,1);
  assert.equal(active[0].estimated,false);
  assert.equal(active[0].shift,"shift-"+rival);
  db.prepare(`INSERT INTO parties(id,service_shift_id,size,state,service_phase,created_at,departed_at)
    VALUES('actual',?,4,'departed','paid',?,?)`).run(active[0].shift,now,now);
  check(5,4);
  db.prepare("UPDATE service_shifts SET state='closed',closed_at=? WHERE restaurant_id=?").run(now,rival);
  assert.ok(record(2));
  check(7,4);
  db.close();
  db=createDatabase(file,reg);
  check(7,4);
  const end=market(db).resetsAt;
  assert.equal(market(db,end-1).used,11);
  assert.equal(market(db,end).used,0);
  assert.ok(record(3,end));
  assert.equal(record(4,now),false,"an old write cannot overwrite the newer wave");
  assert.equal(market(db,end).estimated.get(rival),3);
  assert.ok(record(1,end+50*WAVE_MS));
  assert.equal(db.prepare("SELECT count(*) n FROM market_estimates").get().n,1);
});

test("idle rivals can consume the exact remaining regional pool without any real diners",t=>{
  t.mock.timers.enable({apis:["Date"],now});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close();});
  live.start(true);
  assert.equal(live.allocateCustomers(region,5),null);
  const venue=sites(db)[0].id;
  open(db,venue);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE restaurant_id=?").run(venue);
  const {budget}=market(db);
  for(let served=0;served<budget;){
    const {next,remaining}=market(db);
    assert.equal(next.estimated,true);
    assert.equal(remaining,budget-served);
    const size=Math.min(5,remaining);
    assert.deepEqual(live.allocateCustomers(region,5),{restaurant:next.id,party:null,size,estimated:true});
    served+=size;
  }
  const final=market(db);
  assert.equal(final.used,budget);
  assert.equal(final.remaining,0);
  assert.equal(final.next,undefined);
  assert.equal(live.allocateCustomers(region,5),null);
  assert.equal([...final.estimated.values()].reduce((a,b)=>a+b,0),budget);
  assert.equal(db.prepare("SELECT count(*) n FROM parties").get().n,0);
  assert.equal(db.prepare("SELECT count(*) n FROM service_shifts").get().n,1);
});

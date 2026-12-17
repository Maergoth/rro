import assert from "node:assert/strict";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {npcSeating,panLimit,seatingTarget} from "../dist/server/npc-seating.js";

const registry=loadContent(),house="rr-harbor-light",quarter=15*60_000;
const host="host-busser-arrival-dialogue";

function dinner(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,22)});
  t.mock.method(Math,"random",()=>.2);
  const db=createDatabase(":memory:",registry),live=LiveService.career(db,registry);
  t.after(()=>{live.stop();db.close()});
  const shift=live.openShift(house,null).id;
  const crew=live.coworkers.roster(shift,house,live.crewSlots(shift));
  const seats=(leading=()=>false)=>npcSeating(db,registry,shift,house,Date.now(),crew,true,0,leading);
  const tasks=()=>db.prepare(`SELECT t.id,p.size,p.id party FROM parties p JOIN service_tasks t ON t.party_id=p.id
    WHERE p.service_shift_id=? AND t.activity_id=? ORDER BY p.rowid`).all(shift,host);
  const seat=()=>db.prepare(`UPDATE service_tasks SET state='completed',completed_at=?
    WHERE service_shift_id=? AND activity_id=? AND state='open'`).run(Date.now(),shift,host);
  return {db,live,shift,seats,tasks,seat};
}

test("the quarter-hour target follows active dishes, their sales mix, all heat stages and staffed burners",()=>{
  const menu={mains:["fish","steak"],dailySales:{fish:3,steak:1},
    choices:[{id:"fish",heatSeconds:[300]},{id:"steak",heatSeconds:[480,120]},{id:"off",heatSeconds:[800]}]};
  assert.deepEqual(seatingTarget(22,15,menu),{pans:15,cycleMs:375000,target:24});
  assert.equal(seatingTarget(6,15,menu).target,9);
  assert.equal(seatingTarget(22,0,menu).target,0);
  assert.equal(seatingTarget(22,15,{...menu,mains:["steak"]}).target,15);
  assert.equal(panLimit(3,true),3);
  assert.equal(panLimit(2,true),2);
  assert.equal(panLimit(2,false),1);
});

test("a regional draw spaces groups before reserving tables, taking stock or charging regional demand",t=>{
  const {live,shift,tasks,seat,seats}=dinner(t);
  const region="us-mid-atlantic";
  assert.deepEqual(tasks().map(g=>g.size),[2,3]);
  const used=live.market(region).used;
  const {target}=seats();
  assert.equal(target,28);
  t.mock.timers.tick(30_000);
  seat();
  assert.ok(live.market(region).next.nextWalkInAt<=Date.now());
  assert.equal(live.allocateCustomers(region,2,true),null);
  assert.equal(live.market(region).used,used);
  assert.equal(tasks().length,2);
  t.mock.timers.tick(Math.ceil(5*quarter/target)-30000);
  assert.equal(live.allocateCustomers(region,2,true)?.restaurant,house);
  assert.equal(seats().seats,7);
  assert.equal(live.roomForWalkIn(shift,house,1,Date.now()),false);
});

test("an overdue rail across tables slows new walk-ins and clears on pickup without stranding escorts",t=>{
  const {db,shift,seats,tasks,seat}=dinner(t);
  const [one,two]=tasks();
  seat();
  t.mock.timers.tick(180_000);
  const open=()=>seats().accepts(2);
  assert.equal(open(),true);
  const add=db.prepare(`INSERT INTO bar_glasses(id,shift_id,party_id,seat,recipe,price,ordered_at,due_at,status)
    VALUES(?,?,?,?,'{}',0,?,?,'ready')`);
  for(let i=1;i<=4;i++)add.run("rail"+i,shift,i<3?one.party:two.party,i<3?i:i-2,Date.now()-179_000,Date.now()+1000);
  assert.equal(open(),true,"busy, but still within the ordinary service window");
  t.mock.timers.tick(1000);
  assert.equal(open(),false);
  assert.equal(seats().held.size,0);
  db.prepare("UPDATE bar_glasses SET status='carried' WHERE id='rail1'").run();
  assert.equal(open(),true);
  db.prepare("UPDATE bar_glasses SET status='waiting', party_id=?").run(one.party);
  assert.equal(open(),true,"one delayed table cannot stop walk-ins");
  db.prepare("UPDATE bar_glasses SET party_id=? WHERE id='rail4'").run(two.party);
  assert.equal(open(),false);
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),two.party);
  assert.equal(open(),true);
});

test("completed guests age out individually after seating, including manual seats and departed diners",t=>{
  const {live,db,shift,tasks,seat,seats}=dinner(t);
  t.mock.timers.tick(60_000);
  seat();
  const [first]=tasks();
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),first.party);
  db.prepare("UPDATE service_tasks SET completed_at=completed_at+10000 WHERE id=?").run(first.id);
  t.mock.timers.tick(quarter-1);
  assert.equal(seats().seats,5);
  // The same shift queried by a new service instance must keep the tally.
  const resumed=LiveService.career(db,registry);
  const crew=resumed.coworkers.roster(shift,house,live.crewSlots(shift));
  assert.equal(npcSeating(db,registry,shift,house,Date.now(),crew,true,0,()=>false).seats,5);
  t.mock.timers.tick(1);
  assert.equal(seats().seats,2);
  t.mock.timers.tick(10000);
  assert.equal(seats().seats,0);
});

test("simultaneous hosts count small groups and protect in-flight escorts when equipment fails",t=>{
  const {db,shift,live,seats,tasks}=dinner(t);
  for(let i=0;i<6;i++)assert.ok(live.createParty(shift,"npc",null,4));
  const parties=tasks(),last=parties.at(-1);
  assert.equal(seats().seats,29);
  assert.deepEqual([...seats().held],[last.id]);
  const damage=db.prepare("UPDATE object_instances SET wear=? WHERE restaurant_id=?");
  damage.run(100,house);
  assert.equal(seats().target,0);
  db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.escort',json('{}')) WHERE id=?").run(parties[0].id);
  const stalled=seats(id=>id===last.id);
  assert.deepEqual([...stalled.held],parties.slice(1,-1).map(p=>p.id));
  assert.equal(stalled.accepts(1),false);
  damage.run(0,house);
  assert.equal(seats().held.size,1);
});

test("stalled prep, an unfired claim and a held plate slow the door, an active cook cycle does not",t=>{
  const {db,shift,seats,tasks,seat}=dinner(t);
  seat();
  t.mock.timers.tick(quarter);
  const {party}=tasks()[0];
  db.prepare(`INSERT INTO service_tasks(id,service_shift_id,party_id,activity_id,owner_role_id,lane,
    priority,state,created_at,due_at,updated_at) VALUES('stalled',?,?,'cook-knife-prep','cook','kitchen',
    90,'claimed',?,?,?)`).run(shift,party,Date.now()-quarter,Date.now(),Date.now());
  assert.equal(seats().paused,true);
  const change=db.prepare("UPDATE service_tasks SET activity_id=?,context_json=? WHERE id='stalled'");
  change.run("cook-heat-control","{}");
  assert.equal(seats().paused,true);
  change.run("cook-heat-control",JSON.stringify({panAt:Date.now()}));
  assert.equal(seats().paused,false);
  change.run("chef-plate-inspection","{}");
  assert.equal(seats().paused,true);
  db.prepare("UPDATE service_tasks SET state='completed' WHERE id='stalled'").run();
  assert.equal(seats().accepts(4),true);
});

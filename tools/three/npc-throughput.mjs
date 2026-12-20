// Run after build:server. No sockets, persistent save, or client needed.
// node tools/three/npc-throughput.mjs chesapeake 105 42 --settle
// One JSON record every 15 minutes of open service. Counts are cumulative
// except for rolling 15-minute windows and instantaneous queues/active guests.
import crypto from "node:crypto";
import {syncBuiltinESMExports} from "node:module";
import {mock} from "node:test";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {LiveService} from "../../dist/server/live-service.js";
import {npcSeating} from "../../dist/server/npc-seating.js";
import {PREP_MS} from "../../dist/server/shift-prep.js";
import {drinkProbe} from "./dinner-drinks.mjs";
import {approachVisitors} from "../../dist/server/dining-visit.js";

const args=process.argv.slice(2),settle=args.includes("--settle");
const role=args.includes("--cook")?"cook":"server";
const [venue="chesapeake",duration="90",seedText="42"]=args.filter(arg=>!["--settle","--cook","--drinks"].includes(arg));
const minutes=Number(duration),seed=Number(seedText);
if(!["harbor","chesapeake"].includes(venue)||!Number.isSafeInteger(minutes)||minutes<1||!Number.isSafeInteger(seed))
  throw Error("Usage: node tools/three/npc-throughput.mjs [harbor|chesapeake] [minutes] [seed] [--settle] [--cook] [--drinks]");
const house=venue==="harbor"?"rr-harbor-light":"rr-harbor-light-2";

// Party/worker IDs are hashed for some decisions. Service also samples
// randomInt for e.g. drink timing. Leave auth randomness untouched.
function stream(value){
  return ()=>((value=(Math.imul(value,1664525)+1013904223)>>>0)/2**32);
}
const ids=stream(~seed),roll=stream(seed^0x91e10da5);
const {randomUUID,randomInt}=crypto,{random}=Math;
Math.random=stream(seed);
crypto.randomInt=(min,max)=>{
  if(max===undefined){max=min;min=0;}
  return min+Math.floor(roll()*(max-min));
};
crypto.randomUUID=()=>{
  const hex=Array.from({length:4},()=>Math.floor(ids()*2**32).toString(16).padStart(8,"0")).join("");
  return hex.replace(/(.{8})(.{4})(.{4})(.{4})(.{12})/,"$1-$2-$3-$4-$5");
};
syncBuiltinESMExports();
mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,22)-PREP_MS});
const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
try{
  if(venue==="chesapeake"){
    db.prepare("UPDATE restaurants SET rating=1.33 WHERE id='rr-harbor-light'").run();
    live.runNpcEcology();
  }
  // Keep one idle human on duty, as in a career session with this
  // employer. This enables actual staffing, competition and the opening line.
  const {account}=signup(db,reg,{username:"Observer",displayName:"Observer",email:"crew@test.invalid",password:crypto.randomUUID()});
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,?,? FROM restaurants WHERE id=?`).run(crypto.randomUUID(),account.characterId,role,Date.now(),house);
  live.start();
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:role});
  // Movement runs during a snapshot. Keep its real pathfinding and assignments
  // without serializing every character's appearance, action UI or inventory.
  let {layout}=live.snapshot(shift);
  const mode=db.prepare("SELECT service_mode FROM service_shifts WHERE id=?");
  const slides=db.prepare("SELECT object_id id,x,y FROM active_table_slides WHERE restaurant_id=? ORDER BY object_id");
  // A production tick defers its broadcast to the next event-loop turn.
  // Drain it synchronously in this virtual-clock loop or the crew never move.
  live.scheduleFrame=()=>{};
  live.emitSnapshot=()=>{
    // Joining tables can change both collision and the approach to a table.
    if(JSON.stringify(slides.all(house))!==JSON.stringify(layout.tableSlides)){
      layout=live.snapshot(shift).layout;
      return;
    }
    const people=live.people(shift),now=Date.now();
    const duty=live.liveDutySlots(shift,layout.furnitureEffects);
    if(args.includes("--drinks"))approachVisitors(db,shift,duty,layout,live.calls.active(shift,now));
    live.paths.update(shift,layout,duty,people,now,{
      mode:mode.get(shift).service_mode,requests:live.crewRequests.routes(shift,people,now)
    });
  };
  const opening=Date.now()+PREP_MS;
  db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(opening+(minutes+1)*60000,shift);
  const report=minute=>{
    const now=Date.now(),since=now-900000;
    const counts=db.prepare(`WITH visits AS (
      SELECT id,size,state,created_at,departed_at,
        sum(size) OVER(ORDER BY created_at RANGE BETWEEN 899999 PRECEDING AND CURRENT ROW) rolling
      FROM parties WHERE service_shift_id=?)
      SELECT total(size) arrivals,coalesce(max(rolling),0) peak15Arrivals,
      total(size) FILTER(WHERE departed_at IS NULL AND state<>'walked-out') active,
      total(size) FILTER(WHERE state='walked-out' AND sat) walkouts,
      total(size) FILTER(WHERE state='walked-out' AND NOT sat) leftBeforeSeating,
      total(size) FILTER(WHERE departed_at IS NOT NULL) departed
      FROM (SELECT *,EXISTS(SELECT 1 FROM service_tasks t WHERE t.party_id=visits.id
        AND t.activity_id='host-busser-arrival-dialogue' AND t.state='completed') sat FROM visits)`).get(shift);
    const seats=db.prepare(`WITH seatings AS (
      SELECT p.size,t.completed_at,p.created_at,
        sum(p.size) OVER(ORDER BY t.completed_at RANGE BETWEEN 899999 PRECEDING AND CURRENT ROW) rolling
        FROM service_tasks t JOIN parties p ON p.id=t.party_id
        WHERE t.service_shift_id=? AND activity_id='host-busser-arrival-dialogue' AND t.state='completed')
      SELECT total(size) seated,total(size) FILTER(WHERE completed_at>?) last15,
        coalesce(max(rolling),0) peak15,round(avg((completed_at-created_at)/1000.0)) seatWaitSec
      FROM seatings`).get(shift,since);
    const reviews=db.prepare(`SELECT count(*) reviews,round(avg(r.rating),2) meanStars,
        count(*) FILTER(WHERE EXISTS(SELECT 1 FROM order_refusals f WHERE f.party_id=r.party_id)) refunds
      FROM restaurant_reviews r JOIN parties p ON p.id=r.party_id WHERE p.service_shift_id=?`).get(shift);
    const refused=db.prepare(`SELECT activity_id,count(*) n FROM order_refusals r JOIN service_tasks t ON t.id=r.task_id
      WHERE t.service_shift_id=? GROUP BY activity_id`).all(shift);
    const refusedItems=refused.reduce((n,row)=>n+row.n,0);
    // Follow the original item clock through a recook. Report successful
    // food trays separately from drinks, timed-out orders and still-open work.
    const waits=db.prepare(`SELECT (completed_at-coalesce(context_json->>'originalOrderedAt',
        context_json->>'calledAt',context_json->>'orderedAt'))/1000 waitSec
      FROM service_tasks WHERE service_shift_id=? AND activity_id='server-delivery-seat-match'
        AND state='completed' AND NOT coalesce(context_json->>'drinkOnly',0)
        AND NOT coalesce(context_json->>'spilled',0) AND NOT coalesce(context_json->>'sentBack',0)
        AND waitSec>=0 ORDER BY waitSec`).all(shift);
    const foodTrays=waits.length,p90FoodSec=waits[Math.ceil(.9*foodTrays)-1]?.waitSec??null;
    const stages=db.prepare(`SELECT activity_id,count(*) FILTER(WHERE state='completed') done,
      count(*) FILTER(WHERE state='completed' AND completed_at>?) done15,
      count(*) FILTER(WHERE state IN ('claimed','open','deferred')) queue,
      max((?-created_at)/1000) FILTER(WHERE state IN ('claimed','open','deferred')) oldestSec
      FROM service_tasks WHERE service_shift_id=? AND party_id IS NOT NULL GROUP BY activity_id ORDER BY activity_id`).all(since,now,shift);
    const crew=live.coworkers.roster(shift,house,live.crewSlots(shift));
    const {target,paused}=npcSeating(db,reg,shift,house,now,crew,true,Number(role==="cook"),
      id=>live.coworkers.carrying(shift,id));
    console.log(JSON.stringify({venue,seed,role,minute,target,paused,...counts,...seats,foodTrays,p90FoodSec,...reviews,refusedItems,refused,stages}));
  };
  const drinks=args.includes("--drinks")?drinkProbe(db,reg,live,shift,house):null;
  for(let elapsed=1000-PREP_MS;elapsed<=minutes*60000;elapsed+=1000){
    mock.timers.tick(1000);
    if(elapsed%30000===0)live.heartbeat(account,shift);
    live.tick();
    if(live.queuedFrames.delete(shift))live.emitSnapshot(shift);
    drinks?.sample(elapsed);
    if(elapsed>0&&(elapsed%900000===0||elapsed===minutes*60000))report(elapsed/60000);
  }
  if(drinks)console.log(JSON.stringify({venue,seed,minute:minutes,drinks:drinks.report()}));
  if(settle){
    drinks?.leave();
    // Last employee clocks out now. Unpaid tables leave and relief handles
    // cleanup. The live report above excludes these forced departures.
    live.leave(account,shift);
    live.advanceClosing(shift);
    const ledger=Object.fromEntries(db.prepare(`SELECT category,sum(amount_cents) cents FROM ledger_entries
      WHERE reference_type='shift' AND reference_id=? AND restaurant_id=? GROUP BY category`)
      .all(shift,house).map(row=>[row.category,row.cents]));
    const revenueCents=ledger["shift-revenue"];
    if(revenueCents==null)throw Error("Missing shift settlement");
    const paid=db.prepare(`SELECT total(size) paidCovers,
      total((SELECT sum(credit_cents) FROM order_refusals WHERE party_id=p.id)) refundCreditsCents
      FROM parties p WHERE service_shift_id=? AND departed_at IS NOT NULL`).get(shift);
    const cost=(...keys)=>keys.reduce((n,key)=>n-(ledger[key]??0),0);
    const laborCents=cost("staff-wages","npc-wages","closing-labor");
    const cleanupCents=cost("closing-facility","closing-relief","furniture-cleaning");
    const expensesCents=laborCents+cleanupCents+cost("shift-costs","order-supplies");
    // Refund credits already reduce posted revenue. Loan payments follow net.
    console.log(JSON.stringify({venue,seed,minute:minutes,settlement:{...paid,revenueCents,laborCents,
      cleanupCents,expensesCents,netCents:revenueCents-expensesCents,loanCents:cost("loan-payment"),ledger}}));
  }
} finally {
  live.stop();
  db.close();
  mock.timers.reset();
  Math.random=random;
  Object.assign(crypto,{randomUUID,randomInt});
  syncBuiltinESMExports();
}

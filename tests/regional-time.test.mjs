import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {signup} from "../dist/server/auth.js";
import {foundRestaurant,getFurnitureEffects} from "../dist/server/layout-service.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {mealTraffic,menuProfile} from "../dist/server/meal-periods.js";
import {nextCourse} from "../dist/server/meal-sequence.js";
import {setMenu} from "../dist/server/menu.js";
import {regionalMarket} from "../dist/server/market.js";
import {nextReputation} from "../dist/server/guest-experience.js";
import {checkPremium,regionalTime,SERVICE_ZONES} from "../dist/server/regional-time.js";
import {operatingResult} from "../dist/server/settlement.js";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent(),region="us-mid-atlantic";
const time=iso=>Date.parse(iso+"Z");
const clock=(iso,id=region)=>regionalTime(id,time(iso));

test("the 13 service hubs observe local 17:00 inclusive to 20:00 exclusive, including changes of daylight time",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  assert.deepEqual(Object.keys(SERVICE_ZONES).sort(),db.prepare("SELECT id FROM regions ORDER BY id").all().map(r=>r.id));
  assert.equal(clock("2026-12-12T21:59:59").rush,false);
  assert.equal(clock("2026-12-12T22:00:00").localTime,"17:00");
  assert.equal(clock("2026-12-12T22:00:00").rush,true);
  assert.equal(clock("2026-12-13T00:59:59").rush,true);
  assert.equal(clock("2026-12-13T01:00:00").rush,false);
  assert.equal(clock("2026-12-12T22:00:00","us-pacific-northwest").rush,false);
  assert.equal(clock("2026-12-12T22:00:00","jp-kanto").localTime,"07:00");
  assert.equal(clock("2026-07-15T21:00:00").rush,true);
  assert.equal(clock("2026-07-15T16:00:00","gb-london").localTime,"17:00");
  assert.equal(clock("2026-07-15T16:00:00","fr-idf").localTime,"18:00");
  assert.equal(clock("2026-03-08T03:30:00").nextChangeAt,time("2026-03-08T11:00:00"));
  assert.equal(clock("2026-11-01T03:30:00").nextChangeAt,time("2026-11-01T12:00:00"));
});

test("each local meal window raises demand and off hours lead to the next local meal",()=>{
  for(const [utc,period,next] of [[11,"off","07:00"],[12,"breakfast","10:00"],[14,"breakfast","10:00"],[15,"off","11:00"],[16,"lunch","14:00"],[19,"off","17:00"],[22,"dinner","20:00"]]){
    const service=clock("2026-12-12T"+utc+":00:00");
    assert.equal(service.period,period);
    assert.equal(service.rush,period!=="off");
    assert.equal(service.arrivalSeconds,period==="off"?12:6);
    assert.equal(service.changeTime,next);
  }
  assert.equal(clock("2026-12-12T22:00:00","jp-kanto").label,"Breakfast rush");
});

test("concept, prices, dishes, drinks and neighborhood influence the busiest service",()=>{
  const area={demand:92,costIndex:77,x:.5,y:.45};
  const menu={concept:"Modern Diner",pricing:"value",mains_json:'["house"]',drinks_json:'["soda"]'};
  const predict=(row,street=area)=>mealTraffic(menuProfile(row,86),street);
  const diner=predict(menu);
  assert.equal(diner.breakfast.label,"Busiest");
  assert.equal(predict({...menu,concept:"Lunch Bar"}).lunch.label,"Busiest");
  const steak={...menu,mains_json:'["tasting"]',drinks_json:'["sunset"]',pricing:"premium"};
  assert.equal(predict(steak).dinner.label,"Busiest");
  const midpoint={...menu,mains_json:'["special"]'};
  assert.ok(predict({...midpoint,pricing:"premium"}).dinner.draw>predict(midpoint).dinner.draw);
  assert.ok(predict(menu,{...area,demand:60}).lunch.draw<diner.lunch.draw);
  assert.ok(predict({...menu,drinks_json:'["sunset"]'}).dinner.draw>diner.dinner.draw);
  for(const period of Object.values(diner))assert.ok(period.draw>1 && period.intervalSeconds<90);
});

function fixture(t,timed=false){
  t.mock.timers.enable({apis:["Date"],now:time("2026-12-12T21:59:50")});
  const db=createDatabase(":memory:",reg),live=new ServiceAfterPrep(db,reg,10,5,false,timed);
  t.after(()=>{live.stop();db.close()});
  const account=signup(db,reg,{username:"regional",displayName:"Focus",email:"focus@example.invalid",password:"Region2026!"}).account;
  const id=foundRestaurant(db,reg,account,{name:"Near Five",regionId:region,finance:true}).id;
  const shift=live.openShift(id,account).id;
  live.join(account,shift,{kind:"employee",roleId:"server"});
  const market=()=>regionalMarket(db,reg,region);
  const row=()=>live.snapshot(shift);
  const send=(type,payload)=>live.handleCommand(account,{id:randomUUID(),shiftId:shift,type,payload});
  const wallet=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(account.characterId).cash_cents;
  return {db,live,id,shift,market,row,send,wallet,account};
}

test("the clock-in forecast and regional walk-ins both follow what the venue serves",t=>{
  const {db,live,id,market,account,shift}=fixture(t,true);
  // Measure regional demand independently of the NPC host's kitchen limit.
  db.prepare("UPDATE restaurants SET concept='Modern Diner',npc_staff=0 WHERE id=?").run(id);
  // ServiceAfterPrep fast-forwards the door only. Align its two admitted
  // groups with the frozen clock so the queue hold is already over.
  db.prepare("UPDATE opening_line SET admit_at=? WHERE shift_id=? AND admitted_at IS NOT NULL").run(Date.now()-10_000,shift);
  const site=()=>live.listWorld().countries.flatMap(c=>c.regions).find(r=>r.id===region).sites.find(s=>s.id===id);
  const quick={mains:["house"],drinks:["soda"],bulk:false,pricing:"value"};
  setMenu(db,id,account.characterId,quick);
  assert.equal(site().location.pace.breakfast,"Busiest");
  const quiet=market();
  assert.equal(quiet.places[0].nextWalkInAt-Date.now(),90000);
  t.mock.timers.tick(10_000);
  const rush=market();
  assert.ok(quiet.budget<rush.budget && quiet.places[0].weight<rush.places[0].weight);
  setMenu(db,id,account.characterId,{mains:["tasting"],drinks:["sunset"],bulk:false,pricing:"premium"});
  assert.equal(site().location.pace.dinner,"Busiest");
  const peak=market();
  assert.ok(peak.places[0].weight>rush.places[0].weight);
  assert.ok(peak.places[0].nextWalkInAt<rush.places[0].nextWalkInAt);
  assert.equal(live.allocateCustomers(region,1,true),null);
  // Isolate the interval from a guest declining the premium check.
  setMenu(db,id,account.characterId,quick);
  t.mock.timers.tick(rush.places[0].nextWalkInAt-Date.now());
  assert.equal(live.allocateCustomers(region,1,true)?.restaurant,id);
  assert.equal(live.allocateCustomers(region,1,true),null);
  assert.equal(live.snapshot(shift).shift.service.label,"Dinner rush");
});

test("browsing, starter requests and first bites use two minutes at every table",t=>{
  const {db,live,shift,row}=fixture(t,true);
  const party=row().parties[0].id;
  const timing=db.prepare("SELECT created_at,due_at,state,context_json FROM service_tasks WHERE id=?");
  for(const [hour,rush] of [[20,false],[12,true],[16,true],[22,true]]){
    const arrived=time(`2026-12-12T${hour}:00:00`);
    t.mock.timers.setTime(arrived);
    const starter=nextCourse({starter:"tomato"},"server-beverage-discovery",{rush},0);
    assert.equal(starter.data.pauseMs,120_000);
    for(const trait of ["patient","quiet","time-sensitive","high-touch","menu-curious"]){
      db.prepare("UPDATE parties SET traits_json=?,created_at=? WHERE id=?").run(JSON.stringify([trait]),arrived,party);
      for(const [activity,chainIndex] of [["server-seat-order",3],["server-two-bite-check",8]]){
        const ticket=timing.get(live.createTask(shift,activity,party,null,{chainIndex}));
        const context=JSON.parse(ticket.context_json);
        assert.equal(context.rush,rush);
        assert.equal(context.expectation,trait);
        assert.equal(ticket.state,"dining");
        assert.equal(ticket.created_at-arrived,120_000);
        assert.equal(ticket.due_at-ticket.created_at,75_000);
      }
    }
  }
});

test("rush changes arrivals and rewards while every table gets the same service clock",t=>{
  const {db,live,shift,market,row,send,wallet}=fixture(t);
  const earlier=market(), seated=row().parties[0].id;
  assert.equal(row().shift.service.arrivalSeconds,12);
  t.mock.timers.tick(10_000);
  assert.equal(row().shift.service.arrivalSeconds,6);
  assert.equal(market().budget,Math.round(earlier.budget*1.35));
  assert.equal(market().used,0);
  const arrival=live.allocateCustomers(region,1);
  assert.equal(market().used,1);
  assert.equal(market().remaining,market().budget-1);
  for(const [party,rush] of [[seated,false],[arrival.party,true]]){
    db.prepare("UPDATE parties SET special_guest='regular' WHERE id=?").run(party);
    const ticket=live.createTask(shift,"server-seat-order",party,null,{guestChallenge:true});
    const current=()=>row().tasks.find(a=>a.id===ticket);
    const entry=current();
    assert.equal(entry.context.rush,rush);
    assert.equal(entry.dueAt-entry.createdAt,75_000);
    send("task.claim",{taskId:ticket,visual:true});
    const prior=wallet();
    for(let phase=0;phase<entry.phaseCount;phase++){
      const step=send("task.action",{taskId:ticket,phase,inputs:visualAnswer(current().challenge)});
      assert.equal(step.success,true);
      assert.equal(step.focusBonus,rush?0:2);
    }
    assert.equal(wallet(),prior,"hourly wages settle on clock-out even during the rush");
    db.prepare("UPDATE restaurants SET rating=1 WHERE id=(SELECT restaurant_id FROM service_shifts WHERE id=?)").run(shift);
    live.finalizeReview(party);
    const receipt=db.prepare("SELECT rv.rating AS stars,r.rating AS reputation FROM restaurant_reviews rv JOIN restaurants r ON r.id=rv.restaurant_id WHERE rv.party_id=?").get(party);
    assert.equal(receipt.reputation,nextReputation(1,receipt.stars,rush));
  }
});

test("base revenue follows served covers, including mixed services, and focus carries more rating risk",()=>{
  assert.equal(checkPremium(10000,0,0),0);
  assert.equal(checkPremium(10000,8,0),0);
  assert.equal(checkPremium(10000,8,2),125);
  assert.equal(checkPremium(10000,8,8),500);
  assert.equal(nextReputation(4,1,true),3.7);
  assert.equal(nextReputation(4,1,false),3.55);
  assert.equal(nextReputation(2,5,true),2.1);
  assert.equal(nextReputation(2,5,false),2.15);
});

test("the server pulses once per region and doubles the checks as local dinner begins",t=>{
  const {live}=fixture(t);
  const pulses=[];
  live.allocateCustomers=(id)=>{pulses.push([id,Date.now()]);return null};
  const begin=Date.now();
  for(let i=0;i<23;++i){
    t.mock.timers.tick(1000);
    live.tick();
  }
  // Started at 16:59:50. The quiet service skips :54, then dinner
  // admits an attempt at :00, :06 and :12, even on a long-running shift.
  assert.deepEqual(pulses, [10,16,22].map(seconds=>[region,begin+seconds*1000]));
});

test("the shift ledger pays dinner premium only on the served fraction of the regular check",t=>{
  const {db,live,id,shift,market}=fixture(t);
  db.prepare("UPDATE parties SET departed_at=?,state='departed' WHERE service_shift_id=?").run(Date.now(),shift);
  t.mock.timers.tick(10_000);
  const dinner=live.allocateCustomers(region,1);
  assert.equal(dinner.restaurant,id);
  db.prepare("UPDATE parties SET departed_at=?,state='departed' WHERE id=?").run(Date.now(),dinner.party);
  const unfinished=live.allocateCustomers(region,1);
  assert.ok(unfinished);
  const covers=Number(db.prepare("SELECT SUM(size) AS n FROM parties WHERE service_shift_id=? AND departed_at IS NOT NULL").get(shift).n);
  const demand=live.listWorld().countries.flatMap(c=>c.regions).find(r=>r.id===region).demand;
  const modifier=getFurnitureEffects(db,reg,id).serviceModifiers.revenue;
  const normal=Math.round(covers*(1700+11*demand)*(.75+55/200)*Math.min(1.3,Math.max(.75,1+modifier/100)));
  assert.equal(market().used,2);
  live.settleShift(shift);
  const receipt=db.prepare("SELECT amount_cents amount FROM ledger_entries WHERE reference_id=? AND category='shift-revenue'").get(shift);
  assert.equal(receipt.amount,normal+Math.round(normal*.05/covers));
});

test("a starter hour can fund service in both periods, but a slow shift may need reserves for debt",()=>{
  // Fixed Mid-Atlantic sample so Monday listings and seasonal events cannot
  // change the comparison. No upgrades, extra sales, incidents or overtime.
  const sample={liveService:true,hours:1,demand:86,costIndex:79,supplyPressure:29+2/3,revenueBonus:0};
  const cleaning=4593,principal=25000;
  const net=(rush,quality,covers)=>{
    const base=operatingResult({...sample,quality,covers});
    return base.revenue+checkPremium(base.revenue,covers,rush?covers:0)-base.operatingCost-cleaning;
  };
  for(const [rush,service,financed] of [[false,20,34],[true,19,32]]){
    assert.ok(net(rush,80,service-1)<0 && net(rush,80,service)>=0);
    assert.ok(net(rush,80,financed-1)<principal && net(rush,80,financed)>=principal);
    assert.ok(net(rush,80,25)>0 && net(rush,80,25)<principal);
    assert.ok(net(rush,90,31)>=principal);
  }
  // Additional labor starts at cover 45. A larger crowd cannot compensate
  // for poor execution indefinitely, even with the dinner check premium.
  for(const [rush,quality] of [[false,73],[true,65]]){
    assert.ok(net(rush,quality,144)<net(rush,quality,44));
    assert.ok(net(rush,quality+1,144)>net(rush,quality+1,44));
  }
});

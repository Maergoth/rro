import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {world,headless} from "./alpha-career-world.mjs";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {propertyCards} from "../dist/server/market-card.js";
import {equipmentShop} from "../dist/server/equipment.js";
import {foundRestaurant,getLayout,placeObject} from "../dist/server/layout-service.js";
import {DEFAULT_RATES,hourlyPay,lastPay,setWages} from "../dist/server/payroll.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {changeHousing,chooseStartingHome,housingSummary,housingOptions,settleHousing} from "../dist/server/housing.js";
import {purchaseInventoryItem,equipInventoryItem} from "../dist/server/inventory-service.js";
import {gearForAction} from "../dist/server/gear-stats.js";
import {personalUpkeep} from "../dist/server/personal-upkeep.js";
import {closeMonths} from "../dist/server/career.js";
import {schedule} from "../dist/server/operations.js";
import {orderProteins} from "../dist/server/protein-stock.js";
import {setMenu} from "../dist/server/menu.js";
import {setNpcStaff} from "../dist/server/npc-staff.js";
import {batchChallenge} from "../dist/server/visual-tasks.js";
import {prepIngredient} from "../dist/server/pantry.js";
import {visualAnswer} from "./visual-inputs.mjs";
import {PREP_MS} from "../dist/server/shift-prep.js";

const reg=loadContent(),regionId="us-mid-atlantic",minute=60_000,hour=60*minute,day=24*hour;
function player(db,username){
  const credentials={login:username,password:randomUUID()};
  return {...signup(db,reg,{username,email:username+"@example.invalid",displayName:username,password:credentials.password}),credentials};
}
const cash=(db,id)=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents;

function fixedArrivals(t,db,live,rooms){
  const limit=db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?");
  for(const {shift} of rooms)limit.run(0,shift);
  const step=ms=>{
    t.mock.timers.tick(ms);
    for(const {account,shift} of rooms)live.heartbeat(account,shift);
  };
  step(PREP_MS);
  live.advancePrep(Date.now());
  for(const {shift,parties} of rooms){
    limit.run(8,shift);
    for(const n of parties)assert.ok(live.createParty(shift,"npc",null,n));
    limit.run(0,shift);
  }
  return step;
}

const address={regionId,area:"suburb"};
const studio=db=>housingOptions(db).listings.find(row=>row.regionId===regionId&&row.area===address.area&&row.id==="studio").rentCents;
const bike={bike:true}, family={action:"family",...address};
function worker(db,name,car=bike,home=family){
  const profile=player(db,name),id=profile.account.characterId;
  train(db,reg,id,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("stamina")},"test61");
  buyStartingCar(db,reg,id,car);
  if(home.action==="family")chooseStartingHome(db,id,home);
  else {
    db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(home.regionId,id);
    changeHousing(db,id,{...home,version:0,expectedCents:-home.expectedCents});
  }
  return {...profile,id};
}

function cafe(db,withBar=false){
  const {account:owner,sessionToken}=player(db,"Briar");
  const house=foundRestaurant(db,reg,owner,{name:"Briar Hill",regionId,finance:true}).id;
  if(withBar){
    const well=equipmentShop(db,reg,house).offers.find(o=>o.definitionId==="bar-well"&&o.rank===1);
    placeObject(db,reg,owner,house,{...well,x:0,y:7,rotation:0});
    assert.equal(getLayout(db,reg,house).openingChecklist.items.find(i=>i.id==="bar").have,1);
  }
  return {house,owner,sessionToken};
}

async function hire(api,person,house,roleId){
  const {employment}=await api("restaurants/"+house+"/apply",{roleId},201,person.sessionToken);
  assert.equal(employment.restaurantId,house);
  assert.equal(employment.roleId,roleId);
}

test("PAY-02 · every base duty can buy and wear useful gear on its first paycheck from zero",async t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const {db,live,api}=await world(t,reg);
  const {house,owner}=cafe(db,true);
  const roles=reg.content.roles.filter(r=>r.kind==="base").map(r=>r.id);
  assert.deepEqual([...roles].sort(),Object.keys(DEFAULT_RATES).sort());
  const crew=[];
  for(const roleId of roles){
    const person=worker(db,"Worker"+crew.length),{id}=person;
    await hire(api,person,house,roleId);
    db.prepare("UPDATE characters SET cash_cents=0 WHERE id=?").run(id);
    const {items}=await api("character/inventory/catalog",undefined,200,person.sessionToken);
    const slots=reg.content.roleEquipment.roleSlots[roleId];
    const item=items.filter(e=>e.kind==="equipment"&&e.requiredRoleLevel===1&&e.priceCents>0&&
      !e.lootOnly&&!e.restaurantOnly&&e.allowedRoleIds.includes(roleId)&&e.equipSlots.some(s=>slots.includes(s))&&
      Object.values(e.roleStats[roleId]).some(value=>value>0)).sort((a,b)=>a.priceCents-b.priceCents)[0];
    assert.ok(item,roleId);
    const rate=DEFAULT_RATES[roleId];
    const takeHome=m=>{const wage=hourlyPay(rate,m*minute);return wage-Math.round(wage*.02)};
    const minutes=Array.from({length:60},(_,i)=>i+1).find(m=>takeHome(m)>=item.priceCents);
    assert.ok(minutes&&takeHome(minutes-1)<item.priceCents);
    crew.push({...person,roleId,rate,minutes,net:takeHome(minutes),item,slotId:item.equipSlots.find(s=>slots.includes(s))});
  }
  const shift=live.openShift(house,owner).id;
  for(const {account,roleId,rate} of crew)live.join(account,shift,{roleId,expectedHourlyCents:rate});
  for(let m=1;crew.some(p=>p.minutes>=m);m++){
    t.mock.timers.tick(minute);
    for(const {account,minutes} of crew)if(minutes>=m)live.heartbeat(account,shift);
    for(const {id,account,roleId,minutes,net,item,slotId,rate} of crew.filter(p=>p.minutes===m)){
      assert.equal(cash(db,id),0);
      live.leave(account,shift);
      const pay=lastPay(db,shift,id);
      assert.equal(pay.wagesCents,hourlyPay(rate,minutes*minute));
      assert.equal(pay.tipCents,0);
      assert.equal(pay.wagesCents-pay.familyContributionCents,net);
      assert.equal(cash(db,id),net);
      const order={itemId:item.id,roleId,expectedPriceCents:item.priceCents};
      purchaseInventoryItem(db,reg,account,order);
      assert.deepEqual(gearForAction(db,reg,id,roleId).stats,{});
      equipInventoryItem(db,reg,account,{...order,slotId});
      assert.deepEqual(gearForAction(db,reg,id,roleId).stats,item.roleStats[roleId]);
      assert.equal(cash(db,id),net-item.priceCents);
      assert.equal(personalUpkeep(db,reg,id).totalCents,item.monthlyCents);
      t.diagnostic([roleId,item.id,minutes,pay.wagesCents,net,cash(db,id)].join(" "));
    }
  }
});

test("PAY-02 · two six-shift budgets and recovery from a missed installment",async t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,1,4)});
  const {db,live,api}=await world(t,reg),rent=studio(db);
  const {house,owner}=cafe(db);
  const junior=worker(db,"Junior");
  const lead=worker(db,"Lead",{sku:"boardwalk-surf-wagon-00",financing:"loan"},
    {...address,action:"rent",listingId:"studio",expectedCents:rent});
  // A senior's wage is the owner's published rate, never a hidden level multiplier.
  db.prepare("UPDATE role_progress SET level=9,xp=800 WHERE character_id=? AND role_id='chef'").run(lead.id);
  setWages(db,house,owner.characterId,{rates:{chef:5000}});
  await hire(api,junior,house,"server");
  await hire(api,lead,house,"chef");
  const lease=()=>db.prepare("SELECT balance,payment FROM vehicle_contracts WHERE character_id=?").get(lead.id);
  const statement=()=>personalUpkeep(db,reg,lead.id).last;
  const {balance,payment}=lease();
  const gear=personalUpkeep(db,reg,lead.id).totalCents-payment;
  assert.ok(gear>0 && payment>0 && rent>0);
  const run=()=>{
    const shift=live.openShift(house,owner).id;
    live.join(junior.account,shift,{roleId:"server",expectedHourlyCents:1500});
    live.join(lead.account,shift,{roleId:"chef",expectedHourlyCents:5000});
    t.mock.timers.tick(55*minute);
    live.leave(junior.account,shift);
    live.leave(lead.account,shift);
    assert.equal(lastPay(db,shift,junior.id).wagesCents,1375);
    assert.equal(lastPay(db,shift,lead.id).wagesCents,4583);
    t.mock.timers.tick(60*minute);
    live.tick();
    assert.equal(live.shiftSummary(shift).state,"closed");
    t.mock.timers.tick(10*minute);
  };
  // Only the change after the initial deposit, first rent and car down payment counts.
  const from=person=>cash(db,person.id),a=from(junior),b=from(lead);
  for(let i=0;i<6;i++)run();
  function month(month){
    t.mock.timers.setTime(Date.UTC(2027,month,1,16));
    settleHousing(db);
    closeMonths(db,reg);
    closeMonths(db,reg);
  }
  month(4);
  assert.equal(from(junior)-a,6*(1375-28));
  assert.equal(from(lead)-b,6*4583-4*rent-gear-payment);
  assert.equal(statement().shortfallCents,0);
  assert.equal(lease().balance,balance-payment);
  assert.ok(from(lead)-b>from(junior)-a);
  t.diagnostic(JSON.stringify({starter:from(junior)-a,lead:from(lead)-b,rent,gear,payment}));
  // Simulate running out of cash. The contract must still be payable after losing the lease.
  db.prepare("UPDATE characters SET cash_cents=0 WHERE id=?").run(lead.id);
  month(5);
  assert.equal(from(lead),0);
  assert.equal(housingSummary(db,lead.id),null);
  assert.equal(statement().shortfallCents,gear+payment);
  assert.equal(lease().balance,balance-payment);
  await api("auth/login",lead.credentials);
  await api("bootstrap");
  const market=await api("housing?regionId="+regionId+"&city=true");
  assert.equal(market.familyRate,2);
  const move={action:"family",regionId,area:"suburb",version:market.version};
  const moved=await api("housing",move);
  assert.equal(moved.cashCents,0);
  await api("housing",move,409);
  await api("housing",{...move,version:moved.version},409);
  const start=await api("city",{action:"start",regionId,home:true});
  const [x,z]=moved.home.parcel.sign;
  await api("city",{action:"presence",regionId,revision:start.revision,mode:"foot",x,z,y:start.spawn.y,yaw:start.spawn.yaw});
  await api("housing/visits",{action:"enter",ownerId:lead.id});
  assert.equal(housingSummary(db,lead.id).tenure,"family");
  await api("housing/visits",{action:"leave",ownerId:lead.id});
  run();
  run();
  const saved=from(lead);
  month(6);
  assert.equal(statement().shortfallCents,0);
  assert.equal(from(lead),saved-gear-payment);
  assert.equal(lease().balance,balance-2*payment);
  assert.ok(from(lead)>rent);
});

test("PAY-03 · the owner can reconcile two identical small services with and without staffing",async t=>{
  const noon=Date.UTC(2027,3,16,16);
  t.mock.timers.enable({apis:["Date"],now:noon});
  async function service(enabled){
    t.mock.timers.setTime(noon);
    const {db,live,api}=await world(t,reg);
    const {house,owner,sessionToken}=cafe(db);
    const outsider=worker(db,"Outsider");
    const computer=(token=sessionToken,status=200)=>api("restaurant/computer",{restaurantId:house},status,token);
    const id=owner.characterId,stock=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house).treasury_cents;
    setMenu(db,house,id,{mains:["house"],drinks:["soda"],pricing:"premium",bulk:false});
    setWages(db,house,id,{rates:{server:1600}});
    setNpcStaff(db,house,id,{enabled});
    assert.throws(()=>setNpcStaff(db,house,outsider.id,{enabled:!enabled}),{status:403});
    assert.throws(()=>setWages(db,house,outsider.id,{rates:{server:2000}}),{status:403});
    await computer(outsider.sessionToken,403);
    assert.deepEqual((await computer()).reports,[]);
    const opening=stock(),shift=live.openShift(house,owner).id;
    live.join(owner,shift,{kind:"employee",roleId:"manager"});
    const purchase=orderProteins(db,house,id,{requestId:randomUUID(),firstOrder:true,
      items:[{protein:"patty",portions:40},{ingredient:"tomato",whole:2},
        ...["tomato","onion","basil","cheese"].map(ingredient=>({ingredient,portions:30}))]});
    // One crooked stroke wastes one portion of a five-portion pack. It was paid for at delivery.
    const inputs=visualAnswer(batchChallenge(shift,"Tomato"));
    inputs[1]=0;
    const cut=prepIngredient(db,house,shift,id,{runId:randomUUID(),ingredient:"tomato",inputs},Date.now());
    assert.equal(cut.trim,1);
    // Finish both packs before service. Otherwise the cook can slice the
    // second pack to order with a different skill level in the staffed run.
    const rest=prepIngredient(db,house,shift,id,{runId:randomUUID(),ingredient:"tomato",
      inputs:visualAnswer(batchChallenge(shift,"Tomato"))},Date.now());
    assert.equal(rest.trim,0);
    assert.equal(rest.portions+cut.portions,9);
    assert.equal(db.prepare("SELECT COUNT(*) n FROM ingredient_lots WHERE restaurant_id=? AND whole=1").get(house).n,0);
    // Control demand only. Leave service, cleanup, pay, reviews and cash posting to the simulation.
    const step=fixedArrivals(t,db,live,[{shift,account:owner,parties:[2,2]}]);
    // Run service at its real cadence. A two-second time jump advances
    // deadlines twice as fast as staff can perform one tick of work.
    const stillDining=db.prepare("SELECT 1 FROM parties WHERE service_shift_id=? AND departed_at IS NULL LIMIT 1");
    const runUntil=(end,present)=>{
      while(Date.now()<end){
        const advance=stillDining.get(shift)?Math.min(1000,end-Date.now()):end-Date.now();
        if(present)step(advance);
        else t.mock.timers.tick(advance);
        live.tick();
      }
    };
    runUntil(Date.now()+48*minute,true);
    assert.deepEqual((await computer()).reports,[]);
    live.leave(owner,shift);
    assert.deepEqual((await computer()).reports,[]);
    // The manager can clock out before a slow table has settled. Continue
    // the remaining tickets during the handoff before reading the report.
    runUntil(Date.now()+60*minute,false);
    const result=await computer(),[report]=result.reports;
    assert.equal(result.reports.length,1);
    assert.equal(report.npcStaff,enabled);
    const posted=db.prepare("SELECT category,amount_cents FROM ledger_entries WHERE reference_type='shift' AND reference_id=?").all(shift);
    const ledger=category=>posted.filter(e=>e.category===category).reduce((sum,e)=>sum+e.amount_cents,0);
    const covers=db.prepare("SELECT total(size) n FROM parties WHERE service_shift_id=? AND departed_at IS NOT NULL").get(shift).n;
    assert.equal(report.covers,covers);
    assert.equal(report.openingCents,opening);
    assert.equal(report.duringCents,-purchase.receipt.subtotalCents);
    assert.equal(report.salesCents,ledger("shift-revenue"));
    assert.equal(report.staffCents,0-ledger("staff-wages")-ledger("closing-labor"));
    assert.equal(report.staffCents,lastPay(db,shift,id).wagesCents);
    assert.equal(report.npcCents,0-ledger("npc-wages"));
    assert.equal(report.reliefCents,0-ledger("closing-relief"));
    assert.equal(report.loanCents,0-ledger("loan-payment"));
    assert.equal(report.wastePortions,1);
    assert.equal(report.wasteCents,20);
    const labor=report.staffCents+report.npcCents+report.reliefCents;
    assert.equal(report.closingCents,opening+report.duringCents+report.salesCents-labor-report.otherCents-report.loanCents);
    assert.equal(report.closingCents,stock());
    assert.equal(report.serviceCents,report.salesCents-labor-report.otherCents-report.prepaidCents-report.recoveryCents);
    live.closeShift(shift);
    assert.equal(stock(),report.closingCents);
    t.mock.timers.tick(day);
    live.updateCalendar();
    const [daily]=schedule(db,house).recent;
    assert.equal(daily.covers,covers);
    assert.equal(daily.revenue,report.salesCents);
    assert.equal(daily.expenses,labor+report.otherCents+report.loanCents);
    assert.deepEqual((await computer()).reports,[report]);
    t.diagnostic(JSON.stringify(report));
    return result;
  }
  const solo=await service(false),full=await service(true);
  const [a]=solo.reports,[b]=full.reports;
  assert.equal(a.covers,0);
  assert.equal(a.npcCents,0);
  assert.ok(a.serviceCents<0&&a.closingCents<a.openingCents);
  assert.ok(b.covers>0&&b.salesCents>0&&b.npcCents>0);
  const reports={statements:[solo,full]};
  if(process.env.RRO_REPORT_REPLAY)writeFileSync(process.env.RRO_REPORT_REPLAY,JSON.stringify(reports));
  await headless(t,"read both owner reports and return to transactions",reports,"Verified both owner reports");
});

test("PAY-04 · an employer fails after repeated service, saves wages and gear, and frees the worker to reapply",async t=>{
  const noon=Date.UTC(2027,3,29,16);
  t.mock.timers.enable({apis:["Date"],now:noon});
  const folder=mkdtempSync(join(tmpdir(),"rro-payroll-")),file=join(folder,"market.sqlite");
  let game;
  t.after(async()=>{await game?.close();rmSync(folder,{recursive:true,force:true,maxRetries:5})});
  game=await world(t,reg,file);
  const {db,live,api}=game;
  const available=live.listRestaurants(regionId).filter(r=>r.isNpc&&r.jobOpenings?.includes("server"));
  const struggling=available.find(r=>r.seats===32),healthy=available.find(r=>r.jobOpenings.includes("bartender"));
  assert.notEqual(struggling.id,healthy.id);
  const server=worker(db,"River"),bartender=worker(db,"Lark");
  await hire(api,server,struggling.id,"server");
  await hire(api,bartender,healthy.id,"bartender");
  const pen={roleId:"server",itemId:"server-click-pen"};
  purchaseInventoryItem(db,reg,server.account,pen);
  equipInventoryItem(db,reg,server.account,{...pen,slotId:"server-order"});
  const opening=cash(db,server.id);
  // A struggling restaurant still above all three automatic closure thresholds.
  db.prepare("UPDATE restaurants SET treasury_cents=-200000,rating=2.5 WHERE id=?").run(struggling.id);
  const state=venue=>db.prepare("SELECT status,treasury_cents cash FROM restaurants WHERE id=?").get(venue.id);
  const sales=(which,venue)=>propertyCards(which,reg,regionId,80,Date.now()).get(venue.id).sales;
  const joinShift=(venue,person,roleId,parties)=>{
    const shift=live.openShift(venue.id,person.account).id;
    live.join(person.account,shift,{roleId});
    return {shift,account:person.account,parties};
  };
  const receipts=[];
  for(let date=0;date<2;date++){
    t.mock.timers.setTime(noon+date*day);
    live.updateCalendar();
    const quiet=joinShift(struggling,server,"server",[]);
    const busy=joinShift(healthy,bartender,"bartender",[2,2,2]);
    const step=fixedArrivals(t,db,live,[quiet,busy]);
    for(let s=0;s<45*60;s+=4){
      step(4000);
      live.tick();
      if(s===1200)for(const {account,shift} of [quiet,busy])
        live.join(account,shift,{kind:"employee",resume:true});
    }
    for(const {account,shift} of [quiet,busy]){
      live.leave(account,shift);
      live.closeShift(shift);
      assert.equal(db.prepare("SELECT COUNT(*) n FROM ledger_entries WHERE reference_id=? AND category='shift-revenue'").get(shift).n,1);
    }
    const receipt=lastPay(db,quiet.shift,server.id);
    assert.equal(receipt.workedMs,50*minute);
    assert.equal(receipt.wagesCents,1250);
    assert.equal(cash(db,server.id),opening+(date+1)*1225);
    const salesCents=db.prepare("SELECT amount_cents value FROM ledger_entries WHERE category='shift-revenue' AND reference_id=?").get(busy.shift).value;
    receipts.push(salesCents);
    assert.equal(sales(db,healthy),receipts.reduce((sum,n)=>sum+n,0));
    live.runNpcEcology();
    t.diagnostic(JSON.stringify({date,salesCents,struggling:state(struggling),healthy:state(healthy)}));
    assert.equal(state(struggling).status,date?"failed":"active");
    assert.equal(state(healthy).status,"active");
    assert.ok(state(healthy).cash>0);
  }
  assert.ok(receipts.some(n=>n>0));
  const career=()=>api("bootstrap",undefined,200,server.sessionToken);
  const lost=await career();
  assert.equal(lost.employment,null);
  assert.equal(lost.employerClosure.restaurantName,struggling.name);
  assert.match(lost.employerClosure.reason,/2,500/);
  const savedGear=gearForAction(db,reg,server.id,"server").stats;
  assert.deepEqual(savedGear,{intellect:7.5});
  const due=personalUpkeep(db,reg,server.id).projectedCents;
  assert.ok(due>0);
  const total=sales(db,healthy);
  await game.close();
  t.mock.timers.setTime(noon+2*day);
  game=await world(t,reg,file);
  const reopened=game.db;
  game.live.updateCalendar();
  await game.api("auth/login",server.credentials);
  const may=await game.api("bootstrap");
  assert.equal(may.employment,null);
  assert.equal(may.employerClosure.reason,lost.employerClosure.reason);
  assert.equal(may.character.cashCents,opening+2450-due);
  assert.equal(sales(reopened,healthy),total);
  const workerBonus=()=>reopened.prepare("SELECT SUM(gross-contribution) net FROM daily_dividends WHERE worker=?").get(bartender.id).net;
  const bonus=workerBonus();
  assert.ok(bonus>0);
  const rehire=await game.api("restaurants/"+healthy.id+"/apply",{roleId:"server"},201);
  assert.equal(rehire.employment.restaurantId,healthy.id);
  assert.equal((await game.api("bootstrap")).employerClosure,null);
  const shift=game.live.openShift(healthy.id,server.account).id;
  game.live.join(server.account,shift,{roleId:"server"});
  t.mock.timers.tick(minute);
  game.live.leave(server.account,shift);
  assert.equal(lastPay(reopened,shift,server.id).wagesCents,25);
  assert.equal(cash(reopened,server.id),opening+2450-due+24);
  assert.deepEqual(gearForAction(reopened,reg,server.id,"server").stats,savedGear);
  game.live.updateCalendar();
  assert.equal(workerBonus(),bonus);
  assert.equal(sales(reopened,healthy),total);
  t.diagnostic(JSON.stringify({opening,earned:2450,due,rehireBalance:cash(reopened,server.id),total,bonus}));
});

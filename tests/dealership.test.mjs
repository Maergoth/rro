import assert from "node:assert/strict";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {closeMonths} from "../dist/server/career.js";
import {commuteBonus,startCommute} from "../dist/server/commute-xp.js";
import {commute} from "../dist/server/commute.js";
import {streetPlayer,streetPresence} from "../dist/server/street-presence.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {lineup} from "../dist/server/dealership.js";
import {floodedRoad,openWater} from "../dist/server/district-lots.js";
import {personalCosts,personalUpkeep} from "../dist/server/personal-upkeep.js";
import {monthBounds,prorate} from "../dist/server/proration.js";
import {garage} from "../dist/server/supplier.js";

const reg=loadContent();
const pickupRegion="us-mid-atlantic";
const period=2027*12+1;
const {start,end}=monthBounds(period);
const rotation=6*3600_000;
const cash=150_000_000;

function fixture(t){
  t.mock.timers.enable({apis:["Date"],now:start});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"test_garage",email:"cars@example.invalid",
    displayName:"Driver",password:"Restaurant2026!"});
  const id=account.characterId;
  const fund=amount=>db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(amount,id);
  fund(cash);
  const request=body=>garage(db,reg,account,body);
  const view=()=>request({action:"view"});
  const purchase=(offer,overrides={})=>({action:"buy",pickupRegion,revision:view().revision,
    financing:"cash",sku:offer.sku,priceCents:offer.priceCents,monthlyCents:offer.monthlyCents,...overrides});
  const parked=sku=>db.prepare("SELECT * FROM street_parking WHERE character_id=? AND sku=?").get(id,sku);
  const at=ms=>t.mock.timers.setTime(ms);
  const close=months=>{
    at(monthBounds(period+months).start);
    closeMonths(db,reg);
    return personalUpkeep(db,reg,id);
  };
  return {db,id,request,view,purchase,fund,parked,at,close};
}

function findEdition(rank){
  for(let now=start;now<end-rotation;now+=rotation){
    const car=lineup(reg,now,0).offers.find(v=>v.rarity===rank);
    if(car)return {car,now};
  }
  assert.fail("No "+rank+" cars in the February fixture");
}

test("one stable offer per model per delivery, with real rank bonuses, varied speeds and unchanged cash discounts",()=>{
  const catalog=reg.supplies.filter(i=>i.bay==="personal");
  const seen=new Set();
  const speeds=new Set();
  const ranks=["Standard","Standard","Rare","Rare","Epic","Legendary"];
  for(let n=0;n<720;n++){
    const stock=lineup(reg,n*rotation,0);
    assert.equal(stock.revision,n);
    assert.equal(stock.refreshAt,(n+1)*rotation);
    assert.equal(stock.offers.length,12);
    for(const model of catalog){
      const matches=stock.offers.filter(o=>model.variants.some(v=>v.key===o.sku));
      assert.equal(matches.length,1);
      const car=matches[0],index=model.variants.findIndex(v=>v.key===car.sku);
      const variant=model.variants[index];
      seen.add(car.sku);
      speeds.add(car.maxMph);
      assert.match(model.name,/^.+ - .+$/);
      assert.equal(car.rarity,ranks[index]);
      assert.equal(car.maxMph,variant.stats.maxMph);
      assert.equal(car.priceCents,variant.priceCents);
      assert.equal(car.xpPercent,variant.stats.xpPercent+[0,0,1,1,2,4][index]);
      assert.equal(car.monthlyCents,Math.round(variant.stats.monthlyCents*[1,1,.95,.95,.85,.70][index]));
      assert.equal(!!car.perk,index>1);
    }
  }
  assert.equal(seen.size,72);
  assert.ok(speeds.size>=4);
  const opening=lineup(reg,start,0);
  assert.deepEqual(lineup(reg,opening.refreshAt-1,0),opening);
  assert.notDeepEqual(lineup(reg,opening.refreshAt,0).offers,opening.offers);
  const discounted=lineup(reg,start,7);
  assert.deepEqual(discounted.offers,opening.offers.map(v=>({...v,priceCents:Math.round(v.priceCents*.93)})));
});

test("paint varies independently across every model and trim and stays with the purchased car",t=>{
  const paints=new Map(),models=new Map();
  for(let i=0;i<1800;i++){
    for(const {sku,paintSeed} of lineup(reg,i*rotation,0).offers){
      assert.ok(Number.isInteger(paintSeed)&&paintSeed>0&&paintSeed<=65535);
      const slot=(paintSeed-1)%32;
      const model=sku.slice(0,-3);
      if(!paints.has(sku))paints.set(sku,new Set());
      if(!models.has(model))models.set(model,new Set());
      paints.get(sku).add(slot);
      models.get(model).add(slot);
    }
  }
  assert.equal(paints.size,72);
  for(const [sku,slots] of paints)assert.ok(slots.size>1,sku);
  for(const [model,slots] of models)assert.equal(slots.size,32,model);
  const {request,view,purchase,at}=fixture(t);
  const [car]=view().offers;
  const bought=request(purchase(car,{paintSeed:0,financing:"loan"}));
  assert.equal(bought.items.find(o=>o.bay).paintSeed,car.paintSeed);
  for(let i=1;i<100;i++){
    const next=start+i*rotation;
    const replacement=lineup(reg,next,0).offers.find(o=>o.sku===car.sku);
    if(!replacement||replacement.paintSeed%32===car.paintSeed%32)continue;
    at(next);
    const stock=view();
    assert.equal(stock.offers.find(o=>o.sku===car.sku).paintSeed,replacement.paintSeed);
    assert.equal(stock.items.find(o=>o.sku===car.sku).paintSeed,car.paintSeed);
    return;
  }
  assert.fail("Expected this model to return in another color");
});

test("limited Altair paint editions stay separately collectible at quoted prices through stock turnover",t=>{
  const {request,view,purchase,parked,at}=fixture(t);
  const targets=new Map();
  for(const model of ["vesper-wedge-supercar","zenith-track-special"]){
    targets.set(model+"-20","Epic");
    targets.set(model+"-21","Legendary");
  }
  const acquired=new Set();
  let balance=cash;
  for(let i=0;i<1460&&acquired.size<targets.size;i++){
    const now=start+i*rotation;
    for(const car of lineup(reg,now,0).offers){
      if(!targets.has(car.sku)||acquired.has(car.sku))continue;
      at(now);
      assert.equal(car.rarity,targets.get(car.sku));
      const result=request(purchase(car));
      balance-=car.priceCents;
      assert.equal(result.cash,balance);
      assert.equal(result.items.find(v=>v.bay)?.sku,car.sku);
      assert.equal(parked(car.sku).sku,car.sku);
      acquired.add(car.sku);
    }
  }
  assert.equal(acquired.size,targets.size);
  at(view().refreshAt);
  const saved=view();
  assert.deepEqual(new Map(saved.items.map(v=>[v.sku,v.rarity])),targets);
  for(const sku of targets.keys()){
    const selected=request({action:"select",sku,pickupRegion});
    assert.equal(selected.items.find(v=>v.bay)?.sku,sku);
    assert.equal(selected.cash,balance);
  }
});

test("stale revisions, changed prices, unlisted trims and invalid payment choices never debit the wallet",t=>{
  const {at,request,view,purchase}=fixture(t);
  const stock=view();
  const body=purchase(stock.offers[0]);
  const unlisted=reg.supplies.find(v=>v.bay==="personal").variants.find(v=>v.key!==body.sku);
  for(const override of [{sku:unlisted.key},{revision:stock.revision+1},{monthlyCents:0},{priceCents:1}]){
    assert.throws(()=>request({...body,...override}),{status:409});
  }
  assert.throws(()=>request({...body,financing:"defer"}),{status:400});
  assert.deepEqual(view(),stock);
  at(stock.refreshAt);
  assert.equal(view().revision,stock.revision+1);
  assert.throws(()=>request(body),{status:409});
  assert.equal(view().cash,cash);
  assert.deepEqual(view().items,[]);
});

test("the selected edition sets first-hour XP and the shift keeps it after switching cars and stock turnover",t=>{
  const {db,id,request,view,purchase,at}=fixture(t);
  const {now,car}=findEdition("Legendary");
  at(now);
  const first=request(purchase(car));
  const vehicle=first.items[0];
  assert.equal(vehicle.rarity,car.rarity);
  assert.equal(vehicle.maxMph,car.maxMph);
  assert.equal(vehicle.xpPercent,car.xpPercent);
  assert.equal(vehicle.baseCents,car.monthlyCents);
  assert.equal(first.cash,cash-car.priceCents);
  const shift=key=>db.prepare(`INSERT INTO service_shifts (id,restaurant_id,state,opened_at,closes_at)
    SELECT ?,id,'open',?,? FROM restaurants LIMIT 1`).run(key,now,now+7200_000);
  shift("today");
  assert.equal(startCommute(db,reg,"today",id,now).percent,car.xpPercent);
  const second=view().offers.find(v=>v.rarity==="Standard"&&v.xpPercent!==car.xpPercent);
  request(purchase(second));
  assert.equal(startCommute(db,reg,"today",id,now+15).percent,car.xpPercent);
  assert.equal(commuteBonus(db,"today",id,100,now+100),car.xpPercent);
  assert.equal(commuteBonus(db,"today",id,100,now+3600_000),0);
  db.prepare("UPDATE service_shifts SET state='closed' WHERE id='today'").run();
  shift("tomorrow");
  assert.equal(startCommute(db,reg,"tomorrow",id,now).percent,second.xpPercent);
  at(first.refreshAt+rotation);
  assert.equal(view().items.filter(v=>v.bay).length,1);
  const switched=request({action:"select",pickupRegion,sku:car.sku});
  assert.deepEqual(switched.items.find(v=>v.bay),vehicle);
  assert.equal(switched.cash,first.cash-second.priceCents);
});

test("a mid-month loan bills one whole installment plus prorated maintenance and expires after exactly 24 payments",t=>{
  const {view,purchase,request,at,close}=fixture(t);
  const when=start+(end-start)/2;
  at(when);
  const car=view().offers.find(v=>v.priceCents<1_500_000);
  const down=Math.ceil(car.priceCents/10),payment=Math.ceil((car.priceCents-down)*108/2400);
  const financed=request(purchase(car,{financing:"loan",down:0,paymentCents:1}));
  const item=financed.items[0];
  assert.equal(financed.cash,cash-down);
  assert.equal(item.monthlyCents,car.monthlyCents+payment);
  assert.equal(item.payoffCents,payment*24);
  const first=close(1).last;
  assert.equal(first.billedCents,prorate(car.monthlyCents,period,when)+payment);
  assert.equal(first.items[0].paymentCents,payment);
  assert.equal(view().items[0].payoffCents,23*payment);
  close(1);
  assert.equal(view().items[0].payoffCents,23*payment);
  close(23);
  assert.equal(view().items[0].payoffCents,payment);
  close(24);
  assert.equal(view().items[0].payoffCents,0);
  assert.equal(view().items[0].paymentCents,0);
  assert.equal(view().items[0].monthlyCents,car.monthlyCents);
  assert.equal(close(25).last.billedCents,car.monthlyCents);
  assert.equal(view().cash,financed.cash-first.paidCents-23*payment-24*car.monthlyCents);
});

test("a partial month-end payment retires only the cents actually received, including the last installment",t=>{
  const {view,purchase,request,close,fund}=fixture(t);
  const car=view().offers.find(v=>v.priceCents<1_500_000);
  const loan=request(purchase(car,{financing:"loan"})).items[0];
  fund(107);
  assert.equal(close(1).last.paidCents,107);
  assert.equal(view().items[0].payoffCents,loan.payoffCents-107);
  assert.equal(close(2).last.paidCents,0);
  assert.equal(view().items[0].payoffCents,loan.payoffCents-107);
  fund(cash);
  close(25);
  assert.equal(view().items[0].paymentCents,loan.paymentCents-107);
  assert.equal(close(26).last.billedCents,loan.monthlyCents-107);
  assert.equal(view().items[0].payoffCents,0);
});

test("wear is bounded, debounces collisions, affects the real bill and can only be repaired at the dealer",t=>{
  const {db,id,view,request,purchase,at,fund,parked}=fixture(t);
  const [car,spare]=view().offers;
  request(purchase(spare));
  const receipt=request(purchase(car,{financing:"loan"}));
  const {sku}=car;
  const old=receipt.items.find(v=>v.bay);
  const hit={action:"impact",sku,mph:30};
  for(const mph of [0,-1,3.99,82,"40",Infinity,NaN])assert.throws(()=>request({...hit,mph}),{status:400});
  assert.throws(()=>request({...hit,sku:spare.sku}),{status:409});
  const damaged=request(hit);
  assert.equal(damaged.damage,6);
  assert.equal(damaged.vitals.physical,98);
  assert.equal(damaged.vitals.mental,98);
  assert.deepEqual(commute(db,id,{action:"start",regionId:pickupRegion}).vitals,damaged.vitals);
  assert.equal(damaged.wearCents,Math.round(car.monthlyCents*.06));
  assert.equal(damaged.monthlyCents,old.monthlyCents+damaged.wearCents);
  assert.equal(damaged.tradeCents,old.tradeCents-damaged.repairCents);
  assert.equal(personalCosts(db,reg,id).items.find(v=>v.id===sku).monthlyCents,damaged.monthlyCents);
  at(start+1799);
  assert.deepEqual(request(hit),damaged);
  for(let i=1;i<=3;i++){
    at(start+1800*i);
    assert.equal(request({...hit,mph:80}).damage,Math.min(6+40*i,100));
  }
  const max=view().items.find(v=>v.bay);
  assert.equal(max.wearCents,car.monthlyCents);
  const repair={action:"repair",sku,pickupRegion,repairCents:max.repairCents};
  assert.throws(()=>request({...repair,pickupShop:"car-shop-2"}),{status:409});
  assert.throws(()=>request({...repair,repairCents:damaged.repairCents}),{status:409});
  const place=parked(sku);
  db.prepare("UPDATE street_parking SET x=x+37 WHERE character_id=? AND sku=?").run(id,sku);
  assert.throws(()=>request(repair),{status:409});
  db.prepare("UPDATE street_parking SET x=? WHERE character_id=? AND sku=?").run(place.x,id,sku);
  fund(max.repairCents-1);
  assert.throws(()=>request(repair),{status:409});
  assert.equal(view().items.find(v=>v.bay).damage,100);
  fund(max.repairCents);
  const fixed=request(repair);
  assert.equal(fixed.cash,0);
  assert.ok(!fixed.pickup);
  assert.deepEqual(parked(sku),place);
  assert.deepEqual(fixed.items.find(v=>v.bay),old);
  assert.throws(()=>request(repair),{status:409});
});

test("drive-in repairs require a fresh stopped driver in the correct bay and never move saved parking",t=>{
  const {db,id,view,request,purchase,parked,at,fund}=fixture(t);
  const [car,spare]=view().offers;
  request(purchase(spare));
  const {sku}=car;
  const initial=request(purchase(car,{financing:"loan"})).items.find(v=>v.bay);
  const place=parked(sku);
  const lot=commute(db,id,{action:"start",regionId:pickupRegion}).places.filter(p=>p.kind==="dealer");
  assert.equal(lot.length,5);
  const shop=lot[2],pose={regionId:pickupRegion,x:shop.x,z:shop.z+18.5,yaw:Math.PI,
    mode:"car",vehicle:sku,stopped:true};
  const drive=(changes={},session="")=>streetPresence(db,id,{...pose,...changes},Date.now(),session);
  const hit={action:"impact",sku,mph:45};
  const bill=request(hit);
  const service={action:"service",sku,pickupRegion,pickupShop:shop.id,repairAt:bill.repairAt,repairCents:bill.repairCents};
  const balance=view().cash;
  assert.throws(()=>request({...service,...pose}),{status:409},"a submitted location cannot stand in for street presence");
  drive({},"wrong-session");
  assert.throws(()=>request(service),{status:409});
  for(const change of [{x:shop.x+1.51},{z:shop.z+19.76},{yaw:Math.PI/2},{stopped:false},{mode:"foot"},
      {previewPaint:12},{watch:true,passenger:true},{vehicle:spare.sku},{regionId:"us-gulf-coast"}]){
    drive(change);
    assert.throws(()=>request(service),{status:409});
  }
  drive();
  for(const change of [{pickupShop:lot[0].id},{pickupShop:undefined},{sku:spare.sku},
      {repairCents:0},{repairAt:undefined},{pickupRegion:undefined}])
    assert.throws(()=>request({...service,...change}));
  at(start+5001);
  assert.throws(()=>request(service),{status:409});
  assert.equal(view().cash,balance);
  // A passenger can stay in the car while the driver approves service.
  drive({seat:false,damage:100});
  assert.equal(streetPlayer(db,id,Date.now()).damage,bill.damage);
  fund(bill.repairCents-1);
  assert.throws(()=>request(service),{status:409});
  assert.equal(view().items.find(v=>v.bay).damage,bill.damage);
  fund(balance);
  const receipt=request(service);
  assert.equal(streetPlayer(db,id,Date.now()).damage,0);
  assert.equal(receipt.cash,balance-bill.repairCents);
  assert.deepEqual(receipt.items.find(v=>v.bay),initial);
  assert.ok(!receipt.pickup);
  assert.throws(()=>request(service),{status:409});
  for(const branch of lot){
    at(Date.now()+2000);
    const next=request(hit);
    assert.equal(streetPlayer(db,id,Date.now()).damage,next.damage);
    assert.equal(next.repairCents,bill.repairCents);
    drive({x:branch.x,z:branch.z+18.5,yaw:0});
    const here={...service,pickupShop:branch.id};
    assert.throws(()=>request(here),{status:409},"identically priced later damage requires a new quote");
    assert.equal(request({...here,repairAt:next.repairAt}).items.find(v=>v.bay).damage,0);
  }
  assert.equal(view().cash,balance-bill.repairCents*(1+lot.length));
  assert.deepEqual(parked(sku),place);
});

test("only the nearby driver of a selected personal car can report a full length in open water",t=>{
  const {db,id,view,request,purchase,parked}=fixture(t);
  const regionId="us-gulf-coast";
  const [car,spare]=view().offers;
  const {sku}=car;
  const length=reg.supplies.find(s=>s.variants.some(v=>v.key===sku)).metres;
  request(purchase(spare));
  const before=request(purchase(car)),bay=parked(sku);
  const trip=commute(db,id,{action:"start",regionId});
  const pose={regionId,vehicle:sku,mode:"car",x:1780,z:1451};
  const drive=(changes={})=>streetPresence(db,id,{...pose,...changes});
  const flood=(changes={})=>request({action:"flood",sku,regionId,x:1780,z:1447+length,entryX:1780,entryZ:1447,...changes});
  for(const mode of [{mode:"foot"},{watch:true,passenger:true},{previewPaint:1},{x:100},{vehicle:spare.sku}]){
    drive(mode);
    assert.throws(()=>flood(),{status:409});
  }
  drive();
  for(const changes of [{sku:spare.sku},{sku:"bike"},{z:1447+length-.01},{entryX:NaN},{x:-100},{z:1460},
      {entryZ:1440,z:1440,x:1780+length},{entryZ:60,z:60+length,x:40,entryX:40}])
    assert.throws(()=>flood(changes));
  assert.deepEqual(parked(sku),bay);
  assert.equal(view().cash,before.cash);
  assert.equal(view().items.find(v=>v.bay).damage,0);
  const result=flood();
  const shop=trip.places.find(p=>p.id==="car-shop");
  assert.deepEqual(result.parking,{kind:"street",x:shop.x+6,z:shop.z-10+2.8,yaw:-Math.PI/2,placeId:""});
  assert.equal(result.damage,100);
  assert.equal(result.vitals.physical,70);
  assert.equal(result.vitals.mental,80);
  assert.equal(view().items.find(v=>!v.bay).damage,0);
});

test("a rounded Gulf bank crossing recovers once, without accepting a dry car or another session",t=>{
  const {db,id,request,view,purchase,parked}=fixture(t);
  const car=view().offers.find(v=>v.sku.startsWith("puddlejumper-city-car"));
  const before=request(purchase(car)),{sku}=car,regionId="us-gulf-coast";
  const length=reg.supplies.find(s=>s.variants.some(v=>v.key===sku)).metres;
  commute(db,id,{action:"start",regionId});
  // The legacy float32 atlas sampled column 512 here. In scalar math
  // this is the very last representable dry point of column 511.
  const entryX=1706.66662597656,z=1585,x=entryX+length;
  const body={action:"flood",sku,regionId,entryX,entryZ:z,x,z};
  const pose={regionId,vehicle:sku,mode:"car",x,z};
  assert.equal(openWater(regionId,entryX,z),false);
  assert.equal(openWater(regionId,entryX+.001,z),true);
  assert.equal(floodedRoad(regionId,entryX,z,x,z,new Map()),false);
  assert.equal(floodedRoad(regionId,x,z,entryX,z,new Map([[42+39*75,1]])),false);
  const prior=parked(sku);
  streetPresence(db,id,pose,Date.now(),"other-device");
  assert.throws(()=>request(body),{status:409});
  streetPresence(db,id,pose);
  assert.throws(()=>request({...body,x:x-.01,entryX:entryX-.01}),e=>e.status===400&&/No flood damage/.test(e.message));
  assert.deepEqual(parked(sku),prior);
  assert.equal(view().items.find(v=>v.bay).damage,0);
  const tow=request(body),retry=request(body);
  assert.equal(tow.damage,100);
  assert.equal(retry.replayed,true);
  assert.deepEqual(retry.vitals,tow.vitals);
  assert.equal(view().cash,before.cash);
});

test("underwater trade pays off the old loan exactly once and rolls the difference into the new loan",t=>{
  const {db,id,view,request,purchase,parked,fund}=fixture(t);
  const [car,next]=view().offers;
  const old=request(purchase(car,{financing:"loan"})).items[0];
  const tradeCents=Math.floor(car.priceCents*.60)-old.payoffCents;
  assert.ok(tradeCents<0);
  const swap=purchase(next,{financing:"loan",tradeSku:car.sku,tradeCents});
  assert.throws(()=>request({...swap,tradeCents:10000}),{status:409});
  const net=next.priceCents-tradeCents,down=Math.ceil(net/10);
  fund(down-1);
  const before=view(),slot=parked(car.sku);
  assert.throws(()=>request(swap),{status:409});
  assert.deepEqual(view(),before);
  assert.deepEqual(parked(car.sku),slot);
  fund(down);
  const receipt=request(swap);
  assert.equal(receipt.cash,0);
  assert.equal(receipt.items.length,1);
  assert.equal(receipt.items[0].sku,next.sku);
  assert.equal(receipt.items[0].paymentCents,Math.ceil((net-down)*108/2400));
  assert.equal(parked(car.sku),undefined);
  assert.equal(db.prepare("SELECT 1 FROM vehicle_contracts WHERE character_id=? AND sku=?").get(id,car.sku),undefined);
  assert.throws(()=>request(swap),{status:409});
  assert.equal(view().cash,0);
});

test("an overvalued trade can pay cash back but cannot create a negative loan",t=>{
  const {view,request,purchase}=fixture(t);
  const sorted=view().offers.sort((a,b)=>a.priceCents-b.priceCents);
  const old=request(purchase(sorted.at(-1))).items[0];
  const car=sorted[0];
  const body=purchase(car,{tradeSku:old.sku,tradeCents:old.tradeCents});
  assert.ok(old.tradeCents>car.priceCents);
  const before=view();
  assert.throws(()=>request({...body,financing:"loan"}),{status:409});
  assert.deepEqual(view(),before);
  const result=request(body);
  assert.equal(result.cash,before.cash+old.tradeCents-car.priceCents);
  assert.equal(result.items[0].payoffCents,0);
});

test("a trade preserves the signed rate for time already spent with a limited edition",t=>{
  const {view,request,purchase,at,close}=fixture(t);
  const {now,car}=findEdition("Legendary");
  at(now);
  const old=request(purchase(car)).items[0];
  const released=now+rotation;
  at(released);
  const next=view().offers.find(o=>o.sku!==old.sku);
  request(purchase(next,{tradeSku:old.sku,tradeCents:old.tradeCents}));
  const costs=close(1).last.items;
  assert.equal(costs.find(v=>v.id===old.sku).monthlyCents,prorate(old.baseCents,period,now,released));
  assert.equal(costs.find(v=>v.id===next.sku).monthlyCents,prorate(next.monthlyCents,period,released));
  assert.equal(close(2).last.billedCents,next.monthlyCents);
});

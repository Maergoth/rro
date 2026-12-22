import assert from "node:assert/strict";
import {once} from "node:events";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {careerStatus,startOver} from "../dist/server/career.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {buyStartingCar,startingCar,previewCars,previewNewCars} from "../dist/server/starting-car.js";
import {assertCanShop} from "../dist/server/style-shop.js";
import {train} from "../dist/server/training.js";
import {migrateVehicleTerms} from "../dist/server/vehicle-terms.js";

const registry=loadContent();
const training={starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
  skills:["cook-fundamental-1"]};
const signupBody={username:"garage_test",email:"cars@example.invalid",displayName:"Scout",password:"Restaurant2026!"};

async function dealerApi(t){
  const db=createDatabase(":memory:",registry);
  const live=new LiveService(db,registry,10,5);
  const server=createHttpServer(db,registry,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop();db.close();});
  const {sessionToken,account}=signup(db,registry,signupBody);
  const request=async (path,body,status=200)=>{
    const res=await fetch("http://127.0.0.1:"+server.address().port+"/v1/"+path,{
      method:body?"POST":"GET",headers:{authorization:"Bearer "+sessionToken,"content-type":"application/json"},
      body:JSON.stringify(body)
    });
    const value=await res.json();
    assert.equal(res.status,status,path+" "+JSON.stringify(value.error));
    return value;
  };
  const character=async ()=>(await request("bootstrap")).character;
  return {db,account,request,character};
}

test("a starting transport choice follows training and selects a real personal vehicle when purchased",async t=>{
  const {db,account,request,character}=await dealerApi(t);
  const route="character/starting-car";
  const preview=await character();
  assert.equal(preview.startingCar.pending,false);
  assert.equal(preview.creationFeeCents,0);
  assert.equal(preview.newCharacterFeeCents,100_000);
  assert.deepEqual(preview.firstCars.slice(0,2).map(c=>c.priceCents),[40_000,50_000]);
  await request(route,{sku:"switchback-rally-hatch-00"},409);
  await request("character/train",training);
  const initial=await character();
  const {pending,choices}=initial.startingCar;
  assert.equal(pending,true);
  assert.deepEqual(choices,preview.firstCars);
  for(const choice of choices){
    assert.ok(choice.priceCents<choice.listCents);
    assert.ok(Number.isInteger(choice.xpPercent)&&choice.xpPercent>0);
    assert.ok(!("form" in choice)&&!("function" in choice));
  }
  await request(route,{sku:choices[5].sku,priceCents:1,financing:"cash"},409);
  assert.equal(initial.creationFeeCents,0);
  const {sku,priceCents,monthlyCents,xpPercent}=choices[1];
  await request("character/garage",{action:"buy",sku},409);
  await request("character/inventory/purchase",{itemId:"shoes"},409);
  await request("character/style-shop",{action:"continue"},409);
  await request("crew",{action:"solo"},409);
  await request(route,{sku:"highpass-trail-suv-01"},400);
  const unavailable=previewNewCars(registry,initial.cashCents,"test02").concat(previewNewCars(registry,initial.cashCents,"test61"))
    .find(c=>!choices.some(offered=>offered.sku===c.sku));
  await request(route,{sku:unavailable.sku},400);
  assert.deepEqual((await character()).startingCar,initial.startingCar);
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(priceCents-1,account.characterId);
  await request(route,{sku},409);
  assert.equal((await character()).cashCents,priceCents-1);
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(priceCents,account.characterId);
  const purchased=await request(route,{sku,priceCents:1});
  assert.equal(initial.cashCents,500_000);
  assert.equal(purchased.cashCents,0);
  assert.equal(purchased.creationFeeCents,0);
  assert.equal(purchased.startingCar.pending,false);
  assert.equal(purchased.styleShop.pending,true);
  assert.equal(purchased.personalUpkeep.totalCents,initial.personalUpkeep.totalCents+monthlyCents);
  await request(route,{sku:choices[2].sku},409);
  const garage=await request("character/garage",{action:"view"});
  assert.equal(garage.cash,purchased.cashCents);
  assert.ok(choices.every(c=>Number.isInteger(c.paintSeed)&&c.paintSeed>0&&c.paintSeed<=65535));
  assert.deepEqual(garage.items,[{sku,paintSeed:choices[1].paintSeed,monthlyCents,xpPercent,bay:"personal",baseCents:monthlyCents,damage:0,
    paymentCents:0,payoffCents:0,wearCents:0,repairCents:0,tradeCents:Math.floor(priceCents*.6),rarity:"Standard",maxMph:66}]);
  assert.equal(garage.offers.length,12);
  assert.deepEqual(Object.keys(garage).sort(),["cash","items","offers","refreshAt","revision"]);
  await request("character/style-shop",{action:"continue"});
  assert.equal((await character()).startingCar.pending,false);
  await request("character/garage",{action:"sell",sku},400);
  assert.equal((await character()).cashCents,0);
  // The first worker can fund the second worker's car and creation fee exactly.
  db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(priceCents+preview.newCharacterFeeCents,account.characterId);
  const second=await character();
  const car=second.newCharacterCars[1];
  assert.equal(car.priceCents+second.newCharacterFeeCents,second.cashCents);
  const creator={head:2,hair:6,tone:2,beard:0,top:0,apron:2,legs:0,shoes:0,
    primary:"333333",secondary:"222222",hair_primary:"abcdef",hair_secondary:"123456",broad:true,earrings:false,towel:false};
  const next={newCharacter:true,name:"Blair",revision:second.draftRevision,creator,training,changes:[],finishSetup:true};
  await request("character/checkout",{...next,car:{sku:second.newCharacterCars[5].sku}},409);
  assert.deepEqual((await character()).newCharacterCars,second.newCharacterCars);
  await request("character/checkout",{...next,car:{sku:car.sku}});
  const saved=await character();
  assert.equal(saved.cashCents,0);
  assert.ok(!("personalCents" in saved));
  assert.equal(db.prepare("SELECT cash_cents FROM account_wallets WHERE account_id=?").get(account.id).cash_cents,0);
  assert.deepEqual(db.prepare("SELECT cash_cents FROM characters WHERE account_id=?").all(account.id).map(row=>row.cash_cents),[0,0]);
  assert.equal(saved.personalUpkeep.items.find(line=>line.id===car.sku).monthlyCents,car.monthlyCents);
});

test("Motor Row finances its reserved price, checks the down payment and carries the contract through move-in",async t=>{
  const {db,account,request,character}=await dealerApi(t);
  await request("character/train",training);
  const before=await character(),route="character/starting-car";
  const {sku,priceCents,monthlyCents}=before.startingCar.choices[2];
  const down=Math.ceil(priceCents/10),payment=Math.ceil((priceCents-down)*108/2400);
  const order={sku,priceCents,monthlyCents,financing:"loan",enterWorld:true,revision:before.draftRevision};
  const fund=cents=>db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(cents,account.characterId);
  // A fresh wallet now covers midrange cars. Use a balance just below cash price.
  fund(priceCents-1);
  assert.ok(down<=priceCents-1);
  await request(route,{bike:true,financing:"loan"},400);
  await request(route,{...order,tradeSku:sku,tradeCents:1},400);
  await request(route,{...order,financing:"lease"},400);
  await request(route,{...order,financing:"cash"},409);
  await request(route,{...order,priceCents:10},409);
  await request(route,{...order,monthlyCents:1},409);
  assert.equal((await character()).cashCents,priceCents-1);
  fund(down-1);
  await request(route,order,409);
  assert.equal((await character()).cashCents,down-1);
  assert.deepEqual((await character()).startingCar,before.startingCar);
  assert.equal(db.prepare("SELECT 1 FROM vehicle_contracts").get(),undefined);
  fund(down);
  const paid=await request(route,{...order,down:0,paymentCents:1});
  assert.equal(paid.cashCents,0);
  assert.equal(paid.personalUpkeep.totalCents,before.personalUpkeep.totalCents+monthlyCents+payment);
  await request(route,order,409);
  await request("character/starting-home",{action:"family",regionId:"us-mid-atlantic",area:"suburb",revision:paid.draftRevision});
  const {items}=await request("character/garage",{action:"view"});
  assert.equal(items.length,1);
  const car=items[0];
  assert.equal(car.sku,sku);
  assert.equal(car.bay,"personal");
  assert.equal(car.baseCents,monthlyCents);
  assert.equal(car.paymentCents,payment);
  assert.equal(car.monthlyCents,monthlyCents+payment);
  assert.equal(car.payoffCents,payment*24);
  assert.equal(car.tradeCents,Math.floor(priceCents*.6)-payment*24);
});

test("world creation checkpoints the real dealership, vehicle, then first address",async t=>{
  const {request,character:read}=await dealerApi(t);
  const creator={head:2,hair:6,tone:2,beard:0,top:0,apron:2,legs:0,shoes:0,
    primary:"333333",secondary:"222222",hair_primary:"abcdef",hair_secondary:"123456",broad:true,earrings:false,towel:false};
  const home="character/starting-home",ride="character/starting-car",checkout="character/checkout";
  const original=await read();
  const draft={revision:original.draftRevision,creator,training,changes:[],enterWorld:true};
  await request(checkout,{...draft,car:{bike:true}},400);
  await request(checkout,draft);
  await request(checkout,draft,409);
  const entered=await read();
  assert.equal(entered.movingIn,true);
  assert.equal(entered.chooseTeam,false);
  assert.equal(entered.styleShop.pending,false);
  assert.equal(entered.training.starter,false);
  assert.deepEqual(entered.startingCar.choices,original.firstCars);
  const regionId="us-mid-atlantic";
  const visit={action:"start",originId:"car-shop",regionId};
  const atLot=await request("commute",visit);
  assert.equal(atLot.origin.kind,"dealer");
  assert.equal(atLot.vehicle,"");
  const address={action:"family",regionId,area:"suburb",revision:entered.draftRevision};
  const order={sku:entered.startingCar.choices[0].sku,enterWorld:true,revision:entered.draftRevision};
  await request(home,address,409);
  await request(ride,{...order,revision:original.draftRevision},409);
  await request(ride,{...order,sku:"not-on-offer"},400);
  await request(ride,order);
  await request(ride,order,409);
  const collected=await read();
  assert.equal(collected.movingIn,true);
  assert.equal(collected.startingCar.pending,false);
  assert.equal((await request("commute",visit)).vehicle,order.sku);
  assert.equal(collected.cashCents,original.cashCents-entered.startingCar.choices[0].priceCents);
  await request(home,{...address,action:"rent",listingId:"studio",expectedCents:1},409);
  assert.equal((await read()).movingIn,true);
  await request(home,address);
  await request(home,address,409);
  const moved=await request("bootstrap");
  assert.equal(moved.housing.tenure,"family");
  assert.equal(moved.character.homeRegionId,regionId);
  assert.equal(moved.character.movingIn,false);
  assert.equal(moved.character.chooseTeam,false);
  const second={...draft,revision:moved.character.draftRevision,newCharacter:true,name:"Robin"};
  await request(checkout,second);
  const fresh=await read();
  assert.equal(fresh.cashCents,collected.cashCents-moved.character.newCharacterFeeCents);
  assert.equal(fresh.creationFeeCents,0);
  assert.deepEqual(fresh.startingCar.choices,moved.character.newCharacterCars);
  await request(ride,{bike:true,enterWorld:true,revision:fresh.draftRevision});
  assert.equal((await request("commute",visit)).vehicle,"bike");
  await request(home,{...address,revision:fresh.draftRevision});
  assert.equal((await read()).cashCents,fresh.cashCents);
});

test("an unfinished old starter offer cannot redirect someone who already owns a car",t=>{
  const db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const id=signup(db,registry,signupBody).account.characterId;
  train(db,registry,id,training);
  const choice=startingCar(db,registry,id).choices[0];
  db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected,monthly_cents) VALUES(?,?,1,?)").run(id,choice.sku,choice.monthlyCents);
  assert.equal(startingCar(db,registry,id).pending,false);
  assert.throws(()=>buyStartingCar(db,registry,id,{bike:true}),{status:409});
});

test("existing builds remain playable, a fresh restart earns a new offer",t=>{
  const db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const id=signup(db,registry,signupBody).account.characterId;
  db.prepare("INSERT INTO starting_builds VALUES(?,?)").run(id,Date.now());
  db.prepare("INSERT INTO style_profiles(character_id,role_id) VALUES(?,?)").run(id,"cook");
  assert.equal(startingCar(db,registry,id).pending,false);
  assertCanShop(db,id);
  for(let i=0;i<2;i++){
    startOver(db,registry,id,{confirm:"START OVER",generation:careerStatus(db,id).generation});
    train(db,registry,id,training);
    assert.equal(startingCar(db,registry,id).pending,true);
    buyStartingCar(db,registry,id,{sku:startingCar(db,registry,id).choices[0].sku});
    assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents,460_000,"reset stays free");
  }
});

test("the signup character can bike when broke or buy either starter at its exact price",t=>{
  for(const [cash,sku] of [[0,null],[39_999,null],[500_000,null],[40_000,"puddlejumper-city-car-00"],[50_000,"boardwalk-surf-wagon-00"]]){
    const db=createDatabase(":memory:",registry);
    t.after(()=>db.close());
    const id=signup(db,registry,signupBody).account.characterId;
    db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(cash,id);
    const choices=previewCars(db,registry,id);
    assert.equal(choices.length,6);
    train(db,registry,id,training);
    assert.equal(startingCar(db,registry,id).pending,true);
    if(sku){
      assert.throws(()=>assertCanShop(db,id),{status:409});
      buyStartingCar(db,registry,id,{sku});
      assert.equal(db.prepare("SELECT sku FROM personal_vehicles WHERE character_id=? AND selected=1").get(id).sku,sku);
    } else {
      if(cash<40_000)assert.throws(()=>buyStartingCar(db,registry,id,{sku:choices[0].sku}),{status:409});
      assert.throws(()=>buyStartingCar(db,registry,id,{walk:true}),{status:400});
      assert.throws(()=>buyStartingCar(db,registry,id,{bike:true,sku:choices[0].sku}),{status:400});
      assert.deepEqual(buyStartingCar(db,registry,id,{bike:true}),{bike:true});
      assert.equal(db.prepare("SELECT sku FROM starting_car_offers WHERE character_id=?").get(id).sku,"bike");
      assert.equal(db.prepare("SELECT * FROM personal_vehicles WHERE character_id=?").get(id),undefined);
    }
    assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents,sku?0:cash);
    assertCanShop(db,id);
  }
});

test("existing pedestrians receive a bike without reopening checkout or refilling the wallet",t=>{
  const db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const id=signup(db,registry,signupBody).account.characterId;
  train(db,registry,id,training);
  db.prepare("UPDATE characters SET cash_cents=17 WHERE id=?").run(id);
  db.prepare("UPDATE starting_car_offers SET sku='walk',price_cents=0 WHERE character_id=?").run(id);
  for(let i=0;i<2;i++)migrateVehicleTerms(db,registry);
  assert.equal(db.prepare("SELECT sku FROM starting_car_offers WHERE character_id=?").get(id).sku,"bike");
  assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents,17);
  assert.equal(startingCar(db,registry,id).pending,false);
  assertCanShop(db,id);
});

test("offers vary by draft and are stable across reloads with two budget cars and lower maintenance on newer models",()=>{
  const lots=new Set();
  const stock=new Map();
  const budget=50_000;
  for(let i=0;i<64;i++) {
    const choices=previewNewCars(registry,budget,"sample"+i);
    assert.deepEqual(choices,previewNewCars(registry,budget,"sample"+i));
    assert.equal(new Set(choices.map(c=>c.sku)).size,6);
    assert.deepEqual(choices.filter(c=>c.priceCents<=budget).map(c=>budget-c.priceCents),[10_000,0]);
    assert.equal(choices.filter(c=>c.priceCents<=100_000).length,4);
    assert.equal(previewNewCars(registry,40_000,"sample"+i)[0].priceCents,40_000);
    assert.deepEqual(previewNewCars(registry,registry.startingCashCents,"sample"+i),choices);
    for(const choice of choices){
      const family=registry.supplies.find(item=>item.variants.some(v=>v.key===choice.sku));
      const variant=family.variants.find(v=>v.key===choice.sku);
      assert.equal(variant.stats.monthlyCents,choice.monthlyCents);
      assert.equal(variant.stats.age,choice.age);
      assert.equal(choice.monthlyCents,250+40*choice.age+5*choice.age**2);
      assert(!("deliveryCents" in choice));
      assert(choice.priceCents<variant.priceCents);
      stock.set(family.recipe,choice);
    }
    for(let j=1;j<choices.length;j++)assert.ok(choices[j].monthlyCents<choices[j-1].monthlyCents);
    lots.add(JSON.stringify(choices));
  }
  assert.ok(lots.size>20);
  assert.equal(stock.size,12);
  assert.deepEqual([...stock].filter(([,c])=>c.priceCents<=budget)
    .map(([id,c])=>[id,c.priceCents,c.listCents,c.age,c.monthlyCents,c.xpPercent]),
    [["mini",40_000,45_000,25,4_375,3],["woody",50_000,55_000,19,2_815,6]]);
  for(const wing of ["tuner","rally","wedge","hyper"])assert(stock.get(wing).priceCents>=165_000);
  // The cheap city car wins on cash today, the newer wagon wins over a year.
  const annual=c=>c.priceCents+12*c.monthlyCents;
  assert(annual(stock.get("mini"))>annual(stock.get("woody")));
});

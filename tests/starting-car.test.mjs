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

const registry=loadContent();
const training={starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
  skills:["cook-fundamental-1"]};
const signupBody={username:"garage_test",email:"cars@example.invalid",displayName:"Scout",password:"Restaurant2026!"};

test("a starting transport choice follows training and selects a real personal vehicle when purchased",async t=>{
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
    assert.equal(res.status,status,path+" "+value.error);
    return value;
  };
  const character=async ()=>(await request("bootstrap")).character;
  const route="character/starting-car";
  const preview=await character();
  assert.equal(preview.startingCar.pending,false);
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
  await request(route,{sku:choices[5].sku,priceCents:1},409);
  const {sku,priceCents,monthlyCents}=choices[1];
  await request("character/garage",{action:"buy",sku},409);
  await request("character/inventory/purchase",{itemId:"shoes"},409);
  await request("character/style-shop",{action:"continue"},409);
  await request("crew",{action:"solo"},409);
  await request(route,{sku:"highpass-trail-suv-01"},400);
  const unavailable=previewNewCars(registry,425000,"test02").concat(previewNewCars(registry,1000000,"test61"))
    .find(c=>!choices.some(offered=>offered.sku===c.sku));
  await request(route,{sku:unavailable.sku},400);
  assert.deepEqual((await character()).startingCar,initial.startingCar);
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(priceCents-1,account.characterId);
  await request(route,{sku},409);
  assert.equal((await character()).cashCents,priceCents-1);
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(initial.cashCents,account.characterId);
  const purchased=await request(route,{sku,priceCents:1});
  assert.equal(purchased.cashCents,initial.cashCents-priceCents);
  assert.equal(purchased.startingCar.pending,false);
  assert.equal(purchased.styleShop.pending,true);
  assert.equal(purchased.personalUpkeep.totalCents,initial.personalUpkeep.totalCents+monthlyCents);
  await request(route,{sku:choices[2].sku},409);
  const garage=await request("character/garage",{action:"view"});
  assert.equal(garage.cash,purchased.cashCents);
  assert.deepEqual(garage.items,[{sku,monthlyCents,xpPercent:choices[1].xpPercent,bay:"personal"}]);
  assert.deepEqual(Object.keys(garage).sort(),["cash","items"]);
  await request("character/style-shop",{action:"continue"});
  assert.equal((await character()).startingCar.pending,false);
  const second=await character();
  const car=second.newCharacterCars[1];
  assert.ok(car.priceCents<=second.cashCents);
  const creator={head:2,hair:6,tone:2,beard:0,top:0,apron:2,legs:0,shoes:0,
    primary:"333333",secondary:"222222",hair_primary:"abcdef",hair_secondary:"123456",broad:true,earrings:false,towel:false};
  const next={newCharacter:true,name:"Blair",revision:second.draftRevision,creator,training,changes:[],finishSetup:true};
  await request("character/checkout",{...next,car:{sku:second.newCharacterCars[5].sku}},409);
  assert.deepEqual((await character()).newCharacterCars,second.newCharacterCars);
  await request("character/checkout",{...next,car:{sku:car.sku}});
  const saved=await character();
  assert.equal(saved.cashCents,second.cashCents-car.priceCents);
  assert.equal(saved.personalUpkeep.items.find(line=>line.id===car.sku).monthlyCents,car.monthlyCents);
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
  }
});

test("walking costs nothing on any balance and an exact budget buys the city car",t=>{
  for(const [cash,sku] of [[279999,null],[1000000,null],[280000,"puddlejumper-city-car-00"]]){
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
      assert.throws(()=>buyStartingCar(db,registry,id,{walk:true,sku:choices[0].sku}),{status:400});
      buyStartingCar(db,registry,id,{walk:true});
      assert.equal(db.prepare("SELECT * FROM personal_vehicles WHERE character_id=?").get(id),undefined);
    }
    assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents,sku?0:cash);
    assertCanShop(db,id);
  }
});

test("offers vary by draft and are stable across reloads with two budget cars and lower maintenance on newer models",()=>{
  const lots=new Set();
  const stock=new Map();
  for(let i=0;i<64;i++) {
    const choices=previewNewCars(registry,1000000,"sample"+i);
    assert.deepEqual(choices,previewNewCars(registry,1000000,"sample"+i));
    assert.equal(new Set(choices.map(c=>c.sku)).size,6);
    assert.equal(choices.filter(c=>c.priceCents<=450000).length,2);
    assert.equal(choices.filter(c=>c.priceCents<=1000000).length,4);
    assert.ok(previewNewCars(registry,425000,"sample"+i)[1].priceCents<=425000);
    for(const choice of choices){
      const family=registry.supplies.find(item=>item.variants.some(v=>v.key===choice.sku));
      const variant=family.variants.find(v=>v.key===choice.sku);
      assert.equal(variant.stats.monthlyCents,choice.monthlyCents);
      assert.equal(variant.stats.age,choice.age);
      assert.equal(choice.monthlyCents,2500+400*choice.age+50*choice.age**2);
      assert(!("deliveryCents" in choice));
      assert(choice.priceCents<variant.priceCents);
      stock.set(family.recipe,choice);
    }
    for(let j=1;j<choices.length;j++)assert.ok(choices[j].monthlyCents<choices[j-1].monthlyCents);
    lots.add(JSON.stringify(choices));
  }
  assert.ok(lots.size>20);
  assert.equal(stock.size,12);
  assert.deepEqual([...stock].filter(([,c])=>c.priceCents<=450000).map(([id,c])=>[id,c.priceCents,c.age,c.monthlyCents]),
    [["mini",280000,25,43750],["woody",425000,19,28150]]);
  for(const wing of ["tuner","rally","wedge","hyper"])assert(stock.get(wing).priceCents>=1_650_000);
  // The cheap city car wins on cash today, the newer wagon wins over a year.
  const annual=c=>c.priceCents+12*c.monthlyCents;
  assert(annual(stock.get("mini"))>annual(stock.get("woody")));
});

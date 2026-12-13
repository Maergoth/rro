import assert from "node:assert/strict";
import {once} from "node:events";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {careerStatus,startOver} from "../dist/server/career.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {buyStartingCar,startingCar} from "../dist/server/starting-car.js";
import {assertCanShop} from "../dist/server/style-shop.js";
import {train} from "../dist/server/training.js";

const registry=loadContent();
const training={starter:true,points:5,strengths:["memory","empathy"],
  skills:["cook-fundamental-1","server-fundamental-1","server-fundamental-2","cook-fundamental-2","owner-fundamental-1"]};
const signupBody={username:"garage_test",email:"cars@example.invalid",displayName:"Scout",password:"Restaurant2026!"};

test("starting car purchase is required after training, bills once and selects a real personal vehicle",async t=>{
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
  assert.equal((await character()).startingCar.pending,false);
  await request(route,{sku:"switchback-rally-hatch-00"},409);
  await request("character/train",training);
  const initial=await character();
  const {pending,choices}=initial.startingCar;
  assert.equal(pending,true);
  assert.deepEqual(choices.map(c=>[c.priceCents,c.form,c.function,c.monthlyCents]),[
    [450000,4,4,7600],[500000,3,6,8650],[550000,7,1,9200]
  ]);
  for(const choice of choices)assert.ok(choice.priceCents<choice.listCents);
  const {sku,priceCents,monthlyCents}=choices[1];
  await request("character/garage",{action:"buy",sku},409);
  await request("character/inventory/purchase",{itemId:"shoes"},409);
  await request("character/style-shop",{action:"continue"},409);
  await request("crew",{action:"solo"},409);
  await request(route,{sku:"highpass-trail-suv-01"},400);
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
  assert.deepEqual(garage.items,[{sku,parkedAt:null,bay:"personal"}]);
  await request("character/style-shop",{action:"continue"});
  assert.equal((await character()).startingCar.pending,false);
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
    buyStartingCar(db,registry,id,{sku:"switchback-rally-hatch-00"});
  }
});

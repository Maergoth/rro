import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {world,headless} from "./alpha-career-world.mjs";
import {signup} from "../dist/server/auth.js";
import {train} from "../dist/server/training.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {setMenu} from "../dist/server/menu.js";
import {practice} from "../dist/server/practice.js";
import {visualChallenge} from "../dist/server/visual-tasks.js";
import {lastShiftReport} from "../dist/server/shift-report.js";
import {serverTips,gratuity} from "../dist/server/server-tips.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {visualAnswer,pourTime} from "./visual-inputs.mjs";

const reg=loadContent(), regionId="us-mid-atlantic";
const creator={head:2,hair:6,tone:2,beard:0,top:0,apron:2,legs:0,shoes:0,
  primary:"333333",secondary:"222222",hair_primary:"abcdef",hair_secondary:"123456",broad:true,earrings:false,towel:false};

test("CHAR-01 / CHAR-02 · a new worker can recover both paid choices and clock in with the quoted stats",async t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const folder=mkdtempSync(join(tmpdir(),"rro-career-")),path=join(folder,"save.sqlite");
  let game;
  t.after(async()=>{await game?.close();rmSync(folder,{recursive:true,force:true,maxRetries:5})});
  const readings=[];
  for(const [name,strengths,physicalMax,mentalMax,speed,off] of [
    ["Active",["stamina","stamina","dexterity","dexterity","luck"],110,100,1.06,0],
    ["Social",["intellect","intellect","charisma","charisma","charisma"],100,110,1,6]
  ]){
    const account={username:name+"Worker",email:name+"@example.invalid",password:randomUUID()};
    game=await world(t,reg,path);
    const api=(...args)=>game.api(...args);
    const {account:{characterId:id}}=await api("auth/signup",account,201);
    async function reopen(){
      await game.close();
      game=await world(t,reg,path);
      const session=await api("auth/login",{login:account.username,password:account.password});
      assert.equal(session.account.characterId,id);
      return api("bootstrap");
    }
    const {character}=await api("bootstrap");
    const draft={name,revision:character.draftRevision,creator,changes:[],enterWorld:true,
      training:{starter:true,points:1,strengths,skills:["server-timing-1"]}};
    await api("character/checkout",draft);
    const before=await api("bootstrap");
    assert.equal(before.account.displayName,name);
    assert.equal(before.character.cashCents,reg.startingCashCents);
    const lot={action:"start",originId:"car-shop",regionId};
    assert.equal((await api("commute",lot)).vehicle,"");
    const resumed=await reopen();
    assert.ok(resumed.character.movingIn && resumed.character.startingCar.pending);
    assert.deepEqual(resumed.character.startingCar.choices,before.character.startingCar.choices);
    const car=resumed.character.startingCar.choices[0];
    const ride={sku:car.sku,priceCents:car.priceCents,monthlyCents:car.monthlyCents,
      enterWorld:true,revision:resumed.character.draftRevision};
    const paid=await api("character/starting-car",ride);
    await api("character/starting-car",ride,409);
    assert.equal(paid.cashCents,reg.startingCashCents-car.priceCents);
    assert.equal((await api("commute",lot)).vehicle,car.sku);
    const market=await api("housing?regionId="+regionId+"&city=true&area=city");
    const studio=market.cityListings.find(row=>row.id==="studio");
    const address={action:"visit",regionId,area:studio.area,parcel:studio.parcel,revision:paid.draftRevision};
    const lease={action:"rent",listingId:studio.id,regionId,area:studio.area,parcel:studio.parcel,
      version:market.version,apartmentFloor:studio.parcel.availableUnits[0],expectedCents:-studio.rentCents};
    await api("character/starting-home",{...lease,revision:paid.draftRevision},409);
    assert.equal((await api("bootstrap")).returnLocation.siteId,"car-shop");
    await api("character/starting-home",address);
    const viewing=await reopen();
    assert.equal(viewing.returnLocation.kind,"city");
    assert.equal(viewing.housing,null);
    assert.equal(viewing.character.cashCents,paid.cashCents);
    await api("housing",lease,409);
    const start=await api("city",{action:"start",regionId});
    const [x,z]=studio.parcel.sign;
    assert.ok(Math.hypot(start.spawn.x-x,start.spawn.z-z)<3.5);
    await api("city",{action:"presence",regionId,revision:start.revision,mode:"foot",x,z,y:start.spawn.y,yaw:start.spawn.yaw});
    await api("housing",{...lease,expectedCents:-1},409);
    await api("housing",lease);
    const moved=await reopen();
    assert.equal(moved.housing.parcel.id,studio.parcel.id);
    assert.equal(moved.returnLocation.regionId,regionId);
    assert.equal(moved.character.movingIn,false);
    assert.equal(moved.character.startingCar.pending,false);
    await api("character/starting-home",address,409);
    assert.equal(moved.character.cashCents,paid.cashCents-studio.rentCents);
    const street=await api("city",{action:"start",regionId});
    await api("city",{action:"presence",regionId,revision:street.revision,mode:"foot",x,z,y:street.spawn.y,yaw:street.spawn.yaw});
    const inside=await api("housing/visits",{action:"enter",ownerId:id});
    assert.equal(inside.data.home.siteId,moved.housing.siteId);
    await api("housing/visits",{action:"leave",ownerId:id});
    const stock=await api("character/inventory/catalog");
    const pen=stock.items.find(row=>row.id==="server-click-pen");
    // Both workers lease the same furnished studio. The compact fridge gives
    // 0.15 Stamina. The range and sink give 0.30 Dexterity and the
    // breakfast counter adds 0.10 when the kitchen is fully furnished.
    assert.deepEqual(inside.data.bonuses,{stamina:.75,intellect:.6,dexterity:.4,charisma:.8});
    const furnishingDiscount=Math.floor(inside.data.bonuses.charisma*2);
    assert.equal(furnishingDiscount,1);
    assert.equal(pen.priceCents,Math.round(reg.roleEquipmentById.get(pen.id).priceCents*(100-off-furnishingDiscount)/100));
    const purchase={roleId:"server",itemId:pen.id,expectedQuantity:0,expectedPriceCents:pen.priceCents,requestId:randomUUID()};
    await api("character/inventory/purchase",purchase,201);
    assert.equal((await api("bootstrap")).character.cashCents,moved.character.cashCents-pen.priceCents);
    const district=await api("regions/"+regionId+"/restaurants");
    const site=district.restaurants.find(r=>r.isNpc&&r.jobOpenings.includes("server"));
    assert.ok(street.project.walks.find(w=>w.restaurantId===site.id)?.access.path.length);
    const route="restaurants/"+site.id;
    await api(route+"/shifts",{},403);
    const {employment}=await api(route+"/apply",{roleId:"server"},201);
    assert.equal(employment.restaurantId,site.id);
    const shift=await api(route+"/shifts",{},201);
    const {snapshot}=await api("shifts/"+shift.id+"/join",{kind:"employee",roleId:"server"});
    assert.ok(snapshot.presences.some(p=>p.characterId===id && p.roleId==="server"));
    const hp=snapshot.vitals;
    // Five points per attribute, rounded at the cap. Dexterity adds 3% per point.
    assert.deepEqual([hp.physicalMax,hp.mentalMax,hp.speed],[physicalMax+4,mentalMax+3,speed+.012]);
    readings.push({name,id,pen,bootstrap:moved,
      snapshot:{serverTime:snapshot.serverTime,vitals:hp,presences:snapshot.presences,layout:snapshot.layout}});
    await api("shifts/"+shift.id+"/leave",{});
    await game.close();
  }
  await headless(t,"inspect both server snapshots and both shop quotes in Godot",readings,"Verified crew stats and both checkout prices");
});

test("CHAR-04 · a wrong-seat drink in a drill and in service has different consequences",async t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new ServiceAfterPrep(db,reg,10,5,false,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"Practice",displayName:"Riley",email:"practice@example.invalid",password:randomUUID()});
  const id=account.characterId;
  train(db,reg,id,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("dexterity")});
  const house=foundRestaurant(db,reg,account,{name:"The Little Star",regionId,finance:true}).id;
  setMenu(db,house,id,{mains:["house"],drinks:["soda"],bulk:false});
  const shiftId=live.openShift(house,account).id;
  live.join(account,shiftId,{kind:"employee",roleId:"server"});
  const party=live.createParty(shiftId,"npc",null,2);
  db.prepare("UPDATE parties SET special_guest='regular' WHERE id=?").run(party);
  db.prepare("UPDATE party_orders SET guest_voice=json_remove(guest_voice,'$.npcChoice','$.npcDrinks','$.plan.dessert') WHERE party_id=?").run(party);
  const mood=()=>db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(party).satisfaction;
  const tips=()=>serverTips(db,shiftId,id);
  const xp=()=>db.prepare("SELECT xp FROM role_progress WHERE character_id=? AND role_id='server'").get(id).xp;
  const initial=mood(),before=xp();
  const drill=data=>practice(db,reg,id,{roleId:"server",kind:"tableside",shiftId,...data});
  const {example,run}=drill({requestId:randomUUID()});
  const inputs=run.map(visualAnswer);
  const index=run[1].parts.findIndex(p=>p.kind==="drink");
  const seat=inputs[1][index];
  inputs[1][index]=3-seat;
  const feedback=drill({example,inputs});
  assert.equal(feedback.outcome,"Delivery · Match the drink to seat "+seat+" on the ticket.");
  assert.equal(feedback.success,false);
  assert.equal(mood(),initial);
  assert.equal(xp(),before);
  assert.deepEqual(tips(),{tables:0,tipCents:0});
  assert.equal(lastShiftReport(db,id),null);
  drill({leave:true});

  const send=(type,payload)=>live.handleCommand(account,{id:randomUUID(),type,shiftId,payload});
  function play(activity,mistake=false){
    const row=()=>db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id=? AND state IN ('open','claimed')").get(party,activity);
    assert.ok(row(),activity);
    const taskId=row().id;
    send("task.claim",{taskId,visual:true});
    for(let i=0;i<6;i++){
      const task=row(),challenge=visualChallenge(task,JSON.parse(task.context_json));
      if(challenge.kind==="pour")t.mock.timers.tick(pourTime(challenge));
      const answer=visualAnswer(challenge);
      if(mistake)answer[0]=3-answer[0];
      const receipt=send("task.action",{taskId,phase:task.phase_index,inputs:answer});
      if(receipt.completed)return receipt;
    }
    assert.fail("Did not finish "+activity);
  }
  play("host-busser-arrival-dialogue");
  play("server-contextual-greeting");
  play("server-beverage-discovery");
  const happy=mood(),error=play("server-delivery-seat-match",true);
  assert.ok(mood()<happy);
  assert.equal(error.guestMistake.kind,"seat");
  assert.equal(error.servingCorrection.seats[0],error.guestMistake.seat);
  t.mock.timers.tick(5000);
  // Finish a drinks-only visit at the check stage using real split and reset actions.
  live.advanceParty(party,"server-dessert-check-read");
  play("server-split-payment");
  play("host-busser-reset-sequence");
  assert.ok(xp()>before);
  assert.equal(lastShiftReport(db,id),null);
  const {service,food}=JSON.parse(db.prepare("SELECT dimensions_json FROM restaurant_reviews WHERE party_id=?").get(party).dimensions_json);
  const {check_cents:bill}=db.prepare("SELECT check_cents FROM server_tips WHERE party_id=?").get(party);
  assert.ok(bill>0);
  assert.deepEqual(tips(),{tables:1,tipCents:gratuity(bill,service,food).amount});
  live.leave(account,shiftId);
  const report=lastShiftReport(db,id);
  assert.ok(report.score>0 && report.score<100);
  assert.equal(report.reviews[0].detail,"Someone else got my drink.");
  assert.doesNotMatch(report.reviews[0].detail,/\/100|%/);
  await headless(t,"read training feedback and confirm that service hides the score",{feedback,error},
    "Verified practice and live receipts");
});

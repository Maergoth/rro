import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {signup} from "../dist/server/auth.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {regionalMarket} from "../dist/server/market.js";
import {setMenu} from "../dist/server/menu.js";
import {starterBasket,orderProteins,consumeProtein,availableMains} from "../dist/server/protein-stock.js";
import {pendingOrder} from "../dist/server/reorders.js";
import {seatingNow} from "../dist/server/shift-prep.js";

function setup(t,hours=1){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const reg=loadContent(),db=createDatabase(":memory:",reg),regionId="us-mid-atlantic";
  const live=new LiveService(db,reg,1,1,false,true);
  t.after(()=>{live.stop();db.close();});
  const player=username=>signup(db,reg,{username,email:username+"@example.invalid",displayName:username,password:randomUUID()+"9A"}).account;
  const owner=player("HomeOwner"),manager=player("HomeManager"),server=player("HomeServer");
  const house=foundRestaurant(db,reg,owner,{name:"Five Covers",regionId,finance:true}).id;
  setMenu(db,house,owner.characterId,{mains:["house"],drinks:["soda"],bulk:false,pricing:"value"});
  for(const [account,role] of [[manager,"manager"],[server,"server"]])
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,house,regionId,role,Date.now());
  const shiftId=live.openShift(house,owner,3,hours).id;
  for(const [a,roleId] of [[owner,"cook"],[manager,"manager"],[server,"server"]])
    live.join(a,shiftId,{kind:"employee",roleId});
  const pace=(account,limit)=>live.handleCommand(account,{id:randomUUID(),type:"shift.seating",shiftId,payload:{limit}});
  const open=()=>{
    for(let s=0;s<300;s++){
      if(s%45===0)for(const a of [owner,manager,server])live.heartbeat(a,shiftId);
      t.mock.timers.tick(1000);
      live.tick();
    }
  };
  const eligible=()=>regionalMarket(db,reg,regionId).places.find(p=>p.shift===shiftId).eligible;
  const buy=portions=>orderProteins(db,house,owner.characterId,{items:[{protein:"patty",portions}],requestId:randomUUID(),firstOrder:true});
  const seat=()=>live.createParty(shiftId,"npc",null,1);
  return {reg,db,owner,server,manager,house,shiftId,live,pace,open,eligible,buy,seat};
}

test("A live restaurant can't promise empty shelves. The opening basket follows the saved menu.",t=>{
  const {reg,db,house,live,shiftId,open,seat,buy}=setup(t);
  open();
  assert.equal(seat(),null);
  assert.throws(()=>live.createParty(shiftId,"player",null,1),/sold out/);
  const basket=starterBasket(db,reg,house);
  assert.deepEqual(basket,{items:[{protein:"patty",portions:25}],portions:25,totalCents:3125});
  assert.equal(buy(basket.portions).receipt.totalCents,basket.totalCents);
  assert.ok(seat());
});

test("the five starter packs include every active main without placing an order",t=>{
  const {db,reg,house,owner}=setup(t);
  setMenu(db,house,owner.characterId,{mains:["house","special","tasting"],drinks:["soda"],bulk:false,pricing:"standard"});
  const basket=starterBasket(db,reg,house);
  assert.equal(basket.items.reduce((sum,i)=>sum+i.portions,0),25);
  assert.equal(basket.items.length,3);
  assert.ok(basket.items.every(i=>i.portions>=5 && i.portions%5===0));
  assert.equal(db.prepare("SELECT COUNT(*) n FROM protein_orders WHERE restaurant_id=?").get(house).n,0);
});

test("The host stand shares its cap across the market, NPC arrivals and visits, preserving current service",t=>{
  const {db,owner,server,manager,live,shiftId,pace,open,eligible,buy,seat}=setup(t);
  assert.throws(()=>pace(server,0),/owner or the manager/);
  assert.throws(()=>pace(manager,4),/open, paced or paused/);
  pace(owner,3);
  assert.equal(live.snapshot(shiftId).shift.seatingLimit,3);
  open();
  buy(120);
  assert.equal(eligible(),true);
  const tables=[seat(),seat(),seat()];
  assert.ok(tables.every(Boolean));
  assert.equal(eligible(),false);
  assert.equal(seat(),null);
  assert.throws(()=>live.createParty(shiftId,"player",null,1),/limit/);
  pace(manager,0);
  assert.equal(eligible(),false);
  assert.throws(()=>live.createParty(shiftId,"player",null,1),/finishing/);
  for(const id of tables)assert.ok(db.prepare("SELECT 1 FROM parties WHERE id=? AND departed_at IS NULL").get(id));
  pace(owner,8);
  assert.equal(eligible(),true);
  assert.ok(seat());
});

for(const hours of [1,2,24])test(`Last seating protects existing parties and blocks both admission paths on a ${hours}h booking`,t=>{
  const {db,live,shiftId,owner,manager,server,buy,open,seat,eligible,pace}=setup(t,hours);
  const schedule=minutes=>({id:randomUUID(),type:"shift.seating",shiftId,ageMs:200,payload:{lastSeatingMinutes:minutes}});
  assert.throws(()=>live.handleCommand(server,schedule(2)),/manager/);
  assert.throws(()=>live.handleCommand(manager,schedule(4)),/two or five/);
  const batch=[schedule(2)];
  const replies=live.handleBatch(owner,shiftId,batch);
  assert.equal(replies[0].result.lastSeatingMinutes,2);
  assert.equal(replies[0].result.seatingLeadMinutes,30);
  assert.deepEqual(live.handleBatch(owner,shiftId,batch),replies);
  const read=who=>live.view(live.snapshot(shiftId),who.characterId);
  const before=read(owner).balance;
  assert.deepEqual(read(manager).balance,before);
  assert.equal(read(server).balance,undefined);
  assert.equal(before.covers,0);
  assert.equal(before.cashAfterCents,before.cashCents-before.costCents-before.loanCents);
  open();
  buy(25);
  assert.equal(before.cashCents-read(manager).balance.cashCents,3125);
  const end=read(owner).shift.closesAt;
  t.mock.timers.tick(end-Date.now()-32*60_000-1);
  assert.equal(eligible(),true);
  const existing=seat();
  assert.ok(existing);
  t.mock.timers.tick(1);
  assert.equal(eligible(),false);
  assert.equal(read(owner).shift.lastSeatingReached,true);
  assert.equal(read(owner).shift.seatingLocked,false);
  assert.equal(seat(),null);
  assert.throws(()=>live.createParty(shiftId,"player",null,1),/finishing/);
  assert.ok(db.prepare("SELECT 1 FROM parties WHERE id=? AND departed_at IS NULL").get(existing));
  live.handleCommand(manager,schedule(0));
  assert.equal(read(owner).shift.seatingLimit,0,"disabling an expired cutoff does not reopen the doors");
  pace(manager,8);
  assert.equal(eligible(),true);
  t.mock.timers.tick(120_000-1);
  assert.equal(eligible(),true);
  assert.equal(read(owner).shift.seatingLocked,false);
  t.mock.timers.tick(1);
  assert.equal(eligible(),false);
  assert.equal(read(server).shift.seatingLocked,true);
  assert.equal(read(manager).shift.seatingLimit,0);
  assert.throws(()=>pace(manager,8),/Last seating has passed/);
  assert.throws(()=>live.handleCommand(owner,schedule(0)),{status:409});
  assert.equal(seat(),null);
  assert.throws(()=>live.createParty(shiftId,"player",null,1),/finishing/);
  assert.ok(read(owner).parties.some(p=>p.id===existing));
  assert.equal(read(owner).stockAlert,undefined);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM shift_loot WHERE shift_id=?").get(shiftId).n,0);
});

test("short rehearsals and the condensed crew replay keep their own timing",()=>{
  for(const duration of [180_000,540_000]){
    const shift={opened_at:0,closes_at:duration,seating_limit:8,last_seating_minutes:0};
    assert.equal(seatingNow(shift,duration-1).seatingLimit,8);
    assert.equal(seatingNow({...shift,last_seating_minutes:2},duration-120_000).seatingLimit,0);
    assert.equal(seatingNow(shift,duration-1).seatingLocked,false);
  }
});

test("A repeat diner cannot take the cut held for another table",t=>{
  const {db,house,shiftId,live,open,buy,seat}=setup(t);
  open();
  buy(5);
  const first=seat(),second=seat();
  assert.ok(first && second);
  db.prepare("UPDATE parties SET traits_json=? WHERE id IN (?,?)").run('["high-touch"]',first,second);
  db.prepare("UPDATE party_orders SET quantity=1,guest_voice=json_remove(guest_voice,'$.plan') WHERE party_id IN (?,?)").run(first,second);
  for(let i=0;i<2;i++)consumeProtein(db,house,"patty");
  const free=()=>availableMains(db,house,shiftId,true).get("house");
  assert.equal(free(),1);
  live.advanceParty(first,"server-delivery-seat-match",{course:1,courses:1});
  assert.equal(pendingOrder(db,first)?.main,"house");
  assert.equal(free(),0);
  live.advanceParty(second,"server-delivery-seat-match",{course:1,courses:1});
  assert.equal(pendingOrder(db,second),null);
});

test("The lead gets an early stock forecast based on demand. Pausing stops the extrapolation.",t=>{
  const {db,house,owner,server,manager,live,shiftId,pace,open,seat}=setup(t);
  open();
  orderProteins(db,house,owner.characterId,{requestId:randomUUID(),firstOrder:true,
    items:[{protein:"patty",portions:16},{protein:"steak",portions:80},{protein:"medallion",portions:20}]});
  const guests=[seat(),seat(),seat()];
  const alert=who=>live.view(live.snapshot(shiftId),who.characterId).stockAlert;
  for(const id of guests)
    live.createTask(shiftId,"cook-heat-control",id,null,{menuId:"house",plate:1});
  assert.equal(alert(owner),undefined);
  t.mock.timers.tick(180000);
  const info=alert(owner);
  assert.ok(info.minutesLeft>0 && info.minutesLeft===info.free);
  assert.deepEqual(info.alternative,{menuId:"special",label:"Butter-basted steak",portions:80});
  assert.deepEqual(alert(manager).alternative,info.alternative);
  assert.equal(alert(manager).minutesLeft,info.minutesLeft);
  assert.equal(alert(server),undefined);
  pace(manager,0);
  assert.equal(alert(owner),undefined);
  pace(manager,8);
  // More than half an hour left on the booking, but too little time to
  // exhaust this stock before the last admission.
  live.handleCommand(manager,{id:randomUUID(),type:"shift.seating",shiftId,payload:{lastSeatingMinutes:5}});
  t.mock.timers.tick(15*60_000);
  for(const id of guests)for(const plate of [2,3])live.createTask(shiftId,"cook-heat-control",id,null,{menuId:"house",plate});
  assert.equal(live.snapshot(shiftId).shift.seatingLimit,8);
  assert.equal(alert(owner),undefined);
});

test("menu hints respect promised plates, skip whole and inbound cuts, and never change the menu",t=>{
  const {db,house,owner,server,manager,live,shiftId,open,seat}=setup(t);
  const menu=mains=>setMenu(db,house,owner.characterId,{mains,drinks:["soda"],bulk:false,pricing:"standard"});
  const hint=who=>live.view(live.snapshot(shiftId),who.characterId).stockAlert?.alternative;
  open();
  menu(["special"]);
  orderProteins(db,house,owner.characterId,{requestId:randomUUID(),firstOrder:true,
    items:[{protein:"steak",portions:3},{protein:"medallion",whole:10}]});
  orderProteins(db,house,owner.characterId,{requestId:randomUUID(),shipping:"rush",
    items:[{protein:"medallion",portions:20}]});
  assert.ok(seat());
  assert.ok(seat());
  menu(["house"]);
  const one={menuId:"special",label:"Butter-basted steak",portions:1};
  assert.deepEqual(hint(owner),one);
  assert.deepEqual(hint(manager),one);
  assert.equal(hint(server),undefined);
  live.join(server,shiftId,{kind:"employee",roleId:"chef"});
  assert.deepEqual(hint(server),one);
  assert.equal(seat(),null,"a hint leaves the disabled steak off the menu");
  menu(["house","special"]);
  assert.equal(hint(owner),undefined,"an active main is already included in the normal stock count");
  assert.ok(seat());
  menu(["house"]);
  assert.equal(hint(owner),undefined,"all three steaks are promised to seated parties");
});

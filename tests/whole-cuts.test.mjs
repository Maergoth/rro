import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {orderTotals} from "../dist/server/guest-experience.js";
import {LiveService} from "../dist/server/live-service.js";
import {portionCuts} from "../dist/server/protein-prep.js";
import {availableMains,orderProteins,proteinStock,takeWhole} from "../dist/server/protein-stock.js";
import {PREP_MS} from "../dist/server/shift-prep.js";

const registry=loadContent();
const whole=(protein,whole=1)=>({protein,whole});
const ready=(protein,portions=1)=>({protein,portions});
const cart=(items,shipping="standard")=>({requestId:randomUUID(),shipping,items});
const units=(data,id)=>data.wholeStock.find(row=>row.protein===id)?.units??0;
const portions=(stock,id)=>stock.filter(row=>row.protein===id).reduce((n,row)=>n+row.portions,0);
const lines=(first=200)=>[first,400,600,800].map(x=>[x,x,x]);

function kitchen(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry),live=new LiveService(db,registry,1,1);
  t.after(()=>{live.stop();db.close();});
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  function hire(name,roleId){
    const {account}=signup(db,registry,{username:name,displayName:name,email:name+"@test.invalid",password:randomUUID()});
    if(roleId)db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,house.id,house.region_id,roleId,Date.now());
    return account;
  }
  const owner=hire("PrepOwner","server"),cook=hire("PrepCook","cook");
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=1000000 WHERE id=?")
    .run(owner.characterId,house.id);
  const stock=()=>proteinStock(db,house.id,owner.characterId);
  const buy=(body,who=owner)=>orderProteins(db,house.id,who.characterId,body);
  function open(){
    const shiftId=live.openShift(house.id,owner).id;
    for(const [actor,roleId] of [[owner,"server"],[cook,"cook"]])live.join(actor,shiftId,{kind:"employee",roleId});
    const view=(actor=cook)=>live.view(live.snapshot(shiftId),actor.characterId);
    const available=menu=>availableMains(db,house.id,shiftId).get(menu)??0;
    const slice=(protein,inputs=lines(),runId=randomUUID())=>({
      id:randomUUID(),shiftId,type:"kitchen.portion",payload:{protein,inputs,runId},
    });
    function admit(){
      t.mock.timers.tick(PREP_MS);
      for(const actor of [owner,cook])live.heartbeat(actor,shiftId);
      live.tick();
      assert.equal(view().shift.serviceMode,"open");
    }
    return {shiftId,view,available,admit,slice};
  }
  return {db,live,house,owner,cook,hire,stock,buy,open};
}

test("whole prices save 20% and mixed shipments keep packages separate until sliced",t=>{
  const {buy,stock,owner,cook,hire}=kitchen(t);
  const chef=hire("PrepChef","chef"),before=stock();
  assert.equal(before.catalog.length,3);
  for(const [id,wholeCents] of [["patty",500],["steak",1400],["medallion",2200]]){
    const row=before.catalog.find(c=>c.protein===id);
    assert.ok(row.wholeLabel);
    assert.equal(row.yieldCount,5);
    assert.equal(row.wholeCents,wholeCents);
    assert.equal(row.wholeCents,row.unitCents*row.yieldCount*0.8);
  }
  const first=cart([whole("steak",2),ready("steak",3)],"rush");
  assert.throws(()=>buy(first,cook),{status:403});
  const initial=buy(first,chef);
  assert.equal(initial.receipt.totalCents,2*1400+3*350);
  assert.equal(initial.receipt.instant,true);
  assert.equal(units(initial,"steak"),2);
  assert.equal(portions(initial.stock,"steak"),3);
  assert.deepEqual(initial.receipt.items.find(i=>i.whole),{protein:"steak",whole:2,unitCents:1400});
  assert.equal(buy({...first,items:[...first.items].reverse()},chef).receipt.id,initial.receipt.id);
  assert.throws(()=>buy(first,owner),{status:409});
  for(const line of [whole("steak"),ready("patty",2)])
    assert.throws(()=>buy({...first,items:[line,ready("steak",3)]},chef),{status:409});
  const next=cart([whole("patty"),ready("patty",2),whole("medallion",3)],"express");
  const {receipt}=buy(next);
  assert.equal(receipt.totalCents,500+2*125+3*2200+1500);
  assert.equal(receipt.dueAt,Date.now()+4*3_600_000);
  t.mock.timers.tick(4*3_600_000-1);
  const early=stock();
  assert.equal(units(early,"patty"),0);
  assert.equal(units(early,"medallion"),0);
  assert.equal(portions(early.stock,"patty"),0);
  assert.deepEqual(early.pending,[receipt]);
  t.mock.timers.tick(1);
  for(const delivered of [stock(),buy(next),stock()]){
    assert.equal(units(delivered,"patty"),1);
    assert.equal(units(delivered,"medallion"),3);
    assert.equal(units(delivered,"steak"),2);
    assert.equal(portions(delivered.stock,"patty"),2);
    assert.equal(portions(delivered.stock,"medallion"),0);
    assert.deepEqual(delivered.pending,[]);
    assert.equal(delivered.treasuryCents,before.treasuryCents-initial.receipt.totalCents-receipt.totalCents);
  }
});

test("the 500 serving limit counts packages and rejects malformed or duplicate whole lines",t=>{
  const {buy,stock}=kitchen(t);
  const before=stock();
  for(const items of [
    [whole("steak",101)],[whole("steak",99),ready("medallion",6)],
    [whole("patty",0)],[whole("patty",0.2)],[whole("patty","1")],[whole("patty"),whole("patty")],
    [{...whole("steak"),portions:1}],[{...whole("medallion"),unitCents:1}],
  ])assert.throws(()=>buy(cart(items)),{status:400});
  assert.equal(stock().treasuryCents,before.treasuryCents);
  assert.equal(stock().firstOrder,true);
  const full=buy(cart(["patty","steak","medallion"].flatMap((id,i)=>[whole(id,33),ready(id,i===0?3:1)])));
  assert.equal(full.receipt.items.length,6);
  assert.equal(full.wholeStock.reduce((n,row)=>n+row.units,0),99);
  assert.equal(full.stock.reduce((n,row)=>n+row.portions,0),5);
});

test("unopened packages never reserve menu slots or let the NPC kitchen sell raw stock",t=>{
  const {db,live,hire,stock,buy,open}=kitchen(t);
  buy(cart([whole("patty"),whole("steak"),whole("medallion")]));
  const guest=hire("WaitingGuest","server");
  const {shiftId,view,available,admit}=open();
  admit();
  for(const id of ["house","special","tasting"])assert.equal(available(id),0);
  assert.equal(live.createParty(shiftId,"npc",null,1),null);
  assert.throws(()=>live.join(guest,shiftId,{kind:"guest",partySize:1}),{status:409});
  assert.equal(db.prepare("SELECT COUNT(*) n FROM parties WHERE service_shift_id=?").get(shiftId).n,0);
  assert.deepEqual(view().proteinDrawer,[]);
  assert.equal(stock().wholeStock.reduce((n,row)=>n+row.units,0),3);
});

test("daily NPC packages have no purchase credit and never replenish a player kitchen",t=>{
  const {db,house,stock,buy}=kitchen(t);
  const npc=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND status='active' AND owner_character_id IS NULL LIMIT 1").get();
  buy(cart([whole("patty")]));
  const free=proteinStock(db,npc.id);
  for(const [id,target] of [["patty",5],["steak",3],["medallion",2]]){
    assert.equal(units(free,id),target);
    const lot=takeWhole(db,npc.id,id);
    assert.equal(lot.unitCents,0);
    assert.equal(lot.wholeCents,0);
    assert.equal(units(proteinStock(db,npc.id),id),target-1);
  }
  const paid=takeWhole(db,house.id,"patty");
  assert.equal(paid.unitCents,125);
  assert.equal(paid.wholeCents,500);
  t.mock.timers.tick(86_400_000);
  assert.deepEqual(proteinStock(db,npc.id).wholeStock,free.wholeStock);
  assert.deepEqual(stock().wholeStock,[]);
});

test("curved swipes count the center of the cut and extreme strokes conserve the entire piece",()=>{
  const curved=portionCuts([[200,152,200],...lines().slice(1)]);
  assert.deepEqual(curved.thicknesses,[-12,12,0,0,0]);
  for(const a of [-90,0,90])for(const b of [-90,0,90]){
    const sample=lines().map((row,i)=>row.map(x=>x+(i%2?a:b)));
    const result=portionCuts(sample);
    assert.equal(result.thicknesses.length,5);
    assert.ok(result.thicknesses.every(x=>[-12,-6,0,6,12].includes(x)));
    assert.equal(result.thicknesses.reduce((n,x)=>n+x,0),0);
    assert.ok(result.accuracy>=0 && result.accuracy<=100);
  }
});

test("a server covering prep turns one loin into five actual thicknesses and retries never slice twice",t=>{
  const {db,live,owner,cook,stock,buy,open}=kitchen(t);
  buy(cart([whole("steak",2),whole("patty")]));
  const {view,available,slice}=open();
  assert.equal(view().shift.serviceMode,"prep");
  const cut=slice("steak",lines(176));
  const result=live.handleCommand(owner,cut);
  assert.deepEqual(result.thicknesses,[-12,12,0,0,0]);
  assert.ok(result.accuracy>0 && result.accuracy<100);
  assert.deepEqual(live.handleCommand(owner,cut),result);
  assert.deepEqual(live.handleCommand(owner,{...cut,id:randomUUID()}),result);
  assert.deepEqual(live.handleCommand(owner,slice("steak",lines(),cut.payload.runId)),result);
  const earned=db.prepare("SELECT xp FROM action_progress WHERE character_id=? AND node=?")
    .get(owner.characterId,result.growth.node);
  assert.equal(earned.xp,result.growth.amount);
  assert.throws(()=>live.handleCommand(cook,{...cut,id:randomUUID()}),{status:409});
  assert.throws(()=>live.handleCommand(owner,slice("patty",lines(),cut.payload.runId)),{status:409});
  assert.equal(units(stock(),"steak"),1);
  assert.equal(units(stock(),"patty"),1);
  assert.equal(available("special"),5);
  for(const worker of [owner,cook]){
    const snap=view(worker);
    assert.equal(units(snap,"steak"),1);
    const bins=snap.proteinDrawer.filter(row=>row.protein==="steak");
    assert.deepEqual(bins.map(b=>[b.thickness,b.portions]),[[-12,1],[0,3],[12,1]]);
  }
  const second=live.handleCommand(cook,slice("steak",lines(188)));
  assert.deepEqual(second.thicknesses,[-6,6,0,0,0]);
  assert.equal(units(stock(),"steak"),0);
  assert.equal(available("special"),10);
  assert.throws(()=>live.handleCommand(owner,slice("steak")),{status:409});
  assert.equal(portions(stock().stock,"steak"),10);
});

test("invalid cuts, off-duty staff and closed training cannot spend real inventory",t=>{
  const {live,cook,owner,buy,stock,open}=kitchen(t);
  buy(cart([whole("patty")]));
  const {shiftId,slice}=open();
  for(const bad of [[],lines().slice(1),lines(45),lines(200.1),lines("200"),lines(1001),
      [[200,200],...lines().slice(1)],[...lines(),[900,900,900]]])
    assert.throws(()=>live.handleCommand(cook,slice("patty",bad)),{status:400});
  assert.throws(()=>live.handleCommand(cook,slice("unknown")),{status:400});
  assert.throws(()=>live.handleCommand(cook,slice("patty",lines(),"")),{status:400});
  live.leave(cook,shiftId);
  assert.throws(()=>live.handleCommand(cook,slice("patty")),{status:403});
  live.declareTraining(owner,{shiftId});
  assert.throws(()=>live.handleCommand(owner,slice("patty")),{status:409});
  assert.equal(units(stock(),"patty"),1);
  assert.equal(portions(stock().stock,"patty"),0);
});

test("the earliest valid input wins the last whole package, regardless of packet order",t=>{
  const {live,cook,owner,buy,stock,open}=kitchen(t);
  buy(cart([whole("medallion")]));
  const {shiftId,slice,view}=open();
  t.mock.timers.tick(350);
  const packet=(account,first,ageMs)=>({account,commands:[{
    ...slice("medallion",lines(first)),issuedAt:Date.now()-ageMs,ageMs,
  }]});
  const [[late],[early]]=live.resolveFrame(shiftId,[packet(owner,176,50),packet(cook,200,300)]);
  assert.equal(late.error.status,409);
  assert.equal(early.result.accuracy,100);
  assert.deepEqual(early.result.thicknesses,[0,0,0,0,0]);
  assert.equal(units(stock(),"medallion"),0);
  for(const worker of [cook,owner]){
    const snap=view(worker);
    assert.equal(units(snap,"medallion"),0);
    assert.deepEqual(snap.proteinDrawer.map(row=>({...row})),[{protein:"medallion",thickness:0,portions:5}]);
  }
});

test("on-duty slicing unlocks service and settlement credits the full ready price on each used steak",t=>{
  const {db,live,hire,cook,owner,buy,stock,open}=kitchen(t);
  const guest=hire("SteakGuest","server");
  assert.equal(buy(cart([whole("steak")])).receipt.totalCents,1400);
  const {shiftId,admit,slice,available}=open();
  admit();
  live.handleCommand(cook,slice("steak"));
  assert.equal(available("special"),5);
  const {partyId,snapshot}=live.join(guest,shiftId,{kind:"guest",partySize:1});
  assert.equal(snapshot.proteinDrawer,undefined);
  assert.equal(snapshot.wholeStock,undefined);
  assert.throws(()=>live.handleCommand(guest,slice("steak")),{status:403});
  const {quantity}=db.prepare("SELECT quantity FROM party_orders WHERE party_id=?").get(partyId);
  assert.equal(available("special"),5-quantity);
  live.leave(owner,shiftId);
  live.leave(cook,shiftId);
  for(let i=0;i<45;i++)live.simulateNpc(shiftId);
  assert.equal(portions(stock().stock,"steak"),5-quantity);
  const supplies=orderTotals(db,shiftId).supplies;
  assert.ok(supplies>350*quantity);
  live.closeShift(shiftId);
  const billed=db.prepare("SELECT amount_cents FROM ledger_entries WHERE category='order-supplies' AND reference_id=?").all(shiftId);
  assert.deepEqual(billed.map(row=>row.amount_cents),[-(supplies-350*quantity)]);
});

import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {orderTotals} from "../dist/server/guest-experience.js";
import {LiveService} from "../dist/server/live-service.js";
import {setMenu} from "../dist/server/menu.js";
import {portionCuts} from "../dist/server/protein-prep.js";
import {availableMains,consumeProtein,orderProteins,prepForCourse,proteinStock,takeWhole} from "../dist/server/protein-stock.js";
import {shelf} from "../dist/server/freshness.js";
import {batchChallenge} from "../dist/server/visual-tasks.js";
import {visualAnswer} from "./visual-inputs.mjs";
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

for(const full of [true,false])test(`${full?"full":"partial"} prep covers only the ingredients available for each course and reorder`,t=>{
  const {db,live,house,hire,cook,owner,buy,stock,open}=kitchen(t);
  const guest=hire("DuoGuest","server");
  setMenu(db,house.id,owner.characterId,{mains:["tasting"],drinks:["soda"],bulk:true});
  const pantry=full?{onion:4,cheese:4,basil:4,tomato:2}:{onion:3,cheese:1,basil:2,tomato:1};
  buy(cart([whole("medallion"),...Object.entries(pantry).map(([ingredient,portions])=>({ingredient,portions}))]));
  const {shiftId,admit,slice}=open();
  admit(); // No meat yet, so the guest below gets the first available table.
  live.handleCommand(cook,slice("medallion"));
  const {partyId}=live.join(guest,shiftId,{kind:"guest",partySize:2});
  // Fix the normally random quantity. Every course now needs two servings.
  db.prepare("UPDATE party_orders SET quantity=2 WHERE party_id=?").run(partyId);
  live.leave(owner,shiftId);
  live.leave(cook,shiftId);
  const tickets=activity=>db.prepare(`SELECT context_json FROM service_tasks
    WHERE party_id=? AND activity_id=? ORDER BY rowid`).all(partyId,activity).map(row=>JSON.parse(row.context_json));
  const heat=()=>tickets("cook-heat-control");
  const boards=()=>tickets("cook-knife-prep");
  const counts=()=>Object.fromEntries(stock().pantry.map(row=>[row.ingredient,row.portions]));
  const until=condition=>{
    for(let i=0;i<60 && !condition();i++)live.simulateNpc(shiftId);
    assert.ok(condition(),"the table should reach the next expected station");
  };
  until(()=>heat().length===2);
  assert.ok(heat().every(row=>row.course===1 && row.tomato && row.orderCents===0));
  assert.deepEqual(boards().map(row=>row.prepNeeds),full?[]:[[0]],"the starter uses only tomatoes");
  assert.deepEqual(counts(),{...pantry,tomato:0});
  assert.equal(portions(stock().stock,"medallion"),5,"the first course consumes no steak");
  until(()=>heat().length===4);
  assert.deepEqual(boards().map(row=>row.prepNeeds),full?[]:[[0],[3]],"only cheese is short for the main");
  assert.deepEqual(counts(),full?{onion:2,cheese:2,basil:2,tomato:0}:{onion:1,cheese:0,basil:0,tomato:0});
  const call={shiftId,id:randomUUID(),type:"guest.reorder",payload:{main:"tasting"}};
  const receipt=live.handleCommand(guest,call);
  assert.deepEqual(live.handleCommand(guest,call),receipt);
  // Previously saved paired tickets still need two real sets of ingredients.
  db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.quantity',2) WHERE id=?").run(receipt.taskId);
  until(()=>db.prepare("SELECT departed_at FROM parties WHERE id=?").get(partyId).departed_at!==null);
  assert.deepEqual(counts(),{onion:0,cheese:0,basil:0,tomato:0});
  assert.equal(portions(stock().stock,"medallion"),1,"only the four steaks consume meat");
  const prep=boards();
  assert.equal(prep.length,full?0:3);
  if(!full){
    assert.deepEqual(prep.find(row=>row.course===1 && !row.reorderStage).prepNeeds,[0],"only one tomato remains for two plates");
    assert.deepEqual(prep.find(row=>row.course===2).prepNeeds,[3]);
    assert.deepEqual(prep.find(row=>row.reorderStage==="prep").prepNeeds,[2,3,1]);
  }
  const pans=heat();
  assert.equal(pans.length,6);
  const verify=(group,credits,used)=>{
    assert.deepEqual(group.map(row=>row.plate),[1,2]);
    assert.deepEqual(group.map(row=>row.ingredientCents),credits);
    assert.ok(group.every(row=>row.preparedUsed===used));
  };
  const starters=pans.filter(row=>!row.reorderStage && row.course===1);
  const mains=pans.filter(row=>!row.reorderStage && row.course===2);
  const additional=pans.filter(row=>row.reorderStage==="cook");
  verify(starters,full?[25,25]:[25,0],full?2:1);
  verify(mains,full?[90,90]:[90,45],full?6:5);
  verify(additional,full?[90,90]:[30,0],full?6:1);
  assert.ok(starters.every(row=>row.tomato && !row.proteinUsed && row.orderCents===0));
  assert.ok([...mains,...additional].every(row=>!row.tomato && row.proteinUsed==="medallion" && row.orderCents===2500));
  assert.equal(tickets("server-delivery-seat-match").length,3,"one starter delivery, one main and one additional order");
  assert.equal(tickets("server-split-payment").length,1,"all courses and extra plates share a bill");
  const {supplies}=orderTotals(db,shiftId);
  assert.equal(supplies,4*2500*0.8);
  live.closeShift(shiftId);
  // Tomatoes accompany the included course, so they belong to regular
  // operating costs. Only four priced steaks offset this supply charge.
  const billed=db.prepare("SELECT amount_cents FROM ledger_entries WHERE category='order-supplies' AND reference_id=?").all(shiftId);
  assert.deepEqual(billed.map(row=>row.amount_cents),[-(supplies-4*550-(full?360:165))]);
});

const minute=60_000;
const day=1440*minute;
const tray=(ingredient,portions=1)=>({ingredient,portions});
const pack=(ingredient,whole=1)=>({ingredient,whole});
const find=(snapshot,id="tomato")=>snapshot.pantry.find(item=>item.ingredient===id);

test("mixed deliveries age from scheduled arrival even offline, bulk lasts longer and waste never debits twice",t=>{
  const {stock,buy}=kitchen(t);
  for(const items of [[tray("tomato"),tray("tomato")],[pack("basil",100),ready("steak")],
    [pack("olive")],[{...pack("cheese"),protein:"patty"}],[{...pack("basil"),portions:1}]])
    assert.throws(()=>buy(cart(items)),{status:400});
  const opening=buy(cart([pack("onion"),tray("basil",3),ready("patty")]));
  assert.equal(opening.receipt.totalCents,120+45+125);
  assert.equal(find(opening,"basil").expiresAt,Date.now()+4*day);
  assert.equal(find(opening,"onion").expiresAt,null);
  const next=cart([tray("cheese",3),pack("cheese"),whole("patty")],"rush");
  const second=buy(next);
  assert.equal(second.receipt.totalCents,135+180+500+3500);
  assert.equal(find(second,"cheese").whole,0);
  t.mock.timers.tick(12*day+60*minute);
  for(const data of [stock(),buy(next),stock()]){
    assert.equal(data.treasuryCents,second.treasuryCents);
    assert.equal(find(data,"cheese").whole,1);
    assert.equal(find(data,"cheese").portions,0);
    assert.equal(find(data,"cheese").wastedCents,135);
    assert.equal(find(data,"basil").wastedCents,45);
    assert.equal(find(data,"onion").whole,1);
    assert.equal(portions(data.stock,"patty"),0);
  }
  t.mock.timers.tick(12*day);
  const gone=stock();
  assert.equal(gone.treasuryCents,second.treasuryCents);
  assert.equal(find(gone,"cheese").whole,0);
  assert.equal(find(gone,"cheese").wastedCents,315);
  assert.equal(find(gone,"onion").wastedCents,120);
  assert.equal(units(gone,"patty"),0);
});

test("stock loses 10–20% in its first window, then drops rapidly. Slicing preserves age",t=>{
  const {buy,stock,open,cook,live,db,house}=kitchen(t);
  for(const [item,days,loss] of [["steak",7,15],["tomato",5,15],["basil",3,20],["onion",7,12],["cheese",10,10]]){
    const curve=shelf(item),end=curve.discardAt(0);
    assert.equal(curve.quality(end,0),100);
    assert.equal(curve.quality(end,days*day),100-loss);
    assert.ok(curve.quality(end,days*day+day)<=45);
    assert.equal(curve.quality(end,end),0);
  }
  buy(cart([whole("steak"),ready("patty",3),tray("cheese",2)]));
  t.mock.timers.tick(7*day);
  const {shiftId,slice}=open();
  assert.equal(consumeProtein(db,house.id,"patty").quality,85);
  const cuts=live.handleCommand(cook,slice("steak"));
  assert.equal(cuts.expiresAt,Date.now()+5.5*day);
  assert.equal(consumeProtein(db,house.id,"steak").quality,93);
  assert.deepEqual(prepForCourse(db,shiftId,"tasting",1,2,false).ingredientQuality,[93,93]);
  t.mock.timers.tick(day);
  assert.equal(consumeProtein(db,house.id,"patty").quality,43);
  t.mock.timers.tick(day);
  assert.equal(portions(stock().stock,"patty"),0);
});

test("batch accuracy determines usable yield and waste, oldest portions go first and a retry never consumes more",t=>{
  const {live,stock,buy,open,cook,owner,db}=kitchen(t);
  buy(cart([tray("tomato",2),pack("tomato",3)]));
  const {shiftId}=open();
  const ideal=visualAnswer(batchChallenge(shiftId,"Tomato"));
  function batch(dy){
    return {id:randomUUID(),shiftId,type:"kitchen.prep",payload:{ingredient:"tomato",
      runId:randomUUID(),inputs:ideal.map(p=>p+dy*1024)}};
  }
  assert.throws(()=>live.handleCommand(cook,batch(50)),{status:400});
  assert.equal(find(stock()).whole,3);
  t.mock.timers.tick(minute);
  // Keep the middle swipe comfortably between the 65 and 85 yield thresholds.
  for(const [dy,n] of [[0,5],[18,4],[23,3]]){
    const command=batch(dy);
    const result=live.handleCommand(cook,command);
    assert.equal(result.portions,n);
    assert.equal(result.trim,5-n);
    assert.deepEqual(live.handleCommand(cook,{...command,id:randomUUID()}),result);
    assert.throws(()=>live.handleCommand(owner,{...command,id:randomUUID()}),{status:409});
  }
  assert.throws(()=>live.handleCommand(owner,batch(0)),{status:409});
  assert.equal(find(stock()).wastedCents,60);
  assert.equal(find(stock()).expiring,2);
  assert.deepEqual(prepForCourse(db,shiftId,"house",1,1),{preparedUsed:1,prepNeeds:[],ingredientCredits:[25]});
  assert.equal(find(stock()).expiring,1);
  t.mock.timers.tick(6*day-minute);
  assert.equal(find(stock()).portions,12);
  assert.equal(find(stock()).wastedCents,85);
  t.mock.timers.tick(minute);
  assert.equal(find(stock()).portions,0);
  assert.equal(find(stock()).wastedCents,325);
  assert.deepEqual(prepForCourse(db,shiftId,"house",1,1),{preparedUsed:0,prepNeeds:[0],ingredientCredits:[0]});
});

test("expired hand cuts protect only existing commitments until service ends",t=>{
  const {live,stock,buy,cook,open,db,hire}=kitchen(t);
  buy(cart([whole("steak")]));
  const guest=hire("LastSteak","server");
  const {shiftId,slice,admit,available}=open();
  admit();
  live.handleCommand(cook,slice("steak"));
  const {partyId}=live.join(guest,shiftId,{kind:"guest",partySize:1});
  const {quantity}=db.prepare("SELECT quantity FROM party_orders WHERE party_id=?").get(partyId);
  const expiry=stock().meatDates.find(r=>r.protein==="steak").expiresAt;
  db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(expiry+minute,shiftId);
  t.mock.timers.tick(expiry-Date.now());
  assert.equal(available("special"),0);
  assert.equal(portions(stock().stock,"steak"),quantity);
  assert.equal(stock().meatDates.find(r=>r.protein==="steak").wasted,5-quantity);
  t.mock.timers.tick(minute);
  assert.equal(portions(stock().stock,"steak"),0);
  assert.equal(stock().meatDates.find(r=>r.protein==="steak").wasted,5);
});

test("upgrading a stocked NPC kitchen seeds missing ingredients without refilling meat",t=>{
  const {db}=kitchen(t);
  const {id}=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND status='active' AND owner_character_id IS NULL LIMIT 1").get();
  proteinStock(db,id);
  takeWhole(db,id,"steak");
  db.prepare("DELETE FROM ingredient_lots WHERE restaurant_id=?").run(id);
  db.prepare("UPDATE npc_protein_deliveries SET ingredients_seeded=0 WHERE restaurant_id=?").run(id);
  for(const data of [proteinStock(db,id),proteinStock(db,id)]){
    assert.deepEqual(data.pantry.map(r=>r.whole),[4,4,4,4]);
    assert.equal(data.wholeStock.find(r=>r.protein==="steak").units,2);
  }
});

import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {availableMains,proteinCatalog} from "../dist/server/protein-stock.js";
import {orderTotals} from "../dist/server/guest-experience.js";
import {LiveService} from "../dist/server/live-service.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {train} from "../dist/server/training.js";

const registry=loadContent();
const HOUR=3_600_000;
const item=(protein,portions)=>({protein,portions});
const order=(items,shipping="standard")=>({requestId:randomUUID(),shipping,items});
const count=(stock,protein)=>stock.filter(bin=>bin.protein===protein).reduce((n,bin)=>n+bin.portions,0);

test("kitchen stock shows every active dish sharing a cut, including custom selections",()=>{
  const board={mains:["house","smash","special"],variations:{house:"smokehouse"},prices:{}};
  const catalog=proteinCatalog(board);
  assert.deepEqual(catalog.find(c=>c.protein==="patty").dishes,["Smokehouse burger","Double smash burger"]);
  assert.deepEqual(catalog.find(c=>c.protein==="steak").dishes,["Butter-basted steak"]);
  assert.deepEqual(catalog.find(c=>c.protein==="salmon").dishes,[]);
});

async function kitchen(t,timed=false) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry),live=new LiveService(db,registry,1,1,false,timed);
  const server=createHttpServer(db,registry,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop();db.close();});
  const site=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  const hire=(name,role)=>{
    const {account,sessionToken}=signup(db,registry,{username:name,displayName:name,email:name+"@test.invalid",password:randomUUID()});
    if(role)db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,site.id,site.region_id,role,Date.now());
    return {...account,sessionToken};
  };
  const owner=hire("OwnerPat");
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=1000000 WHERE id=?")
    .run(owner.characterId,site.id);
  const funds=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(site.id).treasury_cents;
  const orders=()=>db.prepare("SELECT amount_cents FROM ledger_entries WHERE restaurant_id=? AND category='protein-purchase' AND reference_type='protein-order'").all(site.id);
  async function request(actor,payload,status=200) {
    const response=await fetch("http://127.0.0.1:"+server.address().port+"/v1/restaurants/"+site.id+"/proteins",{
      method:payload?"POST":"GET",
      headers:{"content-type":"application/json",authorization:"Bearer "+(actor?.sessionToken??"")},
      body:JSON.stringify(payload),
    });
    const result=await response.json();
    assert.equal(response.status,status,JSON.stringify(result));
    return result;
  }
  function open(pairs) {
    const shiftId=live.openShift(site.id,owner).id;
    for(const [account,roleId] of pairs)live.join(account,shiftId,{kind:"employee",roleId});
    const view=account=>live.view(live.snapshot(shiftId),account.characterId);
    const send=(account,type,payload)=>live.handleCommand(account,{id:randomUUID(),shiftId,type,payload});
    const ticket=(account,context)=>{
      const taskId=live.createTask(shiftId,"cook-heat-control",null,null,context,110);
      const {challenge}=send(account,"task.claim",{taskId,visual:true});
      return {challenge,step:{taskId,phase:0}};
    };
    const admit=()=>{
      t.mock.timers.tick(PREP_MS);
      for(const [account] of pairs)live.heartbeat(account,shiftId);
      live.tick();
      assert.equal(live.snapshot(shiftId).shift.serviceMode,"open");
    };
    return {shiftId,view,send,ticket,admit};
  }
  return {db,live,site,owner,hire,request,open,funds,orders};
}

test("order authorization follows ownership, a chef job or temporary chef duty",async t=>{
  const {live,owner,hire,request,open,orders}=await kitchen(t);
  const chef=hire("HiredChef","chef"),cover=hire("CoverChef","cook"),outsider=hire("Elsewhere");
  const trial=order([item("steak",2)]);
  await request(null,trial,401);
  for(const account of [cover,outsider]){
    const info=await request(account);
    assert.equal(info.eligible,false);
    assert.equal(info.treasuryCents,null);
    assert.deepEqual(info.pending,[]);
    await request(account,trial,403);
  }
  assert.equal((await request(owner)).firstOrder,true);
  assert.equal((await request(chef,trial)).receipt.instant,true);
  const {shiftId}=open([[cover,"chef"]]);
  assert.equal((await request(cover,order([item("patty",1)]))).receipt.instant,false);
  live.leave(cover,shiftId);
  await request(cover,order([item("patty",1)]),403);
  assert.deepEqual((await request(outsider)).pending,[]);
  assert.equal(orders().length,2);
});

test("a mixed first shipment arrives once, bills the treasury once and cannot be replayed by another buyer",async t=>{
  const {owner,hire,request,funds,orders}=await kitchen(t);
  const chef=hire("SecondBuyer","chef");
  const requestBody={...order([item("patty",9),item("steak",40),item("medallion",12)],"rush"),firstOrder:true};
  const before=funds();
  const bought=await request(owner,requestBody);
  const {stock,receipt}=bought;
  assert.equal(receipt.subtotalCents,9*125+40*350+12*550);
  assert.equal(receipt.totalCents,receipt.subtotalCents);
  assert.equal(receipt.shippingCents,0);
  assert.equal(receipt.instant,true);
  assert.equal(receipt.dueAt,Date.now());
  assert.equal(bought.firstOrder,false);
  assert.deepEqual(bought.pending,[]);
  for(const {protein,portions} of requestBody.items)assert.equal(count(stock,protein),portions);
  assert.ok(stock.every(bin=>[-12,-6,0,6,12].includes(bin.thickness) && Number.isInteger(bin.portions)));
  assert.deepEqual(stock.filter(bin=>bin.protein==="steak" && bin.portions>0).map(bin=>bin.thickness),[-12,-6,0,6,12]);
  const retry=await request(owner,requestBody);
  assert.equal(retry.receipt.id,receipt.id);
  assert.deepEqual(retry.stock,stock);
  await request(owner,{...requestBody,items:[item("patty",2)]},409);
  await request(chef,requestBody,409);
  const stale=await request(chef,{...requestBody,requestId:randomUUID()},409);
  assert.match(stale.error.message,/first order/);
  assert.deepEqual((await request(owner)).pending,[]);
  assert.equal(funds(),before-receipt.totalCents);
  assert.deepEqual(orders().map(entry=>entry.amount_cents),[-receipt.totalCents]);
});

test("one prepaid steak serves one guest, the NPC kitchen uses it, and settlement credits the deposit once",async t=>{
  const {owner,db,live,site,open,request}=await kitchen(t);
  await request(owner,order([item("steak",1)]));
  const {shiftId,admit}=open([]);
  admit();
  const tables=db.prepare(`SELECT o.menu_id,o.quantity,o.offered_json,p.id FROM party_orders o
    JOIN parties p ON o.party_id=p.id WHERE p.service_shift_id=?`).all(shiftId);
  assert.equal(tables.length,1);
  assert.equal(tables[0].menu_id,"special");
  assert.deepEqual(JSON.parse(tables[0].offered_json),["special"]);
  assert.equal(tables[0].quantity,1);
  assert.equal(availableMains(db,site.id,shiftId).get("special"),0);
  assert.equal(count((await request(owner)).stock,"steak"),1,"taking an order should not select a size");
  for(let i=0;i<45;i++)live.simulateNpc(shiftId);
  assert.equal(count((await request(owner)).stock,"steak"),0);
  assert.equal(live.createParty(shiftId,"npc",null,1),null);
  const committed=orderTotals(db,shiftId).supplies;
  assert.ok(committed>=640);
  live.closeShift(shiftId);
  const billed=db.prepare("SELECT amount_cents FROM ledger_entries WHERE category='order-supplies' AND reference_id=?").get(shiftId);
  assert.equal(-billed.amount_cents,committed-350);
});

test("invalid carts and insufficient funds leave the kitchen and first-shipment allowance intact",async t=>{
  const {db,owner,site,request,funds,orders}=await kitchen(t);
  const before=funds();
  for(const items of [
    [],[item("mystery",1)],[item("steak",0)],[item("patty",1.5)],[item("steak",250),item("patty",251)],
    [item("steak",2),item("steak",1)],[{...item("patty",5),unitCents:1}],[{...item("steak",2),thickness:12}],
  ]){
    await request(owner,order(items),400);
  }
  await request(owner,order([item("steak",2)],"instant"),400);
  assert.equal(funds(),before);
  db.prepare("UPDATE restaurants SET treasury_cents=100 WHERE id=?").run(site.id);
  await request(owner,order([item("patty",1)]),409);
  const info=await request(owner);
  assert.equal(info.firstOrder,true);
  assert.equal(count(info.stock,"patty"),0);
  assert.deepEqual(info.pending,[]);
  assert.equal(funds(),100);
  assert.equal(orders().length,0);
});

test("standard, express and rush orders charge at purchase and arrive exactly at their separate deadlines",async t=>{
  const {owner,request,orders,funds}=await kitchen(t);
  await request(owner,order([item("steak",1)]));
  const initial=funds(),start=Date.now();
  let charged=0;
  for(const [method,hours,fee,quantity] of [["standard",24,0,1],["express",4,1500,2],["rush",1,3500,3]]){
    const {receipt}=await request(owner,order([item("patty",quantity)],method));
    assert.equal(receipt.shipping,method);
    assert.equal(receipt.shippingCents,fee);
    assert.equal(receipt.totalCents,quantity*125+fee);
    assert.equal(receipt.orderedAt,start);
    assert.equal(receipt.dueAt,start+hours*HOUR);
    assert.equal(receipt.instant,false);
    charged+=receipt.totalCents;
    assert.equal(funds(),initial-charged);
  }
  for(const [hours,previous,next,pending] of [[1,0,3,2],[4,3,5,1],[24,5,6,0]]){
    t.mock.timers.tick(start+hours*HOUR-Date.now()-1);
    const early=await request(owner);
    assert.equal(early.pending.length,pending+1);
    assert.equal(count(early.stock,"patty"),previous);
    t.mock.timers.tick(1);
    const arrived=await request(owner);
    assert.equal(arrived.pending.length,pending);
    assert.equal(count(arrived.stock,"patty"),next);
    assert.deepEqual((await request(owner)).stock,arrived.stock);
  }
  assert.equal(orders().length,4);
});

test("two cooks competing for a final cut consume it only once, leaving no phantom stock or extra burner",async t=>{
  const {owner,hire,open,request,live}=await kitchen(t);
  const first=hire("Quinn","cook"),second=hire("Alex","cook");
  await request(owner,order([item("patty",1),item("steak",4)]));
  const {shiftId,view,ticket,admit}=open([[first,"cook"],[second,"cook"]]);
  admit();
  const cut=view(first).proteinDrawer.find(bin=>bin.protein==="patty" && bin.portions);
  const rows=[first,second].map((worker,index)=>{
    const {step}=ticket(worker,{menuId:"house",quantity:2,plate:index+1});
    return {id:randomUUID(),shiftId,type:"kitchen.start",payload:{...step,thicknessPct:cut.thickness}};
  });
  assert.equal(count(view(second).proteinDrawer,"patty"),1);
  const free=view(first).kitchen.available;
  t.mock.timers.tick(100);
  const packet=(account,i,ageMs)=>({account,commands:[{...rows[i],issuedAt:Date.now()-ageMs,ageMs}]});
  const [[late],[early]]=live.resolveFrame(shiftId,[packet(second,1,20),packet(first,0,80)]);
  assert.equal(late.error.status,409);
  assert.equal(early.result.portion.thicknessPct,cut.thickness);
  assert.equal(live.handleCommand(first,rows[0]).panLabel,early.result.panLabel);
  assert.throws(()=>live.handleCommand(second,{...rows[1],id:randomUUID(),payload:{taskId:rows[1].payload.taskId,phase:0}}),{status:409});
  for(const worker of [first,second]){
    const snap=view(worker);
    assert.equal(snap.kitchen.available,free-1);
    assert.equal(count(snap.proteinDrawer,"patty"),0);
    assert.equal(count(snap.proteinDrawer,"steak"),4);
  }
  assert.equal(count((await request(owner)).stock,"patty"),0);
  t.mock.timers.tick(24*HOUR);
  assert.equal(count((await request(owner)).stock,"patty"),0,"player kitchens never receive the NPC restock");
});

test("practice, nonmeat steps and failed starts leave the cut count unchanged",async t=>{
  const {owner,hire,open,request,live,db,site}=await kitchen(t,true);
  const cook=hire("Erin","cook");
  train(db,registry,cook.characterId,{starter:true,points:1,skills:["cook-fundamental-1"],strengths:Array(5).fill("dexterity")});
  const {shiftId,view,send,ticket,admit}=open([[cook,"cook"]]);
  const drill={shiftId,kind:"sear",roleId:"cook",menuId:"house",drinkId:"soda",requestId:randomUUID()};
  const sample=live.practice(cook,drill);
  live.practice(cook,{...drill,example:sample.example,startCooking:true});
  live.practice(cook,{shiftId,leave:true});
  assert.equal(count(view(cook).proteinDrawer,"patty"),0);
  await request(owner,order([item("steak",1)]));
  admit();
  const {challenge,step}=ticket(cook,{menuId:"special"});
  const only=view(cook).proteinDrawer.find(bin=>bin.protein==="steak" && bin.portions);
  const missing=only.thickness===0?6:0;
  assert.throws(()=>send(cook,"kitchen.start",{...step,thicknessPct:missing}),{status:409});
  assert.throws(()=>send(cook,"kitchen.start",{...step,thicknessPct:String(only.thickness)}),{status:400});
  const state=db.prepare("UPDATE object_instances SET state=? WHERE restaurant_id=? AND definition_id='range'");
  state.run("broken",site.id);
  assert.throws(()=>send(cook,"kitchen.start",step),{status:409});
  assert.equal(count(view(cook).proteinDrawer,"steak"),1);
  state.run("operational",site.id);
  assert.equal(view(cook).hygiene.dirty,false);
  const start=send(cook,"kitchen.start",step);
  assert.equal(view(cook).hygiene.reason,"Raw meat");
  assert.equal(start.portion.thicknessPct,only.thickness);
  assert.equal(count(view(cook).proteinDrawer,"steak"),0);
  t.mock.timers.tick(Math.ceil(challenge.target*start.panScale));
  assert.ok(send(cook,"kitchen.turn",{...step,rotation:90}).success);
  const next={...step,phase:1};
  const butter=send(cook,"kitchen.start",next);
  assert.equal(butter.portion,undefined);
  assert.equal(count(view(cook).proteinDrawer,"steak"),0);
});

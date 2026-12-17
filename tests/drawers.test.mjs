import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {drawerView,ensureDrawers,stockCarry,pickStock,dropStock,returnStock,stockInTransit} from "../dist/server/drawers.js";
import {LiveService} from "../dist/server/live-service.js";
import {pantry,produce,storeIngredient,prepToOrder,missingProduce} from "../dist/server/pantry.js";
import {portionWhole} from "../dist/server/protein-prep.js";
import {availableMains,consumeProtein,drawerStock,orderProteins,prepForCourse,proteinStock,receive,totalCuts} from "../dist/server/protein-stock.js";

const registry=loadContent(),house="rr-bellwether";
function kitchen(t,career=false){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry);
  const live=career?LiveService.career(db,registry):new LiveService(db,registry,1,1);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,registry,{username:"StockCook",displayName:"Rory",email:"cook@test.invalid",password:randomUUID()});
  const worker=account.characterId;
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=? WHERE id=?").run(worker,house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:"cook"});
  const add=(protein,n,thickness=0,hand=0,cents=125,ms=900000)=>{
    db.prepare(`INSERT INTO protein_lots(restaurant_id,protein,thickness,hand_cut,portions,unit_cents,expires_at)
      VALUES(?,?,?,?,?,?,?)`).run(house,protein,thickness,hand,n,cents,Date.now()+ms);
  };
  const item=id=>drawerView(db,house).flatMap(d=>d.items).find(i=>i.id===id);
  const buy=items=>orderProteins(db,house,worker,{requestId:randomUUID(),firstOrder:true,items});
  const veg=(id,n,whole=0)=>storeIngredient(db,house,null,produce.find(p=>p.ingredient===id),whole,n,Date.now());
  const pick=(kind,id,n,who=worker)=>pickStock(db,house,shift,who,kind,id,n);
  const drop=(who=worker)=>dropStock(db,house,shift,who);
  return {db,live,account,shift,worker,add,veg,item,buy,pick,drop};
}

test("a cook has to collect a crate inside the walk-in and deliver it at the grill, once",t=>{
  const {db,live,account,shift,worker,add}=kitchen(t,true);
  add("steak",4);
  const view=()=>live.view(live.snapshot(shift),worker);
  const steak=()=>view().drawers.find(d=>d.kind==="protein").items.find(i=>i.id==="steak");
  const send=(payload,id=randomUUID())=>live.handleCommand(account,{id,type:"floor.stock",shiftId:shift,payload});
  const stand=({x,y})=>db.prepare(`UPDATE shift_presences SET position_x=?,position_y=?
    WHERE service_shift_id=? AND character_id=?`).run(x,y,shift,worker);
  const {layout}=view(),room=layout.walkIn;
  const range=layout.objects.find(o=>o.definitionId==="range");
  const grill=layout.interactionPoints[range.id][0];
  const pick={action:"pick",kind:"protein",item:"steak",count:2},drop={action:"drop"};
  const pickupId=randomUUID(),dropId=randomUUID();
  stand(grill);
  assert.throws(()=>send(pick),/closer to the walk-in/);
  assert.equal(steak().reserve,4);
  stand({x:room.x+.5,y:room.y+.5});
  const picked=send(pick,pickupId);
  assert.equal(picked.stockCarry.count,2);
  assert.deepEqual(send(pick,pickupId),picked);
  assert.throws(()=>send(pick),/carrying/);
  assert.throws(()=>send(drop),/Walk to the grill/);
  assert.equal(steak().reserve,2);
  assert.equal(steak().ready,0);
  assert.deepEqual(view().stockCarry,picked.stockCarry);
  stand(grill);
  const delivered=send(drop,dropId);
  assert.deepEqual(delivered.stocked,picked.stockCarry);
  assert.deepEqual(send(drop,dropId),delivered);
  assert.throws(()=>send(drop),/Pick up a crate/);
  assert.equal(view().stockCarry,undefined);
  assert.equal(steak().ready,2);
  assert.equal(steak().reserve,2);
});

test("the first drawer split happens once and a depleted drawer cannot cook from the walk-in",t=>{
  const {db,shift,add,item,veg}=kitchen(t);
  add("patty",30);
  veg("tomato",40);
  assert.deepEqual(drawerView(db,house),[]);
  assert.equal(drawerStock(db,house)[0].portions,30);
  ensureDrawers(db,house);
  assert.equal(item("patty").ready,13);
  assert.equal(item("tomato").ready,20);
  for(let i=0;i<13;i++)consumeProtein(db,house,"patty");
  ensureDrawers(db,house);
  assert.deepEqual(drawerStock(db,house),[]);
  assert.throws(()=>consumeProtein(db,house,"patty"),/walk-in/);
  assert.equal(availableMains(db,house,shift,true).get("house"),17);
  assert.equal(proteinStock(db,house).stock[0].portions,17);
  assert.equal(item("patty").reserve,17);
});

test("restock holds one real load across lots and preserves cut, thickness, cost, and expiration",t=>{
  const {db,shift,worker,add,item,pick,drop}=kitchen(t);
  ensureDrawers(db,house);
  add("steak",3,6,1,287,90000);
  add("steak",2,-6,0,350,60000);
  assert.throws(()=>pick("protein","steak",1.5),/whole number/);
  assert.throws(()=>pickStock(db,"other",shift,worker,"protein","steak",2),/unavailable/);
  const load=pick("protein","steak",4);
  assert.deepEqual(stockCarry(db,shift,worker),load);
  assert.equal(stockInTransit(db,house,"protein"),16);
  assert.equal(stockInTransit(db,house,"protein","steak"),4);
  assert.equal(item("steak").reserve,1);
  assert.equal(item("steak").ready,0);
  assert.throws(()=>pick("protein","steak",1),/carrying/);
  assert.throws(()=>pick("protein","steak",2,"npc"),/walk-in/);
  pick("protein","steak",1,"npc");
  assert.equal(drawerView(db,house)[0].held,20);
  returnStock(db,shift,"npc");
  assert.deepEqual(drop(),load);
  assert.throws(()=>drop(),/Collect/);
  assert.equal(item("steak").ready,4);
  assert.equal(consumeProtein(db,house,"steak",6,true).costCents,287);
  assert.equal(consumeProtein(db,house,"steak",-6,false).costCents,350);
  t.mock.timers.tick(60001);
  receive(db,house,Date.now());
  assert.equal(item("steak").ready,1);
  assert.equal(item("steak").reserve,1);
  pick("protein","steak",1);
  t.mock.timers.tick(30000);
  receive(db,house,Date.now());
  assert.equal(stockCarry(db,shift,worker),null);
  assert.throws(()=>drop(),/Collect/);
  assert.equal(totalCuts(db,house).length,0);
});

test("full drawers swap a surplus on deposit, with capacity reserved for concurrent loads",t=>{
  const {db,shift,add,pick,drop,item}=kitchen(t);
  ensureDrawers(db,house);
  add("steak",30);
  add("patty",10);
  assert.throws(()=>pick("protein","steak",7),/smaller/);
  for(const n of [6,6,6]){pick("protein","steak",n);drop()}
  pick("protein","steak",2);
  assert.throws(()=>pick("protein","steak",1,"npc"),/room/);
  drop();
  pick("protein","patty",5);
  assert.equal(item("steak").ready,20);
  drop();
  assert.equal(item("steak").ready,16);
  assert.equal(item("steak").reserve,14);
  assert.equal(item("patty").ready,5);
  assert.equal(drawerView(db,house)[0].used,79);
  pick("protein","patty",1);
  pick("protein","patty",1,"npc");
  returnStock(db,shift);
  assert.equal(drawerView(db,house)[0].held,0);
  assert.equal(item("patty").reserve,5);
});

test("a ticket waits for ordered produce and uses the original dated pan once the delivery reaches prep",t=>{
  const {db,shift,buy,pick,drop}=kitchen(t);
  ensureDrawers(db,house);
  buy([{ingredient:"tomato",portions:5}]);
  const tomatoes=(all=false)=>pantry(db,house,all).find(i=>i.ingredient==="tomato");
  const initial=tomatoes(true);
  assert.equal(initial.portions,5);
  assert.equal(tomatoes().portions,0);
  const ticket=prepForCourse(db,shift,"house",1,2);
  assert.equal(missingProduce(db,house,ticket),"tomato");
  assert.throws(()=>prepToOrder(db,house,ticket,Date.now(),100),/walk-in/);
  pick("produce","tomato",3);
  assert.equal(missingProduce(db,house,ticket),"tomato");
  drop();
  assert.equal(missingProduce(db,house,ticket),null);
  assert.deepEqual(prepToOrder(db,house,ticket,Date.now(),100),[]);
  assert.deepEqual(ticket.ingredientCredits,[25,25]);
  assert.equal(tomatoes().portions,1);
  assert.equal(tomatoes(true).portions,3);
  assert.equal(tomatoes().expiresAt,initial.expiresAt);
  assert.equal(tomatoes().batches[0].date,initial.batches[0].date);
});

test("hand cuts fill only the last slot and a crowded produce drawer still allows slicing to order",t=>{
  const {db,shift,worker,add,buy,veg,pick,drop,item}=kitchen(t);
  ensureDrawers(db,house);
  buy([{protein:"steak",whole:1}]);
  add("steak",19);
  for(const n of [6,6,6,1]){pick("protein","steak",n);drop()}
  const inputs=[200,400,600,800].map(n=>[n,n,n]);
  const payload={runId:randomUUID(),protein:"steak",inputs};
  const run=()=>portionWhole(db,house,shift,worker,payload,Date.now());
  const answer=run();
  assert.deepEqual(run(),answer);
  assert.equal(answer.overflow,4);
  assert.equal(item("steak").ready,20);
  assert.equal(item("steak").reserve,4);
  assert.equal(drawerStock(db,house).find(c=>c.handCut).portions,1);
  veg("onion",40);
  for(const n of [12,12,12,4]){pick("produce","onion",n);drop()}
  veg("tomato",0,2);
  const ticket=prepForCourse(db,shift,"house",1,2);
  const [cut]=prepToOrder(db,house,ticket,Date.now(),100);
  assert.equal(cut.used,2);
  assert.equal(cut.left,3);
  assert.equal(cut.overflow,3);
  assert.equal(item("tomato").reserve,3);
  assert.equal(item("tomato").ready,0);
  assert.equal(pantry(db,house).find(i=>i.ingredient==="tomato").whole,1);
});

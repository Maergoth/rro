import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {drawerView,pickStock,stockCarry,returnStock} from "../dist/server/drawers.js";
import {recoverySpot} from "../dist/server/recovery-spots.js";
import {npcServerId} from "../dist/server/host-rotation.js";
import {orderProteins} from "../dist/server/protein-stock.js";
import {PREP_MS} from "../dist/server/shift-prep.js";

const registry=loadContent();
test("a player café's first purchase after opening goes through the walk-in before either drawer fills",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry),live=LiveService.career(db,registry);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,registry,{username:"StockRoom",displayName:"Alex",email:"stock@test.invalid",password:randomUUID()});
  const house="rr-bellwether";
  db.prepare("UPDATE restaurants SET is_npc=0,npc_staff=1,owner_character_id=? WHERE id=?").run(account.characterId,house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:"manager"});
  const {receipt}=orderProteins(db,house,account.characterId,{requestId:randomUUID(),firstOrder:true,
    items:[{protein:"patty",portions:10},{ingredient:"tomato",portions:10}]});
  assert.ok(receipt.instant);
  const stock=()=>drawerView(db,house).flatMap(d=>d.items.map(i=>[i.id,i.ready,i.reserve]));
  assert.deepEqual(stock(),[["patty",0,10],["tomato",0,10]]);
  t.mock.timers.tick(PREP_MS);
  live.heartbeat(account,shift);
  live.advancePrep(Date.now());
  const carried=new Set();
  for(let i=0;i<150 && stock().some(([,ready])=>ready===0);i++){
    t.mock.timers.tick(1000);
    live.heartbeat(account,shift);
    live.tick();
    for(const {npc} of live.snapshot(shift).dutySlots)
      if(npc?.stockCarry)carried.add(npc.stockCarry.item);
  }
  assert.deepEqual(carried,new Set(["tomato","patty"]));
  assert.deepEqual(stock(),[["patty",4,6],["tomato",4,6]]);
});

function line(t,kind,initial=0,house="rr-bellwether"){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry),live=LiveService.career(db,registry);
  t.after(()=>{live.stop();db.close()});
  const shift=live.openShift(house,null).id;
  t.mock.timers.tick(300000);
  live.advancePrep(Date.now());
  const party=db.prepare("SELECT id FROM parties WHERE service_shift_id=? LIMIT 1").get(shift).id;
  db.prepare("UPDATE party_orders SET guest_voice='{}',menu_id='house',quantity=1 WHERE party_id=?").run(party);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(shift);
  db.prepare("DELETE FROM protein_lots WHERE restaurant_id=?").run(house);
  db.prepare("DELETE FROM ingredient_lots WHERE restaurant_id=?").run(house);
  const meat=kind==="protein",item=meat?"patty":"tomato";
  if(meat)db.prepare(`INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,drawer_qty,unit_cents)
      VALUES(?,'patty',0,12,?,125)`).run(house,initial);
  else db.prepare(`INSERT INTO ingredient_lots(restaurant_id,ingredient,quantity,drawer_qty,expires_at,unit_cents)
      VALUES(?,'tomato',12,?,?,25)`).run(house,initial,Date.now()+86400000);
  const read=()=>drawerView(db,house).find(d=>d.kind===kind).items.find(r=>r.id===item);
  const task=()=>live.createTask(shift,meat?"cook-heat-control":"cook-knife-prep",party,null,
    {menuId:"house",board:{variations:{},prices:{}},quantity:1,prepNeeds:[0],prepMissing:[1],ingredientCredits:[0]},100);
  const snapshot=()=>live.snapshot(shift);
  const next=()=>{
    t.mock.timers.tick(1000);
    live.simulateNpc(shift,Date.now()-1000);
    return snapshot();
  };
  assert.ok(snapshot().layout.walkIn);
  return {db,live,house,shift,read,task,next};
}

test("the flagship runner walks through the receiving door, clears the shelves and stocks the range",t=>{
  const {read,task,next}=line(t,"protein",0,"rr-harbor-light");
  task();
  let entered=false,picked=false,exited=false;
  for(let i=0;i<120 && !read().ready;i++){
    const {layout,dutySlots}=next(),room=layout.walkIn;
    assert.deepEqual([room.width,room.height],[12,9]);
    const runner=dutySlots.find(s=>s.npc?.activityId==="kitchen.stock");
    if(!runner)continue;
    const {x,y}=layout.crewPositions.find(p=>p.id===runner.id);
    if(recoverySpot(layout,x,y)==="walkIn"){
      assert.ok(x>room.x+1 && x<room.x+room.width-1 && y<room.y+room.height-1);
      entered=true;
    }else if(picked)exited=true;
    if(runner.npc.stockCarry){
      assert.ok(entered);
      assert.equal(runner.npc.stockCarry.item,"patty");
      picked=true;
    }
  }
  assert.ok(entered && picked && exited && read().ready>0);
});

for(const [kind,destination] of [["protein","range"],["produce","prep"]]){
  test("a blocked ticket waits for the "+kind+" run from the walk-in to "+destination,t=>{
    const {db,live,shift,read,task,next}=line(t,kind);
    const ticket=task();
    let inside=false,arrived=false,carried=false;
    const positions=new Set();
    for(let i=0;i<120 && !read().ready;i++){
      const frame=next();
      const runners=frame.dutySlots.filter(slot=>slot.npc?.activityId==="kitchen.stock");
      assert.ok(runners.length<=1);
      const row=read();
      assert.equal(row.ready+row.reserve+(runners[0]?.npc.stockCarry?.count??0),12);
      const state=db.prepare("SELECT state FROM service_tasks WHERE id=?").get(ticket).state;
      if(!row.ready)assert.equal(state,"open");
      if(!runners.length)continue;
      const [{id,npc}]=runners;
      const pos=frame.layout.crewPositions.find(p=>p.id===id);
      const carry=stockCarry(db,shift,npcServerId(id));
      if(!carry){
        assert.equal(npc.pickup,"walkIn");
        inside||=recoverySpot(frame.layout,pos.x,pos.y)==="walkIn";
        continue;
      }
      assert.ok(inside);
      assert.deepEqual(npc.stockCarry,carry);
      assert.equal(carry.kind,kind);
      assert.equal(row.ready,0);
      assert.equal(npc.returnTo,destination);
      carried=true;
      positions.add(pos.x+","+pos.y);
      arrived||=live.paths.at(shift,id,destination);
    }
    assert.ok(inside && carried && arrived && positions.size>1);
    assert.ok(read().ready>0);
    const ready=read().ready;
    for(let i=0;i<100 && read().ready===ready;i++)next();
    assert.equal(read().ready,ready-1);
  });
}

test("a runner yields the walk-in to a player who already collected the refill",t=>{
  const {db,house,shift,read,task,next}=line(t,"protein");
  task();
  assert.ok(next().dutySlots.some(s=>s.npc?.pickup==="walkIn"));
  pickStock(db,house,shift,"player","protein","patty",3);
  for(let i=0;i<50;i++)next();
  assert.equal(read().reserve,9);
  assert.equal(read().ready,0);
  assert.equal(stockCarry(db,shift,"player").count,3);
  returnStock(db,shift,"player");
  for(let i=0;i<100 && !read().ready;i++)next();
  assert.ok(read().ready>0);
});

test("an idle cook tops up low stock once and walks a blocked load back to the cooler",t=>{
  const {db,live,shift,read,next}=line(t,"protein",1);
  const at=live.paths.at.bind(live.paths);
  live.paths.at=(s,id,stop)=>stop!=="range" && at(s,id,stop);
  let carrier;
  for(let i=0;i<80 && !carrier;i++)carrier=next().dutySlots.find(s=>s.npc?.stockCarry);
  assert.ok(carrier);
  const worker=npcServerId(carrier.id);
  let returned=false;
  for(let i=0;i<100 && stockCarry(db,shift,worker);i++){
    const slot=next().dutySlots.find(s=>s.id===carrier.id);
    returned||=slot.npc?.returnTo==="walkIn" && at(shift,carrier.id,"walkIn");
  }
  assert.equal(read().ready,1);
  assert.equal(read().reserve,11);
  assert.ok(returned);
  live.paths.at=at;
  for(let i=0;i<100 && read().ready===1;i++)next();
  assert.equal(read().ready,4);
  for(let i=0;i<40;i++)assert.ok(!next().dutySlots.some(s=>s.npc?.activityId==="kitchen.stock"));
});

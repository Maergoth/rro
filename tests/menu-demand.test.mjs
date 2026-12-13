import {test} from "node:test";
import assert from "node:assert/strict";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {LiveService} from "../dist/server/live-service.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {signup} from "../dist/server/auth.js";
import {audience,chooseMeal,forecast} from "../dist/server/menu-demand.js";
import {restaurantMenu,menuDraft,setMenu} from "../dist/server/menu.js";
import {regionalMarket} from "../dist/server/market.js";

const reg=loadContent(),regionId="us-mid-atlantic";
function setup(t) {
  t.mock.timers.enable({apis:["Date"],now:Date.parse("2026-12-12T18:00:00Z")});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,10,5);
  t.after(()=>{live.stop();db.close()});
  const owner=signup(db,reg,{username:"menuowner",displayName:"Oak",email:"chef@example.invalid",password:"Demo2026!"}).account;
  const id=foundRestaurant(db,reg,owner,{name:"Oak",regionId,finance:true}).id;
  const read=()=>restaurantMenu(db,id);
  const save=body=>setMenu(db,id,owner.characterId,{bulk:false,...body});
  return {db,live,owner,id,read,save};
}

test("rating changes spending limits and the mix of dishes without changing ingredient prices",t=>{
  const {db,id,read}=setup(t);
  const group=audience(db,id,reg),menu=read();
  const low=forecast(menu,{...group,rating:1}),high=forecast(menu,{...group,rating:5});
  assert.ok(low.high<high.high);
  for(const [i,a] of low.plans.entries()){
    const b=high.plans[i];
    assert.ok(b.shares.tasting>a.shares.tasting);
    assert.ok(b.check>a.check && b.food>a.food);
    assert.equal(b.margin,b.check-b.food);
  }
  const basic={...menu,mains:["house"],drinks:["soda"]};
  const [v,s,p]=forecast(basic,group).plans;
  assert.equal(v.check+200,s.check);
  assert.equal(p.check-300,s.check);
  assert.equal(v.food,p.food);
  assert.ok(p.reach<s.reach);
});

test("a preview does not publish, the cheapest pairing sets reach and every actual draw respects the budget",t=>{
  const {db,id,owner,read,save}=setup(t);
  const group=audience(db,id,reg),before=read();
  const elite={mains:["tasting"],drinks:["sunset"],pricing:"premium",bulk:true};
  const preview=menuDraft(db,id,owner.characterId,elite);
  assert.deepEqual(read(),before);
  for(const invalid of ["free","__proto__",0,null])assert.throws(()=>save({...elite,pricing:invalid}),{status:400});
  assert.deepEqual(read(),before);
  assert.deepEqual(save(elite),preview);
  assert.equal(chooseMeal(preview,group,.99),null);
  assert.equal(chooseMeal(before,group,.99).menuId,"house");
  const plan=forecast(preview,group).plans[2];
  let accepted=0;
  for(let i=0;i<100;i++){
    const order=chooseMeal(preview,group,(i+.5)/100);
    if(!order)continue;
    accepted++;
    assert.equal(order.menuId,"tasting");
    assert.equal(order.drinkId,"sunset");
    assert.equal(order.extra,2500*order.quantity+1200);
    assert.ok(group.base+order.price+order.extra<=order.budget);
  }
  assert.ok(accepted>0 && accepted<40);
  assert.equal(accepted,plan.reach);
});

test("an unaffordable restaurant cannot take seats from the pool and a rival can win that party",t=>{
  const {db,id,owner,save,live}=setup(t);
  const shift=live.openShift(id,owner).id;
  const used=()=>regionalMarket(db,reg,regionId).used;
  const initial=used();
  save({mains:["tasting"],drinks:["sunset"],pricing:"premium"});
  t.mock.method(Math,"random",()=>.99);
  assert.equal(live.allocateCustomers(regionId,1),null);
  assert.equal(used(),initial);
  const rival=db.prepare("SELECT id FROM restaurants WHERE is_npc AND region_id=? AND build_width>0 LIMIT 1").get(regionId).id;
  setMenuForRival();
  function setMenuForRival(){
    db.prepare("UPDATE restaurants SET owner_character_id=? WHERE id=?").run(owner.characterId,rival);
    setMenu(db,rival,owner.characterId,{mains:["house"],drinks:["soda"],bulk:false,pricing:"value"});
  }
  live.openShift(rival,null);
  const mid=used();
  assert.equal(live.allocateCustomers(regionId,1).restaurant,rival);
  assert.equal(used(),mid+1);
  assert.ok(db.prepare("SELECT count(*) n FROM parties WHERE service_shift_id=?").get(shift).n>0);
});

test("cover prices freeze on arrival, hit revenue once and leave cost independent of price",t=>{
  const {db,id,live,save,owner}=setup(t);
  const basic={mains:["house"],drinks:["soda"]};
  save({...basic,pricing:"premium"});
  const shift=live.openShift(id,owner).id;
  save({...basic,pricing:"value"});
  const extra=live.allocateCustomers(regionId,1);
  assert.equal(extra.restaurant,id);
  const orders=db.prepare("SELECT p.id,p.size,o.price_delta FROM parties p JOIN party_orders o ON p.id=o.party_id WHERE p.service_shift_id=?").all(shift);
  for(const row of orders)assert.equal(row.price_delta,row.id===extra.party?-200:300);
  db.prepare("UPDATE parties SET departed_at=?,state='departed' WHERE service_shift_id=?").run(Date.now(),shift);
  const expected=orders.reduce((sum,row)=>sum+row.price_delta*row.size,0);
  const settle=()=>{
    live.settleShift(shift);
    return db.prepare("SELECT category,amount_cents FROM ledger_entries WHERE reference_id=? ORDER BY category").all(shift);
  };
  db.exec("SAVEPOINT quoted");
  const charged=settle();
  db.exec("ROLLBACK TO quoted");
  db.prepare("UPDATE party_orders SET price_delta=0").run();
  const standard=settle();
  assert.deepEqual(charged.map(e=>e.category),standard.map(e=>e.category));
  for(let i=0;i<charged.length;i++)assert.equal(charged[i].amount_cents-standard[i].amount_cents,charged[i].category==="shift-revenue"?expected:0);
});

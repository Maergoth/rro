import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {checkCents} from "../dist/server/server-tips.js";
import {changeCheck,openChecks,paymentContext,posAdjustment} from "../dist/server/pos-checks.js";
import {ITEM_WAIT_MS} from "../dist/server/order-refusals.js";
import {ServiceAfterPrep} from "./serving.mjs";

const reg=loadContent(),serve="server-delivery-seat-match",cook="cook-heat-control",pour="server-beverage-discovery";
function dinner(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new ServiceAfterPrep(db,reg,1,1,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"Guest",displayName:"Guest",email:"wait@test.invalid",password:randomUUID()});
  const restaurant=foundRestaurant(db,reg,account,{name:"Dining Room",regionId:"us-mid-atlantic",finance:true}).id;
  const shift=live.openShift(restaurant,account).id;
  live.join(account,shift,{kind:"employee",roleId:"server"});
  const party=live.snapshot(shift).parties[0].id;
  db.prepare("UPDATE service_tasks SET state='expired' WHERE party_id=?").run(party);
  db.prepare("UPDATE parties SET size=4,state='dining',satisfaction=100,special_guest='regular',traits_json='[]',service_phase=? WHERE id=?").run(serve,party);
  db.prepare("UPDATE party_orders SET guest_voice=null,menu_id='house',quantity=1 WHERE party_id=?").run(party);
  const read=()=>live.snapshot(shift).parties.find(p=>p.id===party);
  const item=(activity,c,state="open",phase=0)=>{
    const id=randomUUID();
    db.prepare(`INSERT INTO service_tasks(id,service_shift_id,party_id,activity_id,owner_role_id,lane,priority,state,
        phase_index,context_json,created_at,due_at,updated_at)
      VALUES(?,?,?,?,?,'now',90,?,?,?,?,?,?)`).run(id,shift,party,activity,activity.split("-")[0],state,phase,
        JSON.stringify({quantity:1,menuId:"house",...c}),Date.now(),Date.now()+60000,Date.now());
    return id;
  };
  const run=(ms=0)=>{t.mock.timers.tick(ms);live.expireVisits(Date.now(),shift)};
  const ring=(c,quantity,unitCents,posEntry=true)=>{
    const action=c.drink?"server-contextual-greeting":"server-seat-order";
    const id=item(action,{...c,quantity},"completed");
    db.prepare("UPDATE service_tasks SET history_json=? WHERE id=?").run(JSON.stringify([
      {at:Date.now(),order:{posEntry,label:"Order",quantity,unitCents,totalCents:unitCents*quantity}}
    ]),id);
    return id;
  };
  const bill=()=>checkCents(db,party);
  const state=id=>db.prepare("SELECT state FROM service_tasks WHERE id=?").get(id).state;
  const records=()=>db.prepare("SELECT * FROM order_refusals WHERE party_id=? ORDER BY rowid").all(party);
  const seats=[1,2,3,4].map(seat=>({seat,label:"Seat "+seat}));
  const meal={seatPlan:{targets:[2,3],seats,sides:["Fries","Salad"]},orderedAt:Date.now(),course:1,courses:1,targetSeconds:600};
  return {live,db,party,shift,meal,item,ring,read,bill,state,records,run};
}

test("a partial handoff waives only the missing seat's quoted meal and cover on a mixed tray",t=>{
  const {db,party,shift,item,meal,ring,run,bill,records}=dinner(t);
  const cover=bill()/4;
  const order=(seat,cents,label)=>({at:Date.now(),order:{posEntry:true,label,seat,quantity:1,unitCents:cents,totalCents:cents}});
  const main=ring({part:"main",dinnerTray:1},2,500);
  const starter=ring({part:"starter"},1,403);
  const history=db.prepare("UPDATE service_tasks SET history_json=? WHERE id=?");
  history.run(JSON.stringify([order(2,275,"Salmon"),order(3,740,"Steak")]),main);
  history.run(JSON.stringify([order(1,403,"Nachos")]),starter);
  const check=()=>openChecks(db,shift).find(c=>c.partyId===party);
  const before=check();
  assert.deepEqual(before.seatCents,[cover+101,cover+101+275,cover+101+740,cover+100]);
  assert.equal(before.lines.find(l=>l.label==="Nachos").shared,true);
  const worker=db.prepare("SELECT character_id FROM shift_presences WHERE service_shift_id=? AND kind='employee'").get(shift).character_id;
  const receipt=(action,totalCents)=>changeCheck(db,shift,worker,{partyId:party,action,totalCents,percent:10},Date.now());
  receipt("print",before.totalCents);
  item(serve,{...meal,quantity:2,dinnerTray:1,handedOut:[2,0]},"claimed",1);
  run(ITEM_WAIT_MS);
  run(1000);
  assert.deepEqual(records().map(r=>r.seat),[3]);
  const after=check();
  assert.equal(after.printedAt,null);
  assert.equal(after.creditCents,cover+740);
  assert.deepEqual(after.lines.filter(l=>l.refunded).map(l=>l.seat),[3]);
  assert.deepEqual(after.seatCents,[cover+101,cover+101+275,101,cover+100]);
  assert.throws(()=>receipt("discount",before.totalCents),/updated check/);
  receipt("discount",after.totalCents);
  const discounted=check(),shares=discounted.seatCents;
  assert.deepEqual(paymentContext(db,party).checkSeatCents,shares);
  assert.equal(shares.reduce((n,c)=>n+c,0),discounted.totalCents);
  shares.forEach((c,i)=>assert.ok(Math.abs(c-after.seatCents[i]*discounted.totalCents/after.totalCents)<1));
});

test("a partial POS refund removes the original seat's supplement once and settles only delivered portions",t=>{
  const {db,party,shift,meal,item,ring,bill,run}=dinner(t);
  const base=bill();
  ring({part:"main",dinnerTray:1},2,375);
  ring({part:"main",dinnerTray:2},2,525);
  for(const plate of [1,2])item(cook,{...meal,dinnerTray:1,plate,orderCents:375,servedOrder:1},"completed");
  item(serve,{...meal,dinnerTray:1,quantity:2,handedOut:[2,0]},"claimed",1);
  assert.equal(bill(),base+1800);
  run(ITEM_WAIT_MS);
  run(1000);
  assert.equal(bill(),base*3/4+375+2*525);
  assert.equal(openChecks(db,shift).find(c=>c.partyId===party).creditCents,base/4+375);
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),party);
  assert.equal(posAdjustment(db,shift),2*525,"do not pay twice for the plate already credited at the grill");
});

test("a short pour, extra order and unplated dessert retain separate itemized refunds even after a later POS entry",t=>{
  const {db,party,shift,meal,item,ring,bill,run}=dinner(t);
  const base=bill(),calledAt=Date.now();
  ring({drink:true},4,150,false);
  ring({part:"refill",refillSeat:0},1,235,false);
  ring({part:"dessert"},1,575,false);
  ring({reorderStage:"call",calledAt},1,800,false);
  ring({part:"main"},1,490,false);
  item(pour,{drinkOrderedAt:Date.now(),drinkSeats:[2],drinkId:"soda",recook:true});
  item("chef-plate-inspection",{...meal,extra:"flan",part:"dessert",course:3});
  item(cook,{...meal,calledAt,reorderStage:"cook",plate:1});
  run(ITEM_WAIT_MS);
  assert.equal(bill(),base,"legacy pricing must remain unchanged");
  ring({part:"refill",refillSeat:3},1,200);
  assert.equal(bill(),base+3*150+235+490+200);
  assert.equal(openChecks(db,shift).find(c=>c.partyId===party).creditCents,150+575+800);
});

test("a manager's expired replacement reverses its original tray and never the later paid extra",t=>{
  const {meal,item,ring,bill,run}=dinner(t);
  const base=bill();
  ring({part:"main",dinnerTray:2},2,475);
  ring({calledAt:Date.now(),reorderStage:"call"},1,800);
  item(cook,{...meal,reorderStage:"cook",calledAt:Date.now(),requestSeat:3,recook:true,
    sourceDinnerTray:2,replacing:[2],returnSeats:[3]});
  run(ITEM_WAIT_MS);
  assert.equal(bill(),base*3/4+475+800);
});

test("one refused item gives the four-top 75%, reverses only its billed line and keeps earned handoffs",t=>{
  const {live,db,party,meal,item,read,bill,state,records,run}=dinner(t);
  const base=bill();
  for(const plate of [1,2])item(cook,{...meal,plate,orderCents:800,servedOrder:1},"completed");
  const tray=item(serve,{...meal,quantity:2,handedOut:[2,0]},"claimed",1);
  assert.equal(bill(),base+1600);
  run(ITEM_WAIT_MS-1);
  assert.equal(state(tray),"claimed");
  assert.equal(read().refunds,undefined);
  run(1);
  assert.equal(state(tray),"expired");
  assert.deepEqual(records().map(f=>f.seat),[3]);
  assert.equal(read().satisfaction,75);
  assert.equal(read().platesOnTable,1);
  assert.match(read().refunds[0],/Seat 3 .*30 min/);
  assert.equal(bill(),base*3/4+800);
  run(1000);
  assert.equal(records().length,1);
  db.prepare("UPDATE parties SET satisfaction=80 WHERE id=?").run(party);
  assert.equal(read().satisfaction,60);
  live.finalizeReview(party);
  const review=db.prepare("SELECT * FROM restaurant_reviews WHERE party_id=?").get(party);
  assert.match(review.summary,/refund/);
  assert.ok(review.rating<=4);
});

test("remake, refill and another tray keep separate waits, with one zero per diner",t=>{
  const {meal,item,read,state,records,run}=dinner(t);
  const remake=item(cook,{...meal,orderedAt:Date.now(),originalOrderedAt:Date.now()-ITEM_WAIT_MS+1000,
    recook:true,replacing:[2],returnSeats:[3],plate:1,dinnerTray:1});
  const refill=item(pour,{drinkOrderedAt:Date.now()-ITEM_WAIT_MS+2000,part:"refill",earlyRefill:true,refillSeat:2,drinkId:"soda"});
  const later=item(serve,{...meal,dinnerTray:2});
  run(1000);
  assert.equal(state(remake),"expired");
  assert.equal(state(refill),"open");
  assert.equal(state(later),"open");
  assert.equal(read().satisfaction,75);
  run(1000);
  assert.deepEqual(records().map(r=>r.seat),[3,3]);
  assert.equal(read().satisfaction,75);
  assert.equal(state(later),"open");
  run(ITEM_WAIT_MS-2000);
  assert.equal(state(later),"expired");
  assert.equal(read().satisfaction,50);
});

test("an assigned free pour expires once, preserving glasses given out of order",t=>{
  const {meal,item,state,read,records,run}=dinner(t);
  const round={drinkOrderedAt:Date.now(),drinkId:"soda",deliverGlass:true};
  const request=item(pour,round);
  const tray=item(serve,{...round,roundId:request,freePour:true,drinkTray:4,drinkOnly:true,
    seatPlan:{...meal.seatPlan,targets:[1,2,3,4]},handedOut:[3,4,1,0]},"claimed",1);
  run(ITEM_WAIT_MS);
  assert.equal(state(request),"expired");
  assert.equal(state(tray),"expired");
  assert.deepEqual(records().map(f=>f.seat),[2]);
  assert.equal(read().satisfaction,75);
  assert.equal(read().servedDrinks.filter(Boolean).length,3);
});

test("two burners are one order, unrelated calls and practice are left alone",t=>{
  const {meal,item,state,records,read,run}=dinner(t);
  const pans=[1,2].map(plate=>item(cook,{...meal,quantity:2,plate,panAt:Date.now()}));
  const practice=item(cook,{...meal,practice:true});
  const untouched=item("server-seat-order",{part:"main"});
  run(ITEM_WAIT_MS);
  assert.deepEqual(pans.map(state),["expired","expired"]);
  assert.deepEqual(records().map(r=>r.seat),[2,3]);
  assert.equal(read().satisfaction,50);
  assert.equal(state(practice),"open");
  assert.equal(state(untouched),"open");
});

test("discarding after three glasses preserves their share of the bill when the fourth expires",t=>{
  const {item,read,bill,run}=dinner(t);
  const base=bill(),drinkOrderedAt=Date.now();
  item(pour,{drinkOrderedAt,drinkId:"soda",deliverGlass:true,servedOrder:1,orderCents:400},"completed");
  item(pour,{drinkOrderedAt,drinkId:"soda",drinkSeats:[4],recook:true});
  run(ITEM_WAIT_MS);
  assert.equal(read().satisfaction,75);
  assert.equal(bill(),base+300);
});

test("a refused dessert leaves the main and the other guests' charges intact",t=>{
  const {meal,item,read,bill,run}=dinner(t);
  item(cook,{...meal,plate:1,orderCents:800,servedOrder:1},"completed");
  const before=bill();
  item("server-seat-order",{orderedAt:Date.now(),part:"dessert",item:"flan"});
  run(ITEM_WAIT_MS);
  assert.equal(read().satisfaction,75);
  assert.equal(bill(),before);
});

test("a deferred drink can time out on a mixed tray without losing or rebilling the meal",t=>{
  const {db,meal,item,state,records,run}=dinner(t);
  const glass=item(pour,{drinkOrderedAt:Date.now()-180000,drinkId:"soda"},"deferred");
  const plate=item(serve,{...meal,includeDrink:true,orderCents:500,handedOut:[0,0]},"claimed",1);
  run(ITEM_WAIT_MS-180000);
  assert.equal(state(glass),"expired");
  assert.equal(state(plate),"claimed");
  assert.deepEqual(records().map(r=>r.seat),[3]);
  const c=JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(plate).context_json);
  assert.deepEqual(c.seatPlan.targets,[2]);
  assert.deepEqual(c.handedOut,[0]);
  assert.equal(c.orderCents,undefined);
  assert.equal(c.includeDrink,undefined);
});

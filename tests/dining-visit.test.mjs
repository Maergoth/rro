import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {checkCents} from "../dist/server/server-tips.js";
import {approachVisitors,diningHandoff,ORDER_WINDOW_MS} from "../dist/server/dining-visit.js";
import {paymentContext} from "../dist/server/pos-checks.js";
import {resolveShortage,routeBarRound} from "../dist/server/bar-service.js";
import {barRecipe,inventory} from "../dist/server/bar-stock.js";
import {getLayout} from "../dist/server/layout-service.js";
import {markWorkPoints} from "../dist/server/floor-work.js";

test("an interrupted invitation and an old client cannot take over a new table or repeat another seat's charge",t=>{
  const {live,db,shift,account,view,peer,second,rejoin,action,act,pair,waiter,advance,partyId}=share(t);
  const guest=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND state='open'").get(peer().partyId);
  db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),guest.id);
  live.finishTask(guest,content.activityById.get(guest.activity_id),null,92);
  action(second,"invite");
  live.leave(second,shift,false);
  assert.equal(view().invitation,undefined);
  rejoin();
  action(second,"cancel");
  pair();waiter();
  for(const type of ["guest.reorder","guest.challenge"])
    assert.throws(()=>act(second,type,{partyId}),/menu/);
  const before=peer().balance;
  act(second,"guest.course",{partyId,revision:peer().revision,course:"drink",id:"orange",seat:1});
  assert.equal(view().lines.length,0);
  live.leave(second,shift);
  assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(second.characterId).cash_cents,before);
  assert.equal(view().stage,"drink");
  waiter();
  const {revision}=view();
  act(account,"guest.course",{partyId,revision,course:"drink",id:"berry"});
  assert.equal(advance(),"server-contextual-greeting");
  assert.equal(advance(),"server-beverage-discovery");
  assert.equal(advance(),"server-delivery-seat-match");
  assert.equal(view().lines[0].delivered,true);
});

function share(t){
  const context=table(t);
  const {live,db,account,shift,partyId,view,advance}=context;
  const others=name=>{
    const {account:guest}=signup(db,content,{username:name,displayName:name,email:name+"@example.invalid",password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),guest.characterId,live.listRestaurants(region).find(r=>r.isNpc).id,region,"server",Date.now());
    return guest;
  };
  const second=others("Second");
  advance();
  const rejoin=()=>live.join(second,shift,{kind:"guest",partySize:1});
  const old=rejoin().partyId;
  const peer=()=>live.view(live.snapshot(shift),second.characterId).visit;
  const act=(who,type,payload,id=randomUUID())=>live.handleCommand(who,{id,type,shiftId:shift,payload});
  const action=(who,action,extra={})=>{
    const v=who===account?view():peer();
    return act(who,"guest.table",{partyId:v.partyId,id:v.invitation?.id,characterId:v.invitation?.characterId,action,...extra});
  };
  const pair=()=>{
    assert.equal(view().invitation?.characterId,second.characterId);
    action(account,"invite");
    assert.equal(peer().invitation.incoming,true);
    assert.equal(action(second,"accept").partyId,partyId);
    assert.equal(view().seat,1);
    assert.equal(peer().seat,2);
  };
  const waiter=()=>{
    for(let i=0;i<80&&!view().takingOrder;i++)t.mock.timers.tick(1000);
    assert.ok(view().takingOrder,"waiter at physical table");
  };
  const simultaneous=(a,b)=>{
    const revision=view().revision;
    assert.equal(peer().revision,revision);
    const packets=[second,account].map((who,i)=>({account:who,commands:[{id:randomUUID(),issuedAt:Date.now()-i*180,
      type:"guest.course",shiftId:shift,payload:{...(i?a:b),partyId,revision}}]}));
    const replies=live.resolveFrame(shift,packets);
    for(const [r] of replies)assert.ok(!r.error,r.error);
    return {packets,replies};
  };
  return {...context,second,rejoin,old,others,peer,act,action,pair,waiter,simultaneous};
}

test("sharing a physical table requires consent before ordering and preserves the visitor limit and original deadline",t=>{
  const {view,peer,others,shift,live,account,second,action,act,pair,old,db,partyId}=share(t);
  assert.throws(()=>live.join(others("Third"),shift,{kind:"guest",partySize:1}),/Both visiting/);
  assert.throws(()=>action(account,"accept"),/invitation/);
  action(account,"invite");
  const stale=peer().invitation.id;
  assert.throws(()=>action(account,"accept"),/invited/);
  action(second,"decline");
  assert.throws(()=>action(second,"accept",{id:stale}),/orders|invitation/);
  action(account,"invite");
  action(account,"cancel");
  action(account,"invite");
  t.mock.timers.tick(60001);
  assert.equal(peer().invitation,undefined);
  pair();
  assert.equal(view().tableObjectId,peer().tableObjectId);
  assert.equal(view().admittedAt,peer().admittedAt);
  assert.equal(db.prepare("SELECT stage FROM dining_visits WHERE party_id=?").get(old).stage,"closed");
  assert.throws(()=>act(second,"guest.course",{partyId:old,revision:0,course:"check"}),/changed/);
  assert.throws(()=>act(second,"move",{x:0,y:0}),/at your table/);
  db.prepare("UPDATE parties SET created_at=? WHERE id=?").run(Date.now()-3600001,partyId);
  live.expireVisits(Date.now(),shift);
  assert.equal(view().stage,"closed");
  assert.equal(peer().stage,"closed");
  assert.equal(db.prepare("SELECT count(*) n FROM shift_presences WHERE service_shift_id=? AND left_at IS NULL AND kind='guest'").get(shift).n,0);
});

test("two private menus release one order round, private sips, simultaneous seat checks and replay-safe settlement",t=>{
  const {db,live,shift,account,second,view,peer,pair,waiter,simultaneous,advance,rejoin,act,partyId}=share(t);
  pair();waiter();
  const prior=[view().balance,peer().balance];
  const {packets,replies}=simultaneous({course:"drink",id:"berry"},{course:"drink",id:"orange"});
  assert.equal(view().balance,prior[0]-600);
  assert.equal(peer().balance,prior[1]-400);
  assert.deepEqual(peer().lines.map(l=>l.id),["orange"]);
  assert.deepEqual(view().lines.map(l=>l.id),["berry"]);
  const stale={...packets[0].commands[0],id:randomUUID()};
  assert.ok(live.resolveFrame(shift,[{account:second,commands:[stale]}])[0][0].error);
  live.leave(second,shift,false);
  assert.equal(rejoin().partyId,partyId);
  assert.deepEqual(live.resolveFrame(shift,packets),replies);
  assert.equal(advance(),"server-contextual-greeting");
  assert.equal(advance(),"server-beverage-discovery");
  assert.equal(advance(),"server-beverage-discovery");
  assert.equal(advance(),"server-delivery-seat-match");
  assert.equal(view().lines[0].delivered,true);
  assert.equal(peer().lines[0].delivered,false);
  assert.equal(advance(),"server-delivery-seat-match");
  assert.equal(peer().lines[0].delivered,true);
  assert.equal(act(second,"guest.sip",peer().sip).drank,true);
  assert.equal(view().sip.sips,0);
  assert.equal(peer().sip.sips,1);
  waiter();
  const checks=simultaneous({course:"check"},{course:"check"});
  assert.deepEqual(paymentContext(db,partyId).checkSeatCents,[600,400]);
  live.leave(account,shift,false);
  assert.equal(advance(),"server-split-payment");
  assert.equal(peer().stage,"paid");
  assert.equal(view().stage,"paid");
  assert.equal(live.join(account,shift,{kind:"guest",partySize:1}).partyId,partyId);
  assert.deepEqual(live.resolveFrame(shift,checks.packets),checks.replies);
  assert.deepEqual([view().balance,peer().balance],[prior[0]-600,prior[1]-400]);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM ledger_entries WHERE reference_id=? AND category='meal-order'").get(partyId).n,2);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_tasks WHERE party_id=? AND activity_id='server-split-payment'").get(partyId).n,1);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM dining_rewards WHERE party=?").get(partyId).n,0);
});

for(const action of ["refund","substitute"])test("the final shortage at a shared table updates only its payer · "+action,t=>{
  const {db,live,shift,view,peer,pair,waiter,simultaneous,advance,partyId}=share(t);
  pair();waiter();
  const prior=[view().balance,peer().balance];
  simultaneous({course:"drink",id:"berry"},{course:"drink",id:"orange"});
  advance();
  const house=db.prepare("SELECT restaurant_id FROM service_shifts WHERE id=?").get(shift).restaurant_id;
  const source=db.prepare(`SELECT * FROM service_tasks WHERE party_id=? AND state='open'
    AND activity_id='server-beverage-discovery' AND json_extract(context_json,'$.drinkSeats[0]')=2`).get(partyId);
  assert.ok(source);
  const ctx=JSON.parse(source.context_json);
  routeBarRound(db,shift,partyId,source.id,ctx,barRecipe("orange"),Date.now());
  const glass=db.prepare("SELECT id FROM bar_glasses WHERE source=?").get(source.id);
  inventory(db,house,Date.now());
  db.prepare("UPDATE bar_stock SET loaded=0,reserve=0,incoming=1000,arrives_at=? WHERE restaurant_id=? AND item=?")
    .run(Date.now()+20_000,house,barRecipe("orange").ingredients[0].id);
  const layout=getLayout(db,content,house,false);
  markWorkPoints(layout,content);
  const pos=layout.interactionPoints[view().tableObjectId][0];
  const remedy=()=>resolveShortage(db,content,layout,{service_shift_id:shift,position_x:pos.x,position_y:pos.y},house,
    {ticketId:glass.id,partyId,original:"orange",action,drinkId:"mocha"},Date.now());
  // The other glass is already on the table when the last ticket is voided.
  db.prepare("UPDATE service_tasks SET state='claimed' WHERE id=?").run(source.id);
  advance();advance();
  db.prepare("UPDATE service_tasks SET state='open' WHERE id=?").run(source.id);
  const {finished}=remedy();
  assert.throws(remedy,/changed/);
  if(action==="refund"){
    assert.ok(finished);
    live.resumeBar(finished,JSON.parse(finished.context_json));
    assert.equal(peer().lines[0].refunded,true);
    assert.equal(peer().lines[0].delivered,false);
    assert.equal(peer().sip,undefined);
    assert.equal(peer().total,0);
    assert.equal(peer().balance,prior[1]);
    assert.equal(db.prepare("SELECT COUNT(*) n FROM ledger_entries WHERE reference_id=? AND category='meal-refund'").get(partyId).n,1);
  }else{
    assert.equal(finished,undefined);
    assert.equal(peer().lines[0].id,"mocha");
    assert.equal(peer().lines[0].temperature,"hot");
    assert.equal(peer().balance,prior[1]-400);
    assert.equal(peer().total,400);
    db.prepare("UPDATE service_tasks SET state='completed' WHERE id=?").run(source.id);
    live.resumeBar(source,ctx);
    assert.equal(peer().lines[0].delivered,true);
  }
  assert.equal(view().lines[0].delivered,true);
  assert.equal(view().balance,prior[0]-600);
  assert.equal(view().stage,"starter");
  assert.equal(peer().stage,"starter");
});

test("a companion's disconnect, absence and intentional exit never double charge or strand another diner",t=>{
  const {live,shift,view,peer,account,second,rejoin,act,pair,waiter,advance,partyId}=share(t);
  pair();waiter();
  const initial=view(),other=peer();
  const pick={course:"drink",id:"berry",revision:initial.revision,partyId};
  act(account,"guest.course",pick);
  assert.throws(()=>act(account,"guest.course",{...pick,seat:2}),/already/);
  assert.equal(view().waitingForOthers,true);
  live.leave(second,shift,false);
  t.mock.timers.tick(90001);
  live.automaticOrders(shift,Date.now());
  assert.equal(rejoin().partyId,partyId);
  assert.equal(peer().stage,"settling");
  assert.equal(peer().balance,other.balance);
  assert.equal(advance(),"server-contextual-greeting");
  assert.equal(advance(),"server-beverage-discovery");
  assert.equal(advance(),"server-delivery-seat-match");
  live.leave(second,shift);
  assert.equal(view().stage,"starter");
  assert.equal(view().balance,initial.balance-600);
});

test("clicks eat only delivered portions, once per cooldown, across reconnections",t=>{
  const {db,account,shift,partyId,live,view,advance,join}=table(t);
  const bite=(payload=view().plate)=>live.handleCommand(account,{id:randomUUID(),type:"guest.bite",shiftId:shift,payload});
  advance();
  assert.throws(()=>bite({partyId}),/plate/);
  const meal={course:"main",id:"house",delivered:true,orderedAt:Date.now(),deliveredAt:Date.now(),priceCents:950};
  db.prepare("UPDATE dining_visits SET stage='eating',lines_json=? WHERE party_id=?").run(JSON.stringify([meal]),partyId);
  const first=view();
  assert.equal(bite(first.plate).ate,true);
  assert.equal(bite(first.plate).ate,false);
  t.mock.timers.tick(2700);
  assert.equal(bite().ate,false);
  live.leave(account,shift,false);
  assert.equal(join().partyId,partyId);
  assert.equal(view().plate.bites,1);
  for(let i=1;i<8;i++){
    t.mock.timers.tick(2800);
    assert.equal(bite().ate,true);
  }
  t.mock.timers.tick(3000);
  assert.equal(bite().ate,false);
  assert.equal(view().revision,first.revision);
  assert.equal(view().total,first.total);
  assert.equal(view().plate.bites,8);
});

test("an assigned bartender can greet a visitor and a busy human gets 90 seconds before initial relief",t=>{
  const {db,shift,partyId,advance}=table(t);
  advance();
  const {account}=signup(db,content,{username:"Crew",displayName:"Crew",email:"crew@example.invalid",password:randomUUID()});
  const assign=db.prepare(`INSERT INTO host_rotation(party_id,shift_id,server_id) VALUES(?,?,?)
    ON CONFLICT(party_id) DO UPDATE SET server_id=excluded.server_id,greeter_id=NULL`);
  const offer=()=>{
    const crew=["server","bartender"].map(roleId=>({id:roleId,staffing:"npc",npc:{roleId}}));
    approachVisitors(db,shift,crew);
    return crew.filter(s=>s.npc.visitOrder).map(s=>s.id);
  };
  assign.run(partyId,shift,"npc/bartender");
  assert.deepEqual(offer(),["bartender"]);
  db.prepare("UPDATE duty_slots SET occupant_character_id=? WHERE service_shift_id=? AND role_id='server' AND slot_index=(SELECT min(slot_index) FROM duty_slots WHERE service_shift_id=? AND role_id='server')").run(account.characterId,shift,shift);
  assign.run(partyId,shift,account.characterId);
  assert.deepEqual(offer(),[]);
  t.mock.timers.tick(89999);
  assert.deepEqual(offer(),[]);
  t.mock.timers.tick(1);
  assert.deepEqual(offer(),["server"]);
  db.prepare("UPDATE host_rotation SET greeter_id=? WHERE party_id=?").run(account.characterId,partyId);
  assert.deepEqual(offer(),[],"relief must not poach an already greeted guest");
});

test("a table signal escalates to a physical response without taking an order or minting a task",t=>{
  const {live,account,shift,partyId,advance,db}=table(t);
  const call=level=>live.handleCommand(account,{id:randomUUID(),type:"guest.call",shiftId:shift,payload:{partyId,level}});
  const status=()=>live.snapshot(shift).presences.find(p=>p.characterId===account.characterId).tableCall;
  assert.throws(()=>call(1),/table/);
  advance();
  db.prepare("UPDATE dining_visits SET stage='eating' WHERE party_id=?").run(partyId);
  assert.throws(()=>call(4),/gesture/);
  call(1);
  assert.equal(status().level,1);
  call(0);
  assert.equal(status(),undefined);
  call(2);
  t.mock.timers.tick(2100);
  call(3);
  for(let i=0;i<45 && !status().answered;i++)t.mock.timers.tick(1000);
  assert.ok(status().answered);
  assert.ok(status().by);
  assert.equal(db.prepare("SELECT lines_json FROM dining_visits WHERE party_id=?").get(partyId).lines_json,"[]");
  t.mock.timers.tick(13000);
  assert.equal(status(),undefined);
});

const content=loadContent(),region="us-mid-atlantic";
function table(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",content),live=LiveService.career(db,content);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,content,{username:"Diner",displayName:"Diner",email:"visit@example.invalid",password:randomUUID()});
  const [home,venue]=live.listRestaurants(region).filter(r=>r.isNpc);
  // Pin the bar menu for the exact $10 two-drink receipt.
  db.prepare("INSERT INTO restaurant_menus(restaurant_id,mains_json) VALUES(?,?)")
    .run(venue.id,'["house","special","tasting"]');
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),account.characterId,home.id,region,"server",Date.now());
  const shift=live.visitNpc(venue.id,account).id;
  const join=()=>live.join(account,shift,{kind:"guest",partySize:1});
  const {partyId}=join();
  const view=()=>live.view(live.snapshot(shift),account.characterId).visit;
  const send=(options,key=randomUUID(),revision=view().revision)=>live.handleCommand(account,{type:"guest.course",shiftId:shift,id:key,payload:{partyId,revision,...options}});
  const order=(options,key,revision)=>{
    const v=view();
    if(["drink","starter","main","dessert","check","refill"].includes(v.stage)){
      for(let i=0;i<50 && !view().takingOrder;i++)t.mock.timers.tick(1000);
      assert.ok(view().takingOrder,"A server must be at the table");
    }
    return send(options,key,revision);
  };
  const advance=()=>{
    const task=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND state='open' ORDER BY rowid LIMIT 1").get(partyId);
    assert.ok(task,"expected a real service job");
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),task.id);
    live.finishTask(task,content.activityById.get(task.activity_id),null,92);
    return task.activity_id;
  };
  return {db,live,account,shift,partyId,view,order,advance,join,send};
}

test("a visiting diner sees an actual server arrive before the order conversation",t=>{
  const {db,live,account,shift,partyId,advance,order,send}=table(t);
  const observe=()=>live.view(live.snapshot(shift),account.characterId);
  assert.equal(observe().visit.serverPresent,false);
  advance();
  let state=observe();
  const slot=state.dutySlots.find(s=>s.npc?.visitOrder);
  assert.ok(slot);
  assert.equal(slot.npc.tableObjectId,state.visit.tableObjectId);
  assert.equal(state.visit.serverPresent,false);
  assert.throws(()=>send({course:"drink",id:"berry",serverPresent:true,takingOrder:true}),/reach the table/);
  assert.deepEqual(observe().visit.lines,[]);
  assert.equal(observe().visit.balance,state.visit.balance);
  const server=()=>state.layout.crewPositions.find(p=>p.id===slot.id);
  const from=server();
  for(let i=0;i<50 && !state.visit.serverPresent;i++){
    t.mock.timers.tick(1000);
    state=observe();
  }
  assert.equal(state.visit.serverSlotId,slot.id);
  assert.ok(state.visit.serverPresent);
  assert.ok(Math.hypot(server().x-from.x,server().y-from.y)>0);
  assert.ok(live.paths.at(shift,slot.id,state.visit.tableObjectId));
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_tasks WHERE party_id=? AND state='open'").get(partyId).n,0);
  assert.deepEqual(state.visit.lines,[]);
  for(let i=0;i<5;i++){
    t.mock.timers.tick(1000);
    live.simulateNpc(shift,Date.now());
    assert.equal(observe().visit.serverSlotId,slot.id);
  }
  order({course:"drink",id:"berry"});
  assert.equal(observe().visit.lines[0].waiter.serverSlotId,slot.id);
  assert.equal(observe().visit.lines[0].id,"berry");
  assert.equal(db.prepare("SELECT greeter_id FROM host_rotation WHERE party_id=?").get(partyId).greeter_id,"npc/"+slot.id);
  assert.throws(()=>send({course:"drink",id:"berry"}),/Wait/);
  assert.equal(observe().dutySlots.some(s=>s.npc?.visitOrder),false);
  let trayAtTable=false;
  for(let i=0;i<200 && !state.visit.lines[0]?.delivered;i++){
    t.mock.timers.tick(1000);
    live.simulateNpc(shift,Date.now());
    state=observe();
    const runner=state.dutySlots.find(s=>s.id===state.visit.serverSlotId);
    if(runner?.npc?.tray && runner.npc.activityId==="server-delivery-seat-match"){
      assert.ok(live.paths.at(shift,runner.id,state.visit.tableObjectId));
      trayAtTable=true;
    }
    if(!trayAtTable)assert.equal(state.visit.lines[0].delivered,false);
  }
  assert.ok(trayAtTable);
  assert.ok(state.visit.lines[0].delivered);
});

test("an upstairs diner walks to the assigned table and reconnects on the correct level",t=>{
  const {db,live,account,shift,partyId,advance,view,join}=table(t);
  const seat=seated=>live.handleCommand(account,{type:"guest.seat",shiftId:shift,id:randomUUID(),payload:{partyId,seated}});
  const {id,house}=db.prepare(`SELECT o.id,o.restaurant_id house FROM party_tables t
    JOIN object_instances o ON o.id=t.object_id WHERE t.party_id=?`).get(partyId);
  const ground=getLayout(db,content,house,false);
  const upper={cells:ground.cells.map(c=>({...c,walkable:1,roomTag:"dining"})),walls:[],objects:[]};
  const stairs=[{x:Math.max(0,Math.floor(ground.entrance.x)-1),y:ground.height-10,level:0}];
  db.prepare("INSERT INTO commercial_sites VALUES(?,?,?)").run(house,randomUUID(),
    JSON.stringify({entrance:ground.entrance,upper:[upper],stairs,bays:[]}));
  db.prepare("UPDATE object_instances SET level=1,grid_x=2,grid_y=2 WHERE id=?").run(id);
  advance();
  assert.equal(view().awayFromTable,true);
  const layout=getLayout(db,content,house,false);
  markWorkPoints(layout,content);
  const target=layout.interactionPoints[id][0];
  assert.equal(target.elevation,3);
  const position=db.prepare("SELECT position_x x,position_y y,elevation FROM shift_presences WHERE character_id=?");
  const move=db.prepare("UPDATE shift_presences SET position_x=?,position_y=?,elevation=? WHERE character_id=?");
  move.run(target.x,target.y,0,account.characterId);
  assert.throws(()=>seat(true),/Walk back/);
  move.run(target.x,target.y,3,account.characterId);
  join();
  assert.equal(view().awayFromTable,true);
  assert.equal(position.get(account.characterId).elevation,3);
  seat(true);
  assert.equal(view().awayFromTable,false);
  seat(false);
  assert.equal(position.get(account.characterId).elevation,3);
  assert.equal(view().awayFromTable,true);
});

test("a diner can leave the chair and return from the aisle without resetting the visit",t=>{
  const {db,live,account,shift,partyId,advance,send,view}=table(t);
  const act=(type,payload)=>live.handleCommand(account,{type,shiftId:shift,id:randomUUID(),payload});
  const seat=seated=>act("guest.seat",{partyId,seated});
  assert.throws(()=>seat(false),/unavailable/);
  advance();
  const before=view();
  seat(false);
  assert.equal(view().awayFromTable,true);
  assert.equal(view().takingOrder,false);
  assert.throws(()=>send({course:"drink",id:"berry"}),/Return/);
  assert.throws(()=>act("guest.sip",{}),/Return/);
  const position=db.prepare("SELECT position_x x,position_y y FROM shift_presences WHERE character_id=?");
  const door=position.get(account.characterId);
  const move=db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?");
  move.run(0,0,account.characterId);
  assert.throws(()=>seat(true),/Walk back/);
  assert.equal(view().awayFromTable,true);
  move.run(door.x,door.y,account.characterId);
  seat(true);
  assert.equal(view().awayFromTable,false);
  assert.equal(view().admittedAt,before.admittedAt);
  assert.equal(view().tableObjectId,before.tableObjectId);
  assert.equal(view().revision,before.revision);
  seat(false);
  db.prepare("UPDATE parties SET created_at=created_at-3600001 WHERE id=?").run(partyId);
  assert.throws(()=>seat(true),/unavailable|Join this shift/);
  assert.equal(db.prepare("SELECT stage FROM dining_visits WHERE party_id=?").get(partyId).stage,"closed");
});

test("automatic ordering counts only time at the table and a late click cannot duplicate it",t=>{
  const {db,live,shift,partyId,view,advance,send}=table(t);
  advance();
  const before=view();
  assert.equal(before.orderUntil,undefined);
  for(let i=0;i<50 && !view().takingOrder;i++)t.mock.timers.tick(1000);
  const {orderUntil,revision}=view();
  assert.equal(orderUntil,Date.now()+ORDER_WINDOW_MS);
  t.mock.timers.tick(ORDER_WINDOW_MS-1);
  live.automaticOrders(shift,Date.now());
  assert.deepEqual(view().lines,[]);
  assert.equal(view().orderUntil,orderUntil);
  t.mock.timers.tick(1);
  live.automaticOrders(shift,Date.now());
  live.automaticOrders(shift,Date.now());
  assert.equal(view().stage,"waiting");
  assert.equal(view().lines.length,1);
  const [item]=view().lines;
  assert.ok(item.waiter.serverName);
  assert.equal(view().balance,before.balance-item.priceCents);
  assert.equal(view().orderUntil,undefined);
  assert.throws(()=>send({course:"drink",id:"berry"},randomUUID(),revision),/changed/);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_tasks WHERE party_id=? AND state='open'").get(partyId).n,1);
});

test("orders are private, gated by delivered food, and idempotent across retries and reconnects",t=>{
  const {db,live,account,shift,partyId,view,order,advance,join}=table(t);
  const first=view(),drink={course:"drink",id:"berry",priceCents:1};
  assert.equal(first.stage,"seating");
  assert.equal(live.view(live.snapshot(shift),"stranger").visit,undefined);
  assert.throws(()=>order(drink),/Wait/);
  advance();
  assert.throws(()=>order({course:"main",id:"special"}),/Wait/);
  assert.throws(()=>order({...drink,partyId:"other"}),/changed/);
  const key=randomUUID(),revision=view().revision;
  const result=order(drink,key,revision);
  assert.equal(result.costCents,600);
  assert.equal(view().balance,first.balance-600);
  assert.deepEqual(order(drink,key,revision),result);
  assert.throws(()=>order(drink,randomUUID(),revision),/changed/);
  assert.equal(advance(),"server-contextual-greeting");
  assert.equal(advance(),"server-beverage-discovery");
  assert.equal(view().stage,"waiting");
  assert.equal(view().lines[0].delivered,false);
  assert.throws(()=>order({skip:true}),/skipped/);
  live.leave(account,shift,false);
  assert.equal(join().partyId,partyId);
  assert.equal(advance(),"server-delivery-seat-match");
  assert.equal(view().stage,"starter");
  assert.equal(view().lines[0].delivered,true);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM ledger_entries WHERE reference_id=? AND category='meal-order'").get(partyId).n,1);
  order({skip:true});
  assert.equal(view().stage,"main");
  order({course:"drink",id:"orange"});
  advance();advance();advance();
  assert.equal(view().stage,"main");
  assert.equal(view().total,1000);
  order({course:"check"});
  assert.equal(advance(),"server-split-payment");
  assert.equal(view().stage,"paid");
  assert.equal(checkCents(db,partyId),1000);
  assert.throws(()=>order({course:"check"}),/Wait/);
});

test("the visitor's glass waits for clicks, survives a reconnect and freezes only on rapid cold sips",t=>{
  const {live,account,shift,partyId,view,order,advance,join}=table(t);
  const sip=(payload=view().sip,id=randomUUID())=>live.handleCommand(account,{type:"guest.sip",shiftId:shift,id,payload});
  const initial={partyId,drinkIndex:0,sips:0};
  assert.throws(()=>sip(initial),{status:409});
  advance();
  order({course:"drink",id:"berry"});
  advance();advance();
  assert.equal(view().sip,undefined);
  assert.throws(()=>sip(initial),{status:409});
  advance();
  const {balance,total,revision}=view();
  assert.deepEqual(view().sip,{...initial,freezeUntil:0});
  assert.throws(()=>sip({...initial,partyId:"another-party"}),{status:409});
  const key=randomUUID(),first=sip(initial,key);
  assert.equal(first.sips,1);
  assert.deepEqual(sip(initial,key),first);
  assert.throws(()=>sip(initial),{status:409});
  t.mock.timers.tick(1300);
  assert.equal(sip().freezeUntil,0);
  t.mock.timers.tick(1300);
  const third=sip({...view().sip,at:0,temperature:"hot"});
  assert.equal(third.freezeUntil,Date.now()+10_000);
  assert.equal(third.sips,3);
  assert.equal(sip().drank,false);
  live.leave(account,shift,false);
  join();
  assert.equal(view().sip.freezeUntil,third.freezeUntil);
  assert.equal(view().lines[0].sips,3);
  t.mock.timers.tick(9999);
  assert.equal(sip().drank,false);
  t.mock.timers.tick(1);
  for(let n=4;n<=6;n++){
    const result=sip();
    assert.equal(result.sips,n);
    assert.ok(result.drank && result.freezeUntil<=Date.now());
    t.mock.timers.tick(3100);
  }
  assert.equal(sip().drank,false);
  assert.equal(view().balance,balance);
  assert.equal(view().total,total);
  assert.equal(view().revision,revision);
  order({course:"drink",id:"orange"});
  const empty=view().sip;
  assert.equal(empty.sips,6);
  advance();advance();advance();
  assert.throws(()=>sip(empty),{status:409});
  assert.equal(view().sip.drinkIndex,1);
  assert.equal(view().sip.sips,0);
  assert.equal(sip().sips,1);
});

test("brain freeze and hot coffee burns follow the diner until recovery and the cup cools",t=>{
  const {db,live,account,shift,partyId,view,order,advance}=table(t);
  const sip=()=>live.handleCommand(account,{type:"guest.sip",shiftId:shift,id:randomUUID(),payload:view().sip});
  const serve=options=>{
    order({course:"drink",...options});
    advance();advance();advance();
  };
  advance();
  serve({id:"berry"});
  for(let i=0;i<3;i++)sip();
  const freeze=view().sip.freezeUntil;
  assert.ok(freeze>Date.now());
  // Add hot coffee to this visit's fixed menu in place of soda.
  const menu=view().menu;
  Object.assign(menu.find(item=>item.course==="drink" && item.id==="soda"),
    {id:"coffee",label:"House coffee",temperatures:["hot","cold"],defaultTemperature:"hot"});
  db.prepare("UPDATE dining_visits SET menu_json=? WHERE party_id=?").run(JSON.stringify(menu),partyId);
  serve({id:"coffee"});
  assert.equal(view().sip.freezeUntil,freeze);
  assert.equal(sip().drank,false);
  t.mock.timers.tick(10_001);
  for(let i=1;i<=6;i++){
    const result=sip();
    assert.equal(result.sips,i);
    assert.ok(result.drank && result.freezeUntil<Date.now());
    if(i===1)assert.equal(result.burnUntil,undefined);
    if(i===2){
      assert.equal(result.burnUntil,Date.now()+10000);
      assert.equal(sip().drank,false);
      t.mock.timers.tick(10001);
    }
    if(i===3)t.mock.timers.tick(4001);
    if(i===4)t.mock.timers.tick(300001);
    if(i>2)assert.ok(result.burnUntil<Date.now());
  }
  order({skip:true});
  order({course:"check"});
  advance();
  assert.equal(view().sip,undefined);
  assert.throws(()=>sip(),{status:409});
});

test("an unserved visitor drink refunds the wallet once, even after a late greeting and reconnect",t=>{
  const {live,shift,view,order,advance,join}=table(t);
  advance();
  const original=view().balance;
  order({course:"drink",id:"berry"});
  t.mock.timers.tick(29*60_000);
  advance();
  assert.equal(view().balance,original-600);
  t.mock.timers.tick(60_000);
  live.expireVisits(Date.now(),shift);
  assert.equal(view().balance,original);
  assert.equal(view().lines[0].refunded,true);
  assert.equal(view().total,0);
  assert.equal(view().stage,"starter");
  join();
  live.expireVisits(Date.now(),shift);
  assert.equal(view().balance,original);
});

test("unaffordable choices never commit. Voluntary departure releases the table and refunds an outstanding order once",t=>{
  const {db,live,account,shift,partyId,view,order,advance}=table(t);
  advance();
  // This café has no well. Its guest and staff copies both substitute the
  // zero-proof drink, including its own price, for the Sunset cocktail.
  const item={course:"drink",id:"sunrise"};
  assert.throws(()=>order({course:"drink",id:"sunset"}),/unavailable/);
  const balance=value=>db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(value,account.characterId);
  balance(42);
  assert.throws(()=>order(item),/enough/);
  assert.equal(view().lines.length,0);
  assert.equal(view().balance,42);
  balance(2000);
  order(item);
  assert.equal(view().balance,1300);
  live.leave(account,shift);
  live.leave(account,shift);
  assert.equal(view().balance,2000);
  assert.equal(view().stage,"closed");
  assert.equal(view().lines[0].refunded,true);
  assert.equal(db.prepare("SELECT state FROM parties WHERE id=?").get(partyId).state,"walked-out");
  assert.equal(db.prepare("SELECT 1 FROM service_tasks WHERE party_id=? AND state IN ('claimed','open','dining')").get(partyId),undefined);
});

test("finishing the meal can only bring forward the server visit after six actual minutes",t=>{
  const {db,shift,partyId,view,order,advance,live}=table(t);
  advance();
  db.prepare("UPDATE dining_visits SET stage='eating',lines_json=? WHERE party_id=?")
    .run(JSON.stringify([{course:"main",label:"Burger",priceCents:2400,delivered:true,deliveredAt:Date.now()}]),partyId);
  const id=live.createTask(shift,"server-dessert-check-read",partyId,null,{chainIndex:9,mainServedAt:Date.now()});
  const status=()=>db.prepare("SELECT state FROM service_tasks WHERE id=?").get(id).state;
  assert.equal(status(),"dining");
  const finish=()=>order({course:"finished"});
  t.mock.timers.tick(359999);
  assert.throws(finish,/time to eat/);
  t.mock.timers.tick(1);
  finish();
  assert.equal(status(),"open");
  assert.equal(view().stage,"waiting");
  advance();
  assert.equal(view().stage,"dessert");
});

for(const stage of ["drink","starter","main","dessert","check","refill"])test("the guest can request the check directly during "+stage,t=>{
  const {db,partyId,view,order,advance}=table(t);
  advance();
  db.prepare("UPDATE dining_visits SET stage=? WHERE party_id=?").run(stage,partyId);
  const before=view().balance;
  order({course:"check"});
  assert.throws(()=>order({course:"check"}),/Wait/);
  assert.equal(advance(),"server-split-payment");
  assert.equal(view().stage,"paid");
  assert.equal(view().balance,before);
});

for(const first of ["server-two-bite-check","server-dessert-check-read"])test("asking for the check during dinner brings staff back from "+first,t=>{
  const {db,shift,partyId,view,send,advance,live}=table(t);
  advance();
  db.prepare("UPDATE dining_visits SET stage='eating',lines_json=? WHERE party_id=?")
    .run(JSON.stringify([{course:"main",label:"Burger",priceCents:2400,delivered:true,deliveredAt:Date.now()}]),partyId);
  const id=live.createTask(shift,first,partyId,null,{chainIndex:first==="server-two-bite-check"?8:9,mainServedAt:Date.now()});
  assert.equal(db.prepare("SELECT state FROM service_tasks WHERE id=?").get(id).state,"dining");
  assert.equal(view().serverPresent,false);
  send({course:"check"});
  assert.equal(view().stage,"settling");
  assert.throws(()=>send({course:"check"}),/Wait/);
  if(first==="server-two-bite-check")assert.equal(advance(),first);
  assert.equal(advance(),"server-dessert-check-read");
  assert.equal(advance(),"server-split-payment");
  assert.equal(view().stage,"paid");
  assert.equal(view().lines.length,1);
});

test("a refill during dinner doesn't bypass eating or swallow a server's dessert visit",t=>{
  const {db,partyId,view,order,advance}=table(t);
  advance();
  const dinner=()=>db.prepare("UPDATE dining_visits SET stage='eating',lines_json=? WHERE party_id=?")
    .run(JSON.stringify([{course:"main",label:"Burger",priceCents:2400,delivered:true,deliveredAt:Date.now()}]),partyId);
  dinner();
  assert.throws(()=>order({course:"drink",id:"lime"}),/Wait/);
  order({course:"refill"});
  assert.equal(view().total,2400);
  order({course:"drink",id:"lime"});
  advance();advance();advance();
  assert.equal(view().stage,"eating");
  assert.equal(view().total,2600);
  order({course:"refill"});
  order({course:"drink",id:"berry"});
  advance();advance();
  diningHandoff(db,partyId,"server-dessert-check-read",{});
  assert.equal(view().stage,"waiting");
  advance();
  assert.equal(view().stage,"dessert");
  assert.equal(view().total,3200);
});

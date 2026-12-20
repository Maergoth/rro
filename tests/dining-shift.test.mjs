import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {Coworkers,visitWorkMs,visitWindow,workTime} from "../dist/server/coworkers.js";
import {closeVisit} from "../dist/server/dining-visit.js";

const reg=loadContent(),region="us-mid-atlantic";

test("two authenticated diners complete orders, mains and checks on one NPC table with separate dining rewards",t=>{
  const {db,live,account,shift,view,venue,tick}=restaurant(t,{privateBooking:true});
  const {account:other}=signup(db,reg,{username:"Other",displayName:"Other",email:"other@test.invalid",password:randomUUID()});
  const home=live.listRestaurants(region).find(r=>r.isNpc && r.id!==venue.id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),other.characterId,home.id,region,"server",Date.now());
  const {partyId}=live.join(account,shift,{kind:"guest",dineIn:true,partySize:1});
  const {partyId:original}=live.join(other,shift,{kind:"guest",dineIn:true,partySize:1});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(shift);
  const peer=()=>live.view(live.snapshot(shift),other.characterId).visit;
  const step=()=>{live.heartbeat(other,shift);tick(3000)};
  const cmd=(who,type,payload)=>live.handleCommand(who,{type,payload,id:randomUUID(),shiftId:shift});
  for(let i=0;i<35 && !view().visit.invitation;i++)step();
  cmd(account,"guest.table",{partyId,characterId:other.characterId,action:"invite"});
  cmd(other,"guest.table",{partyId:original,characterId:account.characterId,action:"accept",id:peer().invitation.id});
  const menus=[{drink:"soda",starter:"garden",main:"house",dessert:"sundae"},{drink:"orange",starter:"garden",main:"special",dessert:"cake"}];
  const state=()=>db.prepare("SELECT stage,revision FROM dining_visits WHERE party_id=?").get(partyId);
  const trail=[];
  for(let i=0;i<1200 && state().stage!=="paid";i++){
    const {stage,revision}=state();
    if(stage!==trail.at(-1))trail.push(stage);
    if((stage==="check" || menus[0][stage]) && view().visit.takingOrder){
      for(const [index,who] of [account,other].entries())
        cmd(who,"guest.course",{partyId,revision,course:stage,id:menus[index][stage]});
    }
    step();
  }
  const work=db.prepare("SELECT activity_id,state FROM service_tasks WHERE party_id=? AND state<>'completed'").all(partyId);
  assert.equal(state().stage,"paid",JSON.stringify({trail,work}));
  for(const [i,v] of [view().visit,peer()].entries()){
    assert.deepEqual(v.lines.map(l=>l.id),Object.values(menus[i]));
    assert.ok(v.lines.every(l=>l.delivered && !l.refunded && l.seat===i+1));
    const id=i?other.characterId:account.characterId;
    const billed=db.prepare("SELECT sum(-amount_cents) n FROM ledger_entries WHERE category='meal-order' AND character_id=? AND reference_id=?").get(id,partyId).n;
    assert.equal(v.total,billed);
    assert.equal(db.prepare("SELECT percent FROM dining_rewards WHERE party=? AND worker=?").get(partyId,id)?.percent,billed>=4000?15:billed>=2500?10:5);
  }
});
const pour="server-beverage-discovery",plate="chef-plate-inspection",deliver="server-delivery-seat-match";
test("NPC work follows the frozen menu, the remaining pours, and distance. Heat still uses real burners",()=>{
  const cocktail={drinkId:"sunset",deliverGlass:true};
  assert.equal(visitWorkMs(pour,{drinkId:"soda",deliverGlass:true}),20000);
  assert.equal(visitWorkMs(pour,cocktail),130000);
  assert.equal(visitWorkMs(pour,{...cocktail,drinkId:"soda",board:{variations:{soda:"espresso"},prices:{}}}),48000);
  assert.ok(visitWorkMs(pour,cocktail,2)<visitWorkMs(pour,cocktail,1));
  assert.ok(visitWindow(pour,cocktail,75000)>workTime(visitWorkMs(pour,cocktail),1));
  assert.equal(visitWindow(pour,{drinkId:"soda"},75000),75000);
  assert.equal(visitWorkMs(plate,{extra:"garden"}),95000);
  assert.equal(visitWorkMs(plate,{extra:"cake"}),42000);
  assert.equal(visitWorkMs(plate,{extra:"sundae"}),70000);
  assert.ok(visitWorkMs(deliver,{quantity:2},0,18)>visitWorkMs(deliver,{quantity:1},0,5));
  assert.equal(visitWorkMs("cook-heat-control",{}),undefined);
  assert.equal(visitWorkMs(pour,{...cocktail,guestChallenge:true}),undefined);
});

function restaurant(t,{privateBooking=false}={}){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"Visitor",displayName:"Visitor",email:"visitor@test.invalid",password:randomUUID()});
  const [home,venue]=live.listRestaurants(region).filter(r=>r.isNpc);
  // These timing checks order a specific burger, salad and sundae.
  db.prepare("INSERT INTO restaurant_menus(restaurant_id,mains_json) VALUES(?,?)")
    .run(venue.id,'["house","special","tasting"]');
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),account.characterId,home.id,region,"server",Date.now());
  // Keep the timed visit independent of random opening orders competing
  // for burners. Restore admissions before the actual guest joins.
  const opening=privateBooking && t.mock.method(live,"createParty",()=>null);
  const shift=live.visitNpc(venue.id,account).id;
  if(opening)opening.mock.restore();
  const tick=ms=>{t.mock.timers.tick(ms);live.heartbeat(account,shift);live.tick()};
  const view=()=>live.view(live.snapshot(shift),account.characterId);
  return {db,live,account,shift,tick,view,venue};
}

test("an ordinary table keeps its original work budget even alongside a first-person guest",t=>{
  const {db,live,account,shift,venue}=restaurant(t);
  const {partyId}=live.join(account,shift,{kind:"guest",dineIn:true,partySize:1});
  const ordinary=live.snapshot(shift).parties.find(p=>p.kind==="npc")?.id??live.createParty(shift,"npc",null,1);
  assert.ok(ordinary);
  const crew=new Coworkers(db);
  const [server]=crew.roster(shift,venue.id,[{id:"bar",roleId:"server",slotIndex:0,staffing:"npc"}]);
  const now=Date.now();
  const work=(party_id,id)=>({party_id,id,activity_id:pour,updated_at:now,due_at:now+200000,priority:75,
    context_json:JSON.stringify({drinkId:"sunset",deliverGlass:true})});
  const first=work(ordinary,"quick");
  const second=work(partyId,"long");
  const serve=(ticket,ms)=>crew.plan(shift,server,[ticket],now+ms,()=>4000);
  assert.equal(serve(first,1000),undefined);
  assert.equal(serve(first,workTime(4000,server.level)-1),undefined);
  assert.equal(serve(first,workTime(4000,server.level)),first);
  assert.equal(serve(second,8000),undefined);
  assert.equal(serve(second,90000),undefined);
  assert.equal(serve(second,7000+workTime(130000,server.level)),second);
});

// Exercise the boundary between a charged personal order and physical trays
// without waiting through other tables' real grill clocks in every edge case.
function tableForDinner(t,size){
  const {db,live,account,shift,view,venue}=restaurant(t);
  const {partyId}=live.join(account,shift,{kind:"guest",dineIn:true,partySize:size});
  db.prepare("UPDATE dining_visits SET stage='main' WHERE party_id=?").run(partyId);
  const visit=()=>view().visit;
  for(let i=0;i<50 && !visit().takingOrder;i++)t.mock.timers.tick(1000);
  assert.ok(visit().takingOrder);
  const {revision,balance}=visit();
  const command={id:randomUUID(),type:"guest.course",shiftId:shift,payload:{partyId,revision,course:"main",id:"house"}};
  return {db,live,account,shift,view,venue,partyId,visit,balance,command};
}

test("a lost receipt write rolls back the meal, charge and work before a safe retry",t=>{
  const {db,live,account,partyId,visit,balance,command}=tableForDinner(t,1);
  const tasks=()=>db.prepare("SELECT COUNT(*) AS n FROM service_tasks WHERE party_id=?").get(partyId).n;
  const initial=tasks();
  db.exec(`CREATE TEMP TRIGGER reject_receipt BEFORE INSERT ON command_log
    BEGIN SELECT RAISE(ABORT,'receipt failed'); END`);
  assert.throws(()=>live.handleCommand(account,command),/receipt failed/);
  assert.equal(visit().revision,command.payload.revision);
  assert.equal(visit().balance,balance);
  assert.equal(tasks(),initial);
  db.exec("DROP TRIGGER reject_receipt");
  const result=live.handleCommand(account,command);
  assert.ok(result.costCents>0);
  assert.deepEqual(live.handleCommand(account,command),result);
  assert.equal(visit().balance,balance-result.costCents);
  assert.equal(tasks(),initial+1);
});

function readyDinner(t,size){
  const {db,live,account,shift,view,venue,partyId,visit,balance,command}=tableForDinner(t,size);
  live.handleCommand(account,command);
  assert.ok(visit().balance<balance);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE party_id=?").run(partyId);
  const own={part:"main",quantity:1,course:1,menuId:"house",...(size>1?{dinnerTray:1,dinnerTrays:2}:{})};
  const companions={...own,dinnerTray:2,quantity:size-1};
  const tray=live.createTask(shift,deliver,partyId,null,own);
  const other=size>1?live.createTask(shift,deliver,partyId,null,companions):null;
  function serve(id,context){
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),id);
    live.advanceParty(partyId,deliver,context);
  }
  function drop(){
    const {account:runner}=signup(db,reg,{username:"Runner",displayName:"Runner",email:"runner@test.invalid",password:randomUUID()});
    db.prepare("UPDATE service_tasks SET state='claimed',claimed_by_character_id=?,phase_index=1 WHERE id=?").run(runner.characterId,tray);
    db.prepare("DELETE FROM protein_lots WHERE restaurant_id=? AND protein='patty'").run(venue.id);
    const impact={};
    live.onImpact(shift,runner.characterId,{wet:true,fall:true,force:1},impact);
    assert.equal(impact.unavailablePlates,1);
  }
  return {visit,balance,own:()=>serve(tray,own),others:()=>serve(other,companions),drop,
    leave:()=>closeVisit(db,partyId),refunds:()=>db.prepare("SELECT amount_cents FROM ledger_entries WHERE category='meal-refund' AND reference_id=?").all(partyId)};
}

for(const first of ["own","others"])test("group delivery records only the diner's own tray, first tray is "+first,t=>{
  const table=readyDinner(t,3);
  const paid=table.visit().balance;
  table[first]();
  const arrived=Date.now();
  assert.equal(table.visit().stage,"waiting");
  assert.equal(table.visit().lines[0].delivered,first==="own");
  t.mock.timers.tick(31000);
  table[first==="own"?"others":"own"]();
  assert.equal(table.visit().stage,"eating");
  assert.equal(table.visit().lines[0].deliveredAt,first==="own"?arrived:Date.now());
  table.leave();
  assert.equal(table.visit().balance,paid);
  assert.equal(table.refunds().length,0);
});

for(const first of ["own","others"])test("leaving mid-service refunds only an undelivered personal plate, first tray is "+first,t=>{
  const table=readyDinner(t,3);
  const paid=table.visit().balance;
  table[first]();
  assert.equal(table.visit().stage,"waiting");
  table.leave();
  assert.equal(table.visit().balance,first==="own"?paid:table.balance);
  assert.equal(table.refunds().length,first==="own"?0:1);
});

for(const size of [1,3])test("sold-out dropped personal plate refunds once for party of "+size,t=>{
  const table=readyDinner(t,size);
  const cost=table.visit().total;
  table.drop();
  assert.equal(table.visit().balance,table.balance);
  assert.equal(table.visit().total,0);
  assert.equal(table.visit().stage,size>1?"waiting":"check");
  if(size>1)table.others();
  assert.equal(table.visit().lines[0].delivered,false);
  assert.equal(table.visit().lines[0].refunded,true);
  table.leave();
  assert.deepEqual(table.refunds().map(r=>r.amount_cents),[cost]);
});

for(const size of [1,3])test("a party of "+size+" finishes a real NPC visit from host through the check and review",t=>{
  const {db,live,account,shift,tick,view}=restaurant(t,{privateBooking:true});
  const {partyId}=live.join(account,shift,{kind:"guest",dineIn:true,partySize:size});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(shift);
  const start=Date.now(),record=db.prepare("SELECT stage,revision FROM dining_visits WHERE party_id=?");
  const state=()=>record.get(partyId);
  const review=()=>db.prepare("SELECT rating FROM restaurant_reviews WHERE party_id=?").all(partyId);
  const menu={drink:size===1?"soda":"sunrise",starter:"garden",main:"house",dessert:"sundae"};
  const log=[];
  const tasks=()=>db.prepare("SELECT activity_id,created_at,completed_at,context_json,state FROM service_tasks WHERE party_id=? ORDER BY rowid").all(partyId);
  let revision=-1;
  for(let i=0;i<1200 && !review().length;i++){
    const {stage,revision:next}=state();
    if(revision!==next){
      const v=view().visit;
      assert.equal(v.stage,stage);
      if((Object.hasOwn(menu,stage) || stage==="check") && !v.takingOrder){
        tick(3000);
        continue;
      }
      revision=next;
      log.push([stage,(Date.now()-start)/1000]);
      if(Object.hasOwn(menu,stage) || stage==="check"){
        const payload={partyId,revision,course:stage};
        if(stage!=="check")payload.id=menu[stage];
        live.handleCommand(account,{id:randomUUID(),type:"guest.course",shiftId:shift,payload});
      }
    }
    tick(3000);
  }
  const done=tasks().filter(r=>r.state==="completed");
  const seconds=activity=>done.filter(r=>r.activity_id===activity).map(r=>(r.completed_at-r.created_at)/1000);
  t.diagnostic(JSON.stringify({size,log,pour:seconds(pour),plate:seconds(plate),deliver:seconds(deliver),heat:seconds("cook-heat-control")}));
  assert.equal(state().stage,"paid");
  assert.equal(review().length,1);
  assert.equal(done.filter(t=>t.activity_id==="server-split-payment").length,1);
  const v=view().visit;
  assert.deepEqual(v.lines.map(l=>l.id),Object.values(menu));
  assert.ok(v.lines.every(l=>l.delivered && !l.refunded));
  assert.ok(seconds(pour)[0]>=(size===1?19:125));
  assert.ok(seconds(plate)[0]>=90 && seconds(plate).at(-1)>=67);
  assert.ok(seconds("cook-heat-control").length>=size);
  assert.ok(seconds("cook-heat-control").every(n=>n>200));
  assert.ok(seconds(deliver).every(n=>n>=8));
  assert.ok(v.lines[2].deliveredAt-v.lines[2].orderedAt>250000);
  assert.ok(v.lines[3].orderedAt-v.lines[2].deliveredAt>=15*60000);
});

import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {createDatabase} from "../dist/server/database.js";
import {ownerReports} from "../dist/server/owner-report.js";
import {lastShiftReport} from "../dist/server/shift-report.js";
import {visitFor,closeVisit,diningHandoff} from "../dist/server/dining-visit.js";
import {setMenu} from "../dist/server/menu.js";
import {TABLET_SKU} from "../dist/server/pos.js";
import {makeSide} from "../dist/server/side-batches.js";
import {rush} from "./alpha-network.mjs";
import {visualAnswer} from "./visual-inputs.mjs";

async function dinner(t,board,partySize=1){
  const r=await rush(t);
  const {lead,db,house,coworker,tick}=r;
  if(board)setMenu(db,house,lead.id,{bulk:true,mains:["house","special"],sides:["fries","potatoes"],
    starters:["garden"],desserts:[],pricing:"standard",...board});
  const guest=r.player("Diner",null);
  const {snapshot}=await lead.join();
  const pos=snapshot.layout.objects.find(o=>o.definitionId==="pos-terminal").id;
  const {partyId}=await guest.join(partySize);
  coworker(partyId,"host-busser-arrival-dialogue");
  const visit=async(diner=guest)=>(await diner.frame()).visit;
  const {tableObjectId:table,balance}=await visit();
  function attend(object=table){
    lead.place(object);
    tick(1000);
  }
  async function course(choice,diner=guest,key){
    const {revision}=await visit(diner);
    return diner.act("guest.course",{partyId,revision,...choice},key);
  }
  function serve(first=true,count=1){
    coworker(partyId,first?"server-contextual-greeting":"server-seat-order");
    for(let i=0;i<count;i++)coworker(partyId,"server-beverage-discovery");
    for(let i=0;i<count;i++)coworker(partyId,"server-delivery-seat-match");
  }
  const ledger=(diner=guest)=>db.prepare(`SELECT amount_cents FROM ledger_entries
    WHERE character_id=? AND reference_id=? AND category IN ('meal-order','meal-refund') ORDER BY rowid`)
    .all(diner.id,partyId).map(e=>e.amount_cents);
  return {...r,partyId,table,balance,guest,visit,attend,course,serve,ledger,pos};
}

async function payment(r,partyId,expected,shares){
  const {lead,tick,task}=r;
  const check=async()=>(await lead.frame()).tasks.find(j=>j.partyId===partyId && j.activityId==="server-split-payment");
  let ticket=await check();
  assert.ok(ticket,"Server can reach the requested check");
  if(ticket.stop.objectIds){
    const objectId=ticket.stop.objectId;
    lead.place(objectId);
    tick(1000);
    await lead.act("table.receipt",{action:"print",partyId,objectId,totalCents:expected});
    ticket=await check();
  }
  assert.equal(ticket.stop.objectId,(await lead.frame()).parties.find(p=>p.id===partyId).tableObjectId);
  lead.place(ticket.stop.objectId);
  tick(1000);
  const taskId=ticket.id;
  const {challenge}=await lead.act("task.claim",{taskId,visual:true});
  assert.equal(challenge.service.checkCents,expected);
  if(shares){
    assert.deepEqual(challenge.service.seatCents,shares);
    assert.deepEqual(challenge.service.checks.map(x=>x.cents),shares);
  }
  const payload={taskId,phase:0,inputs:visualAnswer(challenge)},key=randomUUID();
  const result=await lead.act("task.action",payload,key);
  assert.ok(result.completed);
  assert.deepEqual(await lead.act("task.action",payload,key),result);
  assert.equal(task(taskId).action_count,1);
}

function verifyTip(r,partyId,net){
  r.coworker(partyId,"host-busser-reset-sequence");
  const tips=r.db.prepare("SELECT * FROM server_tips WHERE party_id=?").all(partyId);
  assert.equal(tips.length,1);
  assert.equal(tips[0].character_id,r.lead.id);
  assert.equal(tips[0].check_cents,net);
  assert.equal(tips[0].tip_cents,Math.round(net*tips[0].percent/100));
}

function reopenReceipt(t,r){
  const folder=mkdtempSync(join(tmpdir(),"rro-check-"));
  const file=join(folder,"dinner.sqlite");
  r.db.prepare("VACUUM INTO ?").run(file);
  const db=createDatabase(file,r.reg);
  t.after(()=>{db.close();rmSync(folder,{recursive:true,force:true});});
  const {partyId,shift}=r;
  const receipt=worker=>visitFor(db,shift,worker.id);
  const entries=()=>db.prepare("SELECT COUNT(*) n FROM ledger_entries WHERE reference_id=?").get(partyId).n;
  const count=entries();
  diningHandoff(db,partyId,"server-split-payment",{});
  closeVisit(db,partyId);
  assert.equal(entries(),count);
  return {db,receipt};
}

function ownerStatement(db,r,sales,during=0){
  const [report]=ownerReports(db,r.house);
  assert.equal(report.salesCents,sales);
  assert.equal(report.duringCents,during);
  assert.equal(report.recoveryCents,Math.abs(during));
  const costs=report.staffCents+report.npcCents+report.reliefCents+report.otherCents;
  assert.equal(report.serviceCents,sales-costs-report.prepaidCents-report.recoveryCents);
  assert.equal(report.closingCents,report.openingCents+during+sales-costs-report.loanCents);
  assert.equal(report.closingCents,db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(r.house).treasury_cents);
  assert.equal(report.salesCents,db.prepare("SELECT amount_cents FROM ledger_entries WHERE reference_id=? AND category='shift-revenue'").get(r.shift).amount_cents);
  return report;
}

test("Diner calls the server, times out, leaves during service, returns for hot and cold drinks and requests the check directly",async t=>{
  const r=await dinner(t,{drinks:["soda","orange"],variations:{soda:"coffee"},prices:{soda:210,orange:310}});
  const {lead,guest,visit,tick,live,shift,partyId,balance,attend,serve,course,ledger}=r;
  const call=async()=>(await lead.frame()).presences.find(p=>p.characterId===guest.id).tableCall;
  assert.ok((await guest.act("guest.call",{partyId,level:2})).called);
  assert.equal((await call()).level,2);
  assert.equal((await visit()).takingOrder,false);
  attend();
  assert.equal((await call()).by,"RiverServer");
  const {orderUntil,revision}=await visit();
  assert.ok(orderUntil>Date.now());
  tick(orderUntil-Date.now()-1);
  live.automaticOrders(shift,Date.now());
  assert.deepEqual(ledger(),[]);
  tick(2);
  live.automaticOrders(shift,Date.now());
  live.automaticOrders(shift,Date.now());
  assert.equal((await guest.input("guest.course",{partyId,revision,course:"drink",id:"orange"})).error.status,409);
  assert.deepEqual(ledger(),[-210]);
  await guest.act("guest.seat",{partyId,seated:false});
  assert.equal((await visit()).awayFromTable,true);
  assert.ok((await lead.frame()).presences.find(p=>p.characterId===guest.id).awayFromTable);
  serve();
  const coffee=await visit();
  assert.equal(coffee.lines[0].temperature,"hot");
  assert.equal((await guest.input("guest.sip",coffee.sip)).error.status,409);
  await guest.act("guest.seat",{partyId,seated:true});
  const sip=async()=>guest.act("guest.sip",(await visit()).sip);
  assert.equal((await sip()).sips,1);
  assert.ok((await sip()).burnUntil>Date.now());
  assert.equal((await sip()).drank,false);
  tick(10001);
  assert.equal((await sip()).sips,3);
  await course({course:"drink",id:"orange"});
  serve(false);
  assert.equal((await sip()).sips,1);
  assert.equal((await sip()).sips,2);
  assert.ok((await sip()).freezeUntil>Date.now());
  assert.equal((await sip()).drank,false);
  assert.equal((await visit()).stage,"starter");
  await course({course:"check"});
  await payment(r,partyId,520);
  assert.equal((await visit()).stage,"paid");
  assert.equal((await visit()).balance,balance-520);
  assert.deepEqual(ledger(),[-210,-310]);
  verifyTip(r,partyId,520);
});

test("An unserved diner leaves at the hour limit with one refund, even on a repeated timeout and late input",async t=>{
  const {live,lead,visit,balance,tick,partyId,shift,attend,ledger,guest}=await dinner(t);
  attend();
  const payload={partyId,revision:(await visit()).revision,course:"drink",id:"berry"},key=randomUUID();
  const order=await guest.act("guest.course",payload,key);
  assert.equal((await visit()).balance,balance-order.costCents);
  tick(3600001);
  live.expireVisits(Date.now(),shift);
  live.expireVisits(Date.now(),shift);
  assert.equal((await visit()).stage,"closed");
  assert.equal((await guest.input("guest.course",payload,key)).error.status,403);
  assert.equal((await visit()).balance,balance);
  assert.deepEqual(ledger(),[-order.costCents,order.costCents]);
  assert.ok(!(await lead.frame()).presences.some(p=>p.characterId===guest.id));
});

function receipts(r,partyId=r.partyId){
  const {lead,pos}=r;
  const bill=async()=>(await lead.frame()).posChecks.find(b=>b.partyId===partyId);
  const print=totalCents=>lead.act("table.receipt",{objectId:pos,partyId,totalCents,action:"print"});
  const adjust=(totalCents,percent)=>lead.input("table.receipt",{objectId:pos,partyId,totalCents,action:"discount",percent});
  return {bill,print,adjust};
}

test("Manager loses the credit receipt, reconnects and recovers the disputed check exactly once through clock-out",async t=>{
  const r=await dinner(t);
  const {lead,guest,pos,partyId,db,shift,live,visit,attend,course,serve,balance,ledger}=r;
  const manager=r.player("DutyManager","manager");
  await manager.join();
  attend();
  for(let i=0;i<3;i++){
    await course({course:"drink",id:"berry"});
    serve(i===0);
  }
  await course({course:"check"});
  const {print,bill,adjust}=receipts(r);
  attend(pos);
  await print(1800);
  assert.ok((await bill()).printedAt);
  // Pin the incident independently of randomized traits and service speed.
  db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
    VALUES(?,?,?,'service',-14,'We asked for help but nobody followed up.',?)`).run(randomUUID(),shift,partyId,Date.now());
  const open=await manager.frame();
  const dispute=open.parties.find(p=>p.id===partyId).recovery;
  const {id:choice,costCents,offset}=dispute.options.find(o=>o.id==="dish");
  assert.ok(dispute.eligible);
  assert.equal(costCents,1200);
  const payload={partyId,choice,preview:{dimension:dispute.dimension,costCents,offset}},key=randomUUID();
  const saved=()=>db.prepare("SELECT * FROM service_recoveries WHERE party_id=?").get(partyId);
  await manager.loseAck("manager.recover",payload,key,()=>!!saved());
  await manager.join();
  assert.equal((await manager.act("manager.recover",payload,key)).costCents,costCents);
  assert.equal((await manager.input("manager.recover",payload)).error.status,409);
  assert.equal((await manager.input("manager.recover",{partyId,choice:"comp"})).error.status,409);
  assert.equal((await adjust(600,10)).error.status,409);
  assert.equal(saved().command_id,key);
  const corrected=await manager.frame();
  assert.equal(corrected.balance.recoveryCents,costCents);
  assert.equal(corrected.balance.cashCents,open.balance.cashCents-costCents);
  assert.equal(corrected.parties.find(p=>p.id===partyId).recovery.choice,choice);
  assert.equal((await bill()).printedAt,null);
  assert.equal((await bill()).creditCents,costCents);
  assert.equal((await visit()).creditCents,costCents);
  assert.equal((await visit()).total,600);
  assert.equal((await print(600)).totalCents,600);
  await payment(r,partyId,600);
  assert.equal((await visit()).balance,balance-600);
  assert.deepEqual(ledger(),[-600,-600,-600,1200]);
  assert.deepEqual((await guest.frame()).visit.lines.map(l=>l.delivered),[true,true,true]);
  verifyTip(r,partyId,600);
  const table=(await visit()).tableLabel;
  live.closeShift(shift);
  const report=(await manager.bootstrap()).lastShiftReport;
  assert.equal(report.shiftId,shift);
  assert.deepEqual(report.recoveries,[{table,choice,costCents,dimension:"service"}]);
  assert.equal(report.score,null);
  assert.equal((await lead.bootstrap()).lastShiftReport.recoveries,undefined);
  const rows=db.prepare("SELECT amount_cents FROM ledger_entries WHERE reference_id=? AND category='service-recovery'").all(shift);
  assert.deepEqual(rows.map(r=>r.amount_cents),[-1200]);
  assert.equal(saved().command_id,key);
  const restored=reopenReceipt(t,r);
  ownerStatement(restored.db,r,1800,-1200);
  assert.deepEqual(lastShiftReport(restored.db,manager.id).recoveries.map(c=>c.costCents),[1200]);
  assert.equal(restored.receipt(guest).total,600);
});

test("Two players split a printed tab by seat and keep the same shares in their personal wallets after payment retry",async t=>{
  const r=await dinner(t,{drinks:["berry","orange"],prices:{berry:601,orange:397}});
  const {guest,partyId,visit,course,serve,pos,attend,ledger}=r;
  const other=r.player("Tablemate",null);
  await other.join();
  for(const [diner,action] of [[guest,"invite"],[other,"accept"]]){
    const v=await visit(diner);
    await diner.act("guest.table",{partyId:v.partyId,id:v.invitation.id,characterId:v.invitation.characterId,action});
  }
  attend();
  const guests=[guest,other];
  const before=await Promise.all(guests.map(visit));
  assert.deepEqual(before.map(v=>v.seat),[1,2]);
  await Promise.all([course({course:"drink",id:"berry"}),course({course:"drink",id:"orange"},other)]);
  serve(true,2);
  await Promise.all(guests.map(w=>course({course:"check"},w)));
  const {bill,print,adjust}=receipts(r);
  attend(pos);
  assert.equal((await bill()).canOrderBar,false);
  assert.deepEqual((await bill()).seatCents,[601,397]);
  assert.equal((await print(998)).totalCents,998);
  assert.equal((await adjust(998,99)).error.status,400);
  assert.equal((await adjust(998,10)).result.discountCents,100);
  assert.equal((await adjust(898,10)).error.status,409);
  assert.equal((await bill()).printedAt,null);
  const printed=await print(898);
  const net=await bill();
  assert.equal(printed.printedAt,net.printedAt);
  assert.equal(printed.totalCents,898);
  assert.deepEqual(net.requestedChecks,[{from:1,to:1,cents:541},{from:2,to:2,cents:357}]);
  const shares=[541,357];
  await payment(r,partyId,898,shares);
  for(const [i,diner] of guests.entries()){
    const v=await visit(diner);
    assert.equal(v.stage,"paid");
    assert.deepEqual(v.lines.map(l=>l.seat),[i+1]);
    assert.equal(v.total,shares[i]);
    assert.equal(v.balance,before[i].balance-shares[i]);
    assert.deepEqual(ledger(diner),i===0?[-601,60]:[-397,40]);
  }
  verifyTip(r,partyId,898);
  r.live.closeShift(r.shift);
  const restored=reopenReceipt(t,r);
  ownerStatement(restored.db,r,898);
  assert.deepEqual(guests.map(w=>restored.receipt(w).total),shares);
  assert.deepEqual(guests.map(w=>restored.receipt(w).creditCents),[60,40]);
});

test("Full tablet dinner splits one shared salad and one extra drink across a discounted pair of printed checks",async t=>{
  const r=await rush(t,{npc:true});
  const {lead,db,reg,live,shift,house,tick}=r;
  const chef=r.player("MenuChef","chef");
  await chef.join();
  setMenu(db,house,chef.id,{mains:["house"],sides:["fries"],drinks:["soda"],bulk:false,starters:["garden"],
    desserts:["cake"],variations:{},prices:{soda:267,garden:551,cake:800}});
  db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(house,TABLET_SKU);
  const {snapshot}=await lead.join();
  const p=live.createParty(shift,"npc",null,2);
  // Pin the guests' requests before the greeting. Everything they receive,
  // including the extra drink and shared plate, must come through the kitchen.
  db.prepare("UPDATE parties SET traits_json='[]' WHERE id=?").run(p);
  // A random topping such as a 25-cent cherry also carries over to the refill.
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(json_remove(guest_voice,'$.npcChoice','$.npcDrinks'),'$.plan.starter','garden',
    '$.plan.dessert','cake','$.plan.after','soda','$.plan.refill','','$.positions.starter',1,
    '$.positions.refill',0,'$.positions.dessert',1,'$.plan.pace.dessertMs',0) WHERE party_id=?`).run(p);
  r.coworker(p,"host-busser-arrival-dialogue");
  const job=async activity=>(await lead.frame()).tasks.find(j=>j.partyId===p && j.activityId===activity);
  const greet=await job("server-contextual-greeting");
  db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.splitAfter',json('[1]')) WHERE id=?").run(greet.id);
  lead.place(greet.stop.objectId);
  tick(121000);
  const opening=await lead.act("task.claim",{taskId:greet.id,visual:true});
  await lead.act("task.action",{taskId:greet.id,phase:0,inputs:visualAnswer(opening.challenge)});
  const tableNumber=Number((await lead.frame()).parties.find(pt=>pt.id===p).tableLabel.slice(1));
  // Use the simulation's spoken answer for deterministic tablet selections.
  const sendOrder=async(part,count,taskId)=>{
    if(!taskId){
      const ticket=await job("server-seat-order");
      taskId=ticket.id;
      lead.place(ticket.stop.objectId);
      tick(1000);
      await lead.act("task.claim",{taskId,visual:true});
    }
    const courseLines=[];
    for(let i=0;i<count;i++){
      const ticket=live.snapshot(shift).tasks.find(j=>j.id===taskId),{conversation:c,target,sequence}=ticket.challenge;
      assert.equal(c.part,part);
      assert.equal(c.courseSeats.length,count);
      assert.equal(c.courseLine,i);
      const item=c.menu.find(m=>m.id===c.ids[target]);
      const inputs=[item.id,item.modifiers.indexOf(c.modifiers[sequence[1]]??"As served"),-1];
      if(c.withSide)inputs.push("fries",sequence[4]);
      courseLines.push({seat:c.speaker.seat,inputs});
      if(!c.courseLast)await lead.act("task.action",{taskId,phase:ticket.phaseIndex,deferOrder:true});
      else assert.ok((await lead.act("task.action",{taskId,phase:ticket.phaseIndex,courseLines,tableNumber})).courseSent);
    }
  };
  const npc=activity=>{
    const ticket=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id=? AND state IN ('open','dining')").get(p,activity);
    assert.ok(ticket,"Expected "+activity);
    live.finishNpcWork(ticket,house,snapshot.layout.furnitureEffects,6);
  };
  const pour="server-beverage-discovery",plate="chef-plate-inspection",delivery="server-delivery-seat-match";
  await sendOrder("drink",2,greet.id);
  const rounds=db.prepare("SELECT id FROM service_tasks WHERE party_id=? AND activity_id=? AND state='open'").all(p,pour);
  for(const _ of rounds){
    npc(pour);
    npc(delivery);
  }
  await sendOrder("starter",1);
  await sendOrder("main",2);
  db.prepare("UPDATE protein_lots SET drawer_qty=MIN(portions,4) WHERE restaurant_id=?").run(house);
  const applianceId=snapshot.layout.objects.find(o=>o.definitionId==="range").id;
  const fries=makeSide(db,reg,shift,"npc:cook",{action:"start",sideId:"fries",count:2,applianceId,position:1},Date.now()-180000);
  makeSide(db,reg,shift,"npc:cook",{action:"finish",id:fries.id},Date.now());
  npc("cook-knife-prep");
  npc("cook-heat-control");
  npc("cook-heat-control");
  makeSide(db,reg,shift,"npc:chef",{action:"prep",sideId:"garden",count:1},Date.now()-60000);
  npc(plate);
  npc(plate);
  npc(delivery);
  npc(delivery);
  npc("server-two-bite-check");
  npc("server-dessert-check-read");
  await sendOrder("dessert",1);
  npc(plate);
  npc(delivery);
  await sendOrder("refill",1);
  npc(pour);
  npc(delivery);
  const pos=snapshot.layout.objects.find(o=>o.definitionId==="pos-terminal").id;
  lead.place(pos);tick(1000);

  const delay=db.prepare("SELECT created_at FROM service_tasks WHERE party_id=? AND activity_id='server-split-payment'").get(p);
  tick(Math.max(0,delay.created_at-Date.now())+1000);
  live.stepRoom(db.prepare("SELECT * FROM service_shifts WHERE id=?").get(shift),Date.now(),false);
  const {bill,adjust,print}=receipts({...r,pos},p);
  const original=await bill();
  assert.equal(original.ready,true);
  assert.equal(original.lines.length,7);
  assert.deepEqual(original.lines.filter(l=>l.shared).map(l=>l.totalCents),[551]);
  const sodas=original.lines.filter(l=>l.label==="Plain soda");
  assert.deepEqual(sodas.map(l=>l.seat).sort(),[1,1,2]);
  assert.deepEqual(sodas.map(l=>l.totalCents),[267,267,267]);
  // Each cover is $26.46. Seat one pays the extra cent on the split salad.
  assert.equal(original.coverCents,5292);
  assert.deepEqual(original.seatCents,[3456,3988]);
  assert.equal((await adjust(7444,10)).result.discountCents,744);
  const printed=await print(6700);
  const adjusted=await bill();
  assert.equal(adjusted.printedAt,printed.printedAt);
  assert.equal(printed.totalCents,6700);
  assert.deepEqual(adjusted.requestedChecks,[{from:1,to:1,cents:3111},{from:2,to:2,cents:3589}]);
  await payment(r,p,6700,[3111,3589]);
  verifyTip(r,p,6700);
});

test("A full comp caps the wallet credit at the served price and still closes with the guests",async t=>{
  const r=await dinner(t);
  const {guest,db,partyId,balance,ledger,shift,pos,attend,course,serve,visit}=r;
  const manager=r.player("OnDuty","manager");
  await manager.join();
  attend();
  await course({course:"drink",id:"orange"});
  serve();
  await course({course:"check"});
  db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
    VALUES(?,?,?,'food',-20,'The ingredients tasted stale.',?)`).run(randomUUID(),shift,partyId,Date.now());
  await manager.act("manager.recover",{partyId,choice:"comp"});
  attend(pos);
  assert.equal((await receipts(r).bill()).creditCents,400);
  assert.equal((await receipts(r).print(0)).totalCents,0);
  await payment(r,partyId,0);
  assert.equal((await visit()).stage,"paid");
  assert.deepEqual(ledger(guest),[-400,400]);
  assert.equal((await visit()).balance,balance);
  verifyTip(r,partyId,0);
});

test("A discount blocks a second paid intervention and survives forced closure with an undelivered refill",async t=>{
  const r=await dinner(t);
  const {guest,db,partyId,balance,ledger,shift,pos,attend,course,serve,visit,live,tick}=r;
  const manager=r.player("NewManager","manager");
  await manager.join();
  attend();
  await course({course:"drink",id:"berry"});
  serve();
  await course({course:"drink",id:"orange"});
  attend(pos);
  assert.equal((await receipts(r).adjust(600,10)).result.discountCents,60);
  db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
    VALUES(?,?,?,'service',-14,'We asked for help but nobody followed up.',?)`).run(randomUUID(),shift,partyId,Date.now());
  const dispute=(await manager.frame()).parties.find(p=>p.id===partyId).recovery;
  assert.ok(dispute.checkLocked);
  assert.ok(dispute.options.filter(o=>o.costCents).every(o=>!o.affordable));
  assert.equal((await manager.input("manager.recover",{partyId,choice:"dish"})).error.status,409);
  assert.equal((await manager.act("manager.recover",{partyId,choice:"apology"})).costCents,0);
  tick(3600001);
  live.expireVisits(Date.now(),shift);
  live.expireVisits(Date.now(),shift);
  assert.equal((await visit()).stage,"closed");
  assert.deepEqual(ledger(guest),[-600,-400,400,60]);
  assert.equal((await visit()).balance,balance-540);
});

async function companionDinner(t){
  const r=await dinner(t,{mains:["house"],drinks:["berry"],sides:["fries"]},2);
  const {lead,db,house,reg,shift,partyId,course,serve,attend,pos,coworker}=r;
  attend();
  await course({course:"drink",id:"berry"});
  serve();
  await course({skip:true});
  await course({course:"main",id:"house"});
  db.prepare("UPDATE protein_lots SET drawer_qty=MIN(portions,4) WHERE restaurant_id=?").run(house);
  const applianceId=(await lead.frame()).layout.objects.find(o=>o.definitionId==="range").id;
  const fries=makeSide(db,reg,shift,"npc:cook",{action:"start",sideId:"fries",count:2,applianceId,position:1},Date.now()-180000);
  makeSide(db,reg,shift,"npc:cook",{action:"finish",id:fries.id},Date.now());
  for(const job of ["server-seat-order","cook-knife-prep","cook-heat-control","chef-plate-inspection"]){
    coworker(partyId,job);
    coworker(partyId,job);
  }
  attend(pos);
  coworker(partyId,"server-delivery-seat-match");
  assert.equal((await receipts(r).bill()).totalCents,3246);
  return r;
}

test("A player dining with an NPC companion receives only their own discount on the fixed meal quote",async t=>{
  const r=await companionDinner(t);
  const {shift,partyId,guest,visit,course,ledger,attend,coworker,balance}=r;
  const {bill,print,adjust}=receipts(r);
  coworker(partyId,"server-delivery-seat-match");
  assert.equal((await visit()).stage,"eating");
  assert.deepEqual((await bill()).seatCents,[3246,2646]);
  assert.equal((await adjust(5892,10)).result.discountCents,589);
  assert.deepEqual((await bill()).seatCents,[2922,2381]);
  assert.equal((await visit()).creditCents,324);
  assert.equal((await visit()).total,2922);
  assert.equal((await print(5303)).totalCents,5303);
  attend();
  await course({course:"check"});
  coworker(partyId,"server-two-bite-check");
  coworker(partyId,"server-dessert-check-read");
  await payment(r,partyId,5303,[2922,2381]);
  assert.deepEqual(ledger(),[-600,-2646,324]);
  assert.equal((await visit()).balance,balance-2922);
  verifyTip(r,partyId,5303);
  r.live.closeShift(shift);
  const restored=reopenReceipt(t,r);
  assert.equal(ownerStatement(restored.db,r,5303).covers,2);
  assert.equal(restored.receipt(guest).total,2922);
  assert.equal(restored.receipt(guest).balance,balance-2922);
});

test("A lost companion plate with no remake stock earns neither a cover nor a sale",async t=>{
  const r=await companionDinner(t);
  const {shift,partyId,guest,visit,course,ledger,attend,coworker,balance,live,db,house,lead}=r;
  const {bill,print,adjust}=receipts(r);
  const tray=(await lead.frame()).tasks.find(j=>j.partyId===partyId && j.activityId==="server-delivery-seat-match");
  assert.ok(tray);
  lead.place(tray.stop.objectId);
  r.tick(1000);
  const {challenge}=await lead.act("task.claim",{taskId:tray.id,visual:true});
  await lead.act("task.action",{taskId:tray.id,phase:0,inputs:visualAnswer(challenge)});
  db.prepare("DELETE FROM protein_lots WHERE restaurant_id=? AND protein='patty'").run(house);
  const impact={};
  live.onImpact(shift,lead.id,{wet:true,fall:true,force:1},impact);
  assert.equal(impact.unavailablePlates,1);
  assert.equal((await visit()).stage,"eating");
  attend(r.pos);
  assert.deepEqual((await bill()).seatCents,[3246,0]);
  assert.equal((await adjust(3246,10)).result.discountCents,325);
  assert.equal((await print(2921)).totalCents,2921);
  attend();
  await course({course:"check"});
  coworker(partyId,"server-two-bite-check");
  coworker(partyId,"server-dessert-check-read");
  await payment(r,partyId,2921);
  assert.deepEqual(ledger(),[-600,-2646,325]);
  verifyTip(r,partyId,2921);
  live.closeShift(shift);
  const restored=reopenReceipt(t,r);
  assert.equal(ownerStatement(restored.db,r,2921).covers,1);
  assert.equal(restored.receipt(guest).balance,balance-2921);
});

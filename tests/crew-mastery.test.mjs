import { visualAnswer, pourTime } from "./visual-inputs.mjs";
import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {randomUUID} from "node:crypto";
import WebSocket from "ws";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {signup} from "../dist/server/auth.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {attachRealtime} from "../dist/server/realtime.js";
import {train,training} from "../dist/server/training.js";
import {actionNode,abilities,earn,skillWeb,specialize,uses,salesBonuses} from "../dist/server/mastery.js";
import {startOver} from "../dist/server/career.js";
import {worldDate} from "../dist/server/calendar.js";
import {orderTotals} from "../dist/server/guest-experience.js";
import {setMenu} from "../dist/server/menu.js";
import {DEFAULT_RATES} from "../dist/server/payroll.js";

const reg=loadContent(),regionId="us-mid-atlantic";
function starter(role){
  const skills=reg.roleById.get(role).skills;
  return {starter:true,points:1,skills:[skills[4].id],strengths:Object.keys(reg.roleById.get(role).attributeWeights)};
}
function member(db,n){
  const username="friend"+n;
  return signup(db,reg,{username,displayName:username,email:username+"@example.invalid",password:"Restaurant2026!"});
}
function exchange(socket,body,type){
  return new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>reject(new Error("No "+type)),4000);
    function receive(raw){
      const msg=JSON.parse(raw.toString());
      if(![type,"error"].includes(msg.type))return;
      socket.off("message",receive);
      clearTimeout(timer);
      if(msg.type==="error")reject(new Error(JSON.stringify(msg)));else resolve(msg);
    }
    socket.on("message",receive);
    socket.send(JSON.stringify(body));
  });
}
test("five friends choose builds before purchase, cover different seats together and earn five independent payouts",async t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,0,7,18)});
  const db=createDatabase(":memory:",reg),live=new ServiceAfterPrep(db,reg,10,5,false,true);
  const server=createHttpServer(db,reg,live),rt=attachRealtime(server,db,live);
  const sockets=[];
  t.after(async()=>{for(const s of sockets)s.close();await rt.close();server.close();live.stop();db.close()});
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const base="127.0.0.1:"+server.address().port;
  const group=Array.from({length:5},(_,i)=>member(db,i));
  const api=async(i,url,body,method=body?"POST":"GET",expected=null)=>{
    const res=await fetch("http://"+base+"/v1/"+url,{method,headers:{Authorization:"Bearer "+group[i].sessionToken,
      "content-type":"application/json"},body:JSON.stringify(body)});
    const value=await res.json();
    assert(expected?res.status===expected:res.ok,url+" "+res.status+" "+JSON.stringify(value.error));
    return value;
  };
  const roles=["cook","manager","server","host-busser","chef"];
  const originals=["manager","server","chef","dishwasher","cook"];
  const init=await Promise.all(group.map(async(_,i)=>{
    const payload=await api(i,"bootstrap");
    assert.equal(payload.character.cashCents,500_000);
    await api(i,"character/set-region",{regionId});
    const build=await api(i,"character/train",starter(originals[i]));
    // The founder bikes to save the down payment. The rest buy a city car.
    const car=i===0 ? null : payload.character.firstCars[0];
    const price=car?.priceCents??0;
    const driver=await api(i,"character/starting-car",car?{sku:car.sku}:{bike:true});
    assert.equal(driver.cashCents,reg.startingCashCents-price);
    if(car)assert.equal(driver.cashCents,460_000);
    return {...build,price};
  }));
  assert.equal(new Set(init.map(r=>r.classLabel)).size,5);
  const ownerId=group[0].account.characterId;
  const enter={action:"enter",ownerId};
  const offered={action:"gather",open:true};
  const join={action:"join",leaderId:ownerId};
  const room="housing/visits";
  await api(0,"crew",offered,"POST",409);
  const hostTrip=walkToFamily(db,group[0]);
  const hostResidence=await api(0,"housing");
  assert.ok(!("invite" in await api(0,"crew",offered)));
  await api(1,"crew",{action:"join",invite:"XXXXX"},"POST",409);
  await api(1,"crew",join,"POST",409);
  for(let i=1;i<5;i++){
    const {code}=await api(i,room);
    await api(0,room,{action:"grant",access:"invite",code});
    await api(i,room,enter,"POST",409);
    const trip=walkToFamily(db,group[i],group[0]);
    const {meeting}=await api(i,"crew");
    assert.equal(meeting.people.find(p=>p.open).id,ownerId);
    if(i===1){
      await api(0,"crew",{action:"gather",open:false});
      await api(i,"crew",join,"POST",409);
      await api(0,"crew",offered);
    }
    assert.ok((await api(i,"crew",join)).joined);
    await api(i,"crew",offered,"POST",403);
    await api(i,"city",{...trip,action:"leave"});
  }
  await api(0,"city",{...hostTrip,action:"leave"});
  assert.equal((await api(0,"crew")).meeting,undefined);
  const before=await api(0,"bootstrap");
  const inn=before.plots.find(p=>p.area==="Rural"&&p.structure==="Furnished");
  const site=await visitListing(db,regionId,api.bind(null,0));
  const {id:house}=await api(0,"restaurants",{name:"Five Friends",regionId,site,plotId:inn.id,finance:true,ownerOptIn:true});
  const take=(i,roleId,code)=>api(i,"crew",{action:"ready",house,roleId},"POST",code);
  for(let i=0;i<5;i++)await take(i,roles[i]);
  await take(2,"chef",409);
  const board=await api(3,"crew");
  assert.equal(board.people.filter(p=>p.ready).length,5);
  assert.equal(board.people.filter(p=>p.leader).length,1);
  assert.equal(board.people.find(p=>p.name==="friend2").role,"server");
  await api(1,"restaurants/"+house+"/schedule",{week:0,exceptions:{},today:worldDate().ordinal},"PUT",403);
  const path="restaurants/"+house+"/shifts";
  const shift=await api(0,path,{hours:2});
  const wallets=[];
  for(let i=0;i<5;i++){
    const player=(await api(i,"bootstrap")).character;
    assert.equal(player.training.classLabel,init[i].classLabel);
    wallets.push(player.cashCents);
    assert.equal(player.cashCents,reg.startingCashCents-init[i].price-(i===0?Math.ceil(inn.priceCents/5):0));
    if(i===2)await api(i,"shifts/"+shift.id+"/join",{kind:"employee",roleId:"chef"},"POST",409);
    const joined=await api(i,"shifts/"+shift.id+"/join",{kind:"employee",roleId:roles[i]});
    assert.equal(joined.roleId,roles[i]);
    const socket=new WebSocket("ws://"+base+"/v1/realtime");
    sockets.push(socket);
    await once(socket,"open");
    await exchange(socket,{type:"auth",token:group[i].sessionToken},"ready");
    await exchange(socket,{type:"subscribe",shiftId:shift.id},"snapshot");
  }
  // Seed specific tickets so every role can be exercised without waiting
  // for the whole kitchen chain or relying on idle rotation work.
  for(const activity of ["manager-operations-board","cook-mise-plan","server-contextual-greeting","chef-plate-inspection","dishwasher-rack-geometry"])
    live.createTask(shift.id,activity,null,null,{},999);
  const snap=live.snapshot(shift.id);
  assert.equal(snap.presences.length,5);
  assert.equal(snap.dutySlots.filter(d=>d.staffing==="npc").length,4);
  assert.equal((await api(0,"crew")).people.filter(p=>p.working).length,5);
  const command=(i,type,payload)=>exchange(sockets[i],{type:"command",command:{id:randomUUID(),type,shiftId:shift.id,payload}},"command.ack");
  for(let i=0;i<5;i++){
    const duty=roles[i];
    const {id:taskId,phaseCount}=snap.tasks.find(t=>t.ownerRoleId===duty);
    await command(i,"task.claim",{taskId});
    for(let phase=0;phase<phaseCount;phase++){
      const task=live.snapshot(shift.id).tasks.find(t=>t.id===taskId);
      const ack=await command(i,"task.action",{taskId,phase,action:task.phase.actions[0]});
      if(phase===phaseCount-1)assert.equal(ack.result.growth.node,actionNode.get(task.activityId));
    }
    const person=(await api(i,"bootstrap")).character;
    assert(person.xp>0);
    assert.equal(person.cashCents,wallets[i]);
    assert(person.roleProgress.find(r=>r.roleId===duty).xp>0);
  }
  live.simulateNpc(shift.id);
  assert(db.prepare("SELECT COUNT(*) n FROM service_tasks WHERE service_shift_id=? AND owner_role_id='dishwasher' AND state='completed'").get(shift.id).n>0);
  t.mock.timers.tick(3_600_000);
  for(let i=0;i<5;i++){
    await api(i,"shifts/"+shift.id+"/leave",{});
    assert.equal(live.snapshot(shift.id).dutySlots.filter(d=>d.staffing==="npc").length,5+i);
    const pay=DEFAULT_RATES[roles[i]],home=i===0?Math.round(pay*hostResidence.home.incomePercent/100):0;
    assert.equal((await api(i,"bootstrap")).character.cashCents,wallets[i]+pay-home);
  }
});

function room(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,0,7,18)});
  const db=createDatabase(":memory:",reg),live=new ServiceAfterPrep(db,reg,10,5);
  t.after(()=>{live.stop();db.close()});
  const player=member(db,10).account,id=player.characterId;
  const house=foundRestaurant(db,reg,player,{name:"Practice",regionId,finance:true}).id;
  const shift=live.openShift(house,player).id;
  const command=(type,payload,key=randomUUID())=>live.handleCommand(player,{id:key,type,shiftId:shift,payload});
  const complete=task=>{
    command("task.claim",{taskId:task.id,visual:true});
    const count=live.snapshot(shift).tasks.find(ticket=>ticket.id===task.id).phaseCount;
    for(let phase=0;phase<count;phase++){
      const current=live.snapshot(shift).tasks.find(ticket=>ticket.id===task.id);
      const c=current.challenge;
      const payload={taskId:task.id,phase,action:current.phase.actions[0]};
      if(c.kind==="pour")t.mock.timers.tick(pourTime(c));
      if(c.kind==="sear")t.mock.timers.tick(Math.ceil(c.target*command("kitchen.start",payload).panScale));
      const result=c.kind==="sear"?command("kitchen.turn",payload):command("task.action",{...payload,
        inputs:visualAnswer(c)});
      assert.equal(result.success,true);
    }
  };
  const active=party=>live.snapshot(shift).tasks.find(t=>t.partyId===party && !t.incidentId);
  const drinks=()=>{
    // This drill stops at the drink handoff. Turn those tables over to
    // make room for the next round instead of seating 18 parties at once.
    db.prepare(`UPDATE parties SET departed_at=?,state='departed' WHERE service_shift_id=? AND departed_at IS NULL
      AND service_phase='server-seat-order' AND id NOT IN (SELECT party_id FROM drink_orders)`).run(Date.now(),shift);
    const party=live.createParty(shift,"npc",null,3);
    assert.ok(party);
    // This drill exercises a single course. A random high-touch diner can
    // issue a hidden reorder before payment, which requires a separate visit.
    db.prepare("UPDATE parties SET traits_json=? WHERE id=?").run(JSON.stringify(["quiet"]),party);
    db.prepare("UPDATE party_orders SET menu_id='house' WHERE party_id=?").run(party);
    complete(active(party));complete(active(party));
    return active(party);
  };
  live.join(player,shift,{kind:"employee",roleId:"server"});
  return {db,live,id,house,shift,command,complete,active,drinks};
}

test("greetings and drinks earn Server ranks, Forgiveness waits for food, Floater pays once at departure",t=>{
  const {db,live,id,shift,command,complete,active,drinks}=room(t);
  train(db,reg,id,starter("server"));
  const web=()=>skillWeb(db,reg,id);
  const node="server/timing";
  const spend=perk=>specialize(db,reg,id,{node,perk,level:0});
  const activate=(task,perk,key)=>command("task.perk",{taskId:task.id,perk},key);
  const stat=()=>web().find(n=>n.key===node);
  for(let i=0;i<2;i++)complete(drinks());
  assert.equal(stat().xp,80);
  assert.throws(()=>spend("floater"),/points/);
  complete(drinks());
  assert.equal(stat().xp,120);
  assert.equal(stat().points,1);
  assert.ok(stat().perks.find(p=>p.id==="floater").available);
  assert.ok(!stat().perks.find(p=>p.id==="floater~2").available);
  assert.throws(()=>spend("signature"),/linked/);
  spend("drink-forgiveness");
  assert.throws(()=>spend("drink-forgiveness~2"),/points/);
  const first=drinks(),party=first.partyId;
  const read=()=>live.snapshot(shift).parties.find(p=>p.id===party);
  const satisfaction=read().satisfaction;
  const receipt=activate(first,"drink-forgiveness","delayed");
  assert.deepEqual(activate(first,"drink-forgiveness","delayed"),receipt);
  assert.equal(read().satisfaction,satisfaction);
  assert.equal(read().drinksServed,false);
  assert.equal(active(party).activityId,"server-seat-order");
  assert.equal(stat().xp,140,"the greeting paid, the deferred drink did not");
  assert.throws(()=>activate(drinks(),"drink-forgiveness"),/No uses/);
  for(let i=0;i<5;i++)complete(active(party));
  assert.equal(read().drinksServed,true);
  for(let i=0;i<5;i++)complete(drinks());
  spend("floater");
  const order=drinks();
  activate(order,"floater");
  complete(order);
  assert.equal(salesBonuses(db,shift).sales,0);
  for(let i=0;i<12 && active(order.partyId);i++)complete(active(order.partyId));
  assert.equal(salesBonuses(db,shift).sales,1200);
  assert.equal(uses(db,id,shift).floater,0);
  assert.equal(uses(db,id,"another").floater,1);
  for(let i=0;i<4;i++)complete(drinks());
  spend("floater~2");
  assert.equal(uses(db,id,shift).floater,1);
});

test("a deferred cocktail on the food tray is billed exactly once at the seated price",t=>{
  const {db,id,house,shift,command,complete,active,drinks}=room(t);
  train(db,reg,id,starter("server"));
  for(let i=0;i<5;i++)earn(db,id,"server-beverage-discovery",true);
  specialize(db,reg,id,{node:"server/timing",perk:"drink-forgiveness",level:0});
  const menu=setMenu(db,house,id,{mains:["house"],drinks:["sunset"],bulk:false,pricing:"premium"});
  const cents=menu.drinkChoices.find(d=>d.id==="sunset").cents;
  const ticket=drinks(), party=ticket.partyId;
  assert.equal(ticket.phaseCount,3);
  command("task.perk",{taskId:ticket.id,perk:"drink-forgiveness"});
  setMenu(db,house,id,{mains:["house"],drinks:["soda"],bulk:false,pricing:"value"});
  const order=db.prepare("SELECT drink_id,price_delta FROM party_orders WHERE party_id=?").get(party);
  assert.equal(order.drink_id,"sunset");
  assert.equal(order.price_delta,300);
  for(let i=0;i<4;i++)complete(active(party));
  assert.equal(active(party).activityId,"server-delivery-seat-match");
  assert.deepEqual(orderTotals(db,shift),{sales:0,supplies:0});
  complete(active(party));
  assert.deepEqual(orderTotals(db,shift),{sales:0,supplies:Math.round(.8*cents)});
  for(let i=0;i<12 && active(party);i++)complete(active(party));
  assert.ok(!active(party));
  assert.deepEqual(orderTotals(db,shift),{sales:cents,supplies:Math.round(.8*cents)});
});

test("all actions have a primary, 12 actives, 196 passives and 70 talents across 28 groups, no starter rerolls or point leakage",t=>{
  const {db,id}=room(t);
  assert.deepEqual([...actionNode.keys()].sort(),reg.content.activities.map(a=>a.id).sort());
  const nodes=skillWeb(db,reg,id);
  assert.equal(nodes.length,28);
  assert(nodes.every(n=>n.ids.length>0));
  const all=nodes.flatMap(n=>n.perks);
  assert.equal(all.filter(p=>p.tier==="passive").length,196);
  assert.equal(all.filter(p=>p.active).length,12);
  assert.equal(all.filter(p=>p.id.startsWith("web-")).length,70);
  assert.equal(new Set(all.map(p=>p.id)).size,694);
  assert.ok(all.every(p=>p.maxRank===1));
  assert.equal(Object.values(abilities).flat().length,12);
  const choice=starter("server");
  assert.throws(()=>train(db,reg,id,{...choice,strengths:["intellect","intellect"]}),/five stat points/);
  assert.equal(training(db,reg,id).starter,true);
  train(db,reg,id,choice);
  assert.throws(()=>train(db,reg,id,choice),/earned skill points/);
  assert.equal(training(db,reg,id).classLabel,"Server · Drinks");
  const cook=()=>training(db,reg,id).roles.find(r=>r.id==="cook");
  const before=cook();
  assert.equal(before.score,0);
  assert.equal(before.cover,18);
  assert.ok(!("mastery" in before));
  for(let i=0;i<35;i++)earn(db,id,"cook-heat-control",true);
  const pick=(node,perk,level)=>specialize(db,reg,id,{node,perk,level});
  assert.throws(()=>pick("cook/stations","steady-heat",0),/connected/);
  pick("cook/stations","cook-stations-1",0);
  for(const skill of ["steady-heat","hot-pass"]){
    for(const suffix of ["","~2","~3"])pick("cook/stations",skill+suffix,0);
    assert.throws(()=>pick("cook/stations",skill,3),/changed/);
  }
  assert.throws(()=>pick("server/timing","floater",0),/points/);
  assert.deepEqual(cook(),{...before,spent:7,branch:"Station Timing",treeBonus:{...before.treeBonus,"cook/stations":1}});
  assert.equal(training(db,reg,id).classLabel,"Cook · Station Timing");
  assert.throws(()=>startOver(db,reg,id,{confirm:"START OVER",generation:1}),/shift/);
});

test("100 XP across a role awards one point anywhere, retaining the remainder without duplicating points", t=>{
  const {db,id}=room(t);
  train(db,reg,id,starter("manager"));
  const node=key=>skillWeb(db,reg,id).find(n=>n.key===key);
  const drinks="server/timing", other="server/sales";
  const spend=(key,perk)=>specialize(db,reg,id,{node:key,perk,level:0});
  for(let i=0;i<9;i++)earn(db,id,"server-seat-order",false);
  assert.equal(node(drinks).points,0);
  assert.throws(()=>spend(drinks,"server-timing-1"),/points/);
  const award=earn(db,id,"server-beverage-discovery",true);
  assert.deepEqual(award,{node:drinks,role:"server",amount:20,xp:110,rank:1,points:1,rankUp:true});
  assert.equal(node(other).xp,110);
  assert.equal(node(other).points,1);
  assert.throws(()=>spend(drinks,"steady-heat"),/linked/);
  spend("cook/stations","cook-stations-1");
  assert.equal(node(drinks).xp,110);
  assert.equal(node(drinks).points,0);
  assert.equal(node("cook/stations").perks.find(p=>p.id==="steady-heat").available,true);
  const roles=training(db,reg,id).roles;
  assert.equal(roles.find(r=>r.id==="server").spent,0);
  assert.equal(roles.find(r=>r.id==="cook").spent,1);
  assert.throws(()=>spend(other,node(other).perks[0].id),/points/);
  assert.throws(()=>spend(drinks,"drink-forgiveness"),/connected/);
});

test("all five other duties have two working limited-use examples driven by the same paths",t=>{
  const {db,live,id,shift,house,command,active,complete}=room(t);
  train(db,reg,id,starter("server"));
  const play=(ticket,perk)=>{
    const node=actionNode.get(ticket.activityId);
    const root=skillWeb(db,reg,id).find(n=>n.key===node).perks[0];
    if(!root.level){
      for(let i=0;i<5;i++)earn(db,id,ticket.activityId,true);
      specialize(db,reg,id,{node,perk:root.id,level:0});
    }
    for(let i=0;i<5;i++)earn(db,id,ticket.activityId,true);
    specialize(db,reg,id,{node,perk,level:0});
    const first=command("task.perk",{taskId:ticket.id,perk});
    assert.equal(first.uses[perk],0);
    assert.throws(()=>command("task.perk",{taskId:ticket.id,perk}),/untouched/);
    complete(ticket);
  };
  const party=()=>live.createParty(shift,"npc",null,2);
  const value=(p,key)=>db.prepare("SELECT * FROM parties WHERE id=?").get(p)[key];
  const newTask=activityId=>({id:live.createTask(shift,activityId,null,null,{}),activityId});
  const first=party(),second=party();
  // Exercise the main course perk chain. Random high-touch reorders can
  // insert a hidden call here and have their own perception tests.
  db.prepare(`UPDATE parties SET traits_json='["patient"]' WHERE id IN (?,?)`).run(first,second);
  db.prepare("UPDATE party_orders SET menu_id='house' WHERE party_id IN (?,?)").run(first,second);
  const start=value(first,"satisfaction");
  play(active(first),"warm-welcome");
  assert(value(first,"satisfaction")>start);
  play(active(second),"honest-wait");
  assert.equal(value(second,"patience"),125);
  for(const p of [first,second]){
    for(let i=0;i<4;i++)complete(active(p));
    assert.equal(active(p).activityId,"cook-heat-control");
  }
  play(active(first),"hot-pass");
  assert.equal(active(first).dueAt-active(first).createdAt,75_000+20_000);
  play(active(second),"steady-heat");
  play(active(first),"signature");
  play(active(second),"final-touch");
  for(let i=0;i<6&&active(first);i++)complete(active(first));
  assert.equal(salesBonuses(db,shift).sales,600);
  db.prepare("UPDATE restaurants SET sanitation=80 WHERE id=?").run(house);
  play(newTask("dishwasher-rack-geometry"),"deep-rinse");
  assert.equal(db.prepare("SELECT sanitation FROM restaurants WHERE id=?").get(house).sanitation,85);
  play(newTask("dishwasher-cycle-cadence"),"water-saver");
  const open=newTask("cook-mise-plan"),deadline=()=>db.prepare("SELECT due_at FROM service_tasks WHERE id=?").get(open.id).due_at;
  const due=deadline();
  play(newTask("manager-seating-throttle"),"rally");
  assert.equal(deadline(),due+15000);
  db.prepare("UPDATE parties SET satisfaction=60 WHERE id=?").run(second);
  play(newTask("manager-labor-breaks"),"room-read");
  assert.equal(value(second,"satisfaction"),63);
  assert.equal(salesBonuses(db,shift).savings,2000);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM perk_uses WHERE settled=1").get().n,10);
});
import {visitListing,walkToFamily} from "./property-walk.mjs";

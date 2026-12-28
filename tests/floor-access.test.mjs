import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {setMenu} from "../dist/server/menu.js";
import {recipeItem} from "../dist/server/menu-board.js";
import {near,workStop,markWorkPoints,burnersInReach} from "../dist/server/floor-work.js";
import {canUsePos,TABLET_SKU} from "../dist/server/pos.js";
import {posHistory} from "../dist/server/pos-history.js";
import {servicePass,servedMeals} from "../dist/server/service-pass.js";
import {callDetails} from "../dist/server/reorders.js";
import {tipRecipient} from "../dist/server/server-tips.js";
import {dirtyHands,hands,WASH_MS} from "../dist/server/hygiene.js";
import {walk,INPUT_HZ} from "../dist/server/movement.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {makeSide} from "../dist/server/side-batches.js";
import {PREBUS} from "../dist/server/host-service.js";
import {visualAnswer,pourTime} from "./visual-inputs.mjs";

const reg=loadContent(),delivery="server-delivery-seat-match";
const worker=({x,y})=>({position_x:x,position_y:y});
const distance=(a,b)=>Math.hypot(a.x-b.x,a.y-b.y);

test("a terminal has exactly one working face and a partition blocks even an adjacent employee",()=>{
  const cells=Array.from({length:64},(_,i)=>({x:i%8,y:Math.floor(i/8),walkable:1,roomTag:"dining"}));
  for(const [rotation,dx,dy,edge] of [[0,0,1,"north"],[90,-1,0,"east"],[180,0,-1,"south"],[270,1,0,"west"]]){
    const terminal={id:"pos",definitionId:"pos-terminal",x:3,y:3,rotation};
    const room={width:8,height:8,cells,objects:[terminal],pos:{tablets:false,terminalIds:["pos"]}};
    const layout={...room,walls:[]};
    const front={x:3.5+dx,y:3.5+dy};
    assert.ok(canUsePos(layout,reg,worker(front),"pos"));
    assert.deepEqual(layout.interactionPoints.pos,[front]);
    assert.equal(canUsePos(layout,reg,worker({x:3.5-dx,y:3.5-dy}),"pos"),false);
    const blocked={...room,walls:[{x:3+dx,y:3+dy,edge,openingType:"solid"}]};
    assert.equal(canUsePos(blocked,reg,worker(front),"pos"),false);
    assert.deepEqual(blocked.interactionPoints.pos,[]);
  }
});

test("rotated controls and open table ends determine work positions, including slid tables",()=>{
  const cells=Array.from({length:144},(_,i)=>({x:i%12,y:Math.floor(i/12),walkable:1,roomTag:"dining"}));
  for(const [rotation,dx,dy] of [[0,0,1],[90,-1,0],[180,0,-1],[270,1,0]]){
    const grill={id:"g",definitionId:"range",x:4,y:4,rotation,state:"operational",wear:0};
    const layout={width:12,height:12,cells,walls:[],objects:[grill]};
    markWorkPoints(layout,reg);
    const stop=workStop(layout,reg,"sear",{},0);
    const front=layout.interactionPoints.g[0];
    const behind={x:2*stop.x-front.x,y:2*stop.y-front.y};
    assert.ok((front.x-stop.x)*dx+(front.y-stop.y)*dy>0);
    assert.ok(distance(behind,stop)<stop.reach);
    assert.deepEqual([...burnersInReach(reg,worker(behind),layout)],[]);
    assert.deepEqual([...burnersInReach(reg,worker(front),layout)],["g"]);
    assert.equal(near(worker({x:front.x+dx*(layout.interactionRadius+.01),y:front.y+dy*(layout.interactionRadius+.01)}),stop,layout),false);
    const table={id:"t",definitionId:"table-four",x:1,y:1,rotation};
    const room={width:12,height:12,cells,walls:[],objects:[table],tableSlides:[{id:"t",x:5,y:5}]};
    markWorkPoints(room,reg);
    const seat=workStop(room,reg,"order",{},0,"t");
    assert.ok(room.interactionPoints.t.length>=2);
    for(const point of room.interactionPoints.t){
      assert.ok(Math.abs((point.x-seat.x)*dx+(point.y-seat.y)*dy)>1,"seated sides are excluded");
      assert.ok(near(worker(point),seat,room));
    }
  }
});

// Walk the current collision map, including the other employees, using the
// same cardinal 60 Hz inputs a client can send. No DB position writes.
function route(layout,start,stop){
  const map={...layout.collision,people:layout.crewPositions};
  const frames=Math.ceil(INPUT_HZ/map.speed),axis=INPUT_HZ/(frames*map.speed);
  const todo=[{pos:start,runs:[]}],seen=new Set();
  const key=p=>Math.round(p.y*10)*10000+Math.round(p.x*10);
  for(const {pos,runs} of todo){
    if(near(worker(pos),stop,layout))return runs;
    seen.add(key(pos));
    for(const [dx,dy] of [[1,0],[0,1],[-1,0],[0,-1]]){
      const target={x:pos.x+dx,y:pos.y+dy};
      if(seen.has(key(target)))continue;
      const run=[axis*dx,axis*dy,frames];
      const next=walk(map,pos.x,pos.y,...run);
      if(distance(target,next)>1e-5)continue;
      seen.add(key(next));
      todo.push({pos:next,runs:[...runs,run]});
    }
  }
  return null;
}

function shift(t,roleId="server"){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,21)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"NewHire",displayName:"New Hire",email:"hire@example.invalid",password:randomUUID()});
  const region="us-mid-atlantic";
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 AND region_id=? ORDER BY id LIMIT 1").get(region).id;
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),account.characterId,house,region,roleId,Date.now());
  const id=live.openShift(house,account).id;
  live.join(account,id,{kind:"employee",roleId});
  const send=(type,payload={})=>live.handleCommand(account,{id:randomUUID(),shiftId:id,type,payload});
  const view=()=>live.view(live.snapshot(id),account.characterId);
  const pos=()=>db.prepare("SELECT position_x x,position_y y FROM shift_presences WHERE service_shift_id=? AND character_id=?").get(id,account.characterId);
  const wait=ms=>{t.mock.timers.tick(ms);live.heartbeat(account,id)};
  const tick=ms=>{wait(ms);live.tick()};
  let seq=0;
  const go=stop=>{
    let layout=view().layout;
    assert.ok(stop?.reach,"a work ticket should have an actual location");
    // Crew can be crossing the doorway as prep ends. Let them walk out
    // of the way before declaring the route permanently inaccessible.
    let path=route(layout,pos(),stop);
    for(let i=0;!path && i<3;i++){
      wait(1000);
      layout=view().layout;
      path=route(layout,pos(),stop);
    }
    assert.ok(path,"No clear approach to "+JSON.stringify(stop)+" from "+JSON.stringify(pos())+
      " with "+JSON.stringify({points:layout.interactionPoints[stop.objectId],crew:layout.crewPositions.map(p=>[p.x,p.y])}));
    for(const run of path){
      seq+=run[2];
      wait(Math.ceil(run[2]*1000/INPUT_HZ)+1);
      const result=send("move",{seq,runs:[run]});
      assert.equal(result.moveSeq,seq);
      assert.equal(result.impact,undefined);
    }
    assert.ok(near(worker(pos()),stop,layout),"server-side traversal reached "+stop.label);
  };
  const job=(activity,party)=>view().tasks.find(r=>r.activityId===activity && (!party || r.partyId===party));
  const play=(activity,party)=>{
    const ticket=job(activity,party);
    assert.ok(ticket,"expected "+activity);
    const taskId=ticket.id;
    go(ticket.stop);
    send("task.claim",{taskId,visual:true});
    let result;
    for(let phase=ticket.phaseIndex;phase<ticket.phaseCount;phase++){
      const {challenge}=live.snapshot(id).tasks.find(r=>r.id===taskId);
      if(challenge.kind==="pour")wait(pourTime(challenge));
      if(challenge.seating){
        const {guests,choices}=challenge.seating;
        const act=(escort,options={})=>send("task.action",{taskId,phase,escort,...options});
        assert.ok(act("lead",{tableCode:choices[0].code}).leading);
        go(job(activity,party).stop);
        const {escort}=act("seat");
        for(let seat=0;seat<guests;seat++){
          wait(escort.sittingAt[seat]+200-Date.now());
          result=act("menu",{inputs:[seat,40,-35,true]});
          if(seat<guests-1)assert.ok(result.menuPlaced);
        }
      }else result=send("task.action",{taskId,phase,inputs:visualAnswer(challenge)});
      assert.ok(result.success,activity);
      if(result.waitingForDrinks)break;
    }
    return result;
  };
  return {id,db,house,account,view,go,send,job,tick,play,pos,wait,live};
}

test("Keep commits only the accepted mixed drink with one tray, the same clock and no partial charges",t=>{
  const {id,db,house,account,view,go,send,wait}=shift(t,"chef");
  setMenu(db,house,account.characterId,{mains:["house"],sides:["fries"],drinks:["lime"],bulk:false,starters:[],desserts:[]});
  db.prepare("UPDATE service_shifts SET service_mode='open' WHERE id=?").run(id);
  go(workStop(view().layout,reg,"pour",{},0));
  const {taskId}=send("floor.pour",{drink:view().pourMenu[0].id});
  const line=()=>view().tasks.find(r=>r.id===taskId);
  const state=()=>db.prepare("SELECT state,created_at,due_at,action_count,score_total FROM service_tasks WHERE id=?").get(taskId);
  const money=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house);
  const trays=()=>view().tasks.filter(row=>row.context.pourId===taskId);
  const pours=line().steps.map(({challenge,actions})=>({
    action:actions[0],inputs:visualAnswer(challenge),elapsedMs:pourTime(challenge)
  }));
  assert.ok(pours.length>1);
  const keep=(parts=pours)=>send("task.action",{taskId,phase:0,pours:parts});
  const before=state(),funds=money();
  assert.throws(()=>keep(),/elapsed time/);
  // Rinsing and restarting the glass issues no task action. Customers and the
  // ticket still wait, and even a bad final packet cannot charge earlier steps.
  wait(5500+pours.reduce((n,p)=>n+p.elapsedMs,0));
  assert.throws(()=>keep(pours.slice(1)),{status:400});
  const malformed=structuredClone(pours);
  malformed.at(-1).inputs[0]=99;
  assert.throws(()=>keep(malformed),{status:400});
  assert.deepEqual(state(),before);
  assert.deepEqual(money(),funds);
  assert.equal(trays().length,0);
  const receipt=keep();
  assert.ok(receipt.completed && receipt.pourScore>0);
  assert.equal(state().action_count,pours.length);
  assert.equal(state().due_at,before.due_at);
  assert.equal(trays().length,1);
  assert.throws(()=>keep(),{status:409});
  assert.equal(trays().length,1);
});

test("a hot tea pour preserves add-ins through Keep and cannot replace a cold tea at the next table",t=>{
  const {id,db,house,account,view,go,send,wait,live,play}=shift(t,"chef");
  const board={variations:{soda:"black-tea"},prices:{}};
  setMenu(db,house,account.characterId,{mains:["house"],sides:["fries"],drinks:["soda"],bulk:false,starters:[],desserts:[],...board});
  db.prepare("UPDATE service_shifts SET service_mode='open' WHERE id=?").run(id);
  const order=temperature=>{
    const party=live.createParty(id,"npc",null,1);
    play("host-busser-arrival-dialogue",party);
    const servingDetails={course:"drink",id:"black-tea",slot:"soda",temperature,modifiers:["honey"],side:"",sideSlot:"",sideModifiers:[]};
    const request={...servingDetails,temperatureLabel:temperature,modifierLabels:["Honey"],sideModifierLabels:[]};
    db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.playerChoice',json(?)) WHERE party_id=?`)
      .run(JSON.stringify(request),party);
    live.createTask(id,"server-beverage-discovery",party,null,{part:"refill",refillSeat:0,drinkId:"soda",board});
    return view().parties.find(p=>p.id===party).tableObjectId;
  };
  const hot=order("hot");
  const other=order("cold");
  const guest=()=>view().parties.find(p=>p.tableObjectId===hot);
  go(workStop(view().layout,reg,"pour",{},0));
  const canceled=send("floor.pour",{drink:"black-tea"}).taskId;
  assert.ok(send("task.release",{taskId:canceled}).released);
  assert.ok(!view().tasks.some(t=>t.id===canceled || t.context.pourId===canceled));
  const {taskId,openDrink}=send("floor.pour",{drink:"black-tea"});
  const pour=view().tasks.find(row=>row.id===taskId);
  assert.ok(openDrink && pour.context.freePour && !pour.partyId && !pour.context.dispenserId);
  assert.equal(pour.activityId,"server-beverage-discovery");
  assert.equal(pour.claimedByCharacterId,account.characterId);
  assert.equal(pour.challenge?.kind,"pour");
  const {challenge,actions}=pour.steps[0];
  assert.equal(challenge.brew?.method,"tea");
  assert.deepEqual(challenge.recipe.servingRequest.modifiers,["Honey"]);
  const part={action:actions[0],inputs:visualAnswer(challenge),elapsedMs:pourTime(challenge)};
  wait(part.elapsedMs);
  const keep=step=>send("task.action",{taskId,phase:0,pours:[step]});
  assert.throws(()=>keep({...part,elapsedMs:challenge.target}),/elapsed time/);
  assert.equal(view().tasks.filter(r=>r.context.pourId===taskId).length,0);
  assert.ok(keep(part).completed);
  const tray=view().tasks.find(r=>r.context.pourId===taskId);
  assert.equal(tray.context.servingDetails.temperature,"hot");
  assert.deepEqual(tray.context.servingDetails.modifiers,["honey"]);
  const load=send("task.claim",{taskId:tray.id,visual:true});
  send("task.action",{taskId:tray.id,phase:0,inputs:visualAnswer(load.challenge)});
  go(workStop(view().layout,reg,"",{},0,other));
  const result=send("table.serve",{taskId:tray.id,objectId:other});
  assert.ok(result.keptOnTray);
  go(workStop(view().layout,reg,"",{},0,hot));
  const offer=send("table.serve",{taskId:tray.id,objectId:hot});
  assert.equal(offer.partyId,guest().id);
  const finish=()=>send("task.action",{taskId:tray.id,phase:1,inputs:[1]});
  assert.ok(finish().completed);
  assert.throws(finish,{status:404});
  assert.deepEqual(guest().servedDrinks.map(d=>d.id),["black-tea"]);
});

function drinkRound(t,mixed=false){
  const {id,db,house,account,view,go,send,wait,live,play}=shift(t,mixed?"chef":"server");
  if(mixed)setMenu(db,house,account.characterId,{mains:["house"],sides:["fries"],drinks:["soda","lime"],
    bulk:false,starters:[],desserts:[],variations:{}});
  db.prepare("UPDATE service_shifts SET service_mode='open' WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,2),other=live.createParty(id,"npc",null,1);
  for(const p of [party,other])play("host-busser-arrival-dialogue",p);
  // The scripted soda order must replace the random recipe and any
  // drink-specific modifications generated when this party arrived.
  if(mixed)db.prepare("UPDATE party_orders SET drink_id='soda',guest_voice=json_remove(guest_voice,'$.npcChoice','$.npcDrinks','$.plan.opening') WHERE party_id=?").run(party);
  const order=live.createTask(id,"server-beverage-discovery",party,null,mixed?{drinkId:"soda"}:{part:"refill",refillSeat:1,drinkId:"soda"});
  const otherOrder=mixed?live.createTask(id,"server-beverage-discovery",other,null,{part:"refill",refillSeat:0,drinkId:"lime"}):undefined;
  const request=(taskId=order)=>db.prepare("SELECT state FROM service_tasks WHERE id=?").get(taskId).state;
  const xp=()=>db.prepare("SELECT xp FROM characters WHERE id=?").get(account.characterId).xp;
  const guests=p=>view().parties.find(row=>row.id===p);
  const menu=view().pourMenu;
  assert.ok(menu.length>1);
  const soda=menu.find(m=>m.id===recipeItem("soda",view().tasks.find(t=>t.id===order).context.board).id);
  assert.ok(soda,JSON.stringify(menu));
  const table=p=>workStop(view().layout,reg,"",{},0,guests(p).tableObjectId);
  const bar=workStop(view().layout,reg,"pour",{},0);
  if(mixed){
    const pass=workStop(view().layout,reg,"inspect",{},0);
    go(pass);
    send("floor.tray",{objectId:pass.objectId,operation:"take",size:"large"});
    go(bar);
  }
  const before=xp();
  const stage=drink=>{
    go(bar);
    const {taskId}=send("floor.pour",{drink});
    const line=()=>live.snapshot(id).tasks.find(r=>r.id===taskId);
    let receipt;
    while(line()){
      const {challenge,phaseIndex}=line();
      wait(pourTime(challenge));
      receipt=send("task.action",{taskId,phase:phaseIndex,inputs:visualAnswer(challenge)});
    }
    assert.ok(receipt.pourScore>0);
    assert.equal(xp(),before);
    const tray=view().tasks.find(r=>r.context.pourId===taskId);
    assert.ok(tray && !tray.partyId && tray.context.drinkOnly);
    assert.equal(tray.context.pourScore,receipt.pourScore);
    return tray;
  };
  const pour=drink=>{
    const tray=stage(drink);
    send("task.claim",{taskId:tray.id,visual:true});
    const load=live.snapshot(id).tasks.find(r=>r.id===tray.id);
    send("task.action",{taskId:tray.id,phase:0,inputs:visualAnswer(load.challenge)});
    assert.equal(request(),"open");
    assert.equal(xp(),before);
    return tray;
  };
  const offer=(t,p)=>send("table.serve",{taskId:t.id,objectId:guests(p).tableObjectId});
  return {id,order,otherOrder,db,house,live,view,go,send,wait,party,other,guests,table,bar,soda,menu,stage,pour,offer,before,xp,request};
}

test("a mixed drink tray loads once, credits each table separately and discards only glasses still aboard",t=>{
  const {id,order,otherOrder,live,view,go,send,party,other,guests,table,soda,menu,stage,offer,before,xp,request}=drinkRound(t,true);
  const lime=menu.find(m=>m.id==="lime");
  const first=stage(soda.id),second=stage(lime.id),extra=stage(soda.id),last=stage(lime.id);
  const all=[first,second,extra,last];
  assert.deepEqual(all.map(t=>t.context.drinkTray),[2,1,1,1]);
  assert.deepEqual(all.map(t=>request(t.id)),Array(4).fill("open"));
  const {challenge}=send("task.claim",{taskId:first.id,drinkLoads:[second.id,extra.id,last.id],visual:true});
  assert.equal(challenge.balance.weights.length,5);
  assert.deepEqual(challenge.parts.map(p=>p.label),[soda.label,soda.label,lime.label,soda.label,lime.label]);
  assert.deepEqual(challenge.parts.map(p=>p.drinkArt.id),[soda.id,soda.id,lime.id,soda.id,lime.id]);
  const rounds=()=>live.snapshot(id).tasks.filter(task=>all.some(t=>t.id===task.id));
  const inputs=visualAnswer(rounds().find(t=>t.id===first.id).challenge);
  const load=inputs=>send("task.action",{taskId:first.id,phase:0,inputs});
  assert.throws(()=>load(inputs.slice(1)),{status:400});
  assert.deepEqual(rounds().map(t=>t.phaseIndex),[0,0,0,0]);
  assert.ok(load(inputs).success);
  const carried=rounds();
  assert.equal(carried.length,all.length);
  const run=carried[0].context.drinkRun;
  assert.ok(typeof run==="string" && run.length);
  for(const row of carried){
    assert.equal(row.state,"claimed");
    assert.equal(row.claimedByCharacterId,first.context.pouredBy);
    assert.equal(row.phaseIndex,1);
    assert.equal(row.context.drinkCarried,true);
    assert.equal(row.context.drinkRun,run);
    assert.equal(request(row.context.pourId),"poured");
  }
  assert.equal(xp(),before);
  const deliver=(tray,inputs)=>send("task.action",{taskId:tray.id,phase:1,inputs});
  go(table(other));
  // The UI may still point at the two-top's soda when offering the lime.
  const match=offer(first,other);
  assert.ok(match.openDrink);
  assert.equal(match.taskId,second.id);
  assert.equal(xp(),before);
  const delivered=deliver(second,[1]);
  assert.equal(delivered.pourScore,second.context.pourScore);
  assert.equal(delivered.growth.role,"server");
  assert.equal(delivered.growth.amount,40,"both the held pour and its delivery earn Server XP once");
  assert.equal(request(otherOrder),"completed");
  assert.equal(request(second.context.pourId),"credited");
  assert.equal(request(order),"open");
  assert.equal(request(first.context.pourId),"poured");
  assert.deepEqual(guests(other).servedDrinks.map(d=>d.id),[lime.id]);
  const paid=xp();
  assert.ok(paid>before);
  assert.throws(()=>deliver(second,[1]),{status:404});
  assert.equal(xp(),paid);
  go(table(party));
  assert.equal(offer(first,party).taskId,first.id);
  assert.equal(deliver(first,[1,2]).pourScore,first.context.pourScore);
  assert.equal(request(order),"completed");
  assert.equal(request(first.context.pourId),"credited");
  assert.deepEqual(guests(party).servedDrinks.map(d=>d.id),[soda.id,soda.id]);
  const total=xp();
  assert.ok(total>paid);
  const bin=view().cleanup.cans.find(b=>b.id==="prep");
  go({...bin,reach:2.35,label:"Trash can"});
  assert.equal(send("floor.discard",{taskId:last.id,canId:bin.id}).discarded,2);
  for(const tray of [extra,last]){
    assert.equal(request(tray.id),"expired");
    assert.equal(request(tray.context.pourId),"expired");
  }
  assert.deepEqual([first,second].map(t=>request(t.context.pourId)),["credited","credited"]);
  assert.equal(xp(),total);
});

test("canceling a mixed load returns every pour and lets the other round lead the retry",t=>{
  const {id,live,view,send,stage,wait,go,offer,table,party,other,order,otherOrder,request,xp,before}=drinkRound(t,true);
  const soda=stage("soda"),lime=stage("lime");
  const claim=(lead,next)=>send("task.claim",{taskId:lead.id,drinkLoads:[next.id],visual:true}).challenge;
  const load=(lead,challenge)=>send("task.action",{taskId:lead.id,phase:0,inputs:visualAnswer(challenge)});
  const original=claim(soda,lime);
  assert.equal(view().tasks.some(row=>row.id===lime.id),false,"reserved rounds must not have separate buttons");
  assert.ok(send("task.release",{taskId:soda.id}).released);
  assert.throws(()=>load(soda,original),{status:409});
  const released=view().tasks;
  for(const pour of [soda,lime]){
    const ticket=released.find(row=>row.id===pour.id);
    assert.equal(ticket.state,"open");
    assert.equal(ticket.claimedByCharacterId,null);
    assert.equal(ticket.phaseIndex,0);
    for(const key of ["loadingFor","drinkLoad","drinkRun","drinkCarried"])assert.equal(ticket.context[key],undefined);
    for(const key of ["pourId","pouredBy","pourScore","drinkTray"])assert.equal(ticket.context[key],pour.context[key]);
    assert.equal(request(pour.context.pourId),"poured");
  }
  const retry=claim(lime,soda);
  assert.deepEqual(retry.parts.map(p=>p.drinkArt.id),["lime","soda","soda"]);
  assert.throws(()=>load(soda,original),{status:409},"a late submit cannot steal a reserved sibling");
  assert.ok(load(lime,retry).success);
  wait(61_000);
  const carried=live.snapshot(id).tasks.filter(row=>row.id===soda.id || row.id===lime.id);
  assert.equal(carried.length,2);
  assert.ok(carried.every(row=>row.phaseIndex===1 && row.context.drinkRun===lime.id));
  assert.equal(xp(),before);
  go(table(party));
  assert.equal(offer(lime,party).taskId,soda.id);
  assert.equal(send("task.action",{taskId:soda.id,phase:1,inputs:[1,2]}).pourScore,soda.context.pourScore);
  assert.equal(request(order),"completed");
  assert.equal(request(otherOrder),"open");
  go(table(other));
  assert.ok(offer(lime,other).openDrink);
  assert.equal(send("task.action",{taskId:lime.id,phase:1,inputs:[1]}).pourScore,lime.context.pourScore);
  assert.equal(request(otherOrder),"completed");
  assert.ok(xp()>before);
});

test("canceling or switching an unfinished fountain pour immediately frees the whole round",t=>{
  const {db,go,bar,send,stage,request,order,party}=drinkRound(t,true);
  assert.throws(()=>send("guest.sip",{partyId:party,drinkIndex:0,sips:0}),{status:403});
  go(bar);
  const begin=()=>send("floor.pour",{drink:"soda"}).taskId;
  const round=id=>db.prepare("SELECT json_extract(context_json,'$.roundId') AS id FROM service_tasks WHERE id=?").get(id).id;
  const canceled=begin();
  assert.equal(round(canceled),order);
  assert.ok(send("task.release",{taskId:canceled}).released);
  assert.equal(request(canceled),"expired");
  const interrupted=begin();
  assert.equal(round(interrupted),order);
  const tray=stage("soda");
  assert.equal(request(interrupted),"expired");
  assert.equal(request(order),"open");
  assert.equal(round(tray.id),order);
  assert.equal(tray.context.drinkTray,2);
});

test("after a station reservation lapses a new pour favors an unfilled table",t=>{
  const {live,id,other,wait,stage,db}=drinkRound(t,true);
  const first=stage("soda");
  wait(61_000);
  const refill=live.createTask(id,"server-beverage-discovery",other,null,{part:"refill",refillSeat:0,drinkId:"soda"});
  const next=stage("soda");
  assert.equal(first.context.drinkTray,2);
  assert.equal(next.context.drinkTray,1);
  assert.equal(db.prepare("SELECT json_extract(context_json,'$.roundId') AS id FROM service_tasks WHERE id=?").get(next.id).id,refill);
});

test("two pours for the same lapsed reservation can share a tray and serve the request only once",t=>{
  const {stage,wait,go,send,party,table,offer,request,order,guests,before,xp}=drinkRound(t,true);
  const original=stage("soda");
  wait(61_000);
  const replacement=stage("soda");
  assert.equal(replacement.context.drinkTray,2);
  const {challenge}=send("task.claim",{taskId:replacement.id,drinkLoads:[original.id],visual:true});
  assert.ok(send("task.action",{taskId:replacement.id,phase:0,inputs:visualAnswer(challenge)}).success);
  go(table(party));
  assert.equal(offer(original,party).taskId,original.id);
  assert.equal(request(original.id),"claimed");
  assert.equal(offer(replacement,party).keptOnTray,true,"the first handoff already owns the request");
  assert.equal(request(order),"open");
  assert.equal(xp(),before);
  assert.equal(send("task.action",{taskId:original.id,phase:1,inputs:[1,2]}).pourScore,original.context.pourScore);
  assert.equal(request(order),"completed");
  assert.equal(request(original.context.pourId),"credited");
  assert.equal(request(replacement.id),"claimed");
  assert.equal(request(replacement.context.pourId),"poured");
  assert.deepEqual(guests(party).servedDrinks.map(d=>d.id),["soda","soda"]);
  assert.ok(xp()>before);
});

for(const delay of [59_999,60_000,60_001])test("Partial drink delivery keeps the first handoff clock across retries at "+delay+" ms",t=>{
  const {db,go,send,wait,party,table,pour,offer,xp,before,request}=drinkRound(t,true);
  const tray=pour("soda");
  go(table(party));
  offer(tray,party);
  const pass=()=>send("task.action",{taskId:tray.id,phase:1,inputs:[2,0],continueServing:true});
  assert.equal(pass().outstanding,1);
  assert.equal(request(),"open");
  wait(5000);
  assert.equal(pass().outstanding,1);
  assert.equal(xp(),before);
  wait(delay-5000);
  assert.ok(send("task.action",{taskId:tray.id,phase:1,inputs:[2,1]}).completed);
  assert.equal(request(),"completed");
  const row=db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(tray.id);
  assert.equal(JSON.parse(row.context_json).splitDelayMs,delay>60_000?delay:undefined);
});

test("spilling a mixed tray keeps the handed-out glass and frees only the missing seats",t=>{
  const {id,live,stage,go,send,party,table,offer,request,order,otherOrder,guests,before,xp}=drinkRound(t,true);
  const soda=stage("soda"),lime=stage("lime");
  const {challenge}=send("task.claim",{taskId:soda.id,drinkLoads:[lime.id],visual:true});
  assert.ok(send("task.action",{taskId:soda.id,phase:0,inputs:visualAnswer(challenge)}).success);
  go(table(party));
  assert.ok(offer(soda,party).openDrink);
  assert.equal(send("task.action",{taskId:soda.id,phase:1,inputs:[2,0],continueServing:true}).served,1);
  const hit={};
  live.onImpact(id,soda.context.pouredBy,{wet:true,fall:true,force:1},hit);
  assert.equal(hit.dropped,"drink");
  for(const row of [soda,lime]){
    assert.equal(request(row.id),"expired");
    assert.equal(request(row.context.pourId),"expired");
  }
  assert.equal(request(order),"open");
  assert.equal(request(otherOrder),"open");
  assert.deepEqual(guests(party).servedDrinks.map(d=>d?.id),[undefined,"soda"]);
  assert.equal(xp(),before);
  assert.equal(stage("soda").context.drinkTray,1);
});

test("mixed drink claims reject invalid or unavailable siblings atomically and cap the tray at 8 glasses",t=>{
  const {db,order,send,stage,before,xp,request}=drinkRound(t,true);
  const first=stage("soda"),other=stage("lime");
  const claim=drinkLoads=>send("task.claim",{taskId:first.id,drinkLoads,visual:true});
  const reject=(ids,status)=>{
    assert.throws(()=>claim(ids),{status});
    assert.equal(request(first.id),"open");
    assert.equal(request(other.id),"open");
    assert.equal(xp(),before);
  };
  for(const ids of [[],[first.id],[other.id,other.id],[null],"bad",Array.from({length:16},()=>randomUUID())])reject(ids,400);
  reject([other.id,"missing"],409);
  reject([order],409);
  claim([other.id]);
  assert.equal(request(other.id),"claimed");
  assert.throws(()=>send("task.claim",{taskId:other.id,visual:true}),{status:409});
  assert.throws(()=>send("task.release",{taskId:other.id}),{status:409});
  assert.ok(send("task.release",{taskId:first.id}).released);
  assert.equal(request(other.id),"open");
  const update=db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.pouredBy',?,'$.drinkTray',?) WHERE id=?");
  update.run("other-worker",1,other.id);
  reject([other.id],409);
  // The two-top and a seven-person round exceed the cap despite only two tickets.
  update.run(other.context.pouredBy,7,other.id);
  reject([other.id],409);
  update.run(other.context.pouredBy,6,other.id);
  assert.equal(claim([other.id]).challenge.balance.weights.length,8);
});

test("A rejected drink stays on the tray, and a pass across the table settles only once",t=>{
  const {go,send,party,other,guests,table,bar,soda,pour,offer,before,xp,request}=drinkRound(t);
  go(bar);
  assert.throws(()=>send("floor.pour",{drink:"made-up"}),{status:400});
  const first=pour(soda.id);
  assert.throws(()=>offer(first,other),{status:409});
  go(table(other));
  assert.equal(offer(first,other).keptOnTray,true);
  assert.equal(offer(first,other).keptOnTray,true);
  assert.equal(request(first.id),"claimed");
  assert.equal(guests(other).drinksServed,false);
  assert.equal(xp(),before);
  go(table(party));
  assert.ok(offer(first,party).openDrink);
  const pass=()=>send("task.action",{taskId:first.id,phase:1,inputs:[1]});
  const delivered=pass();
  assert.deepEqual(delivered.servingCorrection.seats,[2]);
  assert.equal(delivered.pourScore,first.context.pourScore);
  assert.equal(request(),"completed");
  assert.ok(xp()>before);
  assert.equal(guests(party).servedDrinks[0],null);
  assert.ok(guests(party).servedDrinks[1]);
  const after=xp();
  assert.throws(pass,{status:404});
  assert.throws(()=>offer(first,party),{status:409});
  assert.equal(xp(),after);
});

test("a replacement round retires a returned table tray without removing unassigned drinks or paying twice",t=>{
  const {db,view,go,send,wait,party,guests,table,bar,soda,pour,offer,before,xp,request}=drinkRound(t);
  const returned=pour(soda.id);
  go(table(party));
  assert.ok(offer(returned,party).openDrink);
  assert.throws(()=>offer(returned,party),{status:409});
  assert.ok(send("task.release",{taskId:returned.id}).released);
  go(bar);
  const pickup=()=>send("floor.pickup",{taskId:returned.id});
  assert.ok(pickup().drinkCarried);
  assert.ok(send("task.release",{taskId:returned.id}).released);
  // Leave a fresh glass for the same request, still unassigned. Until its
  // reservation lapses a second worker can't reserve the old tray as well.
  wait(61_000);
  const spare=pour(soda.id);
  assert.ok(send("task.release",{taskId:spare.id}).released);
  assert.throws(pickup,/handling this round/);
  wait(61_000);
  const replacement=pour(soda.id);
  go(table(party));
  assert.ok(offer(replacement,party).openDrink);
  assert.equal(send("task.action",{taskId:replacement.id,phase:1,inputs:[2]}).pourScore,replacement.context.pourScore);
  assert.equal(request(),"completed");
  assert.ok(guests(party).servedDrinks[1]);
  const paid=xp();
  assert.ok(paid>before);
  const state=tray=>db.prepare("SELECT state FROM service_tasks WHERE id=?").get(tray.id).state;
  assert.equal(state(returned),"expired");
  assert.equal(state(spare),"open");
  assert.equal(state(replacement),"completed");
  assert.equal(view().tasks.some(row=>row.id===returned.id),false);
  go(bar);
  assert.throws(pickup,{status:404});
  assert.equal(xp(),paid);
  assert.ok(send("floor.pickup",{taskId:spare.id}).drinkCarried);
});

test("a coworker mixing a replacement leaves one delivery until the drinks reach the table",t=>{
  const {order,db,house,live,view,go,send,wait,party,guests,table,soda,pour,offer,before,xp}=drinkRound(t);
  const returned=pour(soda.id);
  go(table(party));
  assert.ok(offer(returned,party).openDrink);
  send("task.release",{taskId:returned.id});
  wait(61_000);
  const ticket=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(order);
  live.finishNpcWork(ticket,house,view().layout.furnitureEffects,6);
  const trays=view().tasks.filter(row=>row.partyId===party && row.activityId===delivery);
  assert.equal(trays.length,1);
  assert.notEqual(trays[0].id,returned.id);
  assert.equal(trays[0].context.refillSeat,1);
  assert.equal(guests(party).drinksServed,false);
  assert.equal(xp(),before);
});

test("a hired employee can reach every staffed station, all eight tables and both wash areas on an NPC floor",t=>{
  const {id,db,account,view,go,send,tick,pos}=shift(t);
  const opening=view();
  assert.ok(opening.layout.walkToWork);
  assert.equal(opening.shift.openingQueue.length,1);
  assert.ok(opening.layout.crewPositions.length);
  tick(180000);
  assert.equal(view().shift.openingQueue.length,2);
  tick(PREP_MS-180001);
  assert.equal(view().parties.length,0);
  tick(1);
  const {layout,parties}=view();
  assert.equal(parties[0].id,opening.shift.openingQueue[0].id);
  const stop=(kind,ctx={},phase=0,obj)=>workStop(layout,reg,kind,ctx,phase,obj);
  for(const kind of ["seat","pour","prep","sear","inspect","rack","scrub","trash","maintenance"])go(stop(kind));
  const restroom=stop("scrub",{surface:"restroom"});
  const pit=stop("rack");
  // A worker on the kitchen side of the restroom wall is within touching
  // distance of the basin. Both the station and handwashing gate need LOS.
  const otherSide={x:16.5,y:4.5};
  assert.ok(distance(otherSide,restroom)<restroom.reach);
  assert.equal(near(worker(otherSide),restroom,layout),false);
  // The pass sits farther inside some kitchens. A spill just inside the
  // service door is within reach from both the opening and the adjacent wall.
  const door=layout.walls.find(w=>w.openingType==="service-door" && w.edge==="east" && w.x<layout.width-1);
  const openingSide={x:door.x+.5,y:door.y+.5},wallSide={x:door.x+.5,y:door.y-.5};
  const spill=stop("spill",{worldPosition:{x:openingSide.x+2,y:openingSide.y}});
  assert.ok(distance(wallSide,spill)<=spill.reach);
  assert.equal(near(worker(wallSide),spill,layout),false);
  assert.equal(near(worker(openingSide),spill,layout),true);
  assert.equal(near(worker({x:openingSide.x+1,y:openingSide.y}),stop("inspect"),layout),false,
    "standing in the doorway is no longer enough to inspect the pass");
  for(const sink of [restroom,pit]){
    go(sink);
    dirtyHands(db,id,account.characterId,"Dirty dishes",Date.now());
    send("hygiene.wash");
    tick(WASH_MS);
    assert.equal(hands(db,id,account.characterId,Date.now()).dirty,false);
  }
  go({...layout.janitorDock,reach:2.55,label:"cleaning station"});
  for(const tool of ["mop","broom","vacuum"]){
    send("floor.tool",{tool,operation:"take"});
    send("floor.tool",{tool,operation:"return"});
  }
  const tables=layout.objects.filter(o=>["table-two","table-four","booth","banquette"].includes(o.definitionId));
  assert.equal(tables.length,8);
  for(const table of tables){
    const seat=stop("order",{},0,table.id);
    assert.deepEqual(stop("tray",{},1,table.id),seat);
    assert.deepEqual(stop("reset",{},0,table.id),seat);
    assert.deepEqual(stop("staff",{},0,table.id),seat);
    go(seat);
  }
  assert.equal(near(worker(pos()),pit,layout),false);
  assert.throws(()=>send("hygiene.wash"),/Walk to/);
});

test("POS receipts are private, print the current amount and charge a good-will discount once",t=>{
  const {id,db,view,job,live,tick,play,go,send}=shift(t);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,2);
  play("host-busser-arrival-dialogue",party);
  db.prepare("UPDATE parties SET satisfaction=60 WHERE id=?").run(party);
  const taskId=live.createTask(id,"server-split-payment",party,null,{});
  const stop=job("server-split-payment",party).stop;
  const request={partyId:party,action:"print",objectId:stop.objectId};
  assert.equal(view().posChecks,undefined);
  assert.throws(()=>send("table.receipt",request),/POS terminal/);
  go(stop);
  const check=()=>view().posChecks.find(c=>c.partyId===party);
  const totalCents=check().totalCents;
  assert.ok(totalCents>0);
  assert.throws(()=>send("table.receipt",{...request,totalCents:5}),/updated check/);
  send("table.receipt",{...request,totalCents});
  assert.equal(check().printedAt,Date.now());
  assert.equal(job("server-split-payment",party).stop.objectId,job("server-contextual-greeting",party).stop.objectId);
  const discount={...request,totalCents,action:"discount",percent:10};
  assert.throws(()=>send("table.receipt",{...discount,percent:100}),/discount/);
  const cents=Math.round(totalCents*.1);
  send("table.receipt",discount);
  assert.equal(check().printedAt,null);
  assert.equal(check().totalCents,totalCents-cents);
  assert.deepEqual(job("server-split-payment",party).stop.objectIds,stop.objectIds,"a discount invalidates the printed copy");
  assert.throws(()=>send("task.claim",{taskId,visual:true}),/Print the current check/);
  assert.equal(view().tasks.find(t=>t.id===taskId).context.checkCents,totalCents-cents);
  assert.equal(db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(party).satisfaction,64);
  assert.throws(()=>send("table.receipt",{...discount,totalCents:totalCents-cents}),/already discounted/);
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),party);
  assert.equal(check(),undefined);
  assert.throws(()=>send("table.receipt",{...request,totalCents}),/closed/);
  const discounted=live.settlementPreview(id,Date.now()).revenue;
  db.prepare("DELETE FROM pos_checks WHERE party_id=?").run(party);
  assert.equal(live.settlementPreview(id,Date.now()).revenue-discounted,cents);
});

test("prepare at either POS and take the current check to the party, including after handoff",t=>{
  const {id,db,house,view,job,live,tick,play,go,send,pos}=shift(t);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,2);
  play("host-busser-arrival-dialogue",party);
  const activity="server-split-payment";
  const taskId=live.createTask(id,activity,party,null,{menuId:"house"});
  const layout=view().layout,stop=job(activity,party).stop;
  assert.equal(layout.pos.tablets,false);
  assert.equal(stop.objectIds.length,2);
  assert.deepEqual(stop.objectIds,layout.pos.terminalIds);
  const [a,b]=stop.objectIds;
  assert.equal(view().posChecks,undefined,"out of reach");
  assert.throws(()=>send("task.claim",{taskId,visual:true}),/POS terminal/);
  go(workStop(layout,reg,"",{},0,b));
  assert.deepEqual(view().posChecks.find(c=>c.partyId===party).lines,[],"no order taken yet");
  assert.ok(canUsePos(layout,reg,worker(pos()),b));
  assert.equal(canUsePos(layout,reg,worker(pos()),a),false);
  assert.equal(canUsePos(layout,reg,worker(pos()),"made-up"),false);
  const claim=()=>send("task.claim",{taskId,visual:true});
  assert.throws(claim,/Print the current check/);
  const totalCents=view().posChecks.find(c=>c.partyId===party).totalCents;
  send("table.receipt",{action:"print",objectId:b,partyId:party,totalCents});
  const table=job("server-contextual-greeting",party).stop;
  assert.equal(job(activity,party).stop.objectId,table.objectId);
  assert.equal(job(activity,party).challenge,undefined,"no guest line while preparing the check");
  assert.equal(job(activity,party).steps,undefined);
  assert.throws(claim,/Walk to the table/);
  go(table);
  assert.equal(view().posChecks,undefined);
  assert.throws(()=>send("task.claim",{taskId}),/Present the check/);
  assert.equal(claim().challenge.service.stage,"payment");
  send("task.release",{taskId});
  assert.equal(job(activity,party).stop.objectId,table.objectId,"stepping away keeps the printed copy");
  const {challenge}=claim();
  const payload={taskId,phase:0,inputs:visualAnswer(challenge)};
  go(workStop(layout,reg,"",{},0,b));
  assert.throws(()=>send("task.action",payload),/Walk to the table/);
  go(table);
  assert.ok(send("task.action",payload).success);
});

test("a tablet replaces the print run, but the guest must be in reach for both steps",t=>{
  const {id,db,house,view,job,live,tick,play,go,send,pos}=shift(t);
  db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(house,TABLET_SKU);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,2);
  play("host-busser-arrival-dialogue",party);
  const activity="server-split-payment";
  const taskId=live.createTask(id,activity,party,null,{menuId:"house"});
  const table=job(activity,party).stop;
  assert.equal(table.objectId,job("server-contextual-greeting",party).stop.objectId);
  const layout=view().layout;
  const kiosk=workStop(layout,reg,"",{},0,layout.pos.terminalIds[1]);
  go(kiosk);
  assert.equal(view().posChecks.find(c=>c.partyId===party).printedAt,null);
  assert.ok(canUsePos(view().layout,reg,worker(pos())));
  assert.throws(()=>send("task.claim",{taskId,visual:true}),/Walk to the table/);
  go(table);
  const {challenge}=send("task.claim",{taskId,visual:true});
  const payload={taskId,phase:0,inputs:visualAnswer(challenge)};
  go(kiosk);
  assert.throws(()=>send("task.action",payload),/Walk to the table/);
  go(table);
  assert.ok(send("task.action",payload).success);
});

test("a runner can serve another guest's exact meal while both orders, waits and bills stay on their own tickets",t=>{
  const {id,db,house,account,view,live,tick,play,go,send}=shift(t,"chef");
  setMenu(db,house,account.characterId,{mains:["house"],sides:["fries","salad"],drinks:["soda"],bulk:false,starters:[],desserts:[]});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const parties=[live.createParty(id,"npc",null,2),live.createParty(id,"npc",null,2)];
  const tickets=[],now=Date.now(),heat=[];
  for(const [i,p] of parties.entries()){
    play("host-busser-arrival-dialogue",p);
    // Keep both parties willing to accept the older batch after the second
    // walk. Guest standards tests exercise the separate send-back decision.
    db.prepare("UPDATE guest_standards SET standards=50 WHERE party_id=?").run(p);
    db.prepare(`UPDATE party_orders SET guest_voice=json_set(json_remove(guest_voice,'$.npcChoice','$.trays'),
      '$.side',?,'$.secondSide',?) WHERE party_id=?`).run(i?"salad":"fries",i?"fries":"salad",p);
    const order={menuId:"house",part:"main",course:1,quantity:2,orderedAt:now-60000-i*1000,targetSeconds:600};
    for(let n=1;n<=2;n++){
      const pan=live.createTask(id,"cook-heat-control",p,null,{...order,plate:n,orderCents:1200,
        cookFinish:i?"on-target":n===1?"overdone":"underdone"});
      db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(now-4000*i-1000*n,pan);
      heat.push(pan);
    }
    tickets.push(live.createTask(id,delivery,p,null,order));
    db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.orderedTemperature','medium') WHERE party_id=? AND activity_id IN (?,?)")
      .run(p,"cook-heat-control",delivery);
  }
  const [source,target]=tickets;
  const row=id=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(id);
  const context=id=>JSON.parse(row(id).context_json);
  const active=id=>view().tasks.find(t=>t.id===id);
  const partiesView=()=>parties.map(p=>view().parties.find(row=>row.id===p));
  const bill=heat.map(row);
  const objectId=partiesView()[1].tableObjectId;
  const exchange=()=>send("table.serve",{taskId:source,objectId});
  const load=taskId=>{
    const pass=active(taskId).stop;
    go(pass);
    if(!view().presences.find(p=>p.characterId===account.characterId).traySize)
      send("floor.tray",{objectId:pass.objectId,operation:"take",size:"large"});
    const {challenge}=send("task.claim",{taskId,visual:true});
    send("task.action",{taskId,phase:0,inputs:visualAnswer(challenge)});
  };
  load(source);
  assert.throws(exchange,/Approach/);
  const meal=context(target),carried=context(source);
  const original=row(source);
  go(workStop(view().layout,reg,"",{},0,objectId));
  const detail=active(target).context.meals[0];
  for(const bad of [{temperature:"ice cold"},{modifiers:["no-tomato"]},{sideModifiers:["extra"]},{side:"onion-rings"},
                      {id:"different recipe"}]){
    db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?")
      .run(JSON.stringify({...meal,servingDetails:{...detail,...bad}}),target);
    assert.ok(exchange().keptOnTray);
    assert.deepEqual(row(source),original);
  }
  db.prepare("UPDATE service_tasks SET context_json=?,state='claimed' WHERE id=?").run(JSON.stringify(meal),target);
  assert.ok(exchange().keptOnTray);
  db.prepare("UPDATE service_tasks SET state='open' WHERE id=?").run(target);
  db.prepare("INSERT INTO exposed_orders VALUES(?, 'course-1', 94)").run(parties[0]);
  const opened=exchange();
  assert.ok(opened.openMeal);
  assert.equal(opened.taskId,target);
  assert.equal(opened.partyId,parties[1]);
  assert.equal(row(source).state,"open");
  assert.equal(row(source).phase_index,0);
  assert.equal(row(source).claimed_by_character_id,null);
  assert.equal(context(source).orderedAt,carried.orderedAt);
  assert.equal(context(target).orderedAt,meal.orderedAt);
  assert.deepEqual(context(target).seatPlan,meal.seatPlan);
  assert.deepEqual(context(target).trayPositions,[...carried.trayPositions].reverse());
  assert.deepEqual(context(target).cookFinishes,["underdone","overdone"]);
  assert.deepEqual(context(source).cookFinishes,["on-target","on-target"]);
  assert.equal(context(target).drinkRun,carried.drinkRun);
  assert.equal(context(source).drinkRun,undefined);
  assert.equal(context(target).exchangedBatch.plates.find(p=>p.plate===1).readyAt,now-2000);
  assert.equal(active(target).context.exchangedBatch,undefined);
  assert.equal(servicePass(db,id).find(r=>r.taskId===source).plates[0].readyAt,now-6000);
  assert.deepEqual(heat.map(row),bill);
  assert.equal(db.prepare("SELECT soil FROM exposed_orders WHERE party_id=?").get(parties[1]).soil,94);
  assert.throws(exchange);
  const finish=taskId=>send("task.action",{taskId,phase:1,inputs:context(taskId).seatPlan.targets});
  assert.ok(finish(target).success);
  assert.deepEqual(partiesView().map(p=>p.platesOnTable),[0,2]);
  assert.equal(servedMeals(db,id).get(parties[1])[meal.seatPlan.targets[0]-1].side,detail.side);
  assert.equal(partiesView()[1].servedMeals[meal.seatPlan.targets[0]-1].cookFinish,"underdone");
  assert.throws(()=>finish(target));
  load(source);
  go(active(source).stop);
  send("task.claim",{taskId:source,visual:true});
  assert.ok(finish(source).success);
  assert.deepEqual(partiesView().map(p=>p.platesOnTable),[2,2]);
  assert.deepEqual(heat.map(row),bill);
  assert.ok(tickets.every(id=>row(id).action_count===2));
});

test("a mistyped ticket can take a runner to the wrong table without serving or charging that party",t=>{
  const {id,db,house,account,view,job,live,tick,play,go,send}=shift(t,"chef");
  setMenu(db,house,account.characterId,{mains:["house"],sides:["fries"],drinks:["soda"],bulk:false,starters:[],desserts:[]});
  db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(house,TABLET_SKU);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,2),other=live.createParty(id,"npc",null,2);
  play("host-busser-arrival-dialogue",party);
  play("host-busser-arrival-dialogue",other);
  const place=p=>view().parties.find(r=>r.id===p);
  const original=place(party),mistake=place(other);
  const order=live.createTask(id,"server-seat-order",party,null,{});
  const line=()=>live.snapshot(id).tasks.find(t=>t.id===order);
  go(job("server-seat-order",party).stop);
  send("task.claim",{taskId:order,visual:true});
  const submit=(tableNumber=Number(mistake.tableLabel.slice(1)))=>send("task.action",{
    taskId:order,phase:line().phaseIndex,inputs:visualAnswer(line().challenge),tableNumber,guestCount:17});
  assert.throws(()=>submit(999),/table number/);
  assert.deepEqual(posHistory(db,id),[]);
  assert.equal(line().phaseCount,2);
  submit();
  submit();
  const entries=posHistory(db,id);
  assert.equal(entries.length,2);
  assert.ok(entries.every(row=>row.tableObjectId===mistake.tableObjectId && row.modifier.includes("Fries")));
  assert.ok(!db.prepare("SELECT 1 FROM review_evidence WHERE id=?").get("ticket-mistake:"+order),
    "an obsolete count sent by an older client must not affect service");
  const taskId=live.createTask(id,delivery,party,null,{menuId:"house",part:"main",quantity:1});
  const tray=()=>view().tasks.find(t=>t.id===taskId);
  assert.equal(tray().context.ticketLabel,mistake.tableLabel);
  assert.equal(tray().context.guestCount,undefined);
  assert.equal(tray().context.writtenTableId,mistake.tableObjectId);
  const claim=()=>send("task.claim",{taskId,visual:true});
  go(tray().stop);
  claim();
  send("task.action",{taskId,phase:0,inputs:visualAnswer(tray().challenge)});
  const redirect=()=>send("table.redirect",{taskId});
  assert.throws(redirect,/Approach/);
  go(workStop(view().layout,reg,"",{},0,mistake.tableObjectId));
  const before=place(party).satisfaction;
  assert.ok(redirect().redirected);
  assert.equal(place(party).satisfaction,before-5);
  assert.equal(place(other).platesOnTable,0);
  assert.equal(tray().context.ticketLabel,original.tableLabel);
  assert.throws(redirect,/tray/);
  go(tray().stop);
  claim();
  send("task.action",{taskId,phase:1,inputs:visualAnswer(tray().challenge)});
  assert.equal(place(other).platesOnTable,0);
  assert.ok(place(party).platesOnTable);
});

for(const tablet of [true,false])test(`${tablet?"Handheld":"Terminal"} sends one complete course across multiple trays, or none`,t=>{
  const {id,db,house,account,view,job,live,tick,play,go,send}=shift(t,"chef");
  setMenu(db,house,account.characterId,{mains:["house"],sides:["fries"],drinks:["soda"],bulk:false,starters:[],desserts:[]});
  if(tablet)db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(house,TABLET_SKU);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,5);
  play("host-busser-arrival-dialogue",party);
  const activity="server-seat-order",first=live.createTask(id,activity,party,null,{part:"main",quantity:1});
  const raw=key=>live.snapshot(id).tasks.find(t=>t.id===key);
  go(job(activity,party).stop);
  send("task.claim",{taskId:first,visual:true});
  const lines=[];
  let key=first;
  for(let i=0;i<5;i++){
    const ticket=raw(key),c=ticket.challenge.conversation;
    assert.equal(c.courseLine,i);
    assert.equal(c.courseLast,i===4);
    assert.equal(c.speaker.seat,c.courseSeats[i]);
    const row=c.menu.find(r=>r.id==="house"),side=c.menu.find(r=>r.id==="fries");
    lines.push({seat:c.speaker.seat,inputs:[row.id,row.modifiers.length?0:-1,-1,side.id,side.modifiers.length?0:-1]});
    if(tablet && c.courseLast)break;
    const ack=send("task.action",{taskId:key,phase:ticket.phaseIndex,deferOrder:true});
    key=ack.nextTaskId??key;
    if(!tablet && i===1){
      // Interrupt after the first pair has been heard. Reopening at the
      // next guest must also recover the earlier notes for the same Send.
      send("task.release",{taskId:key});
      assert.equal(raw(first).state,"open");
      send("task.claim",{taskId:key,visual:true});
      assert.equal(raw(first).claimedByCharacterId,account.characterId);
    }
  }
  const tableNumber=Number(view().parties.find(p=>p.id===party).tableLabel.split("+")[0].slice(1));
  const fire=courseLines=>send("task.action",{taskId:key,phase:raw(key).phaseIndex,tableNumber,courseLines});
  if(!tablet){
    key=first;
    assert.throws(()=>fire(lines),/POS terminal/);
    go(job(activity,party).stop);
    send("task.release",{taskId:first});
    assert.ok(view().tasks.filter(t=>t.partyId===party && t.activityId===activity).every(t=>t.state==="open"));
    send("task.claim",{taskId:first,visual:true});
  }
  assert.throws(()=>fire([...lines.slice(0,-1),lines[0]]),/seat/);
  assert.throws(()=>fire([...lines.slice(0,-1),{seat:lines[4].seat,inputs:["no-such-dish",0,-1]}]),/course/);
  assert.equal(posHistory(db,id).length,0);
  assert.ok(!view().tasks.some(t=>t.partyId===party && t.ownerRoleId==="cook"));
  assert.equal(fire([...lines].reverse()).courseSent,true);
  assert.deepEqual(posHistory(db,id).map(r=>r.seat).sort(),[1,2,3,4,5]);
  const cooking=view().tasks.filter(t=>t.partyId===party && t.ownerRoleId==="cook");
  assert.ok(cooking.length);
  assert.ok(!view().tasks.some(t=>t.activityId===activity && t.partyId===party));
});

test("a dinner for two only needs one order for a shared starter, dessert and refill after drinks",t=>{
  const {id,db,house,account,view,job,live,tick,wait,play,go,send}=shift(t,"chef");
  setMenu(db,house,account.characterId,{mains:["house"],sides:["fries"],drinks:["soda"],bulk:false,starters:["garden"],desserts:["cake"],variations:{}});
  db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(house,TABLET_SKU);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,2);
  // Keep the meal on the planned courses. High-touch parties request a second plate.
  db.prepare("UPDATE parties SET traits_json='[]' WHERE id=?").run(party);
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan.starter','garden',
    '$.plan.dessert','cake','$.plan.after','soda','$.plan.refill','','$.positions.starter',1,
    '$.plan.pace.dessertMs',0) WHERE party_id=?`).run(party);
  play("host-busser-arrival-dialogue",party);
  const greeting="server-contextual-greeting",order="server-seat-order";
  const taskId=job(greeting,party).id;
  go(job(greeting,party).stop);
  wait(121000);
  send("task.claim",{taskId,visual:true});
  const raw=key=>live.snapshot(id).tasks.find(t=>t.id===key);
  send("task.action",{taskId,phase:0,inputs:visualAnswer(raw(taskId).challenge)});
  const voice=JSON.parse(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(party).guest_voice);
  assert.equal(voice.courseSeats,undefined);
  // Simulate the stale party-level fields on older saves.
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.courseSeats',json('[1,2]'),'$.lineOffset',2)
    WHERE party_id=?`).run(party);
  const tableNumber=Number(view().parties.find(p=>p.id===party).tableLabel.slice(1));
  function sendOrder(part,count,key){
    if(!key){
      const ticket=job(order,party);
      assert.ok(ticket,"Expected "+part);
      go(ticket.stop);
      key=ticket.id;
      if(part==="starter")db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,
        '$.guestVoice.courseSeats',json('[1,2]'),'$.guestVoice.lineOffset',2) WHERE id=?`).run(key);
      send("task.claim",{taskId:key,visual:true});
    }
    const courseLines=[];
    for(let i=0;i<count;i++){
      const ticket=raw(key),{conversation:c,target,sequence}=ticket.challenge;
      assert.equal(c.part,part);
      assert.equal(c.courseSeats.length,count);
      assert.equal(c.courseLine,i);
      assert.equal(c.courseSeats[i],c.speaker.seat);
      assert.equal(c.courseLast,i+1===count);
      const item=c.menu.find(m=>m.id===c.ids[target]);
      const inputs=[item.id,item.modifiers.indexOf(c.modifiers[sequence[1]]??"As served"),-1];
      if(c.withSide)inputs.push("fries",sequence[4]);
      courseLines.push({seat:c.speaker.seat,inputs});
      if(!c.courseLast)send("task.action",{taskId:key,phase:ticket.phaseIndex,deferOrder:true});
      else assert.ok(send("task.action",{taskId:key,phase:ticket.phaseIndex,courseLines,tableNumber}).courseSent);
    }
  }
  const npc=activity=>{
    const ticket=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id=? AND state IN ('open','dining')").get(party,activity);
    assert.ok(ticket,"Expected "+activity);
    live.finishNpcWork(ticket,house,view().layout.furnitureEffects,6);
  };
  const pour="server-beverage-discovery",plate="chef-plate-inspection";
  sendOrder("drink",2,taskId);
  // A customized first soda travels separately. Both seats still have to
  // receive their drinks before the shared starter order can appear.
  const pours=db.prepare(`SELECT context_json FROM service_tasks
    WHERE party_id=? AND activity_id=? AND state='open'`).all(party,pour);
  assert.deepEqual(pours.flatMap(row=>JSON.parse(row.context_json).drinkSeats).sort(),[1,2]);
  for(const _ of pours){
    assert.equal(job(order,party),undefined);
    npc(pour);
    npc(delivery);
  }
  sendOrder("starter",1);
  sendOrder("main",2);
  db.prepare("UPDATE protein_lots SET drawer_qty=MIN(portions,4) WHERE restaurant_id=?").run(house);
  const applianceId=view().layout.objects.find(o=>o.definitionId==="range").id;
  const fries=makeSide(db,reg,id,"npc:cook",{action:"start",sideId:"fries",count:2,applianceId,position:1},Date.now()-180000);
  makeSide(db,reg,id,"npc:cook",{action:"finish",id:fries.id},Date.now());
  npc("cook-knife-prep");
  npc("cook-heat-control");
  npc("cook-heat-control");
  makeSide(db,reg,id,"npc:chef",{action:"prep",sideId:"garden",count:1},Date.now()-60000);
  npc(plate);
  npc(plate);
  npc(delivery);
  npc(delivery);
  npc("server-two-bite-check");
  npc("server-dessert-check-read");
  sendOrder("dessert",1);
  npc(plate);
  npc(delivery);
  sendOrder("refill",1);
  assert.deepEqual(posHistory(db,id).map(line=>line.quantity),[1,1,1,1,1,1,1]);
  npc(pour);
  npc(delivery);
  assert.ok(db.prepare("SELECT 1 FROM service_tasks WHERE party_id=? AND activity_id='server-split-payment'").get(party));
});

test("a single table visit queues every seat, then rings each tray into the kitchen exactly once",t=>{
  const {id,db,house,account,view,job,live,tick,play,go,send}=shift(t,"chef");
  setMenu(db,house,account.characterId,{mains:["house"],prices:{house:250},sides:["fries"],drinks:["soda"],bulk:false,starters:[],desserts:[]});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,5);
  play("host-busser-arrival-dialogue",party);
  const order="server-seat-order",first=live.createTask(id,order,party,null,{part:"main",quantity:1});
  const tasks=()=>view().tasks.filter(t=>t.partyId===party);
  const raw=key=>live.snapshot(id).tasks.find(t=>t.id===key);
  go(job(order,party).stop);
  send("task.claim",{taskId:first,visual:true});
  const queue=[first],heard=[];
  let key=first;
  for(let i=0;i<8;i++){
    const ticket=raw(key),line=ticket.challenge.conversation;
    assert.ok(!line.seen && line.line);
    assert.equal(line.part,"main");
    assert.ok(line.withSide && line.line.toLowerCase().includes(line.menu.find(item=>item.id==="fries").label.toLowerCase()));
    heard.push(line.speaker.seat);
    const command={id:randomUUID(),shiftId:id,type:"task.action",payload:{taskId:key,phase:ticket.phaseIndex,deferOrder:true}};
    const result=live.handleCommand(account,command);
    assert.deepEqual(live.handleCommand(account,command),result);
    assert.equal(result.noted,true);
    if(result.nextTaskId){
      key=result.nextTaskId;
      queue.push(key);
    }
    if(result.deferredOrder){
      assert.equal(result.nextPhaseIndex,null);
      break;
    }
    assert.equal(result.nextPhaseIndex,raw(key).phaseIndex);
    assert.ok(result.challenge.conversation.line);
    assert.ok(result.challenge.conversation.withSide);
    assert.equal(result.challenge.target,-1);
    assert.deepEqual(result.challenge.sequence,[]);
    assert.equal(tasks().find(task=>task.id===key).context.notingOrder,true);
    assert.equal(tasks().find(task=>task.id===key).stop.label,"the table");
  }
  assert.deepEqual(heard.sort(),[1,2,3,4,5]);
  assert.equal(queue.length,3);
  const pending=tasks().filter(t=>t.context.deferredOrder);
  assert.equal(pending.length,3);
  assert.ok(pending.every(t=>t.phaseIndex===0 && t.claimedByCharacterId===account.characterId && t.challenge.conversation.seen));
  assert.equal(tasks().some(t=>t.ownerRoleId==="cook"),false);
  assert.deepEqual(posHistory(db,id),[]);
  go(pending[0].stop);
  for(const taskId of queue){
    const ticket=raw(taskId);
    for(let phase=0;phase<ticket.phaseCount;phase++){
      const result=send("task.action",{taskId,phase,inputs:visualAnswer(raw(taskId).challenge)});
      assert.ok(result.success);
    }
  }
  assert.equal(tasks().filter(t=>t.activityId===order).length,0);
  assert.deepEqual(tasks().filter(t=>t.activityId==="cook-knife-prep").map(t=>t.context.dinnerTray).sort(),[1,2,3]);
  assert.equal(posHistory(db,id).length,5);
  const orders=db.prepare("SELECT history_json FROM service_tasks WHERE party_id=? AND activity_id=?").all(party,order)
    .flatMap(r=>JSON.parse(r.history_json).map(step=>step.order));
  assert.equal(orders.filter(o=>o.slot==="house").reduce((n,o)=>n+o.quantity,0),5);
  assert.ok(orders.every(o=>o.posEntry && o.totalCents===o.unitCents*o.quantity));
  assert.ok(orders.every(o=>o.slot==="house" && o.quantity===1 && o.unitCents===250 && o.modifier));
});

test("an extra main is a single diner request, with its own charge and kitchen ticket",t=>{
  const {id,db,house,account,view,live,tick,play,go,send}=shift(t,"chef");
  setMenu(db,house,account.characterId,{mains:["house"],sides:["fries"],drinks:["soda"],bulk:false,starters:[],desserts:[]});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,4);
  play("host-busser-arrival-dialogue",party);
  db.prepare("UPDATE parties SET service_phase='server-two-bite-check' WHERE id=?").run(party);
  const request=callDetails(db,{id:party,service_phase:"server-two-bite-check"},"house");
  const taskId=live.createTask(id,"server-seat-order",party,null,{...request,senseRoll:0},110);
  const ticket=()=>view().tasks.find(t=>t.id===taskId);
  const enter=phase=>send("task.action",{taskId,phase,inputs:visualAnswer(live.snapshot(id).tasks.find(t=>t.id===taskId).challenge)});
  go(ticket().stop);
  send("task.claim",{taskId,visual:true});
  assert.equal(ticket().context.unitCents,undefined);
  const spoken=ticket().challenge.conversation;
  assert.ok(spoken.withSide && spoken.speaker.seat);
  const side=spoken.menu.find(i=>i.id==="fries");
  assert.ok(spoken.line.toLowerCase().includes(side.label.toLowerCase()));
  assert.throws(()=>enter(0),/POS terminal/);
  const heardAt=Date.now();
  assert.ok(send("task.action",{taskId,phase:0,deferOrder:true}).deferredOrder);
  assert.equal(ticket().challenge.conversation.speaker.seat,spoken.speaker.seat);
  assert.deepEqual(posHistory(db,id),[]);
  go(ticket().stop);
  const entered=enter(0);
  assert.ok(entered.success && entered.completed);
  const lines=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json);
  assert.deepEqual(lines.map(step=>step.order.totalCents),[request.unitCents]);
  assert.ok(lines[0].order.modifier.includes(side.label));
  const fired=live.snapshot(id).tasks.filter(t=>t.partyId===party && t.context.reorderStage);
  assert.equal(fired.length,1);
  assert.ok(["prep","cook"].includes(fired[0].context.reorderStage));
  assert.equal(fired[0].context.orderedAt,heardAt);
  assert.equal(fired[0].context.quantity,1);
  assert.equal(fired[0].context.orderSide,side.label);
});

test("handheld entry can switch to notes partway through a ticket and resume at a terminal",t=>{
  const {id,db,house,account,job,live,tick,play,go,send}=shift(t,"chef");
  setMenu(db,house,account.characterId,{mains:["house"],sides:["fries","salad"],drinks:["soda"],variations:{},prices:{house:0,soda:0},bulk:false,starters:[],desserts:[]});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,2);
  // Force two diners on one kitchen tray to request different sides.
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,
    '$.trays[0].places[0].side','fries','$.trays[0].places[1].side','salad') WHERE party_id=?`).run(party);
  play("host-busser-arrival-dialogue",party);
  const order="server-seat-order",taskId=live.createTask(id,order,party,null,{});
  const act=phase=>send("task.action",{taskId,phase,inputs:visualAnswer(live.snapshot(id).tasks.find(t=>t.id===taskId).challenge)});
  go(job(order,party).stop);
  send("task.claim",{taskId,visual:true});
  assert.throws(()=>act(0),/POS terminal/);
  db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(house,TABLET_SKU);
  const first=job(order,party).challenge.conversation;
  assert.ok(first.withSide && first.line.toLowerCase().includes("fries"));
  assert.ok(act(0).success);
  const second=job(order,party).challenge.conversation;
  assert.ok(second.withSide && second.line.toLowerCase().includes("side salad"));
  assert.notEqual(first.speaker.seat,second.speaker.seat);
  assert.equal(posHistory(db,id).length,1);
  assert.ok(send("task.action",{taskId,phase:1,deferOrder:true}).deferredOrder);
  assert.equal(job(order,party).phaseIndex,1);
  const saved=job(order,party).challenge.conversation;
  assert.deepEqual(saved.courseSeats,[second.speaker.seat]);
  assert.ok(saved.courseLast && saved.courseLine===0);
  assert.ok(job(order,party).stop.objectIds.length);
  db.prepare("UPDATE handheld_pos SET paid_until=?,auto_renew=0 WHERE restaurant_id=?").run(Date.now()-1000,house);
  assert.throws(()=>act(1),/POS terminal/);
  go(job(order,party).stop);
  const item=saved.menu.find(row=>row.id==="house"),side=saved.menu.find(row=>row.id==="salad");
  const lines=[{seat:second.speaker.seat,inputs:["house",item.modifiers.length?0:-1,-1,"salad",side.modifiers.length?0:-1]}];
  assert.ok(send("task.action",{taskId,phase:1,tableNumber:Number(saved.table.slice(1)),courseLines:lines}).courseSent);
  const history=posHistory(db,id);
  assert.deepEqual(history.map(row=>row.quantity),[1,1]);
  assert.match(history[0].modifier,/Fries/);
  assert.match(history[1].modifier,/Side salad/);
  const tray=job("cook-knife-prep",party);
  assert.equal(tray.context.orderSide,"Fries");
  assert.equal(tray.context.secondSide,"Side salad");
});

for(const deferred of [false,true]){
  test(`eye contact on ${deferred?"notes entered at the POS":"a handheld order"} is scored per speaker during the original line`,t=>{
    const {id,db,house,account,job,live,tick,play,go,send,wait}=shift(t,"chef");
    setMenu(db,house,account.characterId,{mains:["house"],sides:["fries"],drinks:["soda"],bulk:false,starters:[],desserts:[]});
    if(!deferred)db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(house,TABLET_SKU);
    db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
    tick(PREP_MS);
    db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
    const party=live.createParty(id,"npc",null,2);
    play("host-busser-arrival-dialogue",party);
    const activity="server-seat-order",taskId=live.createTask(id,activity,party,null,{});
    const ticket=()=>job(activity,party);
    const enter=(phase,eyeContactMs)=>{
      const raw=live.snapshot(id).tasks.find(row=>row.id===taskId);
      return send("task.action",{taskId,phase,inputs:visualAnswer(raw.challenge),eyeContactMs});
    };
    go(ticket().stop);
    send("task.claim",{taskId,visual:true});
    assert.equal(ticket().phaseCount,2);
    const scores=[];
    for(const phase of [0,1]){
      const {readMs,line,seen}=ticket().challenge.conversation;
      assert.ok(line && !seen && readMs>0);
      if(deferred){
        wait(readMs);
        const result=send("task.action",{taskId,phase,deferOrder:true,eyeContactMs:phase?0:Math.round(readMs*.6)});
        assert.equal(result.noted,true);
      }else{
        // An impossible report earns at most elapsed time, capped at the end of this line.
        wait(phase?readMs+500:Math.round(readMs*.4));
        const result=enter(phase,2*readMs);
        assert.ok(result.success);
        scores.push(result.eyeContactPercent??0);
      }
    }
    if(deferred){
      assert.deepEqual(posHistory(db,id),[]);
      go(ticket().stop);
      for(const phase of [0,1]){
        assert.equal(ticket().challenge.conversation.line,"");
        wait(5000);
        // Terminal time cannot add to or overwrite the original speaker's score.
        const result=enter(phase,phase?60000:0);
        assert.ok(result.success);
        scores.push(result.eyeContactPercent??0);
      }
    }
    assert.deepEqual(scores,deferred?[6,0]:[4,10]);
    const history=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json);
    assert.deepEqual(history.map(row=>row.eyeContactPercent??0),scores);
    assert.equal(posHistory(db,id).length,2);
  });
}

test("hear the entire ticket before entering the main and side at the same terminal",t=>{
  const {id,db,house,account,view,job,live,tick,play,go,send,wait}=shift(t,"chef");
  setMenu(db,house,account.characterId,{mains:["house"],sides:["fries","potatoes"],drinks:["soda"],bulk:false,starters:["garden"],desserts:["cake"]});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,1);
  play("host-busser-arrival-dialogue",party);
  // A menu change during service must not rewrite this table's choices.
  setMenu(db,house,account.characterId,{mains:["house"],sides:["salad"],drinks:["lime"],bulk:false,starters:[],desserts:[]});
  const activity="server-seat-order",taskId=live.createTask(id,activity,party,null,{});
  const ticket=()=>job(activity,party);
  const submit=opts=>send("task.action",{taskId,phase:0,...opts});
  go(ticket().stop);
  send("task.claim",{taskId,visual:true});
  const {conversation:line,sequence}=live.snapshot(id).tasks.find(t=>t.id===taskId).challenge;
  const meal=line.menu.find(row=>row.id==="house");
  const detail=meal.modifiers.indexOf(line.modifiers[sequence[1]]??"As served");
  const sides=line.menu.filter(row=>row.category==="sides"),side=sides[sequence[3]],other=sides[1-sequence[3]];
  const request={inputs:["house",detail,-1,side.id,sequence[4]],tableNumber:Number(line.table.slice(1))};
  assert.deepEqual(line.menu.map(row=>row.id),["soda","garden","house","fries","potatoes","cake"]);
  assert.ok(line.withSide && !line.seen && line.line.toLowerCase().includes(side.label.toLowerCase()));
  const mood=()=>db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(party).satisfaction;
  const before=mood(),due=ticket().dueAt;
  for(let i=1;i<=2;i++){
    const repeat=submit({repeatOrder:true});
    assert.ok(repeat.repeatedOrder);
    assert.equal(repeat.taskId,taskId);
    assert.equal(repeat.phase,0);
    assert.equal(repeat.conversation.line,line.line);
    assert.equal(repeat.conversation.laughAtMs,0);
    assert.equal(mood(),before-2*i);
    assert.equal(ticket().dueAt,due);
  }
  assert.throws(()=>submit(request),/POS terminal/);
  const listened=submit({deferOrder:true});
  assert.equal(listened.nextPhaseIndex,null);
  assert.ok(listened.deferredOrder && !listened.challenge);
  const written=ticket();
  assert.equal(written.phaseIndex,0);
  assert.equal(written.actionCount,0);
  assert.ok(written.context.deferredOrder && written.challenge.conversation.seen);
  assert.equal(written.challenge.conversation.line,"");
  assert.deepEqual(written.stop.objectIds,view().layout.pos.terminalIds);
  assert.throws(()=>submit(request),/POS terminal/);
  go(written.stop);
  assert.throws(()=>submit({inputs:["unlisted",0,-1]}),/menu/);
  assert.throws(()=>submit({inputs:["house",999,-1]}),/detail/);
  assert.throws(()=>submit({inputs:["house",detail,-1]}),/side/);
  assert.throws(()=>submit({inputs:["house",detail,-1,"soda",0]}),/side/);
  assert.throws(()=>submit({inputs:["house",detail,-1,side.id,999]}),/side/);
  assert.throws(()=>submit({deferOrder:true}),/notes/);
  assert.throws(()=>submit({repeatOrder:true}),/guest/);
  assert.equal(mood(),before-5,"one contact and two requests to repeat");
  assert.equal(view().posHistory,undefined,"the terminal receives only current checks");
  assert.deepEqual(view().posChecks.flatMap(c=>c.lines),[],"a repeat, deferred ticket and invalid attempts are not orders");
  wait(1000);
  const wrong=submit({...request,inputs:["house",detail,-1,other.id,other.modifiers.length?0:-1]});
  assert.equal(wrong.success,false,"a valid but incorrect side needs a guest correction");
  assert.equal(wrong.guestMistake.kind,"order");
  const tableObjectId=view().parties.find(p=>p.id===party).tableObjectId;
  const dressing=side.modifiers[sequence[4]];
  const modifier=[line.modifiers[sequence[1]],side.label,dressing==="As served"?"":dressing].filter(Boolean).join(" · ");
  const main={tableObjectId,label:meal.label,quantity:1,orderedAt:Date.now(),modifier,seat:line.speaker.seat};
  assert.deepEqual(posHistory(db,id),[main],"one entry includes the corrected side from the original menu");
  assert.deepEqual(view().posChecks.flatMap(c=>c.lines.map(l=>l.modifier)),[modifier]);
  assert.equal(ticket(),undefined);
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),party);
  assert.deepEqual(posHistory(db,id),[],"a new party should not see the previous party's orders");
});

test("an NPC greeting records one glass per diner without exposing the upcoming meal",t=>{
  const {id,db,live,house,view,tick,play}=shift(t);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,2);
  db.prepare(`UPDATE parties SET traits_json='["quiet"]' WHERE id=?`).run(party);
  play("host-busser-arrival-dialogue",party);
  const table=view().parties.find(p=>p.id===party);
  const greeting=()=>db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='server-contextual-greeting'").get(party);
  assert.deepEqual(posHistory(db,id),[]);
  assert.equal(JSON.parse(greeting().context_json).drinkReadyAt,Date.now());
  assert.equal(view().tasks.find(t=>t.id===greeting().id).context.drinkReady,true);
  live.finishNpcWork(greeting(),house,view().layout.furnitureEffects,6);
  const entries=posHistory(db,id);
  assert.equal(entries.length,2);
  assert.equal(entries[0].orderedAt,Date.now());
  assert.equal(entries[0].tableObjectId,table.tableObjectId);
  assert.ok(entries[0].label);
  assert.ok(entries.every(entry=>entry.quantity===1));
  assert.deepEqual(posHistory(db,"another-shift"),[]);
});

test("walk the guests over, allow careless piles one at a time, resume at the same table",t=>{
  const {id,db,live,job,tick,go,send}=shift(t,"host-busser");
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,2),activity="host-busser-arrival-dialogue";
  const ticket=()=>job(activity,party),taskId=ticket().id;
  const act=(escort,options={})=>send("task.action",{taskId,phase:0,escort,...options});
  go(ticket().stop);
  send("task.claim",{taskId,visual:true});
  const choice=ticket().challenge.seating.choices.at(-1);
  assert.throws(()=>act("menu",{inputs:[0,1]}),/walk the party/);
  assert.equal(act("lead",{tableCode:choice.code}).table,choice.table);
  assert.equal(ticket().stop.label,"the table");
  go(ticket().stop);
  assert.ok(act("seat").seatingNow);
  assert.ok(act("menu",{inputs:[0,350,50,false]}).menuPlaced);
  send("task.release",{taskId});
  send("task.claim",{taskId,visual:true});
  assert.equal(ticket().context.escort.menus.length,1);
  assert.throws(()=>act("menu",{inputs:[0,350,50,false]}),/unserved/);
  const mood=()=>db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(party).satisfaction;
  const before=mood();
  const last=act("menu",{inputs:[1,-350,-50,false]});
  assert.ok(last.completed && !last.success && last.score<55);
  assert.ok(mood()<before);
  assert.ok(job("server-contextual-greeting",party));
});

for(const handoff of ["employee","NPC"])test("greeting "+(handoff==="employee"?"immediately":"after reading")+" preserves the drink window and tip through "+handoff+" POS entry",t=>{
  const {id,db,live,job,play,tick,wait,go,send,account,house,pos}=shift(t);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,2);
  db.prepare("UPDATE parties SET traits_json=? WHERE id=?").run(JSON.stringify([handoff==="employee"?"quiet":"menu-curious"]),party);
  play("host-busser-arrival-dialogue",party);
  const greeting="server-contextual-greeting",ticket=job(greeting,party),taskId=ticket.id;
  go(ticket.stop);
  assert.equal(ticket.context.drinkReady,handoff==="employee");
  if(handoff==="NPC")wait(ticket.createdAt+120_000-Date.now());
  assert.equal(job(greeting,party).context.drinkReady,true);
  send("task.claim",{taskId,visual:true});
  const hello=job(greeting,party).challenge;
  assert.equal(hello.conversation.part,"tone");
  const result=send("task.action",{taskId,phase:0,inputs:visualAnswer(hello)});
  assert.equal(result.nextPhaseIndex,1);
  const drinks=job(greeting,party);
  assert.equal(drinks.challenge.conversation.part,"drink");
  const mood=()=>db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(party).satisfaction;
  const before=mood();
  send("task.release",{taskId});
  assert.equal(mood(),before-4);
  send("task.claim",{taskId,visual:true});
  assert.equal(drinks.dueAt,Date.now()+(ticket.dueAt-ticket.createdAt));
  assert.equal(send("task.action",{taskId,phase:1,deferOrder:true}).challenge.conversation.speaker.seat,2);
  assert.ok(send("task.action",{taskId,phase:2,deferOrder:true}).deferredOrder);
  send("task.release",{taskId});
  assert.equal(mood(),before-4,"handing off completed notes doesn't interrupt the guest");
  if(handoff==="NPC"){
    live.finishNpcWork(db.prepare("SELECT * FROM service_tasks WHERE id=?").get(taskId),house,
      live.snapshot(id).layout.furnitureEffects,6,{slot:"server:1",name:"Helper"});
  }else{
    go(job(greeting,party).stop);
    const {account:helper}=signup(db,reg,{username:"OrderHelper",displayName:"Ticket Writer",email:"helper@test.invalid",password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),helper.characterId,house,"us-mid-atlantic","cook",Date.now());
    live.join(helper,id,{kind:"employee",roleId:"cook"});
    const terminal=pos();
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
      .run(terminal.x,terminal.y,id,helper.characterId);
    const assist=(type,payload)=>live.handleCommand(helper,{id:randomUUID(),shiftId:id,type,payload});
    assist("task.claim",{taskId,visual:true});
    const item=drinks.challenge.conversation.menu.find(m=>m.category==="drinks");
    const tableNumber=Number(drinks.challenge.conversation.table.slice(1));
    const courseLines=[1,2].map(seat=>({seat,inputs:[item.id,item.modifiers.length?0:-1,-1]}));
    assert.ok(assist("task.action",{taskId,phase:1,tableNumber,courseLines}).completed);
  }
  const visits=db.prepare("SELECT count(*) visits FROM review_evidence WHERE party_id=? AND id LIKE 'contact:%'").get(party);
  assert.equal(visits.visits,1,"a terminal operator did not visit the table");
  assert.equal(tipRecipient(db,party).workerId,account.characterId);
  assert.equal(posHistory(db,id).length,2);
});

test("on a joined table, drinks travel from the bar, mixed sides from the pass and empties to the dish pit",t=>{
  const {id,db,house,account,live,view,go,send,job,tick,play}=shift(t,"chef");
  // Both temperature and per-seat extras split a round into separate
  // preparations. This carry test needs sixteen identical plain colas.
  setMenu(db,house,account.characterId,{mains:["house"],sides:["fries","salad"],drinks:["soda"],variations:{soda:"cola"},
    bulk:false,starters:[],desserts:[]});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  tick(PREP_MS);
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
  const party=live.createParty(id,"npc",null,16);
  assert.ok(party);
  db.prepare(`UPDATE parties SET special_guest='regular',traits_json='["menu-curious"]' WHERE id=?`).run(party);
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(json_remove(guest_voice,'$.npcDrinks'),'$.trays[0].places[0].side','fries',
    '$.trays[0].places[1].side','salad') WHERE party_id=?`).run(party);
  play("host-busser-arrival-dialogue",party);
  assert.ok(view().layout.tableSlides.length);
  const greeting="server-contextual-greeting",seatTime=Date.now(),ticket=job(greeting,party);
  assert.ok(ticket.stop.tableIds.length>1);
  const state=view(),tables=state.hostStand.floorTables;
  assert.equal(new Set(tables.map(t=>t.label)).size,tables.length);
  assert.ok(tables.some(t=>!t.held && !t.partyId),"include empty tables in the plan");
  const members=state.parties.find(p=>p.id===party).tables;
  assert.equal(tables.filter(t=>t.held && t.partyId===party).length,members.length);
  for(const member of members)
    assert.equal(tables.find(t=>t.tableObjectId===member.tableObjectId).label,member.label);
  assert.ok(Object.values(view().layout.interactionPoints).every(points=>points.length),"joining leaves all stations accessible");
  assert.equal(ticket.context.drinkReady,false);
  assert.equal(ticket.context.drinkReadyAt,undefined);
  const hello=play(greeting,party);
  assert.ok(hello.waitingForDrinks && !hello.completed);
  assert.equal(hello.growth,undefined);
  const paused=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(ticket.id);
  assert.equal(paused.state,"dining");
  assert.equal(paused.claimed_by_character_id,null);
  assert.equal(paused.action_count,1);
  assert.ok(paused.created_at-seatTime>=60_000 && paused.created_at-seatTime<=120_000);
  send("floor.check",{spotId:party});
  assert.match(view().checkResult.message,/still reading/i);
  tick(paused.created_at-Date.now()-1);
  assert.equal(job(greeting,party),undefined);
  assert.equal(job("server-beverage-discovery",party),undefined);
  assert.throws(()=>send("task.claim",{taskId:ticket.id,visual:true}),/still reading/);
  tick(1);
  const order=job(greeting,party);
  assert.equal(order.id,ticket.id);
  assert.equal(order.phaseIndex,1);
  assert.equal(order.context.drinkReady,true);
  assert.ok(order.dueAt-order.createdAt>=120_000,"the party gets enough time for all speakers");
  send("floor.check",{spotId:party});
  assert.match(view().checkResult.message,/order drinks/i);
  send("task.claim",{taskId:order.id,visual:true});
  const drinks=job(greeting,party).challenge;
  assert.equal(drinks.conversation.part,"drink");
  assert.ok(drinks.conversation.line && drinks.conversation.tone && !drinks.conversation.seen);
  assert.equal(order.phaseCount,17);
  for(let phase=1;phase<=16;phase++){
    assert.equal(job(greeting,party).challenge.conversation.speaker.seat,phase);
    const heard=send("task.action",{taskId:order.id,phase,deferOrder:true});
    assert.equal(!!heard.deferredOrder,phase===16);
  }
  go(job(greeting,party).stop);
  const soda=drinks.conversation.menu.find(row=>row.id==="soda");
  const courseLines=drinks.conversation.courseSeats.map(seat=>({seat,inputs:["soda",soda.modifiers.length?0:-1,-1]}));
  const tableNumber=Number(drinks.conversation.table.split("+")[0].slice(1));
  assert.ok(send("task.action",{taskId:order.id,phase:1,courseLines,tableNumber}).completed);
  const round=db.prepare(`SELECT context_json FROM service_tasks WHERE party_id=?
    AND activity_id='server-beverage-discovery' ORDER BY rowid`).all(party);
  assert.deepEqual(round.map(row=>JSON.parse(row.context_json).drinkSeats),[[1,2,3,4,5,6,7,8],[9,10,11,12,13,14,15,16]]);
  play("server-beverage-discovery",party);
  const drink=job(delivery,party);
  assert.equal(drink.stop.label,"the drinks station");
  assert.equal(drink.context.drinkTray,8);
  assert.throws(()=>send("floor.pickup",{taskId:drink.id}),/tray/);
  send("floor.tray",{objectId:drink.stop.objectId,operation:"take",size:"small"});
  assert.throws(()=>send("task.claim",{taskId:drink.id,visual:true}),/small tray holds 4 drinks/);
  send("floor.tray",{objectId:drink.stop.objectId,operation:"return"});
  const pass=workStop(view().layout,reg,"inspect",{},0);
  go(pass);
  send("floor.tray",{objectId:pass.objectId,operation:"take",size:"large"});
  go(drink.stop);
  const loaded=send("task.claim",{taskId:drink.id,visual:true});
  assert.ok(loaded.challenge.balance);
  send("task.action",{taskId:drink.id,phase:0,inputs:visualAnswer(loaded.challenge)});
  assert.equal(job(delivery,party).stop.label,"the table");
  assert.throws(()=>send("task.claim",{taskId:drink.id,visual:true}),/Walk to the table/);
  play(delivery,party);

  // Stage plated food and used appetizer dishes, leaving carrying,
  // collision and every claim and action to the production command path.
  db.prepare("UPDATE parties SET unbussed_covers=2 WHERE id=?").run(party);
  live.createTask(id,"chef-plate-inspection",party,null,{menuId:"house",course:2,courses:2,part:"main",
    dinnerTray:1,quantity:2,tomato:false,targetSeconds:900,orderedAt:Date.now()});
  const applianceId=view().layout.objects.find(o=>o.definitionId==="range").id;
  const fries=makeSide(db,reg,id,"npc:cook",{action:"start",sideId:"fries",count:1,applianceId,position:1},Date.now()-180_000);
  makeSide(db,reg,id,"npc:cook",{action:"finish",id:fries.id},Date.now());
  makeSide(db,reg,id,"npc:chef",{action:"prep",sideId:"salad",count:1},Date.now()-35_000);
  play("chef-plate-inspection",party);
  const tray=job(delivery,party);
  assert.equal(tray.stop.label,"the pass");
  const taskId=tray.id;
  send("task.claim",{taskId,visual:true});
  const challenge=()=>live.snapshot(id).tasks.find(r=>r.id===taskId).challenge;
  assert.deepEqual(challenge().parts.map(item=>item.side),["Fries","Side salad"]);
  assert.equal(send("task.action",{taskId,phase:0,inputs:visualAnswer(challenge())}).completed,false);
  const carrying=job(delivery,party);
  assert.equal(carrying.stop.label,"the table");
  const drop={taskId,phase:1,inputs:visualAnswer(challenge())};
  assert.throws(()=>send("task.action",drop),/Walk to the table/);
  go(carrying.stop);
  assert.equal(send("task.action",drop).completed,true);
  const before=view().cleanup.dishes;
  assert.deepEqual(job(PREBUS).stop,carrying.stop);
  go(tray.stop);
  send("floor.tray",{objectId:tray.stop.objectId,operation:"return"});
  assert.equal(play(PREBUS).bussed,4);
  assert.equal(view().cleanup.dishes,before);
  assert.throws(()=>send("floor.unload"),/Walk to the dish pit/);
  go(workStop(view().layout,reg,"scrub",{},0));
  assert.equal(send("floor.unload").pieces,4);
  assert.equal(view().cleanup.dishes,before+4);
});

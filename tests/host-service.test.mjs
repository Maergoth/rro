import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant,getLayout,moveObject,placeObject} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {healthCare} from "../dist/server/health-care.js";
import {guestQuestion} from "../dist/server/host-hospitality.js";
import {crewCues} from "../dist/server/crew-requests.js";
import {setMenu} from "../dist/server/menu.js";
import {availableMains,orderProteins} from "../dist/server/protein-stock.js";
import {visualAnswer,pourTime} from "./visual-inputs.mjs";
import {applyPreferences,dinnerTrays,newPreferences} from "../dist/server/table-conversation.js";
import {useStation,inUse} from "../dist/server/sanitation.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {ITEM_WAIT_MS} from "../dist/server/order-refusals.js";
import {freeTables,checkSpots,walkPath,restroomAccessible,accessibleStalls} from "../dist/server/floor-visits.js";
import {restroomTick} from "../dist/server/guest-restroom.js";
import {carriedDishes,dropDishes,partyTables,tableGroups,giveMenu,walkInPartySize,PREBUS} from "../dist/server/host-service.js";
import {makeSide,sideStatus} from "../dist/server/side-batches.js";
import {busTable} from "../dist/server/cleanup.js";
import {visualChallenge,judgeStep,groupedChecks} from "../dist/server/visual-tasks.js";

const reg=loadContent();

test("one menu per drag, with independent reach and seat timing even when served out of order",()=>{
  const score=(drops)=>{
    const escort={table:"T1",ledAt:0,sittingAt:[3500,4800],menus:[]};
    assert.equal(giveMenu(escort,...drops[0]),undefined);
    return giveMenu(escort,...drops[1]);
  };
  const rightOnTime=score([[[1,-30,60,true],5000],[[0,0,0,true],5800]]);
  const impatient=score([[[1,-30,60,true],200],[[0,0,0,true],300]]);
  const catchingUp=score([[[0,60,0,false],3900],[[1,40,0,false],4900]]);
  const pooled=score([[[1,500,110,true],5000],[[0,-500,110,true],5700]]);
  const late=score([[[0,0,0,true],29000],[[1,0,0,true],30000]]);
  assert.equal(rightOnTime.success,true);
  assert.equal(rightOnTime.modifier,8);
  for(const miss of [impatient,catchingUp,pooled,late]){
    assert.equal(miss.success,false);
    assert.ok(miss.modifier<rightOnTime.modifier-20);
  }
});
const large=16;
function house(t,walking=false,{items=[{protein:"patty",portions:25}],secondRange=false,npcHost=false}={}){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  t.mock.method(Math,"random",()=>.8);
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,walking);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"LeadHost",displayName:"Lead Host",email:"host@example.invalid",password:randomUUID()});
  const restaurant=foundRestaurant(db,reg,account,{name:"Two Tables",regionId:"us-mid-atlantic",finance:true}).id;
  if(npcHost)db.prepare("UPDATE restaurants SET npc_staff=1 WHERE id=?").run(restaurant);
  // Face the prep counter across the kitchen aisle. Leave the service door clear.
  if(secondRange)placeObject(db,reg,account,restaurant,{definitionId:"range",x:21,y:7,rotation:180});
  setMenu(db,restaurant,account.characterId,{mains:["house"],drinks:["soda"],bulk:false,pricing:"standard"});
  const shiftId=live.openShift(restaurant,account,1).id;
  live.join(account,shiftId,{kind:"employee",roleId:npcHost?"manager":"host-busser"});
  orderProteins(db,restaurant,account.characterId,{requestId:randomUUID(),firstOrder:true,items});
  const send=(type,payload)=>live.handleCommand(account,{id:randomUUID(),shiftId,type,payload});
  const cap=n=>db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?").run(n,shiftId);
  cap(0);
  t.mock.timers.tick(PREP_MS);
  live.heartbeat(account,shiftId);
  live.tick();
  cap(8);
  const view=()=>live.snapshot(shiftId);
  const layout=getLayout(db,reg,restaurant,false);
  const open=()=>freeTables(db,shiftId,layout,reg.furnitureById);
  assert.equal(view().parties.length,0);
  const add=size=>{
    const id=live.createParty(shiftId,"npc",null,size);
    if(id){
      db.prepare("UPDATE parties SET special_guest='regular' WHERE id=?").run(id);
      // Friends have no hidden profile. When normalizing a random visit
      // to an ordinary party, seed the missing rows and fix sensitivity.
      const diner=db.prepare("INSERT OR REPLACE INTO guest_standards(party_id,seat,standards,attention_roll) VALUES(?,?,50,99)");
      for(let seat=1;seat<=size;seat++)diner.run(id,seat);
    }
    return id;
  };
  const claim=(id,activity="host-busser-arrival-dialogue")=>{
    const item=view().tasks.find(q=>q.partyId===id && q.activityId===activity);
    assert.ok(item,"expected "+activity);
    send("task.claim",{taskId:item.id,visual:true});
    const board=view().tasks.find(q=>q.id===item.id).challenge;
    const act=(inputs=board.sequence)=>send("task.action",{taskId:item.id,phase:0,inputs});
    return {board,act};
  };
  const walk=to=>{
    if(typeof to==="string"){
      const floor=view().layout;
      const station=floor.objects.find(o=>o.definitionId===to);
      to=floor.interactionPoints[station.id][0];
    }
    const from=db.prepare("SELECT position_x x,position_y y FROM shift_presences WHERE service_shift_id=? AND character_id=?").get(shiftId,account.characterId);
    const route=walkPath(from,to,layout.width,layout.height,live.canTraverse.bind(live,restaurant));
    assert.ok(route,"physical path to "+JSON.stringify(to));
    for(const p of route)db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
      .run(p.x,p.y,shiftId,account.characterId);
  };
  return {live,db,restaurant,shiftId,account,cap,open,view,add,claim,layout,walk,send};
}

test("live menu handoffs apply Luck and host safety once per failed party, without turning a miss into a success",t=>{
  const {db,view,add,claim,walk,send,account}=house(t,true);
  const place=(chance,onTime)=>{
    const id=add(2);
    walk("host-stand");
    const {board}=claim(id);
    const taskId=view().tasks.find(row=>row.partyId===id).id;
    const context=db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(taskId);
    assert.equal(JSON.parse(context.context_json).visualSafety,chance);
    const host=(escort,data={})=>send("task.action",{taskId,phase:0,escort,...data});
    host("lead",{tableCode:board.seating.choices[0].code});
    walk(checkSpots(view(),reg.furnitureById).find(s=>s.id===id));
    host("seat");
    if(onTime)t.mock.timers.tick(5000);
    assert.ok(host("menu",{inputs:[0,0,0,onTime]}).menuPlaced);
    return host("menu",{inputs:[1,0,0,onTime]});
  };
  const miss=place(0,false);
  assert.equal(miss.success,false);
  assert.equal(miss.softened,false);
  assert.equal(miss.challengeModifier,-31);
  // Five extra Luck points, three Door Book ranks and two Fair Queue ranks.
  db.prepare("UPDATE character_attributes SET value=10 WHERE character_id=? AND attribute_id='luck'").run(account.characterId);
  const learn=db.prepare("INSERT INTO action_perks VALUES(?,?,?)");
  learn.run(account.characterId,"host-busser-fundamental-1",3);
  learn.run(account.characterId,"host-busser-door-5",2);
  const saved=place(100,false);
  assert.equal(saved.success,false);
  assert.equal(saved.softened,true);
  assert.equal(saved.challengeModifier,Math.floor(miss.challengeModifier/2));
  assert.equal(saved.outcome,miss.outcome+" · penalty halved");
  assert.equal(saved.guestMistake.kind,"seating");
  const good=place(100,true);
  assert.equal(good.success,true);
  assert.equal(good.softened,false);
  assert.equal(good.challengeModifier,8);
});

test("a drink requested with food goes through order, pour and delivery once, in parallel with dinner",t=>{
  const {live,db,layout,restaurant,add}=house(t,true);
  const id=add(3);
  const rounds=[{course:"main",seat:1,slot:"soda"}];
  db.prepare("UPDATE parties SET state='ordering',service_phase='server-seat-order' WHERE id=?").run(id);
  db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan.rounds',json(?)) WHERE party_id=?")
    .run(JSON.stringify(rounds),id);
  live.advanceParty(id,"server-seat-order",{part:"main",orderedAt:Date.now()});
  const open=()=>db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND state='open' AND json_extract(context_json,'$.earlyRefill')=1").all(id);
  const phase=()=>db.prepare("SELECT service_phase FROM parties WHERE id=?").get(id).service_phase;
  const cooking=phase();
  assert.notEqual(cooking,"server-seat-order");
  for(const step of ["server-seat-order","server-beverage-discovery","server-delivery-seat-match"]){
    const rows=open();
    assert.equal(rows.length,1,step);
    const [task]=rows;
    assert.equal(task.activity_id,step);
    const context=JSON.parse(task.context_json);
    assert.equal(context.refillSeat,1);
    if(step==="server-seat-order")assert.equal(context.withCourse,"main");
    if(context.drinkOnly)assert.deepEqual(context.seatPlan.targets,[2]);
    live.finishNpcWork(task,restaurant,layout.furnitureEffects,6);
    assert.equal(phase(),cooking);
  }
  assert.equal(open().length,0);
  assert.deepEqual(JSON.parse(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(id).guest_voice).plan.rounds,[]);
});

test("a floor check offers one low guest a refill without moving the meal forward",t=>{
  const {live,db,shiftId,view,add,send,walk,layout,account,restaurant}=house(t,true);
  const id=add(3);
  const complete=task=>live.finishNpcWork(db.prepare("SELECT * FROM service_tasks WHERE id=?").get(task),
    restaurant,layout.furnitureEffects,6);
  const glass=live.createTask(shiftId,"server-delivery-seat-match",id,null,{drinkOnly:true,drinkId:"soda",quantity:1});
  db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),glass);
  db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan.refill','soda','$.plan.refillSeats',json('[0,1,2]')) WHERE party_id=?").run(id);
  db.prepare("UPDATE parties SET state='ordering',service_phase='cook-heat-control' WHERE id=?").run(id);
  walk(checkSpots(view(),reg.furnitureById).find(s=>s.id===id));
  const check=()=>{
    send("floor.check",{spotId:id});
    return live.view(view(),account.characterId).checkResult;
  };
  const party=()=>view().parties.find(p=>p.id===id);
  const before=party().servedDrinks;
  assert.equal(before.length,3);
  assert.equal(check().taskId,undefined);
  const ms=before.map(g=>g.emptyAt-g.servedAt),fastest=Math.min(...ms),seat=ms.indexOf(fastest);
  t.mock.timers.tick(Math.ceil(fastest*.5)-1);
  assert.equal(check().taskId,undefined,"just over half");
  t.mock.timers.tick(1);
  const reply=check();
  assert.ok(reply.taskId,reply.message);
  assert.equal(check().taskId,reply.taskId);
  const next=()=>db.prepare(`SELECT id,activity_id,context_json FROM service_tasks WHERE party_id=?
    AND state='open' AND json_extract(context_json,'$.earlyRefill')=1`).all(id);
  for(const stage of ["server-seat-order","server-beverage-discovery","server-delivery-seat-match"]){
    const rows=next();
    assert.equal(rows.length,1);
    assert.equal(rows[0].activity_id,stage);
    const c=JSON.parse(rows[0].context_json);
    assert.equal(c.refillSeat,seat);
    if(c.drinkOnly)assert.deepEqual(c.seatPlan.targets,[seat+1]);
    assert.deepEqual(party().servedDrinks,before,"a pour is not a delivery");
    complete(rows[0].id);
  }
  const after=party().servedDrinks;
  assert.equal(after[seat].servedAt,Date.now());
  for(let i=0;i<3;i++)if(i!==seat)assert.deepEqual(after[i],before[i]);
  assert.equal(party().servicePhase,"cook-heat-control");
  assert.equal(check().taskId,undefined);
  assert.deepEqual(next(),[]);
  t.mock.timers.tick(Math.ceil(Math.max(...ms)*.5));
  const another=check();
  assert.ok(another.taskId,"the remaining guests accept together");
  assert.equal(next().length,1);
  const grouped=JSON.parse(next()[0].context_json);
  const ready=[0,1,2].filter(i=>i!==seat);
  assert.deepEqual(grouped.refillSeats,ready);
  assert.equal(check().taskId,another.taskId);
  complete(another.taskId);
  assert.deepEqual(next().map(t=>JSON.parse(t.context_json).refillSeat).sort(),ready);
  for(const drink of next())complete(drink.id);
  for(const tray of next())complete(tray.id);
  assert.equal(check().taskId,undefined);
  assert.equal(party().servicePhase,"cook-heat-control");
});

test("restroom visits are staggered and charge the basin and supplies exactly once per actual visit",t=>{
  const {live,db,shiftId,view,add,layout,restaurant}=house(t,true);
  const id=add(2),now=Date.now();
  db.prepare("UPDATE parties SET state='ordering',service_phase='cook-heat-control' WHERE id=?").run(id);
  for(const seat of [0,1])db.prepare("INSERT INTO guest_restroom(party_id,seat,due_at) VALUES (?,?,?)").run(id,seat,now+1);
  let checks=0;
  const tick=(time,access=true)=>restroomTick(db,shiftId,restaurant,now+time,
    ()=>{checks++;return access && restroomAccessible(layout,reg.furnitureById)},live.offerWipe(shiftId),()=>assert.fail("unexpected clog"));
  const uses=()=>db.prepare("SELECT uses FROM station_soil WHERE restaurant_id=? AND station LIKE 'restroom%'").all(restaurant).map(r=>r.uses);
  assert.ok(!tick(0));
  assert.ok(!tick(1,false));
  assert.ok(tick(2));
  assert.equal(view().layout.restroomTrip.seat,1);
  assert.ok(!tick(40_000));
  assert.deepEqual(uses(),[]);
  assert.ok(tick(42_002));
  assert.ok(!tick(42_003));
  assert.ok(!tick(62_000));
  assert.equal(checks,2,"a queue at an occupied single stall should not rebuild the floor");
  assert.deepEqual(uses(),[1,1]);
  assert.ok(tick(66_000));
  assert.equal(checks,3);
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(now+66_001,id);
  assert.ok(!tick(130_000));
  assert.deepEqual(uses(),[1,1]);
});

test("four reachable stalls support simultaneous trips and serve the next diner as one returns",t=>{
  const now=Date.UTC(2027,3,16,16);
  t.mock.timers.enable({apis:["Date"],now});
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const restaurant="rr-harbor-light",shift=live.openShift(restaurant,null).id;
  // Simulate a blocked stall on a private copy. Live floor cells are shared and frozen.
  const layout=structuredClone(getLayout(db,reg,restaurant,false)),access=()=>accessibleStalls(layout,reg.furnitureById);
  assert.deepEqual(access(),[0,1,2,3]);
  const stall=layout.restroom.stalls[1],tile=layout.cells.find(c=>c.x===stall.x&&c.y===stall.y);
  tile.walkable=0;
  assert.deepEqual(access(),[0,2,3]);
  tile.walkable=1;
  const party="visitors";
  db.prepare(`INSERT INTO parties(id,service_shift_id,size,state,service_phase,created_at)
    VALUES(?,?,5,'ordering','cook-heat-control',?)`).run(party,shift,now);
  for(let seat=0;seat<5;seat++)
    db.prepare("INSERT INTO guest_restroom(party_id,seat,due_at) VALUES (?,?,?)").run(party,seat,now);
  const tick=time=>{
    t.mock.timers.tick(now+time-Date.now());
    return restroomTick(db,shift,restaurant,Date.now(),access,live.offerWipe(shift),()=>assert.fail("unexpected clog"));
  };
  const uses=()=>db.prepare("SELECT uses FROM station_soil WHERE restaurant_id=? AND station LIKE 'restroom%'").all(restaurant).map(r=>r.uses);
  for(let i=0;i<4;i++)assert.ok(tick(i*1000));
  assert.ok(!tick(4000));
  const busy=live.snapshot(shift).layout;
  assert.deepEqual(busy.restroomTrips.map(t=>[t.seat,t.stallIndex]),[[0,0],[1,1],[2,2],[3,3]]);
  assert.deepEqual(busy.restroomTrip,busy.restroomTrips[0]);
  assert.ok(tick(45_000));
  assert.deepEqual(uses(),[4,4]);
  assert.ok(!tick(64_999));
  assert.ok(tick(65_000));
  assert.deepEqual(live.snapshot(shift).layout.restroomTrips.map(t=>[t.seat,t.stallIndex]),[[1,1],[2,2],[3,3],[4,0]]);
  assert.ok(tick(130_000));
  assert.ok(!tick(131_000));
  assert.deepEqual(uses(),[5,5]);
  const done=live.snapshot(shift).layout;
  assert.equal(done.restroomTrip,undefined);
  assert.deepEqual(done.restroomTrips,[]);
});

test("a full district or hall washroom waits for the returning diner before checking the floor again",t=>{
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  for(const [house,slots] of [["rr-junction",2],["rr-cascade",3]]){
    const shift=live.openShift(house,null).id,now=Date.now(),party=randomUUID();
    const layout=getLayout(db,reg,house,false);
    const access=()=>accessibleStalls(layout,reg.furnitureById);
    assert.equal(access().length,slots);
    db.prepare(`INSERT INTO parties(id,service_shift_id,size,state,service_phase,created_at)
      VALUES(?,?,?,'ordering','cook-heat-control',?)`).run(party,shift,slots+1,now);
    for(let seat=0;seat<=slots;seat++)
      db.prepare("INSERT INTO guest_restroom(party_id,seat,due_at) VALUES (?,?,?)").run(party,seat,now);
    const tick=(seconds,check)=>restroomTick(db,shift,house,now+seconds*1000,check,live.offerWipe(shift),()=>assert.fail("unexpected clog"));
    for(let i=0;i<slots;i++)assert.ok(tick(i,access));
    const full=()=>assert.fail("the full room rebuilt the floor");
    assert.ok(!tick(4,full));
    assert.ok(tick(50,full),"washing still charges the supplies");
    assert.ok(!tick(64,full));
    assert.ok(tick(65,access));
    assert.equal(db.prepare("SELECT stall_index FROM guest_restroom WHERE party_id=? AND seat=?").get(party,slots).stall_index,0);
  }
});

test("a party of 16 reserves connected tables, consumes every slot, occupies chairs and leaves together",t=>{
  const {db,view,shiftId,open,add,cap,claim,account,restaurant}=house(t);
  const empty=open().length;
  cap(3);
  assert.equal(add(large),null);
  cap(8);
  assert.equal(add(large+1),null);
  const id=add(large);
  assert.ok(id,"starter dining room should allow a large sitting");
  const party=view().parties[0],group=partyTables(db,id);
  assert.ok(group.length>=3);
  assert.equal(party.tableLabel,group.map(m=>m.label).join("+"));
  assert.deepEqual(party.tables,group);
  assert.equal(open().length,empty-group.length);
  assert.ok(checkSpots(view(),reg.furnitureById).some(s=>s.id===id));
  cap(3);
  assert.equal(add(1),null);
  for(const {tableObjectId} of group){
    assert.ok(inUse(db,shiftId,"chairs:"+tableObjectId));
    assert.throws(()=>moveObject(db,reg,account,restaurant,tableObjectId,{x:0,y:0,rotation:0}),/guests to leave/);
  }
  const dirty=group.at(-1);
  useStation(db,restaurant,"chairs:"+dirty.tableObjectId,()=>{},15,dirty.label);
  db.prepare("UPDATE guest_standards SET attention_roll=0 WHERE party_id=?").run(id);
  const {board,act}=claim(id);
  assert.equal(board.seating.guests,large);
  assert.ok(board.seating.choices[0].dirty);
  assert.ok(act([board.seating.choices[0].code,...board.sequence]).success);
  assert.equal(view().parties[0].servicePhase,"server-contextual-greeting");
  const {tableSlides,objects,collision}=view().layout;
  assert.ok(tableSlides.length>=2,"Aligned loose tables close the gap");
  for(const {id,x,y} of tableSlides){
    assert.ok(group.some(g=>g.tableObjectId===id));
    assert.ok(collision.boxes.some(b=>b[0]===x-.2 && b[1]===y-.2));
  }
  assert.ok(tableSlides.some(t=>objects.find(o=>o.id===t.id).y!==t.y));
  const offset=group.slice(0,-1).reduce((n,t)=>n+t.seats,0);
  const noticed=db.prepare("SELECT seat FROM guest_standards WHERE party_id=? AND chair_noticed=1 ORDER BY seat").all(id);
  assert.deepEqual(noticed.map(r=>r.seat),Array.from({length:large-offset},(_,i)=>offset+i+1));
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),id);
  assert.equal(open().length,empty);
  assert.deepEqual(view().layout.tableSlides,[]);
  assert.ok(group.every(t=>!inUse(db,shiftId,"chairs:"+t.tableObjectId)));
});

test("walk-ins favor couples, with one party of sixteen per ten thousand draws",()=>{
  const groups=Array.from({length:10000},(_,i)=>walkInPartySize((i+.5)/10000));
  assert.deepEqual(new Set(groups),new Set(Array.from({length:16},(_,i)=>i+1)));
  assert.equal(groups.filter(size=>size===2).length,3800);
  assert.equal(groups.filter(size=>size<=4).length,9150);
  assert.equal(groups.filter(size=>size===16).length,1);
});

for(const [size,secondRange,prepped,accept] of [
  [16,false,false,false],[16,true,false,true],[12,false,false,false],[12,false,true,true],
])test(`NPC meets ${size} at the stand and ${accept?"leads":"declines"} with ${secondRange?12:6} burners and ${prepped?"ready":"no"} sides`,t=>{
  const {live,db,shiftId,account,add,view}=house(t,true,{secondRange,npcHost:true});
  if(prepped){
    const side=sideStatus(db,shiftId).sideOrders.find(s=>s.hot);
    for(let n=0;n<3;n++){
      const pan=makeSide(db,reg,shiftId,account.characterId,{action:"start",sideId:side.sideId,count:4},Date.now());
      t.mock.timers.tick(side.seconds*1000);
      makeSide(db,reg,shiftId,account.characterId,{action:"finish",id:pan.id},Date.now());
    }
  }
  const party=add(size);
  assert.ok(party);
  const state=()=>db.prepare("SELECT state FROM parties WHERE id=?").get(party).state;
  let approached=false,led=false;
  for(let i=0;i<90 && state()==="waiting";i++){
    t.mock.timers.tick(1000);
    live.simulateNpc(shiftId,Date.now()-1000);
    const slot=view().dutySlots.find(s=>s.npc?.activityId==="host-busser-arrival-dialogue");
    if(!slot)continue;
    if(live.paths.at(shiftId,slot.id,"host-stand"))approached=true;
    if(slot.npc.leadingPartyId===party)led=true;
  }
  assert.ok(approached);
  assert.equal(led,accept);
  assert.notEqual(state(),"waiting");
  assert.equal(state()==="walked-out",!accept);
});

test("a human host can keep seating when the NPC line pauses without automatically filling the room",t=>{
  const {live,db,shiftId,restaurant,walk,send,claim,view,add}=house(t,true);
  db.prepare("UPDATE restaurants SET npc_staff=1 WHERE id=?").run(restaurant);
  db.prepare("UPDATE object_instances SET wear=100 WHERE definition_id='range' AND restaurant_id=?").run(restaurant);
  assert.equal(view().kitchen.capacity,0);
  const room=()=>live.roomForWalkIn(shiftId,restaurant,2,Date.now());
  assert.equal(room(),true);
  const id=add(2);
  assert.ok(id);
  assert.equal(room(),false);
  for(let i=0;i<55;i++){
    t.mock.timers.tick(1000);
    live.simulateNpc(shiftId,Date.now()-1000);
    view();
  }
  assert.equal(view().parties.find(p=>p.id===id).state,"waiting");
  walk("host-stand");
  const {board}=claim(id);
  const taskId=view().tasks.find(t=>t.partyId===id).id;
  assert.equal(send("task.action",{taskId,phase:0,escort:"lead",tableCode:board.seating.choices[0].code}).leading,true);
  assert.equal(room(),true);
});

test("a live host can turn away a 16-top at a six-burner house or lead it, but never reverse an escort",t=>{
  const {live,db,shiftId,restaurant,account,view,open,add,walk,send}=house(t,true);
  const player=()=>live.view(view(),account.characterId);
  const free=()=>open().map(table=>table.tableObjectId).sort();
  const stock=()=>availableMains(db,restaurant,shiftId,true).get("house");
  const progress=()=>db.prepare(`SELECT c.xp,
    (SELECT SUM(xp) FROM action_progress WHERE character_id=c.id) AS actions,
    (SELECT SUM(xp) FROM role_progress WHERE character_id=c.id) AS roles,
    (SELECT tenths FROM duty_xp WHERE character_id=c.id) AS fraction
    FROM characters c WHERE id=?`).get(account.characterId);
  const meet=id=>{
    assert.ok(id,"The human host decides whether to take the large party");
    walk("host-stand");
    const ticket=()=>player().tasks.find(r=>r.partyId===id && r.activityId==="host-busser-arrival-dialogue");
    const taskId=ticket().id;
    send("task.claim",{taskId,visual:true});
    const {seating}=ticket().challenge;
    assert.equal(seating.guests,large);
    assert.equal(seating.canDecline,true);
    return {taskId,seating,act:(escort,extra={})=>send("task.action",{taskId,phase:0,escort,...extra})};
  };
  assert.equal(view().kitchen.capacity,6);
  const tables=free(),portions=stock(),before=progress();
  const first=add(large),waiting=meet(first);
  assert.ok(free().length<tables.length);
  assert.equal(stock(),portions-large);
  assert.deepEqual(waiting.act("decline"),{
    taskId:waiting.taskId,completed:true,turnedAway:true,message:"Party turned away.",
  });
  assert.deepEqual(free(),tables);
  assert.equal(stock(),portions);
  assert.deepEqual(progress(),before);
  assert.ok(!view().parties.some(p=>p.id===first));
  assert.ok(!view().tasks.some(r=>r.partyId===first));
  assert.equal(db.prepare("SELECT 1 FROM service_tasks WHERE party_id=? AND activity_id='server-split-payment'").get(first),undefined);
  assert.equal(db.prepare("SELECT 1 FROM ledger_entries WHERE reference_type='party' AND reference_id=?").get(first),undefined);
  assert.equal(db.prepare("SELECT 1 FROM server_tips WHERE party_id=?").get(first),undefined);
  assert.equal(db.prepare("SELECT 1 FROM restaurant_reviews WHERE party_id=?").get(first),undefined);

  const second=add(large),accepted=meet(second);
  assert.equal(accepted.act("lead",{tableCode:accepted.seating.choices[0].code}).leading,true);
  // Test the escort rule from a legal position, not via a failed range check.
  walk(checkSpots(view(),reg.furnitureById).find(s=>s.id===second));
  assert.throws(()=>accepted.act("decline"),{status:409});
  const {escort}=accepted.act("seat");
  let result;
  for(const [seat,at] of escort.sittingAt.entries()){
    t.mock.timers.tick(at-Date.now());
    result=accepted.act("menu",{inputs:[seat,0,0,true]});
  }
  assert.equal(result.completed,true);
  assert.equal(result.success,true);
  assert.equal(view().parties.find(p=>p.id===second).servicePhase,"server-contextual-greeting");
});

test("a dinner of 16 speaks, cooks and delivers eight independent trays before the first check-back",t=>{
  const {live,db,shiftId,restaurant,view,add,account,send,walk,cap}=house(t,false,{secondRange:true});
  // One starter employee covers every role, taking real staff breaks in
  // the natural gaps between orders and the two waves of hot food.
  const care=(action="view")=>healthCare(db,reg,account.characterId,"",{shiftId,action}).vitals;
  const {firstAid:kit,zen}=care();
  assert.ok(!zen);
  const cold=view().layout.walkIn;
  const rest=action=>{
    walk(action==="first-aid"?{x:kit.x+kit.dx*.5,y:kit.y+kit.dy*.5}:{x:cold.x+cold.width/2,y:cold.y+cold.height/2});
    const before=care(),after=care(action);
    assert.equal(before.exhausted,false);
    assert.equal(after.physical,before.physical+(action==="first-aid"?5:0));
    assert.equal(after.mental,before.mental+(action==="mental"?5:0));
    assert.equal(after.careUntil,Date.now()+60000);
  };
  const id=add(16),order="server-seat-order",heat="cook-heat-control",prep="cook-knife-prep";
  const inspect="chef-plate-inspection",run="server-delivery-seat-match";
  cap(0);
  const stock=()=>availableMains(db,restaurant,shiftId,true).get("house");
  assert.equal(stock(),9);
  db.prepare("UPDATE parties SET traits_json='[]' WHERE id=?").run(id);
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan.starter','','$.plan.refill','')
    WHERE party_id=?`).run(id);
  const active=()=>view().tasks.filter(r=>r.partyId===id);
  const job=(activity,tray)=>active().find(r=>r.activityId===activity && r.context.dinnerTray===tray);
  const voices=new Map(),served=[];
  const play=(activity,tray)=>{
    const ticket=job(activity,tray);
    assert.ok(ticket,"missing "+activity+" "+tray+" in "+active().map(r=>r.activityId+" "+r.context.dinnerTray));
    const taskId=ticket.id;
    send("task.claim",{taskId,visual:true});
    const speakers=[];
    for(let phase=0;phase<ticket.phaseCount;phase++){
      const {challenge}=active().find(r=>r.id===taskId);
      const speech=challenge.conversation;
      if(speech?.part==="side")speakers.push(speech.speaker.seat);
      if(challenge.kind==="pour")t.mock.timers.tick(pourTime(challenge));
      if(tray && challenge.recipe?.serving){
        assert.deepEqual(challenge.sequence,voices.get(tray));
        served.push(...challenge.sequence);
        const visible=live.view(view(),account.characterId).tasks.find(r=>r.id===taskId);
        assert.deepEqual(visible.context.seatPlan.targets,[]);
        assert.deepEqual(visible.challenge.sequence,[]);
      }
      const result=send("task.action",{taskId,phase,inputs:visualAnswer(challenge)});
      assert.ok(result.success);
      assert.equal(Boolean(result.completed),phase===ticket.phaseCount-1);
    }
    if(activity===order)voices.set(tray,speakers);
  };
  play("host-busser-arrival-dialogue");
  play("server-contextual-greeting");
  play("server-beverage-discovery");
  play(run);
  rest("first-aid");
  t.mock.timers.tick(60000);
  rest("mental");
  t.mock.timers.tick(60000);
  live.heartbeat(account,shiftId);
  live.tick();
  const firstOrderAt=Date.now();
  for(let tray=1;tray<=8;tray++){
    play(order,tray);
    assert.equal(voices.get(tray).length,2);
    if(job(prep,tray))play(prep,tray);
  }
  assert.equal(active().filter(r=>r.activityId===heat).length,16);
  rest("mental");
  const kitchen=checkSpots(view(),reg.furnitureById).find(s=>s.kind==="kitchen");
  walk(kitchen);
  // Two waves leave time for even thick, well-done cuts before refusal.
  // Use every installed burner and deliver each wave in reverse tray order.
  assert.equal(view().kitchen.available,12);
  assert.deepEqual(view().kitchen.appliances.map(a=>a.count),[6,6]);
  for(const trays of [[6,5,4,3,2,1],[8,7]]){
    const pans=[];
    for(const row of active().filter(r=>r.activityId===heat && trays.includes(r.context.dinnerTray))){
      const payload={taskId:row.id,phase:0};
      const {challenge}=send("task.claim",{...payload,visual:true});
      const start=send("kitchen.start",payload);
      send("kitchen.leave",payload);
      pans.push({payload,due:Date.now()+Math.ceil(challenge.target*start.panScale)});
    }
    assert.equal(pans.length,2*trays.length);
    assert.equal(view().kitchen.occupied,pans.length);
    if(pans.length===12)assert.equal(new Set(view().kitchen.burners.map(b=>b.applianceId)).size,2);
    for(const {due,payload} of pans.sort((a,b)=>a.due-b.due)){
      assert.ok(due-firstOrderAt<ITEM_WAIT_MS,"Finish all sixteen portions before guests refuse them");
      t.mock.timers.tick(due-Date.now());
      send("kitchen.focus",payload);
      assert.equal(send("kitchen.turn",{...payload,rotation:90}).completed,true);
    }
    assert.equal(live.view(view(),account.characterId).pass.filter(r=>r.partyId===id).length,trays.length);
    rest("mental");
    walk(kitchen);
    for(const tray of trays){
      assert.equal(job("server-two-bite-check"),undefined);
      play(inspect,tray);
      play(run,tray);
    }
    assert.equal(stock(),9);
  }
  assert.deepEqual(served.sort((a,b)=>a-b),Array.from({length:16},(_,i)=>i+1));
  assert.equal(care().exhausted,false);
  assert.equal(view().parties.find(p=>p.id===id).platesOnTable,16);
  assert.equal(db.prepare("SELECT count(*) n FROM service_tasks WHERE party_id=? AND activity_id='server-two-bite-check'").get(id).n,1);
  assert.equal(db.prepare("SELECT SUM(json_extract(context_json,'$.orderCents')) n FROM service_tasks WHERE party_id=? AND activity_id=?").get(id,heat).n,0);
});

test("a visiting group cannot overbook stock or disable extra orders on a bulk menu",t=>{
  const {db,live,account,restaurant,shiftId,open}=house(t,false,{items:[{protein:"patty",portions:5},{protein:"steak",portions:5}]});
  setMenu(db,restaurant,account.characterId,{mains:["house","special"],drinks:["soda"],bulk:true});
  const {account:guest}=signup(db,reg,{username:"Visitor",displayName:"Visitor",email:"visitor@test.invalid",password:randomUUID()});
  const other=db.prepare("SELECT id FROM restaurants WHERE region_id='us-mid-atlantic' AND is_npc=1 LIMIT 1").get();
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),guest.characterId,other.id,"us-mid-atlantic","server",Date.now());
  // No other arrivals between the two guest claims.
  db.prepare("DELETE FROM opening_line WHERE shift_id=?").run(shiftId);
  const seats=open().length;
  assert.throws(()=>live.join(guest,shiftId,{kind:"guest",partySize:11}),/cannot serve that many/);
  assert.equal(open().length,seats);
  const {partyId}=live.join(guest,shiftId,{kind:"guest",partySize:9});
  const row=db.prepare("SELECT bulk,guest_voice FROM party_orders WHERE party_id=?").get(partyId);
  assert.equal(row.bulk,1);
  assert.deepEqual(JSON.parse(row.guest_voice).trays.map(t=>t.menuId),["house","house","house","special","special"]);
  const free=availableMains(db,restaurant,shiftId,true);
  assert.equal(free.get("house"),0);
  assert.equal(free.get("special"),1);
});

test("mixed stock, a singleton and a returned plate keep the correct diner and side",()=>{
  const sides=["fries","salad"],stock=new Map([["house",3],["special",4]]);
  assert.equal(dinnerTrays("seven",8,["house","special"],stock,sides),null);
  const person=newPreferences("seven","T1+T2",sides,false,7);
  person.trays=dinnerTrays("seven",7,["house","special"],stock,sides);
  const voice=JSON.stringify(person);
  assert.deepEqual(person.trays.map(t=>t.places.length),[2,1,2,2]);
  const tray={dinnerTray:3};
  applyPreferences(tray,"server-delivery-seat-match",voice);
  assert.equal(tray.menuId,"special");
  assert.equal(tray.quantity,2);
  const remake={dinnerTray:3,quantity:1,recook:true,replacing:[2]};
  applyPreferences(remake,"server-delivery-seat-match",voice);
  assert.equal(remake.quantity,1);
  assert.deepEqual(remake.seatPlan.targets,[tray.seatPlan.targets[1]]);
  assert.deepEqual(remake.seatPlan.sides,[tray.seatPlan.sides[1]]);
});

test("a kitchen, wall, doorway, equipment or an excessive gap prevents combining tables",()=>{
  const seats=[{tableObjectId:"a",seats:4,label:"T1"},{tableObjectId:"b",seats:4,label:"T2"}];
  const layout={width:14,height:8,cells:Array.from({length:112},(_,i)=>({x:i%14,y:Math.floor(i/14),roomTag:"dining",walkable:1})),
    walls:[],objects:[{id:"a",x:1,y:1,definitionId:"table-four",rotation:0},{id:"b",x:6,y:1,definitionId:"table-four",rotation:0}]};
  const allowed=()=>tableGroups(layout,reg.furnitureById,seats,7).length;
  assert.equal(allowed(),1);
  layout.walls.push({x:4,y:2,edge:"east",openingType:"door"});
  assert.equal(allowed(),0);
  layout.walls=[];
  layout.cells[19].roomTag="kitchen";
  assert.equal(allowed(),0);
  layout.cells[19].roomTag="dining";
  layout.objects.push({id:"machine",x:4,y:1,definitionId:"plants",rotation:0});
  assert.equal(allowed(),0);
  layout.objects.pop();
  layout.objects[1].x=10;
  assert.equal(allowed(),0);
});

function liveArrival(t){
  const service=house(t,true);
  const {db,view,add,claim,walk,send}=service;
  const id=add(2);
  const party=()=>view().parties.find(p=>p.id===id);
  const ticket=()=>view().tasks.find(row=>row.partyId===id && row.activityId==="host-busser-arrival-dialogue");
  const taskId=ticket().id;
  const host=(escort,data={})=>send("task.action",{taskId,phase:0,escort,...data});
  const approach=()=>{
    walk(checkSpots(view(),reg.furnitureById).find(s=>s.id===id));
    return service.live.view(view(),service.account.characterId).tasks.find(t=>t.id===taskId).challenge.seating;
  };
  const lead=()=>{
    walk("host-stand");
    const plan=claim(id).board.seating;
    host("lead",{tableCode:plan.choices[0].code});
  };
  const menus=()=>{
    assert.ok(host("seat").seatingNow);
    t.mock.timers.tick(5000);
    assert.ok(host("menu",{inputs:[0,0,0,true]}).menuPlaced);
    const final=host("menu",{inputs:[1,0,0,true]});
    assert.ok(final.completed && final.success);
    assert.ok(view().tasks.some(row=>row.partyId===id && row.activityId==="server-contextual-greeting"));
    return final;
  };
  return {...service,taskId,ticket,id,party,host,approach,lead,menus};
}

for(const result of ["correct","wrong","late"])test("a "+result+" reply on an arrival is timed once and reaches the menu score",t=>{
  const {db,taskId,id,claim,host,approach,menus,walk,send}=liveArrival(t);
  const context=JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(taskId).context_json);
  guestQuestion(context,context.seating,Date.now(),0);
  db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?").run(JSON.stringify(context),taskId);
  walk("host-stand");
  const plan=claim(id).board.seating,q=plan.question;
  assert.deepEqual(Object.keys(q).sort(),["answers","prompt","until"]);
  assert.equal(q.answers.length,3);
  send("task.release",{taskId});
  t.mock.timers.tick(3000);
  assert.deepEqual(claim(id).board.seating.question,q,"reopening cannot reroll the question or deadline");
  assert.throws(()=>host("answer",{choice:3}),{status:400});
  if(result==="late")t.mock.timers.tick(9000);
  const correct=q.answers.findIndex(line=>line.startsWith("Your server"));
  const response=host("answer",{choice:result==="wrong"?(correct+1)%3:correct});
  assert.equal(response.correct,result==="correct");
  assert.equal(response.late,result==="late");
  assert.equal(response.answer,q.answers[correct]);
  assert.throws(()=>host("answer",{choice:correct}),{status:409});
  host("lead",{tableCode:plan.choices[0].code});
  assert.equal(approach().move,undefined,"a relaxed party has no relocation request");
  assert.equal(menus().challengeModifier,8+(result==="correct"?4:result==="wrong"?-3:0));
});

for(const outcome of ["accepted","declined","blocked","taken"])test("a demanding party asks for a clean table · "+outcome,t=>{
  const {db,live,shiftId,restaurant,id,party,ticket,lead,host,approach,menus,open,add}=liveArrival(t);
  const first=party();
  db.prepare("UPDATE guest_standards SET standards=82,attention_roll=10 WHERE party_id=? AND seat=1").run(id);
  useStation(db,restaurant,"table:"+first.tableObjectId,live.offerWipe(shiftId),1,first.tableLabel);
  lead();
  const plan=approach(),move=plan.move;
  assert.match(move.reason,/clean/);
  assert.notEqual(move.table,first.tableLabel);
  assert.equal(JSON.stringify(ticket()).includes("attention_roll"),false);
  assert.throws(()=>host("move",{tableCode:999}),{status:409});
  const next=open().find(o=>o.label===move.table);
  if(outcome==="blocked")db.prepare("INSERT INTO shift_table_blocks(shift_id,object_id) VALUES(?,?)").run(shiftId,next.tableObjectId);
  if(outcome==="taken"){
    assert.ok(add(2));
    assert.equal(open().some(o=>o.label===move.table),false);
  }
  if(outcome!=="declined"){
    const moved=host("move",{tableCode:move.code});
    if(outcome==="accepted"){
      assert.ok(moved.leading && moved.moved);
      assert.equal(moved.table,move.table);
      assert.equal(party().tableObjectId,next.tableObjectId);
      assert.equal(ticket().context.escort.table,move.table);
      assert.ok(open().some(t=>t.tableObjectId===first.tableObjectId));
      assert.equal(approach().move,undefined,"one move per party");
      assert.throws(()=>host("move",{tableCode:move.code}),{status:409});
    }else assert.equal(moved.moveUnavailable,true);
  }
  assert.deepEqual(party().order,first.order);
  assert.equal(party().tableLabel,outcome==="accepted"?move.table:first.tableLabel);
  assert.equal(menus().challengeModifier,outcome==="accepted"?13:8);
});

test("a host can clear a dirty tabletop and seats in role before the next reservation",t=>{
  const {db,live,shiftId,restaurant,account,view,walk,send,open}=house(t,true);
  const seat=open()[0];
  for(const [key,count] of [["table:",1],["chairs:",14]]){
    const surface=key+seat.tableObjectId;
    useStation(db,restaurant,surface,live.offerWipe(shiftId),count,seat.label);
    const state=live.view(view(),account.characterId);
    const wipe=state.tasks.find(t=>t.context.surface===surface);
    assert.equal(wipe.stop.objectId,seat.tableObjectId);
    const calls=crewCues(state,"host-busser",account.characterId);
    assert.ok(calls.some(c=>c.key==="wipe/"+wipe.id && c.text.includes("Table ")));
    walk("dish-machine");
    assert.throws(()=>send("task.claim",{taskId:wipe.id,visual:true}),/Walk to the table/);
    walk(state.layout.interactionPoints[seat.tableObjectId][0]);
    const claim=send("task.claim",{taskId:wipe.id,visual:true});
    assert.equal(claim.offRole,false);
    assert.equal(claim.rolePenalty,0);
    assert.ok(!open().some(t=>t.tableObjectId===seat.tableObjectId));
    const result=send("task.action",{taskId:wipe.id,phase:0,inputs:visualAnswer(claim.challenge)});
    assert.ok(result.success && result.completed);
    assert.ok(open().some(t=>t.tableObjectId===seat.tableObjectId));
    assert.ok(!view().tasks.some(t=>t.id===wipe.id));
  }
});

test("a quiet-table request uses the available seats farther from the actual entrance",t=>{
  const {db,id,walk,view,claim,host,approach,menus,party}=liveArrival(t);
  db.prepare("UPDATE guest_standards SET standards=93,attention_roll=1 WHERE party_id=? AND seat=2").run(id);
  const {objects,entrance}=view().layout;
  const distance=object=>{
    const at=objects.find(o=>o.id===object);
    return Math.hypot(at.x-entrance.x,at.y-entrance.y);
  };
  walk("host-stand");
  const first=claim(id).board.seating.choices.sort((a,b)=>distance(a.object)-distance(b.object))[0];
  host("lead",{tableCode:first.code});
  const change=approach().move;
  assert.match(change.reason,/entrance/);
  assert.ok(host("move",{tableCode:change.code}).moved);
  assert.ok(distance(party().tableObjectId)>=distance(first.object)+3);
  assert.equal(approach().move,undefined);
  assert.equal(menus().challengeModifier,13);
});

test("the host can switch tables without changing the order or stealing a later arrival's table",t=>{
  const {db,view,open,add,claim}=house(t);
  const id=add(2);
  const original=view().parties[0];
  const {board,act}=claim(id);
  const [,alternate,next]=board.seating.choices;
  assert.ok(alternate && next);
  const other=add(2);
  assert.equal(view().parties.find(p=>p.id===other).tableObjectId,alternate.object);
  assert.throws(()=>act([alternate.code,...board.sequence]),{status:409});
  assert.equal(view().parties.find(p=>p.id===id).tableObjectId,original.tableObjectId);
  assert.ok(act([next.code,...board.sequence]).success);
  const changed=view().parties.find(p=>p.id===id);
  assert.equal(changed.tableObjectId,next.object);
  assert.equal(changed.tableLabel,next.table);
  assert.equal(JSON.parse(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(id).guest_voice).table,next.table);
  assert.ok(open().some(t=>t.tableObjectId===original.tableObjectId));
});

test("optional prebus transfers only finished settings, rewards once, and never advances an order",t=>{
  const {db,live,view,shiftId,add,claim}=house(t);
  const id=add(4);
  assert.ok(claim(id).act().success);
  db.prepare("UPDATE parties SET unbussed_covers=3 WHERE id=?").run(id);
  const phase=view().parties[0].servicePhase;
  const plate=()=>live.createTask(shiftId,"chef-plate-inspection",id,null,{course:2,menuId:"house"},50);
  plate();
  const {board,act}=claim(null,PREBUS);
  const wages=()=>db.prepare("SELECT TOTAL(wage_cents) AS pay FROM shift_work WHERE shift_id=?").get(shiftId).pay;
  const beforePay=wages();
  assert.equal(board.turnover.covers,3);
  assert.equal(board.sequence.length,4);
  assert.throws(()=>act(board.sequence.slice(1)),{status:400});
  assert.equal(wages(),beforePay);
  db.prepare("UPDATE parties SET unbussed_covers=unbussed_covers+1 WHERE id=?").run(id);
  const ack=act();
  assert.equal(ack.bussed,6);
  assert.equal(wages(),beforePay,"clearing a table cannot advance a paycheck");
  const next=view();
  assert.equal(next.parties[0].platesOnTable,1);
  assert.equal(next.parties[0].servicePhase,phase);
  assert.equal(next.cleanup.incoming,2);
  plate();
  assert.ok(!view().tasks.some(t=>t.activityId===PREBUS));
  assert.ok(busTable(db,shiftId,id));
  assert.equal(busTable(db,shiftId,id),false);
});

test("a busser must walk from the actual table to the pit before anyone can wash the dishes",t=>{
  const {live,db,shiftId,view,add,claim,walk,send,account}=house(t,true);
  const worker=account.characterId;
  const id=add(4);
  walk("host-stand");
  const {board}=claim(id);
  const taskId=view().tasks.find(row=>row.partyId===id).id;
  const host=(escort,data={})=>send("task.action",{taskId,phase:0,escort,...data});
  host("lead",{tableCode:board.seating.choices[0].code});
  assert.throws(()=>host("seat"),/Walk to the table/);
  walk(checkSpots(view(),reg.furnitureById).find(s=>s.id===id));
  host("seat");
  t.mock.timers.tick(7300);
  for(let i=0;i<4;i++)assert.ok(host("menu",{inputs:[i,0,0,true]}));
  walk("host-stand");
  db.prepare("UPDATE parties SET unbussed_covers=3 WHERE id=?").run(id);
  live.createTask(shiftId,"chef-plate-inspection",id,null,{course:2,menuId:"house"},50);
  assert.throws(()=>claim(null,PREBUS),/Walk to the table/);
  walk(checkSpots(view(),reg.furnitureById).find(s=>s.id===id));
  const dirty=view().cleanup.dishes;
  assert.equal(claim(null,PREBUS).act().bussed,6);
  const picked=view();
  assert.equal(picked.cleanup.dishes,dirty);
  assert.equal(picked.parties[0].platesOnTable,0);
  assert.equal(picked.busTubs.length,1);
  assert.equal(picked.busTubs[0].workerId,worker);
  assert.equal(picked.busTubs[0].partyId,id);
  assert.equal(picked.busTubs[0].table,picked.parties[0].tableLabel);
  assert.equal(picked.busTubs[0].pieces,6);
  assert.throws(()=>dropDishes(db,shiftId,"another-worker"),{status:409});
  assert.throws(()=>send("floor.unload",{}),/dish pit/);
  assert.equal(view().cleanup.dishes,dirty);
  assert.equal(carriedDishes(db,shiftId).length,1);
  walk("dish-machine");
  assert.equal(send("floor.unload",{}).pieces,6);
  assert.equal(view().cleanup.dishes,dirty+6);
  assert.deepEqual(view().busTubs,[]);
  assert.throws(()=>send("floor.unload",{}),{status:409});
  assert.equal(view().cleanup.dishes,dirty+6);
});

for(const last of [false,true])test("a departing busser's reset load reaches "+(last?"closing relief once":"the remaining crew once"),t=>{
  const {db,live,view,shiftId,add,account,restaurant}=house(t,true);
  if(!last){
    const {account:washer}=signup(db,reg,{username:"Washer",displayName:"Washer",email:"washer@test.invalid",password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),washer.characterId,restaurant,"us-mid-atlantic","dishwasher",Date.now());
    live.join(washer,shiftId,{kind:"employee",roleId:"dishwasher"});
  }
  const id=add(2);
  const before=view().cleanup.dishes;
  db.prepare("UPDATE parties SET unbussed_covers=2 WHERE id=?").run(id);
  assert.equal(busTable(db,shiftId,id,account.characterId),true);
  assert.equal(busTable(db,shiftId,id,account.characterId),false);
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),id);
  assert.equal(view().busTubs[0].pieces,4);
  assert.equal(view().cleanup.dishes,before);
  live.leave(account,shiftId);
  assert.equal(view().shift.state,"open");
  assert.equal(view().cleanup.dishes,before+4);
  assert.deepEqual(view().busTubs,[]);
  if(last){
    t.mock.timers.tick(3600000);
    live.tick();
  }
  assert.equal(view().shift.state,last?"closed":"open");
  assert.equal(view().cleanup.dishes,last?0:before+4);
  assert.deepEqual(view().busTubs,[]);
  const relief=db.prepare("SELECT amount_cents FROM ledger_entries WHERE category='closing-relief' AND reference_id=?").all(shiftId);
  assert.deepEqual(relief.map(row=>row.amount_cents),last?[-300]:[]);
});

test("grouping checks at natural seat breaks keeps every cent and rejects a wrong split",()=>{
  assert.deepEqual(groupedChecks(1001,6,[3]),[{from:1,to:3,cents:501},{from:4,to:6,cents:500}]);
  const bills=[];
  for(let i=0;i<15;i++){
    const board=visualChallenge({id:"party"+i,activity_id:"server-split-payment",owner_role_id:"server",phase_index:0},
      {menuId:"house",partySize:16,checkCents:81919});
    assert.equal(board.service.guests,16);
    assert.ok(judgeStep(board,board.sequence,1000,0).success);
    if(!board.service.checks)continue;
    bills.push(board);
    assert.equal(board.service.checks.reduce((n,b)=>n+b.cents,0),81919);
    const wrong=[...board.sequence];
    wrong[0]=1;
    assert.equal(judgeStep(board,wrong,1000,0).success,false);
  }
  assert.ok(bills.length>0 && bills.length<15);
});

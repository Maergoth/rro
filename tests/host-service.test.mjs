import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant,getLayout,moveObject} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {setMenu} from "../dist/server/menu.js";
import {availableMains,orderProteins} from "../dist/server/protein-stock.js";
import {visualAnswer} from "./visual-inputs.mjs";
import {applyPreferences,dinnerTrays,newPreferences} from "../dist/server/table-conversation.js";
import {useStation,inUse} from "../dist/server/sanitation.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {freeTables,checkSpots,walkPath,restroomAccessible} from "../dist/server/floor-visits.js";
import {restroomTick} from "../dist/server/guest-restroom.js";
import {carriedDishes,dropDishes,partyTables,tableGroups,giveMenu,PREBUS} from "../dist/server/host-service.js";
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
function house(t,walking=false,items=[{protein:"patty",portions:25}]){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  t.mock.method(Math,"random",()=>.8);
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,walking);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"LeadHost",displayName:"Lead Host",email:"host@example.invalid",password:randomUUID()});
  const restaurant=foundRestaurant(db,reg,account,{name:"Two Tables",regionId:"us-mid-atlantic",finance:true}).id;
  setMenu(db,restaurant,account.characterId,{mains:["house"],drinks:["soda"],bulk:false,pricing:"standard"});
  const shiftId=live.openShift(restaurant,account,1).id;
  live.join(account,shiftId,{kind:"employee",roleId:"host-busser"});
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
    const from=db.prepare("SELECT position_x x,position_y y FROM shift_presences WHERE service_shift_id=? AND character_id=?").get(shiftId,account.characterId);
    const route=walkPath(from,to,layout.width,layout.height,live.canTraverse.bind(live,restaurant));
    assert.ok(route,"physical path to "+JSON.stringify(to));
    for(const p of route)db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
      .run(p.x,p.y,shiftId,account.characterId);
  };
  return {live,db,restaurant,shiftId,account,cap,open,view,add,claim,layout,walk,send};
}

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
  assert.ok(check().taskId,"another guest can accept their own refill");
  assert.notEqual(JSON.parse(next()[0].context_json).refillSeat,seat);
});

test("restroom visits are staggered and charge the basin and supplies exactly once per actual visit",t=>{
  const {live,db,shiftId,view,add,layout,restaurant}=house(t,true);
  const id=add(2),now=Date.now();
  db.prepare("UPDATE parties SET state='ordering',service_phase='cook-heat-control' WHERE id=?").run(id);
  for(const seat of [0,1])db.prepare("INSERT INTO guest_restroom(party_id,seat,due_at) VALUES (?,?,?)").run(id,seat,now+1);
  const tick=(time,access=true)=>restroomTick(db,shiftId,restaurant,now+time,
    ()=>access && restroomAccessible(layout,reg.furnitureById),live.offerWipe(shiftId),()=>assert.fail("unexpected clog"));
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
  assert.deepEqual(uses(),[1,1]);
  assert.ok(tick(66_000));
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(now+66_001,id);
  assert.ok(!tick(130_000));
  assert.deepEqual(uses(),[1,1]);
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

test("a dinner of 16 speaks, cooks and delivers eight independent trays before the first check-back",t=>{
  const {live,db,shiftId,restaurant,view,add,account,send,walk,cap}=house(t);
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
      if(challenge.kind==="pour")t.mock.timers.tick(challenge.target);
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
  t.mock.timers.tick(120000);
  live.heartbeat(account,shiftId);
  live.tick();
  for(let tray=1;tray<=8;tray++){
    play(order,tray);
    assert.equal(voices.get(tray).length,2);
    if(job(prep,tray))play(prep,tray);
  }
  assert.equal(active().filter(r=>r.activityId===heat).length,16);
  walk(checkSpots(view(),reg.furnitureById).find(s=>s.kind==="kitchen"));
  // Two trays at a time on four actual burners. The second tray runs
  // ahead of the first, with neither drink nor a paid bulk surcharge.
  for(let first=1;first<=8;first+=2){
    const pans=[];
    for(const row of active().filter(r=>r.activityId===heat && [first,first+1].includes(r.context.dinnerTray))){
      const payload={taskId:row.id,phase:0};
      const {challenge}=send("task.claim",{...payload,visual:true});
      const start=send("kitchen.start",payload);
      send("kitchen.leave",payload);
      pans.push({payload,due:Date.now()+Math.ceil(challenge.target*start.panScale)});
    }
    assert.equal(pans.length,4);
    for(const {due,payload} of pans.sort((a,b)=>a.due-b.due)){
      t.mock.timers.tick(due-Date.now());
      send("kitchen.focus",payload);
      assert.equal(send("kitchen.turn",{...payload,rotation:90}).completed,true);
    }
    assert.equal(live.view(view(),account.characterId).pass.filter(r=>r.partyId===id).length,2);
    for(const tray of [first+1,first]){
      assert.equal(job("server-two-bite-check"),undefined);
      play(inspect,tray);
      play(run,tray);
    }
    assert.equal(stock(),9);
  }
  assert.deepEqual(served.sort((a,b)=>a-b),Array.from({length:16},(_,i)=>i+1));
  assert.equal(view().parties.find(p=>p.id===id).platesOnTable,16);
  assert.equal(db.prepare("SELECT count(*) n FROM service_tasks WHERE party_id=? AND activity_id='server-two-bite-check'").get(id).n,1);
  assert.equal(db.prepare("SELECT SUM(json_extract(context_json,'$.orderCents')) n FROM service_tasks WHERE party_id=? AND activity_id=?").get(id,heat).n,0);
});

test("a visiting group cannot overbook stock or disable extra orders on a bulk menu",t=>{
  const {db,live,account,restaurant,shiftId,open}=house(t,false,[{protein:"patty",portions:5},{protein:"steak",portions:5}]);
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
  walk({x:1.5,y:1.5});
  const {board}=claim(id);
  const taskId=view().tasks.find(row=>row.partyId===id).id;
  const host=(escort,data={})=>send("task.action",{taskId,phase:0,escort,...data});
  host("lead",{tableCode:board.seating.choices[0].code});
  assert.throws(()=>host("seat"),/Walk to the table/);
  walk(checkSpots(view(),reg.furnitureById).find(s=>s.id===id));
  host("seat");
  t.mock.timers.tick(7300);
  for(let i=0;i<4;i++)assert.ok(host("menu",{inputs:[i,0,0,true]}));
  walk({x:1.5,y:1.5});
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
  walk({x:19.5,y:12.5});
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

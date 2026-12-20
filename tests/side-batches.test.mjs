import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {freeBurner} from "../dist/server/burners.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {getLayout,sellObject} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {holdMain} from "../dist/server/held-mains.js";
import {ticketSides,sidesReady,pullSides,clearSides} from "../dist/server/side-batches.js";
import {applyPreferences} from "../dist/server/table-conversation.js";
import {visualAnswer} from "./visual-inputs.mjs";
import {batchChallenge} from "../dist/server/visual-tasks.js";

const reg=loadContent(),house="rr-bellwether";
function kitchen(t,restaurant=house){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"CookSides",displayName:"Ash",email:"sides@test.invalid",password:randomUUID()});
  const hire=worker=>db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'cook',? FROM restaurants WHERE id=?`).run(randomUUID(),worker.characterId,Date.now(),restaurant);
  if(restaurant===house)
    db.prepare("UPDATE restaurants SET is_npc=0,npc_staff=0,owner_character_id=? WHERE id=?").run(account.characterId,house);
  else hire(account);
  const shift=live.openShift(restaurant,account).id;
  live.join(account,shift,{kind:"employee",roleId:"cook"});
  const view=()=>live.view(live.snapshot(shift),account.characterId);
  const {layout}=view();
  const applianceId=layout.objects.find(o=>o.definitionId==="range").id;
  const stand=(id,worker=account)=>{
    const current=view().layout;
    const target=current.objects.find(o=>o.id===id || o.definitionId===id);
    const point=current.interactionPoints[target.id][0];
    assert.ok(point,id);
    db.prepare(`UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?`)
      .run(point.x,point.y,shift,worker.characterId);
  };
  const send=(type,payload,id=randomUUID())=>live.handleCommand(account,{id,shiftId:shift,type,payload});
  const side=(payload,id)=>send("kitchen.side",payload,id).sidePan;
  const hot=(count=2,position=1)=>side({action:"start",sideId:"fries",count,applianceId,position});
  const cold=count=>side({action:"prep",sideId:"salad",count,grams:[65,35,30,15].map(n=>n*count),turns:count+1});
  const finish=pan=>side({action:"finish",id:pan.id});
  const tick=ms=>{t.mock.timers.tick(ms);live.heartbeat(account,shift)};
  return {db,live,account,shift,view,stand,send,side,hot,cold,finish,tick,applianceId,hire};
}

test("Harbor Light refrigerated benches handle slicing, restocking, cold sides and the prep requirement",t=>{
  const house="rr-harbor-light";
  const {db,shift,view,stand,send,side,account,applianceId}=kitchen(t,house);
  const {layout}=view();
  const benches=layout.objects.filter(o=>o.definitionId==="prep-table-refrigerated");
  assert.ok(benches.length>=2);
  const slice=()=>send("kitchen.prep",{ingredient:"tomato",runId:randomUUID(),inputs:visualAnswer(batchChallenge(shift,"Tomato"))});
  stand(applianceId);
  assert.throws(slice,/prep counter/);
  for(const bench of benches){
    stand(bench.id);
    assert.equal(slice().portions,5);
  }
  const caesar=view().kitchen.sideOrders.find(o=>o.sideId==="caesar-side").prep;
  const bowl=side({action:"prep",sideId:"caesar-side",count:2,grams:caesar.ingredients.map(i=>i.grams*2),turns:caesar.turns+1});
  assert.equal(bowl.hot,false);
  assert.equal(bowl.state,"holding");
  assert.equal(bowl.quality,100);
  const room=layout.walkIn;
  db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
    .run(room.x+room.width/2,room.y+room.height/2,shift,account.characterId);
  send("floor.stock",{action:"pick",kind:"produce",item:"tomato",count:2});
  stand(benches[0].id);
  assert.equal(send("floor.stock",{action:"drop"}).stocked.count,2);
  db.prepare("UPDATE object_instances SET wear=100 WHERE restaurant_id=? AND definition_id='prep'").run(house);
  const count=()=>getLayout(db,reg,house).openingChecklist.items.find(i=>i.id==="prep").have;
  assert.equal(count(),benches.length);
  db.prepare("UPDATE object_instances SET wear=100 WHERE id=?").run(benches[0].id);
  assert.equal(count(),benches.length-1);
  assert.throws(slice,/prep counter/);
});

test("oven racks at Harbor Light share timed batches with crew, pass and dish without using grill slots",t=>{
  const {db,live,shift,view,stand,side,finish,tick,applianceId,hire}=kitchen(t,"rr-harbor-light");
  const [a,b]=view().kitchen.ovens;
  const {account:other}=signup(db,reg,{username:"SecondCook",displayName:"Bay",email:"bay@test.invalid",password:randomUUID()});
  hire(other);
  live.join(other,shift,{kind:"employee",roleId:"cook"});
  const assist=payload=>live.handleCommand(other,{id:randomUUID(),type:"kitchen.side",shiftId:shift,payload}).sidePan;
  const bake={action:"bake",applianceId:a.id,position:1,count:4,sideId:"wedges"};
  const need={sideOrders:[{sideId:"wedges",needed:4}]};
  assert.equal(a.count,2);
  assert.deepEqual(view().kitchen.sideOrders.filter(s=>s.bakeable).map(s=>s.sideId).sort(),["asparagus","wedges"]);
  stand(b.id);
  assert.throws(()=>side(bake),/oven/);
  stand(a.id);
  stand(a.id,other);
  assert.throws(()=>side({...bake,applianceId}),/oven/);
  assert.throws(()=>side({...bake,sideId:"risotto"}),/station/);
  assert.throws(()=>side({...bake,count:5}),/one to four/);
  assert.throws(()=>side({...bake,position:3}),/rack/);
  const token=randomUUID(),pan=side(bake,token);
  assert.equal(pan.oven,true);
  assert.equal(pan.readyAt-pan.startedAt,195000);
  assert.deepEqual(side(bake,token),pan);
  assert.throws(()=>assist(bake),/already in use/);
  assert.throws(()=>finish(pan),/still cooking/);
  assert.equal(assist({...bake,position:2,sideId:"asparagus"}).position,2);
  assert.equal(view().kitchen.occupied,0);
  assert.equal(view().kitchen.available,22);
  const wedges=()=>view().kitchen.sideOrders.find(o=>o.sideId==="wedges");
  assert.equal(wedges().finishOven,undefined);
  tick(pan.readyAt-Date.now());
  assert.equal(wedges().finishOven,4);
  assert.equal(sidesReady(db,shift,need),false);
  const pickup={action:"finish",id:pan.id,applianceId:a.id};
  stand(b.id,other);
  assert.throws(()=>assist({...pickup,applianceId:b.id}),/oven/);
  stand(a.id,other);
  assert.equal(assist(pickup).state,"holding");
  assert.equal(wedges().finishOven,undefined);
  assert.throws(()=>finish(pan),/no longer/);
  assert.equal(sidesReady(db,shift,need),true);
  assert.equal(side(bake).position,1);
  assert.equal(pullSides(db,shift,need,Date.now()).portions,4);
  assert.equal(view().cleanup.pans,1);
  stand(b.id);
  db.prepare("UPDATE object_instances SET wear=100 WHERE id=?").run(b.id);
  assert.throws(()=>side({...bake,applianceId:b.id}),/oven/);
});

test("side demand follows the actual menu variation, both plates, and any remakes",()=>{
  const meal={menuId:"house",orderSide:"Potato wedges",secondSide:"Side salad",quantity:2,
    board:{variations:{fries:"wedges"},prices:{}}};
  const ordered=ticketSides(meal,2,false);
  assert.deepEqual(ordered.map(o=>[o.sideId,o.hot,o.needed]),[["wedges",true,1],["salad",false,1]]);
  assert.deepEqual(ticketSides({...meal,plate:2},2,true),[ordered[1]]);
  assert.deepEqual(ticketSides({...meal,quantity:1,recook:true,orderSide:"Side salad"},2,false),[ordered[1]]);
  assert.equal(ticketSides({...meal,secondSide:"Potato wedges"},2,false)[0].needed,2);
  assert.deepEqual(ticketSides({...meal,extra:"cake"},2,false),[]);
  const paired={menuId:"house",quantity:2};
  applyPreferences(paired,"chef-plate-inspection",JSON.stringify({side:"fries",secondSide:"salad",board:meal.board}));
  assert.deepEqual(ticketSides(paired,2,false),ordered);
});

test("paired demand stays steady while the first pan rests and the second finishes",t=>{
  const {db,live,shift,view,tick}=kitchen(t);
  tick(300000);
  live.advancePrep(Date.now());
  const party="two-top";
  db.prepare(`INSERT INTO parties(id,service_shift_id,size,state,service_phase,created_at)
    VALUES(?,?,2,'dining','cook-heat-control',?)`).run(party,shift,Date.now());
  db.prepare(`INSERT INTO party_orders(party_id,menu_id,quantity,order_cents,offered_json,guest_voice)
    VALUES(?,'house',2,800,'["house"]',?)`).run(party,JSON.stringify({side:"fries",secondSide:"salad"}));
  const meal={menuId:"house",quantity:2,course:1,orderedAt:Date.now()};
  const heat=plate=>live.createTask(shift,"cook-heat-control",party,null,{...meal,plate});
  const first=heat(1),second=heat(2);
  const demand=()=>Object.fromEntries(view().kitchen.sideOrders.filter(s=>s.needed).map(s=>[s.sideId,s.needed]));
  const finish=id=>{
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),id);
    holdMain(db,id,meal,"Burger",100);
  };
  assert.deepEqual(demand(),{fries:1,salad:1});
  finish(first);
  assert.deepEqual(demand(),{fries:1,salad:1});
  finish(second);
  live.createTask(shift,"chef-plate-inspection",party,null,meal);
  assert.deepEqual(demand(),{fries:1,salad:1});
});

test("hot sides occupy a real burner until finished, mixed sides are immediately ready, and each batch yields at most four",t=>{
  const {db,shift,view,stand,side,hot,cold,finish,tick,applianceId}=kitchen(t);
  stand("prep");
  assert.throws(()=>hot(),/grill/);
  assert.throws(()=>cold(5),/one to four/);
  assert.throws(()=>cold(0),/one to four/);
  assert.throws(()=>side({action:"prep",sideId:"fries",count:1}),/station/);
  const salad=cold(1);
  assert.equal(salad.hot,false);
  assert.equal(salad.state,"holding");
  assert.equal(salad.quality,100);
  stand(applianceId);
  assert.throws(()=>cold(1),/prep/);
  const request=randomUUID(),start=()=>side({action:"start",sideId:"fries",count:4,applianceId,position:1},request);
  const fries=start();
  assert.deepEqual(start(),fries);
  assert.equal(view().kitchen.occupied,1);
  assert.equal(view().kitchen.burners[0].sideId,"fries");
  assert.throws(()=>freeBurner(db,reg,shift,{applianceId,position:1}),/in use/);
  assert.throws(()=>hot(1),/in use/);
  assert.throws(()=>finish(fries),/still cooking/);
  const context={sideOrders:ticketSides({menuId:"house",quantity:2,orderSide:"Fries",secondSide:"Side salad"},2,false)};
  tick(fries.readyAt-Date.now());
  assert.equal(view().kitchen.sideOrders.find(o=>o.sideId==="fries").finishGrill,fries.remaining);
  assert.equal(view().kitchen.sidePans.find(p=>p.id===salad.id).state,"holding");
  assert.equal(sidesReady(db,shift,context),false);
  assert.throws(()=>pullSides(db,shift,context,Date.now()),/not ready/);
  assert.equal(finish(fries).state,"holding");
  assert.throws(()=>finish(fries),/no longer/);
  assert.equal(view().kitchen.occupied,0);
  assert.equal(sidesReady(db,shift,context),true);
  assert.equal(pullSides(db,shift,context,Date.now()).portions,2);
  assert.equal(view().kitchen.sidePans.length,1);
  assert.equal(view().kitchen.sidePans[0].remaining,3);
  assert.equal(view().cleanup.pans??0,0);
  const trash=view().cleanup.trash;
  clearSides(db,shift,Date.now());
  clearSides(db,shift,Date.now());
  assert.equal(view().cleanup.trash,trash+3);
  assert.equal(view().cleanup.pans,1);
  assert.deepEqual(view().kitchen.sidePans,[]);
});

test("cold prep uses the submitted ingredient weights and mixing, then holding loss reaches the plate",t=>{
  const {db,shift,view,stand,send,tick}=kitchen(t);
  stand("prep");
  const base={action:"prep",sideId:"salad",count:2,quality:100};
  for(const input of [{},{grams:[58,25],turns:3},{grams:[-1,70,60,30],turns:3},
    {grams:[130,70,60,30],turns:0},{grams:[130,70,60,30],turns:Infinity}]){
    assert.throws(()=>send("kitchen.side",{...base,...input}),/mix|amount/);
  }
  assert.equal(view().kitchen.sidePans.length,0);
  const id=randomUUID();
  const submit=()=>send("kitchen.side",{...base,grams:[130,70,60,15],turns:1},id).sidePan;
  const pan=submit();
  assert.deepEqual(submit(),pan);
  assert.equal(view().kitchen.sidePans.length,1);
  assert.equal(pan.readyAt,Date.now());
  assert.ok(pan.quality<80 && pan.quality>60);
  tick(600000);
  const plate=pullSides(db,shift,{sideOrders:[{sideId:"salad",needed:2}]},Date.now());
  assert.equal(plate.quality,pan.quality-5);
  assert.equal(view().kitchen.sidePans.length,0);
});

test("the bain-marie combines portions at their fractional current freshness and keeps hot and cold wells separate",t=>{
  const {db,account,view,stand,side,hot,cold,finish,tick,applianceId}=kitchen(t);
  const storeId="holding-bar";
  db.prepare(`INSERT INTO object_instances(id,restaurant_id,definition_id,grid_x,grid_y,rotation,placed_at,updated_at)
    VALUES(?,?,'bain-marie',10,3,0,?,?)`).run(storeId,house,Date.now(),Date.now());
  const store=(p,id)=>side({action:"store",id:p.id,applianceId:storeId},id);
  stand(applianceId);
  const first=hot(3);
  tick(first.readyAt-Date.now());
  finish(first);
  assert.throws(()=>store(first),/bain-marie/);
  stand(storeId);
  assert.throws(()=>store(first),/Pick up/);
  assert.throws(()=>side({action:"pickup",id:first.id}),/original station/);
  stand(applianceId);
  side({action:"pickup",id:first.id});
  stand(storeId);
  const key=randomUUID(),held=store(first,key);
  assert.equal(held.quality,100);
  assert.deepEqual(store(first,key),held);
  assert.equal(view().cleanup.pans,1);
  assert.throws(()=>sellObject(db,reg,account,house,storeId),/Empty/);
  tick(420500);
  stand(applianceId);
  const more=hot(1);
  tick(more.readyAt-Date.now());
  finish(more);
  side({action:"pickup",id:more.id});
  stand(storeId);
  const merged=store(more);
  const expected=((100-5*600500/600000)*3+100)/4;
  assert.equal(merged.quality,expected);
  assert.equal(merged.remaining,4);
  assert.equal(merged.id,held.id);
  assert.equal(view().cleanup.pans,2);
  tick(600000);
  assert.equal(view().kitchen.sidePans[0].quality,expected-5);
  stand("prep");
  const salad=cold(4);
  tick(salad.readyAt-Date.now());
  side({action:"pickup",id:salad.id});
  stand(storeId);
  assert.equal(store(salad).hot,false);
  assert.deepEqual(view().kitchen.sideStores,[{id:storeId,used:8,capacity:8,wells:4}]);
  stand("prep");
  const extra=cold(1);
  tick(extra.readyAt-Date.now());
  side({action:"pickup",id:extra.id});
  stand(storeId);
  assert.throws(()=>store(extra),/no room/);
  assert.equal(view().kitchen.sidePans.find(p=>p.id===extra.id).remaining,1);
  stand("prep");
  assert.ok(!side({action:"return",id:extra.id}).carrier);
});

test("a bowl reserves the last portions once, frees the bench on relief and recovers an abandoned handoff",t=>{
  const {db,account,shift,live,view,stand,side,hire}=kitchen(t,"rr-harbor-light");
  const {account:other}=signup(db,reg,{username:"PrepRunner",displayName:"Bay",email:"runner@test.invalid",password:randomUUID()});
  hire(other);
  live.join(other,shift,{kind:"employee",roleId:"cook"});
  const assist=payload=>live.handleCommand(other,{id:randomUUID(),type:"kitchen.side",shiftId:shift,payload}).sidePan;
  const bench=view().kitchen.benches[0];
  stand(bench);stand(bench,other);
  db.prepare("DELETE FROM ingredient_lots WHERE restaurant_id=? AND ingredient='cheese'").run("rr-harbor-light");
  db.prepare(`INSERT INTO ingredient_lots(restaurant_id,ingredient,quantity,drawer_qty,expires_at,unit_cents,whole)
    VALUES(?,'cheese',2,2,?,45,0)`).run("rr-harbor-light",Date.now()+300000);
  const bowl={action:"begin",sideId:"caesar-side",count:2,applianceId:bench};
  const key=randomUUID(),pan=side(bowl,key);
  assert.ok(pan.mixing);
  assert.deepEqual(side(bowl,key),pan);
  assert.match(pan.supplies,/Cheese ×2/);
  assert.equal(db.prepare("SELECT COUNT(*) total FROM ingredient_lots WHERE restaurant_id=? AND ingredient='cheese'").get("rr-harbor-light").total,0);
  assert.throws(()=>assist(bowl),/bench/);
  assert.throws(()=>assist({action:"relief",id:pan.id}),/bowl/);
  const recipe=view().kitchen.sideOrders.find(s=>s.sideId===bowl.sideId).prep;
  const measured={...bowl,action:"prep",id:pan.id,grams:recipe.ingredients.map(i=>i.grams*2),turns:recipe.turns+1};
  assert.equal(side(measured).state,"holding");
  assert.throws(()=>side(measured),/bowl/);
  const need={sideOrders:[{sideId:bowl.sideId,needed:1}]};
  assert.equal(pullSides(db,shift,need,Date.now()).plates[0].batch,pan.id);
  assert.throws(()=>pullSides(db,shift,{sideOrders:[...need.sideOrders,...need.sideOrders]},Date.now()),/not ready/);
  assert.equal(assist({action:"pickup",id:pan.id}).carrier,other.characterId);
  assert.equal(sidesReady(db,shift,need),false);
  assert.throws(()=>side({action:"pickup",id:pan.id}),/available/);
  assert.throws(()=>assist(bowl),/return/);
  live.leave(other,shift);
  assert.equal(sidesReady(db,shift,need),true);
  const ready=pullSides(db,shift,need,Date.now());
  assert.equal(ready.portions,1);
  assert.equal(sidesReady(db,shift,need),false);
  live.join(other,shift,{kind:"employee",roleId:"cook"});
  const next=side(bowl);
  assert.ok(next.mixing);
  live.leave(account,shift);
  const relief=db.prepare("SELECT worker_id,ready_at FROM side_batches WHERE id=?").get(next.id);
  assert.match(relief.worker_id,/npc:relief/);
  assert.ok(relief.ready_at<=Date.now()+35000);
});

test("the pass rejects missing sides, then pulls once on the final plating action",t=>{
  const {live,shift,view,stand,send,hot,finish,tick,applianceId}=kitchen(t);
  tick(300000);
  live.advancePrep(Date.now());
  const meal={menuId:"house",orderSide:"Fries",quantity:1};
  const taskId=live.createTask(shift,"chef-plate-inspection",null,null,{...meal,sideOrders:ticketSides(meal,1,false)});
  const claim=()=>send("task.claim",{taskId,visual:true});
  stand("pass");
  assert.throws(claim,/not ready/);
  stand(applianceId);
  const fries=hot(1);
  tick(fries.readyAt-Date.now());
  finish(fries);
  stand("pass");
  claim();
  for(let i=0;i<8;i++){
    const task=view().tasks.find(a=>a.id===taskId);
    const id=randomUUID(),act=()=>send("task.action",{taskId,phase:task.phaseIndex,inputs:visualAnswer(task.challenge)},id);
    tick(3000);
    const response=act();
    if(response.completed){
      assert.equal(response.sidePortions,1);
      assert.equal(act().sidePortions,1);
      assert.equal(view().cleanup.pans,1);
      assert.deepEqual(view().kitchen.sidePans,[]);
      return;
    }
    assert.equal(view().cleanup.pans??0,0);
  }
  assert.fail("The plate never finished");
});

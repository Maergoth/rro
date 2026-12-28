import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { foundRestaurant, getLayout, placeObject, moveObject, repairObject, sellObject } from "../dist/server/layout-service.js";
import {ServiceAfterPrep} from "./serving.mjs";
import { generatePlots } from "../dist/server/plots.js";
import { visualChallenge } from "../dist/server/visual-tasks.js";

const registry=loadContent();
function kitchen(t,structure="Furnished",walking=false) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry);
  const live=new ServiceAfterPrep(db,registry,10,5,false,walking,walking);
  t.after(()=>{live.stop();db.close();});
  const player=username=>signup(db,registry,{
    username,displayName:username,email:username+"@example.invalid",password:randomUUID(),
  }).account;
  const owner=player("Harper");
  const regionId="us-mid-atlantic";
  const plot=generatePlots(owner.characterId).find(p=>p.area==="Rural" && p.structure===structure);
  const house=foundRestaurant(db,registry,owner,{
    regionId,name:"Copper Skillet",finance:true,plotId:plot.id,ownerOptIn:true,
  }).id;
  const place=(definitionId,x,y)=>placeObject(db,registry,owner,house,{definitionId,x,y});
  let installed;
  if(walking && structure==="Empty shell"){
    db.prepare("UPDATE restaurants SET treasury_cents=2000000 WHERE id=?").run(house);
    installed=place("essential-plancha-griddle",4,3);
    for(const [id,x,y] of [["host-stand",0,1],["service-station",0,7],["table-two",4,8],
      ["prep",7,8],["pass",10,8],["dish-machine",9,0],["mop-bucket",14,7]])place(id,x,y);
  }
  const shiftId=live.openShift(house,owner).id;
  // The dry-run supply arrives after the first drawer initialization. Set
  // out four cuts of each kind so these tests can start at the griddle.
  if(walking)db.prepare("UPDATE protein_lots SET drawer_qty=MIN(4,portions) WHERE restaurant_id=?").run(house);
  const hire=(name,roleId)=>{
    const who=player(name);
    db.prepare(`INSERT INTO employments (id, character_id, restaurant_id, region_id, role_id, hired_at)
      VALUES (?, ?, ?, ?, ?, ?)`).run(randomUUID(),who.characterId,house,regionId,roleId,Date.now());
    live.join(who,shiftId,{kind:"employee",roleId});
    return who;
  };
  live.join(owner,shiftId,{kind:"employee",roleId:"cook"});
  const send=(account,type,payload,id=randomUUID())=>live.handleCommand(account,{id,shiftId,type,payload});
  const ticket=(activity="cook-heat-control",priority=999)=>live.createTask(shiftId,activity,null,null,{},priority);
  const read=id=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(id);
  const status=()=>live.snapshot(shiftId).kitchen;
  const claim=(who,taskId=ticket())=>{
    send(who,"task.claim",{taskId,visual:true});
    return {taskId,phase:0,...(walking?{thicknessPct:0,handCut:false}:{})};
  };
  const cookAway=(who=owner)=>{
    const payload=claim(who);
    send(who,"kitchen.start",payload);
    send(who,"kitchen.leave",payload);
    return payload;
  };
  return {db,live,owner,house,shiftId,hire,send,ticket,read,status,claim,place,cookAway,installed};
}

test("a delayed turn is scored at the accepted click even if expiry is due at settlement",t=>{
  const {live,owner,shiftId,read,claim}=kitchen(t);
  const payload=claim(owner);
  const frame=(type,issuedAt)=>live.resolveFrame(shiftId,[{account:owner,commands:[
    {id:randomUUID(),type,shiftId,payload,issuedAt,ageMs:Date.now()-issuedAt},
  ]}])[0][0];
  const started=Date.now();
  assert.equal(frame("kitchen.start",started).result.panActive,true);
  const row=read(payload.taskId);
  const {target,tolerance}=visualChallenge(row,JSON.parse(row.context_json));
  const duration=(target+tolerance+300)*8;
  // Miss the first collection window. The food is overdone on click,
  // but an extra second in transit must not convert that miss to a burn.
  t.mock.timers.tick(duration+1250);
  const turn=frame("kitchen.turn",started+duration-10);
  assert.equal(turn.error,undefined);
  const history=JSON.parse(read(payload.taskId).history_json);
  assert.equal(history.length,1);
  assert.equal(history[0].at,started+duration-10);
  assert.notEqual(history[0].visual.outcome,"Burnt");
});

test("a chicken cut carries its real core temperature and crust through the butter phase and a different cook",t=>{
  const {owner,hire,live,shiftId,read,claim,send,db,house}=kitchen(t,"Empty shell",true);
  db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents,drawer_qty) VALUES(?,'chicken',0,1,300,1)").run(house);
  const partner=hire("Finley","cook");
  db.prepare("UPDATE shift_presences SET position_x=5.5,position_y=5.5 WHERE service_shift_id=?").run(shiftId);
  const board={prices:{},variations:{special:"chicken-quarters"}};
  const id=live.createTask(shiftId,"cook-heat-control",null,null,{menuId:"special",board,standardCut:true},999);
  const ticket=claim(owner,id);
  const current=()=>visualChallenge(read(id),JSON.parse(read(id).context_json));
  const start=send(owner,"kitchen.start",ticket);
  assert.equal(current().targetTempF,165);
  const duration=start.panScale*current().target;
  t.mock.timers.tick(Math.round(duration*.5));
  send(owner,"kitchen.flip",ticket);
  t.mock.timers.tick(Math.round(duration*.48));
  const finish=send(owner,"kitchen.check",ticket).temperatureF;
  assert.ok(finish>=160 && finish<165);
  send(owner,"kitchen.turn",{...ticket,finish:true,rotation:0});
  const baste={taskId:id,phase:1};
  const next=current();
  assert.equal(next.recipe.action,"baste");
  assert.equal(next.recipe.searedMarks,"parallel");
  assert.equal(next.startTempF,finish);
  assert.equal(next.targetTempF,165);
  assert.equal(JSON.parse(read(id).history_json)[0].temperatureF,finish);
  const butter=send(owner,"kitchen.start",baste);
  const first=send(owner,"kitchen.check",baste);
  assert.equal(first.temperatureF,finish);
  assert.match(first.message,/Basting/);
  send(owner,"kitchen.leave",baste);
  const resumed=send(partner,"kitchen.focus",baste);
  assert.equal(resumed.challenge.startTempF,finish);
  t.mock.timers.tick(Math.ceil(butter.panScale*next.target));
  assert.equal(send(partner,"kitchen.check",baste).temperatureF,finish+2);
  send(partner,"kitchen.turn",{...baste,rotation:3});
  assert.equal(JSON.parse(read(id).history_json)[1].temperatureF,finish+2);
  assert.equal(JSON.parse(read(id).context_json).grillCarry,undefined);
});

test("a cook can switch between their hot cuts without a timer reset, stolen pan or leaked cue",t=>{
  const {owner,hire,live,shiftId,claim,send,read,status}=kitchen(t);
  // Both cuts start together. The recipe alone leaves doneness up to each
  // ticket's ID, so a rare second cut could burn before the first hits 95%.
  const steak=()=>claim(owner,live.createTask(shiftId,"cook-heat-control",null,null,{menuId:"house",standardCut:true},999));
  const first=steak();
  send(owner,"kitchen.start",first);
  send(owner,"kitchen.leave",first);
  const second=steak();
  send(owner,"kitchen.start",second);
  const burners=status().burners;
  const other=hire("Micah","cook");
  const focus={...first,from:second.taskId,fromPhase:second.phase,rotation:73};
  const context=job=>JSON.parse(read(job.taskId).context_json);
  const before=context(first);
  t.mock.timers.tick(380);
  assert.throws(()=>send(other,"kitchen.focus",focus),{status:409});
  assert.throws(()=>send(owner,"kitchen.focus",{...focus,phase:2}),{status:409});
  assert.equal(context(second).panAttended,true);
  const result=send(owner,"kitchen.focus",focus);
  assert.equal(result.focused,true);
  assert.equal(result.heatedMs,380);
  assert.equal(result.challenge.senseRoll,undefined);
  assert.equal(context(first).panAt,before.panAt);
  assert.deepEqual(status().burners,burners.map(b=>({...b,attended:b.taskId===first.taskId})));
  assert.equal(context(first).panAttended,true);
  assert.equal(context(second).panAttended,false);
  assert.equal(context(second).panRotation,73);
  assert.throws(()=>send(owner,"kitchen.focus",focus),{status:409});
  t.mock.timers.tick(Math.round(result.panScale*result.challenge.target*.95)-380);
  assert.throws(()=>send(owner,"kitchen.turn",{...first,rotation:999}),{status:400});
  const turned=send(owner,"kitchen.turn",{...first,rotation:90});
  const degrees=Math.round(40+(result.challenge.targetTempF-40)*Math.floor(Math.round(result.panScale*result.challenge.target*.95)/result.panScale)/result.challenge.target);
  assert.equal(turned.assessment.match,100-2*Math.abs(result.challenge.targetTempF-degrees));
  assert.equal(turned.assessment.action,"Sear");
  assert.equal(status().occupied,1);
});

test("last call uses the click, even when the batch spans the closing time",t=>{
  const {live,db,owner,shiftId,ticket,read}=kitchen(t);
  const taskId=ticket("chef-plate-inspection");
  const claim=at=>({id:randomUUID(),type:"task.claim",shiftId,payload:{taskId,visual:true},issuedAt:at,ageMs:Date.now()-at});
  const close=Date.now()+700;
  db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(close,shiftId);
  t.mock.timers.tick(1000);
  const [[before,after]]=live.resolveFrame(shiftId,[{account:owner,commands:[claim(close-1),claim(close+1)]}],false);
  assert.equal(before.result.claimed,true);
  assert.ok(after.error);
  assert.notEqual(read(taskId).state,"claimed");
});

test("only installed sear surfaces count, including the starter and NPC ranges",t=>{
  const {db,live,house,status}=kitchen(t);
  const count=id=>registry.furnitureById.get(id).burners??0;
  for (const [id,burners] of [["range",6],["six-burner-range",6],["plancha-commercial",2],
    ["essential-restaurant-range",5],["precision-restaurant-range",7],["reclaimed-plancha-griddle",2],
    ["essential-combi-oven",0],["precision-fry-station",0],["prep",0],["pass",0]]) assert.equal(count(id),burners,id);
  const layout=getLayout(db,registry,house);
  assert.deepEqual(layout.kitchen,{capacity:6,disabled:0});
  assert.ok(layout.objects.some(o=>o.definitionId==="range"));
  const id=layout.objects.find(o=>o.definitionId==="range").id;
  assert.deepEqual(status(),{capacity:6,disabled:0,appliances:[{id,count:6}],available:6,occupied:0,burners:[],heldMains:[]});
  const npc=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  const neighbor=live.openShift(npc.id,null).id;
  const snapshot=live.snapshot(neighbor);
  assert.ok(snapshot.layout.objects.some(o=>o.definitionId==="range"));
  assert.equal(snapshot.kitchen.capacity,6);
});

test("choosing an occupied burner never redirects a second cook or consumes a portion",t=>{
  const {owner,hire,live,shiftId,db,house,claim,status,send,read}=kitchen(t);
  const other=hire("Morgan","cook");
  const [range]=status().appliances;
  const start=who=>({...claim(who,live.createTask(shiftId,"cook-heat-control",null,null,{menuId:"house"})),
    applianceId:range.id,position:4});
  const first=start(owner),second=start(other);
  const receipt=send(owner,"kitchen.start",first);
  assert.equal(receipt.position,4);
  assert.equal(receipt.applianceId,range.id);
  assert.equal(status().burners[0].position,4);
  const stock=()=>db.prepare("SELECT SUM(portions) AS n FROM protein_lots WHERE restaurant_id=?").get(house).n;
  const before=stock();
  assert.throws(()=>send(other,"kitchen.start",second),/already in use/);
  for(const pos of [0,1.2,"3",7,undefined])assert.throws(()=>send(other,"kitchen.start",{...second,position:pos}),{status:400});
  assert.throws(()=>send(other,"kitchen.start",{...second,applianceId:"missing"}),{status:409});
  assert.equal(stock(),before);
  assert.equal(JSON.parse(read(second.taskId).context_json).panAt,undefined);
  assert.throws(()=>send(other,"kitchen.start",{...second,position:3}),/grill is already in use/);
  assert.equal(stock(),before);
  send(owner,"kitchen.leave",first);
  assert.equal(send(other,"kitchen.start",{...second,position:3}).position,3);
  assert.deepEqual(status().burners.map(b=>b.position),[4,3]);
});

test("a live tuna ticket waits for a cut even with one choice and respects the chosen source",t=>{
  const {owner,db,house,live,shiftId,place,send,status,read}=kitchen(t,"Empty shell",true);
  db.prepare("UPDATE restaurants SET treasury_cents=2000000 WHERE id=?").run(house);
  db.prepare("UPDATE shift_presences SET position_x=5.5,position_y=5.5 WHERE character_id=?").run(owner.characterId);
  const add=db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents,hand_cut,drawer_qty) VALUES(?,?,0,1,10,?,1)");
  add.run(house,"tuna",0);
  add.run(house,"salmon",0);
  const context={menuId:"house",board:{variations:{house:"tuna"},prices:{}}};
  const taskId=live.createTask(shiftId,"cook-heat-control",null,null,context);
  const {challenge}=send(owner,"task.claim",{taskId,visual:true});
  assert.equal(challenge.recipe.protein,"tuna");
  assert.equal(challenge.recipe.proteinLabel,"Tuna");
  const start=(selection={})=>send(owner,"kitchen.start",{taskId,phase:0,...selection});
  assert.throws(()=>start(),/Select a cut/);
  assert.throws(()=>start({thicknessPct:0,protein:"salmon"}),/protein on this ticket/);
  assert.throws(()=>start({thicknessPct:0,handCut:true}),/Out of stock/);
  add.run(house,"tuna",1);
  assert.throws(()=>start({thicknessPct:0}),/hand-cut or pre-sliced/);
  assert.throws(()=>start({thicknessPct:18,handCut:true}),{status:400});
  assert.equal(status().burners.length,0);
  assert.equal(start({thicknessPct:0,handCut:true}).panActive,true);
  assert.equal(JSON.parse(read(taskId).context_json).proteinUsed,"tuna");
  const remaining=db.prepare("SELECT protein,hand_cut FROM protein_lots WHERE restaurant_id=? AND protein IN ('salmon','tuna') ORDER BY protein").all(house);
  assert.deepEqual(remaining.map(r=>[r.protein,r.hand_cut]),[["salmon",0],["tuna",0]]);
});

test("probe, flips and a hot side follow the same cut through handoff and finish",t=>{
  const {owner,db,house,live,shiftId,place,claim,send,read,hire}=kitchen(t,"Empty shell",true);
  const partner=hire("Taylor","chef");
  db.prepare("UPDATE restaurants SET treasury_cents=2000000 WHERE id=?").run(house);
  db.prepare("UPDATE shift_presences SET position_x=5.5,position_y=5.5 WHERE service_shift_id=?").run(shiftId);
  const id=live.createTask(shiftId,"cook-heat-control",null,null,{menuId:"house",orderSide:"Fries",standardCut:true});
  const payload=claim(owner,id);
  const start=send(owner,"kitchen.start",payload);
  const now=Date.now(),probe=send(owner,"kitchen.check",payload);
  assert.equal(probe.temperatureF,40);
  assert.equal(probe.readyToFlip,false);
  assert.equal(probe.checkReadyAt,now+10_000);
  send(owner,"kitchen.leave",payload);
  const {challenge}=send(partner,"kitchen.focus",payload);
  assert.equal(challenge.grillMarks,"parallel");
  assert.equal(challenge.crosshatch,false);
  assert.equal(challenge.recipe.sideArt.id,"fries");
  const cookMs=Math.ceil(start.panScale*challenge.target);
  t.mock.timers.tick(9999);
  assert.throws(()=>send(partner,"kitchen.check",payload),/thermometer/);
  t.mock.timers.tick(1);
  assert.ok(send(partner,"kitchen.check",payload).temperatureF>40);
  t.mock.timers.tick(Math.ceil(cookMs*.5)-10_000);
  assert.equal(send(partner,"kitchen.check",payload).readyToFlip,true);
  assert.equal(send(partner,"kitchen.flip",payload).flipCount,1);
  assert.equal(send(partner,"kitchen.flip",payload).flipCount,2);
  assert.equal(read(id).phase_index,0);
  const side=send(partner,"kitchen.side",payload);
  assert.equal(side.sideSeconds,180);
  t.mock.timers.tick(5000);
  assert.equal(send(partner,"kitchen.side",payload).sideStartedAt,side.sideStartedAt);
  send(partner,"kitchen.leave",payload);
  const resumed=send(owner,"kitchen.focus",payload);
  assert.equal(resumed.challenge.recipe.sideCooking.startedAt,side.sideStartedAt);
  assert.equal(resumed.challenge.flipCount,2);
  assert.throws(()=>send(owner,"kitchen.turn",{...payload,finish:true}),/still cooking/);
  t.mock.timers.tick(cookMs+now-Date.now());
  const result=send(owner,"kitchen.turn",{...payload,finish:true});
  assert.equal(result.completed,true);
  assert.equal(result.assessment.match,90);
});

test("one cook controls a grill and another can take the parked cut without restarting it",t=>{
  const {owner,db,house,live,shiftId,hire,place,claim,send,status,read,installed:a}=kitchen(t,"Empty shell",true);
  const other=hire("Sasha","chef");
  db.prepare("UPDATE restaurants SET treasury_cents=2000000 WHERE id=?").run(house);
  const b=place("plancha-commercial",11,3);
  const stand=(who,at)=>db.prepare("UPDATE shift_presences SET position_x=?,position_y=5.5 WHERE character_id=?")
    .run(at===a?5.5:12.5,who.characterId);
  const job=who=>claim(who,live.createTask(shiftId,"cook-heat-control",null,null,{menuId:"house"}));
  const stock=()=>db.prepare("SELECT SUM(portions) n FROM protein_lots WHERE restaurant_id=?").get(house).n;
  const context=step=>JSON.parse(read(step.taskId).context_json);
  stand(owner,a);
  stand(other,b);
  const first=job(owner);
  send(owner,"kitchen.start",first);
  const second=job(other);
  send(other,"kitchen.start",second);
  assert.deepEqual(status().burners.map(p=>p.attended),[true,true],"separate grills can work concurrently");
  send(other,"kitchen.leave",second);
  assert.throws(()=>send(other,"kitchen.focus",first),/Walk to/);
  stand(other,a);
  assert.throws(()=>send(other,"kitchen.focus",first),/no longer available/);
  assert.throws(()=>send(other,"kitchen.turn",first),/grill is already in use/);
  send(owner,"kitchen.leave",{...first,rotation:62});
  const third=job(owner);
  send(owner,"kitchen.start",third);
  assert.throws(()=>send(other,"kitchen.focus",first),/grill is already in use/);
  send(owner,"kitchen.leave",third);
  const parked=context(first),remaining=stock();
  t.mock.timers.tick(1300);
  assert.throws(()=>send(other,"kitchen.turn",first),/Still cooking/);
  assert.equal(read(first.taskId).claimed_by_character_id,owner.characterId,"a premature turn cannot steal a pan");
  const resumed=send(other,"kitchen.focus",first);
  assert.equal(resumed.heatedMs,1300);
  assert.equal(resumed.rotation,62);
  assert.equal(read(first.taskId).claimed_by_character_id,other.characterId);
  for(const key of ["panAt","burner","burnerPosition","burnerObjectId","visualStartedAt","thicknessPct","proteinUsed"])
    assert.equal(context(first)[key],parked[key]);
  assert.equal(context(first).claimedRoleId,"chef");
  assert.equal(status().burners.find(b=>b.taskId===first.taskId).attended,true);
  assert.throws(()=>send(owner,"kitchen.focus",third),/grill is already in use/);
  send(other,"kitchen.leave",{...first,rotation:90});
  t.mock.timers.tick(Math.ceil(resumed.panScale*resumed.challenge.target)-1300);
  const done=send(owner,"kitchen.turn",first);
  assert.ok(done.success && done.completed);
  assert.equal(read(first.taskId).claimed_by_character_id,owner.characterId);
  assert.equal(stock(),remaining);
});

test("an unattended NPC pan resumes as human work and stops receiving automatic turns",t=>{
  const {owner,db,house,live,shiftId,place,claim,send,status,read}=kitchen(t,"Empty shell",true);
  db.prepare("UPDATE restaurants SET treasury_cents=2000000 WHERE id=?").run(house);
  db.prepare("UPDATE shift_presences SET position_x=5.5,position_y=5.5 WHERE character_id=?").run(owner.characterId);
  const job=claim(owner,live.createTask(shiftId,"cook-heat-control",null,null,{menuId:"house"}));
  send(owner,"kitchen.start",job);
  // Rebuild a stored NPC pan with the real cut, clock and burner above.
  db.prepare(`UPDATE service_tasks SET claimed_by_character_id=NULL,context_json=json_set(
      json_remove(context_json,'$.panAttended'),'$.npcPan',json('true'),'$.npcLevel',5,'$.npcSlot','line')
    WHERE id=?`).run(job.taskId);
  assert.equal(status().burners[0].workerId,"npc:"+job.taskId);
  assert.equal(status().burners[0].attended,false);
  const focused=send(owner,"kitchen.focus",job);
  assert.equal(status().burners[0].workerId,owner.characterId);
  const context=JSON.parse(read(job.taskId).context_json);
  for(const key of ["npcPan","npcSlot","npcLevel"])assert.equal(context[key],undefined);
  t.mock.timers.tick(Math.ceil(focused.panScale*focused.challenge.target));
  live.simulateNpc(shiftId,Date.now()-1000);
  assert.equal(read(job.taskId).state,"claimed");
  assert.ok(send(owner,"kitchen.turn",{...job,rotation:90}).success);
});

test("a second griddle supports claiming, starting, checking and refocusing only its own pans in reach",t=>{
  const {owner,db,house,live,shiftId,place,claim,send,status,installed:a}=kitchen(t,"Empty shell",true);
  db.prepare("UPDATE restaurants SET treasury_cents=2000000 WHERE id=?").run(house);
  const b=place("plancha-commercial",11,3);
  const stand=(x,y)=>db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?")
    .run(x,y,owner.characterId);
  const job=()=>claim(owner,live.createTask(shiftId,"cook-heat-control",null,null,{menuId:"house"}));
  const view=()=>live.view(live.snapshot(shiftId),owner.characterId);
  stand(12.5,5.5);
  const first=job();
  assert.throws(()=>send(owner,"kitchen.start",{...first,applianceId:a.id,position:2}),/Walk to/);
  const hot=send(owner,"kitchen.start",{...first,applianceId:b.id,position:2});
  assert.equal(hot.applianceId,b.id);
  assert.equal(hot.position,2);
  send(owner,"kitchen.leave",first);
  const task=view().tasks.find(t=>t.id===first.taskId);
  assert.equal(task.stop.x,12.5);
  assert.equal(task.context.panArt.action,"grill");
  assert.equal(task.context.panArt.heat,0);
  assert.equal(task.context.panAt,undefined);
  assert.equal(task.challenge,undefined);
  stand(5.5,5.5);
  assert.throws(()=>send(owner,"kitchen.focus",first),/Walk to/);
  assert.throws(()=>send(owner,"kitchen.turn",first),/Walk to/);
  assert.throws(()=>send(owner,"floor.check",{spotId:"kitchen",applianceId:b.id}),/Move closer/);
  send(owner,"floor.check",{spotId:"kitchen",applianceId:a.id});
  assert.equal(view().checkResult.pans,undefined);
  stand(12.5,5.5);
  const focused=send(owner,"kitchen.focus",first);
  assert.equal(focused.applianceId,b.id);
  assert.equal(focused.position,2);
  send(owner,"kitchen.leave",first);
  send(owner,"floor.check",{spotId:"kitchen"});
  assert.equal(view().checkResult.pans[0].taskId,first.taskId);
  const second=job();
  assert.equal(send(owner,"kitchen.start",second).applianceId,b.id);
  send(owner,"kitchen.leave",second);
  assert.equal(status().available,2);
  assert.throws(job,/No free burners here/);
  stand(5.5,5.5);
  assert.equal(send(owner,"kitchen.start",job()).applianceId,a.id);
});

test("the final burner goes to the first actual start across all roles, with no private fallback",t=>{
  const {db,live,house,shiftId,owner,hire,cookAway,claim,status,send,ticket}=kitchen(t);
  const cook=hire("Jordan","cook"), cover=hire("Blake","server");
  assert.equal(live.openShift(house,cook).id,shiftId);
  assert.equal(db.prepare("SELECT count(*) n FROM service_shifts WHERE restaurant_id=?").get(house).n,1);
  for(let i=0;i<5;i++) cookAway();
  const final=claim(cook),waiting=claim(cover);
  assert.equal(status().available,1);
  const command=send(cook,"kitchen.start",final,"last");
  assert.deepEqual(send(cook,"kitchen.start",final,"last"),command);
  assert.equal(command.panLabel,"Pan 6");
  assert.equal(status().available,0);
  assert.throws(()=>send(cover,"kitchen.start",waiting),/All 6 burners/);
  assert.throws(()=>send(owner,"task.claim",{taskId:ticket()}),/All 6 burners/);
  assert.throws(()=>claim(owner),/All 6 burners/);
  send(cook,"kitchen.turn",final);
  assert.equal(status().available,1);
  assert.equal(send(cover,"kitchen.start",waiting).panLabel,"Pan 6");
  assert.throws(()=>send(cook,"kitchen.start",{...final,phase:1}),/All 6 burners/);
  assert.equal(status().burners.at(-1).workerId,cover.characterId);
  live.leave(owner,shiftId);
  assert.equal(status().occupied,1);
  t.mock.timers.tick(30000);
  live.tick();
  assert.equal(status().available,6);
  assert.equal(status().occupied,0);
});

test("a bare shell needs a real installation, and broken or disabled equipment needs repair",t=>{
  const {db,live,owner,house,shiftId,send,ticket,status,claim,place,read}=kitchen(t,"Empty shell");
  assert.equal(status().capacity,0);
  const task=ticket();
  assert.throws(()=>claim(owner,task),/No burners installed/);
  const prep=claim(owner,ticket("cook-mise-plan"));
  send(owner,"task.release",prep);
  const griddle=place("essential-plancha-griddle",4,3);
  assert.deepEqual(griddle.layout.kitchen,{capacity:2,disabled:0});
  const pending=claim(owner,task);
  const set=db.prepare("UPDATE object_instances SET state=?, wear=? WHERE id=?");
  for (const [state,wear] of [["disabled",0],["operational",100],["broken",0]]) {
    set.run(state,wear,griddle.id);
    assert.equal(status().capacity,0);
    assert.equal(status().disabled,2);
    assert.throws(()=>send(owner,"kitchen.start",pending),/No working burners/);
    assert.equal(read(task).action_count,0);
  }
  const repair=repairObject(db,registry,owner,house,griddle.id);
  assert.deepEqual(repair.layout.kitchen,{capacity:2,disabled:0});
  set.run("worn",76,griddle.id);
  assert.equal(status().available,2);
  send(owner,"kitchen.start",pending);
  assert.equal(status().available,1);
  const point=live.view(live.snapshot(shiftId),owner.characterId).checkSpots.find(s=>s.id==="kitchen");
  assert.deepEqual([point.markerX,point.markerY],[5.5,4]);
  assert.throws(()=>sellObject(db,registry,owner,house,griddle.id),/Finish the pans/);
  assert.throws(()=>moveObject(db,registry,owner,house,griddle.id,{x:1,y:2}),/Finish the pans/);
  send(owner,"kitchen.turn",pending);
  send(owner,"task.release",pending);
  assert.equal(sellObject(db,registry,owner,house,griddle.id).layout.kitchen.capacity,0);
  assert.throws(()=>claim(owner),/No burners installed/);
});

test("multiple appliances add distinct positions and a single cook can use them all",t=>{
  const {db,live,house,shiftId,owner,send,claim,place,cookAway,status}=kitchen(t,"Empty shell");
  db.prepare("UPDATE restaurants SET treasury_cents=2000000 WHERE id=?").run(house);
  // Furnished variants can already have prep counters or storage here.
  place("range",2,2);
  const range=place("six-burner-range",8,2);
  const plancha=place("plancha-commercial",10,7);
  assert.equal(plancha.layout.kitchen.capacity,14);
  const hot=Array.from({length:14},()=>cookAway());
  const {burners}=status();
  assert.equal(new Set(burners.map(b=>b.applianceId+"/"+b.position)).size,14);
  assert.equal(burners.filter(b=>b.applianceId===range.id).length,6);
  assert.equal(burners.filter(b=>b.applianceId===plancha.id).length,2);
  assert.throws(()=>claim(owner),/All 14 burners/);
  send(owner,"floor.check",{spotId:"kitchen"});
  const view=()=>live.view(live.snapshot(shiftId),owner.characterId);
  for(let i=0;i<120 && view().walkingTo;i++)live.applyMovement(.25);
  assert.deepEqual(view().checkResult.pans.map(p=>p.taskId),hot.map(p=>p.taskId));
  const griddle=burners.filter(b=>b.applianceId===plancha.id);
  for(const {taskId} of griddle) send(owner,"kitchen.turn",{taskId,phase:0});
  assert.equal(sellObject(db,registry,owner,house,plancha.id).layout.kitchen.capacity,12);
  assert.equal(status().available,0);
  assert.deepEqual(status().burners,burners.filter(b=>b.applianceId!==plancha.id));
});

test("NPCs cannot skip the equipment constraint and may prep while the line is blocked",t=>{
  const {db,owner,live,shiftId,place,ticket,cookAway,read,status}=kitchen(t,"Empty shell");
  const hot=ticket("cook-heat-control",9999);
  const prep=ticket("cook-mise-plan",9000);
  t.mock.timers.tick(16000);
  live.simulateNpc(shiftId);
  assert.equal(read(hot).state,"open");
  assert.equal(read(prep).state,"completed");
  place("essential-plancha-griddle",2,4);
  const a=cookAway(),b=cookAway();
  assert.equal(status().available,0);
  live.simulateNpc(shiftId);
  assert.equal(read(hot).state,"open");
  for (const step of [a,b]) {
    assert.equal(read(step.taskId).claimed_by_character_id,owner.characterId);
    assert.equal(read(step.taskId).action_count,0);
  }
  assert.equal(db.prepare("SELECT count(*) n FROM review_evidence WHERE source_task_id=?").get(hot).n,0);
  live.leave(owner,shiftId);
  live.simulateNpc(shiftId);
  assert.equal(read(hot).state,"completed");
  assert.equal(status().available,2);
});

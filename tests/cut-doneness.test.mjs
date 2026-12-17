import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {panFailure,panHeat,panReading,panScale} from "../dist/server/pans.js";
import {portionFor} from "../dist/server/portions.js";
import {visualChallenge} from "../dist/server/visual-tasks.js";

function sear(id,menuId,phase=0,context={},party_id=null) {
  return visualChallenge({id,party_id,owner_role_id:"cook",activity_id:"cook-heat-control",phase_index:phase},
    {menuId,course:1,...context});
}

const idealMs=({baseSeconds,thicknessPct})=>baseSeconds*1000*(1+thicknessPct/100);

test("guests choose doneness and cooks choose thickness without changing the requested finish",()=>{
  for(const menu of ["house","special","tasting"]) {
    const standards=new Map();
    for(let n=0;n<384;n++){
      const id="cut-"+n;
      const thicknessPct=[-12,-6,0,6,12][n%5];
      const order=sear(id,menu);
      assert.equal(order.recipe.portion.thicknessPct,0);
      const challenge=sear(id,menu,0,{thicknessPct});
      const {portion}=challenge.recipe;
      assert.ok(portion.doneness && portion.baseSeconds>0);
      assert.deepEqual(portion,{...order.recipe.portion,thicknessPct});
      assert.equal(order.target,challenge.target);
      const replay=sear(id,menu,0,{thicknessPct,visualSenseRank:3,visualStartedAt:9999});
      assert.deepEqual(replay.recipe.portion,portion);
      assert.equal(replay.target,challenge.target);
      if(standards.has(portion.doneness)){
        assert.deepEqual(standards.get(portion.doneness),[challenge.target,portion.baseSeconds]);
      }else standards.set(portion.doneness,[challenge.target,portion.baseSeconds]);
      const ready=panScale(challenge)*challenge.target;
      assert.ok(Math.abs(ready-idealMs(portion))<=1,"the grill must apply thickness to nominal seconds");
      // The scale is fractional and the heat clock rounds down. Bracket
      // the crossover within one millisecond of the intended cook time.
      const elapsed=Math.round(idealMs(portion));
      assert.ok(panHeat(challenge,0,elapsed-1)<challenge.target);
      assert.ok(panHeat(challenge,0,elapsed+1)>=challenge.target);
      assert.equal(panReading(challenge,0,elapsed,true),"Ready to finish");
      assert.equal(panFailure(challenge,0,0,elapsed),null);
    }
    const finishes=["Rare","Medium rare","Medium","Medium well","Well done"];
    assert.deepEqual([...standards.keys()].sort(),[...finishes].sort());
    for(let i=1;i<finishes.length;i++){
      const [heat,seconds]=standards.get(finishes[i]);
      const [priorHeat,priorSeconds]=standards.get(finishes[i-1]);
      assert.ok(heat>priorHeat && seconds>priorSeconds);
    }
  }
});

test("a table keeps its requested cut across task IDs while chicken has one doneness",()=>{
  const a=sear("oven-a","special",0,{},"party-101");
  const b=sear("oven-b","special",0,{},"party-101");
  assert.deepEqual(a.recipe.portion,b.recipe.portion);
  assert.equal(a.target,b.target);
  const chicken=Array.from({length:128},(_,i)=>portionFor("chicken","bird-"+i,1500,6,false));
  assert.equal(chicken[0].doneness,"Well done");
  assert.equal(new Set(chicken.map(p=>p.doneness)).size,1);
  assert.equal(new Set(chicken.map(p=>p.baseSeconds)).size,1);
  assert.ok(chicken.every(p=>p.thicknessPct===0));
});

test("practice teaches a standard medium and pricing never speeds up the same cut",()=>{
  for(const menu of ["house","special","tasting"]){
    const practice=sear("practice",menu,0,{practice:true});
    assert.equal(practice.recipe.portion.doneness,"Medium");
    assert.equal(practice.recipe.portion.thicknessPct,0);
    for(let n=0;n<64;n++){
      const id="cost-"+n;
      const basic=sear(id,menu,0,{thicknessPct:12}),paid=sear(id,menu,0,{orderCents:2500,thicknessPct:12});
      assert.deepEqual(paid.recipe.portion,basic.recipe.portion);
      assert.equal(panScale(paid),panScale(basic));
      assert.ok(paid.timeLimitMs>idealMs(paid.recipe.portion));
    }
  }
});

test("butter, onions and the grilled tomato course use their own timing",()=>{
  for(const [phase,course,action,target,seconds] of [
    [1,1,"baste",3500,60],[2,1,"onion",3900,90],[0,2,"grill",1450,240],
  ]){
    const challenge=sear("duo","tasting",phase,{course,thicknessPct:12});
    assert.equal(challenge.recipe.action,action);
    assert.ok(!challenge.recipe.portion);
    assert.equal(challenge.target,target);
    assert.equal(challenge.recipe.stageSeconds,seconds);
    assert.equal(Math.round(panScale(challenge)*target),seconds*1000);
    const paid=sear("duo","tasting",phase,{course,orderCents:2500});
    assert.ok(paid.timeLimitMs>seconds*1000);
    assert.equal(panScale(paid),panScale(challenge));
    const drill=sear("duo","tasting",phase,{course,practice:true});
    assert.equal(drill.recipe.stageSeconds,seconds);
    assert.equal(panScale(drill),panScale(challenge));
  }
});

test("the selected thickness survives a focus swap and never sets the egg timer automatically",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close();});
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  const shiftId=live.openShift(house.id,null).id;
  const hire=(name,roleId)=>{
    const {account}=signup(db,reg,{username:name,displayName:name,email:name+"@test.invalid",password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,house.id,house.region_id,roleId,Date.now());
    live.join(account,shiftId,{kind:"employee",roleId});
    return account;
  };
  const cook=hire("LineCook","cook"), manager=hire("ShiftLead","manager");
  db.prepare("UPDATE object_instances SET equipment_rank=2 WHERE restaurant_id=? AND definition_id='range'").run(house.id);
  const send=(type,payload)=>live.handleCommand(cook,{shiftId,id:randomUUID(),type,payload});
  const view=who=>live.view(live.snapshot(shiftId),who.characterId);
  const partyId=view(cook).parties[0].id;
  const create=()=>live.createTask(shiftId,"cook-heat-control",partyId,null,{menuId:"special",course:1,unitCents:0},110);
  const taskId=create(), step={taskId,phase:0};
  const ticket=who=>view(who).tasks.find(t=>t.id===taskId);
  const preview=ticket(cook).steps[0].challenge.recipe.portion;
  assert.ok(preview.doneness && preview.baseSeconds>0);
  assert.ok(!("thicknessPct" in preview));
  const claimed=send("task.claim",{taskId,visual:true}).challenge;
  assert.deepEqual(claimed.recipe.portion,preview);
  assert.deepEqual(ticket(cook).challenge.recipe.portion,preview);
  assert.equal(view(cook).kitchen.timers[0].alarm,null);
  const stock=view(cook).proteinDrawer;
  const chosen=stock.find(bin=>bin.protein==="steak" && bin.thickness!==0 && bin.portions>0);
  assert.ok(chosen);
  assert.throws(()=>send("kitchen.start",{...step,thicknessPct:-100}));
  assert.deepEqual(view(cook).proteinDrawer,stock);
  const started=send("kitchen.start",{...step,thicknessPct:chosen.thickness,seconds:1});
  const remaining=view(cook).proteinDrawer;
  const consumed=remaining.find(bin=>bin.protein===chosen.protein && bin.thickness===chosen.thickness);
  assert.equal(consumed?.portions??0,chosen.portions-1);
  const {thicknessPct,...nominal}=started.portion;
  assert.deepEqual(nominal,preview);
  assert.equal(thicknessPct,chosen.thickness);
  assert.ok(Math.abs(started.panScale*claimed.target-idealMs(started.portion))<=1);
  assert.equal(view(cook).kitchen.timers[0].alarm,null);
  assert.equal(ticket(manager).challenge,undefined);
  send("kitchen.leave",{...step,rotation:90});
  const other=create();
  send("task.claim",{taskId:other,visual:true});
  const focused=send("kitchen.focus",{...step,from:other,fromPhase:0,rotation:0});
  assert.deepEqual(focused.portion,started.portion);
  assert.equal(focused.panScale,started.panScale);
  assert.deepEqual(view(cook).proteinDrawer,remaining);
  t.mock.timers.tick(Math.ceil(started.panScale*claimed.target));
  const turn=send("kitchen.turn",{...step,rotation:90});
  assert.ok(turn.success);
  assert.equal(view(cook).kitchen.timers[0].alarm,null);
});

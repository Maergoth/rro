import test from "node:test";
import assert from "node:assert/strict";
import {visualChallenge} from "../dist/server/visual-tasks.js";
import {panScale} from "../dist/server/pans.js";
import {standardsFor} from "../dist/server/guest-standards.js";
import {spendingRoom} from "../dist/server/menu-demand.js";
import {lampPenalty,mealTargetMs,needsRefire,originalCookMs,recipeTime,refireThresholdMs} from "../dist/server/plate-timing.js";
import {grillFit} from "../dist/server/grill-cooking.js";

test("a held plate ages five points per ten minutes independently of recipe duration",()=>{
  for(const cook of [12_000,180_000,540_000]){
    assert.deepEqual([-1,0,119999,120000,600000,1200000,24000000].map(t=>lampPenalty(t,cook,true)),[0,0,0,1,5,10,100]);
  }
});

test("the first flip is best halfway through, additive with later flips",()=>{
  const score=(firstFlipHeat,flips=1,flipRequired=true)=>
    grillFit({target:200,firstFlipHeat,flipRequired},200,flips).accuracy;
  assert.deepEqual([0,50,100,150,199,300].map(x=>score(x)),[90,95,100,95,90,90]);
  assert.equal(score(50,2),85);
  assert.equal(score(199,0,false),100);
  assert.equal(score(undefined),100);
});

const heat={id:"grill",party_id:"T2",owner_role_id:"cook",activity_id:"cook-heat-control",phase_index:0};

test("delivery promises and standard heat times cover each course independently",()=>{
  for(const [menu,course,tomato,targetSeconds,cookMs] of [
    ["house",1,false,900,480000],["special",1,false,900,540000],["tasting",1,true,480,240000],["tasting",2,false,900,570000],
    // Legacy in-flight pairs and single extra steaks carry no plate marker.
    ["tasting",1,undefined,900,570000],["tasting",2,undefined,480,240000],
  ]){
    assert.deepEqual(recipeTime(menu,course,tomato),{targetSeconds,cookMs});
    assert.equal(mealTargetMs(menu,course,tomato),1000*targetSeconds);
    assert.equal(visualChallenge(heat,{menuId:menu,course,tomato}).recipe.targetSeconds,targetSeconds);
  }
  assert.deepEqual(recipeTime(null),recipeTime("house"));
});

test("lamp uses the intended full cook, including thickness and later stages but excluding idle time",()=>{
  const ctx={menuId:"tasting",course:1,orderCents:2500,thicknessPct:-12};
  const stages=[0,1,2].map(phase_index=>visualChallenge({...heat,phase_index},ctx));
  const intended=stages.reduce((sum,c)=>sum+Math.round(c.target*panScale(c)),0);
  const resumed=originalCookMs({...heat,phase_index:2},{...ctx,panAt:158,visualStartedAt:100000});
  assert.equal(resumed,intended);
  assert.ok(resumed>400000);
  assert.ok(resumed<originalCookMs(heat,{...ctx,thicknessPct:12}));
  assert.equal(originalCookMs(heat,{...ctx,course:2}),240000);
  assert.equal(originalCookMs(heat,{}),480000);
});

test("lamp gives transfer grace, a gradual per-plate loss and a single cap",()=>{
  assert.deepEqual([-100,0,12000,12999,13000,27000,42000,120000].map(age=>lampPenalty(age,15000)),
    [0,0,0,0,1,15,30,30]);
  assert.ok(lampPenalty(16500,11800)>lampPenalty(16500,20400));
});

test("strict diners return food sooner at an inclusive deterministic threshold, even on a short course",()=>{
  assert.deepEqual([0,50,100].map(s=>refireThresholdMs(15000,s)),[120000,90000,15000]);
  assert.deepEqual([0,50,100].map(s=>refireThresholdMs(5800,s)),[52600,41000,12000]);
  for(const cook of [5800,11800,15000,20400,240000,480000,540000,570000]){
    let previous=Infinity;
    for(let standards=0;standards<=100;standards++){
      const limit=refireThresholdMs(cook,standards);
      assert.ok(limit<previous && limit>=12000);
      assert.equal(needsRefire(limit-1,cook,standards),false);
      assert.equal(needsRefire(limit,cook,standards),true);
      previous=limit;
    }
  }
});

test("ordinary demanding guests accept a well-made burger at 17s and a steak at 20s",()=>{
  const burger=recipeTime("house").cookMs,steak=recipeTime("special").cookMs;
  assert.ok(lampPenalty(17000,burger)>0);
  for(const standards of [0,50,80,92,96,97,98,99,100]){
    assert.equal(needsRefire(17000,burger,standards,85),standards>=99);
    assert.equal(needsRefire(20000,steak,standards,100),standards>=99);
    assert.equal(refireThresholdMs(burger,standards),refireThresholdMs(burger,standards,90));
  }
  assert.equal(needsRefire(17000,burger,92,45),true);
  assert.equal(needsRefire(17000,burger,50,45),false);
  assert.equal(needsRefire(72000,burger,50,90),false);
  assert.equal(refireThresholdMs(burger,50,90),252000);
  assert.equal(needsRefire(252000,burger,50,90),true);
  for(const ms of [7900,9000,11800,14700,16464])assert.equal(needsRefire(17000,ms,98,85),false);
});

test("17s returns on good burgers remain rare across the actual open-menu budget and standards draws",()=>{
  // Exhaust all 100 percentile buckets and 101 diner rolls. Using the full
  // menu with a basic burger and soda means every budget is eligible.
  for(const [rating,localDemand,expected] of [[2.5,65,4],[3.5,75,8],[5,100,15]]){
    let returned=0;
    for(let i=0;i<100;i++){
      const room=spendingRoom({rating,localDemand},(i+.5)/100);
      for(let roll=0;roll<=100;roll++){
        const standards=standardsFor(room,roll);
        if(needsRefire(17000,480000,standards,90))returned++;
      }
    }
    assert.equal(returned,expected);
    assert.ok(returned/10100<.002);
  }
});

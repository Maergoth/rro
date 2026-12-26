import test from "node:test";
import assert from "node:assert/strict";
import {drinkIds,drinks,drawDrink,drinkById} from "../dist/server/menu.js";
import {visualChallenge,judgeStep} from "../dist/server/visual-tasks.js";
import {matchPercent} from "../dist/server/work-assessment.js";

test("plain soda is the common order, and an edited bar rolls only its own drinks",t=>{
  let roll=0;
  t.mock.method(Math,"random",()=>roll);
  const counts={};
  // The starter board keeps the five original weighted choices. Dedicated
  // soft drink slots join the guest roll only after an owner posts them.
  assert.deepEqual(drinkIds,["orange","berry","lime","soda","sunset"]);
  for(let i=0;i<100;i++){
    roll=(i+.5)/100;
    const key=drawDrink(drinkIds).id;
    counts[key]=(counts[key]??0)+1;
  }
  assert.deepEqual(counts,{soda:55,lime:20,orange:14,berry:8,sunset:3});
  assert.equal(drawDrink(["berry","lime"]).id,"berry");
  roll=.7;
  assert.equal(drawDrink(["berry","lime"]).id,"lime");
  assert.equal(drawDrink(["tap-cola"]).id,"tap-cola");
  for(const item of drinks.slice(drinkIds.length)){
    assert.ok(item.id.startsWith("tap-"));
    assert.equal(drawDrink([item.id]),item);
  }
  assert.throws(()=>drawDrink([]),{status:500});
  assert.equal(drinkById("soda").steps,1);
  assert.equal(drinkById("lime").steps,2);
  assert.equal(drinkById("sunset").steps,3);
  assert.equal(drinkById("sunset").cents,1200);
  assert.deepEqual(["soda","lime","orange","berry","sunset"].map(k=>drinkById(k).toleranceMs),[320,260,230,230,145]);
});

for(const drink of drinks)test(`Bar recipe · ${drink.label} measures ${drink.steps} ${drink.steps===1?"pour":"pours"} in one glass`,()=>{
  const context={drinkId:drink.id,menuId:"house",orderCents:1800};
  const ticket={id:"bar-test",activity_id:"server-beverage-discovery",owner_role_id:"server"};
  const steps=drink.mix.map((_,phase_index)=>visualChallenge({...ticket,phase_index},context));
  assert.equal(steps[0].mix.parts.reduce((sum,p)=>sum+p.ml,0),drink.ml);
  assert.equal(new Set(steps.map(c=>c.sequence[0])).size,drink.steps);
  for(const c of steps){
    const part=drink.mix[c.recipe.phase];
    assert.equal(c.target,part.ml*part.msPerMl);
    assert.equal(c.mix.parts[c.mix.slots[c.sequence[0]]].label,part.label);
    assert.deepEqual(c.mix.slots,steps[0].mix.slots);
    const judge=(inputs,when=3000)=>judgeStep(c,inputs,when,0);
    assert.throws(()=>judge([c.target]),{status:400});
    assert.throws(()=>judge([drink.steps,c.target]),{status:400});
    assert.throws(()=>judge([1,5001]),{status:400});
    assert.throws(()=>judge(c.sequence,0),{status:400});
    assert.equal(judge(c.sequence).success,true);
    assert.equal(matchPercent(c,c.sequence,judge(c.sequence)),100);
    if(drink.steps>1){
      const wrong=[(c.sequence[0]+1)%drink.steps,c.target];
      assert.equal(judge(wrong).success,false);
      assert.match(judge(wrong).outcome,/Wrong bottle/);
      assert.equal(matchPercent(c,wrong,judge(wrong)),0);
    }
    assert.equal(judge(c.sequence,c.timeLimitMs+1).outcome,"Time expired");
    assert.match(judge([c.sequence[0],c.target-c.tolerance-1]).outcome,/short/);
    const near=[c.sequence[0],c.target+c.tolerance+40];
    assert.match(judge(near).outcome,/over/);
    const learned=visualChallenge({...ticket,phase_index:c.recipe.phase},{...context,visualPourMs:40});
    assert.deepEqual(learned.mix,c.mix);
    assert.equal(judgeStep(learned,near,3000,0).success,true);
  }
});

test("water temperature, steep time, tamp and measured extraction affect only brewed drinks",()=>{
  const ticket={id:"brew",activity_id:"server-beverage-discovery",owner_role_id:"server",phase_index:0};
  const trial=(id,temperature,slot="soda")=>visualChallenge(ticket,{drinkId:slot,menuId:"house",orderCents:1800,
    board:{variations:{[slot]:id},prices:{}},servingDetails:temperature?{course:"drink",temperature}:undefined});
  for(const [id,method] of [["black-tea","tea"],["mint-tea","tea"],["coffee","coffee"],["espresso","coffee"]]){
    const c=trial(id);
    assert.equal(c.brew.method,method);
    const [slot,heat,technique,fill]=c.sequence;
    const duration=fill+(c.brew.steepMs??0);
    const judge=(values,elapsed=duration)=>judgeStep(c,values,elapsed,0);
    assert.ok(judge(c.sequence).success);
    assert.equal(matchPercent(c,c.sequence,judge(c.sequence)),100);
    for(const inputs of [[slot,75,technique,fill],[slot,heat,10,fill],[slot,heat,technique,fill-500]]){
      const result=judge(inputs);
      assert.ok(!result.success && result.modifier<0);
      assert.ok(matchPercent(c,inputs,result)<100);
    }
    assert.throws(()=>judge([0,fill]),{status:400});
    assert.throws(()=>judge([0,101,technique,fill]),{status:400});
    assert.throws(()=>judge(c.sequence,duration-251),{status:400});
    if(method==="coffee")assert.throws(()=>judge([0,heat,101,fill]),{status:400});
    if(method==="tea")assert.match(judge([0,heat,technique+500,fill],duration+500).outcome,/too long/);
    if(id!=="espresso")assert.equal(trial(id,"cold").brew,undefined);
  }
  assert.equal(trial("latte","hot","berry").brew,undefined);
});

test("a legacy lime soda already on the mint recipe's last pour remains finishable",()=>{
  const ticket={id:"lime",activity_id:"server-beverage-discovery",owner_role_id:"server",phase_index:2};
  const old=visualChallenge(ticket,{menuId:"house",drinkId:"lime"});
  assert.deepEqual(old.mix.parts.map(p=>p.label),["Lime","Mint","Soda"]);
  assert.equal(old.recipe.ml,390);
  assert.equal(judgeStep(old,old.sequence,2500,0).success,true);
});

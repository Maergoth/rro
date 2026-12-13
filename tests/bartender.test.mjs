import test from "node:test";
import assert from "node:assert/strict";
import {drinks,drawDrink,drinkById} from "../dist/server/menu.js";
import {visualChallenge,judgeStep} from "../dist/server/visual-tasks.js";
import {matchPercent} from "../dist/server/work-assessment.js";

test("plain soda is the common order, and an edited bar rolls only its own drinks",t=>{
  let roll=0;
  t.mock.method(Math,"random",()=>roll);
  const counts={};
  const all=drinks.map(d=>d.id);
  for(let i=0;i<100;i++){
    roll=(i+.5)/100;
    const key=drawDrink(all).id;
    counts[key]=(counts[key]??0)+1;
  }
  assert.deepEqual(counts,{soda:55,lime:20,orange:14,berry:8,sunset:3});
  assert.equal(drawDrink(["berry","lime"]).id,"berry");
  roll=.7;
  assert.equal(drawDrink(["berry","lime"]).id,"lime");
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

test("a legacy lime soda already on the mint recipe's last pour remains finishable",()=>{
  const ticket={id:"lime",activity_id:"server-beverage-discovery",owner_role_id:"server",phase_index:2};
  const old=visualChallenge(ticket,{menuId:"house",drinkId:"lime"});
  assert.deepEqual(old.mix.parts.map(p=>p.label),["Lime","Mint","Soda"]);
  assert.equal(old.recipe.ml,390);
  assert.equal(judgeStep(old,old.sequence,2500,0).success,true);
});

import assert from "node:assert/strict";
import test from "node:test";
import {furnishings,homeFloors,homePlan} from "../dist/server/home-layout.js";
import {homeSnapshot} from "../dist/server/home-snapshot.js";
import {homeModel} from "../dist/server/housing.js";

test("street windows show authorized designs at their rotated centers without exposing IDs or private fixtures",()=>{
  const plan=homePlan(homeModel("townhouse"));
  const floors=homeFloors(plan);
  const outside=homeSnapshot(plan,false);
  const empty=homeSnapshot(plan,true);
  for(const [index,level] of empty.levels.entries()){
    assert.deepEqual(outside.levels[index],{windows:level.windows});
    assert.deepEqual(level.steps,[plan.stairs.x,plan.stairs.y]);
    assert.deepEqual(level.controls,[...new Set(floors[index].switches.map(s=>s.y*plan.width+s.x))]);
    assert.deepEqual(Object.keys(level).sort(),["controls","pieces","steps","stripes","walls","windows"]);
  }
  for(const [i,item] of furnishings.entries()){
    const floor=i%floors.length;
    const piece={id:"private-piece-"+i,definitionId:item.id,x:.5,y:1,rotation:i%4*90};
    floors[floor].objects=[piece];
    assert.deepEqual(homeSnapshot(plan,false),outside,item.id);
    const {levels}=homeSnapshot(plan,true);
    const {width:w,height:h}=item;
    const row=[item.id,piece.x+(piece.rotation%180?h:w)/2,piece.y+(piece.rotation%180?w:h)/2,piece.rotation,w,h];
    if(item.family)row.push(item.category);
    if(item.collection)row.push(item.collection);
    assert.deepEqual(levels[floor].pieces,[row],item.id);
    assert.deepEqual(levels[1-floor].pieces,[],item.id);
    floors[floor].objects=[];
  }
});

test("window snapshots group matching wall finishes and hide them from strangers",()=>{
  const plan=homePlan(homeModel("townhouse"));
  for(const wall of plan.walls)if(wall.edge==="north"&&wall.y===0)wall.wallStyleId="lilac-plaster";
  plan.walls.push({edge:"east",x:4,y:5,wallStyleId:"oak-panel",openingType:"solid"});
  const [inside]=homeSnapshot(plan,true).levels;
  assert.deepEqual(inside.lining,[[0,0,plan.width,"lilac-plaster"]]);
  assert.ok(inside.walls.some(row=>row[4]==="oak-panel"));
  assert.deepEqual(homeSnapshot(plan,false).levels[0],{windows:inside.windows});
});

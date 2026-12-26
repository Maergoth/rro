import assert from "node:assert/strict";
import test from "node:test";
import {DatabaseSync} from "node:sqlite";
import {judgeTray,loadTray,trayDirt} from "../dist/server/tray.js";
import {judgeSeats,tableParty} from "../dist/server/seat-service.js";
import {drinkBatches} from "../dist/server/table-conversation.js";

const meal={id:"house",name:"House burger",quantity:1,tomato:false,includeDrink:false,drink:"Lime soda",side:"Fries"};
const pack=([cx,cy],dx,dy=0)=>(cy+dy)*1024+cx+dx;
const noRoll=()=>assert.fail("A safe tray must not roll for a spill");
const seed=Uint8Array.from({length:16},(_,i)=>i);
const party=n=>tableParty(seed,n,["fries","salad","potatoes"],"fries");
const burger={kind:"plate",label:"House burger · Fries"};
const salad={kind:"plate",label:"House burger · Side salad"};
const soda={kind:"drink",label:"Lime soda"};

test("mixed tray nests balance every combination through four plates or eight drinks, preserving ticket order",()=>{
  for(let plates=1;plates<=4;plates++)for(let drinks=0;drinks<=8-2*plates;drinks++){
    const items=[...Array(plates-1).fill(burger),...Array(drinks).fill(soda)];
    const {parts,balance,sequence}=loadTray(meal,100,items);
    assert.equal(parts.length,plates+drinks);
    assert.deepEqual(parts.slice(1),items);
    assert.equal(judgeTray(balance,sequence,noRoll).success,true);
  }
  assert.throws(()=>loadTray(meal,0,[burger,burger,burger,soda]),{status:409});
  assert.throws(()=>loadTray({...meal,drinkCount:9},0),{status:409});
  const split=drinkBatches({opening:Array(16).fill("soda")},{});
  assert.deepEqual(split.map(b=>b.drinkSeats),[[1,2,3,4,5,6,7,8],[9,10,11,12,13,14,15,16]]);
});

test("all plate sizes, paired portions and optional glasses permit a level load in either orientation",()=>{
  for(const [choice,weight] of [[{tomato:true},2],[{extra:"sundae"},2],[{},3],[{id:"special"},4],[{id:"tasting"},5]]){
    for(const quantity of [1,2])for(const includeDrink of [true,false]){
      const {balance,parts,sequence}=loadTray({...meal,...choice,quantity,includeDrink},100);
      const mass=quantity===2?[weight,Math.max(2,weight-1)]:[weight];
      assert.deepEqual(balance.weights,includeDrink?[...mass,1]:mass);
      assert.deepEqual(parts.filter(p=>p.kind==="plate").map(p=>p.plate),quantity===2?[1,2]:[1]);
      if(includeDrink)assert.deepEqual(parts.at(-1),{kind:"drink",label:"Lime soda",plate:1});
      const rotated=sequence.map(code=>pack(balance.center,Math.floor(code/1024)-balance.center[1],balance.center[0]-code%1024));
      for(const inputs of [sequence,rotated]){
        const result=judgeTray(balance,inputs,noRoll);
        assert.equal(result.success,true);
        assert.equal(result.traySpilled,0);
        assert.equal(result.outcome,"Steady tray");
        assert.equal(result.accuracy,100);
      }
    }
  }
});

test("the heavier plate belongs closer to the center even when both plates fit",()=>{
  const {balance}=loadTray({...meal,quantity:2},0);
  const light=pack(balance.center,-87),heavy=pack(balance.center,58);
  const level=judgeTray(balance,[heavy,light],noRoll);
  const tilted=judgeTray(balance,[light,heavy],()=>.99);
  assert.equal(level.accuracy,100);
  assert.equal(tilted.accuracy,84);
  assert.equal(tilted.outcome,"Unsteady tray");
  assert.ok(tilted.modifier<level.modifier);
});

test("pass buildup and room sanitation combine, clamp and affect only a tilted tray",t=>{
  const db=new DatabaseSync(":memory:");
  t.after(()=>db.close());
  db.exec("CREATE TABLE restaurants(id TEXT,sanitation INTEGER);"+
    "CREATE TABLE service_shifts(id TEXT,restaurant_id TEXT);"+
    "CREATE TABLE station_soil(restaurant_id TEXT,station TEXT,uses INTEGER);"+
    "INSERT INTO restaurants VALUES('house',100),('other',20);"+
    "INSERT INTO service_shifts VALUES('shift','house');"+
    "INSERT INTO station_soil VALUES('house','prep',90),('other','pass',100)");
  assert.equal(trayDirt(db,"shift"),0);
  db.exec("UPDATE restaurants SET sanitation=75 WHERE id='house'; INSERT INTO station_soil VALUES('house','pass',10)");
  assert.equal(trayDirt(db,"shift"),45);
  db.exec("UPDATE station_soil SET uses=50 WHERE station='pass'");
  const dirty=trayDirt(db,"shift");
  assert.equal(dirty,100);
  const cleanBoard=loadTray(meal,0).balance,dirtyBoard=loadTray(meal,dirty).balance;
  const points=[pack(cleanBoard.center,53)];
  const held=judgeTray(cleanBoard,points,()=>.3);
  const lost=judgeTray(dirtyBoard,points,()=>.3);
  assert.equal(held.success,true);
  assert.equal(held.outcome,"Unsteady tray");
  assert.equal(held.traySpilled,0);
  assert.equal(lost.accuracy,held.accuracy);
  assert.equal(lost.success,false);
  assert.equal(lost.outcome,"Tray spilled");
  assert.equal(lost.traySpilled,1);
  assert.ok(lost.modifier<held.modifier);
  assert.equal(judgeTray(cleanBoard,points,()=>0).traySpilled,1);
  assert.equal(judgeTray(dirtyBoard,points,()=>.99).traySpilled,0);
  assert.equal(judgeTray(dirtyBoard,[pack(dirtyBoard.center,18)],noRoll).traySpilled,0);
});

test("missing, overlapping and overhanging loads are rejected before rolling for spills",()=>{
  const {balance,sequence}=loadTray({...meal,includeDrink:true},60);
  const at=(dx,dy=0)=>pack(balance.center,dx,dy);
  for(const inputs of [null,[],[sequence[0]],sequence.concat(0),[1.5,0],[NaN,0],[-1,0],[960,0],[460*1024,0]]){
    assert.throws(()=>judgeTray(balance,inputs,noRoll),{status:400});
  }
  assert.throws(()=>judgeTray(balance,[at(0),at(104)],noRoll),/Separate/);
  assert.throws(()=>judgeTray(balance,[at(-108),at(0)],noRoll),/inside the tray/);
  assert.throws(()=>judgeTray(balance,[at(0),at(142)],noRoll),/inside the tray/);
});

test("stable voices and seats keep the speaker's main and side together, with a distinct second order when possible",()=>{
  const plan=party(4);
  assert.deepEqual(plan,party(4));
  assert.deepEqual(plan.diners.map(d=>d.seat),[1,2,3,4]);
  assert.equal(new Set(plan.diners.map(d=>d.color)).size,4);
  assert.equal(plan.positions.side,plan.positions.main);
  assert.notEqual(plan.positions.second,plan.positions.main);
  assert.notEqual(plan.secondSide,"fries");
  assert.ok(Object.values(plan.positions).every(i=>i>=0 && i<4));
  assert.equal(new Set(party(16).speakers).size,6);
  assert.equal(party(20).diners.length,16);
  const solo=tableParty(seed,1,["fries"],"fries");
  assert.equal(solo.secondSide,"fries");
  assert.ok(Object.values(solo.positions).every(i=>i===0));
});

test("only interchangeable plates can trade seats, and a drink keeps its own recipient",()=>{
  const {diners}=party(4);
  const targets=[1,3,4];
  const correct=judgeSeats(diners,targets,[burger,burger,soda],[3,1,4]);
  assert.equal(correct.success,true);
  assert.equal(correct.accuracy,100);
  assert.equal(correct.servingCorrection,undefined);
  const missingDrink=judgeSeats(diners,targets,[burger,burger,soda],[3,1,1]);
  assert.equal(missingDrink.success,false);
  assert.equal(missingDrink.accuracy,67);
  assert.deepEqual(missingDrink.servingCorrection,{seats:[3,1,4],seconds:3,loss:2});
  const wrongSides=judgeSeats(diners,targets,[burger,salad,soda],[3,1,4]);
  assert.equal(wrongSides.success,false);
  assert.equal(wrongSides.accuracy,33);
  assert.deepEqual(wrongSides.servingCorrection,{seats:[1,3,4],seconds:5,loss:6});
  assert.deepEqual(targets,[1,3,4]);
});

test("a handoff scores only the items already served and leaves the rest ungraded",()=>{
  const {diners}=party(4),targets=[1,3,4];
  const score=(parts,picks)=>judgeSeats(diners,targets,parts,picks,true).accuracy;
  assert.equal(score([burger,burger,soda],[3,0,0]),100);
  assert.equal(judgeSeats(party(8).diners,[1,3],[burger,burger],[3,5]).accuracy,50);
  assert.equal(score([burger,salad,soda],[3,0,0]),0);
  assert.equal(score([burger,salad,soda],[3,0,4]),50);
  assert.equal(score([soda,soda,soda],[0,3,0]),100);
  for(const picks of [[0,0,0],[2,2,0],[1,3,4],[1,5,0],[0,1.5,0],[1,0]])
    assert.throws(()=>score([burger,salad,soda],picks),{status:400});
});

test("corrections take the shortest way around the table and happen in parallel, but each mistake hurts",()=>{
  const {diners}=party(6);
  const single=judgeSeats(diners,[1],[soda],[6]);
  assert.deepEqual(single.servingCorrection,{seats:[1],seconds:3,loss:2});
  const two=judgeSeats(diners,[1,4],[burger,soda],[6,1]);
  assert.deepEqual(two.servingCorrection,{seats:[1,4],seconds:7,loss:6});
  assert.equal(two.accuracy,0);
  assert.ok(two.modifier<single.modifier);
  assert.equal(judgeSeats(diners,[2,2],[burger,soda],[2,2]).success,true);
  for(const inputs of [null,[],[2],[2,0],[1,7],[3,1.5],[3,"1"],[2,1,1]]){
    assert.throws(()=>judgeSeats(diners,[2,1],[burger,soda],inputs),{status:400});
  }
});

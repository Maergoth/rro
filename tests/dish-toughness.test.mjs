import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {practice} from "../dist/server/practice.js";
import {train} from "../dist/server/training.js";
import {visualChallenge,judgeStep,phaseCount} from "../dist/server/visual-tasks.js";

const ticket=(kind,phase=0)=>({id:"pit",owner_role_id:"dishwasher",activity_id:"dishwasher-"+kind,phase_index:phase});
const scrub=ticket("soil-treatment"),rack=ticket("rack-geometry");
const piece=(minutes,residue)=>({ageMs:minutes*60_000,residue});
const board=(task,food,extra={})=>visualChallenge(task,{cleanup:"dishes",washPieces:[food],...extra});
const hit=1<<18,pad=1<<19;
const inspect=(c,inputs,elapsed=5000)=>judgeStep(c,inputs,elapsed,0);
const sum=values=>values.reduce((a,b)=>a+b,0);

test("dry floor tool art matches the actual sweep and never leaks into dish boards",()=>{
  const clean=tool=>visualChallenge(scrub,{surface:"floor",surfaceName:"Floor",floorTool:tool});
  assert.equal(clean("broom").floorTool,"broom");
  assert.equal(clean("broom").scrubRadius,46);
  assert.equal(clean("vacuum").floorTool,"vacuum");
  assert.equal(clean("vacuum").scrubRadius,55);
  assert.equal(clean(undefined).floorTool,undefined);
  assert.equal(clean(undefined).scrubRadius,32);
  assert.equal(board(scrub,piece(0,"light"),{floorTool:"vacuum"}).floorTool,undefined);
});

for(const task of [scrub,rack]){
  test(task.activity_id+" varies by patch, age and residue without rerolling the dish at handoff",()=>{
    const fresh=board(task,piece(5,"sauce"));
    assert.ok(fresh.stains.hp.some(h=>h>100) && fresh.stains.hp.some(h=>h<=100));
    const totals=[];
    for(const residue of ["light","sauce","grease","cheese","pan"]){
      let prior;
      for(const age of [0,5,15,25,45]){
        const c=board(task,piece(age,residue));
        assert.deepEqual(c.sequence,fresh.sequence);
        assert.ok(c.stains.hp.every(h=>h>0 && h<=5*c.stains.power));
        if(prior)assert.ok(c.stains.hp.every((h,i)=>h>prior[i]));
        prior=c.stains.hp;
      }
      totals.push(sum(prior));
      assert.deepEqual(board(task,piece(500,residue)).stains.hp,prior);
    }
    assert.ok(totals.every((x,i)=>!i || x>totals[i-1]));
    const stronger=board(task,piece(5,"sauce"),{spongePower:128,visualScrubRank:2});
    assert.deepEqual(stronger.stains.hp,fresh.stains.hp);
    assert.equal(stronger.stains.power,152);
    assert.equal(stronger.stains.scour,304);
    assert.ok(stronger.scrubRadius>fresh.scrubRadius);
    const later={...task,phase_index:1};
    const load=[piece(5,"light"),piece(45,"cheese")];
    assert.deepEqual(board(later,null,{washPieces:load}).stains.hp,board(later,null,{washPieces:[null,load[1]]}).stains.hp);
    assert.ok(sum(board(later,null,{washPieces:load}).stains.hp)>sum(board(later,null,{washPieces:load.reverse()}).stains.hp));
  });
}

test("a fresh pan favors scouring, while fresh plates still come clean with a sponge",()=>{
  const pan=board(scrub,piece(0,"pan"));
  const plate=board(scrub,piece(0,"sauce"));
  assert.equal(pan.stains.pan,true);
  assert.equal(pan.stains.scour,3*pan.stains.power);
  assert.equal(plate.stains.pan,undefined);
  assert.equal(plate.stains.scour,2*plate.stains.power);
  assert.ok(Math.min(...pan.stains.hp)>2*Math.max(...plate.stains.hp));
  const spot={...pan,sequence:[pan.sequence[0]],stains:{...pan.stains,hp:[Math.max(...pan.stains.hp)]}};
  const dot=spot.sequence[0]+hit;
  assert.ok(inspect(spot,[dot,dot]).rewash);
  assert.ok(inspect(spot,[dot+pad,dot+pad]).success);
  assert.ok(inspect(plate,plate.sequence.flatMap(p=>[p+hit,p+hit])).success);
});

test("a release cycles the washer once, leaving only the surviving food on that piece",()=>{
  const food=piece(45,"pan");
  const c=board(rack,food);
  const rinse=inspect(c,[]);
  assert.equal(rinse.machineHp,65*c.sequence.length);
  assert.equal(rinse.residueHp,sum(c.stains.hp)-rinse.machineHp);
  assert.equal(rinse.success,false);
  assert.equal(rinse.rewash,true);
  const dot=c.sequence[0];
  const partial=inspect(c,[dot,dot,dot]);
  assert.deepEqual(partial,inspect(c,[dot]));
  assert.ok(partial.residueHp<rinse.residueHp);
  const scoured=inspect(c,[dot+pad]);
  assert.equal(scoured.washRemaining[0],Math.max(0,c.stains.hp[0]-365));
  const dipped=inspect(c,[dot,0,dot,0,dot]);
  assert.equal(dipped.washRemaining[0],scoured.washRemaining[0]);
  const left=inspect(c,Array(5).fill(dot+hit));
  assert.equal(left.washRemaining[0],0);
  assert.ok(left.rewash && left.modifier<0);
  const resume={washPhase:0,washRemaining:left.washRemaining};
  const again=board(rack,food,{...resume,spongePower:128});
  assert.deepEqual(again.sequence,c.sequence);
  assert.deepEqual(again.stains.hp,left.washRemaining);
  const next={...rack,phase_index:1};
  assert.deepEqual(board(next,food,resume),board(next,food));
  const clean=inspect(again,again.sequence.flatMap(p=>Array(5).fill(p+hit)));
  assert.ok(clean.success && !clean.rewash && clean.modifier>0);
  assert.equal(clean.residueHp+clean.machineHp,0);
  assert.ok(c.stains.hp.every(h=>h>0));
});

test("five contacts with four exits can clear the hardest patch, with the pad faster than a sponge",()=>{
  const c=board(rack,piece(45,"pan"));
  const hp=Math.max(...c.stains.hp);
  assert.ok(hp>465 && hp<=500);
  const dot=c.sequence[c.stains.hp.indexOf(hp)];
  const spot={...c,sequence:[dot],stains:{...c.stains,hp:[hp]}};
  assert.equal(inspect(spot,[dot,0,dot,0,dot,0,dot]).success,false);
  assert.ok(inspect(spot,[dot,0,dot,0,dot,0,dot,0,dot],2_000_000).success);
  assert.ok(inspect(spot,[dot+pad,0,dot+pad,0,dot+pad]).success);
  for(const bad of [null,{},[1.5],[-1],[460],[440*512],[1<<20],Array(10).fill(dot)])
    assert.throws(()=>inspect(spot,bad),{status:400});
  assert.throws(()=>inspect(c,c.washLoad),/remaining spots/);
  const finish={...spot,stains:{...spot.stains,hp:[145]}};
  const result=inspect(finish,[dot],500);
  assert.equal(result.machineHp,45);
  assert.ok(result.success && !result.rewash);
  assert.ok(result.modifier<inspect(finish,[dot+pad],500).modifier);
});

test("the washer only assists dish work and practice, leaving other surfaces unchanged",()=>{
  const training=visualChallenge(rack,{practice:true});
  assert.equal(training.stains.machine,65);
  assert.ok(inspect(training,[]).rewash);
  for(const c of [visualChallenge(scrub,{spongePower:100}),visualChallenge(scrub,{surface:"chairs"}),
    visualChallenge(ticket("breakage-containment"),{})]){
    assert.equal(c.stains?.machine,undefined);
    assert.throws(()=>inspect(c,[]),{status:400});
  }
});

test("separate storage removes the rack's extra sort phase and sorts only the clean shapes delivered",()=>{
  const storage=ticket("clean-distribution");
  for(const cleanLoad of [[1],[2,2],[2,1,0]]){
    const ctx={cleanup:"dishes",rackPieces:cleanLoad.length};
    assert.equal(phaseCount(rack,ctx),cleanLoad.length+1);
    assert.equal(phaseCount(rack,{...ctx,separateStorage:true}),cleanLoad.length);
    assert.equal(phaseCount(storage,{cleanLoad}),1);
    const c=visualChallenge(storage,{cleanLoad});
    assert.equal(c.kind,"rack");
    assert.deepEqual(c.sequence,cleanLoad);
    assert.deepEqual(c.washLoad,cleanLoad);
    assert.equal(c.stains,undefined);
    assert.ok(inspect(c,cleanLoad).success);
    assert.ok(!inspect(c,cleanLoad.map(x=>(x+1)%3)).success);
    assert.throws(()=>inspect(c,cleanLoad.slice(1)),{status:400});
  }
  for(const cleanLoad of [[],[4],[-1],[0,1,2,0]])assert.throws(()=>visualChallenge(storage,{cleanLoad}),{status:409});
});

test("cookware uses only an unoccupied rack without changing the carried shapes",()=>{
  const storage=ticket("clean-distribution");
  for(const [cleanLoad,slot] of [[[3,3,3],2],[[0,1,3],2],[[3,2,0],1],[[1,3,2],0]]){
    const c=visualChallenge(storage,{cleanLoad});
    assert.equal(c.panRack,slot);
    assert.deepEqual(c.washLoad,cleanLoad);
    assert.deepEqual(c.sequence,cleanLoad.map(shape=>shape===3?slot:shape));
    assert.ok(inspect(c,c.sequence).success);
    assert.throws(()=>inspect(c,cleanLoad),{status:400});
  }
});

test("rack training can fail at the washer before any sorting choices are requested",t=>{
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close();});
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  const {account}=signup(db,reg,{username:"Dishwasher",email:"pit@example.invalid",displayName:"Dishwasher",password:randomUUID()});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'dishwasher',?)")
    .run(randomUUID(),account.characterId,house.id,house.region_id,Date.now());
  const shiftId=live.openShift(house.id,null).id;
  train(db,reg,account.characterId,{starter:true,points:1,skills:["dishwasher-chemistry-1"],strengths:Array(5).fill("stamina")});
  live.join(account,shiftId,{kind:"employee",roleId:"dishwasher"});
  const drill=body=>practice(db,reg,account.characterId,{shiftId,roleId:"dishwasher",kind:"rack",...body});
  const sample=drill({requestId:randomUUID()});
  const failed=drill({example:sample.example,strokes:[],inputs:[]});
  assert.ok(!failed.success && failed.rewash && failed.matchPercent<100);
  assert.equal(failed.restedGranted,0);
  const retry=drill({requestId:randomUUID()});
  assert.ok(drill({example:retry.example,strokes:retry.wash.sequence.map(p=>p+pad+hit),inputs:retry.challenge.sequence}).success);
});

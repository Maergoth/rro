// Run after npm run build:server with node --no-warnings tools/playtest/kitchen.mjs
// Drive actual commands in a private, in-memory restaurant. Timestamps are
// simulated seconds since clock-in. No open network sockets or real saves.
import {randomUUID} from "node:crypto";
import test from "node:test";
import assert from "node:assert/strict";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {LiveService} from "../../dist/server/live-service.js";
import {orderProteins} from "../../dist/server/protein-stock.js";
import {train} from "../../dist/server/training.js";
import {visualAnswer} from "../../tests/visual-inputs.mjs";
import {setMenu} from "../../dist/server/menu.js";
import {choose} from "./kitchen-plan.mjs";

for(const menu of ["house","special","tasting"])test("Cook playthrough · "+menu,t=>{
  const start=Date.UTC(2027,3,16,22);
  t.mock.timers.enable({apis:["Date"],now:start});
  const reg=loadContent(), db=createDatabase(":memory:",reg);
  const live=new LiveService(db,reg,1,1,false,true);
  const prior=Math.random;
  let seed=173;
  Math.random=()=>((seed=seed*16807%2147483647)/2147483647);
  t.after(()=>{Math.random=prior;live.stop();db.close();});
  const employee=name=>signup(db,reg,{username:name,displayName:name,email:name+"@example.invalid",password:randomUUID()}).account;
  const owner=employee("BeaChef"),cook=employee("Morgan"), me=cook.characterId;
  const site=db.prepare("SELECT id,region_id FROM restaurants WHERE id='rr-bellwether'").get();
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=1000000 WHERE id=?").run(owner.characterId,site.id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),me,site.id,site.region_id,"cook",start);
  train(db,reg,me,{starter:true,points:1,strengths:["stamina","dexterity","dexterity","intellect","luck"],skills:["cook-stations-1"]});
  setMenu(db,site.id,owner.characterId,{mains:[menu],bulk:false});
  const shiftId=live.openShift(site.id,owner).id;
  live.join(cook,shiftId,{kind:"employee",roleId:"cook"});
  const view=()=>live.view(live.snapshot(shiftId),me);
  const send=(type,payload)=>live.handleCommand(cook,{id:randomUUID(),type,shiftId,payload});
  const second=()=>(Date.now()-start)/1000;
  const log=(...args)=>console.log(String(second()).padStart(5),...args);
  const wait=n=>{
    for(let i=0;i<n;i++){
      t.mock.timers.tick(1000);
      if(second()%30===0)live.heartbeat(cook,shiftId);
      live.tick();
    }
  };
  const order=orderProteins(db,site.id,owner.characterId,{requestId:randomUUID(),items:[
    {protein:"patty",whole:2},{protein:"steak",whole:1},{protein:"medallion",whole:1},
    {ingredient:"tomato",whole:2},{ingredient:"basil",whole:1}
  ]});
  log("Order in cents",order.receipt.totalCents,view().shift.service.label,"burners",view().kitchen.available);
  for(const protein of ["patty","steak","medallion"]){
    wait(15);
    const {thicknesses,quality,personalXp}=send("kitchen.portion",{protein,runId:randomUUID(),
      inputs:[[181,186,191],[400,406,401],[600,602,614],[799,801,808]]});
    log(protein,thicknesses,quality,personalXp);
  }
  for(const ingredient of ["tomato","basil"]){
    wait(10);
    const row=view().pantry.find(i=>i.ingredient===ingredient);
    const {portions,quality,personalXp}=send("kitchen.prep",{ingredient,runId:randomUUID(),inputs:visualAnswer(row.board)});
    log(ingredient,portions,quality,personalXp);
  }
  wait(300-second());
  const last=new Map();
  function find(id,except=null){
    for(let i=0;i<70;i++){
      const v=view();
      for(const p of v.parties)if(p.tableLabel==="T3" && last.get(p.id)!==p.servicePhase){
        log("T3",p.servicePhase);
        last.set(p.id,p.servicePhase);
      }
      const task=choose({view:{...v,tasks:v.tasks.filter(t=>t.activityId===id && t.id!==except)},me});
      if(task)return task;
      wait(1);
    }
    throw Error("No work "+id);
  }
  const claim=t=>send("task.claim",{taskId:t.id,visual:true}).challenge;
  function fire(t,challenge,thicknessPct){
    const payload={taskId:t.id,phase:t.phaseIndex};
    const heat=send("kitchen.start",{...payload,...(thicknessPct==null?{}:{thicknessPct})});
    const sec=heat.portion?heat.portion.baseSeconds*(1+thicknessPct/100):
      challenge.recipe.action==="baste"?7:7.8;
    const due=second()+Math.round(sec);
    log(heat.panLabel,challenge.recipe.action,heat.portion?.doneness??"",thicknessPct??"","pull around",due);
    return {...payload,due};
  }
  function pull(pan,rotation){
    wait(Math.max(0,pan.due-second()));
    const r=send("kitchen.turn",{taskId:pan.taskId,phase:pan.phase,rotation});
    log("Pull",rotation,r.outcome,r.assessment.match+"% match",r.score,"quality",r.handoff??"next step");
    assert.equal(r.success,true);
    return r;
  }
  const grill="cook-heat-control";
  if(menu==="tasting"){
    const prep=find("cook-knife-prep"),challenge=claim(prep);
    log("Live prep",prep.context.prepNeeds);
    wait(4);
    const result=send("task.action",{taskId:prep.id,phase:0,inputs:visualAnswer(challenge)});
    assert.equal(result.success,true);
    log("Cuts",result.outcome);
  }
  const first=find(grill),a=claim(first);
  assert.equal(a.recipe.id,menu);
  wait(1);
  const pan=fire(first,a,-6);
  if(menu==="house"){
    wait(2);
    const secondTicket=find(grill,first.id);
    send("kitchen.leave",{taskId:first.id,phase:0,rotation:91});
    const b=claim(secondTicket);
    wait(1);
    const panB=fire(secondTicket,b,6);
    assert.equal(view().kitchen.burners.filter(b=>b.workerId===me).length,2);
    wait(1);
    const [p,q]=[pan,panB].sort((l,r)=>l.due-r.due);
    if(p===pan)send("kitchen.focus",{taskId:first.id,phase:0,from:secondTicket.id,fromPhase:0,rotation:84});
    pull(p,91);
    const pass=()=>log("Pass",view().pass.map(x=>x.table+" "+x.stage).join(", "));
    pass();
    send("kitchen.focus",{taskId:q.taskId,phase:0});
    pull(q,84);
    pass();
    const inspect=find("chef-plate-inspection");
    const challenge=claim(inspect);
    log("Chef cover",challenge.parts);
    wait(2);
    const result=send("task.action",{taskId:inspect.id,phase:0,inputs:visualAnswer(challenge)});
    assert.equal(result.success,true);
    log("Cover",result.assessment.match+"% match",result.rolePenalty,"penalty",result.assessment.plates,"plated",result.handoff);
    wait(3);
    pass();
  }else{
    pull(pan,90);
    wait(1);
    const next=view().tasks.find(t=>t.id===first.id);
    const butter=fire(next,next.challenge);
    const basted=pull(butter,3);
    if(menu==="tasting"){
      wait(1);
      const lastStep=view().tasks.find(t=>t.id===first.id);
      const onion=fire(lastStep,lastStep.challenge);
      assert.ok(pull(onion,180).completed);
    }else assert.ok(basted.completed);
  }
});

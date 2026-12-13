// Focused simulation. The direct cutoff matches the same call from tick(),
// without ambient arrivals, unrelated movement or a background network clock.
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {LiveService} from "../../dist/server/live-service.js";
import {panScale} from "../../dist/server/pans.js";
import {visualChallenge} from "../../dist/server/visual-tasks.js";

const reg=loadContent();
function kitchen(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,22)});
  const db=createDatabase(":memory:",reg);
  const launch=()=>new LiveService(db,reg,1,1,false,true);
  let live=launch();
  t.after(()=>{live.stop();db.close();});
  const site=db.prepare("SELECT id,region_id FROM restaurants WHERE id='rr-bellwether'").get();
  const shiftId=live.openShift(site.id,null).id;
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(shiftId);
  const hire=name=>{
    const {account}=signup(db,reg,{username:name,displayName:name,email:name+"@example.invalid",password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,site.id,site.region_id,"cook",Date.now());
    live.join(account,shiftId,{kind:"employee",roleId:"cook"});
    return account;
  };
  const view=worker=>live.view(live.snapshot(shiftId),worker.characterId);
  const step=ms=>{t.mock.timers.tick(ms);live.simulateNpc(shiftId,Date.now()-1000);};
  const add=(menuId="special",activity="cook-heat-control",extra={})=>
    live.createTask(shiftId,activity,null,null,{menuId,...extra},999);
  const row=id=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(id);
  const send=(worker,type,payload)=>live.handleCommand(worker,{id:randomUUID(),shiftId,type,payload});
  const resume=()=>{live.stop();live=launch();};
  return {db,site,shiftId,hire,view,step,add,row,send,resume};
}

test("NPC waits for a human, occupies real hardware, and finishes the original steak after a restart",t=>{
  const {hire,view,step,add,row,send,resume}=kitchen(t);
  const cook=hire("CookOne");
  const me=()=>view(cook);
  const count=()=>me().proteinDrawer.filter(row=>row.protein==="steak").reduce((n,p)=>n+p.portions,0);
  const before=count();
  const steak=add();
  step(14999);
  assert.equal(row(steak).state,"open");
  assert.equal(count(),before);
  step(1);
  const first=me();
  assert.equal(first.kitchen.occupied,1);
  assert.equal(count(),before-1);
  const burner=first.kitchen.burners[0];
  assert.equal(burner.workerName,"NPC cook");
  const held=first.tasks.find(t=>t.id===steak);
  assert.equal(held.claimedByCharacterId,burner.workerId);
  assert.equal(held.context.panActive,true);
  assert.equal(held.context.panAt,undefined);
  assert.equal(held.challenge,undefined);
  for(const type of ["task.claim","task.release","task.action","kitchen.start","kitchen.leave","kitchen.focus","kitchen.turn","task.perk"])
    assert.throws(()=>send(cook,type,{taskId:steak,phase:0,visual:true}),{status:409},type);
  assert.equal(row(steak).state,"claimed");
  assert.equal(me().kitchen.burners[0].workerId,burner.workerId);
  assert.equal(count(),before-1);
  const burger=add("house");
  send(cook,"task.claim",{taskId:burger,visual:true});
  send(cook,"kitchen.start",{taskId:burger,phase:0});
  const shared=me().kitchen;
  assert.equal(shared.occupied,2);
  assert.notEqual(shared.burners[1].position,burner.position);
  assert.equal(typeof me().tasks.find(t=>t.id===steak).context.browning,"number");
  const c=visualChallenge(row(steak),JSON.parse(row(steak).context_json));
  step(Math.ceil(c.target*panScale(c))-1);
  assert.equal(row(steak).action_count,0);
  resume();
  hire("CookTwo");
  step(1);
  assert.equal(row(steak).phase_index,1);
  assert.equal(me().kitchen.burners.find(b=>b.taskId===steak).slot,burner.slot);
  step(6999);
  assert.equal(row(steak).state,"claimed");
  step(1);
  assert.equal(row(steak).state,"completed");
  assert.equal(row(steak).action_count,2);
  assert.equal(count(),before-1);
  assert.equal(me().kitchen.burners.some(b=>b.taskId===steak),false);
  const [sear,baste]=JSON.parse(row(steak).history_json);
  assert.ok(sear.npc && baste.npc);
  assert.equal(baste.at-sear.at,7000);
});

test("two NPC pans per helper, full human coverage and a broken stove prevent additional fires",t=>{
  const {hire,view,step,add,row,db,site}=kitchen(t);
  const cook=hire("FirstCook");
  const check=()=>view(cook).kitchen;
  const ids=[add(),add(),add()];
  const stove=state=>db.prepare("UPDATE object_instances SET state=? WHERE restaurant_id=? AND definition_id='range'").run(state,site.id);
  stove("broken");
  step(16000);
  assert.equal(check().occupied,0);
  stove("operational");
  step(1000);
  step(1000);
  step(1000);
  assert.equal(check().occupied,2);
  const pending=ids.find(id=>row(id).state==="open");
  assert.ok(pending);
  hire("SecondCook");
  step(13000);
  step(8000);
  assert.equal(check().occupied,0);
  assert.equal(row(pending).state,"open");
});

test("NPC prep, drinks and plating follow the actual missing ingredients, recipe and plate count",t=>{
  const {step,add,row}=kitchen(t);
  const cocktail=add("house","server-beverage-discovery",{drinkId:"sunset"});
  const soda=add("house","server-beverage-discovery",{drinkId:"soda"});
  const whole=add("tasting","cook-knife-prep",{prepNeeds:[2,3,1]});
  const sliced=add("house","cook-knife-prep",{prepNeeds:[0]});
  const duo=add("tasting","chef-plate-inspection",{quantity:2});
  const single=add("house","chef-plate-inspection");
  step(4000);
  for(const id of [soda,sliced,single])assert.equal(row(id).state,"completed");
  for(const id of [cocktail,whole,duo])assert.equal(row(id).state,"open");
  step(7000);
  for(const id of [cocktail,whole,duo])assert.equal(row(id).state,"completed");
});

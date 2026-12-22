import { visualAnswer, pourTime } from "./visual-inputs.mjs";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { equipInventoryItem, grantShiftLoot } from "../dist/server/inventory-service.js";
import { LiveService } from "../dist/server/live-service.js";
import { actionNode, earn, skillWeb, specialize } from "../dist/server/mastery.js";
import { practice } from "../dist/server/practice.js";
import { train, training } from "../dist/server/training.js";

const reg = loadContent();
function worker(t, skill, strengths) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,0,3,18)});
  const db = createDatabase(":memory:",reg);
  const live = new LiveService(db,reg,10,5);
  t.after(() => { live.stop(); db.close(); });
  const {account} = signup(db,reg,{username:"StatTest",displayName:"Avery",email:"stats@test.invalid",password:randomUUID()});
  const id = account.characterId;
  train(db,reg,id,{starter:true,points:1,skills:[skill],strengths});
  live.ensureNpcShifts();
  const shift = live.listShifts()[0];
  db.prepare(`INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'server',? FROM restaurants WHERE id=?`).run(randomUUID(),id,Date.now(),shift.restaurantId);
  const join = () => live.join(account,shift.id,{kind:"employee",roleId:"server"});
  const send = (type,payload) => live.handleCommand(account,{id:randomUUID(),type,shiftId:shift.id,payload});
  const ticket = activity => live.createTask(shift.id,activity,null,null,{},1000);
  const read = taskId => live.snapshot(shift.id).tasks.find(t => t.id===taskId);
  const play = activity => {
    const taskId = ticket(activity);
    send("task.claim",{taskId,visual:true});
    return [0,1,2].map(phase => {
      const c = read(taskId).challenge;
      if (c.kind==="pour") t.mock.timers.tick(pourTime(c));
      return send("task.action",{taskId,phase,inputs:visualAnswer(c)});
    });
  };
  return {db,id,account,live,shift,join,send,ticket,read,play};
}

test("the skill web identifies the linked stat for every action, including fundamentals", t => {
  const {db,id} = worker(t,"server-timing-1",Array(5).fill("stamina"));
  const nodes = skillWeb(db,reg,id);
  assert.equal(nodes.length,28);
  assert.equal(nodes.some(n=>n.role==="owner"),false);
  const stats = new Set(["stamina","intellect","dexterity","charisma","luck"]);
  for (const node of nodes) {
    const role = reg.roleById.get(node.role);
    const branch = role.branches.find(b => node.key===role.id+"/"+b.id);
    assert.equal(node.statId,branch?.statId ?? role.fundamentalStatId);
    assert.ok(stats.has(node.statId));
    for (const activity of node.ids) assert.equal(actionNode.get(activity),node.key);
  }
  assert.equal(nodes.flatMap(n=>n.ids).length,reg.content.activities.length);
  const server = training(db,reg,id).roles.find(r=>r.id==="server");
  assert.equal(server.treeBonus["server/timing"],0); // Base Dexterity gives no extra quality.
});

test("permanent points add quality once per matching action, regardless of rank, gear or current duty", t => {
  const {db,id,account,join,play} = worker(t,"server-timing-1",["dexterity","dexterity","dexterity","intellect","intellect"]);
  const item = reg.roleEquipmentById.get("server-orbit-tray");
  grantShiftLoot(db,reg,account,item.id,"server",item.priceCents);
  equipInventoryItem(db,reg,account,{itemId:item.id,roleId:"server",slotId:"server-attire"});
  join();
  const pour = play("server-pour-setup");
  assert.equal(pour[0].gearStats.dexterity,30);
  assert.deepEqual(pour.map(s=>s.proficiency),[3,3,3]);
  assert.deepEqual(play("server-seat-order").map(s=>s.proficiency),[0,0,0]);
  for(let i=0;i<20;i++) earn(db,id,"server-pour-setup",false);
  for(const perk of ["server-timing-1~2","server-timing-1~3"])specialize(db,reg,id,{node:"server/timing",perk,level:0});
  assert.deepEqual(play("server-pour-setup").map(s=>s.proficiency),[3,3,3]);

  // Earned XP alone cannot activate a tree. Learn the root, then an active
  // and its extra use, all without changing out of the Server duty.
  for(let i=0;i<30;i++) earn(db,id,"cook-station-setup",false);
  assert.deepEqual(play("cook-station-setup").map(s=>s.proficiency),[0,0,0]);
  for(const perk of ["cook-stations-1","steady-heat","steady-heat~2"]) {
    specialize(db,reg,id,{node:"cook/stations",perk,level:0});
    const covered = play("cook-station-setup");
    assert.ok(covered.every(s=>s.rolePenalty>0));
    assert.deepEqual(covered.map(s=>s.proficiency),[3,3,3]);
  }
  assert.deepEqual(play("cook-knife-prep").map(s=>s.proficiency),[0,0,0]);
  assert.equal(training(db,reg,id).classLabel,"Server + Cook");
});

test("the skill cards quote the actual step bonus and chance at each rank", t => {
  const {db,id}=worker(t,"host-busser-door-1",Array(5).fill("stamina"));
  const host=()=>training(db,reg,id).roles.find(r=>r.id==="host-busser");
  const skills=reg.roleById.get("host-busser").skills;
  const opener=skills.find(s=>s.label==="Warm Arrival");
  const door=skills.find(s=>s.label==="Door Book");
  assert.equal(host().resist,0);
  for (const role of reg.content.roles.filter(r=>r.kind==="base")) {
    for (const s of role.skills) {
      assert.doesNotMatch(s.description,/\bquality\b/i);
      if(s.effect.type==="safety")
        assert.deepEqual(s.rankDescriptions.map(d=>Number(d.match(/(\d+)% chance/)[1])),[10,20,30]);
    }
  }
  const learn=db.prepare("INSERT OR REPLACE INTO action_perks VALUES(?,?,?)");
  for(const rank of [1,2,3]){
    learn.run(id,door.id,rank);
    if(rank>1)learn.run(id,opener.id,rank-1);
    assert.equal(host().resist,rank*10);
    assert.equal(host().opener,rank*2);
    assert.match(opener.rankDescriptions[rank-1],new RegExp(host().opener+" points.*first step.*Host / Busser"));
  }
  for(const s of skills.filter(s=>s.effect.type==="safety"))learn.run(id,s.id,3);
  assert.equal(host().resist,100);
});

test("Luck protects every role, stacks with local safety, and cannot rescue a burnt pan", t => {
  const {db,id,live,shift,join,play,ticket,send,read} = worker(t,"server-fundamental-1",["luck","luck","luck","dexterity","intellect"]);
  const profile = training(db,reg,id);
  for (const role of profile.roles) assert.equal(role.resist,role.id==="server" ? 40 : 30);
  join();
  const assist=(roleId,kind)=>practice(db,reg,id,{roleId,kind,shiftId:shift.id,requestId:randomUUID()}).challenge.assist;
  assert.match(assist("server","pour"),/40% chance/);
  const rack=practice(db,reg,id,{roleId:"dishwasher",kind:"rack",shiftId:shift.id,requestId:randomUUID()});
  assert.equal(rack.wash.kind,"scrub");
  assert.equal(rack.challenge.kind,"rack");
  assert.equal(db.prepare("SELECT safety FROM practice_drills WHERE example=?").get(rack.example).safety,30);
  assert.doesNotMatch(assist("dishwasher","scrub"),/chance/);
  practice(db,reg,id,{shiftId:shift.id,leave:true});
  assert.deepEqual(play("server-tray-route").map(s=>s.proficiency),[3,3,3]);
  const taskId = ticket("cook-heat-control");
  assert.match(send("task.claim",{taskId,visual:true}).challenge.assist,/30% chance/);
  send("kitchen.start",{taskId,phase:0});
  send("kitchen.leave",{taskId,phase:0});
  t.mock.timers.tick(25000);
  live.tick();
  assert.equal(read(taskId).scoreTotal,5);
  const [{visual}] = JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json);
  assert.equal(visual.outcome,"Burnt");
  assert.equal(visual.softened,false);
});

import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {getCrew,manageCrew,reserved} from "../dist/server/crew.js";
import {meetCrew} from "./meet-crew.mjs";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {setMenu} from "../dist/server/menu.js";
import {orderProteins} from "../dist/server/protein-stock.js";
import {train,training} from "../dist/server/training.js";
import {migrateOwnerRole} from "../dist/server/ownership.js";
import {skillWeb} from "../dist/server/mastery.js";
import {debt} from "../dist/server/plots.js";

const reg=loadContent();
function setup(t,specialty="server"){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true);
  t.after(()=>{live.stop();db.close();});
  const player=username=>signup(db,reg,{username,displayName:username,
    email:username+"@example.invalid",password:randomUUID()+"9A"}).account;
  const owner=player("WorkingOwner");
  train(db,reg,owner.characterId,{starter:true,points:1,skills:[reg.roleById.get(specialty).skills[4].id],
    strengths:["intellect","charisma","stamina","dexterity","luck"]});
  const house=foundRestaurant(db,reg,owner,{name:"Seven Aprons",regionId:"us-mid-atlantic",finance:true}).id;
  const team=(who=owner)=>getCrew(db,reg,who.characterId);
  const act=(who,action,fields={})=>manageCrew(db,reg,who.characterId,{action,...fields});
  const join=who=>meetCrew(db,reg,owner.characterId,who.characterId);
  const ready=(who,roleId)=>act(who,"ready",{house,roleId});
  return {db,live,owner,house,player,team,act,join,ready};
}

test("financing keeps a cook's profession and nobody can choose ownership as a skill, job or shift seat",t=>{
  const {db,live,owner,house,player}=setup(t,"cook");
  const me=owner.characterId;
  assert.equal(reg.roleById.has("owner"),false);
  assert.ok(debt(db,house)>0);
  assert.equal(db.prepare("SELECT active_role_id role FROM characters WHERE id=?").get(me).role,"cook");
  assert.match(training(db,reg,me).classLabel,/^Cook/);
  assert.equal(skillWeb(db,reg,me).some(n=>n.key.startsWith("owner/")),false);
  assert.equal(db.prepare("SELECT 1 FROM role_progress WHERE role_id='owner'").get(),undefined);
  for(const item of reg.content.roleEquipment.items){
    assert.ok(!item.allowedRoleIds.includes("owner") && !item.preferredRoleIds?.includes("owner"));
    assert.notEqual(item.edition?.roleId,"owner");
  }
  const trainee=player("NewStarter");
  assert.throws(()=>train(db,reg,trainee.characterId,{starter:true,points:1,skills:["owner-capital-1"],
    strengths:["intellect","charisma","stamina","dexterity","luck"]}),{status:400});
  assert.throws(()=>live.apply(trainee,house,{roleId:"owner"}),{status:400});
  const shift=live.openShift(house,owner);
  assert.throws(()=>live.join(owner,shift.id,{kind:"employee",roleId:"owner"}),{status:400});
  assert.ok(!live.snapshot(shift.id).dutySlots.some(d=>d.roleId==="owner"));
  assert.equal(live.join(owner,shift.id,{kind:"employee",roleId:"dishwasher"}).roleId,"dishwasher");
  assert.match(training(db,reg,me).classLabel,/^Cook/);
});

test("old titleholders keep their property, debt, gear, profession and skill points without granting title to trainees",t=>{
  const {db,live,owner,house,player,act,team}=setup(t,"cook");
  const me=owner.characterId,other=player("TrainedManager").characterId;
  const funds=()=>db.prepare("SELECT owner_character_id,treasury_cents FROM restaurants WHERE id=?").get(house);
  const original=funds(),owed=debt(db,house);
  act(owner,"create");
  const shift=live.openShift(house,owner);
  db.exec(`DELETE FROM application_meta WHERE key='ownership_as_title';
    UPDATE characters SET active_role_id='owner';
    UPDATE crew_members SET duty='owner',ready_until=9999999999999;`);
  db.prepare("INSERT INTO style_profiles VALUES(?,'owner',0)").run(other);
  db.prepare("INSERT INTO skill_unlocks VALUES(?,'owner','owner-capital-1',?,1)").run(other,Date.now());
  db.prepare("UPDATE role_progress SET xp=80 WHERE character_id=? AND role_id='manager'").run(other);
  db.prepare("INSERT INTO role_progress VALUES(?,'owner',1,450,3,1)").run(other);
  db.prepare("INSERT INTO action_progress VALUES(?,'owner/capital',120,1)").run(other);
  db.prepare("INSERT INTO action_perks VALUES(?,'bulk-order',1)").run(other);
  db.prepare("INSERT INTO character_inventory VALUES(?,'owner-tasting-notebook',1,?,?)").run(me,Date.now(),Date.now());
  db.prepare("INSERT INTO character_role_loadouts VALUES(?,'owner','owner-portfolio','owner-tasting-notebook',?)").run(me,Date.now());
  db.prepare(`INSERT INTO duty_slots(id,service_shift_id,role_id,slot_index,label,updated_at)
    VALUES('desk',?,'owner',0,'Owner',?)`).run(shift.id,Date.now());
  db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,role_id,duty_slot_id,joined_at,last_seen_at)
    VALUES(?,?,'employee','owner','desk',?,?)`).run(shift.id,me,Date.now(),Date.now());
  migrateOwnerRole(db);
  migrateOwnerRole(db);
  assert.deepEqual(funds(),original);
  assert.equal(debt(db,house),owed);
  assert.equal(team().seat,"cook");
  assert.equal(db.prepare("SELECT 1 FROM duty_slots WHERE role_id='owner'").get(),undefined);
  assert.equal(db.prepare("SELECT 1 FROM restaurants WHERE owner_character_id=?").get(other),undefined);
  assert.equal(db.prepare("SELECT 1 FROM role_progress WHERE role_id='owner'").get(),undefined);
  assert.deepEqual({...db.prepare("SELECT xp,level FROM role_progress WHERE role_id='manager' AND character_id=?").get(other)},{xp:530,level:2});
  assert.match(training(db,reg,other).classLabel,/^Manager/);
  const node=skillWeb(db,reg,other).find(n=>n.key==="manager/compliance");
  assert.equal(node.points,1);
  assert.equal(node.xp,120);
  assert.equal(db.prepare("SELECT item_id FROM character_role_loadouts WHERE character_id=? AND role_id='manager' AND slot_id='manager-reference'").get(me).item_id,"owner-tasting-notebook");
  assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
});

test("crew readiness checks the home region for new hires while owners and existing staff keep access",t=>{
  const {db,owner,player,act,join,ready,team}=setup(t);
  act(owner,"create");
  const staff=player("CurrentStaff"),candidate=player("NewStaff");
  join(staff);
  join(candidate);
  ready(staff,"cook");
  const settle=db.prepare("UPDATE characters SET home_region_id='us-gulf-coast' WHERE id=?");
  for(const who of [owner,staff,candidate])settle.run(who.characterId);
  ready(owner,"manager");
  ready(staff,"cook");
  assert.throws(()=>ready(candidate,"server"),{status:403});
  assert.equal(team(candidate).ready,false);
  assert.equal(db.prepare("SELECT 1 FROM employments WHERE character_id=?").get(candidate.characterId),undefined);
});

test("a solo proprietor and a five-person crew start with useful jobs and no automatic reservations",t=>{
  const {db,owner,house,player,team,act,join,ready}=setup(t);
  assert.deepEqual(team().ownerDuty,{house,role:"server"});
  const {seat}=act(owner,"create");
  assert.equal(seat,"server");
  const friends=["Avery","Bailey","Casey","Dylan"].map(player);
  for(const friend of friends)join(friend);
  const board=team();
  assert.equal(board.people.some(p=>p.ready),false);
  assert.deepEqual(new Set(board.people.map(p=>p.role)),new Set(["server","cook","host-busser","chef","dishwasher"]));
  assert.equal(reserved(db,owner.characterId,friends[0].characterId,"server",""),0);
  ready(friends[0],"server");
  assert.equal(team().seat,"cook","avoid doubling up on a staffed job when another station needs help");
  ready(owner,"host-busser");
  assert.equal(team().ownerDuty.role,"host-busser");
  assert.equal(team(friends[1]).people.find(p=>p.leader).role,"host-busser");
  assert.equal(reserved(db,owner.characterId,friends[1].characterId,"host-busser",""),1);
  act(owner,"unready");
  ready(friends[1],"cook");
  assert.equal(team().seat,"host-busser","the selected duty survives changing the roster");
  assert.equal(reserved(db,owner.characterId,friends[1].characterId,"host-busser",""),0);
  assert.throws(()=>ready(owner,"owner"),{status:400});
  ready(owner,"manager");
  t.mock.timers.tick(601000);
  assert.equal(team().ready,false);
  assert.equal(team().seat,"manager","an explicitly selected job stays selected when a hold expires");
});

test("a trained floor job is suggested when available, including changes from non-crew employees",t=>{
  const {db,live,owner,house,player,team,act}=setup(t,"cook");
  assert.equal(team().ownerDuty.role,"cook");
  const cook=player("LocalCook");
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
    .run(randomUUID(),cook.characterId,house,"us-mid-atlantic","cook",Date.now());
  const shiftId=live.openShift(house,owner).id;
  live.join(cook,shiftId,{kind:"employee",roleId:"cook"});
  assert.equal(team().ownerDuty.role,"server");
  assert.equal(act(owner,"create").seat,"server");
  live.leave(cook,shiftId);
  assert.equal(team().seat,"cook");
  live.join(owner,shiftId,{kind:"employee",roleId:"dishwasher"});
  assert.equal(team().seat,"dishwasher","an active duty always wins");
});

test("working Cook retains owner powers and Cook XP, while a teammate on the floor gains no ownership",t=>{
  const {db,live,owner,house,player,act,join,ready}=setup(t);
  const friend=player("DeskFriend");
  act(owner,"create");
  join(friend);
  ready(owner,"cook");
  assert.throws(()=>ready(friend,"owner"),{status:400});
  ready(friend,"server");
  const shiftId=live.openShift(house,owner).id;
  live.join(owner,shiftId,{kind:"employee",roleId:"cook"});
  assert.throws(()=>live.join(friend,shiftId,{kind:"employee",roleId:"owner"}),{status:400});
  live.join(friend,shiftId,{kind:"employee",roleId:"server"});
  const view=who=>live.view(live.snapshot(shiftId),who.characterId);
  const send=(who,type,payload)=>live.handleCommand(who,{id:randomUUID(),shiftId,type,payload});
  const menu=who=>setMenu(db,house,who.characterId,{mains:["special"],drinks:["soda"],pricing:"standard",bulk:false});
  const stock=who=>orderProteins(db,house,who.characterId,{firstOrder:true,requestId:randomUUID(),items:[{protein:"steak",whole:2}]});
  assert.ok(view(owner).balance);
  assert.equal(view(friend).balance,undefined);
  assert.equal(view(owner).canDeclareTraining,true);
  assert.equal(view(friend).canDeclareTraining,false);
  assert.throws(()=>menu(friend),{status:403});
  assert.throws(()=>stock(friend),{status:403});
  assert.throws(()=>send(friend,"shift.seating",{limit:3}),{status:403});
  assert.deepEqual(menu(owner).mains,["special"]);
  assert.equal(stock(owner).receipt.totalCents,2800);
  assert.equal(send(owner,"shift.seating",{limit:3}).seatingLimit,3);
  assert.equal(view(friend).shift.seatingLimit,3);
  const portion=who=>send(who,"kitchen.portion",{runId:randomUUID(),protein:"steak",inputs:[200,400,600,800].map(x=>[x,x,x])});
  const match=portion(owner),cover=portion(friend);
  assert.deepEqual([match.personalXp,match.dutyBonus],[11,1]);
  assert.deepEqual([cover.personalXp,cover.dutyBonus],[10,0]);
  assert.throws(()=>live.declareTraining(friend,{shiftId}),{status:403});
  live.declareTraining(owner,{shiftId});
  assert.equal(view(owner).shift.closedTraining,true);
});

for(const mode of ["still working","clocked out","short by one second","empty room"]){
  test("working two jobs at an owned restaurant grants no title XP at settlement · "+mode,t=>{
    const {db,live,owner,house}=setup(t);
    const shift=live.openShift(house,owner),id=shift.id;
    const work=roleId=>live.join(owner,id,{kind:"employee",roleId});
    const advance=ms=>t.mock.timers.tick(ms);
    advance(300000);
    live.advancePrep(Date.now());
    work("server");
    advance(900000);
    live.leave(owner,id);
    advance(1500000);
    work("host-busser");
    // Keep receipts identical while isolating the actual clock-in intervals.
    // Twenty finished premium tables cover the full shift's overhead.
    const table=db.prepare(`INSERT INTO parties(id,service_shift_id,size,state,service_phase,created_at,departed_at)
      VALUES (?,?,4,'departed','done',?,?)`);
    const check=db.prepare(`INSERT INTO party_orders(party_id,menu_id,order_cents,quantity,offered_json,price_delta)
      VALUES (?,'tasting',2500,1,'["tasting"]',2500)`);
    if(mode!=="empty room")for(let i=0;i<20;i++){
      const party=randomUUID();
      table.run(party,id,Date.now()-60000,Date.now());
      check.run(party);
    }
    const short=mode==="short by one second";
    advance(short?899000:900000);
    const preview=live.view(live.snapshot(id),owner.characterId).balance;
    assert.equal(preview.serviceCents>0,mode!=="empty room");
    if(mode!=="still working")live.leave(owner,id);
    if(short)advance(1000);
    assert.equal(Date.now(),shift.closesAt);
    live.closeShift(id);
    live.closeShift(id);
    const node=db.prepare("SELECT xp FROM action_progress WHERE node='owner/fundamentals' AND character_id=?")
      .get(owner.characterId);
    assert.equal(node,undefined);
    assert.equal(db.prepare("SELECT xp FROM characters WHERE id=?").get(owner.characterId).xp,0);
    assert.equal(db.prepare("SELECT COUNT(*) n FROM shift_loot WHERE shift_id=? AND character_id=?")
      .get(id,owner.characterId).n,0,"opening alone never creates an item offer");
  });
}

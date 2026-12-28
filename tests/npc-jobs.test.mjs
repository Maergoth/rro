import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {once} from "node:events";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {ensureLayout,foundRestaurant} from "../dist/server/layout-service.js";
import {earnShiftLoot,HIRING_WINDOW} from "../dist/server/shift-loot.js";
import {LiveService} from "../dist/server/live-service.js";
import {jobReview,promotion} from "../dist/server/npc-jobs.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {earn,skillWeb} from "../dist/server/mastery.js";
import {train} from "../dist/server/training.js";
import {DEFAULT_RATES,staffedHour,wageSettings} from "../dist/server/payroll.js";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent(),region="us-mid-atlantic",role="host-busser";

test("a pre-bar save gains bartender training once without resetting other duties",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-bar-role-")),path=join(dir,"save.db");
  t.after(()=>rmSync(dir,{recursive:true,force:true}));
  let db=createDatabase(path,reg);
  const {account}=signup(db,reg,{username:"OlderPlayer",displayName:"Lee",email:"lee@example.invalid",password:randomUUID()});
  const id=account.characterId;
  db.prepare("DELETE FROM role_progress WHERE character_id=? AND role_id='bartender'").run(id);
  db.prepare("UPDATE role_progress SET xp=41 WHERE character_id=? AND role_id='server'").run(id);
  db.close();
  for(const expected of [0,27]){
    db=createDatabase(path,reg);
    try{
      const xp=db.prepare("SELECT xp FROM role_progress WHERE character_id=? AND role_id=?");
      assert.equal(xp.get(id,"server").xp,41);
      assert.equal(xp.get(id,"bartender").xp,expected);
      db.prepare("UPDATE role_progress SET xp=27 WHERE character_id=? AND role_id='bartender'").run(id);
    }finally{db.close()}
  }
});

async function fixture(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true);
  const server=createHttpServer(db,reg,live);
  t.after(()=>{server.close();live.stop();db.close();});
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const register=username=>signup(db,reg,{username,displayName:username,email:username+"@example.invalid",password:randomUUID()+"9A"});
  const worker=register("StarterSam"),other=register("WaiterPat");
  async function api(path,body,code=200,user=worker){
    const res=await fetch("http://127.0.0.1:"+server.address().port+"/v1/"+path,{method:body?"POST":"GET",
      headers:{Authorization:"Bearer "+user.sessionToken,"Content-Type":"application/json"},body:JSON.stringify(body)});
    const result=await res.json();
    assert.equal(res.status,code,path+" "+JSON.stringify(result.error));
    return result;
  }
  const venues=async()=>(await api("regions/"+region+"/restaurants")).restaurants.filter(v=>v.isNpc);
  const list=await venues();
  for(const venue of list){
    assert.ok([1,2].includes(venue.jobOpenings.length));
    assert.equal(new Set(venue.jobOpenings).size,venue.jobOpenings.length);
    assert.ok(venue.jobOpenings.every(r=>["host-busser","server","cook","dishwasher","bartender"].includes(r)));
  }
  const house=list.find(v=>v.jobOpenings.includes(role) && v.jobOpenings.length===2);
  const alternate=house.jobOpenings.find(r=>r!==role);
  const apply=(roleId=role,code=201,user=worker,id=house.id)=>api("restaurants/"+id+"/apply",{roleId},code,user);
  const join=(shift,roleId=role,code=200)=>api("shifts/"+shift+"/join",{kind:"employee",roleId},code);
  const quit=()=>api("character/quit-job",{});
  return {db,live,worker,other,house,alternate,list,api,apply,join,quit,register};
}

test("the best recent role score wins a real vacancy, without displacing the incumbent or awarding practice",async t=>{
  const {db,live,worker,other,house,alternate,api,apply,quit,register}=await fixture(t);
  const rival=register("StrongRival"),vacancy="restaurants/"+house.id+"/apply";
  const first=await apply();
  assert.deepEqual(first.jobScores,{});
  const shift=live.openShift(house.id,null).id;
  const now=Date.now();
  const grade=(person,points,at,job=role,failed=false)=>earnShiftLoot(db,shift,person.account.characterId,job,"server",points,failed,at);
  grade(other,100,now-HIRING_WINDOW-1);
  grade(other,100,now,alternate);
  grade(other,100,null);
  grade(other,60,now-HIRING_WINDOW);
  grade(other,80,now);
  grade(other,0,now,role,true);
  grade(rival,78,now);
  const queue=person=>api(vacancy,{roleId:role,wait:true,score:100},202,person);
  const pending=await queue(other);
  assert.deepEqual(pending.jobScores[role],{average:46.7,samples:3});
  assert.equal(pending.application.position,1);
  assert.equal((await queue(rival)).application.position,1);
  const second=await queue(other);
  assert.equal(second.application.position,2);
  assert.equal(second.application.id,pending.application.id);
  assert.equal(second.application.total,2);
  assert.doesNotMatch(JSON.stringify(second),/StrongRival|78\.0/);
  assert.equal((await api("character/employment")).employment.id,first.employment.id);
  assert.equal((await api("restaurants/"+house.id)).waitingRoles.includes(role),true);
  assert.equal((await api("character/employment",undefined,200,rival)).employment,null);
  await quit();
  const hired=await api("character/employment",undefined,200,rival);
  assert.equal(hired.employment.roleId,role);
  assert.equal(hired.application,null);
  assert.equal((await api("character/employment",undefined,200,other)).application.position,1);
  assert.equal((await api("character/employment",undefined,200,worker)).employment,null);
  await api("character/quit-job",{},200,rival);
  assert.equal((await api("character/employment",undefined,200,other)).employment.roleId,role);
});

test("a vacancy uses today's unrounded records, ignores future scores and breaks ties in application order",async t=>{
  const {live,db,other,house,api,apply,quit,register}=await fixture(t);
  const later=register("NewerWorker"),firstDate=Date.now();
  await apply();
  const shift=live.openShift(house.id,null).id;
  const queue=person=>api("restaurants/"+house.id+"/apply",{roleId:role,wait:true},202,person);
  const grade=(person,n,at)=>earnShiftLoot(db,shift,person.account.characterId,role,role,n,false,at);
  grade(other,10,firstDate-HIRING_WINDOW+1);
  grade(other,90,firstDate);
  grade(later,90,firstDate);
  grade(later,100,firstDate+100);
  await queue(other);
  assert.equal((await queue(later)).application.position,1);
  t.mock.timers.tick(2);
  const after=await api("character/employment",undefined,200,other);
  assert.deepEqual(after.jobScores[role],{average:90,samples:1});
  assert.equal(after.application.position,1);
  await quit();
  assert.equal((await api("character/employment",undefined,200,other)).employment.restaurantId,house.id);
});

test("a player venue fills each position. Applicants can withdraw or take another opening immediately",async t=>{
  const {db,worker,other,register,house,api,apply,quit}=await fixture(t);
  const owner=register("DinerBoss"),candidate=register("NewApplicant"),extra=register("LastApplicant");
  const diner=foundRestaurant(db,reg,owner.account,{name:"The Corner",regionId:region,finance:true}).id;
  const wait=person=>api("restaurants/"+diner+"/apply",{roleId:"server",wait:true},202,person);
  await apply("server",201,worker,diner);
  await apply("server",201,other,diner);
  await apply("server",409,candidate,diner);
  const first=await wait(candidate);
  assert.equal(first.application.position,1);
  const cancel=(who,code)=>api("character/withdraw-application",{id:first.application.id},code,who);
  await cancel(extra,409);
  await cancel(candidate,200);
  assert.equal((await api("character/employment",undefined,200,candidate)).application,null);
  assert.notEqual((await wait(candidate)).application.id,first.application.id);
  await cancel(candidate,409);
  assert.equal((await wait(extra)).application.position,2);
  await apply(role,201,candidate,house.id);
  await quit();
  const next=await api("character/employment",undefined,200,extra);
  assert.equal(next.employment.restaurantId,diner);
  assert.equal(next.employment.roleId,"server");
  assert.equal(next.application,null);
  assert.equal((await api("character/employment",undefined,200,candidate)).employment.restaurantId,house.id);
});

test("only a working bar hires, pays and trains a bartender on its own duty",async t=>{
  const {db,live,worker,list,api,apply,join}=await fixture(t);
  const id=worker.account.characterId,role="bartender";
  const house=list.find(v=>v.barWells>0),cafe=list.find(v=>v.barWells===0);
  assert.ok(house.jobOpenings.includes(role));
  assert.equal(house.hourlyCents[role],DEFAULT_RATES.bartender);
  assert.ok(!cafe.jobOpenings.includes(role));
  assert.equal(cafe.hourlyCents[role],undefined);
  assert.equal(cafe.staff.some(s=>s.roleId===role),false);
  const before=train(db,reg,id,{starter:true,points:1,skills:["bartender-mixing-1"],strengths:Array(5).fill("dexterity")});
  assert.equal(before.classLabel,"Bartender · Mixology");
  assert.equal(before.roles.find(r=>r.id===role).pourMs,40);
  const mix=skillWeb(db,reg,id).find(n=>n.key==="bartender/mixing");
  assert.deepEqual(mix.actions,["Finish a drink without the blender"]);
  assert.match(mix.perks[0].effect,/40 ms/);
  assert.equal(mix.perks[0].level,1);
  assert.equal(mix.perks[1].requires,mix.perks[0].id);
  assert.equal(mix.perks[1].available,true);
  assert.match(mix.perks[1].effect,/80 ms/);
  await apply(role,409,worker,cafe.id);
  const {employment}=await apply(role,201,worker,house.id);
  assert.equal(employment.roleId,role);
  assert.ok(!(await api("restaurants/"+house.id)).jobOpenings.includes(role));
  const shift=live.openShift(house.id,worker.account);
  await join(shift.id,role);
  const duty=db.prepare("SELECT * FROM duty_slots WHERE service_shift_id=? AND role_id=?").all(shift.id,role);
  assert.equal(duty.length,house.barWells);
  assert.equal(duty[0].occupant_character_id,id);
  assert.equal(duty[0].hourly_cents,DEFAULT_RATES.bartender);
  assert.equal(wageSettings(db,house.id,id).barWells,house.barWells);
  assert.equal(staffedHour(DEFAULT_RATES,1)-staffedHour(),DEFAULT_RATES.bartender);
  for(const [action,node] of Object.entries({pour:"mixing",blend:"frozen",restock:"stock",pickup:"fundamentals"}))
    assert.equal(earn(db,id,role+"-"+action,false).node,role+"/"+node);
  assert.ok(skillWeb(db,reg,id).filter(n=>n.role===role).every(n=>n.xp===40));
});
test("player job listings quote the owner's wages and refuse a bar job without a well",async t=>{
  const {db,live,other,worker,apply,list,api}=await fixture(t);
  const pub=list.find(v=>v.barWells>0),cafe=list.find(v=>!v.barWells);
  for(const v of [pub,cafe]){
    ensureLayout(db,reg,v.id);
    db.prepare("UPDATE restaurants SET is_npc=0 WHERE id=?").run(v.id);
  }
  db.prepare("UPDATE restaurants SET owner_character_id=? WHERE id=?").run(other.account.characterId,pub.id);
  db.prepare("INSERT INTO restaurant_wages(restaurant_id,role_id,cents) VALUES(?,'bartender',4760)").run(pub.id);
  const listings=live.listRestaurants(region);
  assert.equal(listings.find(v=>v.id===pub.id).hourlyCents.bartender,4760);
  assert.equal(listings.find(v=>v.id===cafe.id).hourlyCents.bartender,undefined);
  await apply("bartender",409,worker,cafe.id);
  const well=db.prepare("SELECT id,rotation,grid_y FROM object_instances WHERE restaurant_id=? AND definition_id='bar-well'").get(pub.id);
  const move=db.prepare("UPDATE object_instances SET grid_y=?,rotation=? WHERE id=?");
  move.run(0,0,well.id);
  assert.equal(live.listRestaurants(region).find(v=>v.id===pub.id).hourlyCents.bartender,undefined);
  assert.equal((await api("restaurants/"+pub.id+"/wages")).barWells,0);
  await apply("bartender",409,worker,pub.id);
  move.run(well.grid_y,well.rotation,well.id);
  assert.equal(live.listRestaurants(region).find(v=>v.id===pub.id).hourlyCents.bartender,4760);
  assert.equal((await api("restaurants/"+pub.id+"/wages")).barWells,1);
  await apply("bartender",201,worker,pub.id);
  const shift=live.openShift(pub.id,worker.account);
  assert.equal(db.prepare("SELECT hourly_cents FROM duty_slots WHERE service_shift_id=? AND role_id='bartender'").get(shift.id).hourly_cents,4760);
});
test("a broken bar no longer advertises or staffs a bartender",async t=>{
  const {db,live,list}=await fixture(t);
  const house=list.find(v=>v.barWells>0);
  ensureLayout(db,reg,house.id);
  db.prepare("UPDATE object_instances SET wear=100 WHERE definition_id='bar-well' AND restaurant_id=?").run(house.id);
  const listing=live.listRestaurants(region).find(v=>v.id===house.id);
  assert.equal(listing.barWells,0);
  assert.ok(!listing.jobOpenings.includes("bartender"));
  assert.ok(!listing.staff.some(s=>s.roleId==="bartender"));
  const shift=live.openShift(house.id,null);
  assert.ok(!live.snapshot(shift.id).dutySlots.some(s=>s.roleId==="bartender"));
});
test("a new bartender can settle in any region and find local work",t=>{
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  for(const {id} of db.prepare("SELECT id FROM regions").all()){
    const list=live.listRestaurants(id);
    assert.ok(list.some(v=>v.barWells && v.jobOpenings?.includes("bartender")),id);
    assert.ok(list.some(v=>!v.barWells && !v.jobOpenings?.includes("bartender")),id);
  }
});
test("settling limits new hires and rehires to the home region while preserving an existing job",async t=>{
  const {live,worker,house,api,apply,join,quit}=await fixture(t);
  const home="us-pacific-northwest";
  await apply();
  await api("character/set-region",{regionId:home});
  const shift=live.openShift(house.id,worker.account);
  await join(shift.id);
  live.leave(worker.account,shift.id);
  await quit();

  const refused=await apply(role,403);
  assert.match(refused.error.message,/home region/);
  assert.throws(()=>live.apply(worker.account,house.id,{roleId:role}),{status:403});
  assert.equal((await api("character/employment")).employment,null);
  const local=(await api("regions/"+home+"/restaurants")).restaurants.find(r=>r.jobOpenings?.length);
  const {employment}=await apply(local.jobOpenings[0],201,worker,local.id);
  assert.equal(employment.regionId,home);
});

test("an advertised vacancy is exclusive, returns after quitting and preserves the original job on rehire",async t=>{
  const {live,worker,other,house,alternate,api,apply,join,quit}=await fixture(t);
  const openings=async()=>(await api("restaurants/"+house.id)).jobOpenings;
  assert.deepEqual(await openings(),house.jobOpenings);
  await apply("manager",409);
  await apply("chef",409);
  const {employment}=await apply();
  assert.deepEqual(employment.promotion,{xp:0,requiredXp:200,quality:null,requiredQuality:80,unlocked:false});
  assert.deepEqual((await api("bootstrap")).employment.promotion,employment.promotion);
  assert.deepEqual(await openings(),[alternate]);
  await apply(role,409,other);
  const shift=live.openShift(house.id,null);
  await join(shift.id,alternate,403);
  await join(shift.id);
  await join(shift.id,"manager",403);
  assert.equal(live.snapshot(shift.id).presences.find(p=>p.characterId===worker.account.characterId).roleId,role);
  live.leave(worker.account,shift.id);
  await quit();
  assert.deepEqual(await openings(),house.jobOpenings);
  await apply(alternate,409);
  const back=await apply();
  assert.equal(back.employment.id,employment.id);
  assert.equal(back.employment.roleId,role);
  assert.equal((await apply(alternate,201,other)).employment.roleId,alternate);
  assert.deepEqual(await openings(),[]);
});

test("starting a job replaces only unattended NPC service with one shared five-minute prep",async t=>{
  const {live,house,api,apply,join,other}=await fixture(t);
  const path="restaurants/"+house.id+"/shifts";
  const ambient=live.openShift(house.id,null);
  assert.equal(ambient.prepUntil,null);
  await api(path,{},403,other);
  await apply();
  const fresh=await api(path,{},201);
  assert.notEqual(fresh.id,ambient.id);
  assert.equal(fresh.prepUntil,Date.now()+PREP_MS);
  assert.equal(live.snapshot(fresh.id).parties.length,0);
  const joined=await join(fresh.id);
  assert.equal(joined.snapshot.canDeclareTraining,false);
  assert.equal(joined.snapshot.restaurant.npcStaffEnabled,true);
  const coworkers=joined.snapshot.dutySlots.filter(s=>s.staffing==="npc");
  assert.ok(coworkers.length>0);
  for(const slot of coworkers)assert.ok(Number.isInteger(slot.npc.level) && slot.npc.level>=1 && slot.npc.level<=5);
  t.mock.timers.tick(PREP_MS-1);
  const again=await api(path,{},201);
  assert.equal(again.id,fresh.id);
  assert.equal(again.prepUntil,fresh.prepUntil);
  await api("shifts/"+fresh.id+"/join",{kind:"guest"},409,other);
  t.mock.timers.tick(1);
  live.tick();
  assert.equal(live.snapshot(fresh.id).shift.serviceMode,"open");
});

test("an already occupied employer keeps its shift, and a real host ticket earns only matching job XP once",async t=>{
  const {db,live,worker,house,apply,join,api}=await fixture(t);
  const {employment}=await apply(),me=worker.account.characterId;
  const shift=live.openShift(house.id,null).id;
  await join(shift);
  assert.equal((await api("restaurants/"+house.id+"/shifts",{},201)).id,shift);
  const view=()=>live.view(live.snapshot(shift),me);
  const taskId=view().tasks.find(t=>t.ownerRoleId===role).id;
  const send=(type,payload,id=randomUUID())=>live.handleCommand(worker.account,{type,payload,id,shiftId:shift});
  send("task.claim",{taskId,visual:true});
  let result;
  for(let phase=0;phase<5;phase++){
    const task=view().tasks.find(t=>t.id===taskId);
    const payload={taskId,phase,action:task.phase.actions[0],inputs:visualAnswer(task.challenge)};
    const command=randomUUID();
    result=send("task.action",payload,command);
    assert.equal(result.success,true);
    assert.deepEqual(send("task.action",payload,command),result);
    if(result.completed)break;
  }
  assert.equal(result.completed,true);
  const grades=(await api("character/employment")).jobScores[role];
  const history=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json);
  assert.equal(grades.samples,history.length,"a repeated action cannot count twice");
  assert.equal(grades.average,Math.round(10*history.reduce((sum,entry)=>sum+entry.score,0)/history.length)/10);
  const progress=promotion(db,employment.id);
  assert.equal(progress.xp,db.prepare("SELECT xp FROM role_progress WHERE character_id=? AND role_id=?").get(me,role).xp);
  assert.ok(progress.xp>0 && progress.xp<progress.requiredXp);
  assert.equal(progress.quality,result.score);
  assert.equal(jobReview(db,shift,me,taskId,role,99,100,Date.now()),false);
  assert.equal(jobReview(db,shift,me,randomUUID(),"cook",99,100,Date.now()),false);
  live.leave(worker.account,shift);
  assert.equal(jobReview(db,shift,me,randomUUID(),role,99,100,Date.now()),false);
  assert.deepEqual((await api("character/employment")).employment.promotion,progress);
});

test("a promotion needs 200 job XP and 80% over the latest ten tickets, persists across rehire and stays local",async t=>{
  const {db,live,house,worker,list,apply,join,quit,api}=await fixture(t);
  const {employment}=await apply();
  const shift=live.openShift(house.id,null).id;
  await join(shift);
  const grade=quality=>jobReview(db,shift,worker.account.characterId,randomUUID(),role,20,quality,Date.now());
  const progress=()=>promotion(db,employment.id);
  assert.equal(grade(79),false);
  for(let i=0;i<8;i++)assert.equal(grade(80),false);
  assert.equal(progress().xp,180);
  assert.equal(grade(80),false);
  assert.equal(progress().xp,200);
  assert.equal(progress().quality,79);
  await join(shift,"manager",403);
  assert.equal(grade(80),true);
  const earned=progress();
  assert.deepEqual(earned,{xp:220,requiredXp:200,quality:80,requiredQuality:80,unlocked:true});
  assert.equal(grade(0),false);
  assert.deepEqual(progress(),earned);
  assert.equal((await join(shift,"manager")).roleId,"manager");
  live.leave(worker.account,shift);
  await quit();
  const next=list.find(v=>v.id!==house.id && v.jobOpenings.includes(role));
  const elsewhere=await apply(role,201,worker,next.id);
  assert.equal(elsewhere.employment.promotion.xp,0);
  assert.equal(elsewhere.employment.promotion.unlocked,false);
  await quit();
  assert.deepEqual((await apply()).employment.promotion,earned);
  assert.deepEqual((await api("bootstrap")).employment.promotion,earned);
});

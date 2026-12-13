import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {jobReview,promotion} from "../dist/server/npc-jobs.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent(),region="us-mid-atlantic",role="host-busser";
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
    assert.ok(venue.jobOpenings.every(r=>["host-busser","server","cook","dishwasher"].includes(r)));
  }
  const house=list.find(v=>v.jobOpenings.includes(role) && v.jobOpenings.length===2);
  const alternate=house.jobOpenings.find(r=>r!==role);
  const apply=(roleId=role,code=201,user=worker,id=house.id)=>api("restaurants/"+id+"/apply",{roleId},code,user);
  const join=(shift,roleId=role,code=200)=>api("shifts/"+shift+"/join",{kind:"employee",roleId},code);
  const quit=()=>api("character/quit-job",{});
  return {db,live,worker,other,house,alternate,list,api,apply,join,quit};
}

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

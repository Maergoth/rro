import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {signup} from "../dist/server/auth.js";
import {LiveService} from "../dist/server/live-service.js";
import {Rehearsal} from "../dist/server/rehearsal.js";
import {regionalMarket,WAVE_MS} from "../dist/server/market.js";

function session(t){
  t.mock.timers.enable({apis:["Date"],now:Math.floor(Date.now()/WAVE_MS)*WAVE_MS+100});
  const reg=loadContent(),db=createDatabase(":memory:",reg);
  const live=new LiveService(db,reg,10,5,true);
  t.after(()=>{live.stop();db.close();});
  const create=username=>signup(db,reg,{username,password:randomUUID(),email:username+"@example.invalid",displayName:username}).account;
  const host=create("host"),crew=create("crew");
  const room=new Rehearsal(db,reg,live,host.characterId);
  const call=(user,action="state",params={})=>room.command(user,{action,...params});
  const ready=user=>call(user,"ready",{ready:true});
  const role=(user,role)=>call(user,"role",{role});
  call(host);
  return {host,crew,room,live,db,reg,call,ready,role};
}

test("lobby enforces role reservations, all-ready start, a single close and independent regional receipts",t=>{
  const {host,crew,live,db,reg,call,ready,role}=session(t);
  role(host,"chef");
  assert.throws(()=>role(crew,"chef"),/open duty/);
  assert.throws(()=>call(crew,"region",{region:"fr-idf"}),/captain/);
  role(crew,"cook");
  ready(host);
  assert.throws(()=>call(host,"start"),/ready/);
  ready(crew);
  call(host,"region",{region:"fr-idf"});
  assert.equal(call(crew).ready,false);
  ready(crew);ready(host);
  const x=call(host,"start");
  assert.equal(x.closeAt-Date.now(),180000);
  assert.equal(x.shift,call(crew).shift);
  assert.equal(call(host,"start").shift,x.shift);
  assert.equal(x.score.needed,6);
  live.join(host,x.shift,{kind:"employee",roleId:"chef"});
  live.join(crew,x.shift,{kind:"employee",roleId:"cook"});
  assert.throws(()=>call(crew,"finish"),/captain/);
  call(host,"finish");
  live.tick();
  const loss=call(host);
  assert.equal(loss.phase,"results");
  assert.equal(loss.score.won,false);
  assert.deepEqual(loss.score,call(crew).score);
  const prior=regionalMarket(db,reg,"fr-idf").used;
  assert.equal(call(host,"retry").ready,false);
  call(host,"region",{region:"gb-london"});
  ready(host);ready(crew);
  assert.notEqual(call(host,"start").shift,x.shift);
  assert.equal(regionalMarket(db,reg,"fr-idf").used,prior);
});

test("a visiting player's extra split cannot skip the meal and precise work wins the rehearsal",t=>{
  const {host,crew,live,db,call,ready,role}=session(t);
  role(crew,"guest");
  ready(host);ready(crew);
  const {shift}=call(host,"start");
  live.join(host,shift,{kind:"employee",roleId:"server"});
  const {partyId}=live.join(crew,shift,{kind:"guest"});
  const send=(user,type,payload)=>live.handleCommand(user,{id:randomUUID(),type,shiftId:shift,payload});
  const request=send(crew,"guest.challenge",{challenge:"split-check",dimension:"timing-window",intensity:"focused"});
  assert.equal(call(crew).earnings,-1900); // Focused requests round to the nearest 50 cents.
  const play=(taskId,miss=false)=>{
    send(host,"task.claim",{taskId});
    for(let phase=0;phase<3;phase++){
      const task=live.snapshot(shift).tasks.find(t=>t.id===taskId);
      const {period,center}=task.timing;
      if(!miss)t.mock.timers.tick(Math.round(period*center/2));
      const payload={taskId,phase,action:task.phase.actions[0]};
      const step=send(host,"task.action",payload);
      if(miss)assert(step.score<70);
      else assert(step.score>=75);
      if(phase===0)assert.throws(()=>send(host,"task.action",payload),/current step/);
    }
  };
  play(request.taskId);
  assert.equal(db.prepare("SELECT service_phase FROM parties WHERE id=?").get(partyId).service_phase,"host-busser-arrival-dialogue");
  assert.equal(call(host).score.defended,1);
  for(let i=0;i<38;i++){
    live.simulateNpc(shift);
    const card=live.snapshot(shift).tasks.find(t=>t.partyId===partyId && t.ownerRoleId==="server");
    if(card)play(card.id);
    if(db.prepare("SELECT 1 FROM restaurant_reviews WHERE party_id=?").get(partyId))break;
  }
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM restaurant_reviews WHERE party_id=?").get(partyId).n,1);
  const extra=live.snapshot(shift).tasks.find(t=>t.ownerRoleId==="server");
  play(extra.id,true);
  assert.equal(call(host).score.won,true);
  const minutes=call(host).closeAt-Date.now();
  assert(minutes>0);
  t.mock.timers.tick(minutes+1);
  live.tick();
  assert.equal(call(host).phase,"results");
  assert.equal(call(crew).score.won,true);
});

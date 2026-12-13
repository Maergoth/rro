// Two restaurant employees, one second of input per packet. Use --blind to
// compare how the same floor policy behaves without the tip lead on tickets.
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mock} from "node:test";
import {mkdirSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";
import {spawnSync} from "node:child_process";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {setMenu} from "../../dist/server/menu.js";
import {orderProteins} from "../../dist/server/protein-stock.js";
import {train} from "../../dist/server/training.js";
import {visualAnswer} from "../../tests/visual-inputs.mjs";
import {choose} from "./service-plan.mjs";

const blind=process.argv.includes("--blind"),lunch=process.argv.includes("--lunch");
const render=process.argv.includes("--render");
const panels={queue:null,scores:null,me:""};
const trial="service-pair-"+(lunch?"lunch":"rush")+(blind?"-blind":"");
const regionId="us-mid-atlantic",start=Date.UTC(2027,3,16,lunch?16:22);
mock.timers.enable({apis:["Date"],now:start});
const random=Math.random;
let seed=108;
Math.random=()=>((seed=Math.imul(1664525,seed)+1013904223>>>0)/4294967296);
const registry=loadContent(),db=createDatabase(":memory:",registry),live=new LiveService(db,registry,1,1,false,true);
try{
  const players=["June","Drew"].map(name=>{
    const {account}=signup(db,registry,{username:name+"Floor",email:name+"@example.invalid",displayName:name,password:randomUUID()});
    const me=account.characterId;
    train(db,registry,me,{starter:true,points:1,strengths:["charisma","charisma","dexterity","dexterity","intellect"],
      skills:["server-fundamental-1"]});
    return {name,account,me,since:0,won:0,lost:0};
  });
  const [a,b]=players;
  const {id}=foundRestaurant(db,registry,a.account,{name:"The Window Seat",regionId,finance:true});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),b.me,id,regionId,"server",Date.now());
  setMenu(db,id,a.me,{mains:["house"],drinks:["soda"],bulk:false});
  orderProteins(db,id,a.me,{requestId:randomUUID(),firstOrder:true,items:[{protein:"patty",portions:100}]});
  const shiftId=live.openShift(id,a.account,2).id;
  for(const p of players)live.join(p.account,shiftId,{kind:"employee",roleId:"server"});
  const samples=[],visits=new Map();
  let races=0,shown=0,hints=0,priority=0;
  // Let six minutes of arrivals play out. Stay for three minutes to settle
  // active checks. No direct database edits during the shift.
  for(let tick=-300;tick<540;tick++){
    if(tick%30===0)for(const p of players)live.heartbeat(p.account,shiftId);
    if(tick===360)live.handleCommand(a.account,{id:randomUUID(),type:"shift.seating",shiftId,payload:{limit:0}});
    const snapshot=tick>=0?live.snapshot(shiftId):null;
    const moves=[];
    for(const [i,p] of players.entries()){
      if(!snapshot)continue;
      const view=live.view(snapshot,p.me);
      if(render && i===0){
        const jobs=view.tasks.filter(t=>t.ownerRoleId==="server" && t.state==="open");
        const leads=new Set(jobs.map(t=>t.context.assignedServerId));
        const rank=jobs.length+(jobs.some(t=>t.context.suggestedServerId)?100:0);
        if(leads.has(a.me) && leads.has(b.me) && rank>priority){
          panels.queue=view;priority=rank;
        }
      }
      if(blind)for(const t of view.tasks){
        delete t.context.assignedServerId;
        delete t.context.serverName;
        delete t.context.suggestedServerId;
        delete t.context.suggestedName;
      }
      const t=choose({view,me:p.me});
      if(!t)continue;
      const claim=t.state==="open";
      if(claim&&t.context.assignedServerId)shown++;
      if(claim&&t.context.suggestedServerId)hints++;
      const c=t.challenge??t.steps?.[t.phaseIndex]?.challenge;
      const ms=claim?(i===tick%2?185:349):Math.max(25,p.since-Date.now()+
        (c.kind==="pour"?c.target+50:c.kind==="tray"?2600:c.service?3200:1700));
      if(ms>=1000)continue;
      const payload={taskId:t.id,...(claim?{visual:true}:{phase:t.phaseIndex,inputs:visualAnswer(c)})};
      const command={type:claim?"task.claim":"task.action",payload,shiftId,id:randomUUID(),issuedAt:Date.now()+ms};
      moves.push({p,t,command});
    }
    const racing=moves.length===2 && moves[0].t.id===moves[1].t.id;
    if(racing)races++;
    mock.timers.tick(1000);
    if(moves.length){
      const responses=live.resolveFrame(shiftId,moves.map(m=>({account:m.p.account,commands:[m.command]})),false);
      responses.forEach(([reply],index)=>{
        const {p,t,command}=moves[index];
        if(reply.error){
          assert.ok(racing && reply.error.status===409,reply.error.message);
          assert.ok(command.issuedAt>moves[1-index].command.issuedAt);
          p.lost++;
          return;
        }
        if(racing)p.won++;
        p.since=command.issuedAt;
        if(reply.result.completed && t.ownerRoleId==="server" && t.partyId){
          if(!visits.has(t.partyId))visits.set(t.partyId,[]);
          visits.get(t.partyId).push([tick,p.name,t.activityId,t.context.serverName??null]);
        }
      });
    }
    live.tick();
  }
  const snapshot=live.snapshot(shiftId);
  const tips=db.prepare("SELECT t.*,c.name FROM server_tips t JOIN characters c ON c.id=t.character_id WHERE shift_id=?").all(shiftId);
  const blocked=tips.filter(tip=>visits.get(tip.party_id)?.find(a=>a[2]==="server-contextual-greeting")?.[1]!==tip.name);
  for(const p of players){
    const view=live.view(snapshot,p.me);
    if(p===a){panels.me=a.me;panels.scores=view;}
    const lead=tips.filter(tip=>tip.character_id===p.me);
    assert.equal(view.rewardProgress.tables,lead.length);
    assert.equal(view.rewardProgress.tipCents,lead.reduce((n,t)=>n+t.tip_cents,0));
    assert.equal(view.rewardProgress.score,Math.min(100,Math.floor(view.rewardProgress.tipCents/900)));
    samples.push({name:p.name,won:p.won,lost:p.lost,tables:lead.length,tips:view.rewardProgress.tipCents,
      score:view.rewardProgress.score});
  }
  assert.equal(a.lost+b.lost,races);
  assert.equal(new Set(tips.map(t=>t.party_id)).size,tips.length);
  assert.ok(tips.length>=2);
  const report={trial,races,shown,hints,settled:tips.length,differentGreeter:blocked.length,pending:snapshot.parties.length,samples};
  console.log(report);
  const timeline=tips.map(tip=>({leader:tip.name,tip:tip.tip_cents,events:visits.get(tip.party_id)}));
  mkdirSync("run/playtest",{recursive:true});
  writeFileSync("run/playtest/"+trial+".json",JSON.stringify({...report,timeline},null,2));
}finally{
  live.stop();db.close();mock.timers.reset();Math.random=random;
}
if(render){
  assert.ok(!blind && panels.queue,"Run in a busy service with a visible lead for each worker.");
  const scratch=resolve("run/playtest",trial+"-render");
  mkdirSync(scratch,{recursive:true});
  mkdirSync("run/models",{recursive:true});
  const input=resolve(scratch,"frames.json");
  writeFileSync(input,JSON.stringify(panels));
  const game=spawnSync(process.env.GODOT||"godot",["--resolution","920x870","--position","5000,5000","--disable-vsync",
    "--path","apps/client-godot","--log-file",resolve(scratch,"godot.log"),"--script","../../tools/playtest/service-pair.gd",
    "--",input,resolve("run/models/career-service-leads.png")],{windowsHide:true,timeout:25000,encoding:"utf8",
    env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch}});
  const log=game.stdout+game.stderr;
  console.log(log);
  assert.equal(game.status,0,game.error?.message);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:/);
  assert.match(log,/Verified table leads/);
}

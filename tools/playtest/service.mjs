// Build dist/server first. The sandbox restaurant and account live only in memory.
// Usage: node --no-warnings tools/playtest/service.mjs [--rush] [--mistake] [--empty] [--focus] [--host] [--render]
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,mkdtempSync,writeFileSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join,resolve} from "node:path";
import {randomUUID} from "node:crypto";
import {mock} from "node:test";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {setMenu} from "../../dist/server/menu.js";
import {orderProteins} from "../../dist/server/protein-stock.js";
import {train} from "../../dist/server/training.js";
import {choose} from "./service-plan.mjs";

const rush=process.argv.includes("--rush");
const host=process.argv.includes("--host");
const render=process.argv.includes("--render");
const boards={};
const start=Date.UTC(2027,3,16,rush?22:16);
mock.timers.enable({apis:["Date"],now:start});
let random=108;
const oldRandom=Math.random;
Math.random=()=>((random=Math.imul(1664525,random)+1013904223>>>0) / 4294967296);
const registry=loadContent();
const db=createDatabase(":memory:",registry);
const live=new LiveService(db,registry,1,1,false,true);
try {
  const {account}=signup(db,registry,{username:"ServerDay",displayName:"June",
    email:"june@example.invalid",password:randomUUID()});
  const me=account.characterId;
  train(db,registry,me,{starter:true,points:1,strengths:["charisma","charisma","dexterity","dexterity","intellect"],
    skills:[host?"host-busser-fundamental-1":"server-fundamental-1"]});
  const {id}=foundRestaurant(db,registry,account,{name:"First Round",regionId:"us-mid-atlantic",finance:true});
  setMenu(db,id,me,{mains:[rush?"tasting":"house"],drinks:[rush?"sunset":"soda"],bulk:false});
  if(!process.argv.includes("--empty"))orderProteins(db,id,me,{requestId:randomUUID(),firstOrder:true,
    items:[{protein:rush?"medallion":"patty",portions:16}]});
  const shiftId=live.openShift(id,account).id;
  live.join(account,shiftId,{kind:"employee",roleId:host?"host-busser":"server"});
  const send=(type,payload)=>live.handleCommand(account,{id:randomUUID(),type,payload,shiftId});
  const observe=()=>live.view(live.snapshot(shiftId),me);
  const seconds=()=>((Date.now()-start)/1000-300);
  let tick=start+1000;
  function advance(ms) {
    const end=Date.now()+ms;
    while(tick<=end) {
      mock.timers.tick(tick-Date.now());
      live.heartbeat(account,shiftId);
      live.tick();
      tick+=1000;
    }
    mock.timers.tick(end-Date.now());
  }
  advance(300000);
  let mistake=process.argv.includes("--mistake");
  const visits=new Map();
  let focus;
  const name=p=>visits.get(p)??"other";
  let last;
  const duration=rush?165:120;
  for(let i=0;i<duration+20 && seconds()<duration;i++) {
    const view=observe();
    for(const p of view.parties)if(!visits.has(p.id))visits.set(p.id,"#"+(visits.size+1));
    const task=host?view.tasks.find(t=>t.state==="open" && t.ownerRoleId==="host-busser"):
      choose({view:focus?{...view,tasks:view.tasks.filter(t=>t.partyId===focus)}:view,me,last,second:seconds()});
    if(!task){advance(1000);continue;}
    if(process.argv.includes("--focus") || render || host)focus??=task.partyId;
    const tag=name(task.partyId);
    const begin=seconds();
    send("task.claim",{taskId:task.id,visual:true});
    const attempts=[];
    for(let phase=task.phaseIndex;phase<task.phaseCount;phase++) {
      const row=observe().tasks.find(r=>r.id===task.id);
      const c=row.challenge;
      const {kind,sequence,target,recipe}=c;
      let inputs=sequence.length?[...sequence]:[target];
      let work=kind==="tray"?2600:c.service?3600:1700;
      if(kind==="pour") {
        const hold=target+(mistake?650:75);
        mistake=false;
        inputs=[sequence[0],hold];
        work=900+hold;
      }
      advance(work);
      last=send("task.action",{taskId:task.id,phase,inputs});
      let choice=kind;
      if(c.service) {
        boards[c.service.stage]=c;
        choice=c.service.stage+"("+inputs+")";
      } else if(kind==="order")choice=recipe?.orderPart+"="+recipe?.options?.[target];
      else if(kind==="pour")choice=inputs[1]+"ms";
      else if(c.seating){
        const p=view.parties.find(p=>p.id===task.partyId);
        assert.equal(c.seating.table,p.tableLabel);
        assert.equal(c.seating.guests,p.size);
        if(!boards.arrival)boards.arrival=c;
        choice=`party of ${p.size} at ${p.tableLabel}, seats ${inputs}`;
      } else if(kind==="seat"){
        const p=view.parties.find(p=>p.id===task.partyId);
        choice=`party of ${p?.size} at ${p?.tableLabel} sees ${2+(c.seed+c.variant*7+phase)%4} at table ${3*phase+target+1}`;
      }
      attempts.push(choice+" "+last.score+(last.success?"":" "+last.outcome));
    }
    console.log(begin.toFixed(1),tag,task.activityId,attempts.join(" | "),"→",last.handoff);
    advance(600);
  }
  console.log("T+",seconds().toFixed(1), observe().rewardProgress);
  if(boards.payment){
    const row=db.prepare("SELECT check_cents FROM server_tips WHERE party_id=?").get(focus);
    if(row)assert.equal(row.check_cents,boards.payment.service.checkCents);
  }
  for(const [partyId,tag] of [...visits].slice(0,2)){
    const timeline=db.prepare(`SELECT activity_id job, (created_at-?)/1000.0 ready,
      (completed_at-?)/1000.0 done, claimed_by_character_id=? as mine, state
      FROM service_tasks WHERE party_id=? ORDER BY created_at,rowid`).all(start+300000,start+300000,me,partyId);
    console.log(tag,timeline.map(r=>r.job+"@"+r.ready+"–"+(r.done??r.state)).join(" "));
    const payment=db.prepare(`SELECT check_cents,tip_cents,percent FROM server_tips WHERE party_id=? AND character_id=?`).get(partyId,me);
    console.log(tag,payment,db.prepare("SELECT * FROM restaurant_reviews WHERE party_id=?").get(partyId)?.rating);
  }
} finally {
  live.stop();
  db.close();
  Math.random=oldRandom;
  mock.timers.reset();
}
if(render) {
  assert.ok(host?boards.arrival:boards.checkback && boards.dessert && boards.payment);
  mkdirSync("run/models",{recursive:true});
  const scratch=mkdtempSync(join(tmpdir(),"rro-table-"));
  try {
    const path=join(scratch,"boards.json");
    writeFileSync(path,JSON.stringify(boards));
    const game=spawnSync(process.env.GODOT||"godot",["--resolution",host?"1024x540":"1024x1572","--position","5000,5000","--disable-vsync",
      "--path","apps/client-godot","--log-file",join(scratch,"godot.log"),"--script","../../tools/playtest/service.gd",
      "--",path,resolve(host?"run/models/career-host-seating.png":"run/models/career-table-service.png")],{windowsHide:true,timeout:25000,encoding:"utf8",
      env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch}});
    const log=game.stdout+game.stderr;
    console.log(log);
    assert.equal(game.status,0,game.error?.message);
    assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:/);
    assert.match(log,/Verified service inputs/);
  } finally {rmSync(scratch,{recursive:true,force:true});}
}

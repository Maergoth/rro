// Isolated, synchronous replay of server inputs. The committed fixture uses
// invented accounts. Never record a live command_log or a production save.
import {createHash} from "node:crypto";
import {readFileSync,writeFileSync} from "node:fs";
import {pathToFileURL} from "node:url";
import assert from "node:assert/strict";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {signup} from "../../dist/server/auth.js";
import {LiveService} from "../../dist/server/live-service.js";
import {visualAnswer} from "../../tests/visual-inputs.mjs";

const fixture=new URL("../../planning/drills/chef-replay.json",import.meta.url);
const digest=value=>createHash("sha256").update(JSON.stringify(value)).digest("hex");
export const recording=()=>JSON.parse(readFileSync(fixture,"utf8"));

function playerState(db,id,task){
  // Use logical keys and deterministic row order across builds. Random
  // database IDs, session secrets and wall-clock diagnostics are excluded.
  return {
    chef:db.prepare("SELECT xp,level,cash_cents,skill_points FROM characters WHERE id=?").get(id),
    role:db.prepare("SELECT xp,level,tasks_completed,failures_recovered FROM role_progress WHERE character_id=? AND role_id='chef'").get(id),
    actor:db.prepare("SELECT role_id,position_x,position_y,direction_x,direction_y FROM shift_presences WHERE character_id=?").get(id),
    task:db.prepare("SELECT activity_id,state,phase_index,score_total,action_count,replace(history_json,?, 'replay-chef') AS history_json,completed_at FROM service_tasks WHERE id=?").get(id,task),
    receipts:db.prepare("SELECT command_id,command_type,created_at FROM command_log WHERE character_id=? ORDER BY id").all(id),
    transfers:db.prepare("SELECT category,amount_cents FROM ledger_entries WHERE character_id=? ORDER BY rowid").all(id)
  };
}

function script(live,shift,id,taskId){
  const task=live.view(live.snapshot(shift),id).tasks.find(t=>t.id===taskId);
  const claim={id:"claim-round-1",type:"task.claim",payload:{taskId,visual:true},ageMs:900};
  const actions=task.steps.map(({challenge,actions},phase)=>({
    id:"plate-phase-"+phase,type:"task.action",ageMs:700-300*phase,
    payload:{taskId,phase,action:actions[0],inputs:visualAnswer(challenge)}
  }));
  return [
    {at:1000,commands:[claim,...actions]},
    {at:1200,commands:[claim,...actions]},
    {at:2200,commands:[{id:"bad-task",type:"task.claim",payload:{taskId:"removed"},ageMs:500},
      {id:"walk-away",type:"move",payload:{seq:1,runs:[[1,0,1]]},ageMs:0}]},
  ];
}

export function replay(input,{record=false}={}){
  const clock=Date.now,rng=Math.random;
  let state=input.seed,now=input.start;
  let db,live;
  assert.ok(Number.isSafeInteger(state)&&Number.isSafeInteger(now)&&input.format===1);
  try{
    Date.now=()=>now;
    Math.random=()=>((state=(Math.imul(state,1664525)+1013904223)>>>0)/4294967296);
    const registry=loadContent();
    db=createDatabase(":memory:",registry);
    live=new LiveService(db,registry,1,1,false,true);
    const {account}=signup(db,registry,{username:"ReplayChef",displayName:"Lee",email:"playback@example.invalid",password:"Isolated42!"});
    const id=account.characterId;
    const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES ('hire',?,?,?,'chef',?)")
      .run(id,house.id,house.region_id,now);
    const shift=live.openShift(house.id,null).id;
    live.join(account,shift,{kind:"employee",roleId:"chef"});
    const taskId="replay-plate-"+input.seed;
    const task=live.createTask(shift,"chef-plate-inspection",null,null,{orderCents:2500});
    db.prepare("UPDATE service_tasks SET id=? WHERE id=?").run(taskId,task);
    const frames=record?script(live,shift,id,taskId):input.frames;
    assert.ok(Array.isArray(frames)&&frames.length>0);
    const result=[];
    for(const [i,frame] of frames.entries()){
      assert.ok(Number.isSafeInteger(frame.at)&&frame.at>=now-input.start);
      now=input.start+frame.at;
      const answers=live.handleBatch(account,shift,frame.commands.map(c=>({...c,shiftId:shift})));
      const status=answers.map(a=>a.error?.status??200);
      const saved=playerState(db,id,taskId);
      const hash=digest(saved);
      if(!record){
        assert.deepEqual(status,frame.status,"Unexpected command status at frame "+i);
        assert.equal(hash,frame.hash,"State diverged at frame "+i+" ("+frame.at+" ms)");
      }
      result.push({at:frame.at,commands:frame.commands,status,hash});
    }
    const final=playerState(db,id,taskId);
    assert.equal(final.task.state,"completed");
    assert.equal(final.task.action_count,3);
    assert.ok(final.chef.xp>0);
    return {...input,frames:result};
  }finally{
    try{live?.stop();db?.close();}finally{Date.now=clock;Math.random=rng;}
  }
}

if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){
  if(process.argv[2]==="--record"){
    const trace=replay({format:1,start:1797756000000,seed:82034},{record:true});
    replay(trace);
    writeFileSync(fixture,JSON.stringify(trace,null,2)+"\n");
  }else console.log("Shift replay passed",replay(recording()).frames.map(f=>f.hash));
}

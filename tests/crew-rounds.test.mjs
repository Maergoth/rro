import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {CrewPaths} from "../dist/server/crew-paths.js";
import {LiveService} from "../dist/server/live-service.js";
import {pantry} from "../dist/server/pantry.js";
import {drawerView} from "../dist/server/drawers.js";

function floor(){
  const width=16,height=8;
  const collision={width,height,speed:2,cells:Array(width*height).fill(0),boxes:[]};
  const objects=[],interactionPoints={};
  for(const [id,x,definitionId] of [["soda",1,"service-station"],["beans",4,"espresso"],["tea",7,"service-station"],
      ["latte",10,"espresso"],["cola",13,"service-station"],["board",14,"prep"]]){
    objects.push({x,y:0,id,definitionId,rotation:0});
    collision.boxes.push([x-.2,-.2,x+1.2,1.2]);
    interactionPoints[id]=[{x:x+.5,y:1.5}];
  }
  const slots=Array.from({length:3},(_,i)=>({id:"slot"+i,slotIndex:2*i,roleId:"server",npc:{},staffing:"npc"}));
  return {layout:{collision,interactionPoints,objects,walls:[]},slots};
}

test("opening rounds visit role-specific work points and pause for a two-way chat without spectator acceleration",()=>{
  const paths=new CrewPaths(),{layout,slots}=floor();
  const step=t=>paths.update("morning",layout,slots,[],t,{mode:"prep"});
  const seen=new Map(),poses=new Set();
  let previous=step(0),chat;
  for(let now=500;now<=300000;now+=500){
    const crew=step(now);
    assert.deepEqual(step(now+400),crew);
    assert.equal(new Set(crew.map(p=>p.x+"/"+p.y)).size,slots.length);
    for(const [index,p] of crew.entries()){
      const old=previous[index];
      assert.ok(Math.abs(old.x-p.x)+Math.abs(old.y-p.y)<=1);
      if(!p.round)continue;
      const {intent,targetId,partnerId,startedAt,until}=p.round;
      assert.ok(startedAt<=now && now<until);
      assert.notEqual(targetId,"board");
      assert.deepEqual(layout.interactionPoints[targetId][0],{x:p.x,y:p.y});
      if(!seen.has(p.id))seen.set(p.id,new Set());
      seen.get(p.id).add(targetId);
      poses.add(intent);
      if(intent==="chat"){
        const other=crew.find(c=>c.id===partnerId);
        assert.equal(other.round.partnerId,p.id);
        assert.equal(other.round.startedAt,startedAt);
        assert.ok(Math.hypot(p.x-other.x,p.y-other.y)<=3.5);
        chat??={now,p};
      }
    }
    previous=crew;
  }
  assert.ok(chat);
  assert.ok(poses.has("phone") && poses.has("prep") && poses.has("lean") && poses.has("check"));
  for(const s of slots)assert.ok(seen.get(s.id).size>=3);
  // Replay to exactly that chat, then assign a real ticket on the same frame.
  paths.clear("morning");
  for(let t=0;t<=chat.now;t+=500)step(t);
  const worker=slots.find(s=>s.id===chat.p.id);
  worker.npc.activityId="server-beverage-discovery";
  for(const p of step(chat.now))if([chat.p.id,chat.p.round.partnerId].includes(p.id))assert.equal(p.round,undefined);
});

test("an idle teammate approaches around a partition before speaking and yields instantly to real work",()=>{
  const paths=new CrewPaths(),{layout,slots}=floor(),slot=slots[0];
  const player={id:"customer-service",x:5.5,y:1.5};
  const options={mode:"open",requests:[{slotId:slot.id,playerId:player.id}]};
  for(let y=0;y<5;y++){
    layout.walls.push({x:3,y,edge:"east",openingType:"solid"});
    layout.collision.cells[y*16+3]=2;
  }
  const step=t=>paths.update("day",layout,[slot],[player],t,options)[0];
  let crossed=false,coaching;
  for(let t=0;t<12000;t+=500){
    const p=step(t);
    if(p.y>=5)crossed=true;
    if(!p.round)continue;
    assert.ok(crossed && p.x>=4);
    assert.equal(p.round.intent,"coach");
    assert.equal(p.round.partnerId,player.id);
    const gap=Math.hypot(player.x-p.x,player.y-p.y);
    assert.ok(gap>=1.4 && gap<=3.5);
    coaching=p;
    assert.deepEqual(step(t+500),p);
    slot.npc.applianceId="beans";
    assert.equal(step(t+501).round,undefined);
    break;
  }
  assert.ok(coaching);
});

test("during service the duty bartender stays behind the well and checks the station between orders",()=>{
  const paths=new CrewPaths(),{layout,slots}=floor(),slot=slots[0];
  slot.roleId="bartender";
  layout.objects[0].definitionId="bar-well";
  let checked=false;
  for(let t=0;t<60000;t+=500){
    const [p]=paths.update("dinner",layout,[slot],[],t,{mode:"open"});
    assert.deepEqual({x:p.x,y:p.y},layout.interactionPoints.soda[0]);
    assert.ok(paths.at("dinner",slot.id,"soda"));
    if(p.round)assert.ok(["lean","check","prep"].includes(p.round.intent));
    checked||=!!p.round;
  }
  assert.ok(checked);
});

const reg=loadContent();
function setup(t,roleId,house){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"EarlyBird",displayName:"Alex",email:"early@test.invalid",password:randomUUID()});
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,?,? FROM restaurants WHERE id=?`).run(randomUUID(),account.characterId,roleId,Date.now(),house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId});
  function tick(){
    t.mock.timers.tick(1000);
    live.heartbeat(account,shift);
    live.tick();
    return live.snapshot(shift);
  }
  return {db,live,shift,tick};
}

test("unattended line cooks physically reach prep and open real packs before the first ticket",t=>{
  const house="rr-bellwether",{db,live,shift,tick}=setup(t,"server",house);
  const tomato=()=>pantry(db,house,true).find(p=>p.ingredient==="tomato");
  const before=tomato();
  assert.equal(before.portions,0);
  let arrived=false;
  for(let i=0;i<90 && !tomato().portions;i++){
    const frame=tick();
    assert.equal(frame.parties.length,0);
    const cook=frame.dutySlots.find(s=>s.npc?.activityId==="cook-knife-prep");
    if(cook)arrived||=live.paths.at(shift,cook.id,"prep");
  }
  const after=tomato();
  assert.ok(arrived && after.portions>0);
  assert.equal(after.whole,before.whole-1);
  assert.equal(pantry(db,house).find(i=>i.ingredient==="tomato").portions,after.portions);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM ingredient_prep_runs WHERE shift_id=?").get(shift).n,0);
});

test("a player on the prep line has first refusal on cuts and stock before opening",t=>{
  const house="rr-bellwether",{db,tick}=setup(t,"cook",house);
  const stock=()=>[pantry(db,house,true),drawerView(db,house)];
  const first=stock();
  for(let i=0;i<30;i++)tick();
  assert.deepEqual(stock(),first);
});

test("a stocked flagship crew carries reserves to the line and keeps each colleague moving through opening checks",t=>{
  const house="rr-harbor-light",{db,tick}=setup(t,"server",house);
  const drawers=()=>drawerView(db,house);
  const before=drawers(),visited=new Map(),poses=new Set();
  let carried=false;
  for(let i=0;i<90;i++){
    const {layout,dutySlots}=tick();
    assert.equal(layout.crewPositions.length,28);
    for(const p of layout.crewPositions){
      if(!visited.has(p.id))visited.set(p.id,new Set());
      visited.get(p.id).add(p.x+"/"+p.y);
      if(p.round)poses.add(p.round.intent);
    }
    carried ||= dutySlots.some(s=>s.npc?.stockCarry);
  }
  assert.ok(carried && drawers().some((d,i)=>d.used>before[i].used));
  assert.ok([...visited.values()].every(stops=>stops.size>1));
  assert.ok(poses.has("prep") && poses.has("check"));
  assert.ok(drawers().every(d=>d.used<=d.capacity));
});

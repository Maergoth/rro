import test from "node:test";
import assert from "node:assert/strict";
import {mkdtempSync, readFileSync, rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {phone} from "../dist/server/phone.js";
import {games,replay,MAX_TICKS} from "../dist/server/arcade-replay.js";
import {SaltCrypt} from "../dist/server/salt-crypt.js";

const registry=loadContent();
const flight={ticks:45,tape:[0,1,17,1,34,1]};
function setup(t,file=":memory:"){
  const ctx={db:createDatabase(file,registry)};
  t.after(()=>ctx.db.close());
  function player(name,owns=true){
    const {account}=signup(ctx.db,registry,{username:"Arc"+name,email:name+"@example.invalid",password:"Sample123",displayName:name});
    if(owns)ctx.db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,1,'{}')").run(account.characterId);
    return account.characterId;
  }
  const request=(character,op,game,now,data={})=>phone(ctx.db,character,{character,action:"arcade-"+op,game,...data},now);
  const start=(id,at,game="kite")=>request(id,"start",game,at);
  const finish=(id,at,ticket,game="kite",trace=flight)=>request(id,"finish",game,at,{ticket,...trace});
  const board=(id,game="kite")=>request(id,"board",game,0);
  return {ctx,player,request,start,finish,board};
}

test("phone arcade authenticates the character, limits starts and binds a ticket to one player and game",t=>{
  const {player,request,start,finish,board}=setup(t);
  const a=player("Mae"),b=player("Tia"),c=player("Ben",false);
  assert.throws(()=>board(c),{status:403});
  assert.throws(()=>request(a,"start","kite",0,{character:b}),{status:409});
  assert.throws(()=>start(a,0,"invalid"),{status:400});
  const first=start(a,0);
  assert.ok(Number.isSafeInteger(first.seed) && first.seed>0 && first.seed<2147483647);
  assert.throws(()=>start(a,500),{status:429});
  assert.throws(()=>finish(a,4000,first.ticket,"crypt"),{status:409});
  assert.throws(()=>finish(b,4000,first.ticket),{status:409});
  assert.throws(()=>finish(a,500,first.ticket),{status:400});
  const second=start(a,5000);
  assert.notEqual(first.ticket,second.ticket);
  assert.throws(()=>finish(a,9000,first.ticket),{status:409});
  assert.throws(()=>finish(a,1900000,second.ticket),{status:409});
  assert.equal(board(a).rows.length,0);
});

test("arcade replays reject oversize, unordered, duplicate, impossible and post-loss inputs",t=>{
  const {player,start,finish,board}=setup(t);
  const a=player("Jai");
  const first=start(a,0);
  for(const trace of [{ticks:0,tape:[]},{ticks:1.1,tape:[]},{ticks:MAX_TICKS+1,tape:[]},{ticks:3,tape:[1]},
    {ticks:1,tape:[0,1,0,1]},{ticks:4,tape:"no"},{ticks:2,tape:Array(50000).fill(1)}])
    assert.throws(()=>finish(a,250000,first.ticket,"kite",trace),{status:400});
  assert.throws(()=>finish(a,250000,first.ticket,"kite",{ticks:12,tape:[2,1,2,1]}),{status:400});
  assert.throws(()=>finish(a,250000,first.ticket),{status:409});
  assert.throws(()=>finish(a,250000,""),{status:409});
  for(const [game,ticks,tape] of [
    ["kite",12,[1,"1"]],["kite",12,[0,2]],["kite",12,[3,1,1,1]],["kite",12,[12,1]],["kite",120,[]],
    ["kiln",5,[0,5]],["kiln",7,[0,4,1,4,2,4,3,4,4,4,5,4]],["pearl",1,[0,30]],["pearl",2,[0,2,1,3]],
    ["crypt",3,[0,1,1,1,2,1]],["crypt",4,[1,-1]],["crypt",1,[0,216002]],["crypt",1,[0,3.5]]])
    assert.throws(()=>replay(game,77,ticks,tape),{status:400});
  assert.equal(board(a).rows.length,0);
});

test("instant perk choices use a tape slot without advancing the physics clock",()=>{
  const tape=[0,4,1,4,2,4,3,4,4,4,5,4,6,1];
  assert.equal(replay("kiln",77,7,tape,6),0);
  assert.equal(replay("kiln",1,7,tape,6),80);
  assert.throws(()=>replay("kiln",77,7,tape,5),{status:400});
});

test("Salt Crypt floors connect every room and guard the stairs across seeds",()=>{
  const layouts=new Set();
  for(let seed=1;seed<=100;seed++){
    const run=new SaltCrypt(seed);
    layouts.add(run.rooms.join(""));
    assert.deepEqual(run.rooms,new SaltCrypt(seed).rooms);
    const reachable=new Set([run.cell]);
    for(const at of reachable)for(const [i,room] of run.rooms.entries())
      if(room&&run.adjacent(at,i))reachable.add(i);
    assert.equal(reachable.size,15);
    assert.deepEqual([...new Set(run.rooms)].sort(),[0,1,2,3,4,5,6,7,8]);
    const boss=run.rooms.indexOf(5);
    run.draft=-2;
    run.cell=boss-1;
    const east=2+576+600*180;
    run.step(east);
    for(let n=0;n<100;n++)run.step(0);
    assert.equal(run.cell,boss-1,"sealed exit");
    assert.throws(()=>run.step(1),{status:400});
    run.sealed=false;
    run.step(east);
    assert.equal(run.hero.x,64);
    assert.equal(run.draft,-1);
    assert.equal(run.enemies[0].kind,4);
  }
  assert.ok(layouts.size>50);
});

function explorer(seed,id=1){
  const run=new SaltCrypt(seed);
  run.step(id);
  return run;
}

test("Salt Crypt class choice sets real attacks and defense before the first timed tick",()=>{
  for(const cmd of [0,4,216003])assert.throws(()=>new SaltCrypt(77).step(cmd),{status:400});
  for(const [id,hp,power,reach,speed,period] of [[1,28,3,146,7,9],[2,38,5,98,6,11],[3,22,2,188,8,7]]){
    const run=explorer(77,id);
    assert.deepEqual([run.hp,run.maximum,run.power,run.reach,run.speed,run.elapsed],[hp,hp,power,reach,speed,0]);
    assert.equal(replay("crypt",77,1,[0,id],0),0);
    assert.throws(()=>replay("crypt",77,2,[0,id],0),{status:400});
    const [one,two]=run.enemies;
    Object.assign(one,{kind:0,x:345,y:180,hp:50});
    Object.assign(two,{kind:0,x:372,y:180,hp:50});
    run.step(1);
    assert.equal(run.strike,period);
    assert.equal(one.hp,50-power*2-3);
    assert.equal(two.hp,50-power-3-Number(id===2));
    assert.equal(run.guard,id===2?24:0);
    run.hit(5);
    assert.equal(run.hp,hp-(id===2?0:5));
    if(id===3)assert.ok(one.stun===23&&one.slow>0);
    else assert.equal(one.push.x,id===1?18:13);
    const idle=explorer(77,id);
    for(let i=0;i<1400&&!idle.ended&&idle.draft<0;i++)idle.step(idle.cooldown<=0?1:0);
    assert.ok(idle.ended&&idle.draft===-1,"the opening caster forces movement for every class");
  }
});

test("Salt springs and forges resolve once and leave the chosen equipment in place",()=>{
  for(const option of [1,2,3]){
    const run=explorer(19);
    const spring=run.rooms.indexOf(7),forge=run.rooms.indexOf(8);
    run.visit(spring,1);
    assert.equal(run.draft,-2);
    assert.equal(run.enemies.length,0);
    run.step(1);
    assert.equal(run.draft,-2,"approach the water before choosing");
    for(let i=0;i<60&&run.draft===-2;i++)run.step(0);
    assert.equal(run.draft,7);
    assert.throws(()=>run.step(1),{status:400});
    run.hp=6;
    assert.throws(()=>run.step(3),{status:400});
    run.hp=12;run.step(option);
    assert.equal(run.hp,[28,12,6][option-1]);
    assert.equal(run.tonics,option===2?2:1);
    if(option===3){assert.equal(run.draft,1);run.step(1);}
    run.visit(forge);
    run.step(1);
    assert.equal(run.draft,8);
    const old=run.hp;
    run.step(option);
    assert.equal(run.gear[option-1].quality,0);
    assert.equal(run.pending.slot,option-1);
    run.step(1);
    assert.ok(run.gear[option-1].quality>0);
    assert.equal(run.hp,old);
    run.visit(spring);run.visit(forge);
    assert.equal(run.draft,-2);
    assert.equal(run.event,false);
    assert.equal(run.visited,3);
  }
});

test("Salt Crypt patrols route around solid cover on either side of every layout",()=>{
  const layouts=new Set(),species=new Set();
  for(let seed=1;seed<=100;seed++){
    const run=explorer(seed);
    for(let i=0;i<2;i++){
      if(i)run.visit(run.cell+1);
      for(const e of run.enemies)species.add(e.kind);
      const key=run.layout+":"+run.blocks[0].x;
      if(layouts.has(key))continue;
      layouts.add(key);
      for(const start of [run.hero,{x:30,y:30},{x:570,y:330}]){
        for(const goal of [...run.enemies,...run.blocks,{x:30,y:330},{x:570,y:30}]){
          const p={...start},dest=run.destination(goal);
          for(let t=0;t<200&&(p.x!==dest.x||p.y!==dest.y);t++){
            run.walk(p,dest,7);
            assert.equal(run.blocked(p,p),undefined);
          }
          assert.deepEqual(p,dest,key+" destination "+JSON.stringify(dest));
        }
      }
    }
  }
  assert.equal(layouts.size,12);
  assert.deepEqual([...species].sort(),[0,1,2,5,6,7]);
});

test("Salt Crypt pillars block bolts, charge lines lock before dodging and a keg explodes once",()=>{
  const g=explorer(77),pillar=g.blocks[0],ram=g.enemies[0];
  g.enemies=[ram];
  Object.assign(ram,{kind:5,hp:30,x:pillar.x-51,y:pillar.y,delay:1});
  g.hero={x:pillar.x+51,y:pillar.y};
  g.target={...g.hero};
  g.step(0);
  assert.equal(ram.hp,30);
  assert.equal(ram.wind,13);
  const aim={...ram.aim};
  for(let t=0;t<13;t++)g.step(2+300+600*180);
  assert.deepEqual(ram.aim,aim);
  assert.equal(ram.dash,16);
  for(let t=0;t<4&&!ram.stun;t++)g.step(0);
  assert.ok(ram.stun&&ram.hp<=27&&ram.x<pillar.x-pillar.w);
  const keg=g.blocks.at(-1);
  Object.assign(ram,{x:keg.x-29,y:keg.y,hp:30,stun:0});
  g.rush(ram,{x:14,y:0});
  assert.equal(g.blocks.length,2);
  assert.equal(ram.hp,19);
  assert.equal(ram.stun,12);
  assert.equal(ram.push.x,-14);
  assert.equal(g.blocked(keg,keg),undefined);
});

test("Salt Crypt warns before entry damage and the first patrol requires movement",()=>{
  const sides=new Set();
  for(let seed=1;seed<=120;seed++){
    const idle=explorer(seed);
    assert.deepEqual(idle.enemies.map(e=>e.kind).sort(),[0,0,0,0,1,2]);
    const caster=idle.enemies.find(e=>e.kind===1);
    sides.add(caster.x);
    assert.ok(Math.hypot(caster.x-300,caster.y-180)>idle.reach);
    const warning=caster.delay;
    for(let i=0;i<warning;i++){
      idle.step(0);
      if(i<37)assert.equal(idle.hp,28);
    }
    assert.deepEqual(idle.warnings,[{x:300,y:180,radius:40,delay:16,power:3}]);
    for(let i=0;i<15;i++){
      idle.step(0);
      if(warning+i<37)assert.equal(idle.hp,28);
    }
    assert.equal(idle.warnings[0].delay,1);
    idle.step(0);
    // The fastest crab may arrive during a warning. Overlapping hits
    // still consume just one damage window.
    assert.equal(idle.hp,25);
    for(let i=0;i<500&&!idle.ended;i++)idle.step(idle.cooldown<=0?1:0);
    assert.ok(idle.ended&&idle.draft===-1&&idle.enemies.includes(caster));
    // Move around the arena with occasional casts. The same patrol can
    // be cleared on starter gear without relying on a lucky drop or tonic.
    const active=explorer(seed);
    const tape=[0,1];
    let ticks=0;
    for(;ticks<400&&!active.ended&&active.draft===-1;ticks++){
      const t=ticks*.037;
      const action=ticks%12===0?2+Math.round(300+170*Math.cos(t))+600*Math.round(180+117*Math.sin(t)):
        active.cooldown<=0&&active.enemies.some(e=>Math.hypot(e.x-active.hero.x,e.y-active.hero.y)<132)?1:0;
      if(action)tape.push(ticks+1,action);
      active.step(action);
    }
    assert.ok(!active.ended&&active.hp>0&&active.draft>=0);
    assert.equal(active.kills,6);
    assert.equal(replay("crypt",seed,ticks+1,tape),active.points);
    assert.throws(()=>replay("crypt",seed,ticks+2,[...tape,ticks+1,99]),{status:400});
  }
  assert.equal(sides.size,2);
});

test("Salt Crypt rolls distinct equipment with tradeoffs, keeps spares and forbids supply duplication",()=>{
  const bases=new Set(),qualities=new Set();
  for(let seed=1;seed<=100;seed++){
    const run=explorer(seed),other=explorer(seed);
    assert.throws(()=>run.step(216004),{status:400},"no pack swaps in combat");
    for(let slot=0;slot<3;slot++){
      run.drop(0,slot);other.drop(0,slot);
      const found=run.pending;
      assert.deepEqual(found,other.pending);
      bases.add(found.base);qualities.add(found.quality);
      assert.ok(found.stats.filter(Boolean).length>found.quality);
      if(found.base===0)assert.ok(found.stats[0]>0&&found.stats[3]<0);
      if(found.base===3)assert.ok(found.stats[1]>0&&found.stats[4]<0);
      run.step(4);
      assert.equal(run.gear[slot].quality,0);
      assert.throws(()=>run.step(216005),{status:400});
      run.step(216004);
      run.step(1);
      assert.deepEqual(run.gear[slot],found);
      assert.equal(run.pack.length,0);
    }
    run.hp=1;
    const worn=run.gear[1],stats=[run.maximum,run.period,run.reach,run.power,run.speed,...run.totals];
    run.drop(2,1);
    const newItem=run.pending;
    run.step(1);
    assert.deepEqual(run.pack,[worn]);
    run.step(216004);run.step(1);
    assert.deepEqual(run.pack,[newItem]);
    assert.deepEqual([run.maximum,run.period,run.reach,run.power,run.speed,...run.totals],stats);
    assert.equal(run.hp,1,"swapping does not regenerate health");
    run.step(216004);run.step(4);
    assert.equal(run.pack.length,1);
    run.step(216004);run.step(2);
    assert.equal(run.gold,newItem.value);
    assert.throws(()=>run.step(216004),{status:400});
    run.drop(0);run.step(3);
    assert.equal(run.tonics,2);
  }
  assert.equal(bases.size,9);
  assert.equal(qualities.size,3);
});

test("Salt Crypt validates choices, gold, gear, tonics and movement on the server",()=>{
  const run=explorer(71);
  assert.throws(()=>run.step(216003),{status:400});
  run.hp=1;
  run.step(216003);
  assert.equal(run.hp,13);
  assert.throws(()=>run.step(216003),{status:400});
  run.draft=3;
  assert.throws(()=>run.step(1),{status:400});
  assert.throws(()=>run.step(2),{status:400});
  run.gold=12;
  run.step(1);
  assert.equal(run.gold,0);
  assert.equal(new Set(run.options).size,3);
  assert.throws(()=>run.step(4),{status:400});
  run.step(1);
  assert.equal(run.skills.reduce((a,b)=>a+b),1);
  const oldPower=run.power;
  run.drop(1,0);
  const damage=run.pending.stats[0];
  run.step(1);
  assert.equal(run.power,oldPower+damage);
  assert.equal(run.pending,undefined);
  assert.throws(()=>run.step(216003),{status:400});
  run.step(2+576+600*180);
  assert.equal(run.visited,1,"walking takes time");
  for(let i=0;i<100&&run.draft===-2;i++)run.step(0);
  assert.equal(run.visited,2);
  run.score(100);
  assert.equal(run.points,112);
  const fork=explorer(17);
  // After the first step, the last crab is in splash range of only the second.
  fork.enemies=[280,330,352].map(x=>({...fork.enemies[0],x,y:180,hp:8,kind:0,slow:0,delay:0}));
  fork.skills=[1,1,1,0,0,0,1,0];
  fork.step(0);
  assert.equal(fork.enemies.filter(e=>e.slow>0).length,2);
  assert.equal(fork.enemies[2].hp,7);
  assert.equal(fork.strike,8);
});

test("scores are server-derived, idempotent, independent per game and persistent after reopening SQLite",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-arcade-"));
  const path=join(dir,"arcade.db");
  const {player,ctx,start,finish,board}=setup(t,path);
  t.after(()=>rmSync(dir,{recursive:true,force:true}));
  const a=player("Mari"),b=player("Rae");
  let at=0;
  for(const [game,trace,points] of [
    ["kite",flight,60],
    ["kiln",{ticks:7,tape:[0,4,1,4,2,4,3,4,4,4,5,4,6,1]},80],
    ["pearl",{ticks:20,tape:[0,5]},123],
    ["crypt",{ticks:101,tape:[0,1,54,1]},230]]){
    const {ticket}=start(a,at,game);
    ctx.db.prepare("UPDATE arcade_runs SET seed=? WHERE player=?").run(game==="kiln"?1:77,a);
    const result=finish(a,at+6000,ticket,game,{...trace,points:999999,name:"Spoof",seed:555});
    assert.equal(result.result,points);
    assert.equal(result.best,points);
    assert.deepEqual(finish(a,at+6100,ticket,game,{ticks:1,tape:[]}),result);
    const other=board(b,game);
    assert.equal(other.best,0);
    assert.deepEqual({...other.rows[0]},{name:"Mari",points,mine:0});
    at+=10000;
  }
  const retry=start(a,at);
  const lower=finish(a,at+2500,retry.ticket,"kite",{ticks:1,tape:[]});
  assert.equal(lower.result,0);
  assert.equal(lower.best,60);
  const tie=start(b,at);
  finish(b,at+2500,tie.ticket);
  assert.deepEqual(board(b).rows.map(r=>r.name),["Mari","Rae"]);
  ctx.db.close();
  ctx.db=createDatabase(path,registry);
  assert.deepEqual(games.map(game=>board(a,game).best),[60,80,123,230]);
  assert.equal(board(b).rows[1].mine,1);
  assert.equal(ctx.db.prepare("SELECT COUNT(*) n FROM arcade_runs").get().n,2);
  assert.equal(ctx.db.prepare("SELECT COUNT(*) n FROM arcade_bests").get().n,5);
});

test("serverwide top seven omit retired and banned characters while retaining personal best",t=>{
  const {player,ctx,board}=setup(t);
  const ids=Array.from({length:9},(_,i)=>player("Pilot"+i));
  const put=ctx.db.prepare("INSERT INTO arcade_bests VALUES(?,'kite',?,?)");
  ids.forEach((id,i)=>put.run(id,100+i,i));
  const read=()=>board(ids[0]);
  assert.equal(read().best,100);
  assert.equal(read().rows.length,7);
  assert.equal(read().rows[0].name,"Pilot8");
  ctx.db.prepare("UPDATE characters SET retired_period=123 WHERE id=?").run(ids[8]);
  ctx.db.prepare("INSERT INTO account_bans SELECT account_id,'test',100 FROM characters WHERE id=?").run(ids[7]);
  assert.deepEqual(read().rows.map(r=>r.points),[106,105,104,103,102,101,100]);
  assert.equal(read().rows[6].mine,1);
});

if(process.env.RRO_ARCADE_TRACES)test("headless Godot runs match server scoring",()=>{
  const traces=JSON.parse(readFileSync(process.env.RRO_ARCADE_TRACES,"utf8"));
  assert.equal(traces.length,48);
  for(const [mode,seed,ticks,tape,points,level] of traces){
    assert.ok((level>1 || games[mode]==="pearl") && ticks<=MAX_TICKS);
    assert.equal(replay(games[mode],seed,ticks,tape),points,`${games[mode]} seed ${seed}`);
  }
});

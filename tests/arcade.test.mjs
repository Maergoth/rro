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
    ["crypt",2,[0,1,1,1]],["crypt",4,[1,-1]],["crypt",1,[0,216002]],["crypt",1,[0,3.5]]])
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
    assert.equal(reachable.size,13);
    assert.deepEqual([...new Set(run.rooms)].sort(),[0,1,2,3,4,5,6]);
    const boss=run.rooms.indexOf(5);
    run.draft=0;
    run.cell=boss-1;
    assert.throws(()=>run.step(boss+1),{status:400});
    assert.throws(()=>run.step(21),{status:400});
    assert.throws(()=>run.step(0),{status:400});
    run.sealed=false;
    run.step(boss+1);
    assert.equal(run.draft,-1);
    assert.equal(run.enemies[0].kind,4);
  }
  assert.ok(layouts.size>50);
});

test("Salt Crypt validates choices, gold, gear, tonics and movement on the server",()=>{
  const run=new SaltCrypt(71);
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
  run.draft=2;run.slot=0;run.rank=3;
  run.step(1);
  assert.equal(run.power,oldPower+3);
  assert.equal(run.slot,-1);
  assert.throws(()=>run.step(run.cell+1),{status:400});
  assert.throws(()=>run.step(216003),{status:400});
  run.step(run.cell+2);
  assert.equal(run.visited,2);
  run.score(100);
  assert.equal(run.points,112);
  const fork=new SaltCrypt(17);
  fork.enemies=[280,330,350].map(x=>({x,y:180,hp:8,kind:0,slow:0,delay:0}));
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
    ["crypt",{ticks:100,tape:[53,1]},160]]){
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
  assert.deepEqual(games.map(game=>board(a,game).best),[60,80,123,160]);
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

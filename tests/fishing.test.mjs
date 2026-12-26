import test from "node:test";
import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {once} from "node:events";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {signup} from "../dist/server/auth.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {commute} from "../dist/server/commute.js";
import {streetPresence} from "../dist/server/street-presence.js";
import {fishing,nearbyChests} from "../dist/server/fishing.js";
import {fightPlan,fightStep,newFight,replayFight,tickMs,warningFrames} from "../dist/server/fishing-fight.js";
import {businessLots,dealerLots,fishingSites,parcelLots,location,naturalWater,nearShore,openWater} from "../dist/server/district-lots.js";
import {wallet} from "../dist/server/wallet.js";
import {styleRatings} from "../dist/server/style-shop.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";

const registry=loadContent(),regionId="us-mid-atlantic";
function play(cast,strategy=(s,held)=>held?s.tension<105:s.tension<55){
  const s=newFight(cast),changes=[];
  let held=true;
  while(true){
    if(strategy(s,held)!==held){held=!held;changes.push(s.frames);}
    const outcome=fightStep(cast,s,held);
    if(outcome)return {token:cast.token,hookMs:cast.bite+180,frames:s.frames,changes};
  }
}

test("continuous pull, slack, equipment limits and replay boundaries",()=>{
  const plan=fightPlan(6,1000,90,0,5,n=>n-1);
  const replay=(p,input)=>replayFight(p,input,input.hookMs+input.frames*tickMs);
  const held=()=>true;
  assert.equal(replay(plan,play(plan,held)),"line");
  const weakRod=fightPlan(6,1000,0,2,5,n=>n-1);
  assert.equal(replay(weakRod,play(weakRod,held)),"rod");
  assert.equal(replay(plan,play(plan,()=>false)),"slack");
  assert.equal(replay(plan,{hookMs:plan.bite-1,frames:0,changes:[]}),"early");
  const won=play(plan);
  assert.equal(replay(plan,won),"landed");
  assert.ok(won.changes.length>=6);
  assert.throws(()=>replay(plan,{...won,frames:won.frames-1}),/still fighting/);
  assert.throws(()=>replay(plan,{...won,frames:won.frames+1}),/continued/);
  assert.throws(()=>replay(plan,{...won,changes:[-1]}),/Invalid/);
  assert.throws(()=>replayFight(plan,won,won.hookMs+won.frames*tickMs-1),/time window/);
  for(let i=1;i<=6;i++){
    const light=fightPlan(i,0,0,0,1,()=>0);
    const heavy=fightPlan(i,1000,0,0,1,n=>n-1);
    assert.ok(play(heavy).frames>play(light).frames);
    for(const p of [light,heavy])assert.equal(replay(p,play(p)),"landed");
  }
});

test("red tension or slack gives a full warning, and the last safe input can still land the fish",()=>{
  // The same cast and edge times are played through the real Godot overlay.
  const plan={bite:2400,window:700,rod:106,line:112,stamina:250,distance:138,
    pulls:[[32,12],[53,84],[84,19],[105,91],[640,12]]};
  const replay=(frames,changes)=>replayFight(plan,{frames,changes,hookMs:2400},2400+frames*tickMs);
  assert.equal(warningFrames*tickMs,1250);
  for(const held of [true,false]){
    const s=newFight(plan);
    const enter=held?42:5;
    while(s.frames<enter)assert.equal(fightStep(plan,s,held),"");
    assert.equal(s.tension,held?s.limit:warningFrames);
    for(let i=1;i<warningFrames;i++){
      assert.equal(fightStep(plan,s,held),"");
      assert.equal(s.tension,held?s.limit+i:warningFrames-i);
    }
    const save={...s};
    assert.equal(fightStep(plan,s,held),held?"rod":"slack");
    assert.equal(fightStep(plan,save,!held),"");
    assert.ok(held?save.tension<save.limit+warningFrames-1:save.tension>1);
  }
  assert.equal(replay(67,[]),"rod");
  assert.equal(replay(30,[0]),"slack");
  assert.equal(replay(137,[66,75,85,108]),"landed");
  assert.equal(replay(169,[0,29,45,56,85,108]),"landed");
  assert.equal(replay(131,[34,56,85,108]),"landed");
});

test("following the single cue with a 600 ms delay works across sizes, gear and difficulty",()=>{
  const light=newFight(fightPlan(1,0,0,0,1,()=>0));
  assert.ok(newFight(fightPlan(1,0,45,0,1,()=>0)).limit>light.limit);
  assert.ok(newFight(fightPlan(1,0,0,1,1,()=>0)).limit>light.limit);
  for(let rank=1;rank<=6;rank++)for(const size of [0,500,1000])
    for(const rod of [0,45,90])for(const line of [0,1,2])for(const roll of [()=>0,n=>n-1]){
      const plan=fightPlan(rank,size,rod,line,1,roll);
      let waiting=0;
      const inputs=play(plan,(s,held)=>{
        const running=s.stamina>0&&plan.pulls[s.pull][1]>=60;
        const want=s.tension<s.limit&&(!running||s.tension<46);
        if(want===held)waiting=0;
        else if(++waiting>12){waiting=0;return want;}
        return held;
      });
      assert.equal(replayFight(plan,inputs,inputs.hookMs+inputs.frames*tickMs),"landed");
    }
});

function world(t){
  const db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  let now=Date.now();
  function player(name){
    const {account,sessionToken}=signup(db,registry,{username:"quay"+name,email:name+"@example.invalid",displayName:name,password:"Quay123test!"});
    const id=account.characterId;
    train(db,registry,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,registry,id,{bike:true});
    db.prepare("UPDATE characters SET home_region_id=?,cash_cents=80000 WHERE id=?").run(regionId,id);
    const start=commute(db,id,{action:"start",regionId},now);
    const [shop,pier]=start.places.filter(p=>p.kind==="fishing");
    const atShop={x:shop.x,z:shop.z-3.5},rail={x:pier.x+2,z:pier.z+10};
    let at=atShop,version=0;
    const go=(point,mode="foot")=>{
      at=point;
      streetPresence(db,id,{regionId,mode,outside:true,...at},now,name);
    };
    function act(action,fields={},roll=n=>n-1){
      const result=fishing(db,id,name,{action,regionId,version,...fields},now,roll);
      version=result.version;
      return result;
    }
    const buy=item=>act("buy",{item,cents:act("view").catalog.find(i=>i.id===item).cents});
    function cast(){
      go(rail);
      const {cast}=act("cast");
      const inputs=play(cast);
      now+=inputs.hookMs+inputs.frames*tickMs+50;
      go(rail);
      return inputs;
    }
    return {id,sessionToken,go,act,buy,cast,atShop,rail,shop,pier};
  }
  const one=player("Rory");
  return {db,one,second:()=>player("Annie"),now:()=>now,add:t=>now+=t};
}

test("Inventory includes only the requesting player's possessions on demand, without exposing an active cast",async t=>{
  const {db,one:p,second}=world(t);
  const other=second();
  p.go(p.atShop);
  p.buy("willow");
  p.act("finish",p.cast());
  p.act("cast");
  const before=db.prepare("SELECT * FROM fishing_gear").all();
  const server=createHttpServer(db,registry,new LiveService(db,registry,1,1));
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>server.close());
  const read=async(player,query="?fishing=1")=>{
    const response=await fetch("http://127.0.0.1:"+server.address().port+"/v1/character/inventory"+query,
      {headers:{authorization:"Bearer "+player.sessionToken}});
    assert.equal(response.status,200);
    return (await response.json()).fishing;
  };
  assert.equal(await read(p,""),undefined);
  assert.deepEqual((await read(other,"?fishing=1&characterId="+p.id)).owned,[]);
  const contents=await read(p);
  assert.deepEqual(Object.keys(contents).sort(),["bait","basket","catalog","charms","equipped","owned"]);
  assert.deepEqual(contents.owned,["willow"]);
  assert.equal(contents.equipped.rod,"willow");
  assert.equal(Object.values(contents.basket).length,1);
  assert.deepEqual(db.prepare("SELECT * FROM fishing_gear").all(),before);
});

test("water mask agrees with the client and protected quays never overlap businesses or dealerships",t=>{
  execFileSync(process.execPath,["tools/three/waterfront.mjs","--check"]);
  const {db}=world(t);
  for(const {id,capacity} of db.prepare("SELECT id,capacity FROM regions").all()){
    const reserved=new Set([...businessLots(id,capacity),...dealerLots(db,id,capacity)]);
    const piers=fishingSites(db,id,capacity);
    assert.equal(piers.length,3);
    assert.deepEqual(fishingSites(db,id,capacity),piers);
    for(const first of piers){
      for(const cell of parcelLots(first,"block")){
        assert.ok(!reserved.has(cell));
        reserved.add(cell);
      }
    }
    assert.ok(piers.some(n=>naturalWater(id,location(n).x,location(n).z)));
  }
});

test("tackle requires a fresh walk to the store, guarded wallet quotes and a real shoreline",t=>{
  const {one:p,add,db,now}=world(t);
  assert.throws(()=>p.act("view"),/outside/);
  p.go(p.rail);
  assert.throws(()=>p.act("cast"),/rod/);
  assert.throws(()=>p.buy("willow"),/Visit/);
  p.go(p.atShop,"bike");
  assert.throws(()=>p.act("view"),/foot/);
  p.go(p.atShop);
  const open=p.act("view"),quote=open.catalog[0].cents;
  assert.throws(()=>p.act("buy",{item:"willow",cents:0}),/price/);
  assert.throws(()=>p.act("equip",{item:"crown"}),/own/);
  const bought=p.buy("willow");
  assert.equal(open.cashCents-bought.cashCents,quote);
  assert.throws(()=>p.act("buy",{item:"willow",cents:quote,version:open.version}),/changed/);
  assert.throws(()=>p.buy("willow"),/already/);
  assert.throws(()=>p.act("cast"),/railing/);
  p.go({x:p.pier.x+10,z:p.pier.z+10});
  assert.throws(()=>p.act("cast"),/railing/);
  p.go(p.rail);
  assert.throws(()=>fishing(db,p.id,"wrong",{action:"view",regionId},now()),/foot/);
  assert.throws(()=>p.act("view",{regionId:"gb-london"}),/foot/);
  add(5200);
  assert.throws(()=>p.act("cast"),/foot/);
});

test("a cast requires one metre from a real rail or exposed bank, including at settlement",t=>{
  const {one:p,add}=world(t);
  p.go(p.atShop);
  p.buy("willow");
  const near=(x,z)=>({x:p.pier.x+10+x,z:p.pier.z+10+z});
  for(const side of [-1,1]){
    for(const point of [near(side*8.02,0),near(0,side*14.11),near(side*7.7,13.75)]){
      p.go(point);
      assert.ok(p.act("view").water);
    }
    for(const point of [near(side*8.04,0),near(0,side*14.13),near(side*7.9,13.85),near(0,0)]){
      p.go(point);
      assert.equal(p.act("view").water,false);
      assert.throws(()=>p.act("cast"),/railing/);
    }
  }
  // Mid-Atlantic coastal survey. The middle of this road has water
  // below its deck. Only walkers on the outer edge can reach it.
  for(const [x,z,water] of [[220,241.45,false],[220,245.2,false],[220,245.67,true],
    [1560.75,1886.9,true],[1404.93,2120.07,false],
    [934.55,60,false],[932.75,60,false],[933.85,60,true]]){
    p.go({x,z});
    assert.equal(nearShore(regionId,x,z),water);
    assert.equal(p.act("view").water,water);
  }
  assert.equal(openWater(regionId,932.75,60),true);
  const input=play(p.act("cast").cast);
  add(input.hookMs+input.frames*tickMs);
  p.go({x:934.55,z:60});
  assert.throws(()=>p.act("finish",input),/water/);
  p.go({x:933.85,z:60});
  assert.ok(p.act("finish",input).result.grams);
  // A road added to connect the Southeast Clinic creates a dry approach.
  // The new driveway by Tide & Timber covers an old stretch of shoreline.
  for(const [x,z,water] of [[2194.15,1484.48,true],[1477.01,1242.19,false]]){
    p.go({x,z});
    assert.equal(nearShore(regionId,x,z),!water);
    assert.equal(p.act("view").water,water);
  }
});

test("server replays reel changes once, retains records after sale and reveals the hidden skill only on increase",t=>{
  const {one:p,db,add}=world(t);
  p.go(p.atShop);
  p.buy("carbon");p.buy("leader");p.buy("lure");
  const first=p.cast();
  assert.throws(()=>p.act("finish",{...first,changes:[1,1]}),/Invalid/);
  const landed=p.act("finish",first);
  assert.equal(landed.result.name,"Lake sturgeon");
  assert.equal(landed.result.grams,38000);
  assert.equal(landed.result.rarity,"legendary");
  assert.equal(landed.result.size,1000);
  assert.equal(landed.bait.lure,9);
  assert.equal(landed.level,undefined);
  assert.equal(landed.experience,undefined);
  assert.equal(landed.result.level,undefined);
  assert.throws(()=>p.act("finish",first),/line/);
  const next=p.act("finish",p.cast());
  assert.equal(next.result.level,2);
  assert.equal(next.result.record,false);
  const {cast}=p.act("cast");
  const missInput=play(cast,()=>false);
  add(missInput.hookMs+missInput.frames*tickMs);
  p.go(p.rail);
  const miss=p.act("finish",missInput);
  assert.equal(miss.result.reason,"slack");
  assert.ok(miss.result.escaped);
  assert.equal(miss.basket["Lake sturgeon"].count,2);
  const cents=2*landed.result.value;
  assert.throws(()=>p.act("sell",{cents}),/Take your fish/);
  p.go(p.atShop);
  assert.throws(()=>p.act("sell",{cents:100000}),/offer/);
  const sold=p.act("sell",{cents});
  assert.equal(sold.basket["Lake sturgeon"].largest,38000);
  assert.equal(sold.cashCents,miss.cashCents+cents);
  assert.throws(()=>p.act("sell",{cents}),/offer/);
  assert.equal(wallet(db,p.id).cashCents,sold.cashCents);
});

test("early, expired, abandoned and moved casts cannot grant catches or replenish bait",t=>{
  const {one:p,add}=world(t);
  p.go(p.atShop);
  p.buy("surf");p.buy("worms");
  p.go(p.rail);
  const {cast}=p.act("cast");
  assert.throws(()=>p.act("finish",play(cast)),/time window/);
  assert.throws(()=>p.act("cast"),/current cast/);
  assert.equal(p.act("cancel",{token:cast.token}).bait.worms,9);
  const left=p.cast();
  p.go({...p.rail,z:p.rail.z+5});
  assert.throws(()=>p.act("finish",left),/line/);
  add(60000);
  p.go(p.rail);
  assert.throws(()=>p.act("finish",left),/line/);
  assert.equal(p.act("view").bait.worms,8);
  assert.deepEqual(p.act("view").basket,{});
});

test("a rare map spawns a public, single-claim chest on another quay with a cash cap and wearable work loot",t=>{
  const {one:p,second,db,now}=world(t);
  const friend=second();
  p.go(p.atShop);
  p.buy("carbon");
  const won=p.act("finish",p.cast(),()=>0);
  assert.ok(won.result.map);
  assert.deepEqual(Object.keys(won.map).sort(),["expires","pier"]);
  const gps=id=>commute(db,id,{action:"places",regionId},now()).treasureMap;
  assert.deepEqual(gps(p.id),won.map);
  assert.equal(gps(friend.id),undefined);
  assert.notEqual(won.map.pier,p.pier.pier);
  assert.deepEqual(nearbyChests(db,p.id,now()),[]);
  const chest=db.prepare("SELECT id,x,z FROM buried_chests").get();
  const dig={chest:chest.id};
  assert.throws(()=>p.act("dig",dig),/closer/);
  friend.go(chest);
  p.go(chest);
  assert.deepEqual(nearbyChests(db,friend.id,now()).map(c=>c.id),[chest.id]);
  const before=friend.act("view");
  assert.equal(before.map,undefined);
  assert.equal(before.charms.filter(c=>c.grade==="legendary").length,3);
  const found=friend.act("dig",dig,n=>n===99001?99000:2);
  assert.equal(found.result.chest,chest.id);
  assert.equal(gps(p.id),undefined);
  assert.equal(found.cashCents,before.cashCents+100000);
  assert.equal(found.result.grade,"legendary");
  assert.throws(()=>p.act("dig",dig),/closer/);
  assert.throws(()=>friend.act("dig",dig),/closer/);
  assert.equal(p.act("view").map,undefined);
  assert.deepEqual(nearbyChests(db,p.id,now()),[]);
  const worn=friend.act("equip",{item:"crown"});
  assert.equal(worn.equipped.trinket,"crown");
  assert.equal(styleRatings(db,friend.id).charisma,25);
  friend.act("equip",{item:"crown"});
  assert.equal(styleRatings(db,friend.id).charisma,undefined);
});

test("a chart survives a new trip and expires together with its public chest",t=>{
  const {db,one:p,add,now}=world(t);
  p.go(p.atShop);
  p.buy("willow");
  const chart=p.act("finish",p.cast(),()=>0).map;
  assert.equal(chart.expires,now()+48*3600000);
  assert.deepEqual(commute(db,p.id,{action:"start",regionId},now()).treasureMap,chart);
  const chest=db.prepare("SELECT id,x,z FROM buried_chests").get();
  add(chart.expires-now()-1);
  p.go(chest);
  assert.equal(nearbyChests(db,p.id,now()).length,1);
  add(1);
  assert.equal(commute(db,p.id,{action:"places",regionId},now()).treasureMap,undefined);
  assert.deepEqual(nearbyChests(db,p.id,now()),[]);
  assert.throws(()=>p.act("dig",{chest:chest.id}),/closer/);
  assert.ok(p.act("finish",p.cast(),()=>0).map);
  assert.equal(db.prepare("SELECT count(*) count FROM buried_chests").get().count,1);
});

test("optional bait runs out after ten casts, including reeling in, and casting still works",t=>{
  const {one:p}=world(t);
  p.go(p.atShop);
  p.buy("willow");
  p.buy("lure");
  for(let i=9;i>=0;i--){
    const state=p.act("cancel",p.cast());
    assert.equal(state.bait.lure,i);
    assert.equal(state.equipped.bait,i?"lure":undefined);
  }
  assert.throws(()=>p.act("equip",{item:"lure"}),/own/);
  assert.equal(p.act("finish",p.cast()).result.name,"Chinook salmon");
});

test("two HTTP clients reaching the same mound together receive just one treasure payment",async t=>{
  const {db,one:p,second}=world(t);
  const players=[p,second()];
  p.go(p.atShop);
  p.buy("willow");
  p.act("finish",p.cast(),()=>0);
  const chest=db.prepare("SELECT id,x,z FROM buried_chests").get();
  const server=createHttpServer(db,registry,new LiveService(db,registry,1,1));
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>server.close());
  const url="http://127.0.0.1:"+server.address().port+"/v1/";
  async function post(player,route,body){
    const response=await fetch(url+route,{method:"POST",body:JSON.stringify({regionId,...body}),
      headers:{authorization:"Bearer "+player.sessionToken,"content-type":"application/json"}});
    return {status:response.status,data:await response.json()};
  }
  const report=player=>post(player,"commute",{action:"presence",outside:true,mode:"foot",x:chest.x,z:chest.z,quay:true});
  const before=await Promise.all(players.map(async player=>{
    const nearby=await report(player);
    assert.deepEqual(nearby.data.chests.map(c=>c.id),[chest.id]);
    const {status,data}=await post(player,"fishing",{action:"view"});
    assert.equal(status,200);
    return data;
  }));
  const claims=await Promise.all(players.map((player,i)=>post(player,"fishing",
    {action:"dig",chest:chest.id,version:before[i].version})));
  assert.deepEqual(claims.map(c=>c.status).sort(),[200,409]);
  for(const [i,claim] of claims.entries()){
    const paid=claim.status===200?claim.data.result.cash:0;
    assert.equal(wallet(db,players[i].id).cashCents,before[i].cashCents+paid);
    assert.deepEqual((await report(players[i])).data.chests,[]);
  }
});

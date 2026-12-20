import assert from "node:assert/strict";
import test from "node:test";
import {DatabaseSync} from "node:sqlite";
import {parlorFixture,restaurantGame} from "../tools/three/parlor-fixture.mjs";
import {Parlor} from "../dist/server/parlor.js";
import {holdStakes,recoverStakes,settleStakes} from "../dist/server/parlor-stakes.js";
import {LiveService} from "../dist/server/live-service.js";
import {authenticateSession} from "../dist/server/auth.js";
import {furnishings,games} from "../dist/server/home-layout.js";
import {changeHousing} from "../dist/server/housing.js";

function fixture(t){
  const {db,host,guest,visit,saved,addGuest}=parlorFixture();
  t.after(()=>db.close());
  const now=Date.now(), game=new Parlor(db);
  const [pool,darts,pin]=saved.home.layout.objects;
  function player(who){
    const {visitId}=visit(who,"enter");
    function near(x=4,y=4,floor=0){
      visit(who,"sync",{x,y,yaw:0,floor,visitId,version:saved.version});
    }
    function send(action,body={},delay=0,piece=pool,session=who.sessionId){
      return game.update(who.id,session,{visitId,action,sku:piece.definitionId,objectId:piece.id,...body},now+delay);
    }
    return {near,send,visitId};
  }
  return {owner:player(host),visitor:player(guest),host,guest,visit,saved,pool,darts,pin,third:()=>player(addGuest("Alex")),db};
}

function online(t,kind="pool"){
  const f=fixture(t),piece=f[kind];
  let tick=0;
  function open(user){
    if(kind==="pool")user.near();
    else user.near(piece.x+1,3);
    // Hold room presence while advancing the cabinet clock in isolation.
    f.db.prepare("UPDATE home_visitors SET expires_at=expires_at+160000 WHERE visit_id=?").run(user.visitId);
    const {lease,epoch}=user.send("open",{},tick,piece);
    assert.ok(lease);
    let live={lease,epoch};
    return (action="sync",args={},delta=150)=>{
      tick+=delta;
      const response=user.send(action,{...live,...args},tick,piece);
      if(!response.ended)live={lease,epoch:response.epoch,serial:response.match?.serial};
      return response;
    };
  }
  const a=open(f.owner),b=open(f.visitor);
  const accept=()=>a("accept",{request:b("ask").request});
  return {...f,open,a,b,accept};
}

const balances=({db,host,guest})=>[host,guest].map(p=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(p.id).cash_cents);
const consent=(f,rules,stakeCents=500)=>{
  const terms={rules,stakeCents},offer=f.b("ask",terms);
  assert.deepEqual(offer.terms,terms);
  const accepted=f.a("accept",{request:offer.request,...terms});
  f.b();
  return accepted;
};
test("opening a world with interrupted wagers returns each hold once",t=>{
  const db=new DatabaseSync(":memory:");
  t.after(()=>db.close());
  db.exec(`CREATE TABLE account_wallets(account_id TEXT PRIMARY KEY,cash_cents INTEGER);
    CREATE TABLE shift_work(character_id TEXT,wage_cents INTEGER);
    CREATE TABLE parlor_stakes(account_id TEXT PRIMARY KEY,game_id TEXT,seat INTEGER,cents INTEGER);
    INSERT INTO account_wallets VALUES('host',123),('guest',234);
    INSERT INTO parlor_stakes VALUES('host','interrupted',0,2500),('guest','interrupted',1,2500);`);
  recoverStakes(db);
  recoverStakes(db);
  settleStakes(db,"interrupted",0);
  assert.deepEqual(db.prepare("SELECT cash_cents FROM account_wallets ORDER BY rowid").all().map(r=>r.cash_cents),[2623,2734]);
});
test("terms are explicit, funded together and require different available accounts",t=>{
  const f=online(t),{a,b,db,host,guest}=f,base=balances(f);
  for(const stakeCents of [1,0.5,-500,9999999999,"500"])assert.throws(()=>b("ask",{rules:"eight",stakeCents}),/wager/);
  assert.throws(()=>b("ask",{rules:"301",stakeCents:500}),/wager/);
  const offer=b("ask",{rules:"eight",stakeCents:500});
  assert.equal(a("accept",{request:offer.request}).match,undefined);
  assert.equal(a("accept",{request:offer.request,rules:"nine",stakeCents:500}).match,undefined);
  assert.equal(a("accept",{request:offer.request,rules:"eight",stakeCents:2500}).match,undefined);
  a("decline",{request:offer.request});
  assert.deepEqual(balances(f),base);
  assert.throws(()=>holdStakes(db,"alt",host.id,host.id,500),/separate accounts/);
  db.prepare("UPDATE characters SET cash_cents=500000 WHERE id=?").run(guest.id);
  assert.throws(()=>holdStakes(db,"grant",host.id,guest.id,500),/earned cash/);
  db.prepare("UPDATE characters SET cash_cents=499 WHERE id=?").run(guest.id);
  assert.throws(()=>holdStakes(db,"broke",host.id,guest.id,500),/enough cash/);
  assert.deepEqual(balances(f),[base[0],499]);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM parlor_stakes").get().n,0);
});

test("eight-ball replays a stroke once to a late observer and neither player can void the wager by changing rooms",t=>{
  const f=online(t),{a,b,open,third,db,host,guest,visit}=f,base=balances(f);
  const start=consent(f,"eight");
  assert.equal(start.frame.length,81);
  assert.equal(start.frame[16+8*4+1],2880);
  assert.deepEqual(balances(f),base.map(n=>n-500));
  assert.throws(()=>holdStakes(db,"dupe",host.id,guest.id,500),/active wagers/);
  const shot=[0,1000,3008,2880],roll=a("sync",{shot});
  const observer=open(third()),view=observer();
  assert.equal(view.match.seat,-1);
  assert.deepEqual(view.replay.shot,shot);
  assert.deepEqual(view.replay.before,start.frame);
  assert.ok(view.replay.elapsed>0);
  assert.equal(observer("sync",{seq:view.seq,shot}).replay,undefined);
  assert.equal(a("sync",{shot}).seq,roll.seq);
  assert.equal(b("sync",{frame:poolFrame(1,1,3,8)}).match.finished,false);
  assert.throws(()=>visit(host,"grant",{access:"none",friendId:guest.id}),/wager/);
  assert.throws(()=>visit(guest,"decline"),/wager/);
  assert.throws(()=>visit(guest,"enter"),/wager/);
  assert.ok(b("sync",{objectId:"missing"}).ended);
  assert.equal(a().match,undefined);
  assert.deepEqual(balances(f),[base[0]+500,base[1]-500]);
});

test("a third-party homeowner can still revoke access and refund both players once",t=>{
  const f=online(t),{a,b,open,third,db,host,guest,visit}=f;
  a("leave");
  const challenger=third(),a2=open(f.visitor),b2=open(challenger);
  const before=balances(f);
  consent({a:a2,b:b2},"nine");
  a2("sync",{shot:[0,650,3008,2880]});
  assert.equal(balances(f)[1],before[1]-500);
  visit(host,"grant",{access:"none",friendId:guest.id});
  assert.ok(a2().ended);
  b2();
  b("leave");
  assert.deepEqual(balances(f),before);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM parlor_stakes").get().n,0);
});

test("a spectator arriving after a solo stroke can catch up from a bounded elapsed time",t=>{
  const {a,b}=online(t);
  const stroke={shot:[0,1000,3008,2880],before:Array(56).fill(0)};
  assert.throws(()=>a("sync",{...stroke,replayMs:12501}),/replay time/);
  a("sync",{...stroke,replayMs:1150});
  const state=b();
  assert.equal(state.replay.elapsed,1300);
  assert.deepEqual(state.replay.shot,stroke.shot);
  assert.equal(b("sync",{seq:state.seq}).replay,undefined);
});

test("nine-ball pays once for an authoritative three-foul loss, ignores forged scores and stale strokes",t=>{
  const f=online(t),{a,b}=f,base=balances(f);
  const start=consent(f,"nine",2500);
  assert.equal(a("sync",{frame:poolFrame(0,1,3,8)}).match.finished,false);
  assert.throws(()=>a("sync",{shot:[0,1000,0,0]}),/stroke/);
  for(let i=0;i<5;i++){
    const [actor,next]=i%2?[b,a]:[a,b],shot=[0,45,3008,2880];
    actor("sync",{shot});
    const end=next("sync",{},960);
    assert.equal(end.match.serial,i+1);
    assert.equal(end.frame[3],i+1);
    assert.equal(end.match.finished,i===4);
    assert.equal(actor("sync",{shot,serial:i,epoch:start.epoch}).match.serial,i+1);
  }
  assert.deepEqual(balances(f),[base[0]-2500,base[1]+2500]);
  assert.equal(b("rematch").match.again,undefined);
  a("solo");b("leave");
  assert.deepEqual(balances(f),[base[0]-2500,base[1]+2500]);
});

test("darts checks release coordinates and double-out, including an interrupted match and replayed receipt",t=>{
  const f=online(t,"darts"),{a,b,db}=f,base=balances(f);
  consent(f,"301");
  const triple=[3620,2055,580],single=[3620,1800,580],bull=[3620,3600,580],eleven=[1820,3600,580];
  function visit(player,...throws){
    const darts=[];
    let result;
    for(const hit of throws){
      darts.push(...hit);
      result=player("sync",{darts,pass:darts.length===9},260);
    }
    return result;
  }
  assert.equal(a("sync",{darts:[1,0,-1],frame:[1,5,1,0,0]}).match.finished,false);
  assert.equal(visit(a,triple,triple,triple).match.turn,1);
  assert.equal(b().frame[4],121);
  assert.equal(visit(b,single,single,single).match.turn,0);
  a();
  const end=visit(a,triple,eleven,bull);
  assert.ok(end.match.finished);
  assert.equal(end.match.turn,0);
  assert.deepEqual(balances(f),[base[0]+500,base[1]-500]);
  a("solo");b();
  const next=b("ask",{rules:"301",stakeCents:500});
  a("accept",{request:next.request,...next.terms});b();
  visit(a,triple);
  a("leave");
  assert.match(b().notice,/won the pot/);
  settleStakes(db,next.request,0);
  assert.deepEqual(balances(f),base);
});

test("unstarted disconnect and abandoned games refund once, a started timeout pays the remaining player",t=>{
  const f=online(t,"darts"),{a,b,open,visitor}=f,base=balances(f);
  consent(f,"301");
  b("leave");
  assert.deepEqual(balances(f),base);
  a();
  const back=open(visitor);
  consent({...f,b:back},"301");
  a("sync",{darts:[3620,2055,580]},300);
  a("sync",{},4000);
  a("sync",{},2000);
  assert.deepEqual(balances(f),[base[0]+500,base[1]-500]);
  back("leave");
  assert.deepEqual(balances(f),[base[0]+500,base[1]-500]);
});

test("pinball replays compressed key inputs, caps elapsed time and refunds equal one-ball scores",t=>{
  const f=online(t,"pin"),{a,b}=f,base=balances(f);
  const accepted=consent(f,"pin");
  assert.equal(accepted.frame[4],3);
  assert.equal(a("sync",{inputs:[1400<<3],frame:[1,3,99999999]}).match.scores[0],0);
  for(const [actor,other] of [[a,b],[b,a]]){
    actor();
    actor("sync",{inputs:[(200<<3)|4]},1000);
    for(let i=0;i<95;i++){
      const result=actor("sync",{inputs:[240<<3]},1000);
      if(result.watching)break;
      other("sync",{},1);
      if(result.frame[1]===0)actor("sync",{inputs:[(200<<3)|4]},1000);
    }
  }
  const end=a().match;
  assert.ok(end.finished && end.draw);
  assert.deepEqual(balances(f),base);
});

test("a named request needs current consent from both players, never the third spectator or pinball",t=>{
  const {a,b,third,open,owner,visitor,pin}=online(t);
  const c=open(third());
  assert.equal(a("ask").request,undefined);
  const {request}=b("ask");
  assert.ok(request);
  assert.equal(a().applicant,"Cameron");
  assert.equal(c("ask").busy,true);
  assert.equal(c("accept",{request}).match,undefined);
  assert.equal(b("accept",{request}).match,undefined);
  assert.equal(c("cancel",{request}).busy,true);
  b("cancel",{request});
  const next=b("ask").request;
  assert.notEqual(next,request);
  assert.equal(a("accept",{request}).match,undefined);
  a("decline",{request:next});
  assert.equal(b().notice,"Host declined");
  assert.equal(b("ask").request,undefined);
  owner.near(8,3);visitor.near(8,3);
  owner.send("open",{},3500,pin);
  const w=visitor.send("open",{},3600,pin);
  assert.equal(w.watching,true);
  assert.equal(visitor.send("ask",{lease:w.lease},3700,pin).request,undefined);
});

const poolFrame=(turn,shots,phase=0,result=1)=>[1,1,turn,shots,phase,result,1,0,0,10000,0,0,0,0,0,0,...Array(40).fill(0)];
test("only the current shooter can hand off a settled rack, even across ABA, and rematch needs two votes",t=>{
  const {a,b,third,open,accept}=online(t),c=open(third());
  const start=accept();
  assert.equal(start.viewers,1);
  assert.equal(start.match.seat,0);
  assert.equal(b().match.seat,1);
  assert.equal(c().match.seat,-1);
  assert.deepEqual(start.match.names,["Morgan","Cameron"]);
  const roll=poolFrame(0,1,1),miss=poolFrame(1,1,2,4);
  const first=a("sync",{frame:roll});
  assert.equal(b("sync",{frame:miss}).seq,first.seq);
  assert.equal(c("sync",{frame:miss}).seq,first.seq);
  assert.throws(()=>a("sync",{frame:poolFrame(1,1,1)}),/Invalid game frame/);
  const moving=miss.slice();moving[18]=1;
  assert.throws(()=>a("sync",{frame:moving}),/Invalid game frame/);
  assert.equal(a("sync",{frame:miss}).watching,true);
  const second=b();
  assert.equal(second.watching,false);
  assert.deepEqual(second.frame,miss);
  assert.deepEqual(c().frame,miss);
  assert.equal(a("sync",{frame:roll}).seq,second.seq);
  const pass=b("sync",{frame:poolFrame(0,2)});
  assert.equal(a("sync",{serial:0,frame:poolFrame(1,3)}).seq,pass.seq);
  assert.equal(a().match.serial,2);
  const out=a("sync",{frame:poolFrame(0,3,3,8)});
  assert.ok(out.watching && out.match.finished);
  assert.equal(b("sync",{frame:roll}).seq,out.seq);
  assert.equal(c("rematch").match.again,undefined);
  assert.equal(a("rematch").match.again,"sent");
  assert.equal(a("rematch").match.finished,true);
  assert.equal(b().match.again,"received");
  assert.equal(b("rematch").match.finished,false);
  const fresh=a("sync",{epoch:start.epoch,serial:0,frame:out.frame});
  assert.ok(fresh.epoch>start.epoch);
  assert.deepEqual(fresh.frame,[]);
  assert.equal(fresh.match.turn,0);
  assert.equal(b("solo").match.turn,0);
  assert.equal(a("solo").match,undefined);
  assert.equal(b().watching,true);
  assert.equal(a().viewers,2);
});

test("darts transfer after a visit, never mid-throw, preserving the other player's score and throw count",t=>{
  const {a,b,accept}=online(t,"darts");
  accept();b();
  const pass=[1,0,1,1,241,301,301,1,3,0,0,0,3300,3400,3300,3400,0];
  const wrong=pass.slice();wrong[5]=99;
  assert.throws(()=>a("sync",{frame:wrong}),/Invalid game frame/);
  const flying=pass.slice();flying[1]=2;
  assert.throws(()=>a("sync",{frame:flying}),/Invalid game frame/);
  assert.throws(()=>a("sync",{frame:[...pass,0]}),/Invalid game frame/);
  assert.throws(()=>a("sync",{frame:poolFrame(1,1)}),/Invalid game frame/);
  assert.ok(a("sync",{frame:pass}).watching);
  assert.deepEqual(b().frame,pass);
  const back=[1,0,1,0,241,251,241,2,3,3,0,0,3300,3400,3300,3400,0];
  assert.ok(b("sync",{frame:back}).watching);
  assert.deepEqual(a().frame,back);
});

test("exits, stale leases, rejoin and revoked access require fresh consent",t=>{
  const {a,b,accept,open,visitor,visit,host,guest}=online(t);
  const first=accept();
  b();
  const next=open(visitor);
  assert.equal(b("leave").ended,true);
  assert.equal(next().watching,true);
  assert.equal(a().match,undefined);
  const playing=a("accept",{request:next("ask").request});
  assert.ok(playing.epoch>first.epoch);
  assert.equal(next().match.seat,1);
  assert.equal(next("leave").ended,true);
  assert.equal(a().match,undefined);
  const again=open(visitor);
  const invite=again("ask").request;
  visit(host,"grant",{access:"none",friendId:guest.id});
  assert.equal(a("accept",{request:invite}).match,undefined);
  assert.equal(again().ended,true);
});

test("requests, disconnected peers and stalled turns expire on cabinet traffic alone",t=>{
  const {a,b,accept,open,visitor}=online(t);
  b("ask");
  for(let i=0;i<5;i++){a("sync",{},4000);b()}
  assert.equal(a().request,undefined);
  accept();b();
  a("sync",{},4000);
  const freed=a("sync",{},2000);
  assert.equal(freed.match,undefined);
  assert.equal(freed.viewers,0);
  assert.equal(b().ended,true);
  const newPlayer=open(visitor);
  a("accept",{request:newPlayer("ask").request});
  for(let i=0;i<20;i++){newPlayer("sync",{},4000);a()}
  assert.ok(a().match.seconds<15);
  for(let i=0;i<2;i++){newPlayer("sync",{},4000);a()}
  assert.equal(newPlayer().match,undefined);
  assert.equal(a().watching,false);
});

test("every home arcade design opens its own game and refuses a different game on the same piece",t=>{
  const variants=games.map(game=>furnishings.filter(def=>def.family==="arcade"&&def.category===game.id));
  for(const group of variants)assert.equal(group.length,4);
  for(let i=0;i<4;i++){
    const {db,visit,saved,host,guest}=parlorFixture();
    t.after(()=>db.close());
    const layout=saved.home.layout;
    layout.objects=layout.objects.map((piece,j)=>({...piece,id:"new-variant-"+j,definitionId:variants[j][i].id}));
    const updated=changeHousing(db,host.id,{action:"save",version:saved.version,regionId:"us-mid-atlantic",layout});
    const game=new Parlor(db);
    const players=[host,guest].map(who=>({who,visitId:visit(who,"enter").visitId}));
    for(const [j,piece] of updated.home.layout.objects.entries()){
      const sku=games[j].id;
      assert.equal(variants[j][i].action,sku);
      for(const [seat,{who,visitId}] of players.entries()){
        visit(who,"sync",{visitId,x:piece.x+1,y:3.5,yaw:0,floor:0,version:updated.version});
        const open=id=>game.update(who.id,who.sessionId,{action:"open",visitId,objectId:piece.id,sku:id});
        assert.ok(open(games[(j+1)%games.length].id).ended);
        assert.ok(open(piece.definitionId).ended);
        const result=open(sku);
        assert.ok(result.lease);
        assert.equal(result.watching,seat===1);
      }
    }
  }
});

test("only current, nearby visits on the same floor can play a placed cabinet",t=>{
  const {owner,visitor,pool,guest,pin,darts}=fixture(t);
  assert.ok(owner.send("open").ended);
  owner.near(3,4);
  assert.ok(owner.send("open",{},0,pin).ended);
  assert.ok(owner.send("open",{sku:"pinball"}).ended);
  assert.ok(owner.send("open",{objectId:"unknown"}).ended);
  assert.ok(owner.send("open",{visitId:visitor.visitId}).ended);
  assert.ok(owner.send("open",{},0,pool,guest.sessionId).ended);
  owner.near(3,4,1);
  assert.ok(owner.send("open").ended);
  owner.near(4,4);
  visitor.near(5,4);
  const first=owner.send("open");
  assert.equal(first.watching,false);
  const other=visitor.send("open",{},1,darts);
  assert.equal(other.watching,false);
  assert.equal(owner.send("sync",{lease:first.lease},10).viewers,0);
  assert.equal(visitor.send("open",{},12).watching,true);
  owner.near(10,7);
  assert.ok(owner.send("sync",{lease:first.lease},20).ended);
  assert.equal(visitor.send("open",{},24).watching,false);
});

test("only the lease holder publishes bounded integer frames, spectators receive changed frames only",t=>{
  const {owner,visitor,guest,pool}=fixture(t);
  owner.near();visitor.near();
  const a=owner.send("open"),b=visitor.send("open");
  const shot={lease:a.lease},watch={lease:b.lease};
  assert.equal(b.watching,true);
  assert.ok(owner.send("sync",shot,90,pool,guest.sessionId).ended);
  assert.ok(visitor.send("leave",shot,120).ended);
  for(const frame of ["bad",["x"],[2147483648],[.5],Array(257).fill(0)]){
    assert.throws(()=>owner.send("sync",{...shot,frame},130),/Invalid game frame/);
  }
  const frame=[1,0,2,4,-15,250];
  const first=owner.send("sync",{...shot,frame},140);
  assert.equal(first.viewers,1);
  assert.equal(first.frame,undefined);
  assert.equal(first.seq,1);
  assert.equal(owner.send("sync",{...shot,frame:[0]},150).seq,1);
  assert.deepEqual(visitor.send("sync",{...watch,frame:[0]},270).frame,frame);
  assert.equal(visitor.send("sync",{...watch,seq:first.seq},310).frame,undefined);
  assert.ok(visitor.send("leave",watch,330).ended);
  assert.equal(owner.send("sync",shot,370).viewers,0);
  assert.deepEqual(visitor.send("open",{},400).frame,[]);
  const next=owner.send("open",{},500);
  assert.notEqual(next.lease,a.lease);
  assert.ok(owner.send("leave",shot,510).ended);
  assert.equal(owner.send("sync",{lease:next.lease},520).viewers,1);
  assert.ok(owner.send("leave",{lease:next.lease},550).ended);
  assert.equal(visitor.send("open",{},560).watching,false);
});

test("an expired, revoked or abandoned cabinet is free without waiting for a room tick",t=>{
  const {owner,visitor,visit,host,guest}=fixture(t);
  owner.near();visitor.near();
  const original=owner.send("open");
  assert.equal(visitor.send("open",{},5600).watching,false);
  assert.ok(owner.send("sync",{lease:original.lease},5800).ended);
  visit(host,"grant",{access:"none",friendId:guest.id});
  assert.equal(owner.send("open",{},5801).watching,false);
  assert.ok(visitor.send("open",{},5900).ended);
});

test("changing a floor plan drops a removed game even with a cached stationary pose",t=>{
  const {owner,visitor,visit,host,saved}=fixture(t);
  owner.near();visitor.near();
  const first=owner.send("open"),second=visitor.send("open");
  saved.home.layout.objects.shift();
  visit(host,"save",{layout:saved.home.layout,visitId:owner.visitId,version:saved.version});
  assert.ok(owner.send("sync",{lease:first.lease},200).ended);
  assert.ok(visitor.send("sync",{lease:second.lease},210).ended);
  assert.ok(visitor.send("open",{},220).ended);
});

test("restaurant games require a working fixture, a live shift and a walk from the assigned seat",t=>{
  const {db,reg,host,guest}=parlorFixture(),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account,shiftId,partyId,position}=restaurantGame({db,reg,guest},live);
  const games=new Parlor(db);
  const call=(action,body={},session=guest.sessionId)=>games.update(guest.id,session,
    {sku:"dart-board",objectId:"game-dart",shiftId,action,...body});
  position();
  assert.ok(call("open").ended);
  live.handleCommand(account,{type:"guest.seat",shiftId,id:crypto.randomUUID(),payload:{partyId,seated:false}});
  assert.ok(call("open").ended);
  position();
  assert.ok(call("open",{},host.sessionId).ended);
  assert.ok(call("open",{shiftId:"closed"}).ended);
  assert.ok(call("open",{sku:"pinball"}).ended);
  const lease=call("open").lease;
  assert.ok(lease);
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT 'games-host',?,restaurant_id,region_id,'server',hired_at FROM employments WHERE id='games-job'`).run(host.id);
  live.join(authenticateSession(db,host.sessionToken).account,shiftId,{kind:"employee",roleId:"server"});
  db.prepare("UPDATE shift_presences SET position_x=10.5,position_y=3.5 WHERE character_id=?").run(host.id);
  const staff=(action,args={})=>games.update(host.id,host.sessionId,{sku:"dart-board",objectId:"game-dart",shiftId,action,...args});
  const watching=staff("open");
  assert.ok(watching.watching);
  const request=staff("ask",{lease:watching.lease}).request;
  const duel=call("accept",{lease,request});
  assert.equal(duel.match.seat,0);
  assert.equal(staff("sync",{lease:watching.lease}).match.seat,1);
  db.prepare("UPDATE object_instances SET wear=100 WHERE id='game-dart'").run();
  assert.ok(call("sync",{lease}).ended);
  assert.ok(staff("sync",{lease:watching.lease}).ended);
  assert.ok(call("open").ended);
  db.prepare("UPDATE object_instances SET wear=0,state='broken' WHERE id='game-dart'").run();
  assert.ok(call("open").ended);
  db.prepare("UPDATE object_instances SET state='operational' WHERE id='game-dart'").run();
  assert.equal(call("open").watching,false);
});

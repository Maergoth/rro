import assert from "node:assert/strict";
import test from "node:test";
import {parlorFixture,restaurantGame} from "../tools/three/parlor-fixture.mjs";
import {Parlor} from "../dist/server/parlor.js";
import {LiveService} from "../dist/server/live-service.js";

function fixture(t){
  const {db,host,guest,visit,saved}=parlorFixture();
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
  return {owner:player(host),visitor:player(guest),host,guest,visit,saved,pool,darts,pin};
}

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
  db.prepare("UPDATE object_instances SET wear=100 WHERE id='game-dart'").run();
  assert.ok(call("sync",{lease}).ended);
  assert.ok(call("open").ended);
  db.prepare("UPDATE object_instances SET wear=0,state='broken' WHERE id='game-dart'").run();
  assert.ok(call("open").ended);
  db.prepare("UPDATE object_instances SET state='operational' WHERE id='game-dart'").run();
  assert.equal(call("open").watching,false);
});

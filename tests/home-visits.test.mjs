import assert from "node:assert/strict";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {authenticateSession,login,logout,signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {changeStyle,styleRatings} from "../dist/server/style-shop.js";
import {changeHousing,housing,settleHousing} from "../dist/server/housing.js";
import {accessibleHomes,currentPresence,homeVisit,leaveHome,visitDirectory} from "../dist/server/home-visits.js";
import {homeSnapshot} from "../dist/server/home-snapshot.js";
import {location} from "../dist/server/district-lots.js";
import {streetPresence} from "../dist/server/street-presence.js";
import {homePlan,prepareHome} from "../dist/server/home-layout.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";

const reg=loadContent(),regionId="us-mid-atlantic",password="Testgame123!";
function fixture(t,file=":memory:"){
  const db=createDatabase(file,reg);
  t.after(()=>{if(db.isOpen)db.close()});
  function player(name){
    const {account,sessionToken}=signup(db,reg,{username:name,email:name+"@test.invalid",password,displayName:name});
    const id=account.characterId,{sessionId}=authenticateSession(db,sessionToken);
    train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,id,{bike:true});
    return {id,sessionId,account,sessionToken,code:visitDirectory(db,id).code};
  }
  const host=player("Morgan"),guest=player("Riley");
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(3000000,host.id);
  function act(action,body={}){
    return changeHousing(db,host.id,{action,regionId,version:housing(db,host.id).version,...body});
  }
  const studio=act("rent",{listingId:"studio"});
  studio.home.layout.objects.push({id:"new-chair",definitionId:"chair",x:0,y:0,rotation:0});
  act("save",{layout:studio.home.layout});
  const visit=(who,action,extra={},now)=>homeVisit(db,who.id,who.sessionId,{action,ownerId:host.id,...extra},now);
  const grant=(access,canMove=false,now)=>visit(host,"grant",{code:guest.code,access,canMove},now);
  return {db,host,guest,visit,grant,act};
}

test("only a nearby permitted walker can stage a home, without spending an invite or creating presence",t=>{
  const {db,host,guest,visit,grant}=fixture(t);
  const {lot,site_id:siteId}=db.prepare("SELECT lot,site_id FROM residential_sites WHERE character_id=?").get(host.id);
  const point=location(lot);
  const here=(mode="foot",offset=0)=>streetPresence(db,guest.id,{regionId,x:point.x+offset,z:point.z,yaw:0,vx:0,vz:0,mode},Date.now(),guest.sessionId);
  const look=()=>visit(guest,"approach",{siteId});
  assert.throws(look,{status:409});
  here();
  assert.throws(look,{status:403});
  grant("invite");
  here("car");
  assert.throws(look,{status:409});
  here("foot",point.x<100?60:-60);
  assert.throws(look,{status:409});
  here();
  assert.throws(()=>visit(guest,"approach",{siteId:"wrong"}),{status:403});
  const preview=look();
  assert.deepEqual(Object.keys(preview.home).sort(),["layout","siteId"]);
  assert.deepEqual(preview.inventory,[]);
  assert.equal(preview.home.layout.upperFloors,undefined);
  assert.deepEqual(new Set(preview.furniture.map(x=>x.id)),new Set(preview.home.layout.objects.map(x=>x.definitionId)));
  assert.deepEqual(look(),preview);
  assert.equal(currentPresence(db,guest.id),null);
  assert.throws(()=>visit(guest,"enter",{siteId:"wrong"}),{status:409});
  grant("none");
  assert.throws(look,{status:403});
  assert.throws(()=>visit(guest,"enter",{siteId}),{status:403});
  grant("invite");
  look();
  const joined=visit(guest,"enter",{siteId});
  assert.equal(joined.access,"invite");
  visit(guest,"leave",{visitId:joined.visitId});
  assert.throws(look,{status:403});
  assert.throws(()=>visit(guest,"enter",{siteId}),{status:403});
});

test("confirmed builder sales settle once with the final layout and preserve unselected storage",t=>{
  const {db,host,guest,visit,grant,act}=fixture(t);
  const before=housing(db,host.id),{layout}=before.home;
  const chair=layout.objects[0],price=before.furniture.find(f=>f.id===chair.definitionId).priceCents;
  const refund=Math.floor(price/2),empty={...layout,objects:[]};
  const award={id:"piece-reward",definitionId:before.furniture.find(f=>f.rewardOnly).id};
  db.prepare("UPDATE player_housing SET storage_json=? WHERE character_id=?").run(JSON.stringify([award]),host.id);
  const sale={layout:empty,saleIds:[chair.id],expectedSaleCents:refund,expectedCents:refund};
  const initial=housing(db,host.id);
  for(const patch of [
    {saleIds:[chair.id,chair.id]},{saleIds:["new-unpaid"]},{saleIds:[guest.id]},{saleIds:{}},{layout},
    {expectedSaleCents:refund+1},{expectedCents:undefined},{expectedCents:refund+1}
  ])assert.throws(()=>act("save",{...sale,...patch}));
  assert.throws(()=>act("save",{...sale,saleIds:[award.id]}),/Legendary/);
  assert.deepEqual(housing(db,host.id),initial);
  grant("key",true);
  const guestRoom=visit(guest,"enter");
  assert.throws(()=>visit(guest,"save",{...sale,visitId:guestRoom.visitId,version:initial.version}),{status:403});
  const room=visit(host,"enter");
  const sold=visit(host,"save",{...sale,visitId:room.visitId,version:room.version}).data;
  assert.equal(sold.cashCents,initial.cashCents+refund);
  assert.deepEqual(sold.home.layout.objects,[]);
  assert.deepEqual(sold.inventory,[award]);
  assert.deepEqual(sold.bonuses,{});
  assert.throws(()=>act("save",{...sale,version:room.version}),{status:409});
  assert.throws(()=>act("save",sale),/owned piece/);
  assert.throws(()=>act("sell-item",{itemId:chair.id}),{status:409});
  assert.equal(housing(db,host.id).cashCents,sold.cashCents);
  const bought=act("save",{layout:{...empty,objects:[{...chair,id:"new-replacement"}]}});
  const replacement=bought.home.layout.objects[0];
  const exchanged=act("save",{...sale,saleIds:[replacement.id],expectedCents:refund-price,
    layout:{...empty,objects:[{...chair,id:"new-exchange"}]}});
  assert.equal(exchanged.cashCents,bought.cashCents+refund-price);
  assert.notEqual(exchanged.home.layout.objects[0].id,replacement.id);
  assert.deepEqual(exchanged.inventory,[award]);
});

test("owner stairs update both floors and sync to visitors after validation and restart",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-stairs-"));
  const file=join(dir,"world.sqlite");
  const {db,host,guest,visit,grant,act}=fixture(t,file);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true})});
  act("move-out");
  db.prepare("UPDATE characters SET cash_cents=25000000 WHERE id=?").run(host.id);
  const purchased=act("buy",{listingId:"plot"}),original=purchased.home.layout;
  const stairs={...original.stairs,x:3,y:4},upper=original.upperFloors[0];
  const layout={...original,stairs};
  const wall=(x,y,edge)=>({x,y,edge,openingType:"solid",wallStyleId:"painted-plaster"});
  const bad=(patch,pattern)=>assert.throws(()=>act("save",{layout:{...layout,...patch}}),pattern);
  for(const patch of [{x:-1},{x:3.5},{y:original.height-2},{height:1},{width:3}])
    bad({stairs:{...stairs,...patch}},/inside|size/);
  bad({upperFloors:[{...upper,stairs}]},/existing floor/);
  bad({upperFloors:[{...upper,walls:[...upper.walls,wall(3,4,"east")]}]},/stairwell/);
  bad({walls:[...layout.walls,wall(2,3,"south"),wall(2,4,"south"),wall(1,4,"east")]},/path around/);
  bad({stairs:{...stairs,x:Math.floor(layout.width/2),y:layout.height-3}},/doors away/);
  bad({upperFloors:[{...upper,objects:[{id:"new-lamp",definitionId:"floor-lamp",x:3,y:5,rotation:0}]}]},/staircase/);
  assert.deepEqual(housing(db,host.id).home.layout,original);
  grant("key",true);
  const visitor=visit(guest,"enter"),visitId=visitor.visitId;
  assert.throws(()=>visit(guest,"save",{visitId,version:visitor.version,layout:{objects:[],stairs}}),/cannot be moved/);
  visit(guest,"sync",{visitId,x:3.5,y:4.5,yaw:0,floor:1});
  assert.throws(()=>act("save",{layout}),/standing on/);
  visit(guest,"sync",{visitId,x:1.5,y:1.5,yaw:0,floor:1});
  const saved=act("save",{layout,expectedCents:0});
  assert.equal(saved.cashCents,purchased.cashCents);
  assert.deepEqual(saved.home.layout.stairs,stairs);
  assert.equal(saved.home.layout.upperFloors[0].stairs,undefined);
  const update=visit(guest,"sync",{visitId,version:visitor.version});
  assert.deepEqual(update.data.home.layout.stairs,stairs);
  assert.equal(update.version,saved.version);
  db.close();
  const reopened=createDatabase(file,reg);
  try { assert.deepEqual(housing(reopened,host.id).home.layout,saved.home.layout); }
  finally { reopened.close(); }
});

test("ground-floor exits persist, protect their landing and admit invited visitors at the chosen opening",t=>{
  const {db,host,guest,visit,grant,act}=fixture(t);
  const layout=housing(db,host.id).home.layout;
  const positions=[["north",2,0],["east",9,5],["south",7,7],["west",0,3]];
  for(const [edge,x,y] of positions)
    layout.walls.find(w=>w.edge===edge&&w.x===x&&w.y===y).openingType="door";
  assert.throws(()=>act("save",{layout}),/Rental/);
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(100000000,host.id);
  const bought=act("buy",{listingId:"studio"});
  const save=change=>act("save",{layout:{...layout,...change}});
  assert.throws(()=>save({objects:[{...layout.objects[0],x:2,y:0}]}),/door clear/);
  assert.throws(()=>save({walls:layout.walls.map(w=>w.x===5&&w.y===7&&w.edge==="south"?{...w,openingType:"solid"}:w)}),/front door/);
  const divider=Array.from({length:8},(_,y)=>({x:3,y,edge:"east",openingType:"solid",wallStyleId:"oak-panel"}));
  assert.throws(()=>save({walls:layout.walls.concat(divider)}),/enclosed room/);
  const state=save({});
  assert.equal(bought.cashCents-state.cashCents,4*(state.construction.openings.door+state.construction.walls["painted-plaster"]));
  const plan=housing(db,host.id).home.layout;
  const snap=homeSnapshot(plan,false);
  assert.deepEqual(snap.doors,[[2],[5],[7],[3]]);
  assert.deepEqual(Object.keys(snap.levels[0]),["windows"]);
  assert.throws(()=>visit(guest,"enter",{door:[0,2]}),{status:403});
  grant("invite");
  for(const door of [[0,1],[3,8],[1,5.5],[2,"7"],[1,5,1],null])
    assert.throws(()=>visit(guest,"enter",{door}),{status:409});
  assert.equal(currentPresence(db,guest.id),null);
  const first=visit(guest,"enter",{door:[0,2]});
  assert.deepEqual(first.data.snapshot.doors,snap.doors);
  const other=visit(host,"enter",{door:[0,2]});
  assert.ok(Math.hypot(...["x","y"].map(k=>other.people[0][k]-other.people[1][k]))>1);
  visit(host,"leave",{visitId:other.visitId});
  visit(guest,"leave",{visitId:first.visitId});
  assert.throws(()=>visit(guest,"enter",{door:[0,2]}),{status:403});
  grant("key");
  for(const [side,[,x,y]] of positions.entries()){
    const arrival=visit(guest,"enter",{door:[side,side%2?y:x]});
    const person=arrival.people.find(p=>p.id===guest.id);
    assert.deepEqual([person.x,person.y,person.floor,person.yaw],[x+.5,y+.5,0,[Math.PI,Math.PI/2,0,-Math.PI/2][side]]);
    visit(guest,"leave",{visitId:arrival.visitId});
  }
  const resumed=visit(guest,"enter");
  assert.deepEqual([resumed.people[0].x,resumed.people[0].y],[.5,3.5]);
  visit(guest,"leave",{visitId:resumed.visitId});
  const normal=visit(guest,"enter",{door:[2,5]});
  assert.deepEqual([normal.people[0].x,normal.people[0].y],[5.5,7.5]);
});

test("upper storeys never lead directly onto the street",()=>{
  const spec={id:"townhouse",width:18,height:16,floorCount:2,objectLimit:64,bonusSlots:1};
  const before=homePlan(spec),edit=structuredClone(before);
  edit.upperFloors[0].walls.find(w=>w.edge==="north"&&w.x===2).openingType="door";
  assert.throws(()=>prepareHome(spec,before,[],false,edit),/ground floor/);
});

test("wardrobes keep six persistent hangers each and protect clothing from visitors and stale changes",t=>{
  const {db,host,guest,visit,grant,act}=fixture(t);
  const layout=housing(db,host.id).home.layout;
  for(let i=0;i<2;i++)layout.objects.push({id:"new-rail-"+i,definitionId:"wardrobe",x:1+i*3,y:1,rotation:0});
  const [one,two]=act("save",{layout}).home.layout.objects.filter(o=>o.definitionId==="wardrobe");
  for(const itemId of ["top-1","top-2","top-3","legs-1","shoes-1","legs-2","shoes-3","charm"])
    changeStyle(db,host.id,{action:"buy",itemId});
  grant("key",true);
  const owner=visit(host,"enter"),other=visit(guest,"enter");
  const pose={x:3.1,y:3.5,yaw:0,version:owner.version,visitId:owner.visitId};
  const use=(operation,itemId,revision,wardrobeId=one.id)=>visit(host,"wardrobe",{...pose,operation,itemId,revision,wardrobeId});
  assert.throws(()=>visit(guest,"wardrobe",{...pose,visitId:other.visitId,operation:"open",wardrobeId:one.id}),/resident/);
  assert.throws(()=>use("open",null,null,"bogus"),/no longer/);
  assert.throws(()=>visit(host,"wardrobe",{...pose,x:9.5,y:7.5,operation:"open",wardrobeId:one.id}),/closer/);
  const first=use("open");
  assert.deepEqual(first.slots,["top-1","top-2","top-3","legs-1","shoes-1","legs-2"]);
  assert.deepEqual(first.packed,["shoes-3"]);
  assert.throws(()=>use("hang","shoes-3"),/hanger/);
  assert.throws(()=>use("equip","shoes-3",first.draftRevision),/hanging/);
  assert.throws(()=>use("equip","charm",first.draftRevision),/own/);
  assert.throws(()=>use("equip","shoes-6",first.draftRevision),/own/);
  const cash=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(host.id).cash_cents;
  const before=cash();
  const equipped=use("equip","top-1",first.draftRevision);
  assert.equal(equipped.appearance.creator.top,1);
  assert.ok(styleRatings(db,host.id).dexterity>0);
  assert.throws(()=>use("equip","top-2",first.draftRevision),/changed/);
  visit(host,"sync",{...pose,activity:"change"});
  const sync=()=>visit(guest,"sync",{...pose,visitId:other.visitId});
  const remote=sync();
  assert.equal(remote.data,undefined);
  assert.equal(remote.slots,undefined);
  const seen=remote.people.find(p=>p.id===host.id);
  assert.equal(seen.appearance.creator.top,1);
  assert.equal(seen.activity,"change");
  visit(host,"sync",{...pose,activity:"shower"});
  assert.equal(sync().people.find(p=>p.id===host.id).activity,"shower");
  visit(host,"sync",{...pose,activity:"bath"});
  assert.equal(sync().people.find(p=>p.id===host.id).activity,"bath");
  visit(host,"sync",{...pose,activity:"fake"});
  assert.equal(sync().people.find(p=>p.id===host.id).activity,undefined);
  assert.equal(use("unequip","top-1",equipped.draftRevision).appearance.creator.top,0);
  assert.equal(cash(),before);
  assert.equal(use("open",null,null,two.id).slots[0],"shoes-3");
  assert.throws(()=>use("hang","shoes-3"),/already/);
  assert.ok(use("pack","top-2").packed.includes("top-2"));
  assert.equal(use("open").slots[1],"");
  assert.equal(use("hang","top-2",null,two.id).slots[1],"top-2");
  visit(host,"leave",pose);
  assert.throws(()=>use("open"),/ended/);
  pose.visitId=visit(host,"enter").visitId;
  assert.equal(use("open",null,null,two.id).slots[1],"top-2");
  db.prepare("DELETE FROM style_items WHERE character_id=?").run(host.id);
  assert.equal(db.prepare("SELECT count(*) AS n FROM home_wardrobe_slots").get().n,0);
});

test("two authenticated clients exchange a one-visit invitation, private room state and poses",async t=>{
  const {db,host,guest}=fixture(t);
  const live=new LiveService(db,reg,10,5),server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop()});
  const path="http://127.0.0.1:"+server.address().port+"/v1/";
  const call=async(who,body,status=200,url="housing/visits")=>{
    const res=await fetch(path+url,{headers:{authorization:"Bearer "+who.sessionToken,"content-type":"application/json"},
      ...(body?{method:"POST",body:JSON.stringify(body)}:{})});
    const result=await res.json();
    assert.equal(res.status,status,JSON.stringify(result.error));
    return result;
  };
  const ownerId=host.id;
  await call({},null,401);
  const {code}=await call(guest);
  await call(guest,{action:"enter",ownerId,code:host.code,characterId:host.id},403);
  await call(guest,{action:"grant",ownerId,access:"key",code},409);
  await call(host,{action:"grant",friendId:guest.id,access:"key"},404);
  await call(host,{action:"grant",code:host.code,access:"key"},404);
  await call(host,{action:"grant",code,access:"key",canMove:"false"},400);
  const directory=await call(host,{action:"grant",code:code.toLowerCase(),access:"invite"});
  assert.equal(directory.friends[0].id,guest.id);
  const home=(await call(guest)).homes[0];
  assert.equal(home.ownerName,"Morgan");
  assert.equal(home.ownerId,ownerId);
  assert.equal(home.access,"invite");
  assert.equal((await call(guest,null,200,"bootstrap")).homeInvites,1);
  const a=await call(host,{action:"enter",ownerId});
  const b=await call(guest,{action:"enter",ownerId});
  assert.equal((await call(guest)).homes.length,0);
  assert.equal(b.access,"invite");
  assert.equal(b.canMove,false);
  assert.ok(a.data.cashCents>0 && a.data.history.length>0);
  assert.equal(b.data.cashCents,0);
  assert.deepEqual(b.data.history,[]);
  assert.deepEqual(b.data.inventory,[]);
  assert.equal(b.data.home.priceCents,undefined);
  assert.equal(b.data.home.siteId,home.siteId);
  assert.ok(home.siteId);
  assert.equal(b.people.length,2);
  assert.ok(Math.hypot(b.people[0].x-b.people[1].x,b.people[0].y-b.people[1].y)>1);
  assert.deepEqual(b.data.home.layout,a.data.home.layout);
  const sync={ownerId,action:"sync",visitId:b.visitId,version:b.version};
  await call(guest,{...sync,x:500,y:2,yaw:0},400);
  await call(host,sync,403);
  await call(guest,{...sync,x:2.5,y:3.5,yaw:Math.PI*2+.25,appearance:{creator:{spoof:true}},displayName:"Fake"});
  const change=await call(host,{...sync,visitId:a.visitId});
  assert.equal(change.data,undefined);
  const other=change.people.find(p=>p.id===guest.id);
  assert.equal(other.displayName,"Riley");
  assert.equal(other.appearance.creator?.spoof,undefined);
  assert.equal(other.x,2.5);
  assert.ok(Math.abs(other.yaw-.25)<1e-5);
  await call(guest,{...sync,action:"save",layout:b.data.home.layout,canMove:true},403);
  await call(host,{action:"grant",friendId:guest.id,access:"invite",canMove:true});
  assert.equal((await call(guest,sync)).canMove,true);
  await call(guest,{...sync,action:"leave"});
  await call(guest,{action:"enter",ownerId},403);
  assert.equal((await call(host,{...sync,visitId:a.visitId})).people.length,1);
  await call(host,{...sync,action:"leave",visitId:a.visitId});
  assert.equal(db.prepare("SELECT count(*) AS n FROM home_visitors").get().n,0);
  assert.equal(db.prepare("SELECT count(*) AS n FROM service_shifts").get().n,0);
});

test("visitor saves only move existing pieces, protect people and resync exactly once after a revision",t=>{
  const {db,host,guest,visit,grant}=fixture(t);
  grant("key",true);
  const a=visit(host,"enter"),b=visit(guest,"enter");
  const mine={visitId:a.visitId,version:a.version},theirs={visitId:b.visitId,version:b.version};
  const original=b.data.home.layout,chair=original.objects[0];
  const save=layout=>visit(guest,"save",{...theirs,layout});
  visit(host,"sync",{...mine,x:4.5,y:2.5,yaw:0});
  visit(guest,"sync",{...theirs,x:3.5,y:1.5,yaw:0});
  assert.throws(()=>save({objects:[{...chair,x:4,y:2}]}),{status:409});
  assert.throws(()=>save({objects:[]}),{status:403});
  assert.throws(()=>save({objects:[{...chair,id:"new-spoof"}]}),{status:403});
  assert.throws(()=>save({objects:[{...chair,definitionId:"bookcase"}]}),{status:400});
  assert.throws(()=>save({...original,walls:[]}),{status:400});
  assert.throws(()=>save({...original,cells:original.cells.map(c=>({...c,surfaceId:"pattern-cement"}))}),{status:403});
  assert.throws(()=>save({objects:[{...chair,x:5,y:7}]}),{status:400});
  assert.equal(housing(db,host.id).version,a.version);
  const guestWallet=housing(db,guest.id).cashCents;
  const saved=save({objects:[{...chair,x:3,y:4,rotation:90}]});
  assert.equal(saved.version,a.version+1);
  assert.equal(saved.data.cashCents,0);
  assert.equal(saved.data.home.layout.objects[0].rotation,90);
  assert.throws(()=>save(original),{status:409});
  assert.throws(()=>visit(host,"save",{...mine,layout:original}),{status:409});
  const sync=visit(host,"sync",mine);
  assert.equal(sync.version,saved.version);
  assert.deepEqual(sync.data.home.layout,saved.data.home.layout);
  assert.deepEqual(sync.data.bonuses,a.data.bonuses);
  assert.equal(sync.data.cashCents,a.data.cashCents);
  assert.match(sync.data.history[0].description,/Riley/);
  assert.equal(housing(db,guest.id).cashCents,guestWallet);
  assert.equal(visit(host,"sync",{...mine,version:sync.version}).data,undefined);
  const add={id:"new-chair",definitionId:"chair",x:3,y:1,rotation:0};
  const edit={...mine,version:sync.version,layout:{...original,objects:[chair,add]},expectedCents:-5000};
  assert.throws(()=>visit(host,"save",edit),{status:409});
  add.y=5;
  assert.throws(()=>visit(host,"save",{...edit,expectedCents:0}),{status:409});
  assert.equal(visit(host,"save",edit).data.cashCents,a.data.cashCents-5000);
  const refresh=visit(guest,"sync",theirs);
  assert.equal(refresh.data.home.layout.objects.length,2);
  grant("key",false);
  assert.equal(visit(guest,"sync",theirs).canMove,false);
  assert.throws(()=>save(original),{status:403});
  grant("none");
  assert.throws(()=>visit(guest,"sync",theirs),{status:403});
  assert.equal(currentPresence(db,guest.id),null);
});

test("passes expire before admission, disconnects end visits and keys survive reconnects and server restarts",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-visits-")),file=join(dir,"world.sqlite");
  const {db,host,guest,visit,grant}=fixture(t,file);
  let reopened;
  t.after(()=>{if(reopened?.isOpen)reopened.close();rmSync(dir,{recursive:true,force:true});});
  const at=Date.now();
  grant("invite",false,at);
  assert.throws(()=>visit(guest,"enter",{},at+1800000),{status:403});
  assert.equal(accessibleHomes(db,guest.id,at+1800000).length,0);
  grant("invite",true,at);
  const b=visit(guest,"enter",{},at);
  assert.throws(()=>visit(guest,"sync",{visitId:b.visitId},at+21000),{status:403});
  assert.throws(()=>visit(guest,"enter",{},at+21000),{status:403});
  grant("key",true);
  const first=visit(guest,"enter"),second=visit(guest,"enter");
  assert.notEqual(first.visitId,second.visitId);
  visit(guest,"leave",{visitId:first.visitId});
  assert.equal(currentPresence(db,guest.id),host.id);
  assert.throws(()=>visit(guest,"sync",{visitId:first.visitId}),{status:403});
  const token=login(db,{login:"Riley",password}).sessionToken;
  const alt={...guest,sessionId:authenticateSession(db,token).sessionId};
  assert.throws(()=>visit(alt,"enter"),{status:409});
  assert.throws(()=>visit(alt,"sync",{visitId:second.visitId}),{status:403});
  logout(db,guest.sessionToken);
  assert.equal(currentPresence(db,guest.id),null);
  assert.throws(()=>visit(guest,"enter"),{status:401});
  visit(alt,"enter");
  db.close();
  reopened=createDatabase(file,reg);
  assert.equal(currentPresence(reopened,guest.id),null);
  assert.equal(visitDirectory(reopened,guest.id).code,guest.code);
  const again=action=>homeVisit(reopened,guest.id,alt.sessionId,{action,ownerId:host.id});
  assert.equal(again("enter").canMove,true);
  again("decline");
  assert.throws(()=>again("enter"),{status:403});
});

test("releasing a home or losing the lease clears access, conversion to ownership preserves it",t=>{
  const {db,host,guest,visit,grant,act}=fixture(t);
  grant("key");
  visit(guest,"enter");
  act("buy",{listingId:"studio"});
  assert.equal(currentPresence(db,guest.id),host.id);
  assert.equal(accessibleHomes(db,guest.id).length,1);
  act("sell");
  assert.equal(currentPresence(db,guest.id),null);
  assert.equal(accessibleHomes(db,guest.id).length,0);
  const rental=act("rent",{listingId:"studio"});
  assert.throws(()=>visit(guest,"enter"),{status:403});
  grant("key");
  visit(host,"enter");
  visit(guest,"enter");
  db.prepare("UPDATE characters SET cash_cents=0 WHERE id=?").run(host.id);
  settleHousing(db,rental.home.nextRentAt);
  assert.equal(currentPresence(db,host.id),null);
  assert.equal(currentPresence(db,guest.id),null);
  assert.equal(accessibleHomes(db,guest.id).length,0);
});

test("crew invitations, travel and entering a restaurant release the active room",t=>{
  const {db,host,guest,visit}=fixture(t);
  db.prepare("INSERT INTO crews VALUES(?,?)").run(host.id,"test-code");
  for(const person of [host,guest])db.prepare("INSERT INTO crew_members VALUES(?,?,?,0)").run(person.id,host.id,"auto");
  assert.equal(visitDirectory(db,host.id).friends[0].access,"none");
  visit(host,"grant",{friendId:guest.id,access:"key"});
  visit(guest,"enter");
  leaveHome(db,guest.id);
  assert.equal(currentPresence(db,guest.id),null);
  const live=new LiveService(db,reg,1,1);
  t.after(()=>live.stop());
  const venue=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 LIMIT 1").get();
  db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
    .run("job-test",guest.id,venue.id,venue.region_id,"server",Date.now());
  const shift=live.openShift(venue.id,null,1,4).id;
  for(const kind of ["employee","guest"]){
    visit(guest,"enter");
    live.join(guest.account,shift,{kind,roleId:"server"});
    assert.equal(currentPresence(db,guest.id),null);
    assert.throws(()=>visit(guest,"enter"),{status:409});
    live.leave(guest.account,shift);
  }
});

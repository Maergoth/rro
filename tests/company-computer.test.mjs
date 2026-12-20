import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {login,signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {markWorkPoints} from "../dist/server/floor-work.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {getLayout} from "../dist/server/layout-service.js";

const reg=loadContent();
const password="Doors!123";
async function setup(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,2,3,18)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  const [owner,worker]=["owner","employee"].map(name=>signup(db,reg,{
    username:name,displayName:name,email:name+"@example.invalid",password:"Supply!1234"}));
  const {id,region_id}=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width=40 LIMIT 1").get();
  getLayout(db,reg,id,false);
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=5000000 WHERE id=?").run(owner.account.characterId,id);
  db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES ('hire',?,?,?,'server',?)")
    .run(worker.account.characterId,id,region_id,Date.now());
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop();db.close();});
  async function request(user,path,body,status=200,method=body?"POST":"GET"){
    const response=await fetch("http://127.0.0.1:"+server.address().port+"/v1/"+path,{
      method,headers:{authorization:"Bearer "+user.sessionToken,"Content-Type":"application/json"},body:body?JSON.stringify(body):undefined});
    const data=await response.json();
    assert.equal(response.status,status,path+" "+body?.action+" "+JSON.stringify(data).slice(0,300));
    assert.ok(!JSON.stringify(data).includes(password));
    return data;
  }
  const computer=(user,action="view",fields={},status)=>request(user,"restaurant/computer",{restaurantId:id,action,...fields},status);
  const move=(to)=>{
    const plan=getLayout(db,reg,id,false);
    markWorkPoints(plan,reg);
    const point=plan.objects.filter(o=>to.includes(o.definitionId)).flatMap(o=>plan.interactionPoints[o.id]??[])[0];
    assert.ok(point,"no approach for "+to);
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(point.x,point.y,worker.account.characterId);
  };
  const clockIn=()=>{
    const shift=live.openShift(id,owner.account,2,2);
    live.join(worker.account,shift.id,{kind:"employee",roleId:"server"});
    move(["office-desk","manager-console"]);
    return shift.id;
  };
  return {db,live,id,owner,worker,request,computer,clockIn,move};
}

test("restaurant playlists persist and reach every floor view with no per-track updates",async t=>{
  const {db,live,owner,worker,computer,clockIn}=await setup(t);
  assert.equal((await computer(owner)).playlist,"mix");
  await computer(owner,"playlist",{playlist:"radio"},400);
  await computer(owner,"playlist",{playlist:"lo-fi"});
  const shift=clockIn();
  const song=who=>live.view(live.snapshot(shift),who.account.characterId).restaurant.playlist;
  assert.equal(song(worker),"lo-fi");
  await computer(worker,"playlist",{playlist:"off"},403);
  await computer(owner,"setPassword",{password,grants:[]});
  await computer(worker,"unlock",{password});
  await computer(worker,"playlist",{playlist:"off"},403);
  db.prepare("UPDATE shift_presences SET role_id='manager' WHERE character_id=?").run(worker.account.characterId);
  const updates=[];
  live.on("snapshot",(_,s)=>updates.push(s.restaurant.playlist));
  for(const playlist of ["house","house","off"]){
    const data=await computer(worker,"playlist",{playlist});
    assert.ok(data.canSetPlaylist);
    assert.equal(song(worker),playlist);
    assert.equal((await computer(owner)).playlist,playlist);
  }
  assert.deepEqual(updates,["house","off"]);
});

test("computer sections cover the whole floor, follow staffing and protect manual edits",async t=>{
  const {db,live,owner,worker,computer,clockIn,move}=await setup(t);
  assert.equal((await computer(owner)).sections,null);
  await computer(owner,"setPassword",{password,grants:["equipment"]});
  const shiftId=clockIn();
  const read=async who=>(await computer(who)).sections;
  const stand=()=>live.view(live.snapshot(shiftId),worker.account.characterId).hostStand;
  const auto=await read(owner);
  assert.ok(auto.canEdit && !auto.manual && auto.servers.length>=2);
  const seats=auto.tables.reduce((n,t)=>n+t.seats,0);
  const total=auto.servers.reduce((n,s)=>n+s.seats,0);
  assert.equal(total,seats);
  assert.ok(auto.servers.every(s=>s.tableCount>0 && Math.abs(s.seats-total/auto.servers.length)<=8));
  const counterIds=auto.layout.objects.filter(o=>["bar-seat","bar-pair"].includes(o.definitionId))
    .flatMap(o=>o.definitionId==="bar-pair"?[o.id,o.id+"/2"]:[o.id]);
  const floor=stand().floorTables;
  const counter=floor.filter(t=>counterIds.includes(t.tableObjectId));
  assert.equal(counter.length,counterIds.length);
  assert.ok(counter.every(t=>t.serverId && !auto.servers.some(s=>s.id===t.serverId)));
  assert.deepEqual(floor.filter(t=>!counterIds.includes(t.tableObjectId)).map(t=>[t.tableObjectId,t.serverId]),
    auto.tables.map(t=>[t.tableObjectId,t.serverId]));
  const assignments=auto.tables.map(({tableObjectId,serverId})=>({tableObjectId,serverId}));
  const first=assignments[0];
  first.serverId=auto.servers.find(s=>s.id!==first.serverId).id;
  const input={shiftId,version:auto.version,assignments};
  assert.equal((await computer(worker,"unlock",{password})).sections.canEdit,false);
  await computer(worker,"assignSections",input,403);
  await computer(owner,"assignSections",{...input,shiftId:"other"},409);
  await computer(owner,"assignSections",{...input,assignments:assignments.slice(1)},400);
  await computer(owner,"assignSections",{...input,assignments:[first,...assignments.slice(0,-1)]},400);
  await computer(owner,"assignSections",{...input,assignments:[{...first,serverId:"visitor"},...assignments.slice(1)]},400);
  assert.deepEqual(await read(owner),auto);
  const saved=(await computer(owner,"assignSections",input)).sections;
  assert.ok(saved.manual && saved.version!==auto.version);
  assert.equal((await read(worker)).tables[0].serverId,first.serverId);
  assert.equal(stand().floorTables.find(t=>t.tableObjectId===first.tableObjectId).serverId,first.serverId);
  assert.deepEqual(stand().floorTables.filter(t=>counterIds.includes(t.tableObjectId)),counter);
  await computer(owner,"resetSections",input,409);
  await computer(worker,"resetSections",{shiftId,version:saved.version},403);
  db.prepare("UPDATE shift_presences SET role_id='manager' WHERE character_id=?").run(worker.account.characterId);
  const manager=await read(worker);
  assert.ok(manager.canEdit && manager.servers.length===saved.servers.length-1);
  assert.ok(!manager.manual && manager.tables.every(t=>t.serverId!==worker.account.characterId));
  await computer(worker,"resetSections",{shiftId,version:saved.version},409);
  const snapshot={shiftId,version:manager.version};
  const edits=manager.tables.map(({tableObjectId,serverId})=>({tableObjectId,serverId}));
  const edited=(await computer(worker,"assignSections",{...snapshot,assignments:edits})).sections;
  assert.ok(edited.manual);
  move(["range"]);
  await computer(worker,"resetSections",{shiftId,version:edited.version},403);
  move(["office-desk","manager-console"]);
  const reset=(await computer(worker,"resetSections",{shiftId,version:edited.version})).sections;
  assert.ok(!reset.manual);
  assert.deepEqual(reset.tables,manager.tables);
});

test("company computer keeps wage controls private and rechecks password, workstation, shift and session before spending",async t=>{
  const {db,live,id,owner,worker,request,computer,clockIn,move}=await setup(t);
  const opening=await computer(owner);
  assert.ok(opening.owner && opening.unlocked && !opening.configured && opening.supplierAvailable);
  assert.ok(opening.summary.seats>0 && opening.summary.tables>0 && opening.summary.buyoutCents>0);
  assert.ok(opening.wages.canEdit && !opening.wages.locked);
  const venue=live.getRestaurant(id);
  for(const key of ["rating","reviewRating","furnitureRating","attraction","inspectionWarningUntil"])
    assert.equal(opening.performance[key],venue[key]);
  assert.deepEqual(opening.performance.reviews,[]);
  const house="restaurants/"+id+"/";
  await request(owner,house+"wages",{rates:{server:1900}},200,"PUT");
  assert.equal((await computer(owner)).wages.rates.server,1900);
  await computer(owner,"setPassword",{password:"abc"},400);
  await computer(owner,"setPassword",{password,grants:["wages"]},400);
  const configured=await computer(owner,"setPassword",{password,grants:["purchasing"]});
  assert.deepEqual(configured.grants,["purchasing"]);
  assert.equal(db.prepare("SELECT length(password_hash) n FROM company_access").get().n,128);
  await computer(worker,"unlock",{password},403);
  const shift=clockIn();
  const locked=await computer(worker);
  assert.ok(!locked.unlocked && locked.configured && !locked.summary && !locked.equipment);
  await computer(worker,"setPassword",{password},403);
  await computer(worker,"unlock",{password:"wrong-pw"},403);
  const info=await computer(worker,"unlock",{password,grants:["equipment"]});
  assert.deepEqual(info.permissions,["purchasing"]);
  assert.ok(!info.wages.canEdit && info.wages.locked);
  assert.equal(info.opening.week,opening.opening.week);
  assert.equal(info.opening.recent,undefined);
  assert.equal(info.ledger,undefined);
  await request(worker,house+"wages",{rates:{server:7500}},403,"PUT");
  await request(owner,house+"wages",{rates:{server:2000}},409,"PUT");
  const delivery=(action,sku,status)=>request(worker,"restaurant/supplier",{restaurantId:id,action,sku},status);
  await delivery("buyTablets","",403);
  await delivery("send","",403);
  await delivery("buy","open-sign-00",200);
  await computer(worker,"repair",{objectId:info.equipment[0].objectId},403);
  const menu=await request(worker,house+"proteins");
  assert.ok(menu.eligible);
  const receipt=await request(worker,house+"proteins",{requestId:"pc-delivery",items:[{protein:"patty",portions:3}]});
  assert.ok(receipt.eligible && receipt.receipt);
  const second=login(db,{login:"employee",password:"Supply!1234"});
  assert.equal((await computer(second)).unlocked,false);
  assert.equal((await request(second,house+"proteins")).eligible,false);
  move(["pos-terminal"]);
  await computer(worker,"view",{},403);
  await delivery("view","",403);
  move(["office-desk","manager-console"]);
  await computer(worker,"lock");
  await delivery("view","",403);
  await computer(worker,"unlock",{password});
  t.mock.timers.tick(20*60000);
  assert.equal((await computer(worker)).unlocked,false);
  await computer(worker,"unlock",{password});
  await computer(owner,"setPassword",{password:"NewDoors!",grants:[]});
  await computer(worker,"unlock",{password},403);
  assert.equal((await computer(worker)).unlocked,false);
  await computer(worker,"unlock",{password:"NewDoors!"});
  live.leave(worker.account,shift);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM company_logins").get().n,0);
  await computer(worker,"view",{},403);
  await computer(owner,"clearPassword");
  assert.equal((await computer(owner)).configured,false);
});

test("equipment and dispatch grants spend company funds only for real installed items and fleet vehicles",async t=>{
  const {db,id,owner,worker,request,computer,clockIn}=await setup(t);
  const fleet=reg.supplies.find(item=>item.bay==="fleet").variants[0].key;
  db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku,bay) VALUES(?,?,'fleet')").run(id,fleet);
  await computer(owner,"setPassword",{password});
  clockIn();
  assert.deepEqual((await computer(worker,"unlock",{password})).permissions,[]);
  await computer(owner,"setGrants",{grants:["deliveries","equipment"]});
  assert.equal((await computer(worker)).unlocked,false);
  const pc=await computer(worker,"unlock",{password});
  const obj=pc.equipment.find(o=>o.upgrades.length);
  assert.ok(obj);
  const option=obj.upgrades[0],upgrade={objectId:obj.objectId,rank:option.rank,offerId:option.offerId,costCents:0};
  await computer(worker,"upgrade",{...upgrade,offerId:"expired"},409);
  await computer(worker,"upgrade",{...upgrade,objectId:"another-restaurant"},404);
  const installed=await computer(worker,"upgrade",upgrade);
  assert.equal(installed.summary.treasuryCents,pc.summary.treasuryCents-option.costCents);
  assert.equal(installed.equipment.find(o=>o.objectId===obj.objectId).rank,option.rank);
  assert.equal((await computer(owner)).ledger[0].amountCents,-option.costCents);
  await computer(worker,"upgrade",upgrade,409);
  db.prepare("UPDATE object_instances SET wear=50 WHERE id=?").run(obj.objectId);
  const quote=(await computer(worker)).equipment.find(o=>o.objectId===obj.objectId).repairCents;
  const repaired=await computer(worker,"repair",{objectId:obj.objectId});
  assert.ok(quote>0 && repaired.summary.treasuryCents===installed.summary.treasuryCents-quote);
  assert.equal(repaired.equipment.find(o=>o.objectId===obj.objectId).wear,0);
  const supplier=(action,status)=>request(worker,"restaurant/supplier",{restaurantId:id,action,sku:fleet,route:"lunch"},status);
  await supplier("store",403);
  assert.equal((await request(worker,"restaurants/"+id+"/proteins")).eligible,false);
  const job=await supplier("send");
  assert.equal(job.order.vehicle,fleet);
  await supplier("collect",409);
  t.mock.timers.tick(job.order.returnsAt-job.now);
  assert.equal((await supplier("collect")).cash,job.cash+job.order.payoutCents);
  db.prepare("UPDATE restaurants SET is_npc=1,owner_character_id=NULL WHERE id=?").run(id);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM company_access").get().n,0);
  const npc=await computer(worker);
  assert.ok(npc.npc && npc.unlocked && !npc.configured && !npc.permissions.length);
  await computer(worker,"upgrade",upgrade,403);
});

test("staff can use either office workstation and password retries are limited",async t=>{
  const {owner,worker,computer,clockIn,move}=await setup(t);
  await computer(owner,"setPassword",{password});
  clockIn();
  move(["office-desk"]);
  for(let i=0;i<5;i++)await computer(worker,"unlock",{password:"wrong-pw"},403);
  await computer(worker,"unlock",{password},429);
  t.mock.timers.tick(60000);
  move(["manager-console"]);
  assert.ok((await computer(worker,"unlock",{password})).unlocked);
  move(["office-desk"]);
  assert.ok((await computer(worker)).unlocked);
});

test("a POS cannot replace a missing office, even for a logged-in employee",async t=>{
  const {db,id,owner,worker,computer,request,clockIn,move}=await setup(t);
  await computer(owner,"setPassword",{password,grants:["purchasing"]});
  clockIn();
  assert.ok((await computer(worker,"unlock",{password})).unlocked);
  db.prepare("DELETE FROM object_instances WHERE restaurant_id=? AND definition_id IN ('office-desk','manager-console')").run(id);
  move(["pos-terminal"]);
  await computer(worker,"view",{},403);
  await computer(worker,"unlock",{password},403);
  await request(worker,"restaurant/supplier",{restaurantId:id,action:"view"},403);
  assert.equal((await request(worker,"restaurants/"+id+"/proteins")).eligible,false);
  assert.ok((await computer(owner)).owner,"owner retains access through the studio");
  db.prepare("UPDATE restaurants SET is_npc=1,owner_character_id=NULL WHERE id=?").run(id);
  await computer(worker,"view",{},403);
});

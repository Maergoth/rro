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
import {loadEmployeeRoster} from "../dist/server/employee-roster.js";
import {setNpcStaff} from "../dist/server/npc-staff.js";

const reg=loadContent();
const password="Doors!123";
async function setup(t,venue=null){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,2,3,18)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  const [owner,worker]=["owner","employee"].map(name=>signup(db,reg,{
    username:name,displayName:name,email:name+"@example.invalid",password:"Supply!1234"}));
  const {id,region_id}=venue?db.prepare("SELECT id,region_id FROM restaurants WHERE id=?").get(venue):
    db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width=40 LIMIT 1").get();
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

test("Food favorites follow the restaurant's current owner-designed logo and never a replacement tenant",async t=>{
  const {db,owner,worker,request,computer,clockIn,id}=await setup(t);
  const regionId=db.prepare("SELECT region_id FROM restaurants WHERE id=?").get(id).region_id;
  const food=(user,fields={},status=200)=>request(user,"character/phone",
    {action:"food",character:user.account.characterId,regionId,...fields},status);
  const find=async user=>(await food(user)).restaurants.find(r=>r.id===id);
  const favorite=(value,status=200)=>food(worker,{action:"food-favorite",restaurantId:id,favorite:value},status);
  await food(worker,{},403);
  for(const user of [owner,worker])db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,3,'{}')").run(user.account.characterId);
  await food(worker,{character:owner.account.characterId},409);
  await food(worker,{regionId:"nowhere"},400);
  await favorite("true",400);
  await food(worker,{action:"food-favorite",restaurantId:"missing",favorite:true},409);
  const first=await find(worker);
  assert.ok(first.address && first.name && first.regionId===regionId && !first.favorite);
  assert.deepEqual(first.logo,[]);
  for(let i=0;i<2;i++)assert.deepEqual(await favorite(true),{id,favorite:true});
  assert.equal((await find(worker)).favorite,true);
  assert.equal((await find(owner)).favorite,false);
  assert.deepEqual((await computer(owner)).logo,{layers:[],revision:0});
  const disk={shape:"circle",x:50,y:50,width:92,height:92,angle:0,color:"de5c42"};
  const star={...disk,shape:"star",angle:359,width:65,height:60,color:"ffe1bb"};
  const layers=[disk,star],save=(fields,status)=>computer(owner,"setLogo",{revision:0,layers,...fields},status);
  for(const invalid of [[],null,[null],Array(13).fill(disk),...[
    {shape:"image"},{x:"50"},{y:101},{x:0.8},{width:0},{height:-1},{color:"#000"},{color:"FFFFFF00"},{angle:360},{payload:"svg"}
  ].map(fields=>[{...disk,...fields}])])await save({layers:invalid},400);
  for(let i=0;i<2;i++)assert.deepEqual((await save({})).logo,{revision:1,layers});
  await save({layers:[star]},409);
  assert.deepEqual((await find(worker)).logo,layers);
  await save({revision:1,layers:[star,disk]});
  assert.deepEqual((await find(worker)).logo,[star,disk]);
  for(let i=0;i<2;i++)await favorite(false);
  assert.equal((await find(worker)).favorite,false);
  await favorite(true);
  await computer(owner,"setPassword",{password,grants:["purchasing"]});
  clockIn();
  await computer(worker,"unlock",{password});
  await computer(worker,"setLogo",{layers,revision:2,owner:true},403);
  assert.deepEqual((await computer(owner)).logo,{layers:[star,disk],revision:2});
  db.prepare("UPDATE restaurants SET status='failed' WHERE id=?").run(id);
  assert.equal(await find(worker),undefined);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM favorite_restaurants WHERE restaurant_id=?").get(id).n,0);
  await favorite(true,409);
  await save({revision:2},403);
});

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

function employeeOffer(board,roleId,slotIndex,rarity){
  const position=board.slots.find(row=>row.roleId===roleId && row.slotIndex===slotIndex);
  const person=board.candidates.find(row=>row.rarity===rarity);
  return {roleId,slotIndex,revision:position.revision,candidateId:person.id,feeCents:person.feeCents};
}

test("the office hires a named NPC for a specific job, debits the treasury once and keeps relief policy independent",async t=>{
  const {db,id,owner,worker,computer}=await setup(t);
  setNpcStaff(db,id,owner.account.characterId,{enabled:false});
  const original=await computer(owner),board=original.hiring;
  assert.ok(board.canEdit && !board.inShift && !original.npcStaff.enabled);
  assert.deepEqual((await computer(owner)).hiring,board);
  assert.equal(board.slots.filter(p=>p.roleId==="server").length,2);
  assert.equal(board.slots.filter(p=>p.roleId==="manager").length,0);
  assert.equal(board.slots.filter(p=>p.roleId==="bartender").length,original.wages.barWells);
  assert.equal(new Set(board.candidates.map(p=>p.name)).size,board.candidates.length);
  const fees=new Map();
  for(const p of board.candidates){
    fees.set(p.rarity,p.feeCents);
    for(const key of ["stamina","dexterity","charisma","intelligence"])
      assert.ok(Number.isInteger(p[key]) && p[key]>=1 && p[key]<=10);
    assert.equal(p.rarity==="epic",["sun","wave","star"].includes(p.symbol));
    assert.equal(p.rarity==="legendary",["marathon","quick","grace","adapt"].includes(p.legend));
  }
  assert.deepEqual([...fees.keys()],["common","uncommon","rare","epic","legendary"]);
  assert.ok([...fees.values()].every((fee,i,a)=>fee>(a[i-1]??0)));
  const epic=board.candidates.filter(c=>c.rarity==="epic");
  assert.equal(epic.length,2);
  assert.equal(epic[0].symbol,epic[1].symbol);
  const offer=employeeOffer(board,"server",1,"epic");
  const hire=(edits,status=409)=>computer(owner,"hireEmployee",{...offer,...edits},status);
  await computer(worker,"hireEmployee",offer,403);
  await hire({roleId:"__proto__"},400);
  await hire({slotIndex:"0"},400);
  await hire({roleId:"manager"},400);
  await hire({slotIndex:2});
  await hire({roleId:"bartender",slotIndex:original.wages.barWells});
  await hire({candidateId:"forged"});
  await hire({feeCents:1});
  assert.equal((await computer(owner)).summary.treasuryCents,original.summary.treasuryCents);
  const result=await hire({dexterity:999,legend:"grace",symbol:"cheat",name:"forged"},200);
  assert.equal(result.npcStaff.enabled,false);
  assert.equal(result.summary.treasuryCents,original.summary.treasuryCents-offer.feeCents);
  assert.equal(result.hiring.candidates.length,board.candidates.length-1);
  assert.equal(result.hiring.candidates.some(c=>c.id===offer.candidateId),false);
  const roster=loadEmployeeRoster(db,id),{feeCents,...signed}=epic[0];
  assert.equal(roster.size,1);
  assert.deepEqual(roster.get("server/1"),signed);
  await hire({});
  await hire({slotIndex:0});
  assert.equal(db.prepare("SELECT SUM(amount_cents) amt FROM ledger_entries WHERE restaurant_id=? AND category='npc-hiring'").get(id).amt,-feeCents);
  db.prepare("UPDATE restaurants SET treasury_cents=1 WHERE id=?").run(id);
  const replacement=employeeOffer(result.hiring,"server",1,"legendary");
  await computer(owner,"hireEmployee",replacement,409);
  assert.deepEqual(loadEmployeeRoster(db,id),roster);
  db.prepare("UPDATE restaurants SET treasury_cents=2000000 WHERE id=?").run(id);
  t.mock.timers.tick(24*3600000);
  await computer(owner,"hireEmployee",replacement,409);
  const tomorrow=await computer(owner);
  assert.notEqual(tomorrow.hiring.candidates[0].id,board.candidates[0].id);
  assert.deepEqual(loadEmployeeRoster(db,id),roster);
  db.prepare("UPDATE restaurants SET is_npc=1,owner_character_id=NULL WHERE id=?").run(id);
  assert.equal(loadEmployeeRoster(db,id).size,0);
  await computer(owner,"dismissEmployee",replacement,403);
});

test("only authorized managers at the workstation can replace or dismiss and current shifts keep their original contracts",async t=>{
  const {db,id,owner,worker,computer,clockIn,move}=await setup(t);
  const first=employeeOffer((await computer(owner)).hiring,"cook",0,"rare");
  const signed=await computer(owner,"hireEmployee",first);
  const initial=loadEmployeeRoster(db,id);
  const offer=employeeOffer(signed.hiring,"cook",0,"legendary");
  await computer(owner,"setPassword",{password,grants:[]});
  const shift=clockIn();
  assert.equal((await computer(worker,"unlock",{password})).hiring,undefined);
  await computer(worker,"hireEmployee",offer,403);
  db.prepare("UPDATE shift_presences SET role_id='manager' WHERE character_id=?").run(worker.account.characterId);
  assert.equal((await computer(worker)).hiring.canEdit,false);
  await computer(worker,"hireEmployee",offer,403);
  await computer(owner,"setGrants",{grants:["purchasing"]});
  await computer(worker,"hireEmployee",offer,403);
  assert.equal((await computer(worker,"unlock",{password})).hiring.canEdit,true);
  move(["pos-terminal"]);
  await computer(worker,"hireEmployee",offer,403);
  move(["manager-console"]);
  const result=await computer(worker,"hireEmployee",offer);
  assert.ok(result.hiring.inShift);
  assert.equal(result.summary.treasuryCents,signed.summary.treasuryCents-offer.feeCents);
  assert.deepEqual(loadEmployeeRoster(db,id,shift),initial);
  assert.equal(loadEmployeeRoster(db,id,"future").get("cook/0").id,offer.candidateId);
  await computer(owner,"dismissEmployee",offer,409);
  const changed=result.hiring.slots.find(s=>s.roleId==="cook" && s.slotIndex===0);
  assert.equal(changed.thisShift,initial.get("cook/0").name);
  const cancel={roleId:"cook",slotIndex:0,revision:changed.revision};
  const dismissed=await computer(worker,"dismissEmployee",cancel);
  assert.equal(dismissed.summary.treasuryCents,result.summary.treasuryCents);
  assert.deepEqual(loadEmployeeRoster(db,id,shift),initial);
  assert.equal(loadEmployeeRoster(db,id,"future").size,0);
  await computer(worker,"dismissEmployee",cancel,409);
  const newlyHired=employeeOffer(dismissed.hiring,"chef",0,"epic");
  await computer(worker,"hireEmployee",newlyHired);
  assert.deepEqual(loadEmployeeRoster(db,id,shift),initial);
  assert.equal(loadEmployeeRoster(db,id,"future").get("chef/0").id,newlyHired.candidateId);
  const logins=await computer(worker,"lock");
  assert.equal(logins.hiring,undefined);
  await computer(worker,"dismissEmployee",cancel,403);
});

test("a closed well keeps the bartender contract visible and dismissible without selling another inactive position",async t=>{
  const {db,id,owner,computer}=await setup(t,"rr-harbor-light");
  const board=(await computer(owner)).hiring;
  const offer=employeeOffer(board,"bartender",0,"uncommon");
  const signed=await computer(owner,"hireEmployee",offer);
  const employee=loadEmployeeRoster(db,id).get("bartender/0");
  assert.equal(employee.id,offer.candidateId);
  const wear=db.prepare("UPDATE object_instances SET wear=? WHERE restaurant_id=? AND definition_id='bar-well'");
  wear.run(100,id);
  const closed=await computer(owner);
  assert.equal(closed.wages.barWells,0);
  const role=closed.hiring.slots.find(s=>s.roleId==="bartender");
  assert.ok(!role.available && role.employee.id===employee.id);
  const replacement=employeeOffer(closed.hiring,"bartender",0,"legendary");
  await computer(owner,"hireEmployee",replacement,409);
  wear.run(0,id);
  const ready=(await computer(owner)).hiring.slots.find(s=>s.roleId==="bartender");
  assert.ok(ready.available && ready.employee.id===employee.id);
  wear.run(100,id);
  const ended=await computer(owner,"dismissEmployee",replacement);
  assert.equal(ended.hiring.slots.some(s=>s.roleId==="bartender"),false);
  assert.equal(ended.summary.treasuryCents,signed.summary.treasuryCents);
  assert.equal(loadEmployeeRoster(db,id).size,0);
});

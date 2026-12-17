import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {manageCrew,getCrew} from "../dist/server/crew.js";
import {meetCrew} from "./meet-crew.mjs";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {npcStaffEnabled,npcStaffSettings,setNpcStaff} from "../dist/server/npc-staff.js";
import {PREP_MS} from "../dist/server/shift-prep.js";

const reg=loadContent();
function create(db){
  const user=username=>signup(db,reg,{username,displayName:username,email:username+"@example.invalid",password:randomUUID()+"9A"});
  const owner=user("OpenKitchen"),manager=user("RoomLead");
  const house=foundRestaurant(db,reg,owner.account,{name:"Open Kitchen",regionId:"us-mid-atlantic",finance:true}).id;
  const npc=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND status='active' LIMIT 1").get().id;
  return {owner,manager,house,npc};
}

test("only the proprietor can choose NPC backup, with the same setting at the solo and crew screens",async t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true);
  const server=createHttpServer(db,reg,live);
  t.after(()=>{server.close();live.stop();db.close();});
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const {owner,manager,house,npc}=create(db);
  const request=async(who,body,status=200,id=house)=>{
    const url="http://127.0.0.1:"+server.address().port+"/v1/restaurants/"+id+"/npc-staff";
    const response=await fetch(url,{method:body?"PUT":"GET",body:JSON.stringify(body),
      headers:{"Content-Type":"application/json",Authorization:"Bearer "+who.sessionToken}});
    const result=await response.json();
    assert.equal(response.status,status,JSON.stringify(result));
    return result;
  };
  assert.deepEqual(await request(owner),{enabled:true,locked:false});
  assert.deepEqual(await request(owner,undefined,200,npc),{enabled:true,locked:true});
  await request(owner,{enabled:false},403,npc);
  await request(owner,{enabled:"false"},400);
  await request(manager,{enabled:false},403);
  const off=await request(owner,{enabled:false});
  assert.deepEqual(off,{enabled:false,locked:false});
  assert.deepEqual(getCrew(db,reg,owner.account.characterId).ownerStaff,off);
  const crew=manageCrew(db,reg,owner.account.characterId,{action:"create"});
  assert.deepEqual(crew.house.staffing,off);
  assert.deepEqual(crew.ownerStaff,off);
  meetCrew(db,reg,owner.account.characterId,manager.account.characterId);
  const member=manageCrew(db,reg,manager.account.characterId,{action:"ready",house,roleId:"manager"});
  assert.deepEqual(member.house.staffing,off);
  const shift=live.openShift(house,owner.account);
  live.join(owner.account,shift.id,{kind:"employee",roleId:"cook"});
  live.join(manager.account,shift.id,{kind:"employee",roleId:"manager"});
  await request(manager,{enabled:true},403);
  const version=()=>db.prepare("SELECT version FROM service_shifts WHERE id=?").get(shift.id).version;
  const first=version();
  assert.deepEqual(await request(owner,{enabled:true}),{enabled:true,locked:false});
  assert.equal(version(),first+1);
  await request(owner,{enabled:true});
  assert.equal(version(),first+1,"a request retry has no effect");
  t.mock.timers.tick(PREP_MS-1);
  await request(owner,{enabled:false});
  t.mock.timers.tick(1);
  assert.deepEqual(await request(owner),{enabled:false,locked:true});
  await request(owner,{enabled:true},409);
  live.advancePrep(Date.now());
  await request(owner,{enabled:true},409);
  assert.equal(npcStaffEnabled(db,house),false);
  live.closeShift(shift.id);
  assert.deepEqual(await request(owner),off);
  assert.equal((await request(owner,{enabled:true})).enabled,true);
});

test("legacy restaurants start staffed and the owner's decision survives reopening the database",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-staff-")),path=join(dir,"disposable.sqlite");
  let db=createDatabase(path,reg);
  t.after(()=>{if(db?.isOpen)db.close();rmSync(dir,{recursive:true,force:true});});
  const {owner,house,npc}=create(db);
  db.exec("ALTER TABLE restaurants DROP COLUMN npc_staff");
  db.close();
  db=createDatabase(path,reg);
  assert.equal(npcStaffEnabled(db,house),true);
  setNpcStaff(db,house,owner.account.characterId,{enabled:false});
  db.prepare("UPDATE restaurants SET npc_staff=0 WHERE id=?").run(npc);
  db.close();
  db=createDatabase(path,reg);
  assert.deepEqual(npcStaffSettings(db,house),{enabled:false,locked:false});
  assert.equal(npcStaffEnabled(db,house),false);
  assert.deepEqual(npcStaffSettings(db,npc),{enabled:true,locked:true});
  assert.equal(npcStaffEnabled(db,npc),true);
});

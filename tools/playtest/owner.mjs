// Fresh, isolated house. Keep the meal, stock and clock fixed so only the
// decision about the last seating changes. NPC staff handle table service.
import assert from "node:assert/strict";
import {mock} from "node:test";
import {randomUUID} from "node:crypto";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {signup} from "../../dist/server/auth.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {orderProteins} from "../../dist/server/protein-stock.js";
import {setMenu} from "../../dist/server/menu.js";
import {train} from "../../dist/server/training.js";

const minutes=Number(process.argv[2]??0);
assert.ok([0,2,5].includes(minutes));
mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,22)});
const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true);
try{
  const {account}=signup(db,reg,{username:"EveningOwner",email:"owner@example.invalid",displayName:"Annie",password:randomUUID()+"9A"});
  const me=account.characterId;
  train(db,reg,me,{starter:true,points:1,skills:[reg.roleById.get("manager").skills[4].id],
    strengths:["intellect","charisma","stamina","dexterity","luck"]});
  const house=foundRestaurant(db,reg,account,{name:"Round Table",regionId:"us-mid-atlantic",finance:true}).id;
  const treasury=()=>Number(db.prepare("SELECT treasury_cents amount FROM restaurants WHERE id=?").get(house).amount);
  const start=treasury();
  setMenu(db,house,me,{mains:["house"],drinks:["soda"],bulk:false,pricing:"standard"});
  const shift=live.openShift(house,account,1);
  const shiftId=shift.id;
  const duty="manager";
  live.join(account,shiftId,{kind:"employee",roleId:duty});
  const deed=db.prepare("SELECT c.name AS holder,c.active_role_id AS job FROM restaurants r JOIN characters c ON r.id=? AND c.id=r.owner_character_id").get(house);
  assert.equal(deed.job,duty);
  const read=()=>live.view(live.snapshot(shiftId),me);
  const command=(type,payload)=>live.handleCommand(account,{id:randomUUID(),type,shiftId,payload});
  const purchase=orderProteins(db,house,me,{requestId:randomUUID(),firstOrder:true,items:[{protein:"patty",portions:25}]});
  assert.equal(start-treasury(),purchase.receipt.totalCents);
  if(minutes)command("shift.seating",{lastSeatingMinutes:minutes});
  const samples=[];
  let pausedAt=0;
  for(let t=0;t<=4100;t++){
    if(t%20===0){
      const view=read();
      if(view.shift.state==="closed")break;
      if(view.shift.state==="closing"){
        if(view.presences.some(p=>p.characterId===me))live.leave(account,shiftId);
      }else{
        live.heartbeat(account,shiftId);
        if(view.shift.seatingLimit===0 && !pausedAt)pausedAt=t;
        if(t%600===0 || pausedAt===t)samples.push({t,tables:view.parties.length,covers:view.balance.covers,
          result:view.balance.serviceCents/100,cashAfter:view.balance.cashAfterCents/100});
        assert.ok(!view.tasks.some(t=>t.activityId==="owner-cash-runway"),"no opening quiz");
      }
    }
    mock.timers.tick(1000);
    live.tick();
  }
  assert.equal(read().shift.state,"closed");
  const cutoff=shift.seatingLeadMinutes+minutes;
  assert.equal(pausedAt,3600-cutoff*60);
  const lastAdmission=db.prepare("SELECT MAX(created_at) last FROM parties WHERE service_shift_id=?").get(shiftId).last;
  assert.ok(lastAdmission<shift.closesAt-cutoff*60000);
  const tables=db.prepare("SELECT state,COUNT(*) n,SUM(size) covers FROM parties WHERE service_shift_id=? GROUP BY state").all(shiftId);
  const xp=db.prepare("SELECT xp FROM characters WHERE id=?").get(me).xp;
  const loot=db.prepare("SELECT COUNT(*) n FROM shift_loot WHERE shift_id=? AND character_id=?").get(shiftId,me).n;
  console.log(JSON.stringify({deed,minutes,pausedAt,samples,tables,xp,loot,cashChange:(treasury()-start)/100}));
  assert.equal(loot,0,"setting the pace does not earn loot");
  assert.equal(xp,0,"setting a seating policy grants no personal XP");
  assert.equal(db.prepare("SELECT 1 FROM role_progress WHERE character_id=? AND role_id='owner'").get(me),undefined);
}finally{
  live.stop();
  db.close();
  mock.timers.reset();
}

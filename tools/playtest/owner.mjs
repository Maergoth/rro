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
  train(db,reg,me,{starter:true,points:1,skills:[reg.roleById.get("owner").skills[4].id],
    strengths:["intellect","charisma","stamina","dexterity","luck"]});
  const house=foundRestaurant(db,reg,account,{name:"Round Table",regionId:"us-mid-atlantic",finance:true}).id;
  const treasury=()=>Number(db.prepare("SELECT treasury_cents amount FROM restaurants WHERE id=?").get(house).amount);
  const start=treasury();
  setMenu(db,house,me,{mains:["house"],drinks:["soda"],bulk:false,pricing:"standard"});
  const shift=live.openShift(house,account,1);
  const shiftId=shift.id;
  live.join(account,shiftId,{kind:"employee",roleId:"owner"});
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
  const xp=db.prepare("SELECT xp FROM action_progress WHERE character_id=? AND node='owner/fundamentals'").get(me)?.xp??0;
  const loot=db.prepare("SELECT COUNT(*) n FROM shift_loot WHERE shift_id=? AND character_id=?").get(shiftId,me).n;
  console.log(JSON.stringify({minutes,pausedAt,samples,tables,xp,loot,cashChange:(treasury()-start)/100}));
  assert.equal(loot,0,"setting the pace does not earn loot");
  // Actual party sizes and extra courses change the result. The debt
  // payment is after the service milestone, stock was prepaid at opening.
  const principal=-Number(db.prepare("SELECT amount_cents FROM ledger_entries WHERE reference_id=? AND category='loan-payment'").get(shiftId)?.amount_cents??0);
  const earned=treasury()-start+principal>0?10:0;
  assert.equal(xp,earned,"pay the owner milestone exactly once on profitable service");
  assert.equal(db.prepare("SELECT xp FROM role_progress WHERE character_id=? AND role_id='owner'").get(me)?.xp??0,earned);
  assert.equal(db.prepare("SELECT xp FROM characters WHERE id=?").get(me).xp,earned?11:0);
}finally{
  live.stop();
  db.close();
  mock.timers.reset();
}

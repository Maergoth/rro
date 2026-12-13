import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {nextReputation} from "../dist/server/guest-experience.js";
import {arriveGuests} from "../dist/server/guest-standards.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {setMenu} from "../dist/server/menu.js";
import {drawerStock,orderProteins} from "../dist/server/protein-stock.js";
import {useStation} from "../dist/server/sanitation.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent();

// One table at a time. Fix the NPC performance roll and arrival profile so
// the same kitchen and menu can be compared without waiting for a rare draw.
function restaurant(t,performance=.96){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  t.mock.method(Math,"random",()=>performance);
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"CafeLead",displayName:"CafeLead",email:"lead@example.invalid",password:randomUUID()});
  const house=foundRestaurant(db,reg,account,{name:"Three Tables",regionId:"us-mid-atlantic",finance:true}).id;
  const me=account.characterId;
  setMenu(db,house,me,{mains:["house"],drinks:["soda"],bulk:false,pricing:"standard"});
  const shiftId=live.openShift(house,account,1).id;
  live.join(account,shiftId,{kind:"employee",roleId:"owner"});
  orderProteins(db,house,me,{requestId:randomUUID(),firstOrder:true,items:[{protein:"patty",portions:25}]});
  db.prepare("INSERT INTO sanitation_visits(shift_id,hour,due_at) VALUES(?,0,NULL)").run(shiftId);
  const send=(type,payload)=>live.handleCommand(account,{id:randomUUID(),shiftId,type,payload});
  const pace=limit=>send("shift.seating",{limit});
  const tick=(ms=1000)=>{t.mock.timers.tick(ms);live.heartbeat(account,shiftId);live.tick()};
  const read=()=>live.snapshot(shiftId);
  const portions=()=>drawerStock(db,house).reduce((n,x)=>n+x.portions,0);
  const status=()=>db.prepare("SELECT rating,sanitation,friend_bonus_bp bonus FROM restaurants WHERE id=?").get(house);
  pace(0);
  tick(PREP_MS);
  assert.equal(read().parties.length,0);

  function seat(kind){
    pace(8);
    const id=live.createParty(shiftId,"npc",null,2);
    assert.ok(id);
    pace(0);
    db.prepare("UPDATE parties SET special_guest=?,traits_json=? WHERE id=?").run(kind,'["high-touch"]',id);
    db.prepare("DELETE FROM guest_standards WHERE party_id=?").run(id);
    arriveGuests(db,id,2,1500);
    db.prepare("UPDATE guest_standards SET standards=50,attention_roll=99 WHERE party_id=?").run(id);
    return id;
  }

  // Cover the host for a rushed, incorrect reset. The score must be low
  // enough to exercise the actual spill path before the table departs.
  function missReset(task){
    const taskId=task.id;
    send("task.claim",{taskId,visual:true});
    for(let phase=0;phase<task.phaseCount;phase++){
      const step=read().tasks.find(row=>row.id===taskId);
      const answer=visualAnswer(step.challenge);
      const inputs=phase===0?answer.map(value=>(value+1)%5):answer;
      const result=send("task.action",{taskId,phase,action:step.phase.actions[phase===0?1:0],inputs});
      if(phase===0){
        assert.equal(result.success,false);
        assert.ok(result.score<=55 && !result.completed);
      }
    }
  }

  function meal(kind,mistake=false){
    const before=status(),stock=portions(),id=seat(kind),initial=read();
    const party=initial.parties.find(p=>p.id===id);
    assert.equal(party.specialGuest,kind);
    const phases=new Set();
    let drinks=false,plated=false,missed=false,incoming=0,low=before.sanitation;
    for(let second=0;second<240;second++){
      const state=read();
      const row=state.parties.find(p=>p.id===id);
      if(!row)break;
      assert.deepEqual(state.specialReviews,initial.specialReviews,"no review before departure");
      phases.add(row.servicePhase);
      drinks||=row.drinksServed;
      plated||=row.platesOnTable>0;
      incoming=Math.max(incoming,state.cleanup.incoming??0);
      low=Math.min(low,state.restaurant.sanitation);
      const reset=state.tasks.find(t=>t.partyId===id && t.activityId==="host-busser-reset-sequence");
      if(reset && mistake){
        missReset(reset);
        missed=true;
        break;
      }
      tick();
    }
    assert.equal(missed,mistake);
    const after=read();
    assert.ok(!after.parties.some(p=>p.id===id),"party completed service");
    assert.ok(drinks && plated,"friends and critics both get drinks and visible plates");
    for(const phase of ["cook-heat-control","chef-plate-inspection","server-split-payment","host-busser-reset-sequence"])
      assert.ok(phases.has(phase),phase);
    assert.equal(stock-portions(),2,"the original dish and the requested extra both use stock");
    const table=db.prepare("SELECT * FROM parties WHERE id=?").get(id);
    assert.equal(table.state,"departed");
    assert.equal(table.unbussed_covers,0);
    const entries=db.prepare("SELECT rating,summary,dimensions_json,created_at FROM restaurant_reviews WHERE party_id=?").all(id);
    assert.equal(entries.length,1);
    const {rating,summary,dimensions_json,created_at:at}=entries[0];
    assert.equal(at,table.departed_at);
    if(kind==="regular")assert.deepEqual(after.specialReviews,initial.specialReviews);
    else assert.deepEqual({...after.specialReviews[0]},{kind,label:party.tableLabel,rating,summary,at});
    const result=status();
    assert.equal(after.restaurant.reviewRating,result.rating);
    const owner=live.view(after,me);
    assert.deepEqual(owner.specialReviews,after.specialReviews);
    assert.equal(owner.balance.covers,2*db.prepare("SELECT COUNT(*) n FROM parties WHERE service_shift_id=? AND departed_at IS NOT NULL").get(shiftId).n);
    assert.ok(owner.balance.salesCents>0);
    assert.ok(live.getRestaurant(house).reviews.some(r=>r.summary===summary && r.rating===rating));
    const incidents=db.prepare("SELECT COUNT(*) n FROM incidents WHERE party_id=?").get(id).n;
    if(process.env.RRO_VISIT_TRACE)t.diagnostic(JSON.stringify({kind,mistake,performance,rating,before,result,low,incoming,
      incidents,summary,seconds:(at-table.created_at)/1000,food:JSON.parse(dimensions_json).food,paid:owner.balance.covers}));
    return {rating,summary,dimensions:JSON.parse(dimensions_json),before,result,low,incoming,incidents,after};
  }
  return {db,live,house,shiftId,meal,read};
}

test("a friend's whole meal and extra plate leave no dirt, despite the same risky reset that spills at a regular table",t=>{
  const {db,live,house,shiftId,meal}=restaurant(t);
  // Leave the host stand exactly one arrival away from a visible mess.
  useStation(db,house,"host",live.offerWipe(shiftId),41);
  const friend=meal("friend",true);
  assert.equal(friend.incidents,0);
  assert.equal(friend.incoming,0);
  assert.equal(friend.low,friend.before.sanitation);
  assert.equal(friend.result.sanitation,friend.before.sanitation);
  assert.equal(friend.result.bonus,friend.before.bonus);
  assert.equal(friend.result.rating,nextReputation(friend.before.rating,friend.rating));
  assert.ok(friend.rating>=4.5);
  assert.match(friend.summary,/spotless/);
  const soil=db.prepare("SELECT station,uses FROM station_soil WHERE restaurant_id=?").all(house);
  assert.deepEqual(soil.map(row=>[row.station,row.uses]),[["host",41]]);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_tasks WHERE service_shift_id=? AND owner_role_id='dishwasher'").get(shiftId).n,0);
  const regular=meal("regular",true);
  assert.equal(regular.incidents,1);
  assert.ok(regular.low<regular.before.sanitation && regular.incoming>0);
  assert.ok(regular.rating<friend.rating);
  assert.equal(regular.after.specialReviews.length,1);
});

test("a favorable critic's complete dinner lifts the restaurant beyond an ordinary review, with the latest two specials visible",t=>{
  const {meal,read}=restaurant(t);
  const regular=meal("regular");
  assert.equal(regular.result.rating,nextReputation(regular.before.rating,regular.rating));
  const critic=meal("critic");
  assert.ok(critic.rating>=4.2);
  assert.match(critic.summary,/Food .*Rating \+/);
  assert.ok(critic.result.rating>nextReputation(critic.before.rating,critic.rating));
  assert.ok(critic.incoming>0);
  const friend=meal("friend");
  assert.deepEqual(friend.after.specialReviews.map(r=>r.kind),["friend","critic"]);
  const next=meal("critic");
  assert.deepEqual(read().specialReviews.map(r=>r.at),[next.after.specialReviews[0].at,friend.after.specialReviews[0].at]);
});

test("a weaker meal earns a real critic review without the favorable write-up bonus",t=>{
  const {meal}=restaurant(t,.03);
  const critic=meal("critic");
  assert.ok(critic.rating<4.2);
  assert.ok(critic.dimensions.food<4);
  assert.equal(critic.result.rating,nextReputation(critic.before.rating,critic.rating));
});

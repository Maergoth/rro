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
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,18)});
  t.mock.method(Math,"random",()=>performance);
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"CafeLead",displayName:"CafeLead",email:"lead@example.invalid",password:randomUUID()});
  const house=foundRestaurant(db,reg,account,{name:"Three Tables",regionId:"us-mid-atlantic",finance:true}).id;
  const me=account.characterId;
  setMenu(db,house,me,{mains:["house"],drinks:["soda"],bulk:false,pricing:"standard"});
  const shiftId=live.openShift(house,account,1,4).id;
  live.join(account,shiftId,{kind:"employee",roleId:"manager"});
  // Control skill as well as timing luck. The restaurant ID otherwise draws
  // a different crew each run and a novice team may disappoint the critic.
  for(const worker of live.coworkers.crews.get(shiftId).values())worker.level=performance>.5?5:1;
  orderProteins(db,house,me,{requestId:randomUUID(),firstOrder:true,items:[{protein:"patty",portions:25}]});
  for(let h=0;h<4;h++)db.prepare("INSERT INTO sanitation_visits(shift_id,hour,due_at) VALUES(?,?,NULL)").run(shiftId,h);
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
    // Compare identical meals. A random drink refill can replace the
    // spontaneous extra plate, so reserve this run for the high-touch call.
    db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan.refill','','$.plan.starter','','$.plan.dessert','') WHERE party_id=?").run(id);
    db.prepare("DELETE FROM guest_standards WHERE party_id=?").run(id);
    arriveGuests(db,id,2,1500);
    db.prepare("UPDATE guest_standards SET standards=50,attention_roll=99 WHERE party_id=?").run(id);
    return id;
  }

  function meal(kind,mistake=false){
    const before=status(),stock=portions(),id=seat(kind),initial=read();
    const party=initial.parties.find(p=>p.id===id);
    const visible=kind==="friend"?"friend":"regular";
    assert.equal(party.specialGuest,visible,"the host sees only regular diners and known friends");
    const prior=live.getRestaurant(house).reviews;
    const privateVisit=(frame,where)=>{
      // A previous critic can still be in the two most recent reviews, even
      // at this same table. Nothing else should identify the current one.
      const {specialReviews,...service}=frame;
      assert.deepEqual(specialReviews,initial.specialReviews,"no review before departure");
      const seated=service.parties.find(p=>p.id===id);
      assert.equal(seated.specialGuest,visible,where);
      assert.equal(seated.tableLabel,party.tableLabel);
      assert.ok(!/critic(?!al)|special_guest/i.test(JSON.stringify(service)),where+" exposed the visit");
    };
    const phases=new Set();
    let drinks=false,plated=false,missed=false,incoming=0,low=before.sanitation;
    const start=Date.now();
    while(Date.now()-start<3600000){
      const state=read();
      const row=state.parties.find(p=>p.id===id);
      if(!row)break;
      privateVisit(state,"live snapshot at "+row.servicePhase);
      if(!phases.has(row.servicePhase)){
        privateVisit(live.view(state,me),"employee tickets at "+row.servicePhase);
        privateVisit(live.view(state,"observer"),"spectator at "+row.servicePhase);
        assert.deepEqual(live.getRestaurant(house).reviews,prior,"no early storefront review");
        if(row.servicePhase==="server-split-payment"){
          assert.ok(state.tasks.some(task=>task.partyId===id && task.activityId===row.servicePhase));
          const listing=live.listRestaurants("us-mid-atlantic").find(r=>r.id===house);
          assert.equal(listing.reviewCount,prior.length);
          assert.ok(!/critic(?!al)|special_guest/i.test(JSON.stringify(listing)),"district listing exposed the visit");
          live.leave(account,shiftId);
          const restored=live.join(account,shiftId,{kind:"employee",roleId:"manager"}).snapshot;
          privateVisit(restored,"rejoining at payment");
          assert.equal(restored.parties.find(p=>p.id===id).servicePhase,row.servicePhase);
          assert.equal(db.prepare("SELECT special_guest FROM parties WHERE id=?").get(id).special_guest,kind);
        }
      }
      phases.add(row.servicePhase);
      drinks||=row.drinksServed;
      plated||=row.platesOnTable>0;
      incoming=Math.max(incoming,state.cleanup.incoming??0);
      low=Math.min(low,state.restaurant.sanitation);
      const reset=state.tasks.find(t=>t.partyId===id && t.activityId==="host-busser-reset-sequence");
      if(reset && mistake){
        send("task.claim",{taskId:reset.id,visual:true});
        // A one-stroke reset has no mid-phase failure. Exercise the same
        // spill guard for both kinds of table while the worker is present.
        live.maybeCreateIncident(shiftId,id,reset.id,"process",42);
        missed=true;
        const step=read().tasks.find(t=>t.id===reset.id);
        assert.equal(step.phaseCount,1);
        assert.equal(step.challenge.turnover.spotless,kind==="friend");
        if(kind==="friend")assert.equal(step.challenge.turnover.covers,0);
        const result=send("task.action",{taskId:reset.id,phase:0,inputs:visualAnswer(step.challenge)});
        assert.ok(result.completed && result.success);
        break;
      }
      const wait=db.prepare(`SELECT min(created_at) wake FROM service_tasks
        WHERE party_id=? AND state IN ('dining','open','claimed')`).get(id).wake;
      tick(Math.max(1000,Number(wait)-Date.now()));
    }
    assert.equal(missed,mistake,"reset after "+[...phases].join(" → "));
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
    assert.deepEqual(live.view(after,me).specialReviews,after.specialReviews,"the employee sees the review on departure");
    t.mock.timers.tick(5001); // Lead projections may cache paid covers for five seconds.
    const owner=live.view(read(),me);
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

test("a friend's meal and extra plate leave no dirt and suppress a simulated turnover spill",t=>{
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

test("a critic stays anonymous through payment and reconnect, then the published review lifts the restaurant",t=>{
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

import test from "node:test";
import assert from "node:assert/strict";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {assessAction,matchPercent} from "../dist/server/work-assessment.js";

test("completed actions report observed match separately from skill-adjusted scores",()=>{
  const success={success:true,outcome:"On target"};
  assert.equal(matchPercent({kind:"sear",target:2000},[1900],success),95);
  assert.equal(matchPercent({kind:"pour",target:1000},[1000],success),100);
  assert.equal(matchPercent({kind:"prep"},[],{...success,accuracy:95,coverage:65}),62);
  assert.equal(matchPercent({kind:"rack",sequence:[1,2,3]},[1,0,3],success),67);
  assert.equal(matchPercent({kind:"order",sequence:[],target:2},[2],{success:false,outcome:"Time expired"}),0);
});

test("a chef sees each plate in the finished course. A weaker service or meal lowers that guest's own review dimension",t=>{
  const registry=loadContent(),db=createDatabase(":memory:",registry);
  const live=new LiveService(db,registry,10,5);
  t.after(()=>{live.stop();db.close();});
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 ORDER BY id LIMIT 1").get().id;
  const shift=live.openShift(house,null).id;
  function visit(quality,reset=100){
    const party=live.createParty(shift,"npc",null,2);
    const ticket=(activity,score,ctx)=>{
      const id=live.createTask(shift,activity,party,null,ctx);
      db.prepare("UPDATE service_tasks SET state='completed',score_total=?,action_count=3 WHERE id=?").run(score*3,id);
      return db.prepare("SELECT * FROM service_tasks WHERE id=?").get(id);
    };
    ticket("cook-heat-control",quality,{plate:1});
    ticket("cook-heat-control",quality-20,{plate:2});
    ticket("cook-heat-control",60,{plate:1,calledAt:500});
    ticket("cook-heat-control",60,{plate:1,course:2});
    const check=ticket("chef-plate-inspection",80,{quantity:2,menuId:"house"});
    const step={characterId:"cook",score:80,at:Date.now()};
    const result=assessAction(db,check,"cook",{quantity:2,menuId:"house"},[step],"inspect",96);
    assert.deepEqual(result.plates,[(quality+80)/2,(quality+60)/2]);
    ticket("server-contextual-greeting",quality,{});
    ticket("host-busser-reset-sequence",reset,{});
    live.finalizeReview(party);
    return JSON.parse(db.prepare("SELECT dimensions_json FROM restaurant_reviews WHERE party_id=?").get(party).dimensions_json);
  }
  const good=visit(100),bad=visit(40);
  assert.deepEqual(visit(100,5),good,"the departing party does not rate cleanup for the next seating");
  assert.ok(good.service>bad.service+2);
  assert.ok(good.food>bad.food+.7);
  assert.equal(good.ambience,bad.ambience);
});

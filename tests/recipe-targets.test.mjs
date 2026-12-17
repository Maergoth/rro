import assert from "node:assert/strict";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {courseDish,restaurantMenu} from "../dist/server/menu.js";
import {forObserver} from "../dist/server/perception.js";
import {visualChallenge} from "../dist/server/visual-tasks.js";

const registry=loadContent();
function fixture(t){
  const db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  return db;
}

test("the owner menu, training cards and each cooking station use the same target for each course",t=>{
  const db=fixture(t);
  const house=db.prepare("SELECT id FROM restaurants WHERE status='active' LIMIT 1").get();
  const catalog=restaurantMenu(db,house.id);
  for(const [menuId,course,seconds] of [["house",1,900],["special",1,900],["tasting",1,480],["tasting",2,900]]){
    const main=catalog.choices.find(item=>item.id===menuId);
    const card=course===2?main.secondCourse:main.firstCourse??main;
    const tomato=menuId==="tasting" && course===1;
    assert.equal(card.targetSeconds,seconds);
    assert.equal(courseDish(menuId,course,tomato).targetSeconds,seconds);
    for(const activity of ["cook-knife-prep","cook-heat-control","chef-plate-inspection","server-delivery-seat-match"]){
      const task={id:activity,activity_id:activity,owner_role_id:activity.split("-")[0],phase_index:0};
      for(const practice of [true,false]){
        const challenge=visualChallenge(task,{menuId,course,tomato,practice,quantity:2,board:catalog});
        assert.equal(challenge.recipe.targetSeconds,seconds);
        assert.equal(challenge.recipe.name,card.label);
      }
    }
  }
});

test("a kitchen ticket reveals the serving target on a remake without revealing its clock",t=>{
  const db=fixture(t);
  const context={menuId:"special",orderedAt:9000,targetSeconds:900,recook:true};
  const state={serverTime:15000,parties:[],tasks:["cook","chef","server"].map(ownerRoleId=>({
    id:ownerRoleId,ownerRoleId,context,dueAt:19000,createdAt:11000,
  }))};
  const view=forObserver(db,state,"test");
  for(const task of view.tasks){
    assert.equal(task.context.recook,true);
    assert.equal(task.context.targetSeconds,900);
    const visible=task.ownerRoleId==="server";
    assert.equal(task.context.orderedAt,visible?9000:undefined);
    assert.equal(task.dueAt,visible?19000:undefined);
    assert.equal(task.createdAt,visible?11000:undefined);
  }
  assert.equal(context.orderedAt,9000);
});

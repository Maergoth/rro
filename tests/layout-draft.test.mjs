import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {crossesWall,markWall,wallSpan} from "../dist/server/construction-geometry.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {commitLayoutDraft,expandRestaurant,foundRestaurant,getLayout} from "../dist/server/layout-service.js";

const reg=loadContent();
test("both faces share door cells and wall cuts without wrapping exterior doors to the next row",()=>{
  for(const [edge,opposite,dx,dy] of [["east","west",1,0],["south","north",0,1]]){
    const left=wallSpan(8,6,2,3,edge);
    const right=wallSpan(8,6,2+dx,3+dy,opposite);
    assert.equal(left.cut,right.cut);
    for(const span of [left,right]){
      const doors=new Set(),cuts=new Set();
      markWall(doors,cuts,span,true);
      assert.deepEqual(doors,new Set([left.index,right.index]));
      assert.ok(crossesWall(cuts,8,right.index,dx>0,dy>0));
      assert.ok(!crossesWall(cuts,8,right.index,dy>0,dx>0));
    }
  }
  for(const [x,y,edge] of [[0,2,"west"],[7,3,"east"],[4,0,"north"],[2,5,"south"]]){
    const doors=new Set(),cuts=new Set();
    markWall(doors,cuts,wallSpan(8,6,x,y,edge),true);
    assert.deepEqual(doors,new Set([8*y+x]));
    assert.equal(cuts.size,0);
  }
});

const tile={x:0,y:0,surfaceId:"quarry-tile"};
const wall={x:6,y:3,edge:"north",openingType:"solid",wallStyleId:"subway-tile",rotation:0};
const move=({id},to)=>({action:"move",objectId:id,x:to.x,y:to.y,rotation:0});
const sell=({id})=>({action:"sell",objectId:id});
const place=(definitionId,x,y)=>({action:"place",definitionId,x,y,rotation:0});
function setup(t){
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account,sessionToken}=signup(db,reg,{username:"draft_test",email:"draft@example.invalid",displayName:"Draft",password:"Studio!234"});
  const {id}=foundRestaurant(db,reg,account,{regionId:"us-mid-atlantic",name:"Foundry",finance:true});
  const view=()=>getLayout(db,reg,id);
  const apply=changes=>commitLayoutDraft(db,reg,account,id,{draftVersion:view().draftVersion,...changes});
  const ledger=()=>db.prepare("SELECT amount_cents FROM ledger_entries WHERE restaurant_id=? AND category IN ('construction','furniture')").all(id);
  return {db,id,account,sessionToken,view,apply,ledger};
}

test("save one room over HTTP, reject a stale retry, and return the actual layout to workers",async t=>{
  const {db,id,sessionToken,view,ledger}=setup(t);
  const live=new LiveService(db,reg,1,1),server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  try{
    const url="http://127.0.0.1:"+server.address().port+"/v1/restaurants/"+id+"/layout";
    const headers={"Content-Type":"application/json",Authorization:"Bearer "+sessionToken};
    const start=await (await fetch(url,{headers})).json();
    assert.ok(start.draftVersion);
    assert.equal(getLayout(db,reg,id,false).draftVersion,undefined);
    const [a,b]=start.objects.filter(o=>o.definitionId==="table-two");
    const changes={draftVersion:start.draftVersion,cells:[tile],walls:[wall],
      objects:[move(a,b),move(b,a),place("table-two",12,3)]};
    const save=()=>fetch(url+"/draft",{method:"POST",headers,body:JSON.stringify(changes)});
    const response=await save();
    const {layout,costCents}=await response.json();
    assert.equal(response.status,200);
    assert.equal(costCents,2200+reg.content.construction.wallStyles.find(w=>w.id===wall.wallStyleId).costCents+a.costCents);
    assert.equal(layout.treasuryCents,start.treasuryCents-costCents);
    assert.equal(layout.objects.find(o=>o.id===a.id).x,b.x);
    assert.equal(layout.objects.find(o=>o.id===b.id).x,a.x);
    assert.notEqual(layout.draftVersion,start.draftVersion);
    assert.equal((await save()).status,409);
    assert.equal(view().treasuryCents,layout.treasuryCents);
    assert.equal(ledger().reduce((n,row)=>n+row.amount_cents,0),-costCents);
    const shift=getLayout(db,reg,id,false);
    assert.equal(shift.cells[0].surfaceId,tile.surfaceId);
    assert.ok(shift.walls.some(w=>w.x===wall.x && w.y===wall.y && w.edge===wall.edge));
    assert.equal(shift.objects.find(o=>o.id===a.id).x,b.x);
    assert.equal(shift.objects.length,start.objects.length+1);
  }finally{server.close();live.stop();}
});

test("net cost includes wear credit, demolition and matching finishes are free",t=>{
  const {db,id,view,apply,ledger}=setup(t);
  const table=view().objects.find(o=>o.definitionId==="table-two");
  db.prepare("UPDATE restaurants SET treasury_cents=0 WHERE id=?").run(id);
  db.prepare("UPDATE object_instances SET wear=75 WHERE id=?").run(table.id);
  const net=2200-Math.round(table.costCents*.2);
  const erase={x:13,y:9,edge:"east",openingType:"erase"};
  const result=apply({cells:[tile],walls:[erase],objects:[sell(table)]});
  assert.equal(result.costCents,net);
  assert.equal(result.layout.treasuryCents,-net);
  assert.ok(!view().walls.some(w=>w.x===13 && w.y===9 && w.edge==="east"));
  const stable=view(),paid=ledger();
  const other=stable.objects.find(o=>o.definitionId==="table-two");
  const again=apply({cells:[tile],walls:[erase,stable.walls[0]],objects:[move(other,other)]});
  assert.equal(again.costCents,0);
  assert.deepEqual(again.layout,stable);
  assert.deepEqual(ledger(),paid);
});

test("reject protected changes and roll back the entire plan on a late error",t=>{
  const {db,id,account,view,apply,ledger}=setup(t);
  const start=view();
  const table=start.objects.find(o=>o.definitionId==="table-two");
  assert.throws(()=>commitLayoutDraft(db,reg,{...account,characterId:"another"},id,{draftVersion:start.draftVersion,cells:[tile]}),/owner/);
  assert.throws(()=>apply({cells:[tile,tile]}),/only once/);
  assert.throws(()=>apply({walls:[wall,{...wall,y:2,edge:"south"}]}),/only once/);
  assert.throws(()=>apply({walls:[{...wall,x:0,y:0,openingType:"erase"}]}),/outside/);
  assert.throws(()=>apply({walls:[{...wall,x:13,y:2,edge:"east",openingType:"erase"}]}),/restroom/);
  assert.throws(()=>apply({walls:[{...wall,x:table.x,y:table.y,edge:"east"}]}),/cross a wall/);
  assert.throws(()=>apply({walls:[{...wall,x:table.x,y:table.y,openingType:"arch"}]}),/door clear/);
  assert.throws(()=>apply({cells:[tile],walls:[wall],objects:[sell(table),place("table-two",12,3),place("table-two",12,3)]}),/overlap/);
  assert.throws(()=>apply({cells:[tile],objects:[{...place("table-two",12,3),rank:10}]}),/offer/);
  assert.deepEqual(view(),start);
  assert.deepEqual(ledger(),[]);
  db.prepare("UPDATE restaurants SET treasury_cents=1 WHERE id=?").run(id);
  assert.throws(()=>apply({cells:[tile],walls:[wall],objects:[place("table-two",12,3)]}),/treasury/);
  assert.equal(view().draftVersion,start.draftVersion);
  assert.deepEqual(ledger(),[]);
});

test("section doors and assembled bars stay usable when a whole run moves",t=>{
  const {db,id,account,view,apply}=setup(t);
  db.prepare("UPDATE restaurants SET treasury_cents=10000000 WHERE id=?").run(id);
  const {layout}=expandRestaurant(db,reg,account,id,{addWidth:4});
  const c=layout.connections[0];
  assert.throws(()=>apply({walls:[{...c,openingType:"erase"}]}),/stay open/);
  db.prepare("DELETE FROM object_instances WHERE restaurant_id=? AND definition_id<>'pos-terminal'").run(id);
  const built=apply({objects:[place("bar-pair",6,5),place("bar-well",2,5)]}).layout;
  const pair=built.objects.find(o=>o.definitionId==="bar-pair");
  const well=built.objects.find(o=>o.definitionId==="bar-well");
  assert.throws(()=>apply({cells:[tile],objects:[sell(well)]}),/Bar seating/);
  assert.deepEqual(view(),built);
  const moved=apply({objects:[move(well,{x:1,y:5}),move(pair,{x:5,y:5})]});
  assert.equal(moved.costCents,0);
  assert.equal(moved.layout.objects.find(o=>o.id===pair.id).x,5);
});

test("a plan rechecks live people, occupied tables and pans, and restores a reserved reward on failure",t=>{
  const {db,id,account,view,apply,ledger}=setup(t);
  const before=view(),table=before.objects.find(o=>o.definitionId==="table-two"),range=before.objects.find(o=>o.definitionId==="range");
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES ('dinner',?,'open',1,9999999999999)").run(id);
  db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,position_x,position_y,joined_at,last_seen_at)
    VALUES ('dinner',?,'employee',12.5,3.5,1,1)`).run(account.characterId);
  db.prepare(`INSERT INTO training_tables(id,service_shift_id,character_id,object_id,table_label)
    VALUES ('training','dinner',?,?,'A')`).run(account.characterId,table.id);
  db.prepare(`INSERT INTO service_tasks(id,service_shift_id,activity_id,owner_role_id,lane,priority,state,context_json,created_at,due_at,updated_at)
    VALUES ('pan','dinner','cook','cook','hot',1,'claimed',?,1,2,1)`).run(JSON.stringify({burnerObjectId:range.id}));
  db.prepare("INSERT INTO equipment_rewards VALUES ('dinner',?,'table-two',NULL)").run(id);
  const reward={...place("table-two",12,3),rank:10,offerId:"table-two@10"};
  for(const [action,expected] of [[sell(table),/training/],[sell(range),/pans/],[reward,/standing there/]]){
    assert.throws(()=>apply({draftVersion:before.draftVersion,cells:[tile],objects:[action]}),expected);
  }
  assert.equal(db.prepare("SELECT claimed_at FROM equipment_rewards WHERE shift_id='dinner'").get().claimed_at,null);
  assert.equal(view().draftVersion,before.draftVersion);
  assert.deepEqual(ledger(),[]);
});

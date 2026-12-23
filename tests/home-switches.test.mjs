import assert from "node:assert/strict";
import test from "node:test";
import {authenticateSession,signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {homeFloors,homePlan,prepareHome,readHomePlan} from "../dist/server/home-layout.js";
import {homeVisit,visitDirectory} from "../dist/server/home-visits.js";
import {changeHousing,homeModel,housing} from "../dist/server/housing.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {train} from "../dist/server/training.js";

const panel=({x,y,edge})=>({x,y,edge});
const solid=w=>w.openingType==="solid";
const key=w=>[w.x,w.y,w.edge].join("/");

test("each floor of new and legacy homes has a switch per finish and two controls for the entry",()=>{
  for(const id of ["studio","loft","cottage","townhouse","estate"]){
    const spec=homeModel(id),plan=homePlan(spec),legacy=structuredClone(plan);
    for(const level of homeFloors(legacy))delete level.switches;
    assert.deepEqual(readHomePlan(JSON.stringify(legacy),"own"),plan);
    assert.deepEqual(prepareHome(spec,legacy,[],false,legacy).layout,plan);
    for(const [index,level] of homeFloors(plan).entries()){
      const {width,height}=level;
      const x=index?plan.stairs.x:Math.floor(width/2),y=index?plan.stairs.y+plan.stairs.height-1:height-1;
      const finish=point=>level.cells[point.y*width+point.x].surfaceId;
      const distance=w=>(2*(w.x-x)+(w.edge==="east")-(w.edge==="west"))**2+
        (2*(w.y-y)+(w.edge==="south")-(w.edge==="north"))**2;
      const panels=level.walls.filter(solid);
      const hosts=new Set(panels.map(key));
      assert.equal(new Set(level.switches.map(key)).size,level.switches.length);
      for(const s of level.switches)assert.ok(hosts.has(key(s)),id);
      for(const surface of new Set(level.cells.map(finish))){
        const range=panels.filter(w=>finish(w)===surface).map(distance);
        const expected=[Math.min(...range)];
        if(surface===finish({x,y}))expected.push(Math.max(...range));
        assert.deepEqual(level.switches.filter(w=>finish(w)===surface).map(distance),expected,id);
      }
    }
  }
});

test("switches use one canonical solid wall panel each, with no purchase or state fields",()=>{
  const spec=homeModel("studio"),plan=homePlan(spec);
  const save=(switches,walls=plan.walls)=>prepareHome(spec,plan,[],false,{...plan,switches,walls});
  const every=plan.walls.filter(solid).map(panel),first=every[0];
  const all=save(every.map(w=>({...w,power:false,cost:999,surfaceId:"forged"})));
  assert.deepEqual(all.layout.switches,every);
  assert.equal(all.cost,0);
  assert.deepEqual(all.bonuses,{});
  assert.deepEqual(all.storage,[]);
  const interior=plan.walls.find(w=>solid(w)&&w.edge==="east"&&w.x+1<plan.width);
  const opposite={x:interior.x+1,y:interior.y,edge:"west"};
  for(const switches of [null,{},[null],[first,first],[...every,first],[{...first,x:.5}],[{...first,y:-1}],
    [{...first,x:"0"}],[{...first,edge:["west"]}],[{...first,edge:"diagonal"}],[opposite],
    [panel(plan.walls.find(w=>w.openingType==="door"))],[panel(plan.walls.find(w=>w.openingType==="window"))]]){
    assert.throws(()=>save(switches),{status:400});
  }
  const wall={x:2,y:2,edge:"east",openingType:"solid",wallStyleId:"oak-panel"};
  const added=save([panel(wall)],[...plan.walls,wall]);
  assert.equal(added.cost,added.constructionCents);
  assert.ok(added.cost>0);
  const next={...added.layout,walls:plan.walls};
  assert.throws(()=>prepareHome(spec,added.layout,[],false,next),/solid wall/);
  delete next.switches;
  assert.deepEqual(prepareHome(spec,added.layout,[],false,next).layout.switches,[]);
});

test("stairs have no mounting surface inside the opening, but the landing accepts a switch",()=>{
  const spec=homeModel("plot"),site=homePlan(spec);
  assert.deepEqual(site.switches,[]);
  const plan=prepareHome(spec,site,[],false,{...site,stairs:{x:5,y:7,width:2,height:3},upperFloors:[site]}).layout;
  const {x,y,width,height}=plan.stairs;
  for(const index of [0,1]){
    const draft=structuredClone(plan),level=homeFloors(draft)[index];
    const wall={x:x+width-1,y,edge:"east",openingType:"solid",wallStyleId:"oak-panel"};
    level.walls.push(wall,{...wall,x:0,y:0,edge:"north"});
    level.switches=[panel(wall)];
    const save=()=>prepareHome(spec,plan,[],false,draft);
    assert.throws(save,/stairwell/);
    wall.y=y+height-1;
    level.switches=[panel(wall)];
    assert.deepEqual(homeFloors(save().layout)[index].switches,level.switches);
  }
});

test("leases accept rugs, buying unlocks both floors and furniture visitors cannot edit the owner's switches",t=>{
  const reg=loadContent(),db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  function player(name){
    const {account,sessionToken}=signup(db,reg,{username:name,email:name+"@test.invalid",password:"SwitchTest123!",displayName:name});
    const id=account.characterId,{sessionId}=authenticateSession(db,sessionToken);
    train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,id,{bike:true});
    return {id,sessionId};
  }
  const host=player("Taylor"),guest=player("Maxwell"),regionId="us-mid-atlantic",listingId="townhouse";
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(9000000,host.id);
  const read=()=>housing(db,host.id);
  const act=(action,extra={})=>changeHousing(db,host.id,{action,regionId,version:read().version,...extra});
  const rental=act("rent",{listingId});
  for(const index of [0,1]){
    const layout=structuredClone(rental.home.layout),level=homeFloors(layout)[index];
    level.switches.pop();
    assert.throws(()=>act("save",{layout}),{status:403});
    level.switches=homeFloors(rental.home.layout)[index].switches;
    level.cells[0].surfaceId="white-hex";
    assert.throws(()=>act("save",{layout}),{status:403});
  }
  assert.deepEqual(read(),rental);
  const rug={id:"new-carpet",definitionId:"rug",x:0,y:0,rotation:0};
  const paid=act("save",{layout:{...rental.home.layout,objects:[rug]}});
  assert.equal(paid.cashCents,rental.cashCents-rental.furniture.find(f=>f.id==="rug").priceCents);
  const owner=act("buy",{listingId});
  assert.deepEqual(owner.home.layout,paid.home.layout);
  const layout=structuredClone(owner.home.layout);
  layout.switches=[];
  layout.upperFloors[0].switches=[{x:0,y:1,edge:"west"}];
  layout.upperFloors[0].cells[0].surfaceId="white-hex";
  const expectedCents=-owner.construction.floors["white-hex"];
  const saved=act("save",{layout,expectedCents});
  assert.equal(saved.cashCents,owner.cashCents+expectedCents);
  assert.deepEqual(read().home.layout,layout);
  assert.throws(()=>act("save",{layout:owner.home.layout,version:owner.version}),{status:409});
  const visit=(who,action,extra={})=>homeVisit(db,who.id,who.sessionId,{action,ownerId:host.id,...extra});
  visit(host,"grant",{code:visitDirectory(db,guest.id).code,access:"key",canMove:true});
  const {visitId,version,data}=visit(guest,"enter");
  assert.deepEqual(data.home.layout,layout);
  const arrange=draft=>visit(guest,"save",{visitId,version,layout:draft});
  assert.throws(()=>arrange({...layout,switches:rental.home.layout.switches}),{status:403});
  assert.throws(()=>arrange({...layout,upperFloors:[{...layout.upperFloors[0],switches:[]}]}),{status:403});
  assert.equal(read().version,saved.version);
  const older=structuredClone(layout);
  for(const level of homeFloors(older))delete level.switches;
  older.objects[0].x=1;
  assert.deepEqual(arrange(older).data.home.layout,{...layout,objects:older.objects});
});

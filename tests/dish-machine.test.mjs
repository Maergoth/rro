import assert from "node:assert/strict";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {dishMachineWear,dishPitCapacity,dishPitModel,selectedDishMachine,serviceDishMachine,wornDishMachine} from "../dist/server/dish-machine.js";
import {getFurnitureEffects,getLayout} from "../dist/server/layout-service.js";

const registry=loadContent();
function fixture(t){
  const db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get().id;
  getLayout(db,registry,house,false);
  const shift="test-wash";
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES(?,?,'open',0,3600000)").run(shift,house);
  const {id}=selectedDishMachine(db,shift);
  const replace=(wear=0,model="dish-machine")=>db.prepare("UPDATE object_instances SET state='operational',wear=?,definition_id=? WHERE id=?")
    .run(wear,model,id);
  const wash=(hp,marks=150,n=1)=>dishMachineWear(db,shift,hp*marks*n,marks*n,1234,n,registry);
  return {db,house,shift,id,replace,wash};
}

test("pit capacities match catalog rack sizes, with real upgrades and no sink counted as a washer",t=>{
  const {db,shift,replace}=fixture(t);
  assert.deepEqual(dishPitCapacity(db,shift),{dirtyCapacity:18,cleanCapacity:6});
  let count=0;
  for(const def of registry.furnitureById.values()){
    const size=dishPitModel(def.id);
    if(!def.id.includes("dish-machine")){
      assert.equal(size,undefined);
      continue;
    }
    count++;
    const clean=def.stats.capacity??6;
    assert.deepEqual(size,{dirtyCapacity:clean*3,cleanCapacity:clean});
    replace(0,def.id);
    assert.deepEqual(dishPitCapacity(db,shift),size);
  }
  assert.equal(count,8);
  replace(0,"essential-pot-wash-sink");
  assert.equal(selectedDishMachine(db,shift),undefined);
});

test("pre-scrubbing gives hundreds more dishes between filter services, independent of mark resolution",t=>{
  const {db,shift,replace,wash}=fixture(t);
  const cycles=(hp,marks)=>{
    replace();
    for(let n=1;n<=1000;n++)if(wash(hp,marks).needsService)return n;
    assert.fail("expected a worn filter");
  };
  const untouched=cycles(115,150);
  assert.ok(untouched>=60 && untouched<=120);
  assert.equal(cycles(115,12),untouched);
  assert.ok(cycles(15,150)>400);
  replace();
  const one=wash(115,10).added;
  const second=wash(115,10);
  assert.equal(second.wear,2*one);
  assert.ok(Math.abs(wash(115,10,3).added-3*one)<.002);
  replace(0,"dish-machine-high-temp");
  assert.ok(wash(115,10).added<one);
  assert.ok(wash(0).added>0);
  assert.equal(dishMachineWear(db,shift,200,0),undefined);
});

test("worn filter creates one warning, impacts the venue and requires maintenance at that machine",t=>{
  const {db,house,shift,id,replace,wash}=fixture(t);
  replace(59.75);
  const before=getFurnitureEffects(db,registry,house);
  const worn=wash(100);
  assert.equal(worn.needsService,true);
  assert.equal(worn.state,"worn");
  assert.equal(wornDishMachine(db,shift),id);
  assert.equal(getFurnitureEffects(db,registry,house).inventory.wornCount,before.inventory.wornCount+1);
  const extra=wash(100);
  assert.equal(extra.needsService,false);
  assert.equal(serviceDishMachine(db,"other",id),false);
  assert.equal(serviceDishMachine(db,shift,id),true);
  const after=selectedDishMachine(db,shift);
  assert.equal(after.state,"operational");
  assert.ok(Math.abs(after.wear-(extra.wear-55))<.001);
  assert.equal(wornDishMachine(db,shift),undefined);
  assert.equal(serviceDishMachine(db,shift,id),false);
  assert.equal(getFurnitureEffects(db,registry,house).inventory.wornCount,before.inventory.wornCount);
});

test("neglect can break the installed unit, filter cleaning cannot bypass a paid repair",t=>{
  const {db,house,shift,id,replace,wash}=fixture(t);
  replace(99.8);
  assert.equal(wash(130).state,"broken");
  assert.equal(selectedDishMachine(db,shift).wear,100);
  assert.equal(serviceDishMachine(db,shift,id),false);
  assert.equal(wash(130),undefined);
  assert.equal(wornDishMachine(db,shift),undefined);
  assert.ok(getFurnitureEffects(db,registry,house).inventory.brokenCount>0);
});

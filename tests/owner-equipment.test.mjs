import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {dishPitCapacity} from "../dist/server/dish-machine.js";
import {drawerView,ensureDrawers,stockPrepared} from "../dist/server/drawers.js";
import {equipmentRank,equipmentShop,rollEquipmentReward} from "../dist/server/equipment.js";
import {cleaningBonus,invoiceDefinition} from "../dist/server/equipment-ranks.js";
import {getLayout,placeObject,moveObject,sellObject} from "../dist/server/layout-service.js";
import {collisionMap} from "../dist/server/movement.js";
import {floorAccess} from "../dist/server/floor-visits.js";
import {monthlyUpkeep} from "../dist/server/house-upkeep.js";

const reg=loadContent(),house="rr-bellwether";
function shop(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"ChairBuyer",displayName:"Ash",email:"ash@test.invalid",password:randomUUID()});
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=10000000 WHERE id=?").run(account.characterId,house);
  const layout=()=>getLayout(db,reg,house);
  layout();
  db.prepare("DELETE FROM object_instances WHERE restaurant_id=?").run(house);
  const cash=()=>db.prepare("SELECT treasury_cents n FROM restaurants WHERE id=?").get(house).n;
  const shift=()=>{
    const id=randomUUID();
    db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES(?,?,'closed',?,?)")
      .run(id,house,Date.now()-600000,Date.now());
    return id;
  };
  const find=(id,rank)=>{
    for(let i=0;i<16;i++){
      const {offers,refreshAt}=equipmentShop(db,reg,house);
      const item=offers.find(o=>o.definitionId===id && o.rank===rank);
      if(item)return item;
      t.mock.timers.tick(refreshAt-Date.now());
    }
    assert.fail("Missing rank "+rank+" for "+id);
  };
  const place=(item,x=5,y=4,rotation=0)=>placeObject(db,reg,account,house,{...item,x,y,rotation});
  const sell=id=>sellObject(db,reg,account,house,id);
  return {db,account,layout,place,sell,find,shift,cash};
}

test("work faces and projected monthly costs match the installed edition",t=>{
  const {layout,find,place,sell,db}=shop(t);
  const unit=find("range",5),before=layout(),base=before.equipmentShop.monthlyCents;
  const preview=(id)=>before.equipmentShop.offers.find(o=>o.definitionId===id && o.rank===1);
  assert.equal(base,monthlyUpkeep(db,reg,house)+(before.pos.tablets && before.pos.autoRenew?before.pos.monthlyCents:0));
  assert.equal(unit.access,"front");
  assert.equal(preview("bar-well").access,"well");
  assert.equal(preview("bar-pair").access,"stools");
  assert.equal(preview("pass").access,"pass");
  const table=preview("table-four"),full=(1<<table.width)-1;
  assert.deepEqual(table.access,[0,full,0,full]);
  const installed=place(unit,5,4,90).layout;
  const grill=installed.objects.find(o=>o.definitionId==="range");
  assert.equal(grill.access,unit.access);
  assert.equal(getLayout(db,reg,house,false).objects.find(o=>o.id===grill.id).access,undefined);
  const points=floorAccess({...installed,walkToWork:true},reg.furnitureById).interactionPoints[grill.id];
  assert.equal(points.length,unit.width);
  assert.ok(points.every(p=>p.x===grill.x-.5));
  assert.equal(installed.kitchen.capacity,before.kitchen.capacity+unit.burners);
  assert.equal(installed.equipmentShop.drawerSlots.protein,unit.drawerSlots);
  ensureDrawers(db,house);
  assert.equal(unit.drawerSlots,drawerView(db,house).find(i=>i.kind==="protein").capacity);
  assert.equal(installed.equipmentShop.monthlyCents,base+unit.upkeepCents);
  sell(grill.id);
  assert.equal(layout().equipmentShop.monthlyCents,base);
});

test("basic equipment stays available while ranks 2 through 9 rotate and stale offers expire",t=>{
  const {db,layout,find,place}=shop(t);
  const ranks=new Set();
  const expired=find("broom",3);
  for(let i=0;i<16;i++){
    const {offers,refreshAt}=equipmentShop(db,reg,house);
    assert.equal(offers.filter(o=>o.rank===1).length,reg.content.furniture.length);
    assert.ok(!offers.some(o=>o.rank===10));
    for(const o of offers.filter(o=>o.definitionId==="broom"))ranks.add(o.rank);
    t.mock.timers.tick(refreshAt-Date.now());
  }
  assert.deepEqual([...ranks].sort(),[1,2,3,4,5,6,7,8,9]);
  assert.throws(()=>place(expired),/offer has changed/);
  assert.throws(()=>place({definitionId:"broom",rank:8}),/offer has changed/);
  assert.throws(()=>place({definitionId:"broom",rank:11}),/rank/);
  assert.equal(layout().equipmentShop.offers.find(o=>o.definitionId==="broom" && o.rank===1).stock,null);
  const base=place({definitionId:"broom",costCents:0});
  assert.equal(base.costCents,reg.furnitureById.get("broom").costCents);
  assert.equal(getLayout(db,reg,house,false).equipmentShop,undefined);
});

test("limited purchases reserve real space, charge once and remain sold out after resale",t=>{
  const {db,account,layout,find,place,sell,cash}=shop(t);
  const epic=find("vacuum",8),before=cash();
  assert.equal(epic.stock,1);
  assert.equal(epic.rarity,"epic");
  assert.equal(epic.width,2);
  assert.throws(()=>place(epic,23,4),/footprint/);
  assert.equal(cash(),before);
  const placed=place({...epic,costCents:0,width:1});
  assert.equal(cash(),before-epic.costCents);
  assert.throws(()=>place(epic,9,4),/sold out/);
  assert.throws(()=>place({definitionId:"broom"},6,4));
  const moved=moveObject(db,reg,account,house,placed.id,{x:5,y:4,rotation:90});
  assert.equal(moved.layout.objects.find(o=>o.id===placed.id).rank,8);
  assert.equal(equipmentRank(db,house,"vacuum"),8);
  assert.equal(cleaningBonus(8),35);
  const floor=getLayout(db,reg,house,false);
  assert.ok(collisionMap(floor,reg).boxes.some(b=>b[0]===4.8 && b[1]===3.8 && b[2]===6.2 && b[3]===6.2));
  const access=floorAccess(floor,reg.furnitureById);
  assert.equal(access.reached[access.index(5,5)],0);
  assert.equal(access.reached[access.index(6,5)],1);
  const invoice=db.prepare("SELECT sku FROM house_assets WHERE unit=? AND released_at IS NULL").get(placed.id);
  assert.equal(invoiceDefinition(reg.furnitureById,invoice.sku).upkeepCents,epic.upkeepCents);
  assert.equal(sell(placed.id).refundCents,Math.round(epic.costCents*.4));
  assert.equal(layout().equipmentShop.offers.find(o=>o.offerId===epic.offerId).stock,0);
  assert.throws(()=>place(epic),/sold out/);
});

test("orange equipment is a once-per-shift roll and each earned unit is claimable once",t=>{
  const {db,layout,place,sell,shift,cash}=shop(t);
  const miss=shift(),win=shift(),before=cash();
  const guaranteed=()=>0;
  assert.equal(rollEquipmentReward(db,house,miss,()=>1),null);
  assert.equal(rollEquipmentReward(db,house,miss,guaranteed),null);
  assert.throws(()=>place({definitionId:"mop-bucket",rank:10,offerId:"mop-bucket@10"}),/reward/);
  const prize=rollEquipmentReward(db,house,win,guaranteed);
  assert.equal(prize.rarity,"legendary");
  assert.equal(rollEquipmentReward(db,house,win,guaranteed),null);
  const reward=layout().equipmentShop.offers.find(o=>o.rank===10);
  assert.equal(reward.owned,1);
  assert.equal(reward.costCents,0);
  assert.throws(()=>place(reward,23,15),/footprint/);
  const placed=place(reward);
  assert.equal(cash(),before);
  assert.throws(()=>place(reward,9,4),/reward/);
  assert.equal(sell(placed.id).refundCents,0);
  assert.equal(cash(),before);
});

test("all table sizes can be purchased and a legendary square eight-top keeps its footprint",t=>{
  const {db,layout,place,shift}=shop(t);
  const options=layout().equipmentShop.offers;
  for(const shape of ["round","square"])for(let seats=2;seats<=8;seats++){
    const id=`table-${shape}-${seats}`;
    assert.ok(options.some(o=>o.definitionId===id && o.rank===1 && o.costCents>0));
  }
  const draws=[0,9,14];
  const prize=rollEquipmentReward(db,house,shift(),max=>{
    const choice=draws.shift();
    assert.ok(choice<max);
    return choice;
  });
  assert.equal(prize.definitionId,"table-square-8");
  const reward=layout().equipmentShop.offers.find(o=>o.rank===10);
  const installed=place(reward);
  const table=layout().objects.find(o=>o.id===installed.id);
  assert.deepEqual([table.rank,table.width,table.height],[10,5,5]);
});

test("ranked stations expand live racks and drawers and send overflow back when removed",t=>{
  const {db,find,place,sell,shift}=shop(t);
  const pit=find("dish-machine",7);
  const active=place(pit);
  assert.deepEqual(dishPitCapacity(db,shift()),pit.dishPit);
  assert.equal(pit.dishPit.cleanCapacity,12);
  sell(active.id);
  ensureDrawers(db,house);
  const range=place(find("range",8));
  const drawer=()=>drawerView(db,house).find(o=>o.kind==="protein");
  assert.equal(drawer().capacity,122);
  const lot=db.prepare(`INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents) VALUES(?,'steak',0,30,100)`).run(house);
  assert.equal(stockPrepared(db,house,"protein",lot.lastInsertRowid,30),30);
  assert.equal(drawer().used,120);
  sell(range.id);
  assert.equal(drawer().capacity,80);
  assert.equal(drawer().used,80);
  assert.equal(drawer().items.find(i=>i.id==="steak").reserve,10);
  place(find("prep",5));
  assert.equal(drawerView(db,house).find(o=>o.kind==="produce").capacity,104);
});

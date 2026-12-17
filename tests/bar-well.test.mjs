import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {equipmentShop} from "../dist/server/equipment.js";
import {details,ranked} from "../dist/server/equipment-ranks.js";
import {getLayout,moveObject,placeObject,sellObject} from "../dist/server/layout-service.js";
import {venueFormat,venueBar} from "../dist/server/npc-venues.js";
import {collisionMap} from "../dist/server/movement.js";
import {markWorkPoints,near} from "../dist/server/floor-work.js";
import {barWells,houseBarWells} from "../dist/server/bar-access.js";

const reg=loadContent();
test("Every bar prints tickets and every upgraded edition includes the order display",()=>{
  const base=reg.furnitureById.get("bar-well");
  assert.equal(base.costCents,348000);
  assert.equal(ranked(base,2).costCents,447180);
  for(let rank=1;rank<=10;rank++){
    const {bonuses}=details(ranked(base,rank),rank);
    assert.ok(bonuses.includes(rank===1?"Ticket printer":"Ticket printer and order display"));
  }
});

function fixture(t){
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  return db;
}

test("Cocktail stations have separate working sides, blocked or broken wells cannot serve",()=>{
  const cells=Array.from({length:256},(_,i)=>({x:i%16,y:i>>4,roomTag:"dining",walkable:true}));
  for(const rotation of [0,90,180,270]){
    const well={x:5,y:5,width:4,height:2,id:"bar",definitionId:"bar-well",rotation,rank:1,state:"operational",wear:0};
    const layout={width:16,height:16,cells,walls:[],objects:[well],entrance:{x:.5,y:.5}};
    markWorkPoints(layout,reg);
    assert.deepEqual(barWells(layout,reg),[well]);
    const mix=layout.interactionPoints.bar, rail=layout.interactionPoints["bar:pickup"];
    assert.equal(mix.length,4);
    assert.equal(rail.length,4);
    const turned=rotation%180!==0;
    const cx=turned?6:7,cy=turned?7:6;
    for(const p of [...mix,...rail]){
      const worker={position_x:p.x,position_y:p.y};
      const stop={x:cx,y:cy,reach:3.85,objectId:"bar"};
      assert.equal(near(worker,stop,layout),mix.includes(p));
      assert.equal(near(worker,{...stop,objectId:"bar:pickup"},layout),rail.includes(p));
    }
    const [[left,top,right,bottom]]=collisionMap(layout,reg).boxes;
    assert.deepEqual([left,top,right,bottom],[4.8,4.8,turned?7.2:9.2,turned?9.2:7.2]);
    if(rotation===0){
      assert.equal(mix[0].y,7.5);
      assert.equal(rail[0].y,4.5);
      const walls=rail.map(p=>({x:Math.floor(p.x),y:4,edge:"south",openingType:"solid"}));
      assert.deepEqual(barWells({...layout,walls,interactionPoints:undefined},reg),[]);
    }
    well.state="broken";
    assert.deepEqual(barWells(layout,reg),[]);
    well.state="worn";
    well.wear=100;
    assert.deepEqual(barWells(layout,reg),[]);
  }
});

test("Every staffed NPC bar has one accessible well and every other venue omits it",t=>{
  const db=fixture(t);
  for(const {id} of db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND (build_width>24 OR id='rr-bellwether')").all()){
    const plan=getLayout(db,reg,id,false);
    const expected=Number(venueBar(venueFormat(id)?.cuisine));
    assert.equal(plan.objects.filter(o=>o.definitionId==="bar-well").length,expected,id);
    markWorkPoints(plan,reg);
    const bars=barWells(plan,reg);
    assert.equal(bars.length,expected,id);
    if(expected)assert.equal(houseBarWells(db,reg,id)[0].id,bars[0].id);
  }
  assert.equal(houseBarWells(db,reg,"rr-harbor-light").length,1);
});

test("Upgrade a stock Harbor Light between shifts once and leave customized layouts alone",t=>{
  const db=fixture(t),id="rr-harbor-light";
  getLayout(db,reg,id,false);
  const remove=()=>{
    db.prepare("DELETE FROM object_instances WHERE restaurant_id=? AND definition_id='bar-well'").run(id);
    db.prepare("DELETE FROM application_meta WHERE key=?").run("hall-bar-v1/"+id);
  };
  const bars=()=>barWells(getLayout(db,reg,id,false),reg);
  remove();
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES(?,?,'open',?,?)")
    .run(id,id,Date.now(),Date.now()+3600000);
  assert.equal(bars().length,0);
  db.prepare("UPDATE service_shifts SET state='closed' WHERE id=?").run(id);
  const added=bars();
  assert.equal(added.length,1);
  assert.deepEqual(bars(),added);
  remove();
  db.prepare("UPDATE object_instances SET primary_color='#ad8f87' WHERE restaurant_id=? AND definition_id='host-stand'").run(id);
  assert.equal(bars().length,0);
});

test("Buy, place, rotate and sell a bar, with both sides checked on the opening list",t=>{
  const db=fixture(t),id="rr-bellwether";
  const {account}=signup(db,reg,{username:"BarBuyer",displayName:"Brook",email:"brook@test.invalid",password:randomUUID()});
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=10000000 WHERE id=?").run(account.characterId,id);
  getLayout(db,reg,id);
  db.prepare("DELETE FROM object_instances WHERE restaurant_id=?").run(id);
  const item=equipmentShop(db,reg,id).offers.find(o=>o.definitionId==="bar-well" && o.rank===1);
  assert.ok(item);
  const status=()=>getLayout(db,reg,id).openingChecklist.items.find(i=>i.id==="bar");
  assert.equal(status().level,"optional");
  assert.equal(status().have,0);
  const p=placeObject(db,reg,account,id,{...item,x:5,y:5,rotation:0});
  assert.equal(status().have,1);
  moveObject(db,reg,account,id,p.id,{x:5,y:0,rotation:0});
  assert.equal(status().have,0);
  assert.deepEqual(status().fix,{id:p.id,issue:"access"});
  assert.match(status().detail,/pickup rail/);
  assert.equal(houseBarWells(db,reg,id).length,0);
  moveObject(db,reg,account,id,p.id,{x:5,y:5,rotation:270});
  assert.equal(houseBarWells(db,reg,id)[0].rotation,270);
  assert.equal(status().have,1);
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES(?,?,'open',?,?)")
    .run("shift",id,Date.now(),Date.now()+3600000);
  db.prepare(`INSERT INTO parties(id,service_shift_id,size,state,service_phase,created_at)
    VALUES('pair','shift',2,'dining','cook-heat-control',?)`).run(Date.now());
  db.prepare(`INSERT INTO bar_glasses(id,shift_id,party_id,seat,recipe,price,ordered_at,due_at)
    VALUES('glass','shift','pair',1,'lager',600,1,2)`).run();
  const balance=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(id).treasury_cents;
  const before=balance();
  assert.throws(()=>sellObject(db,reg,account,id,p.id),/pending drink orders/);
  assert.throws(()=>moveObject(db,reg,account,id,p.id,{x:5,y:0,rotation:0}),/pending drink orders/);
  assert.equal(balance(),before);
  assert.equal(houseBarWells(db,reg,id)[0].rotation,270);
  moveObject(db,reg,account,id,p.id,{x:5,y:5,rotation:0});
  for(const state of ["mixing","ready"]){
    db.prepare("UPDATE bar_glasses SET well=?,status=? WHERE id='glass'").run(p.id,state);
    assert.throws(()=>moveObject(db,reg,account,id,p.id,{x:5,y:5,rotation:90}),/pickup rail/);
    assert.throws(()=>sellObject(db,reg,account,id,p.id),/pickup rail/);
  }
  db.prepare("UPDATE bar_glasses SET status='served' WHERE id='glass'").run();
  sellObject(db,reg,account,id,p.id);
  assert.equal(status().have,0);
  assert.ok(balance()>before);
});

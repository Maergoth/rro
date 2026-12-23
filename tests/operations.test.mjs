import test from "node:test";
import assert from "node:assert/strict";
import { once } from "node:events";
import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { signup } from "../dist/server/auth.js";
import { createDatabase } from "../dist/server/database.js";
import { loadContent } from "../dist/server/content.js";
import { LiveService } from "../dist/server/live-service.js";
import { createHttpServer } from "../dist/server/http-server.js";
import { editParking, getLayout } from "../dist/server/layout-service.js";
import { garage,supplier,frontage,bay } from "../dist/server/supplier.js";
import { silhouette,shapeDifference } from "./supplier-shape.mjs";

const registry=loadContent();
function create(db,name) {
  return signup(db,registry,{username:name,displayName:name,password:"test123456",email:name+"@example.invalid"});
}

test("appearance survives login, rejects unowned items and never changes the starting wallet",async t=>{
  const db=createDatabase(":memory:",registry);
  const live=new LiveService(db,registry,10,5);
  const server=createHttpServer(db,registry,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop();db.close();});
  const {sessionToken,account}=create(db,"bistro");
  const call=async (path,method="GET",data,token=sessionToken)=>fetch("http://127.0.0.1:"+server.address().port+"/v1/"+path,{
    headers:{authorization:"Bearer "+token,"content-type":"application/json"},method,body:JSON.stringify(data)
  });
  const look={head:19,hair:15,tone:9,broad:true,beard:3,primary:"012345",secondary:"ffffff",hair_primary:"aabbcc",hair_secondary:"778899",top:0,apron:2,legs:0,shoes:0,earrings:false,towel:false};
  const patch=creator=>call("character/appearance","PATCH",{creator});
  const accepted=await patch(look);
  assert.equal(accepted.status,200);
  const saved=await accepted.json();
  assert.deepEqual(saved.appearance.creator,look);
  assert.equal(saved.cashCents,500_000);
  for (const bad of [{head:20},{hair:-1},{tone:99},{hair_secondary:"0"},{tray:true},{size:1.16},{cashCents:12345},{broad:1},{top:.5},{earrings:true},{towel:true}])
    assert.equal((await patch({...look,...bad})).status,400);
  for (const paid of [{top:1},{top:2},{legs:1},{shoes:1}])
    assert.equal((await patch({...look,...paid})).status,403);
  const item={roleId:"server",slotId:"server-order",itemId:"server-click-pen"};
  assert.equal((await call("character/inventory/purchase","POST",item)).status,409);
  assert.equal((await call("character/inventory/equip","POST",item)).status,409);
  const before=await (await call("bootstrap")).json();
  assert.equal(before.character.cashCents,saved.cashCents);
  assert.deepEqual(before.character.appearance.creator,look);
  assert.deepEqual(before.inventory.ownedItems,[]);
  const training=await call("character/train","POST",{
    starter:true,points:1,strengths:["intellect","charisma","dexterity","luck","stamina"],
    skills:["server-timing-1"]
  });
  assert.equal(training.status,200);
  assert.equal((await call("character/inventory/purchase","POST",item)).status,409);
  const {sku,priceCents}=before.character.firstCars[0];
  const car=await call("character/starting-car","POST",{sku});
  assert.equal(car.status,200);
  assert.equal(priceCents,40_000);
  const afterCar=saved.cashCents-priceCents;
  assert.equal((await car.json()).cashCents,afterCar);
  const receipt=await(await call("character/inventory/purchase","POST",item)).json();
  assert.equal(receipt.cashCents,afterCar-receipt.totalCostCents);
  assert.equal((await call("character/inventory/equip","POST",item)).status,200);
  const login=await(await call("auth/login","POST",{login:"bistro",password:"test123456"})).json();
  const loaded=await(await call("bootstrap","GET",undefined,login.sessionToken)).json();
  assert.equal(loaded.character.cashCents,receipt.cashCents);
  assert.deepEqual(loaded.character.appearance.creator,look);
  live.ensureNpcShifts();
  const shift=live.listShifts()[0];
  const r=db.prepare("SELECT id,region_id FROM restaurants WHERE id=(SELECT restaurant_id FROM service_shifts WHERE id=?)").get(shift.id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)").run("job",account.characterId,r.id,r.region_id,"server",Date.now());
  const {snapshot}=live.join(account,shift.id,{kind:"employee",roleId:"server"});
  const person=snapshot.presences.find(p=>p.characterId===account.characterId);
  assert.deepEqual(person.creator,look);
  assert.deepEqual(person.accessories,[]);
  assert.deepEqual(person.equippedItemIds,[item.itemId]);
  for (const key of ["wallet","cashCents","creator_json","inventory","loadouts","styleShop","owned"]) assert(!(key in person));
});

test("supplier, parking, cleaning and delivery are owner scoped, timed and atomic",t=>{
  const db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const {account}=create(db,"owner_test"), other=create(db,"courier_test");
  const restaurantId=db.prepare("SELECT id FROM restaurants LIMIT 1").get().id;
  db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0,treasury_cents=1000000,sanitation=80 WHERE id=?").run(account.characterId,restaurantId);
  let now=100000;
  const call=(action,sku,route,who=account)=>supplier(db,registry,who,{action,sku,route,restaurantId,priceCents:1},now);
  const reject=(fn,code)=>assert.throws(fn,e=>e.status===code);
  reject(()=>call("view","","",other.account),403);
  reject(()=>call("buy","catering-van-21"),409);
  reject(()=>call("buy","made-up"),400);
  assert.equal(call("buy","cargo-bicycle-00").cash,984500);
  reject(()=>call("buy","cargo-bicycle-00"),409);
  call("buy","display-roadster-00");
  call("buy","open-sign-00");
  reject(()=>call("send","cargo-bicycle-00","cold"),409);
  reject(()=>call("send","cargo-bicycle-00","office"),409);
  const ready=call("view");
  assert.deepEqual(frontage(db,restaurantId),{fleet:"cargo-bicycle-00",display:"display-roadster-00",sign:"open-sign-00"});
  const dispatched=call("send","cargo-bicycle-00","lunch");
  assert.equal(dispatched.cash,ready.cash);
  assert.equal(dispatched.order.payoutCents,2889);
  assert.equal(frontage(db,restaurantId).fleet,undefined);
  reject(()=>call("send","cargo-bicycle-00","lunch"),409);
  reject(()=>call("collect"),409);
  call("buy","string-mop-10");
  const clean=call("clean","string-mop-10");
  assert.equal(clean.sanitation,84);
  assert.equal(clean.order.vehicle,"cargo-bicycle-00");
  reject(()=>call("clean","string-mop-10"),409);
  now=dispatched.order.returnsAt;
  assert.equal(call("collect").cash,clean.cash+2889);
  reject(()=>call("collect"),409);
  assert.equal(frontage(db,restaurantId).fleet,"cargo-bicycle-00");
  db.prepare("UPDATE restaurants SET treasury_cents=0 WHERE id=?").run(restaurantId);
  const next=call("clean","string-mop-10");
  assert.equal(next.cash,0);
  assert.equal(next.sanitation,88);
  assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(account.characterId).cash_cents,registry.startingCashCents);
});

test("opening list and Blender exports agree on each style, price, action, dimension and digest",()=>{
  const dir="artwork/3d/operations/";
  const index=JSON.parse(readFileSync(dir+"index.json","utf8"));
  assert.equal(index.items.length,registry.supplies.length);
  const keys=new Set();
  for (const [i,item] of index.items.entries()){
    const {variants,sha256,...definition}=item;
    const {variants:stock,...game}=registry.supplies[i];
    assert.deepEqual(definition,game);
    assert.equal(variants.length,6);
    assert(index.actions[item.motion]);
    const file=readFileSync(dir+item.code+".glb");
    assert.equal(createHash("sha256").update(file).digest("hex"),sha256);
    const doc=JSON.parse(file.subarray(20,20+file.readUInt32LE(12)).toString());
    assert.equal(doc.scenes[0].nodes.length,6);
    for (const [j,v] of variants.entries()) {
      const {size,pivots,shaft,...spec}=v;
      if(shaft)assert(shaft.length===3 && shaft.every(Number.isFinite));
      assert.deepEqual(spec,stock[j]);
      assert(!keys.has(v.key));keys.add(v.key);
      assert(size.every(a=>a>0)&&Math.abs(Math.max(...size)-item.metres)<.0002,item.id);
      const node=doc.nodes[doc.scenes[0].nodes[j]];
      assert.equal(node.name,"V"+j);
      assert.deepEqual(node.children.map(n=>doc.nodes[n].name),pivots);
      if(j>1)assert(v.priceCents>variants[j-2].priceCents);
      if(["fleet","display","personal"].includes(bay(item))){
        const personal=bay(item)==="personal";
        assert(v.stats.monthlyCents>0);
        if(personal){
          assert.deepEqual(Object.keys(v.stats).sort(),["age","maxMph","monthlyCents","xpPercent"]);
          assert(v.stats.maxMph>50 && v.stats.maxMph<=80);
          assert(Number.isInteger(v.stats.xpPercent)&&v.stats.xpPercent>0&&v.stats.xpPercent<=20);
          if(j>1)assert(v.stats.xpPercent>=stock[j-2].stats.xpPercent);
          assert.equal(v.stats.monthlyCents,250+40*v.stats.age+5*v.stats.age**2);
          if(v.priceCents<=45_000)assert(item.recipe==="mini"&&v.stats.age>=20);
          if(["tuner","rally","wedge","hyper"].includes(item.recipe))assert(v.priceCents>=165_000);
        }else{
          assert.deepEqual(Object.keys(v.stats).sort(),["form","function","monthlyCents"]);
          for (const key of ["form","function"])assert(v.stats[key]>=0 && v.stats[key]<=10);
          assert.equal(v.stats.function===0,bay(item)==="display");
          assert.equal(v.stats.function===10,item.recipe==="reefer");
          assert.equal(v.stats.monthlyCents,Math.round(v.priceCents/100));
          if(j>1)assert(v.stats.form>=stock[j-2].stats.form && v.stats.function>=stock[j-2].stats.function);
        }
      }
    }
  }
  assert.equal(keys.size,1584);
});

test("all six finishes of the rebuilt supply designs retain their geometry and working joints",()=>{
  const folder="artwork/3d/operations/";
  const index=JSON.parse(readFileSync(folder+"index.json","utf8"));
  const codes=new Set("O003 O004 O005 O006 O007 O008 O009 O010 O013 O015 O017 O020 O021 O022 O023 O025 O026 O027 O029 O031 O035 O036 O038 O042 O047 O055 O056 O057 O058 O059 O060 O062 O087 O101 O109 O111 O138 O140 O185 O201 O204 O206 O208 O212 O214 O219 O230 O231 O238 O251".split(" "));
  const hinges=new Map([["O057","lid"],["O059","lid"],["O101","drop"],["O219","drop"],["O015","gate"],["O208","rotor"]]);
  let count=0;
  for(const item of index.items.filter(v=>codes.has(v.code))){
    const glb=readFileSync(folder+item.code+".glb");
    const model=JSON.parse(glb.subarray(20,20+glb.readUInt32LE(12)));
    const bin=glb.subarray(28+glb.readUInt32LE(12));
    const masks=[];
    for(const [i,root] of model.scenes[0].nodes.entries()){
      const nodes=model.nodes[root].children.map(n=>model.nodes[n]);
      const mask=silhouette(model,bin,nodes,item.metres);
      for(const [j,other] of masks.entries()){
        const changed=shapeDifference(mask,other);
        assert(changed>=.05,`${item.variants[i].key} and ${item.variants[j].key} differ by only ${(changed*100).toFixed(1)}% in silhouette`);
      }
      masks.push(mask);
      const pieces=nodes.flatMap(node=>model.meshes[node.mesh].primitives);
      const triangles=pieces.reduce((n,p)=>n+model.accessors[p.indices].count/3,0);
      const [x,y,z]=item.variants[i].size;
      // In square metres, the same bounding surface used in ASSET_AUDIT.
      assert(triangles/(2*(x*y+x*z+y*z))>=87.7,item.variants[i].key);
      if(hinges.has(item.code))assert(nodes.some(n=>n.name===hinges.get(item.code)),item.id);
      if(item.bay==="fleet"||item.bay==="display"){
        assert.equal(nodes.filter(n=>/^wheel[0-3]$/.test(n.name)).length,4);
        assert(pieces.every(p=>model.materials[p.material].name==="Coachwork"&&p.attributes.NORMAL!==undefined));
      }
      count++;
    }
  }
  assert.equal(count,300);
});


test("personal car XP is independent of parking and restaurant fleet operations",t=>{
  const db=createDatabase(":memory:",registry);
  const live=new LiveService(db,registry,10,5);
  t.after(()=>{live.stop();db.close();});
  const r=db.prepare("SELECT id,region_id FROM restaurants LIMIT 1").get();
  const owner=create(db,"venue_owner").account, driver=create(db,"worker_driver").account;
  db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0,treasury_cents=1000000 WHERE id=?").run(owner.characterId,r.id);
  const sku="vesper-wedge-supercar-00";
  let now=Date.now();
  const delivery=8*21600000; // Standard Vesper
  const stock=garage(db,registry,driver,{action:"view"},delivery);
  const go=(action,route="lunch",who=driver,car=sku)=>garage(db,registry,who,{action,sku:car,route,restaurantId:r.id,
    revision:stock.revision,financing:"cash",...stock.offers.find(v=>v.sku===car)},delivery);
  const buy=(x,action="buy")=>supplier(db,registry,owner,{action,sku:x,restaurantId:r.id,route:"lunch"},now);
  const build=(bay,slot,sku,remove=false,who=owner)=>editParking(db,registry,who,r.id,{bay,slot,sku,remove});
  const reject=(fn,code=409)=>assert.throws(fn,e=>e.status===code);
  const layout=()=>getLayout(db,registry,r.id);
  assert.equal(layout().parking.length,4);
  assert.equal(layout().parkingOptions.length,36);
  reject(()=>build(0,"front","wheel-stop-00",false,driver),403);
  reject(()=>build(4,"front","wheel-stop-00"),400);
  reject(()=>build(0,"side","wheel-stop-00"),400);
  reject(()=>build(2,"front","wheel-stop-00"));
  assert.equal(build(0,"front","wheel-stop-00").costCents,2800);
  reject(()=>build(0,"front","wheel-stop-10"));
  build(0,"side","ev-charger-00");
  reject(()=>build(0,"side","bollard-00"));
  reject(()=>build(0,"space","",true));
  assert.equal(layout().parking[0].front,"wheel-stop-00");
  reject(()=>buy(sku),400);
  reject(()=>go("buy","",driver,"catering-van-00"),400);
  reject(()=>go("buy")); // A new character can't afford this car.
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(710_000,driver.characterId);
  assert.equal(go("buy").cash,60_000);
  reject(()=>go("buy"));
  for(const action of ["park","home","send","collect"])reject(()=>go(action),400);
  assert.equal(frontage(db,r.id).driver0,undefined);
  for(const supply of ["cargo-bicycle-00","display-roadster-00"]){
    buy(supply);
    buy(supply,"store");
  }
  const impact=garage(db,registry,driver,{action:"impact",sku,mph:40},delivery+2000);
  const shift=live.openShift(r.id,owner,2,2);
  live.join(owner,shift.id,{kind:"employee",roleId:"cook"});
  now=Date.now();
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)").run("job",driver.characterId,r.id,r.region_id,"server",Date.now());
  const joined=live.join(driver,shift.id,{kind:"employee",roleId:"server"});
  assert.equal(joined.carXp.percent,10);
  assert.equal(joined.snapshot.restaurant.frontage.driver0,sku);
  const paint=go("view").items.find(v=>v.sku===sku).paintSeed;
  assert.ok(paint>0);
  assert.equal(joined.snapshot.restaurant.frontage.paintSeeds.driver0,paint);
  const plate=driver.characterId.slice(10).replaceAll("-","").slice(0,12).toUpperCase();
  assert.equal(joined.snapshot.restaurant.frontage.plateIds.driver0,plate);
  assert.equal(joined.snapshot.restaurant.frontage.damage.driver0,impact.damage);
  assert.match(plate,/^[A-F0-9]{12}$/);
  assert.ok(!JSON.stringify(joined.snapshot.restaurant.frontage).includes(driver.characterId));
  assert.equal(joined.snapshot.layout.parking[0].vehicle,"");
  assert.equal(build(0,"front","",true).layout.parking[0].front,"");
  assert.equal(layout().parking[0].side,"ev-charger-00");
  buy("cargo-bicycle-00","select");
  buy("display-roadster-00","select");
  assert(!Object.keys(frontage(db,r.id)).some(k=>k.startsWith("driver")));
  assert.equal(live.join(driver,shift.id,{kind:"employee",roleId:"server"}).carXp.percent,10);
  const a=buy("cargo-bicycle-00","send");
  assert.equal(a.order.payoutCents,2862);
  reject(()=>buy("cargo-bicycle-00","store"));
  build(2,"space","accessible-parking-bay-00");
  assert.equal(frontage(db,r.id).driver2,sku);
  assert.equal(frontage(db,r.id).paintSeeds.driver2,paint);
  assert.deepEqual(frontage(db,r.id).plateIds,{driver2:plate});
  now=a.order.returnsAt;
  buy("","collect");
  assert.equal(buy("cargo-bicycle-00","send").order.payoutCents,a.order.payoutCents);
  const wagon="boardwalk-surf-wagon-00";
  const next=go("buy","",driver,wagon);
  assert.equal(next.items.find(item=>item.bay==="personal").xpPercent,6);
  assert.equal(live.join(driver,shift.id,{kind:"employee",roleId:"server"}).carXp.percent,10);
  assert.equal(go("select").items.find(item=>item.bay==="personal").sku,sku);
  db.prepare("UPDATE characters SET cash_cents=0 WHERE id=?").run(driver.characterId);
  reject(()=>go("buy","",driver,"puddlejumper-city-car-00"));
  assert.equal(go("view").items.length,2);
});

test("personal kit has a monthly rate and equipping it never deducts upkeep from action rewards",t=>{
  const db=createDatabase(":memory:",registry);
  const live=new LiveService(db,registry,10,5);
  t.after(()=>{live.stop();db.close();});
  const {account}=create(db,"pen_user");
  const pen=registry.roleEquipmentById.get("server-click-pen");
  assert.equal(pen.monthlyCents,18);
  assert(!pen.upkeepCents);
  const range=registry.furnitureById.get("range");
  assert.equal(range.upkeepCents,960);
  for(const item of [...registry.content.furniture,...registry.content.construction.surfaces]){
    for(const val of [item.ratings.form,item.ratings.function])assert(Number.isInteger(val)&&val>=0&&val<=10);
  }
  const key=account.characterId;
  db.prepare("INSERT INTO character_inventory(character_id,item_id,quantity,acquired_at,updated_at) VALUES(?,?,1,0,0)").run(key,pen.id);
  const money=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(key).cash_cents;
  const reward=(role)=>live.finishTask({id:"sample",service_shift_id:"sample-shift",owner_role_id:role,
    activity_id:role==="server"?"server-seat-order":"cook-prep",context_json:"{}"},{},key,80);
  const start=money();
  reward("server");
  assert.equal(money(),start);
  db.prepare("INSERT INTO character_role_loadouts VALUES(?,?,?,?,0)").run(key,"server","server-order",pen.id);
  reward("cook");
  assert.equal(money(),start);
  reward("server");
  assert.equal(money(),start,"neither task volume nor tool use moves the wallet");
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM character_inventory_events WHERE action='upkeep' AND character_id=?").get(key).n,0);
  assert.equal(db.prepare("SELECT quantity FROM character_inventory WHERE character_id=?").get(key).quantity,1);
});

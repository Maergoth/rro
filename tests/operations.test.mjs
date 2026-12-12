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
import { supplier,frontage,bay } from "../dist/server/supplier.js";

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
  const look={head:19,hair:20,tone:9,broad:true,beard:3,primary:"012345",secondary:"ffffff",hair_primary:"aabbcc",hair_secondary:"778899",top:2,apron:1,legs:1,shoes:0,earrings:false,towel:true};
  const patch=creator=>call("character/appearance","PATCH",{creator});
  assert.deepEqual((await (await patch(look)).json()).appearance.creator,look);
  for (const bad of [{head:20},{hair:-1},{tone:99},{hair_secondary:"0"},{tray:true},{size:1.16},{cashCents:12345},{broad:1},{top:.5}])
    assert.equal((await patch({...look,...bad})).status,400);
  const item={roleId:"server",slotId:"server-order",itemId:"server-click-pen"};
  const receipt=await(await call("character/inventory/purchase","POST",item)).json();
  assert.equal(receipt.cashCents,3500000-receipt.totalCostCents);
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
  assert.deepEqual(person.equippedItemIds,[item.itemId]);
  for (const key of ["wallet","cashCents","creator_json","inventory","loadouts"]) assert(!(key in person));
});

test("supplier, parking, cleaning and delivery are owner scoped, timed and atomic",t=>{
  const db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const {account}=create(db,"owner_test"), other=create(db,"courier_test");
  const restaurantId=db.prepare("SELECT id FROM restaurants LIMIT 1").get().id;
  db.prepare("UPDATE restaurants SET owner_character_id=?,treasury_cents=1000000,sanitation=80 WHERE id=?").run(account.characterId,restaurantId);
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
  assert.equal(dispatched.cash,ready.cash-248);
  assert.equal(dispatched.order.payoutCents,2754);
  assert.equal(frontage(db,restaurantId).fleet,undefined);
  reject(()=>call("send","cargo-bicycle-00","lunch"),409);
  reject(()=>call("collect"),409);
  call("buy","string-mop-10");
  const clean=call("clean","string-mop-10");
  assert.equal(clean.sanitation,84);
  assert.equal(clean.order.vehicle,"cargo-bicycle-00");
  reject(()=>call("clean","string-mop-10"),409);
  now=dispatched.order.returnsAt;
  assert.equal(call("collect").cash,clean.cash+2754);
  reject(()=>call("collect"),409);
  assert.equal(frontage(db,restaurantId).fleet,"cargo-bicycle-00");
  db.prepare("UPDATE restaurants SET treasury_cents=0 WHERE id=?").run(restaurantId);
  reject(()=>call("clean","string-mop-10"),409);
  assert.equal(call("view").sanitation,84);
  assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(account.characterId).cash_cents,3500000);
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
      if(bay(item)==="fleet")assert(v.stats.rangeKm>0 && v.stats.tripCostCents>0 && v.stats.deliveryCapacity>=2);
    }
  }
  assert.equal(keys.size,1512);
});

import assert from "node:assert/strict";
import {once} from "node:events";
import {randomUUID} from "node:crypto";
import {atSign} from "./property-walk.mjs";
import {housingParcels} from "../dist/server/housing.js";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {draftRevision} from "../dist/server/character-checkout.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {migrateStyles,styleRatings} from "../dist/server/style-shop.js";
import {purchaseInventoryItem} from "../dist/server/inventory-service.js";
import {walkToFamily} from "./property-walk.mjs";
const registry=loadContent();
const look={head:13,hair:23,tone:6,broad:true,beard:2,primary:"985512",secondary:"ffffff",
  hair_primary:"4b2818",hair_secondary:"66330a",top:0,apron:2,legs:0,shoes:0,earrings:false,towel:false};
const starter={starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
  skills:["cook-fundamental-1"]};
const car={bike:true};

async function fixture(t) {
  const db=createDatabase(":memory:",registry);
  const live=new LiveService(db,registry,10,5);
  const server=createHttpServer(db,registry,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop();db.close();});
  const {sessionToken,account}=signup(db,registry,{username:"style_test",email:"shop@example.invalid",displayName:"Scout",password:"Restaurant2026!"});
  const request=async (route,body,status=200,method=body?"POST":"GET")=>{
    const res=await fetch("http://127.0.0.1:"+server.address().port+"/v1/"+route,{
      method,headers:{authorization:"Bearer "+sessionToken,"content-type":"application/json"},body:JSON.stringify(body)
    });
    const value=await res.json();
    assert.equal(res.status,status,route+" "+JSON.stringify(body)+" "+JSON.stringify(value.error));
    return value;
  };
  const shop=(action,itemId,extra={},status)=>request("character/style-shop",{action,itemId,...extra},status);
  const read=async ()=>(await request("bootstrap")).character;
  const patch=(creator,status)=>request("character/appearance",{creator},status,"PATCH");
  const id=account.characterId;
  async function wardrobe(count=1){
    if(count>1){
      const regionId="us-mid-atlantic";
      const {vacant:[lot],listings}=housingParcels(db,regionId,"city","single");
      await request("commute",atSign(regionId,lot));
      const studio=await request("housing",{action:"rent",version:0,regionId,area:"city",listingId:"studio",
        parcel:{lot,shape:"single"},expectedCents:-listings.find(l=>l.id==="studio").rentCents});
      const layout=studio.home.layout;
      for(let i=0;i<count;i++)layout.objects.push({id:"new-"+i,definitionId:"wardrobe",x:i%3*2,y:Math.floor(i/3)*2,rotation:0});
      await request("housing",{action:"save",version:studio.version,regionId,layout});
    }
    if(count===1)walkToFamily(db,{account,sessionToken});
    const {visitId,version,data}=await request("housing/visits",{action:"enter",ownerId:id});
    const cabinets=data.home.layout.objects.filter(o=>o.definitionId==="wardrobe");
    assert.equal(cabinets.length,count);
    return (operation,itemId,status=200,extra={})=>{
      const hanger=db.prepare("SELECT wardrobe_id FROM home_wardrobe_slots WHERE character_id=? AND item_id=?").get(id,itemId??"");
      const cabinet=cabinets.find(piece=>piece.id===hanger?.wardrobe_id)??cabinets[0];
      return request("housing/visits",{action:"wardrobe",ownerId:id,visitId,version,operation,itemId,wardrobeId:cabinet.id,
        x:cabinet.x+.5,y:cabinet.y+1.5,floor:0,yaw:0,revision:draftRevision(db,id),...extra},status);
    };
  }
  return {db,live,account,id,request,shop,read,patch,wardrobe};
}

test("all 24 haircuts are free at creation and old apron choices remain valid",async t=>{
  const {patch,read}=await fixture(t);
  const initial=await read();
  assert.ok(initial.styleShop.catalog.every(item=>item.kind==="clothes" || item.kind==="accessory"));
  for (let hair=0;hair<24;hair++) {
    const saved=await patch({...look,hair,apron:undefined});
    assert.deepEqual(saved.appearance.creator,{...look,hair});
    assert.equal(saved.appearance.hairStyle,"cut-"+hair);
    assert.equal(saved.cashCents,initial.cashCents);
    assert.deepEqual(saved.styleShop.owned,[]);
    assert.equal(saved.personalUpkeep.totalCents,0);
  }
  for (const apron of [0,1]) assert.equal((await patch({...look,apron})).appearance.creator.apron,apron);
  await patch({...look,apron:3},400);
});

test("training assigns the first strongest role, spending persists and clothing ownership cannot be forged",async t=>{
  const {read,patch,shop,request,db,id,wardrobe}=await fixture(t);
  const initial=await patch(look);
  assert.equal(initial.styleShop.pending,false);
  assert.deepEqual(initial.styleShop.owned,[]);
  await shop("buy","towel",{},409);
  await shop("continue",undefined,{},409);
  for (const item of initial.styleShop.catalog.filter(i=>i.kind!=="accessory")) {
    await patch({...look,[item.field]:item.value},403);
  }
  await patch({...look,towel:true},400);
  await patch({...look,earrings:true},400);
  await patch({...look,hair:24},400);
  await request("character/appearance",{hairStyle:" cut-23"},400,"PATCH");
  await request("character/train",starter);
  await shop("buy","towel",{},409);
  const trained=await request("character/starting-car",car);
  assert.equal(trained.cashCents,initial.cashCents);
  assert.equal(trained.personalUpkeep.totalCents,0);
  assert.equal(trained.training.classLabel,"Cook");
  assert.equal(trained.styleShop.roleId,"cook");
  assert.equal(trained.activeRoleId,"cook");
  assert.equal(trained.styleShop.pending,true);
  assert.equal(trained.chooseTeam,true);
  await shop("equip","top-1",{},403);
  await shop("buy","missing",{},404);
  await shop("buy","hair-23",{},404);
  await shop("buy","apron-1",{},404);
  assert.deepEqual(trained.styleShop.wardrobe,{capacity:0,used:0,free:0});
  assert.equal((await shop("buy","top-1",{},409)).error.message,"Wardrobe full");
  assert.equal((await read()).cashCents,trained.cashCents);
  const rail=await wardrobe();
  const bought=await shop("buy","top-1",{priceCents:0});
  assert.deepEqual(bought.styleShop.wardrobe,{capacity:6,used:1,free:5});
  assert.equal(bought.cashCents,trained.cashCents-9500);
  assert.equal(bought.personalUpkeep.totalCents,190);
  assert.deepEqual(bought.appearance.creator,look);
  await shop("buy","top-1",{},409);
  assert.deepEqual((await read()).styleShop.owned,["top-1"]);
  await shop("equip","top-1",{wardrobe:true},403);
  await patch({...look,top:1},403);
  const worn=await rail("equip","top-1");
  assert.deepEqual(worn.appearance.creator,{...look,top:1});
  assert.equal(worn.appearance.hairStyle,"cut-23");
  const revised=await patch({...look,hair:19,top:1,head:9});
  assert.equal(revised.appearance.creator.head,9);
  await patch(look,403);
  await shop("unequip","top-1",{},403);
  const basic=await rail("unequip","top-1");
  assert.deepEqual(basic.appearance.creator,{...look,hair:19,head:9});
  assert.equal(basic.cashCents,trained.cashCents-9500);
  assert.equal((await read()).personalUpkeep.totalCents,190);
  assert.equal((await read()).styleShop.pending,true);
  await shop("continue");
  assert.equal((await read()).styleShop.pending,false);
  db.prepare("UPDATE characters SET cash_cents=10 WHERE id=?").run(id);
  await shop("buy","nose-ring",{},409);
  assert.equal((await read()).cashCents,10);
  await request("career/reset",{generation:1,confirm:"START OVER"});
  const reset=await read();
  assert.equal(reset.training.starter,true);
  assert.deepEqual(reset.styleShop.owned,[]);
  assert.equal(reset.personalUpkeep.totalCents,0);
  assert.equal(reset.appearance.creator,null);
  await shop("buy","towel",{},409);
});

test("a purchase hangs clothes immediately, packed items count and a sale returns half the receipt exactly once",async t=>{
  const {request,shop,read,wardrobe,db,id}=await fixture(t);
  await request("character/train",starter);
  await request("character/starting-car",car);
  const rail=await wardrobe();
  db.prepare("UPDATE character_attributes SET value=20 WHERE character_id=?").run(id);
  const before=await read();
  const first=await shop("buy","top-1");
  const price=before.cashCents-first.cashCents;
  assert.ok(price<9500);
  assert.equal(first.styleShop.resaleCents["top-1"],Math.floor(price/2));
  assert.equal(db.prepare("SELECT hanger FROM home_wardrobe_slots WHERE character_id=? AND item_id='top-1'").get(id).hanger,0);
  for(let i=2;i<=6;i++)await shop("buy","top-"+i);
  const full=await rail("open");
  assert.deepEqual(full.slots,["top-1","top-2","top-3","top-4","top-5","top-6"]);
  assert.deepEqual(full.styleShop.wardrobe,{capacity:6,used:6,free:0});
  await rail("equip","top-1");
  await rail("sell","top-1",409);
  await rail("pack","top-1",409);
  await rail("unequip","top-1");
  const packed=await rail("pack","top-1");
  assert.deepEqual(packed.packed,["top-1"]);
  assert.equal((await shop("buy","top-7",{wardrobeId:"fake",capacity:999},409)).error.message,"Wardrobe full");
  const cart={revision:packed.draftRevision,changes:["charm","top-7"].map(itemId=>({kind:"style",action:"buy",itemId}))};
  assert.equal((await request("character/checkout",cart,409)).error.message,"Wardrobe full");
  const unchanged=await read();
  assert.equal(unchanged.cashCents,full.cashCents);
  assert.deepEqual(unchanged.styleShop.owned,full.styleShop.owned);
  db.prepare("UPDATE character_attributes SET value=5 WHERE character_id=?").run(id);
  await shop("sell","top-1",{},400);
  await rail("sell","top-1",409,{revision:full.draftRevision});
  const sale=await rail("sell","top-1",200,{saleCents:1000000});
  assert.equal(sale.saleCents,Math.floor(price/2));
  assert.equal(sale.cashCents,full.cashCents+sale.saleCents);
  assert.deepEqual(sale.packed,[]);
  assert.equal(sale.styleShop.wardrobe.free,1);
  await rail("sell","top-1",403);
  assert.equal((await read()).cashCents,sale.cashCents);
  await shop("buy","top-1");
  await rail("sell","top-1",409,{revision:packed.draftRevision});
  const soldAgain=await rail("sell","top-1");
  assert.equal(soldAgain.saleCents,4750);
  assert.equal(soldAgain.slots[0],"");
});

test("checkout and saved appearance cannot silently wear a garment or change back to the default",async t=>{
  const {request,read,wardrobe,shop,patch}=await fixture(t);
  await patch(look);
  await request("character/train",starter);
  await request("character/starting-car",car);
  const rail=await wardrobe();
  const start=await read();
  const buy={kind:"style",action:"buy",itemId:"top-1"};
  const equip={...buy,action:"equip",wardrobeId:"family-5"};
  await request("character/checkout",{revision:start.draftRevision,changes:[buy,equip]},403);
  await request("character/checkout",{revision:start.draftRevision,changes:[buy],creator:{...look,top:1}},403);
  assert.equal((await read()).cashCents,start.cashCents);
  assert.deepEqual((await rail("open")).slots,Array(6).fill(""));
  const paid=await shop("buy","top-1");
  await request("character/checkout",{revision:paid.draftRevision,changes:[equip]},403);
  await request("character/appearance",{outfit:"chef-coat"},403,"PATCH");
  const worn=await rail("equip","top-1");
  await request("character/checkout",{revision:worn.draftRevision,changes:[],creator:look},403);
  assert.equal((await read()).appearance.creator.top,1);
});

test("every style grants the advertised tenth, including stacked Charisma bonuses",async t=>{
  const {shop,request,db,id,wardrobe}=await fixture(t);
  await request("character/train",starter);
  const {styleShop}=await request("character/starting-car",car);
  const rail=await wardrobe();
  for(const item of styleShop.catalog){
    assert.match(item.effect,/^\+\d+\.\d [A-Z][a-z]+$/);
    assert.equal(item.effect.toLowerCase(),"+"+item.rating.value/25+" "+item.rating.stat);
  }
  for(const key of ["top-8","opal-cuff"]){
    assert.equal(styleShop.catalog.find(item=>item.id===key).effect,"+0.6 Charisma");
    await shop("buy",key);
    if(key==="top-8")await rail("equip",key);
    else await shop("equip",key);
  }
  assert.equal(styleRatings(db,id).charisma/25,1.2);
});

test("casual clothing bonuses follow the worn outfit and never occupy carry space",async t=>{
  const {patch,shop,request,db,id,wardrobe}=await fixture(t);
  await request("character/train",starter);
  const buyer=await request("character/starting-car",car);
  const clothes=buyer.styleShop.catalog.filter(item=>item.kind==="clothes");
  db.prepare("UPDATE characters SET cash_cents=2000000 WHERE id=?").run(id);
  const rail=await wardrobe(5);
  assert.deepEqual(["top","legs","shoes"].map(field=>clothes.filter(item=>item.field===field).length),[16,8,6]);
  assert.equal(new Set(clothes.map(it=>it.label)).size,clothes.length);
  for(const item of clothes) {
    assert.equal(item.id,item.field+"-"+item.value);
    assert.ok(item.priceCents>0 && item.monthlyCents>0);
    await shop("buy",item.id);
  }
  assert.deepEqual(styleRatings(db,id),{});
  const worn=await rail("equip","top-1");
  assert.deepEqual(worn.styleShop.wardrobe,{capacity:30,used:30,free:0});
  assert.equal(worn.appearance.creator.apron,2);
  assert.deepEqual(styleRatings(db,id),{dexterity:10});
  await rail("equip","top-2");
  assert.deepEqual(styleRatings(db,id),{charisma:7.5});
  await rail("unequip","top-1",409);
  await rail("equip","legs-1");
  assert.deepEqual(styleRatings(db,id),{charisma:15});
  const full=await rail("equip","shoes-1");
  assert.deepEqual(styleRatings(db,id),{charisma:15,dexterity:10});
  assert.deepEqual(full.styleShop.carried,[]);
  assert.equal((await rail("equip","legs-2")).appearance.creator.legs,2);
  assert.equal(styleRatings(db,id).stamina,12.5);
  for (const item of clothes) {
    const account=await rail("equip",item.id);
    assert.equal(account.appearance.creator[item.field],item.value);
    assert.ok(styleRatings(db,id)[item.rating.stat]>=item.rating.value);
  }
  await patch({...look,shoes:1},403);
  await rail("unequip","top-16");
  await rail("unequip","legs-8");
  await rail("equip","shoes-1");
  assert.deepEqual(styleRatings(db,id),{dexterity:10});
  await rail("unequip","shoes-1");
  await patch(look);
  assert.deepEqual(styleRatings(db,id),{});
});

test("the 4 by 3 carry grid rejects overlaps, bad cells and duplicates, and storage removes bonuses",async t=>{
  const {read,shop,request,db,id}=await fixture(t);
  await request("character/train",starter);
  await request("character/starting-car",car);
  const items=(await read()).styleShop.catalog.filter(i=>i.kind==="accessory");
  assert.ok(items.filter(i=>!i.worn).reduce((sum,item)=>sum+item.w*item.h,0)>12);
  await shop("equip","towel",{},403);
  for (const item of items) await shop("buy",item.id);
  assert.deepEqual(styleRatings(db,id),{});
  const first=await shop("equip","towel");
  assert.deepEqual(first.styleShop.carried,[{itemId:"towel",x:0,y:0}]);
  assert.deepEqual(first.appearance.accessories,["towel"]);
  assert.deepEqual(styleRatings(db,id),{dexterity:15});
  await shop("equip","towel",{},409);
  await shop("equip","towel",{x:0,y:0},409);
  for (const bad of [{x:1,y:1},{x:3,y:0},{x:0,y:2},{x:-1,y:0}])
    await shop("equip","pocket-notebook",bad,409);
  for (const bad of [{x:2},{x:.5,y:2},{x:1,y:"1"},{x:null,y:null}])
    await shop("equip","pocket-notebook",bad,400);
  await shop("equip","towel",{x:1,y:1});
  await shop("equip","towel",{x:0,y:0});
  await shop("equip","pocket-notebook");
  await shop("equip","earring-single");
  await shop("equip","nose-ring");
  await shop("equip","earring-pair",{x:0,y:2},400);
  assert.ok((await read()).styleShop.equipped.includes("earring-single"));
  await shop("equip","earring-pair");
  await shop("equip","lucky-coin",{x:1,y:2});
  await shop("equip","timer",{x:0,y:2},409);
  await shop("equip","puzzle-book",{},409);
  const full=await read();
  assert.deepEqual(full.styleShop.equipped,["earring-pair","lucky-coin","nose-ring","pocket-notebook","towel"]);
  assert.deepEqual(full.styleShop.carried.map(i=>i.itemId),["lucky-coin","pocket-notebook","towel"]);
  assert.equal(full.styleShop.owned.length,items.length);
  assert.deepEqual(styleRatings(db,id),{charisma:12.5,luck:17.5,intellect:15,dexterity:15});
  await shop("unequip","towel");
  await shop("equip","timer");
  assert.deepEqual(styleRatings(db,id),{charisma:12.5,luck:17.5,intellect:27.5});
  assert.equal((await read()).cashCents,full.cashCents);
});

test("checkout only adds items until explicitly worn, and swapping a belt leaves the bag and jewelry intact",async t=>{
  const {db,id,read,shop,request,patch,wardrobe}=await fixture(t);
  await patch(look);
  await request("character/train",starter);
  await request("character/starting-car",car);
  await wardrobe();
  const {styleShop,draftRevision}=await read();
  const belts=styleShop.catalog.filter(i=>i.worn && i.slot==="belt");
  assert.equal(belts.length,3);
  const selections=[...belts.map(i=>i.id),"legs-2","charm","opal-cuff","cedar-cologne","mint-balm","towel","socks","compression-socks"];
  await request("character/checkout",{revision:draftRevision,creator:look,changes:[
    ...selections.map(itemId=>({kind:"style",action:"buy",itemId})),
    {kind:"purchase",itemId:"server-click-pen",roleId:"server"}
  ]});
  const {character,inventory}=await request("bootstrap");
  assert.deepEqual(character.styleShop.owned,selections.sort());
  assert.equal(character.appearance.creator.legs,0);
  assert.deepEqual(character.styleShop.equipped,[]);
  assert.deepEqual(character.styleShop.carried,[]);
  assert.deepEqual(inventory.loadouts,[]);
  assert.deepEqual(styleRatings(db,id),{});
  await shop("equip","towel");
  await shop("equip","canvas-belt");
  await shop("equip","canvas-belt",{},409);
  await shop("equip","charm");
  await shop("equip","socks");
  assert.deepEqual(styleRatings(db,id),{stamina:15,luck:12.5,dexterity:15});
  await shop("equip","compression-socks");
  await shop("equip","mint-balm");
  await shop("equip","cedar-cologne");
  await shop("equip","opal-cuff");
  const swapped=await shop("equip","star-belt");
  assert.deepEqual(swapped.styleShop.equipped,["cedar-cologne","compression-socks","mint-balm","opal-cuff","star-belt","towel"]);
  assert.deepEqual(swapped.styleShop.carried,[{itemId:"towel",x:0,y:0}]);
  assert.deepEqual(swapped.appearance.accessories,swapped.styleShop.equipped);
  assert.deepEqual(styleRatings(db,id),{stamina:17.5,intellect:10,charisma:15,luck:15,dexterity:15});
  assert.equal(swapped.personalUpkeep.totalCents,character.personalUpkeep.totalCents);
  await shop("unequip","star-belt");
  assert.equal(styleRatings(db,id).luck,undefined);
});

test("an active employee cannot shop from a stale draft, a second window or the direct purchase service",async t=>{
  const {db,id,live,account,shop,request}=await fixture(t);
  await request("character/train",starter);
  await request("character/starting-car",car);
  await shop("continue");
  const pen={itemId:"server-click-pen",roleId:"server"};
  const initial=await request("bootstrap");
  assert.equal(initial.inventory.clockedIn,false);
  const draft={revision:initial.character.draftRevision,changes:[{kind:"purchase",...pen}]};
  live.ensureNpcShifts();
  const shift=live.listShifts()[0];
  const house=db.prepare("SELECT r.id,r.region_id FROM restaurants r JOIN service_shifts s ON r.id=s.restaurant_id WHERE s.id=?").get(shift.id);
  db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),id,house.id,house.region_id,"server",Date.now());
  live.join(account,shift.id,{kind:"employee",roleId:"server"});
  assert.equal((await request("bootstrap")).inventory.clockedIn,true);
  await request("character/inventory/purchase",pen,409);
  await request("character/checkout",draft,409);
  await request("character/checkout",{...draft,changes:[{kind:"style",action:"buy",itemId:"towel"}]},409);
  await shop("buy","towel",{},409);
  assert.throws(()=>purchaseInventoryItem(db,registry,account,pen),{status:409});
  const whileWorking=await request("character/inventory");
  assert.equal(whileWorking.cashCents,initial.inventory.cashCents);
  assert.deepEqual(whileWorking.ownedItems,[]);
  live.leave(account,shift.id);
  assert.equal((await request("character/inventory")).clockedIn,false);
  await request("character/checkout",draft);
  await request("character/inventory/purchase",{...pen,itemId:"server-palate-mints"},201);
  await shop("buy","towel");
  assert.equal((await request("character/inventory")).ownedItems.length,2);
});

test("a shift keeps the worn outfit while accessories remain changeable and scored live",async t=>{
  const {db,id,live,account,shop,request,wardrobe}=await fixture(t);
  await request("character/train",starter);
  await request("character/starting-car",car);
  await shop("buy","nose-ring");
  await shop("equip","nose-ring");
  const rail=await wardrobe();
  await shop("buy","top-1");
  await rail("equip","top-1");
  live.ensureNpcShifts();
  const shift=live.listShifts()[0];
  const restaurant=db.prepare("SELECT r.id,r.region_id FROM restaurants r JOIN service_shifts s ON r.id=s.restaurant_id WHERE s.id=?").get(shift.id);
  db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),id,restaurant.id,restaurant.region_id,"server",Date.now());
  live.join(account,shift.id,{kind:"employee",roleId:"server"});
  const presence=()=>live.snapshot(shift.id).presences.find(p=>p.characterId===id);
  assert.deepEqual(presence().accessories,["nose-ring"]);
  assert.equal(presence().creator.top,1);
  const taskId=live.createTask(shift.id,"server-contextual-greeting",null,null,{});
  const act=()=>{
    const current=live.snapshot(shift.id).tasks.find(task=>task.id===taskId);
    return live.handleCommand(account,{id:randomUUID(),type:"task.action",shiftId:shift.id,payload:{taskId,action:current.phase.actions[0]}});
  };
  const boosted=act();
  assert.deepEqual(boosted.gearStats,{dexterity:10,luck:10});
  assert.equal(boosted.accessoryBonus,1);
  await shop("unequip","nose-ring");
  await shop("unequip","top-1",{},403);
  assert.deepEqual(presence().accessories,[]);
  assert.equal(presence().creator.top,1);
  const regular=act();
  assert.deepEqual(regular.gearStats,{dexterity:10});
  assert.equal(boosted.score,regular.score+boosted.accessoryBonus-regular.accessoryBonus);
});

test("an old saved outfit keeps its unlocks and accessories with no debit or repeat grant",async t=>{
  const {db,id,read,request,shop,wardrobe}=await fixture(t);
  const legacy={...look,hair:19,apron:1,top:2,towel:true,earrings:true};
  // Existing accounts retain the original grant even after the starting budget changes.
  db.prepare("UPDATE characters SET creator_json=?,cash_cents=1000000 WHERE id=?").run(JSON.stringify(legacy),id);
  db.prepare("DELETE FROM application_meta WHERE key='style_shop_v1'").run();
  transaction(db,()=>migrateStyles(db));
  const after=await read();
  assert.deepEqual(after.appearance.creator,{...legacy,towel:false,earrings:false});
  assert.deepEqual(after.styleShop.owned,["earring-pair","top-2","towel"]);
  const insert=db.prepare("INSERT INTO style_items(character_id,item_id,price_cents) VALUES(?,?,?)");
  insert.run(id,"hair-19",7000);
  insert.run(id,"apron-1",4500);
  const previousShop=await read();
  assert.deepEqual(previousShop.styleShop.owned,after.styleShop.owned);
  assert.deepEqual(previousShop.personalUpkeep.items,after.personalUpkeep.items);
  assert.deepEqual(after.appearance.accessories,["earring-pair","towel"]);
  assert.deepEqual(after.styleShop.carried,[{itemId:"towel",x:2,y:0}]);
  assert.equal(after.cashCents,1000000);
  await request("character/train",starter);
  await request("character/starting-car",car);
  await shop("equip","towel",{x:0,y:0});
  assert.equal(styleRatings(db,id).charisma,20,"old earrings remain active after reclaiming their bag space");
  await shop("unequip","towel");
  const rail=await wardrobe();
  assert.equal((await rail("open")).slots[0],"top-2");
  const inherited=await rail("unequip","top-2");
  assert.equal(inherited.styleShop.resaleCents["top-2"],0);
  const sold=await rail("sell","top-2");
  assert.equal(sold.saleCents,0);
  assert.equal(sold.cashCents,inherited.cashCents);
  transaction(db,()=>migrateStyles(db));
  assert.deepEqual((await read()).appearance.accessories,["earring-pair"]);
});

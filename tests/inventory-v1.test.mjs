import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { createHttpServer } from "../dist/server/http-server.js";
import { oncePerOrder } from "../dist/server/commerce.js";
import { LiveService } from "../dist/server/live-service.js";
import { train } from "../dist/server/training.js";
import { buyStartingCar } from "../dist/server/starting-car.js";
import { gearForAction } from "../dist/server/gear-stats.js";
import { personalCosts } from "../dist/server/personal-upkeep.js";
import { isRestaurantTool, migratePersonalGear } from "../dist/server/work-gear.js";
import {
  equipInventoryItem,
  unequipInventoryItem,
  grantShiftLoot,
  MAX_LOOT_QUANTITY,
  getInventoryCatalog,
  getInventoryState,
  purchaseInventoryItem,
  useInventoryItem,
} from "../dist/server/inventory-service.js";

function expectApiError(status, operation) {
  assert.throws(operation, (error) => error && error.status === status);
}

test("the role-equipment catalog has durable icon identities and broad role coverage", () => {
  const registry = loadContent();
  const catalog = registry.content.roleEquipment;
  const baseRoles = registry.content.roles.filter((role) => role.kind === "base");
  assert.equal(catalog.schemaVersion, 1);
  assert.equal(catalog.items.length, 85);
  const stock=catalog.items.filter(item=>!item.edition);
  assert.equal(stock.length,45);
  assert.equal(stock.filter(item=>!item.restaurantOnly).length,6);
  assert.equal(new Set(stock.map((item) => item.iconId)).size, stock.length);
  const bonuses = { basic: 0.3, professional: 0.4, specialist: 0.5, premium: 0.6 };
  for (const item of catalog.items) {
    const base=stock.find(source=>source.id===item.artId);
    assert.equal(item.iconId,base.iconId);
    assert.equal(item.restaurantOnly,isRestaurantTool(item.id));
    assert.equal(item.restaurantOnly,base.restaurantOnly);
    if(item.lootOnly){
      assert.ok(item.edition);
      assert.equal(item.kind,"equipment");
      assert.equal(item.useEffects,undefined);
      assert.equal(item.allowedRoleIds.length,baseRoles.length);
      assert.equal(item.equipSlots.length,baseRoles.length);
      for(const [i,id] of item.allowedRoleIds.entries())
        assert.ok(catalog.roleSlots[id].includes(item.equipSlots[i]));
    }else{
      assert.ok(item.equipSlots.every(id=>base.equipSlots.includes(id)));
      assert.ok(item.allowedRoleIds.every(id=>base.allowedRoleIds.includes(id)));
    }
    if (!item.restaurantOnly) {
      assert.equal(item.upkeepCents,undefined);
      assert.equal(item.monthlyCents,Math.round(item.priceCents/50));
      assert.deepEqual(new Set(item.allowedRoleIds),new Set(baseRoles.map(r=>r.id)));
      assert.ok(item.preferredRoleIds.length && item.preferredRoleIds.every(r=>item.allowedRoleIds.includes(r)));
    }
    assert.deepEqual(Object.keys(item.roleStats), item.allowedRoleIds);
    if(item.id==="cook-four-channel-timer"){
      assert.deepEqual(item.equipSlots,[]);
      assert.deepEqual(item.roleStats,{cook:{}});
      continue;
    }
    for (const [role, stats] of Object.entries(item.roleStats)) {
      const expected=item.edition?{purple:0.9,orange:1.2}[item.rarity]:bonuses[item.qualityTier];
      assert.deepEqual(Object.values(stats).map(rating=>rating/25), [expected]);
      assert.ok(registry.roleById.get(role).attributeWeights[Object.keys(stats)[0]] > 0, item.id + " affects " + role);
    }
  }
  const light = registry.roleEquipmentById.get("magnetic-pocket-flashlight");
  assert.deepEqual(light.roleStats.dishwasher, { dexterity: 10 });
  assert.deepEqual(light.roleStats.server, { intellect: 10 });
  for (const role of baseRoles) {
    const starter=catalog.items.filter(item=>!item.restaurantOnly && item.allowedRoleIds.includes(role.id) && item.requiredRoleLevel===1);
    assert.deepEqual([...new Set(starter.map(item=>item.rarity))].sort(),["blue","green","orange","purple"]);
    assert.ok(starter.some(item=>item.kind==="consumable"&&!item.lootOnly));
    assert.ok(catalog.roleSlots[role.id]?.length >= 4, `${role.id} has a complete loadout`);
    assert.ok(starter.filter(item=>!item.lootOnly).length>=4, `${role.id} has personal shop choices`);
    assert.ok(catalog.items.some((item) => item.kind === "consumable" && item.allowedRoleIds.includes(role.id)), `${role.id} has consumables`);
  }
});

test("shop recommendations never gate a pen or candy for any duty",t=>{
  const reg=loadContent(),db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"test_shared",email:"jobs@test.invalid",displayName:"Jobs",password:"Restaurant2026!"});
  const itemId="server-click-pen",roleId="dishwasher",candy="manager-morale-candy-tin";
  purchaseInventoryItem(db,reg,account,{itemId,roleId});
  purchaseInventoryItem(db,reg,account,{itemId:candy,roleId,quantity:7});
  assert.deepEqual(getInventoryState(db,account).loadouts,[]);
  const pen=reg.roleEquipmentById.get(itemId);
  for(const roleId of Object.keys(reg.content.roleEquipment.roleSlots)){
    const slotId=reg.content.roleEquipment.roleSlots[roleId].find(s=>pen.equipSlots.includes(s));
    equipInventoryItem(db,reg,account,{itemId,roleId,slotId});
    assert.deepEqual(gearForAction(db,reg,account.characterId,roleId).stats,{intellect:7.5});
    assert.deepEqual(useInventoryItem(db,reg,account,{itemId:candy,roleId}).queuedStats,{charisma:7.5});
  }
});

test("the closet never enters a personal sale, reward, loadout, consumable queue or bill",t=>{
  const reg=loadContent(),db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"test_closet",email:"closet@test.invalid",displayName:"Closet",password:"Restaurant2026!"});
  const id=account.characterId;
  const before=getInventoryState(db,account);
  const costs=()=>personalCosts(db,reg,id).totalCents;
  const initial=costs();
  const catalog=getInventoryCatalog(db,reg,account);
  assert.deepEqual(catalog.items.map(item=>item.id),[
    "economy-nonslip-shoes","compression-service-shoes","manager-morale-candy-tin",
    "owner-tasting-notebook","server-click-pen","server-palate-mints",
  ]);
  assert.deepEqual(catalog.roleSlots.dishwasher,["dish-wash","dish-protective","dish-utility"]);
  const tools=reg.content.roleEquipment.items.filter(item=>item.restaurantOnly);
  assert.equal(tools.length,47);
  for (const item of tools) {
    const itemId=item.id,roleId=item.allowedRoleIds[0];
    const body={itemId,roleId,slotId:item.equipSlots[0]??"ignored",restaurantOnly:false};
    expectApiError(403,()=>purchaseInventoryItem(db,reg,account,body));
    for(const source of ["world","shift"])
      expectApiError(403,()=>grantShiftLoot(db,reg,account,itemId,roleId,0,source));
    db.prepare("INSERT INTO character_inventory VALUES(?,?,1,0,0)").run(id,itemId);
    expectApiError(403,()=>equipInventoryItem(db,reg,account,body));
    expectApiError(403,()=>useInventoryItem(db,reg,account,body));
  }
  db.prepare("INSERT INTO character_role_loadouts VALUES(?,'dishwasher','dish-wash','dish-high-pressure-nozzle',0)").run(id);
  db.prepare("INSERT INTO queued_gear(character_id,role_id,item_id,quantity) VALUES(?,'dishwasher','dish-enzymatic-detergent',2)").run(id);
  assert.deepEqual(getInventoryState(db,account),before);
  assert.equal(costs(),initial);
  assert.deepEqual(getInventoryCatalog(db,reg,account),catalog);
  assert.deepEqual(gearForAction(db,reg,id,"dishwasher").stats,{});
  // Existing limited editions remain owned when their model and slot change.
  grantShiftLoot(db,reg,account,"server-orbit-tray","server",0);
  db.prepare("INSERT INTO character_role_loadouts VALUES(?,'server','server-carry','server-orbit-tray',0)").run(id);
  const pen={itemId:"server-click-pen",roleId:"server",slotId:"server-order"};
  purchaseInventoryItem(db,reg,account,pen);
  equipInventoryItem(db,reg,account,pen);
  migratePersonalGear(db,reg);
  migratePersonalGear(db,reg);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM character_inventory").get().n,tools.length+2);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM queued_gear").get().n,0);
  assert.deepEqual(db.prepare("SELECT item_id FROM character_role_loadouts").all().map(r=>r.item_id),[pen.itemId]);
  equipInventoryItem(db,reg,account,{itemId:"server-orbit-tray",roleId:"server",slotId:"server-attire"});
});

test("limited edition spares cost the offer price and monthly upkeep for each copy but grant a single equipped bonus",t=>{
  const registry=loadContent(),db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const {account}=signup(db,registry,{username:"test_gear",email:"gear@test.invalid",displayName:"Gear",password:"Restaurant2026!"});
  const id=account.characterId;
  const catalog=()=>getInventoryCatalog(db,registry,account).items;
  const cash=()=>getInventoryState(db,account).cashCents;
  const costs=()=>personalCosts(db,registry,id).totalCents;
  assert.ok(catalog().every(item=>!item.lootOnly));
  const rewards=registry.content.roleEquipment.items.filter(i=>i.lootOnly);
  for(const item of rewards) {
    const roleId=item.allowedRoleIds[0],slotId=item.equipSlots[0],itemId=item.id;
    const body={itemId,slotId,roleId};
    const before=cash(),monthly=costs();
    expectApiError(403,()=>purchaseInventoryItem(db,registry,account,{...body,source:"shift",lootOnly:false,priceCents:1}));
    expectApiError(409,()=>equipInventoryItem(db,registry,account,body));
    const paid=item.priceCents/2;
    const receipt=grantShiftLoot(db,registry,account,item.id,roleId,paid);
    assert.equal(receipt.purchasedQuantity,1);
    assert.equal(cash(),before-paid);
    assert.equal(costs(),monthly+item.monthlyCents);
    assert.equal(catalog().find(i=>i.id===itemId).ownedQuantity,1);
    equipInventoryItem(db,registry,account,body);
    const spare=grantShiftLoot(db,registry,account,item.id,roleId,paid-1);
    assert.equal(spare.purchasedQuantity,1);
    assert.equal(spare.quantity,2);
    assert.equal(cash(),before-paid*2+1);
    assert.equal(catalog().find(i=>i.id===itemId).ownedQuantity,2);
    expectApiError(409,()=>equipInventoryItem(db,registry,account,body));
    assert.deepEqual(gearForAction(db,registry,id,roleId).stats,item.roleStats[roleId]);
    unequipInventoryItem(db,registry,account,body);
    assert.deepEqual(gearForAction(db,registry,id,roleId).stats,{});
    assert.equal(costs(),monthly+2*item.monthlyCents);
  }
  assert.equal(catalog().length,38);
  const events=db.prepare("SELECT * FROM character_inventory_events WHERE action='purchase'").all();
  assert.equal(events.length,rewards.length*2);
  for(const event of events) {
    assert.equal(event.quantity_delta,1);
    assert.deepEqual(JSON.parse(event.metadata_json),{unitPriceCents:-event.cash_delta_cents,source:"shift"});
  }
});

test("only a shift offer can add to a full shop stack and the inventory maximum still applies",t=>{
  const reg=loadContent(),db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"test_spare",email:"spare@test.invalid",displayName:"Spares",password:"Restaurant2026!"});
  const roleId="server";
  for(const itemId of ["server-click-pen","server-palate-mints"]){
    const item=reg.roleEquipmentById.get(itemId);
    const buy=()=>purchaseInventoryItem(db,reg,account,{roleId,itemId,source:"shift",priceCents:1});
    const grant=()=>grantShiftLoot(db,reg,account,itemId,roleId,11);
    purchaseInventoryItem(db,reg,account,{roleId,itemId,quantity:item.stackLimit});
    expectApiError(409,buy);
    const before=getInventoryState(db,account).cashCents;
    assert.equal(grant().quantity,item.stackLimit+1);
    expectApiError(409,buy);
    db.prepare("UPDATE character_inventory SET quantity=? WHERE item_id=? AND character_id=?").run(MAX_LOOT_QUANTITY,itemId,account.characterId);
    expectApiError(409,grant);
    assert.equal(getInventoryState(db,account).cashCents,before-11);
  }
});

test("shift redemption validates price, role, balance and ownership while leaving equip-level checks intact",t=>{
  const reg=loadContent(),db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"test_perk",email:"perk@test.invalid",displayName:"Perk",password:"Restaurant2026!"});
  const itemId="server-click-pen",roleId="server",slotId="server-order";
  reg.roleEquipmentById.get(itemId).requiredRoleLevel=2; // Exercise a future gated edition.
  const grant=(price,role=roleId)=>grantShiftLoot(db,reg,account,itemId,role,price);
  expectApiError(409,()=>purchaseInventoryItem(db,reg,account,{itemId,roleId}));
  for (const price of [-1,0.1,Number.NaN,reg.roleEquipmentById.get(itemId).priceCents+1])expectApiError(400,()=>grant(price));
  expectApiError(403,()=>grant(10,"invalid"));
  db.prepare("UPDATE characters SET cash_cents=0 WHERE id=?").run(account.characterId);
  expectApiError(409,()=>grant(1));
  assert.deepEqual(getInventoryState(db,account).ownedItems,[]);
  assert.equal(grant(0).quantity,1);
  expectApiError(409,()=>equipInventoryItem(db,reg,account,{roleId,itemId,slotId}));
  db.prepare("UPDATE role_progress SET level=2 WHERE role_id=? AND character_id=?").run(roleId,account.characterId);
  assert.equal(equipInventoryItem(db,reg,account,{roleId,itemId,slotId}).itemId,itemId);
});

test("personal inventory purchases, loadouts, uses, and sessions persist across server instances", async () => {
  const directory = mkdtempSync(join(tmpdir(), "rro-inventory-"));
  const databasePath = join(directory, "inventory.sqlite");
  const registry = loadContent();
  let db = createDatabase(databasePath, registry);
  const auth = signup(db, registry, {
    username: "inventory_tester",
    email: "inventory@test.invalid",
    displayName: "Inventory Tester",
    password: "Production!234",
  });

  try {
    const initial = getInventoryState(db, auth.account);
    assert.equal(initial.cashCents, 500_000);
    train(db, registry, auth.account.characterId, {
      starter: true, points: 1, strengths: ["intellect", "charisma", "dexterity", "luck", "stamina"],
      skills: ["server-timing-1"],
    });
    buyStartingCar(db, registry, auth.account.characterId, { sku: "puddlejumper-city-car-00" });
    const afterCar = initial.cashCents - 40_000;
    assert.equal(getInventoryState(db,auth.account).cashCents,afterCar);

    const penPurchase = purchaseInventoryItem(db, registry, auth.account, { itemId: "server-click-pen", roleId: "server", quantity: 1 });
    assert.equal(penPurchase.cashCents, afterCar - 882, "Charisma 6 saves 2% on the $9 pen");
    assert.equal(penPurchase.quantity, 1);
    const equipped = equipInventoryItem(db, registry, auth.account, { itemId: "server-click-pen", roleId: "server", slotId: "server-order" });
    assert.equal(equipped.slotId, "server-order");

    db.prepare("UPDATE role_progress SET level = 2 WHERE character_id = ? AND role_id = 'server'").run(auth.account.characterId);
    purchaseInventoryItem(db, registry, auth.account, { itemId: "owner-tasting-notebook", roleId: "server" });
    expectApiError(409, () => equipInventoryItem(db, registry, auth.account, { itemId: "owner-tasting-notebook", roleId: "server", slotId: "server-order" }));

    expectApiError(409, () => equipInventoryItem(db, registry, auth.account, { itemId: "server-click-pen", roleId: "cook", slotId: "cook-attire" }));
    expectApiError(403, () => purchaseInventoryItem(db, registry, auth.account, { itemId: "manager-incident-seal-kit", roleId: "manager" }));
    expectApiError(404, () => purchaseInventoryItem(db, registry, auth.account, { itemId: "manager-morale-candy-tin", roleId: "invalid" }));
    expectApiError(400, () => purchaseInventoryItem(db, registry, auth.account, { itemId: "server-palate-mints", roleId: "server", quantity: "3" }));
    expectApiError(404, () => purchaseInventoryItem(db, registry, auth.account, { itemId: "not-a-real-item", roleId: "server" }));

    purchaseInventoryItem(db, registry, auth.account, { itemId: "server-palate-mints", roleId: "server", quantity: 3 });
    const used = useInventoryItem(db, registry, auth.account, { itemId: "server-palate-mints", roleId: "server", quantity: 2 });
    assert.equal(used.remainingQuantity, 1);
    assert.deepEqual(used.queuedStats, { charisma: 7.5 });
    assert.deepEqual(used.appliedEffects, { guestPresentation: 5, serverComposure: 2 });
    expectApiError(409, () => useInventoryItem(db, registry, auth.account, { itemId: "server-click-pen", roleId: "server" }));
    expectApiError(409, () => useInventoryItem(db, registry, auth.account, { itemId: "server-palate-mints", roleId: "server", quantity: 2 }));

    const validBalance = db.prepare("SELECT cash_cents AS cashCents FROM characters WHERE id = ?").get(auth.account.characterId).cashCents;
    db.prepare("UPDATE characters SET cash_cents = 100 WHERE id = ?").run(auth.account.characterId);
    expectApiError(409, () => purchaseInventoryItem(db, registry, auth.account, { itemId: "economy-nonslip-shoes", roleId: "manager" }));
    assert.equal(db.prepare("SELECT cash_cents AS cashCents FROM characters WHERE id = ?").get(auth.account.characterId).cashCents, 100);
    db.prepare("UPDATE characters SET cash_cents = ? WHERE id = ?").run(validBalance, auth.account.characterId);

    db.close();
    db = createDatabase(databasePath, registry);
    const restored = getInventoryState(db, auth.account);
    assert.equal(restored.cashCents, afterCar - 7_987);
    assert.deepEqual(restored.queuedBoosts.map(row => ({ ...row })), [
      { roleId: "server", itemId: "server-palate-mints", quantity: 2 },
    ]);
    assert.deepEqual(restored.ownedItems.map(({ itemId, quantity }) => ({ itemId, quantity })), [
      { itemId: "owner-tasting-notebook", quantity: 1 },
      { itemId: "server-click-pen", quantity: 1 },
      { itemId: "server-palate-mints", quantity: 1 },
    ]);
    assert.deepEqual(restored.loadouts.map(({ roleId, slotId, itemId }) => ({ roleId, slotId, itemId })), [
      { roleId: "server", slotId: "server-order", itemId: "server-click-pen" },
    ]);

    const server = createHttpServer(db, registry, new LiveService(db,registry,10,5), undefined);
    await new Promise((resolve, reject) => {
      server.once("error", reject);
      server.listen(0, "127.0.0.1", resolve);
    });
    try {
      const address = server.address();
      assert.ok(address && typeof address === "object");
      const root = `http://127.0.0.1:${address.port}`;
      const denied = await fetch(`${root}/v1/character/inventory`);
      assert.equal(denied.status, 401);
      const headers = { authorization: `Bearer ${auth.sessionToken}` };
      const inventoryResponse = await fetch(`${root}/v1/character/inventory`, { headers });
      assert.equal(inventoryResponse.status, 200);
      const inventory = await inventoryResponse.json();
      assert.equal(inventory.ownedItems.length, 3);
      const catalogResponse = await fetch(`${root}/v1/character/inventory/catalog`, { headers });
      assert.equal(catalogResponse.status, 200);
      const catalog = await catalogResponse.json();
      assert.equal(catalog.items.length, 6);
      assert.equal(catalog.items.find((item) => item.id === "server-palate-mints").ownedQuantity, 1);

      const post = (path, body) => fetch(`${root}${path}`, {
        method: "POST",
        headers: { ...headers, "content-type": "application/json" },
        body: JSON.stringify(body),
      });
      const injected={itemId:"server-orbit-tray",roleId:"server",source:"shift",priceCents:0,lootOnly:false};
      assert.equal((await post("/v1/character/inventory/purchase",injected)).status,403);
      const setup=await (await fetch(root+"/v1/bootstrap",{headers})).json();
      assert.equal((await post("/v1/character/checkout",{revision:setup.character.draftRevision,
        changes:[{kind:"purchase",itemId:"server-palate-mints",roleId:"server"},{kind:"purchase",...injected}]})).status,403);
      assert.deepEqual(getInventoryState(db,auth.account),restored);
      assert.equal((await post("/v1/character/inventory/purchase", { itemId: "host-sanitizer-caddy-refill", roleId: "host-busser", quantity: 2 })).status,403);
      const purchase="/v1/character/inventory/purchase";
      const sweets={itemId:"manager-morale-candy-tin",roleId:"manager",quantity:2,
        expectedQuantity:0,operationId:"a".repeat(32)};
      const expectedPriceCents=getInventoryCatalog(db,registry,auth.account).items.find(i=>i.id===sweets.itemId).priceCents;
      assert.equal((await post(purchase,{...sweets,expectedPriceCents:1})).status,409);
      assert.equal((await post(purchase,{...sweets,operationId:"a"})).status,400);
      assert.deepEqual(getInventoryState(db,auth.account),restored);
      // Both clicks race for the same purchase. Discard both responses and
      // retry after reconnecting, then try a separate order with a stale count.
      const attempts=await Promise.all([post(purchase,sweets),post(purchase,sweets)]);
      assert.deepEqual(attempts.map(r=>r.status).sort(),[201,409]);
      assert.equal((await post(purchase,{...sweets,expectedQuantity:2})).status,409);
      assert.equal((await post(purchase,{...sweets,operationId:"b".repeat(32)})).status,409);
      assert.equal(getInventoryState(db,auth.account).cashCents,restored.cashCents-expectedPriceCents*2);
      const use="/v1/character/inventory/use",one={...sweets,expectedQuantity:2,quantity:1,operationId:"b".repeat(32)};
      const consume=await Promise.all([post(use,one),post(use,one)]);
      assert.deepEqual(consume.map(r=>r.status).sort(),[200,409]);
      const snapshot=getInventoryState(db,auth.account);
      assert.equal(snapshot.ownedItems.find(i=>i.itemId===one.itemId).quantity,1);
      assert.equal(snapshot.queuedBoosts.filter(i=>i.itemId===one.itemId).length,1);
      const unequipResponse = await post("/v1/character/inventory/unequip", { roleId: "server", slotId: "server-order" });
      assert.equal(unequipResponse.status, 200);
      const equipResponse = await post("/v1/character/inventory/equip", { itemId: "server-click-pen", roleId: "server", slotId: "server-order" });
      assert.equal(equipResponse.status, 200);
      const useResponse = await post("/v1/character/inventory/use", { itemId: "server-palate-mints", roleId: "server" });
      assert.equal(useResponse.status, 200);
      assert.equal((await useResponse.json()).remainingQuantity, 0);
    } finally {
      await new Promise((resolve) => server.close(resolve));
    }
    db.close();
    db=createDatabase(databasePath,registry);
    for(const letter of ["a","b"])expectApiError(409,()=>oncePerOrder(db,auth.account.id,
      {operationId:letter.repeat(32)},()=>assert.fail("Repeated a settled order after restart")));
  } finally {
    try { db.close(); } catch { /* The first instance may already be closed during reopen testing. */ }
    rmSync(directory, { recursive: true, force: true });
  }
});

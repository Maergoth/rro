import {itemMonthlyCents} from "../../dist/server/ratings.js";
import {compileWorkItems,personalRoleSlots} from "../../dist/server/work-gear.js";
import {gearStats} from "../../dist/server/gear-catalog.js";
// Offline dressing-room stock is a projection of the same content as bootstrap.
import fs from "node:fs";
import assert from "node:assert/strict";

const pack = id => JSON.parse(fs.readFileSync("packages/game-data/core/"+id+".json","utf8"));
const {items:stock,roleSlots:allSlots,shiftRewards} = pack("role-equipment");
const roles=new Map(pack("roles").map(role=>[role.id,role]));
const catalog=compileWorkItems(stock,shiftRewards);
const items=catalog.filter(item=>!item.restaurantOnly && !item.lootOnly);
const roleSlots=personalRoleSlots(allSlots,items);
const {startingCashCents} = pack("world-rules").player;
const models = JSON.parse(fs.readFileSync("artwork/3d/models/catalog.json","utf8")).models;
const wardrobe = JSON.parse(fs.readFileSync("artwork/3d/wardrobe/index.json","utf8"));
assert.equal(items.length,6);
for (const item of catalog) {
  item.roleStats=gearStats(item,roles);
  item.monthlyCents=itemMonthlyCents(item.priceCents);
  if(item.edition){
    const binding=wardrobe.editions[item.id];
    assert.equal(binding?.title,item.name,item.id);
    assert.equal(binding.set,item.edition.setName??"",item.id);
    assert.ok(wardrobe.parts[binding.model] && fs.existsSync("artwork/3d/wardrobe/"+binding.model+".glb"),item.id);
    assert.ok(fs.existsSync("artwork/3d/wardrobe/"+item.id+".webp"),item.id);
  }else{
    const m = models.find(m => m.id===item.id && m.key.startsWith("I"));
    assert.ok(m && (item.kind!=="equipment" || m.mounts?.length),item.id);
  }
  // Keep an ordinary fallback icon even for limited editions.
  assert.ok(fs.existsSync("apps/client-godot/assets/items/"+item.iconId.replaceAll(".","-")+".png"),item.iconId);
}
const target = "artwork/3d/shop.json";
const bytes = JSON.stringify({startingCashCents,roleSlots,items},null,2)+"\n";
if(process.argv.includes("--check"))assert.equal(fs.readFileSync(target,"utf8").replaceAll("\r\n","\n"),bytes,"Run node tools/three/shop.mjs");
else fs.writeFileSync(target,bytes);
console.log("Matched",items.length,"shop items and",shiftRewards.length,"shift rewards to icons and 3D models.", Object.keys(roleSlots).length,"roles.");

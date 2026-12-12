// Regenerate the preproduction checklist from the same enabled packs as the art queue.
import fs from "node:fs";
import assert from "node:assert/strict";
const read = path => JSON.parse(fs.readFileSync(path, "utf8"));
const data = "packages/game-data/";
const {furniture,roleItems} = read("planning/art-production.json");
const items = new Map();
for (const pack of read(data+"manifest.json").packs.filter(p=>p.enabled)) {
  for (const file of ["furniture.json","furniture-production.json"]) {
    const path = data+pack.directory+"/"+file;
    if (fs.existsSync(path)) for (const item of read(path)) items.set(item.id,item);
  }
}
const equipment = read(data+"core/role-equipment.json").items;
assert.equal(items.size, furniture.length);
assert.equal(equipment.length,roleItems.length);
const money = n => "$"+(n/100).toFixed(2);
const out = [
  "# Sprite production list",
  "",
  "This is the work order. For results, see the [README](../README.md). Review against the [projection and art specification](../docs/SPRITE_SPEC.md). Prices are catalog prices in game currency. Counts include shared items once.",
  "",
  "## Batch order",
  "",
  "1. Inspect F001–020. Retain the existing 20 overhead PNGs and build their four isometric views.",
  "2. Complete F021–046. Check distinctive appliances, service counters and small fixtures.",
  "3. Work through F047–226 in 30 six-piece families. Compare each family by price before moving to the next batch. Confirm that the cheapest and most expensive versions read differently at shop scale.",
  "4. Finish F227–229, the Summer Street Fair set. Test the wide cart and tall canopy for clipping.",
  "5. Produce I001–045 as individual transparent icons. Check shared items, each role and consumables at 66 px.",
  "6. Validate the two furniture sets and the inventory separately. Check anchors, dimensions, transparency, bindings and hashes. Inspect contact sheets and run native import before the renderer handoff.",
  "",
  "## Furniture · "+items.size+" overhead PNGs and "+(items.size*4)+" isometric views",
  "",
  "The asset key in every row names the overhead file in `apps/client-godot/assets/objects/generated/<key>.png` and its four planned pictures in `artwork/isometric/<key>/{0,90,180,270}.png`. The first size applies at 0° and 180°. The second applies at 90° and 270°. A dash means the definition does not set a seat count.",
];
for(const f of furniture){
  const n=f.sequence, item=items.get(f.id);
  const title = n===1?"Retained overhead art":n===21?"Individual production designs":n===227?"Summer Street Fair":
    n>=47 && n<227 && (n-47)%6===0 ? "Family "+(1+(n-47)/6)+" · "+f.name.replace(/^Essential /,"") : null;
  if (title) out.push("", "### "+title, "", "| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |","|---|---|---|---|---:|---|---:|---|");
  const {width:w,height:d}=f.footprint;
  out.push("| F"+String(n).padStart(3,"0")+" | "+f.name+" | `"+f.id+"` | "+f.tier+" | "+money(item.costCents)+" | "+w+"×"+d+" / "+d+"×"+w+" | "+(item.stats.seats??"–")+" | `"+f.assetId+"` |");
}
out.push("", "## Inventory · "+equipment.length+" icons", "", "These live under `apps/client-godot/assets/items/`. Inventory icons stay upright in UI and do not need world rotations.");
for(const r of roleItems){
  const item=equipment.find(x=>x.id===r.id);
  if([1,4,10,16,22,28,34,40].includes(r.sequence)) out.push("","### "+(r.allowedRoleIds.length>1?"Shared":r.allowedRoleIds.join(", ")),"","| No. | Name | ID | Kind | Tier | Price | Filename |","|---|---|---|---|---|---:|---|");
  out.push("| I"+String(r.sequence).padStart(3,"0")+" | "+r.name+" | `"+r.id+"` | "+r.kind+" | "+r.qualityTier+" | "+money(item.priceCents)+" | `"+r.output.split("/").at(-1)+"` |");
}
fs.writeFileSync("planning/SPRITE_LIST.md",out.join("\n")+"\n");


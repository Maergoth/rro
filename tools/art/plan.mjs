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
const {grid, surfaces, wallStyles, utilityTypes} = read(data+"core/construction.json");
const {outfitSilhouettes, palettes} = read(data+"core/appearance.json");
const {props, activities, skills} = read("planning/prop-manifest.json");
const openings = ["solid", "door", "service-door", "window", "arch"];
const views = grid.rotations.length, people = 4;
const gear = equipment.filter(item => item.kind === "equipment");
const appearanceCount = people * outfitSilhouettes.length * (views + 1);
const seq = (prefix, index) => prefix + String(index + 1).padStart(3,"0");
const code = value => "`"+value+"`";
const count = n => n.toLocaleString("en-US");
const propIds = new Set(props.map(p=>p.id));
assert.equal(propIds.size, props.length, "Duplicate prop ID");
for(const id of [...Object.values(activities), ...Object.values(skills)])
  assert.ok(propIds.has(id), "Missing symbol "+id);
assert.equal(items.size, furniture.length);
assert.equal(equipment.length,roleItems.length);
const money = n => "$"+(n/100).toFixed(2);
const out = [
  "# Sprite production list",
  "",
  "Use the [offline gallery](../artwork/index.html) to review this work order. The [README](../README.md) records delivery status. The [art specification](../docs/SPRITE_SPEC.md) defines projection and anchors, and the [inventory](../docs/ART_INVENTORY.md) connects the artwork to game systems. Prices are in game currency. Shared items count once.",
  "",
  "## Batch order",
  "",
  "1. Inspect F001–020. Retain the existing 20 overhead PNGs and check four isometric views in each of two styles.",
  "2. Complete F021–046. Check distinctive appliances, service counters and small fixtures.",
  "3. Work through F047–226 in 30 six-piece families. Compare each family by price before moving to the next batch. Confirm that the cheapest and most expensive versions read differently at shop scale.",
  "4. Finish F227–229, the Summer Street Fair set. Test the wide cart and tall canopy for clipping.",
  "5. Produce I001–045 as individual transparent icons. Check shared items, each role and consumables at 66 px.",
  "6. Review the floor, wall, opening and utility sets. Verify seams and anchors on a "+grid.cellMeters+" m grid.",
  "7. Check the four people in every uniform and palette, then the 31 equipment layers, including hidden rear faces. Review props and their activity and skill mappings.",
  "8. Check anchors, dimensions, transparency, bindings and hashes in each manifest. Review contact sheets and run native import before the renderer handoff.",
  "",
  "## Furniture · "+items.size+" overhead PNGs and "+count(items.size*views*2)+" isometric views",
  "",
  "Each key names an overhead file in `apps/client-godot/assets/objects/generated/<key>.png` and an isometric folder in `artwork/isometric/<key>/`. The standard images are `0.png`, `90.png`, `180.png`, `270.png`. The alternate images add the prefix `alt-` to each filename. Use the separate anchors in the [isometric manifest](isometric-manifest.json). The first size applies at 0° and 180°. The second applies at 90° and 270°. A dash means the definition does not set a seat count.",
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

const constructionCount = surfaces.length + (wallStyles.length * openings.length + utilityTypes.length) * views;
out.push("", "## Construction · "+constructionCount+" PNGs", "",
  "See the [construction manifest](construction-manifest.json) for actual images and anchors. Each floor uses one 128 × 64 diamond. Prices below come from the enabled pack. See the [shift tradeoff proposal](../docs/SHIFT_TRADEOFFS.md) for proposed service effects.",
  "", "### Floor diamonds", "", "| No. | Material | Price per cell | File under `artwork/construction/floors/` |",
  "|---|---|---:|---|");
surfaces.forEach((surface,i) => out.push("| "+seq("T",i)+" | "+surface.label+" | "+money(surface.costCents)+" | "+code(surface.assetId+".png")+" |"));
out.push("", "### Walls and openings", "",
  "One row represents four edge views. Use `artwork/construction/<key>/<rotation>.png`. Openings share their wall material's base cost.",
  "", "| No. | Finish | Opening | Price per edge | Key |", "|---|---|---|---:|---|");
wallStyles.forEach((wall,i) => openings.forEach((kind,j) => out.push(
  "| "+seq("W",i*openings.length+j)+" | "+wall.label+" | "+kind+" | "+money(wall.costCents)+" | "+code(wall.assetId+"-"+kind)+" |")));
out.push("", "### Utilities", "", "| No. | Utility | Key | Views |", "|---|---|---|---:|");
utilityTypes.forEach((id,i) => out.push("| "+seq("U",i)+" | "+id+" | "+code("utility-"+id)+" | "+views+" |"));

out.push("", "## Paper doll · "+appearanceCount*palettes.length+" body images", "",
  "Each folder holds one person in one uniform across six palettes. For each palette check `front` and all four isometric views. Gear shares the same anchor origin. See the [character manifest](character-manifest.json) for each crop.",
  "", "Palettes include "+palettes.map(p=>code(p.id)).join(", ")+".", "",
  "| No. | Uniform | Person | Folder under `artwork/characters/` | Body images |", "|---|---|---:|---|---:|");
outfitSilhouettes.forEach((outfit,i) => {
  for(let person=0;person<people;person++){
    out.push("| "+seq("C",i*people+person)+" | "+outfit+" | "+person+" | "+code(outfit+"-"+person)+" | "+palettes.length*(views+1)+" |");
  }
});
out.push("", "### Wearable layers · "+gear.length+" items", "",
  "Verify "+count(gear.length*appearanceCount)+" lookups across people, outfits and views. Shared files and fully hidden views are expected. Each item must remain visible in the front portrait. The remaining "+(equipment.length-gear.length)+" consumables keep their inventory icons.",
  "", "| Ref. | Item | Equipment ID | Compatible slots |", "|---|---|---|---|");
equipment.forEach((item,index)=>{
  if (item.kind==="equipment")
    out.push("| "+seq("I",index)+" | "+item.name+" | "+code(item.id)+" | "+item.equipSlots.map(code).join(", ")+" |");
});

out.push("", "## Props and symbols · "+props.length+" images", "",
  "Use the [prop manifest](prop-manifest.json) to look up all "+Object.keys(activities).length+" activity IDs and "+Object.keys(skills).length+" skill IDs. Several IDs can use one picture. The last two columns count the bindings for each image.");
const refs=(table,id)=>Object.values(table).filter(key=>key===id).length;
const groups = {
  market: "Locations, licenses and occasions",
  courses: "Courses and table service",
  serviceprops: "Resources and shift operations",
  tasks: "Task interactions",
  badges1: "Skill groups · Manager, Owner, Server and Dishwasher",
  badges2: "Skill groups · Chef, Cook and Host/Busser",
};
for(const group of new Set(props.map(p=>p.group))){
  out.push("", "### "+(groups[group] ?? group.replaceAll("-"," ")), "", "| No. | Prop ID | File | Activities | Skills |", "|---|---|---|---:|---:|");
  props.forEach(({id,path,group:g},index)=>{
    if(g===group)out.push("| "+seq("P",index)+" | "+code(id)+" | ["+path.split("/").at(-1)+"](../"+path+") | "+refs(activities,id)+" | "+refs(skills,id)+" |");
  });
}
fs.writeFileSync("planning/SPRITE_LIST.md",out.join("\n")+"\n");


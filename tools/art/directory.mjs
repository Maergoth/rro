import {itemMonthlyCents,furnitureUpkeep,furnitureRatings,floorRatings} from "../../dist/server/ratings.js";
import {compileWorkItems,EGG_TIMER_ID,personalSlot} from "../../dist/server/work-gear.js";
import {gearStats} from "../../dist/server/gear-catalog.js";
import {GEAR_PER_ATTRIBUTE} from "../../dist/server/attributes.js";
import {mapLegacyGear} from "../../dist/server/ownership.js";
import {loadContent} from "../../dist/server/content.js";
// Run from the project root. Refresh library.js first when catalog definitions change.
import fs from "node:fs";
import assert from "node:assert/strict";
import {files,previews} from "./directory-images.mjs";
import notes from "./directory-props.mjs";
globalThis.window={};
await import("../../artwork/library.js");
const {characters,objects,items,roles,slots,appearance,construction,economy,props}=window.ART;
const read=path=>JSON.parse(fs.readFileSync(path+".json","utf8"));
const core=name=>read("packages/game-data/core/"+name);
const pack=[...core("furniture"),...core("furniture-production"),...read("packages/game-data/seasonal/summer-street-fair/furniture")];
const build=core("construction");
const queue=read("planning/art-production").furniture;
const {skills,activities}=read("planning/prop-manifest");
const rows=[];
const words=s=>s.replace(/([a-z])([A-Z])/g,"$1 $2").replaceAll("-"," ").replace(/\b\w/g,x=>x.toUpperCase()).replaceAll("Host Busser","Host / Busser");
const join=a=>a.map(words).join(", ");
const nice=s=>Object.fromEntries(Object.entries(s||{}).map(([k,v])=>[words(k),v]));
const money=c=>"$"+(c/100).toFixed(2);
const code=(prefix,n)=>prefix+String(n).padStart(3,"0");
const add=(item)=>{assert.ok(item.name && item.group && item.img,item.code); rows.push(item)};
const views=arr=>arr.map(v=>v[0]);
for(const o of objects){
  const f=pack.find(x=>x.id===o.id);
  const collection=f.tags.find(t=>t.startsWith("collection:"))?.split(":")[1];
  const ratings=furnitureRatings(f.stats);
  const fields={"Ratings":{Form:ratings.form,Function:ratings.function,Upkeep:money(furnitureUpkeep(f))+" / month"},"Placement":{Footprint:o.w+" × "+o.d+" cells",Style:o.style,Utilities:join(f.utilities||[])||"None listed",Collection:collection?words(collection):f.packLabel||"Launch"},"Restaurant stats":nice(o.stats)};
  if(f.roleEffects)fields["Role effects"]=nice(f.roleEffects);
  if(f.upkeepCents!=null)fields["Maintenance"]={Repair:money(f.repairCostCents),Durability:f.durability,"Wear per shift":f.wearPerShift,"Breakage horizon":f.breakageHorizonShifts+" shifts"};
  add({code:code("F",o.n),name:o.name,id:o.id,kind:"Furniture",group:o.category,price:o.costCents,tier:words(o.tier),tag:o.style,roles:Object.keys(f.roleEffects||{}),
    family:collection?o.name.split(" ").slice(1).join(" "):null,
    img:o.standard[0][0],views:views(o.standard),alt:views(o.alternate),top:o.top,fields,
    keys:[queue.find(entry=>entry.id===o.id).assetId,f.eventId,...f.tags,o.w+"x"+o.d,collection].join(" ")});
}
// The runtime also registers the bar modules and games outside the packs.
// Append their previews after the operations meshes to preserve existing codes.
const runtime=loadContent().furnitureById;
const previewRows=read("planning/sprite-manifest").sprites.filter(row=>row.group==="builderPreviews")
  .map(row=>({...row,assetId:row.id,tier:"core",output:row.path}));
const singles=[...queue.filter(o=>o.modelSource==="operations"),...previewRows];
for(const [i,entry] of singles.entries()){
  const f=runtime.get(entry.id),ratings=furnitureRatings(f.stats);
  const {width,height}=entry.footprint;
  add({code:code("O",i+1),name:f.name,id:f.id,kind:"Furniture",group:f.category,price:f.costCents,
    tier:words(entry.tier),tag:f.style,roles:Object.keys(f.roleEffects||{}),img:entry.output,
    fields:{Ratings:{Form:ratings.form,Function:ratings.function,Upkeep:money(furnitureUpkeep(f))+" / month"},
      Placement:{Footprint:width+" × "+height+" cells",Style:f.style},"Restaurant stats":nice(f.stats)},
    keys:[entry.assetId,...f.tags,width+"x"+height].join(" ")});
}
const roleMap=new Map(core("roles").map(role=>[role.id,role]));
const slotLabels=new Map(slots.map(personalSlot).map(slot=>[slot.id,slot.label]));
const editions=core("role-equipment").shiftRewards;
const wardrobe=read("artwork/3d/wardrobe/index");
const iconPath=id=>"artwork/3d/wardrobe/"+id+".webp";
const editionIcons=editions.map(i=>iconPath(i.id));
const mounts={shirt:"Torso with pocket pen",tool:"Loan slot · belt",shoes:"Both feet",charm:"Belt"};
assert.deepEqual(Object.keys(wardrobe.editions).sort(),editions.map(i=>i.id).sort());
for(const [index,i] of compileWorkItems(items,editions).entries()){
  mapLegacyGear(i);
  const consumable=i.kind==="consumable";
  const group=i.restaurantOnly?"Restaurant closet":i.lootOnly?"Limited editions":"Personal shop";
  if(i.id===EGG_TIMER_ID){
    add({code:code("I",index+1),id:i.id,artId:i.artId,name:i.name,kind:"Inventory",group,price:i.priceCents,
      tier:words(i.qualityTier),tag:"Timing",roles:Object.keys(roles).filter(id=>id!=="owner"),img:i.icon,wear:false,note:i.description,
      fields:{Kitchen:{Source:group,"Paid by":"Restaurant",Upkeep:money(itemMonthlyCents(i.priceCents))+" / month",
        Access:"All staff on shift",Duration:"1 second to 1 hour",Included:"Working Premium or Iconic range or griddle"}},
      keys:[i.iconId,...i.tags,"shared kitchen alarm"].join(" ")});
    continue;
  }
  const bonuses=gearStats(i,roleMap);
  const fields={Inventory:{
    Source:i.rarity==="orange"?"Shift offers":i.lootOnly?"Shift offers and daily auction":group,
    "Paid by":i.restaurantOnly?"Restaurant":"Character",
    Upkeep:money(itemMonthlyCents(i.priceCents))+" / month each",
    Type:consumable?"Consumable":"Equipment",
    ...(i.restaurantOnly?{Loan:"One item per worker",Task:i.taskLabel}:consumable?{"Stack limit":i.stackLimit}:
      {Slot:i.edition?.slotLabel??[...new Set(i.equipSlots.map(x=>slotLabels.get(x)))].join(", ")}),
  },[consumable?"Next matching action":"Equipped bonus"]:Object.fromEntries(Object.entries(bonuses).map(([role,stats])=>{
    const [stat,value]=Object.entries(stats)[0];
    return [words(role),"+"+value/GEAR_PER_ATTRIBUTE+" "+words(stat)];
  }))};
  const model=wardrobe.editions[i.id];
  if(i.edition){
    const e=i.edition;
    assert.ok(model && wardrobe.parts[model.model] && mounts[model.slot],i.id);
    assert.equal(model.title,i.name);
    assert.ok(fs.existsSync(iconPath(i.id)),iconPath(i.id));
    fields.Inventory.Worn=mounts[model.slot];
    fields.Inventory.Slot=e.slotLabel;
    fields[e.setName??"Standalone edition"]={
      Activate:e.required===1?"Equip this item":"Equip any two different pieces",
      Special:e.special,Specialty:e.specialty,
      ...(e.setName?{Pieces:e.members.map(m=>m.name).join(", "),
        Tool:"Borrow from the supply closet during a shift. The restaurant pays for the tool.",
        Cuffs:"Two pieces add one cuff. All four add a matching pair. Two different sets can share the two arms."}:{}),
      Limit:"Up to +8 points per action across all active editions"
    };
  }
  // Try-on in the HTML viewer uses the original 2D uniform overlays.
  // A limited edition has its own model render and can be fitted in game.
  const wear=!consumable && !model;
  if(wear)assert.ok(characters.every(c=>c.gear.some(g=>g.id===i.artId)),i.id);
  add({code:code("I",index+1),id:i.id,artId:i.artId,name:i.name,kind:"Inventory",group,price:i.priceCents,tier:words(i.restaurantOnly && !i.edition?i.qualityTier:i.rarity),
    tag:words(i.category),roles:i.allowedRoleIds,img:model?iconPath(i.id):i.icon,wear,
    ...(model?{model:model.model,family:i.edition.setName??null}:{}),
    note:i.description,fields,keys:[i.iconId,i.edition?.setName,...(model?[model.model,i.rarity==="purple"?"Epic":"Legendary"]:[]),...i.tags,...i.equipSlots].join(" ")});
}
function material(r,wall=false){
  const pct=v=>(v>0?"+":"")+v+"%";
  return {price:r.costCents,unit:wall?"edge":"cell",note:r.choice,fields:{
    ...(wall?{}:{"Ratings":nice(floorRatings(r)),"Surface ratings":{Ambience:r.ambience,Sanitation:r.sanitation}}),
    "Proposed shift effects":{"Staff speed":pct(r.walkPct),"Walking effort":pct(r.walkEffortPct),"Standing effort":pct(r.standEffortPct),
      "Guest flow":pct(r.guestFlowPct),Noise:r.noise,"Wear per hour":r.wearPerHour,...(wall?{"Ambience change":r.ambienceDelta,"Sanitation change":r.sanitationDelta}:{"Wet slowdown":r.wetDragPct+"%"})}}};
}
for(const [i,s] of build.surfaces.entries()){
  const r=economy.floors.find(x=>x.id===s.id),img=construction.floors.find(v=>v[0].endsWith("/"+s.assetId+".png"))[0];
  assert.equal(s.costCents,r.costCents);
  add({code:code("B",i+1),id:s.id,name:s.label,kind:"Construction",group:"Floors",img,keys:s.assetId,...material(r)});
}
for(const [i,m] of construction.models.entries()){
  const wall=build.wallStyles.find(s=>m.id.startsWith(s.assetId+"-"));
  const base={code:code("B",i+1+build.surfaces.length),id:m.id,kind:"Construction",img:m.views[0][0],views:views(m.views)};
  if(wall){
    const r=economy.walls.find(x=>x.id===wall.id),opening=m.id.slice(wall.assetId.length+1);
    assert.equal(wall.costCents,r.costCents);
    const part=opening==="solid"?"Solid wall":words(opening);
    const item={...base,name:wall.label+" · "+part,group:"Walls & openings",tag:part,...material(r,true)};
    item.fields={Opening:{Material:wall.label,Type:part,Passage:["solid","window"].includes(opening)?"Blocked":"Walkable"},...item.fields};
    add(item);
  }else add({...base,name:words(m.id.slice(8))+" connection",group:"Utility points",note:"Utility connection marker for the restaurant layout."});
}
for(const [i,p] of props.entries()){
  const detail=notes[p.id],keys=Object.entries({...skills,...activities}).filter(([k,v])=>v===p.id).map(([k])=>k);
  assert.equal(detail.links.length,keys.length);
  add({code:code("P",i+1),id:p.id,kind:"Props & symbols",img:p.path,...detail,keys:keys.join(" ")});
}
const palettes=appearance.palettes.map(x=>words(x.id));
for(const [i,c] of characters.entries()){
  add({code:code("C",i+1),id:c.outfit+"-"+c.person,kind:"Crew",name:words(c.outfit)+" · Staff "+(c.person+1),group:words(c.outfit),
    img:c.uniforms[0].views[4][0],person:i,keys:palettes.join(" "),fields:{"Wardrobe":{Uniform:words(c.outfit),Palettes:palettes.length,Views:"Front + four angles"}}});
}
// Additional wall prints follow the original twelve vector IDs.
const extraPrint=path=>path.includes("/print-") && !/print-(grove|harbor)\.svg$/.test(path);
const vectorGroup=path=>path.endsWith("/tokyo-displays.svg")?2:Number(extraPrint(path));
const vectors=files.filter(f=>f.endsWith(".svg")).sort((a,b)=>vectorGroup(a)-vectorGroup(b));
for(const [i,path] of vectors.entries()){
  const id=path.split("/").pop().slice(0,-4);
  if(id==="tokyo-displays"){
    add({code:code("V",i+1),id:"original-"+id,kind:"Originals",group:"Street art",img:path,
      name:"Tokyo window displays",note:"A bookbindery, bonsai, ceramics and paper lanterns behind street-level glass.",keys:path});
    continue;
  }
  if(id.startsWith("print-")){
    add({code:code("V",i+1),id:"original-"+id,kind:"Originals",group:"Wall art",img:path,
      name:words(id.slice(6)),note:"Framed restaurant print.",keys:path});
    continue;
  }
  add({code:code("V",i+1),id:"original-"+id,kind:"Originals",group:id==="rro-mark"?"Brand":id==="spill"?"Incident":"Furniture fallback",img:path,
    name:({"rro-mark":"Rush & Revenue mark","table-two":"Two-top","table-four":"Four-top"})[id]||words(id),note:"Original vector artwork from the overhead client.",keys:path});
}
// The first page samples the different departments. Catalog ordering remains available.
const feature=["F057","F065","F111","I019","I057","F004","F048","I052","F007","I002","B008","C008","F203","F014","P015","I080","F015","F011","F227","I017","F073","I050","F030","F228"];
const data={rows,characters,palettes,roles:Object.keys(roles),feature};
assert.equal(new Set(rows.map(x=>x.code)).size,rows.length,"Directory codes must be unique");
assert.equal(rows.length,objects.length+singles.length+items.length+editions.length+
  construction.models.length+build.surfaces.length+props.length+characters.length+vectors.length);
const paths=new Set(rows.flatMap(x=>[x.img,x.top,...(x.views||[]),...(x.alt||[])]).filter(Boolean));
for(const c of characters)for(const v of [...c.uniforms,...c.gear].flatMap(x=>x.views))if(v)paths.add(v[0]);
assert.deepEqual([...paths].sort(),[...files,...editionIcons].sort());
const encode=value=>JSON.stringify(value).replaceAll("<","\\u003c");
const dataJS="window.DIRECTORY="+encode(data)+";\n";
const src=name=>fs.readFileSync("artwork/directory"+name,"utf8").replaceAll("\r\n","\n");
if(process.argv.includes("--check"))assert.equal(src("-data.js"),dataJS);
else fs.writeFileSync("artwork/directory-data.js",dataJS);
console.log("Directory covers",rows.length,"entries and",paths.size,"source files.");
if(process.argv.includes("--pack")){
  const pictures=await previews();
  // Wardrobe thumbnails are already WebP. Preserve the original alpha and edge detail.
  for(const path of editionIcons)pictures[path]=fs.readFileSync(path).toString("base64");
  const html=src(".html").replace('<link rel="stylesheet" href="directory.css">',()=>"<style>"+src(".css")+"</style>")
    .replace('<script src="directory-data.js"></script>',()=>"<script>"+dataJS+"window.ART_PREVIEWS="+encode(pictures)+";</script>")
    .replace('<script src="directory.js"></script>',()=>"<script>"+src(".js")+"</script>");
  fs.mkdirSync("release",{recursive:true});
  fs.writeFileSync("release/RRO-Item-Directory.html",html);
  console.log("Portable directory built.");
}


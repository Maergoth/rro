// The client consumes the same GLB bytes as the studio through GLTFDocument.
// The .bin suffix prevents editor import. Keep these files in the export filter.
import fs from "node:fs";
import path from "node:path";
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {bakeCrowd} from "./crowd-lods.mjs";
import {stageCarBays,coachPigments} from "./car-bays.mjs";
import {stageGlazing} from "./coach-glazing.mjs";

const from = "artwork/3d", dest = "apps/client-godot/runtime3d";
const catalog = JSON.parse(fs.readFileSync(path.join(from,"models/catalog.json"),"utf8"));
const sha = file => createHash("sha256").update(fs.readFileSync(file)).digest("hex");
fs.mkdirSync(path.join(dest,"data"), {recursive:true});
for (const [name, magic] of [["relay.bin","RLY4"],["relay-tailoring.bin","RTW1"],["relay-clouds.bin","RCL1"]]) {
  const source=path.join(from,"models",name),target=path.join(dest,"data",name);
  assert.equal(fs.readFileSync(source).subarray(0,4).toString(),magic,`Rebuild ${name} per docs/performance/RELAY.md`);
  if (!fs.existsSync(target) || sha(source)!==sha(target)) fs.copyFileSync(source,target);
}
for(const f of ["library.gd","work.gd","motion.gd","surface_relief.gd","furniture_finish.gd","brushed_steel.gd","world_finish.gd","normal_pages.gd","coach_finish.gd"]){
  const target=path.join(dest,f);
  const script=fs.readFileSync(path.join(from,f),"utf8").replaceAll("res://models/","res://runtime3d/data/");
  if(!fs.existsSync(target)||script!==fs.readFileSync(target,"utf8")) fs.writeFileSync(target,script);
}
// The prebaked RGB normal/height textures are data, not sRGB art imports.
const {surfaces}=JSON.parse(fs.readFileSync("packages/game-data/core/construction.json","utf8"));
const normals=["leather","rubber","resin","paper","cork","honed","rock","sand","brick","bark","leaf","rind","crumb","scales",
  "threads","locks","pores","beads",...["plank","chevron","parquet","checker","star","scallop","penny","marble",
    "glaze","weave","brick","flutes","bead","trellis","slab"].map(id=>"joint-"+id)];
for(const name of [...normals,...surfaces.map(s=>s.id),"oak-plank-color","walnut-plank-color","slate-tile-color","timber","clay","plaster","glazed","steel","woven","coat","tailoring","accessory","meal","cuts"]){
  const f="relief-"+name+".bin";
  const source=path.join(from,"models",f), target=path.join(dest,"data",f);
  assert(fs.existsSync(source),"Rebake missing "+f+" with node tools/art/"+(normals.includes(name)?"material-normals":["meal","cuts"].includes(name)?"meal-relief":"relief")+".mjs");
  if(!fs.existsSync(target)||sha(target)!==sha(source))fs.copyFileSync(source,target);
}
// The generator uses the same rounded 2x2 average as the native RGBA8
// mip generator. Keep the full chain for any artist-authored exception.
function outdoorPage(bytes){
  let start=0,next=1024*1024*4;
  for(let n=1024;n>1;n>>=1){
    const base=next;
    for(let y=0;y<n;y+=2)for(let x=0;x<n;x+=2)for(let c=0;c<4;c++){
      const k=start+(x+y*n)*4+c;
      if(bytes[next++]!==((bytes[k]+bytes[k+4]+bytes[k+4*n]+bytes[k+4*n+4]+2)>>2))return bytes;
    }
    start=base;
  }
  return bytes.subarray(0,1024*1024*4);
}
for(const name of ["lawn","paving","asphalt","gravel"]){
  const f="outdoor-"+name+".bin";
  const source=path.join(from,"models",f),target=path.join(dest,"data",f);
  assert.equal(fs.statSync(source).size,5592404,"Rebake "+f+" with node tools/art/outdoor-surfaces.mjs");
  const page=outdoorPage(fs.readFileSync(source));
  if(!fs.existsSync(target)||!page.equals(fs.readFileSync(target)))fs.writeFileSync(target,page);
}
const wardrobe = JSON.parse(fs.readFileSync(path.join(from,"wardrobe/index.json"),"utf8"));
for(const [sku,parts] of Object.entries(wardrobe.tailoring)){
  assert.match(sku,/^(top|legs|shoes)-\d+$/);
  assert(parts.every(k=>k in wardrobe.parts),sku);
  fs.copyFileSync(path.join(from,"wardrobe","style-"+sku+".webp"),path.join(dest,"data","style-"+sku+".bin"));
}
fs.writeFileSync(path.join(dest,"data/editions.json"),JSON.stringify({editions:wardrobe.editions}));
for(const id of Object.keys(wardrobe.editions)){
  const icon=path.join(from,"wardrobe",id+".webp");
  if(fs.existsSync(icon))fs.copyFileSync(icon,path.join(dest,"data","icon-"+id+".bin"));
}
for (const [id,part] of Object.entries(wardrobe.parts)) {
  assert.match(id,/^[a-z0-9_]+$/);
  const source=path.join(from,"wardrobe",id+".glb");
  const target=path.join(dest,"data","wear-"+id+".bin");
  assert.equal(sha(source),part.sha256,id);
  if(!fs.existsSync(target)||sha(target)!==part.sha256)fs.copyFileSync(source,target);
}
bakeCrowd(path.join(from,"wardrobe"),path.join(dest,"data","crowd-lods.bin"),wardrobe.parts,new Set([...wardrobe.heads,...wardrobe.hair]));
for(const item of JSON.parse(fs.readFileSync(path.join(from,"land/index.json"),"utf8"))){
  const source=path.join(from,"land",item.code+".glb");
  assert.equal(sha(source),item.sha256,item.code);
  fs.copyFileSync(source,path.join(dest,"data","land-"+item.code+".bin"));
}
const supply = JSON.parse(fs.readFileSync(path.join(from,"operations/index.json"),"utf8"));
const cabFrames=new Map();
for(const item of supply.items) {
  if(item.ground||item.socket) {
    fs.copyFileSync(path.join("artwork/review/supplies",item.code+".webp"),path.join(dest,"data","thumb-"+item.code+".bin"));
  }
  assert.match(item.code,/^O[0-9]{3}$/);
  const source=path.join(from,"operations",item.code+".glb");
  const target=path.join(dest,"data","supply-"+item.code+".bin");
  assert.equal(sha(source),item.sha256,item.id);
  if(["ride","drive","park"].includes(item.motion)&&!["bike","scooter"].includes(item.recipe))
    cabFrames.set(item.code,stageGlazing(source,target,item));
  else if(!fs.existsSync(target)||sha(target)!==item.sha256)fs.copyFileSync(source,target);
  if(item.bay==="personal")stageCarBays(target,target.slice(0,-4),item.variants.length);
}
fs.copyFileSync(path.join(from,"operations/index.json"),path.join(dest,"data/supply.json"));
// Commute uses the same list price as the garage to select the interior trim.
const vehicles=supply.items.filter(item=>["ride","drive","park"].includes(item.motion))
  .map(({code,recipe,name,bay,variants})=>{
    const pigments=["bike","scooter"].includes(recipe)?[]:coachPigments(path.join(from,"operations",code+".glb"));
    return {code,recipe,name,bay,variants:variants.map(({key,size,priceCents,stats,tier,style},i)=>
      ({key,size,priceCents,stats,tier,style,pigment:pigments[i],frame:cabFrames.get(code)?.[i]}))};
  });
fs.writeFileSync(path.join(dest,"data/vehicles.bin"),JSON.stringify({items:vehicles}));
for (const name of ["supplier","wardrobe","appearance","finery","look_render","atelier","outfit_gear","dye_wheel","fitting","shop"]) {
  const script=fs.readFileSync(path.join(from,name+".gd"),"utf8")
    .replaceAll(/res:\/\/([a-z_]+\.gd)/g,"res://runtime3d/$1")
    .replaceAll("res://operations/index.json","res://runtime3d/data/supply.json")
    .replaceAll('"res://models/"','"res://runtime3d/data/"')
    .replaceAll("res://operations/%s.glb","res://runtime3d/data/supply-%s.bin")
    .replaceAll("res://wardrobe/index.json","res://runtime3d/data/editions.json")
    .replaceAll("res://wardrobe/%s.glb","res://runtime3d/data/wear-%s.bin")
    .replaceAll("res://models/furniture/F048-craftsman-cafe-two-top.glb","res://runtime3d/data/F048.bin");
  fs.writeFileSync(path.join(dest,name+".gd"),script);
}
console.log("Staged",Object.keys(wardrobe.parts).length,"wearable modules.");
for(const m of catalog.models){
  assert.match(m.key,/^[FCIBPT]\d{3}(-alt)?$/);
  const source=path.join(from,"models",m.file);
  m.file=m.key+".bin";
  const target=path.join(dest,"data",m.file);
  assert.equal(sha(source),m.sha256,m.key);
  if(!fs.existsSync(target)||sha(target)!==m.sha256)fs.copyFileSync(source,target);
}
const output=path.join(dest,"data/catalog.json");
const text=JSON.stringify(catalog);
if(!fs.existsSync(output)||fs.readFileSync(output,"utf8")!==text)fs.writeFileSync(output,text);
console.log("Staged",catalog.models.length,"models and the shared motion scripts for Godot.");
for(const id of ["winter-lights","street-fair-week","spring-garden","autumn-harvest"]){
  fs.copyFileSync("artwork/props/"+id+".png",path.join(dest,"data/event-"+id+".bin"));
}

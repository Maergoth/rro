// Run from the repository root after npm run build:server and npm run stage:models.
// All measurements use the same staged model files and materials as the game.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import {furnitureById} from "../../dist/server/home-layout.js";

const output=path.resolve("run/repo-verify/art-audit");
const data="apps/client-godot/runtime3d/data/";
const report="docs/ASSET_AUDIT.md";
const load=file=>JSON.parse(fs.readFileSync(file,"utf8"));
const here=file=>path.join(output,file);
const write=(file,body)=>fs.writeFileSync(here(file),JSON.stringify(body,null,2)+"\n");
fs.mkdirSync(output,{recursive:true});
const catalog=load(data+"catalog.json").models;
const supply=load(data+"supply.json").items;
const menu=load("packages/game-data/menu/catalog.json").items;
const furniture=[...furnitureById.values()];
write("definitions.json",{furniture,menu});
const exe=process.env.GODOT||"godot";
const start=Date.now();
const probe=spawnSync(exe,["--headless","--audio-driver","Dummy","--path","apps/client-godot",
  "--script",path.resolve("tools/three/measure-assets.gd"),"--",output],
  {encoding:"utf8",timeout:180000,windowsHide:true,env:{...process.env,APPDATA:output,LOCALAPPDATA:output,XDG_DATA_HOME:output}});
if(probe.error)throw probe.error;
const log=probe.stdout+probe.stderr;
fs.writeFileSync(here("probe.log"),log);
if(probe.status!==0||/ERROR:|WARNING:/.test(log))throw Error(log.slice(0,2000));
for(const name of ["geometry.json","images.json"])assert(fs.statSync(here(name)).mtimeMs>=start-1000,"Missing fresh "+name);
const geometry=load(here("geometry.json"));
const images=load(here("images.json"));
const byKey=new Map(geometry.map(v=>[v.key,v]));
assert.equal(byKey.size,geometry.length,"Duplicate model key");

const metadata=new Map();
for(const m of catalog)metadata.set(m.key,{group:m.category==="Utility points"?"Utilities":({F:"Restaurant furniture",B:"Base floors and walls",C:"Crew",P:"Props"})[m.key[0]]??"Equipment",name:m.name});
for(const item of supply)for(const [i,v] of item.variants.entries()){
  const family="supply-"+item.code;
  const group=item.bay==="personal"?"Personal vehicles":item.zone==="Fleet"?"Fleet":"Supplies";
  metadata.set(family+"/V"+i,{group,name:item.name+" · "+v.tier,family});
}
for(const def of furniture)metadata.set("home/"+def.id,{group:"Home furniture",name:def.name,flat:def.carpet});
for(const dish of menu)metadata.set("plate/"+dish.id,{group:"Food and drinks",name:dish.label});
for(const key of metadata.keys())assert(byKey.has(key),"Missing model "+key);
const groups={finish:"Finish variants",ground:"Ground",building:"Buildings",tree:"Trees",garden:"Garden",
  bicycle:"Street bicycles",house:"Stairs",service:"Service and tables",land:"Landscape",wear:"Wardrobe"};
const ascending=(a,b)=>a.key<b.key?-1:a.key>b.key?1:0;
const rows=[];
let splits=0;
for(const model of geometry){
  const {key,span,triangles,mapped,normals,surfaces,textures}=model;
  assert(Number.isInteger(normals)&&normals>=0&&normals<=mapped,"Invalid normal count on "+key);
  if(/^(supply-|plate\/|bicycle\/|ground\/)/.test(key))assert.equal(normals,surfaces,"Missing surface normals on "+key);
  assert(triangles>0&&surfaces>0&&mapped<=surfaces&&span.every(n=>n>=0&&Number.isFinite(n)),key);
  for(const dims of Object.values(textures))assert(dims.every(n=>n>0&&Number.isFinite(n)),"Bad texture on "+key);
  // Split car packs are aliases of models already read from each family GLB.
  if(/^supply-O\d+-V\d+\//.test(key)){
    const original=byKey.get(key.replace(/-V\d+\//,"/"));
    assert(original&&normals===original.normals&&triangles===original.triangles&&span.every((n,i)=>Math.abs(n-original.span[i])<.001),"Car split does not match "+key);
    splits++;
    continue;
  }
  const meta=metadata.get(key);
  const group=meta?.group??groups[key.split(/[/-]/)[0]];
  assert(group,"Unclassified asset "+key);
  const [x,y,z]=span.toSorted((a,b)=>a-b);
  const area=2*(x*y+x*z+y*z);
  assert(area>0,key);
  const flat=!!meta?.flat||["Ground","Base floors and walls","Finish variants"].includes(group)||x<.12*y;
  const scene=["Buildings","Trees"].includes(group);
  const densities=Object.values(textures).filter(t=>t.length===4).map(t=>Math.min(t[2],t[3]));
  if(model.uv_density)densities.push(model.uv_density);
  const texels=densities.length?Math.min(...densities):null;
  rows.push({...model,name:meta?.name??"",group,family:meta?.family??key,flat,scene,area,density:triangles/area,texels});
}
rows.sort((a,b)=>a.density-b.density||ascending(a,b));
const get=key=>rows.find(r=>r.key===key);
const reference=get("garden/rock").density;
const target=get("ground/lawn").texels;
assert(reference>0&&target>0&&get("garden/birdbath"),"Missing audit reference");
for(const r of rows){
  r.lowPoly=!r.flat&&!r.scene&&r.density<reference;
  r.lowRes=r.texels!==null&&r.texels<target;
}
write("rankings.json",{reference,target,images,rows});

const reportLines=["# In-game asset quality audit",""];
const line=text=>reportLines.push(text,"");
function table(head,body){
  const draw=cells=>"| "+cells.map(c=>String(c).replaceAll("|","\\|")).join(" | ")+" |";
  reportLines.push(draw(head),draw(head.map(()=>"---")),...body.map(draw),"");
}
const code=n=>String.fromCharCode(96)+n+String.fromCharCode(96);
const fixed=(n,d=1)=>n.toFixed(d);
const ratio=(n,d)=>fixed(100*n/d)+"%";
const count=(a,predicate)=>a.filter(predicate).length;
const dims=(span,d=2)=>span.map(n=>fixed(n,d)).join(" × ");
const sum=(items,key)=>items.reduce((n,v)=>n+v[key],0);
function families(items){
  const seen=new Set();
  return items.filter(row=>{
    if(seen.has(row.family))return false;
    seen.add(row.family);
    return true;
  });
}
const name=r=>code(r.key)+(r.name?" "+r.name:"");
const flagged=rows.filter(r=>r.lowPoly);
const unmapped=rows.filter(r=>!r.mapped);
const mapped=rows.filter(r=>r.mapped);
const scene=rows.filter(r=>r.scene);
line("The headless probe measured **"+rows.length+" models and finish variants** at high surface detail. It checked "+splits+" separately packaged car variants against their original geometry and counted each once. "+mapped.length+" assets bind at least one image map. "+(unmapped.length?unmapped.length+" use other treatments, including vertex color, procedural shading and plain materials.":"See the coverage table for individual surfaces that use vertex color, procedural shading or flat pigment."));
line(flagged.length?"**"+flagged.length+" solid models across "+families(flagged).length+" designs** fall below the garden rock’s triangle density. Review silhouettes and material response first. Adding subdivisions to unbroken flat faces would inflate the count without changing their appearance.":"All measured solid models meet the garden rock’s triangle density. This check covers geometry relative to size. Silhouettes, moving parts and material response still require visual review.");
line("## Reference objects and ground");
const refs=["garden/rock","garden/birdbath","garden/bench","garden/lamp","garden/sign","home/glacier-facet","house/spiral"].map(get);
function shapeTable(items){
  table(["Asset","Width × height × depth (m)","Triangles","Triangles/m²","Rock density","Mapped surfaces"],
    items.map(r=>[name(r),dims(r.span),r.triangles,fixed(r.density),ratio(r.density,reference),r.mapped+"/"+r.surfaces]));
}
shapeTable(refs);
line("The bowl in the yard is "+code("garden/birdbath")+". Its procedural water is counted separately from image detail. The ground uses metre-based projections shared by lots, sidewalks and street views.");
function mapsTable(entries){
  table(["Surface","Map","Image size (px)","Effective texels/m","Review"],
    entries.map(([label,slot,d])=>[label,code(slot),dims(d.slice(0,2),0),dims(d.slice(2),0),Math.min(...d.slice(2))<target?"Below reference":"Meets reference"]));
}
mapsTable(["lawn","paving","asphalt","gravel"].map(key=>[code("ground/"+key),key,get("ground/"+key).textures[key]]));
line("### Construction sites");
line("The editor shows one of two models per obstruction. Each variant shares the district material. The probe reads the surface tags in the mesh and checks that every finish has a bound map. Counts exclude the translucent contact shadows.");
shapeTable(rows.filter(r=>r.group==="Landscape").sort(ascending));
line("## Low resolution");
line("The review threshold is the lawn’s coarser axis at **"+fixed(target,0)+" texels/m**. The table ranks base color and shared projected detail separately. A finish can have a high-resolution normal map over a lower-resolution color crop. In the detailed data a model is flagged if any bound, measured channel falls below this threshold.");
const bySlot=new Map();
for(const r of rows){
  for(const [slot,d] of Object.entries(r.textures)){
    if(d.length!==4||r.group==="Ground")continue;
    const source=slot.endsWith("_detail_map")?"Tools, crew and props":["meal_map","wet_map","dish_map"].includes(slot)?"Food and drinks":slot==="coat_map"?"Vehicles":slot==="tailor_map"||slot==="accessory_map"?"Wardrobe":
      slot.startsWith("home_")?"Home and arcade":slot==="albedo_tex"?name(r):slot==="detail_map"?(r.stock?"Supplier stock":"Finish variants"):
      slot==="detail_tex"?"Walls and floors":r.textures.timber?"Furniture":"Outdoors";
    const key=source+":"+slot+":"+d.join(",");
    if(!bySlot.has(key))bySlot.set(key,[source,slot.replace(/^home_/,""),d]);
  }
}
mapsTable([...bySlot.values()].sort((a,b)=>Math.min(a[2][2],a[2][3])-Math.min(b[2][2],b[2][3])||a[0].localeCompare(b[0],"en")));
const portraits=rows.filter(r=>r.uv_density).sort((a,b)=>a.uv_density-b.uv_density);
if(portraits.length)line("The "+portraits.length+" portrait maps range from "+fixed(portraits[0].uv_density,0)+" to "+fixed(portraits.at(-1).uv_density,0)+" effective texels/m. The lowest is "+code(portraits[0].key)+". Face density uses the square root of sampled UV pixel area divided by triangle area in world space. Degenerate UVs are omitted.");
line("## Low polygon density");
line("Density uses triangles divided by bounding box area, 2 × (width × height + width × depth + depth × height), in metres. The garden rock measures **"+fixed(reference)+" triangles/m²**. Floors, wall finishes, rugs and shapes thinner than 12% of their second-smallest dimension are excluded. Buildings and distant street trees have open spans and a different viewing distance, so they have their own comparison. Each supply design shows its lowest-density variant.");
const familyRows=families(flagged);
for(const [title,filter] of [["Home, garden and props",r=>!r.key.startsWith("supply-")],["Fleet and supplies",r=>r.key.startsWith("supply-")]]){
  line("### "+title);
  const items=familyRows.filter(filter);
  if(items.length)shapeTable(items);
  else line("All measured solid pieces meet the reference.");
}
line("### Street-scale comparisons");
shapeTable(scene);
line("## Texture and material coverage");
line("A mapped surface has a bound color, pigment or relief texture. On furniture, arcade cabinets and stairs with shared home finishes, the probe reads the finish tags and counts only the texture pages in use. A gap can be intentional for glass, lights, cel paint, procedural effects or a flat decal. Surface counts are material surfaces across sampled parts, independent of screen area and draw-call batching.");
const withNormals=count(rows,r=>r.normals>0);
line("**"+withNormals+" of "+rows.length+" assets** use normal maps on **"+sum(rows,"normals")+" of "+sum(rows,"surfaces")+" sampled material surfaces**. The probe counts bound slopes on the high-detail shader paths, including packed RG or BA channels and native normal textures. Pigment alone does not qualify. A single surface may combine several materials, such as lacquer and clear windows. The check measures bindings. Visible pixels and GPU cost require a rendered review.");
const section=Object.entries(Object.groupBy(rows,r=>r.group)).sort(([a],[b])=>a.localeCompare(b,"en"));
table(["Group","Assets","Any map","All surfaces mapped","Bound surfaces","Normal surfaces","No map","Below texel target","Below rock density"],section.map(([title,set])=>[title,set.length,count(set,r=>r.mapped),count(set,r=>r.mapped===r.surfaces),sum(set,"mapped")+"/"+sum(set,"surfaces"),sum(set,"normals")+"/"+sum(set,"surfaces"),count(set,r=>!r.mapped),count(set,r=>r.lowRes),count(set,r=>r.lowPoly)]));
const missing=rows.filter(r=>!r.normals);
if(missing.length)line("Assets without measured normals include "+missing.slice(0,15).map(name).join(", ")+".");
line("### Supplier stock");
const stock=rows.filter(r=>r.stock);
line("The supplier shader projects "+code("detail_map")+" at 1.6 repeats per local metre. It fades between four and thirteen metres. The four-wheel fleet shares the garage paint, glass and rubber shader. Those vehicles use "+code("coat_map")+" at 2.2 repeats per metre and appear under Vehicles in the texture comparison. The table below groups the remaining stock by material.");
table(["Material","Variants","Variants with detail","Bound surfaces","Effective texels/m"],
  Object.entries(Object.groupBy(stock,r=>r.stock)).sort(([a],[b])=>a.localeCompare(b,"en")).map(([kind,set])=>{
    const channel=set.find(r=>r.textures.detail_map)?.textures.detail_map;
    return [kind,set.length,count(set,r=>!!r.textures.detail_map),sum(set,"mapped")+"/"+sum(set,"surfaces"),channel?dims(channel.slice(2),0):"Missing"];
  }));
if(unmapped.length){
  line("### Unmapped models to inspect first");
  line("Ranked by bounding area within the combined sample, with one representative per supply design.");
  shapeTable(families(unmapped.toSorted((a,b)=>b.area-a.area||ascending(a,b))).slice(0,12));
}
const gaps=unmapped.filter(r=>r.group==="Home furniture"||r.group==="Garden");
if(gaps.length)line("Home and garden models with no measured image maps include "+gaps.map(name).join(", ")+".");
line("### Standalone images");
line("These staged files are decoded separately. Interface artwork has no fixed scale in metres. Relief pages may also appear in the material measurements above.");
table(["File class","Files","Image sizes (px)"],Object.entries(Object.groupBy(Object.keys(images),n=>n.split("-")[0])).sort().map(([k,files])=>[k,files.length,[...new Set(files.map(f=>dims(images[f],0)))].sort().join(", ")]));
line("## Art review order");
line("1. Check flagged furniture and street props from a player’s eye height. Add edge profiles, supports and silhouette detail where those features change the view. Preserve simplified geometry at distance.");
line("2. Inspect the lowest density crops at grazing angles under indoor lighting and sunlight. Increase source detail or adjust the usable crop before increasing repeat frequency. Keep real material dimensions and continuous joints.");
line("3. Compare material response to the [shared art brief](ART_DIRECTION.md) at room and street distances. Keep glowing displays, line art and skin free of distracting highlights. Check for shimmer as the camera moves.");
line("## Reproduce the audit");
line("Run "+code("npm run build:server")+", "+code("npm run stage:models")+" and "+code("node tools/three/audit-assets.mjs")+" from the repository root with "+code("GODOT")+" set to the Godot console executable. Append "+code("--check")+" to the last command to compare the report with the current assets without rewriting the document.");
line("The [probe](../tools/three/measure-assets.gd) and [generator](../tools/three/audit-assets.mjs) write measurements to "+code("run/repo-verify/art-audit/rankings.json")+". That file includes every variant, texture dimensions and per-model flags. Outdoor and furniture densities use projected shader pitch, base floors use the smallest selected crop and world repeat, and face maps use the UV area. Projection constants must stay in sync when shader sampling changes.");
line("Coverage includes the staged model and supply catalogs, wardrobe parts, household and garden catalogs, menu props, registered finishes, service counters and representative street assemblies. Runtime combinations, temporary effects, distant crowd meshes, screen output, frame cost and every possible building are outside this static sample.");
const text=reportLines.join("\n");
if(process.argv.includes("--check"))assert(fs.readFileSync(report,"utf8").replaceAll("\r\n","\n")===text,"Refresh "+report);
else fs.writeFileSync(report,text);
console.log(rows.length,"assets,",mapped.length,"with maps,",flagged.length,"below rock density,",splits,"duplicate split packs checked.");

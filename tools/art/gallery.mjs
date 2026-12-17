// Browsers restrict fetch() on file: URLs. Bundle compact view coordinates so
// reviewers can open the extracted artwork directly, even without a local server.
import fs from "node:fs";
const read=name=>JSON.parse(fs.readFileSync(name+".json","utf8"));
const data=name=>read("packages/game-data/core/"+name);
const load=name=>read("planning/"+name+"-manifest");
const queue=read("planning/art-production"),iso=load("isometric");
const catalog=[...data("furniture"),...data("furniture-production"),...read("packages/game-data/seasonal/summer-street-fair/furniture")];
const equip=data("role-equipment");
const props=load("prop").props;
const objects=queue.furniture.filter(f=>f.modelSource!=="operations").map((f,i)=>{
  const {costCents}=catalog.find(x=>x.id===f.id),entry=iso.sprites.find(x=>x.id===f.id);
  return {id:f.id,name:f.name,costCents,category:f.category,tier:f.tier,style:f.style,
    n:i+1,w:f.footprint.width,d:f.footprint.height,stats:f.stats,top:f.output,
    standard:entry.views,alternate:entry.alternate};
});
const characters=load("character").characters;
const items=equip.items.map((item,i)=>({...item,n:i+1,icon:queue.roleItems[i].output}));
const cut=(k,v)=>v?.occluded?null:v?.path&&v.anchorPx?[v.path,v.anchorPx.x,v.anchorPx.y,v.width,v.height]:v;
const bundle={objects,characters,items,roles:equip.roleSlots,slots:equip.slots,
 appearance:data("appearance"),construction:load("construction"),
 economy:read("planning/shift-tradeoffs"),props:props.map(({id,path,group})=>({id,path,group}))};
const js="window.ART="+JSON.stringify(bundle,cut).replaceAll("<","\\u003c")+";\n";
if(process.argv.includes("--check")){
  if(fs.readFileSync("artwork/library.js","utf8").replaceAll("\r\n","\n")!==js)throw Error("Run node tools/art/gallery.mjs to refresh artwork/library.js.");
}else fs.writeFileSync("artwork/library.js",js);

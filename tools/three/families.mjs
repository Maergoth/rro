// Preserve the source game's actual tier, price and stat values, including the two premium lines.
import fs from "node:fs";
import assert from "node:assert/strict";
globalThis.window = {};
await import("../../artwork/directory-data.js");
const entries = new Map(window.DIRECTORY.rows.map(row => [row.code,row]));
const code = (prefix,n) => prefix + String(n).padStart(3,"0");
const groups = [];
const included = new Set();
function add(label,prefix,numbers,main=[]) {
  const items = [...main,...numbers].map(n=>{
    const key=code(prefix,n);
    assert(!included.has(key), key);
    included.add(key);
    const r=entries.get(key);
    const f = r.fields ?? {}, title = f.Placement?.Collection;
    return {key, title: main.includes(n) ? title : r.name, tier:r.tier || "", price:r.price,
      line:main.includes(n), style:r.tag, stats:f.Ratings ?? f["Restaurant stats"] ?? f["Equipment modifiers"] ?? {},
      upkeep: f.Ratings?.Upkeep ?? f.Inventory?.Upkeep, durability:f.Maintenance?.Durability};
  });
  items.sort((a,b)=>(a.price??Infinity)-(b.price??Infinity)||a.key.localeCompare(b.key));
  groups.push({label,kind:prefix,items});
}
// Original and event pieces have no collection tag. Associate only comparable uses.
const legacy = [[1,17,227],[2,18],[],[20,21],[3,4,19],[5,22],[6,23],[7,44,228],[24],[],
  [8,26],[28],[27],[],[9,29],[10,25],[],[11,33],[34],[12],[13],[42],[31],[30],[43],[37],[15,38],[14,41],[45,46],[]];
const seq = (n,count,step=1)=>Array.from({length:count},(_,i)=>n+i*step);
for(let i=0;i<legacy.length;i++){
  const main = seq(47+i*6,6);
  const label = entries.get(code("F",main[0])).family;
  assert(main.every(n=>entries.get(code("F",n)).family===label));
  add(label,"F",legacy[i],main);
}
for(const [name,nums] of [["Wall art",[16,39]],["Chemical cabinet",[32]],["Glass rack",[35]],["Floor drain",[36]],["Acoustic panel",[40]],["Market canopy",[229]]]) add(name,"F",nums);
for(const [n,title] of ["Footwear","Management","Ownership","Service","Dishwashing","Chef","Cook","Host"].entries()){
  add(title+" gear","I",n===0?[1,2]:n===1?seq(3,7):seq(10+6*(n-2),6));
}
add("Floor materials","B",seq(1,12));
for(const [i,label] of ["Walls","Doors","Service doors","Windows","Arches"].entries()) add(label,"B",seq(13+i,6,5));
add("Utilities","B",seq(43,5));
for(let i=0;i<4;i++) add("Uniforms  /  Staff "+(i+1),"C",seq(1+i,5,4));
for(const [i,label] of ["Venues","Events","Courses","Dish flow","Supplies","Service props"].entries()) add(label,"P",seq(1+i*6,6));
const target="artwork/3d/families.json";
groups.find(g=>g.label==="Cook gear").items.push({key:"T001",title:"Kitchen tongs",tier:"Station prop",line:false,stats:{}});
const out=JSON.stringify(groups,null,2)+"\n";
assert.equal(included.size,377);
if(process.argv.includes("--check")) assert.equal(fs.readFileSync(target,"utf8").replaceAll("\r\n","\n")===out,true,"Refresh the studio groups with node tools/three/families.mjs");
else fs.writeFileSync(target,out);
console.log(groups.length,"groups,",included.size,"directory entries, 30 complete furniture collections");

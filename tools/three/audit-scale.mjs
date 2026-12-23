// Run after build:server and stage:models. This report stays outside player packages.
import assert from "node:assert/strict";
import fs from "node:fs";
import {catalog,furniture,groups,measure,metadata,supply} from "./measure-catalog.mjs";

const {read,here}=measure("scale","measure-scale",["measurements.json","yardstick.glb"]);
const {yard,actors,models}=read("measurements.json");
const inRange=(value,min,max,label)=>assert(Number.isFinite(value)&&value>=min&&value<=max,
  label+" measured "+value+" m, expected "+min+"–"+max+" m");
inRange(yard,.914399,.914401,"Yardstick");
assert(actors.length>=40);
const names=new Set(actors.map(a=>a.face));
const players=[];
for(const face of names){
  const looks=actors.filter(a=>a.face===face);
  assert(looks.length===2&&looks.some(a=>a.cut==="shaved"),face);
  for(const a of looks){
    inRange(a.feet,-.025,.025,face+" sole");
    inRange(a.top,1.72,a.cut==="shaved"?1.8:1.88,face+" head");
    inRange(a.eyes,1.58,1.62,face+" eyes");
    inRange(a.seated,1.21,1.25,face+" dining eyes");
    players.push({key:face+" / "+a.cut,name:face[0].toUpperCase()+face.slice(1)+" · "+a.cut,
      group:"Player",span:[null,a.top,null],eyes:a.eyes,seated:a.seated});
  }
}
const tallest=Math.max(...actors.map(a=>a.top));
const player=actors.find(a=>a.cut==="shaved").top;
const entries=new Map(catalog.map(m=>[m.key,m]));
for(const key of metadata.keys())assert(Object.hasOwn(models,key),"Missing "+key);
const rows=[];
let copies=0;
for(const [key,m] of Object.entries(models)){
  const {span,base}=m;
  assert(span.length===3&&span.every(n=>Number.isFinite(n)&&n>=0&&(n>0||key.startsWith("ground/"))),key);
  if(/^supply-O\d+-V\d+\//.test(key)){
    const original=models[key.replace(/-V\d+\//,"/")];
    assert(original&&span.every((n,i)=>Math.abs(n-original.span[i])<.001),"Split pack changed dimensions "+key);
    copies++;
    continue;
  }
  const group=metadata.get(key)?.group??groups[key.split(/[/-]/)[0]];
  assert(group,"Unknown model group "+key);
  const name=metadata.get(key)?.name??key.replace(/^[^/-]+[/-]/,"").replaceAll(/[-_]/g," ");
  const source=/^(?:[BCIPT]\d|wear-|finish\/|ground\/)/.test(key);
  if(/^F\d/.test(key)){
    assert(entries.has(key));
    inRange(base,-.01,2.65,key+" placement");
    inRange(base+span[1],.01,2.651,key+" top");
    if(m.rise)inRange(base,-.004,.004,key+" toe kick");
    const id=entries.get(key).id;
    if(["pendant-light","pendants"].includes(id)||id.endsWith("-acoustic-light")){
      assert(m.ceiling,key+" unmounted");
      inRange(base,tallest+.06,2.65,key+" head clearance");
      inRange(base+span[1],2.649,2.651,key+" ceiling");
    }
  }
  if(key.startsWith("plate/")){
    inRange(Math.max(span[0],span[2]),.05,.34,key+" serving width");
    inRange(span[1],.01,.3,key+" serving height");
  }
  if(key.startsWith("bicycle/"))inRange(span[0],1.55,2.15,key+" length");
  rows.push({key,name,group,source,...m});
}
for(const item of supply)for(const [i,v] of item.variants.entries()){
  const key="supply-"+item.code+"/V"+i;
  const {span}=models[key];
  // Catalog and glTF swap up and depth. Cars face along X, including mirrors.
  assert(span.every((n,j)=>Math.abs(n-v.size[[0,2,1][j]])<.001),"Catalog size mismatch "+key);
  if(item.bay==="personal"){
    inRange(span[0],2.8,5.8,key+" car length");
    inRange(span[1],1.05,2.4,key+" car height");
    inRange(span[2],1.55,2.55,key+" car width");
  }
}
// Broad art bounds for whole assemblies. Use actual sockets for work height,
// since backsplashes, overhead shelves and taps change a model's total span.
const heights={
  range:[.87,.90],counter:[.85,.95],island:[.85,.95],"coffee-table":[.33,.53],
  "table-two":[.70,.81],"pool-table":[.75,.95],carpet:[.001,.02],shower:[2,2.55],
  bath:[.55,1.2],wardrobe:[1.65,2.45]
};
for(const def of furniture){
  const key="home/"+def.id;
  const [x,y,z]=models[key].span;
  inRange(x,.05,def.width*.5+.04,key+" footprint X");
  inRange(z,.05,def.height*.5+.04,key+" footprint Z");
  inRange(y,...(heights[def.category]??[.001,2.65]),key+" height");
  if(def.category==="bed")inRange(z,1.9,2.65,key+" length");
  if(["chair","sofa","armchair"].includes(def.category)){
    const {seat,seated}=models[key];
    inRange(seat,.26,Math.min(y+.01,.75),key+" cushion");
    inRange(seated-seat,.80,.84,key+" seated eye offset");
  }
}
const count=rows.filter(r=>r.rise).length;
assert(count&&rows.some(r=>r.work)&&copies>0);
const template=fs.readFileSync(new URL("./scale-report.html",import.meta.url),"utf8");
const payload=JSON.stringify({yard,player,players,rows,copies}).replaceAll("<","\\u003c");
fs.writeFileSync(here("index.html"),template.replace("/* measurements */",()=>payload));
console.log(players.length+" player looks, "+rows.length+" distinct records, "+copies+" matching split packs.");
console.log(furniture.length+" home items, "+count+" supported restaurant variants, "+rows.filter(r=>r.ceiling).length+" ceiling fixtures.");
console.log(here("index.html"));

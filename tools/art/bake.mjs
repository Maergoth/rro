// Run from the repository root. Batches can be rendered by sequence number.
import {scene,render} from "./studio.mjs";
import {dining} from "./dining.mjs";
import {kitchen} from "./kitchen.mjs";
import {service} from "./service.mjs";
import {availableParallelism} from "node:os";
import {Worker,workerData,isMainThread} from "node:worker_threads";
import fs from "node:fs";
const catalog=JSON.parse(fs.readFileSync("planning/art-production.json")).furniture.filter(f=>f.modelSource!=="operations");
const angles=[0,90,180,270];
function model(n){
  if([1,2,3,4,17,18,19,20,21,227].includes(n)||n>=47&&n<=76)return dining;
  if([8,9,10,11,12,13,25,26,27,28,29,33,34,35,36,42].includes(n)||n>=107&&n<=178)return kitchen;
  if([5,6,7,22,23,24,44,45,46,228].includes(n)||n>=77&&n<=106||n>=215&&n<=226)return service;
  return null;
}
const tmp="run/isometric";
if(!isMainThread){
  for(const n of workerData){
    const {id,assetId,tier,footprint}=catalog[n-1],{width:w,height:d}=footprint;
    const style=n>=227?"seasonal":n>=47?id.split("-")[0]:tier;
    const entry={id,assetId,footprint,views:[],alternate:[]};
    const draw=model(n)??(await import("./decor.mjs")).decor;
    for(const second of [false,true]){
      const s=scene({n,id,w,d,style,second});draw(s);
      if(!s.parts.length) throw Error("No model for "+id);
      for(const angle of angles){
        const file="artwork/isometric/"+assetId+"/"+(second?"alt-":"")+angle+".png";
        const view=await render(s.parts,angle,file);
        if(view.occluded)throw Error("Empty render "+file);
        entry[second?"alternate":"views"].push(view);
      }
    }
    fs.writeFileSync(tmp+"/"+n+".json",JSON.stringify(entry));
  }
}else{
  const batch=process.argv.slice(2);
  fs.mkdirSync(tmp,{recursive:true});
  const nums=catalog.map(e=>e.sequence).filter(n=>!batch.length||batch.includes("main")&&model(n)||batch.includes("decor")&&!model(n)||batch.includes(String(n)));
  const threads=Math.min(6,availableParallelism(),nums.length);
  await Promise.all(Array.from({length:threads},(_,i)=>new Promise((resolve,reject)=>{
    const worker=new Worker(new URL(import.meta.url),{workerData:nums.filter((n,k)=>k%threads===i)});
    worker.on("exit",code=>code?reject(Error("worker "+code)):resolve());
    worker.on("error",reject);
  })));
  console.log("Rendered",nums.length,"models in two finishes and four views.");
  if(catalog.every(e=>fs.existsSync(tmp+"/"+e.sequence+".json"))){
    const sprites=catalog.map(e=>JSON.parse(fs.readFileSync(tmp+"/"+e.sequence+".json")));
    fs.writeFileSync("planning/isometric-manifest.json",JSON.stringify({schemaVersion:1,tilePx:{width:128,height:64},sprites},null,2)+"\n");
  }
}

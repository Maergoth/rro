import fs from "node:fs";
import {scene,render} from "./studio.mjs";
import {character,wearable} from "./character.mjs";
import {Worker,workerData,isMainThread} from "node:worker_threads";
const read=p=>JSON.parse(fs.readFileSync(p));
const appearance=read("packages/game-data/core/appearance.json");
const {items}=read("packages/game-data/core/role-equipment.json");
const tasks=[];
for(const outfit of appearance.outfitSilhouettes)for(let person=0;person<4;person++)tasks.push({outfit,person});
const tmp="run/characters",root="artwork/characters";
const poses=[0,90,180,270,"front"];
function pose(index,base=[]){
  return {portrait:index==="front",density:index==="front"?144:64*Math.SQRT2,base};
}
if(!isMainThread){
  for(const {outfit,person} of workerData){
    const entry={outfit,person,uniforms:[],gear:[]};
    const key=outfit+"-"+person;
    for(const palette of appearance.palettes){
      const s=scene({person,outfit,palette});character(s);
      const views=[];
      for(const angle of poses){
        const view=await render(s.parts,Number(angle)||0,root+"/"+key+"/"+palette.id+"-"+angle+".png",pose(angle));
        views.push({...view,rotation:angle});
      }
      entry.uniforms.push({palette:palette.id,views});
    }
    // Depth-test the wearable against the neutral body. Reuse the result for
    // all colors, since palette choice never changes the silhouette.
    const base=scene({person,outfit,palette:appearance.palettes[0]});character(base);
    for(const [i,item] of items.entries()){
      if(item.kind!=="equipment")continue;
      const s=scene({outfit,person});wearable(s,i+1);
      const views=[];
      for(const angle of poses){
        const view=await render(s.parts,Number(angle)||0,tmp+"/"+key+"-"+item.id+"-"+angle+".png",pose(angle,base.parts));
        views.push({...view,rotation:angle});
      }
      entry.gear.push({id:item.id,views});
    }
    fs.writeFileSync(tmp+"/"+key+".json",JSON.stringify(entry));
  }
}else{
  fs.mkdirSync(tmp,{recursive:true});
  const threads=5;
  await Promise.all(Array.from({length:threads},(_,i)=>new Promise((resolve,reject)=>{
    const worker=new Worker(new URL(import.meta.url),{workerData:tasks.filter((t,k)=>k%threads===i)});
    worker.on("error",reject);worker.on("exit",code=>code?reject(Error("worker "+code)):resolve());
  })));
  const characters=tasks.map(({outfit,person})=>read(tmp+"/"+outfit+"-"+person+".json"));
  const pool=new Map();
  fs.mkdirSync(root+"/gear",{recursive:true});
  let hidden=0;
  for(const c of characters)for(const item of c.gear)for(const view of item.views){
    if(view.occluded){hidden++;continue}
    if(!pool.has(view.sha256)){
      const file=root+"/gear/"+item.id+"-"+view.rotation+"-"+view.sha256.slice(0,12)+".png";
      fs.copyFileSync(view.path,file);
      pool.set(view.sha256,file);
    }
    view.path=pool.get(view.sha256);
  }
  console.log({bases:characters.length*6*5,visibleOverlays:pool.size,hidden});
  fs.writeFileSync("planning/character-manifest.json",JSON.stringify({schemaVersion:1,poses,characters},null,2)+"\n");
}

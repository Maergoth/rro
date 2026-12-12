// Resolve the original art definitions BEFORE projection. Units here are half-metre cells.
// Run from the repository root with the art dependency lock installed.
import {scene} from "../art/studio.mjs";
import {dining} from "../art/dining.mjs";
import {kitchen} from "../art/kitchen.mjs";
import {service} from "../art/service.mjs";
import {decor} from "../art/decor.mjs";
import {building,utility} from "../art/building.mjs";
import {character,wearable} from "../art/character.mjs";
import {consumable,prop} from "./props.mjs";
import {kitchenTool} from "./tools.mjs";
import fs from "node:fs";
import assert from "node:assert/strict";
import {createRequire} from "node:module";
const sharp=createRequire(new URL("../art/package.json",import.meta.url))("sharp");

const read=p=>JSON.parse(fs.readFileSync(p+".json","utf8"));
const {furniture,roleItems}=read("planning/art-production"),dir="run/models/";
const spec=read("packages/game-data/core/construction"),looks=read("packages/game-data/core/appearance");
global.window={};await import("../../artwork/directory-data.js");
const rows=window.DIRECTORY.rows;
rows.push({code:"T001",id:"kitchen-tongs",name:"Kitchen Tongs",group:"Station tools",kind:"Inventory"});
const batch=[];
fs.mkdirSync(dir,{recursive:true});
function put(code,s,extra={}){
  const entry=rows.find(r=>r.code===code);
  assert.ok(entry&&s.parts.length,code);
  const {id,name,group,kind}=entry;
  const slug=kind==="Crew"?"crew":kind.toLowerCase().split(" ")[0];
  const letter=extra.variant==="alternate"?"-alt":"";
  const key=code+letter;
  const file=slug+"/"+key+"-"+id+".glb";
  batch.push({code,key,id,name,category:group,kind,file,...extra,parts:s.parts});
}
const code=(k,n)=>k+String(n).padStart(3,"0");
const scaleZ=(p,f)=>{p.z*=f;p.hz*=f};
function diningFit(s,seats){
  const {n,style}=s,desk=n===45||n===46||n>=215&&n<=220,booth=[3,19].includes(n)||n>=71&&n<=76;
  const seatHeights={essential:.732,craftsman:.743,endurance:.725,hospitality:.7675,precision:.745,reclaimed:.683};
  const cafe=n===1||n===17||n===227||n>=47&&n<=52;
  const communal=n>=59&&n<=64;
  const chairHeight=({1:.743,2:.743,4:.7675,17:.7675,18:.7675,20:.7675,21:.795,227:.683})[n]??seatHeights[style];
  const crowded=n===63;
  const scaleW=crowded?1.12:1;
  for(const seat of seats){
    const {type,yaw,tag}=seat;
    const sideX=-Math.sin(yaw),sideY=Math.cos(yaw);
    const asChair=type==="chair",bench=type==="bench";
    const h=desk?.7145:asChair&&n===70?.78:chairHeight;
    const setback=desk?.24:asChair?0:n===4?.09:cafe?.13:n===2||n===18?.07:.12;
    const depth=desk||asChair?1:1.14;
    const shiftX=sideX*setback,shiftY=sideY*setback;
    // Preserve the unoccupied footprint as closely as possible. The chair
    // only slides further out along local +Y during occupation.
    if(!bench)for(const p of s.parts.filter(p=>p.component===tag)){
      const back=(p.x-seat.x)*sideX+(p.y-seat.y)*sideY;
      p.x+=(seat.x*(scaleW-1))+shiftX+sideX*(depth-1)*back;
      p.y+=shiftY+sideY*(depth-1)*back;
      scaleZ(p,.82/h);
    }
    // Hip is slightly ahead of the center of a padded backrest.
    const cushion=bench?0:n===21?-.13:asChair?-.033:-.07;
    const parked=bench||asChair?0:desk?.33:n===4?.46:n===18||n===2?.34:communal?.36:.39;
    const rawX=seat.x,rawY=seat.y;
    seat.x=seat.x*scaleW+shiftX+sideX*(cushion+parked);
    seat.y+=shiftY+sideY*(cushion+parked);
    if(bench){
      // Three guests in the top tier share an extended booth. The rear
      // banquette needs extra leg room along its narrow side.
      if(n===4)seat.y+=.34;
      if(booth){
        seat.x+=sideX*(style==="reclaimed"?.20:.115);
        seat.y*=n===75?1.6:1.12;
      }
    }
    seat.park=parked;
    seat.pull=bench||asChair?0:.71;
    seat.access=0;
    if(bench){
      const along=rawX*sideY-rawY*sideX;
      const half=n===4?2.395:n===75?1.491:1.044;
      seat.access=(along<0?-1:1)*(half+.58)-along*(n===4?1:n===75?1.6:1.12);
    }
    seat.surface=.82;
  }
  for(const p of s.parts){
    if(p.component.startsWith("Chair"))continue;
    if(p.component==="bench"){
      scaleZ(p,.82/.7305);
      if(n===4)p.y+=.34;
      else {
        p.x+=Math.sign(p.x)*(style==="reclaimed"?.20:.115);
        const mul=n===75?1.6:1.12;
        p.y*=mul;
        // local X follows the length of a rotated upholstered bench
        if(p.type===0&&Math.abs(p.axes[0][1])>.95)p.hx*=mul;
      }
    }else{
      if(crowded){p.x*=scaleW;if(p.type===0&&p.hx>1.5)p.hx*=scaleW;}
      if(p.component==="settings"||p.z>1.15)p.z+=.35;
      else scaleZ(p,1.5/1.15);
      // The tight banquette and its two tabletops are centered between guests.
      if(n===4)p.y+=.065;
    }
  }
}
for(const f of furniture){
  const {sequence:n,id,tier,footprint:{width:w,height:d}}=f;
  const style=n>=227?"seasonal":n>=47?id.split("-")[0]:tier;
  const make=f.category==="Dining"?dining:
    [8,9,10,11,12,13,25,26,27,28,29,33,34,35,36,42].includes(n)||n>=107&&n<=178?kitchen:
    [5,6,7,22,23,24,44,45,46,228].includes(n)||n>=77&&n<=106||n>=215&&n<=226?service:decor;
  for(const second of [false,true]){
    const seats=[];
    const recordSeat=(type,x,y,yaw)=>{
      const tag="Chair"+String(seats.length+1).padStart(2,"0");
      seats.push({tag,type,x,y,yaw:type==="desk"?Math.PI:yaw});return tag;
    };
    const s=scene({mesh:true,n,id,style,w,d,second,recordSeat});make(s);
    if(seats.length)diningFit(s,seats);
    if(f.category==="Dining")assert.equal(seats.length,f.stats.seats,f.id);
    put(code("F",n),s,{variant:second?"alternate":"standard",footprint:[w,d],seats});
  }
}
for(const [i,f] of spec.surfaces.entries()){
  const s=scene({mesh:true});s.box(0,0,-.038,1,1,.076,"white",0);
  put(code("B",i+1),s,{tile:i});
}
let ix=spec.surfaces.length;
for(const {id:wall} of spec.wallStyles)for(const kind of ["solid","door","service-door","window","arch"]){
  const s=scene({mesh:true,wall,kind});building(s);put(code("B",++ix),s);
}
for(const id of spec.utilityTypes){
  const s=scene({mesh:true,utility:id});utility(s);put(code("B",++ix),s);
}
const floor=await sharp("artwork/materials/floors.png").resize(1152,1536,{fit:"fill"}).removeAlpha().png().toBuffer();
for(const [i,f] of spec.surfaces.entries()){
  await sharp(floor).extract({left:9+(i%3)*384,top:9+Math.floor(i/3)*384,width:364,height:364}).png().toFile(dir+"tile"+i+".png");
}
for(const it of roleItems){
  const s=scene({mesh:true,person:0,outfit:"classic"});
  if([19,28,30,34].includes(it.sequence)){
    kitchenTool(s,it.sequence);
    put(code("I",it.sequence),s,{wearable:true,gripSpace:true});
    continue;
  }
  if(it.kind==="equipment")wearable(s,it.sequence);
  else consumable(s,it.sequence);
  put(code("I",it.sequence),s,{wearable:it.kind==="equipment"});
}
{
  const s=scene({mesh:true});
  kitchenTool(s,0);
  put("T001",s,{wearable:true,gripSpace:true,stationTool:true});
}
for(let i=1;i<=36;i++){
  const s=scene({mesh:true});
  prop(s,i);put(code("P",i),s);
}
ix=0;
for(const outfit of looks.outfitSilhouettes)for(let person=0;person<4;person++){
  // Sentinel colors select the two live uniform dye slots.
  const s=scene({mesh:true,outfit,person,palette:{primary:"#012301",secondary:"#012302"}});
  character(s);
  assert.ok(s.parts.every(p=>p.component));
  put(code("C",++ix),s,{outfit,person});
}
const data={models:batch,palettes:looks.palettes,cellsToMetres:.5};
fs.writeFileSync(dir+"shapes.json",JSON.stringify(data,(k,v)=>typeof v==="number"?Math.round(v*1e7)/1e7:v));
console.log({models:batch.length,solids:batch.reduce((a,b)=>a+b.parts.length,0),seats:batch.reduce((a,b)=>a+(b.seats?.length||0),0)});

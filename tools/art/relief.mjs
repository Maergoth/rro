// node tools/art/relief.mjs from repo root with the art lock installed.
// Bake numeric tangent slopes (RG) and height (B) in the exact UV space of
// each GLB. RGB remains linear data. No changes to the source art or mesh.
import fs from "node:fs";
import sharp from "sharp";
import assert from "node:assert/strict";

const base="artwork/3d/models/";
const models=JSON.parse(fs.readFileSync(base+"catalog.json")).models;
const clamp=x=>Math.min(1,Math.max(0,x));
const mix=(a,b,t)=>a+(b-a)*t;
const smooth=x=>clamp(x)**2*(3-2*clamp(x));
const wrap=(i,n)=>(i%n+n)%n;
const sample=(buffer,n,x,y)=>buffer[wrap(x,n)+n*wrap(y,n)];

function blur(data,n,steps){
  let filtered=data;
  for(let i=0;i<steps;i++){
    const src=filtered;
    filtered=src.map((value,k)=>{
      const x=k%n,y=Math.floor(k/n);
      return (4*value+sample(src,n,x-1,y)+sample(src,n,x+1,y)+sample(src,n,x,y-1)+sample(src,n,x,y+1))/8;
    });
  }
  return filtered;
}
async function pack(name,h,n,strength){
  const output=Buffer.alloc(n*n*3);
  for(let k=0;k<h.length;k++){
    const x=k%n,y=Math.floor(k/n);
    const dx=strength*(sample(h,n,x-1,y)-sample(h,n,x+1,y));
    const dy=strength*(sample(h,n,x,y-1)-sample(h,n,x,y+1));
    const scale=127/Math.sqrt(1+dx*dx+dy*dy);
    output[3*k]=Math.round(128+dx*scale);
    output[3*k+1]=Math.round(128+dy*scale);
    output[3*k+2]=Math.round(255*clamp(h[k]));
  }
  const bytes=await sharp(output,{raw:{width:n,height:n,channels:3}}).webp({lossless:true}).toBuffer();
  fs.writeFileSync(base+"relief-"+name+".bin",bytes);
  console.log(name,n,bytes.length);
}

function floorHeight(id,x,y,luma,low,r,g,b){
  const fine=luma-low;
  // Shade changes within stone and timber carry fine relief. Pigment on
  // polished cement or terrazzo should never look carved into the floor.
  switch(id){
    case "quarry-tile":return .12+.65*smooth((r-g-.055)*5.5)+fine*.36;
    case "white-hex":return .14+.68*smooth((luma-.55)*3.2);
    case "sealed-concrete":return .62+fine*.92+(low-.65)*.45;
    case "slate-tile":return .53+fine*1.3+(low-.29)*1.5;
    case "oak-plank":return .78+fine*.68-Math.max(0,-fine-.11)*1.8;
    case "walnut-plank":return .78+fine-.51*(1-smooth((luma-.038)*10));
    case "rubber-kitchen":{
      // The round nonslip studs are dark at both heights. Model each one
      // explicitly so the baked highlight does not become a second ridge.
      const dx=wrap(x-16+18.6,37.2)-18.6,dy=wrap(y-11+18.7,37.4)-18.7;
      return .23+.57*smooth((14-Math.hypot(dx,dy))*.36)+fine*.67;
    }
    case "entry-mat":return .55+fine*1.23+(low-.52)*.85;
    case "outdoor-paver":return .72+fine*.72-Math.max(0,.34-low)*2.1;
    case "terrazzo":case "pattern-cement":case "commercial-vinyl":
      return .71+fine*.09-.51*smooth((1.55-Math.min(x,y,363-x,363-y))*.68);
    default:throw Error("Missing floor finish "+id);
  }
}
for(const {file,id} of models.filter(m=>/^B0(0[1-9]|1[0-2])$/.test(m.key))){
  const glb=fs.readFileSync(base+file);
  const headerEnd=20+glb.readUInt32LE(12);
  const json=JSON.parse(glb.subarray(20,headerEnd));
  const view=json.bufferViews[json.images[0].bufferView];
  const start=headerEnd+8+view.byteOffset;
  const {data,info}=await sharp(glb.subarray(start,start+view.byteLength)).removeAlpha().raw().toBuffer({resolveWithObject:true});
  const n=info.width;
  assert.deepEqual([n,info.height,info.channels],[364,364,3]);
  const luma=Float32Array.from({length:n*n},(_,k)=>(data[k*3]*.3+data[k*3+1]*.6+data[k*3+2]*.1)/255);
  const low=blur(luma,n,16);
  const h=luma.map((l,k)=>clamp(floorHeight(id,k%n,Math.floor(k/n),l,low[k],data[3*k]/255,data[3*k+1]/255,data[3*k+2]/255)));
  await pack(id,blur(h,n,2),n,.88);
}

// Periodic layers of pores, tool marks, grain and fibres for close views.
// Walls use this field at their own scale. The floor gets a second, much
// finer layer, repeated at a different pitch to break up repeated cells.
let seed=71;
function noise(w,h=w){
  const field=Float32Array.from({length:w*h},()=>((seed=Math.imul(1664525,seed)+1013904223>>>0)/4294967296-.5));
  return (u,v)=>{
    const px=wrap(u*w,w),py=wrap(v*h,h),x=Math.floor(px),y=Math.floor(py);
    const a=smooth(px-x),b=smooth(py-y);
    const edge=i=>mix(field[i*w+x],field[i*w+(x+1)%w],a);
    return mix(edge(y),edge((y+1)%h),b);
  };
}
const broad=noise(6),flake=noise(22),pores=noise(70),grain=noise(230),streak=noise(9,159),fibre=noise(25,287);
const tau=Math.PI*2;
const finishes={
  timber(u,v){
    const bend=v+.032*broad(u,v)+.005*flake(u,v)+.016*Math.sin(tau*u);
    return .56+.105*Math.sin(29*tau*bend)+.53*streak(u,bend)+.3*fibre(u,bend)+.11*grain(u,v);
  },
  clay(u,v){
    return .56+.28*broad(u,v)+.31*flake(u,v)+.29*pores(u,v)+.2*grain(u,v)-.31*smooth((pores(u,v)-.27)*5);
  },
  plaster(u,v){return .55+.12*broad(u,v)+.32*flake(u,v)+.25*pores(u,v)+.32*grain(u,v);},
  glazed(u,v){return .55+.34*broad(u,v)+.12*flake(u,v)+.08*grain(u,v);},
  steel(u,v){return .53+.51*fibre(u,v)+.34*streak(u,v)+.12*grain(u,v);},
  woven(u,v){return .55+.16*Math.cos(88*tau*u)*Math.sin(88*tau*v)+.23*fibre(u,v)+.19*grain(u,v);}
};
for(const [name,fn] of Object.entries(finishes)){
  const n=384;
  const h=Float32Array.from({length:n*n},(_,k)=>clamp(fn((k%n)/n,Math.floor(k/n)/n)));
  await pack(name,h,n,.78);
}

// Run from the repository root. These are linear data, never sRGB imports.
// Bake at authoring time. The renderer only decodes, mipmaps and shares pages.
import assert from "node:assert/strict";
import {readFileSync,writeFileSync} from "node:fs";
import sharp from "sharp";
import {artBrief} from "./brief.mjs";

const brief=artBrief("maps","Surface-specific normals for lacquer, rubber, leather, wood, metal, stone, brick, fabric and matte props across the playable world");
console.log("Art direction",brief.version,brief.words,"words",brief.referenced_image_paths);
const path=id=>"artwork/3d/models/relief-"+id+".bin";
const check=process.argv.includes("--check");
const tau=2*Math.PI, sat=x=>Math.max(0,Math.min(x,1)), smooth=x=>sat(x)**2*(3-2*sat(x));
const frac=x=>x-Math.floor(x), lerp=(x,y,t)=>x+t*(y-x);
const edge=x=>Math.abs(frac(x+.5)-.5);
let seed=0x75142;
const random=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
function noise(w,h=w){
  const data=Float32Array.from({length:w*h},()=>random()-.5);
  return (u,v)=>{
    const a=frac(u)*w,b=frac(v)*h,x=Math.floor(a),y=Math.floor(b);
    const row=j=>lerp(data[j*w+x],data[j*w+(x+1)%w],smooth(a-x));
    return lerp(row(y),row((y+1)%h),smooth(b-y));
  };
}
// Scraped edges in honed stone, pebbled hides and expanded cork each have
// their own cell scale. Wrap feature points as well as the final derivative.
function cells(n){
  const site=Float32Array.from({length:n*n*3},random);
  return (u,v)=>{
    const x=frac(u)*n,y=frac(v)*n;
    let a=10,b=10,p=0;
    for(let j=Math.floor(y)-1;j<=Math.floor(y)+1;j++)
      for(let i=Math.floor(x)-1;i<=Math.floor(x)+1;i++){
        const k=3*((i+n)%n+(j+n)%n*n);
        const d=(x-i-.12-.76*site[k])**2+(y-j-.12-.76*site[k+1])**2;
        if(d<a){b=a;a=d;p=site[k+2]-.5;}else b=Math.min(b,d);
      }
    return [Math.sqrt(b)-Math.sqrt(a),p];
  };
}

let bytes=0,count=0;
async function write(id,n,buffer){
  const channels=buffer.length/n/n;
  const output=await sharp(buffer,{raw:{width:n,height:n,channels}}).webp({lossless:true}).toBuffer();
  const file=path(id);
  if(check){
    const decoded=await sharp(readFileSync(file)).raw().toBuffer();
    assert(decoded.equals(buffer),"Regenerate "+file);
  }else writeFileSync(file,output);
  bytes+=output.length;
  count++;
}

// Both channels encode signed tangent components around byte 128. When
// paired, BA encodes a second independent normal at the same UV pitch.
async function bake(id,n,fn,power=1,paired=false){
  const h=new Float32Array(n*n), second=paired?new Float32Array(n*n):null;
  const channels=paired?4:3, data=Buffer.alloc(n*n*channels);
  for(let k=0;k<h.length;k++){
    const value=fn((k%n+.5)/n,(Math.floor(k/n)+.5)/n,k);
    if(paired){h[k]=value[0];second[k]=value[1];}
    else {h[k]=sat(value);data[k*3+2]=Math.round(h[k]*255);}
  }
  function slopes(field,c,gain){
    let xx=0,yy=0,sx=0,sy=0;
    for(let k=0;k<h.length;k++){
      const x=k%n, y=k-x;
      const dx=gain*(field[y+(x+n-1)%n]-field[y+(x+1)%n]);
      const dy=gain*(field[(k+h.length-n)%h.length]-field[(k+n)%h.length]);
      const scale=127/Math.hypot(1,dx,dy);
      const a=Math.round(dx*scale),b=Math.round(dy*scale);
      data[k*channels+c]=128+a;data[k*channels+c+1]=128+b;
      xx+=a*a;yy+=b*b;sx+=a;sy+=b;
    }
    assert(Math.max(xx,yy)>h.length*2 && Math.max(Math.abs(sx),Math.abs(sy))<h.length*.6,id+" flat or biased normals");
  }
  slopes(h,0,paired?power[0]:power);
  if(paired)slopes(second,2,power[1]);
  await write(id,n,data);
}

const mass=noise(6),flake=noise(21),pores=noise(78),dust=noise(184);
const fibre=noise(16,201),rib=noise(62,7),fissure=noise(18,3);
const hide=cells(53),stone=cells(14),chips=cells(37);
const surfaces={
  leather(u,v){
    const [groove,patch]=hide(u+.012*flake(u,v),v+.006*pores(u,v));
    return .49+.18*smooth(groove*4)+.081*patch+.11*dust(u,v)+.08*flake(u,v);
  },
  rubber(u,v){
    // Mould stipple is intentionally isotropic on tyres, grips and soles.
    const grain=pores(u,v);
    return .54+.23*grain+.17*dust(u,v)-.135*smooth((grain-.19)*6);
  },
  resin:(u,v)=>.55+.055*flake(u,v)+.07*pores(u,v)+.132*dust(u,v),
  paper:(u,v)=>.55+.158*fibre(u+v,v)+.16*dust(u,v)+.066*pores(u,v)+.065*rib(u,v),
  cork(u,v){
    const [rim,piece]=chips(u,v);
    return .52+piece*.24+.083*smooth(rim*8)+.2*pores(u,v)+.19*dust(u,v);
  },
  honed(u,v){
    const [rim,piece]=stone(u+.03*mass(u,v),v+.04*mass(v,u));
    return .55+piece*.079-.043*smooth(1-rim*9)+.116*dust(u,v)+.073*pores(u,v);
  },
  rock(u,v){
    const [rim,piece]=stone(u+.094*mass(u,v)+.025*flake(u,v),v+.043*mass(v,u));
    return .56+piece*.19-.15*smooth(1-rim*6)+.27*pores(u,v)+.16*dust(u,v)+.14*flake(u,v);
  },
  sand:(u,v)=>.54+.29*dust(u,v)+.196*pores(u,v)+.051*Math.sin(tau*(v*11+mass(u,v))),
  brick(u,v){
    const y=v*6,x=u*3+.5*Math.floor(y);
    const joint=Math.min(edge(x)/3,edge(y)/6);
    return .385+.204*smooth((joint-.003)*119)+.12*flake(u,v)+.138*pores(u,v)+.142*dust(u,v);
  },
  bark(u,v){
    const x=u+.041*mass(u,v)+.009*flake(u,v);
    return .55+.48*fissure(x,v)+.28*rib(x,v)+.13*dust(x,v)-.17*smooth((rib(x,v)-.18)*6);
  },
  leaf(u,v){
    const x=u+.024*mass(u,v),fold=edge(x*5);
    const vein=edge(v*13-fold*2.35);
    return .52+.135*smooth(1-fold*13)+.09*smooth(1-vein*6)+.14*pores(u,v)+.081*dust(u,v);
  },
  rind:(u,v)=>.56+.13*flake(u,v)-.14*smooth((pores(u,v)-.13)*5)+.14*dust(u,v),
  crumb:(u,v)=>.57+.15*flake(u,v)+.24*pores(u,v)-.22*smooth((pores(u,v)-.16)*7)+.18*dust(u,v),
  scales(u,v){
    const y=v*32,x=u*24+.5*Math.floor(y);
    const d=Math.hypot(edge(x),frac(y)*.72);
    return .55+.088*Math.sin(tau*d)-.158*smooth(1-Math.abs(d-.46)*12)+.09*dust(u,v);
  }
};
for(const [id,fn] of Object.entries(surfaces))await bake(id,384,fn);

// Rest-space actor data. Follow each existing dye channel exactly so the
// crest of a thread or hair strand stays registered during animation.
async function source(id,channels){
  const {data,info}=await sharp(readFileSync(path(id))).raw().toBuffer({resolveWithObject:true});
  assert.deepEqual([info.width,info.height,info.channels],[512,512,channels]);
  return (i,c)=>data[i*channels+c]/255;
}
const tailor=await source("tailoring",3),gear=await source("accessory",3);
for(const [i,id] of ["threads","locks","pores"].entries()){
  await bake(id,512,(_u,_v,k)=>[tailor(k,i),gear(k,i)],[.68,.84],true);
}
const meal=await source("meal",4);
await bake("beads",512,(u,v,k)=>[meal(k,3),.5+.072*mass(u,v)+.025*flake(u,v)+.018*Math.cos(tau*(u*3+v*4))],[1.1,10],true);

// Register mortar and roundovers to the exact metre coordinates in
// finishes.gd. Stagger and rotation are applied to the UV in the shader.
// The tops of polished inlays stay flat regardless of their pigment.
const bevel=(d,r=.002)=>.36+.22*smooth((d-r*.47)/(r*1.82));
const grid=(x,y,w,h,r)=>bevel(Math.min(edge(x/w)*w,edge(y/h)*h),r);
const joints={
  plank:(x,y)=>grid(x,y,1,.125),
  chevron:(x,y)=>grid(x,y+Math.abs(x-.375),.375,.125),
  parquet:(x,y)=>grid(x,y,.5,.125),
  checker:(x,y)=>grid(x,y,1/3,1/3,.0028),
  star:(x,y)=>grid(x,y,.5,.5),
  scallop(x,y){
    const a=edge(x*3+Math.floor(y*6)*.5-.5),b=frac(y*6)*.5;
    const d=Math.hypot(a,b);
    const r=d>.5?Math.hypot(.5-a,.5-b):d;
    return .5+.066*smooth(1-Math.abs(r-.472)*32)+.042*smooth(1-Math.abs(r-.386)*45);
  },
  penny(x,y){
    const d=Math.hypot(edge(x/.09+Math.floor(y/.08)*.5-.5)*.09,edge(y/.08-.5)*.08);
    return .39+.2*smooth((.043-d)/.005);
  },
  marble:(x,y)=>grid(x,y,1,1),
  glaze:(x,y)=>grid(x,y,1/6,1/6,.002),
  weave:(x,y)=>grid(x,y,.03125,.125,.002),
  brick:(x,y)=>grid(x+Math.floor(y/.1)*.125,y,.25,.1,.004),
  flutes:x=>.34+.34*Math.sin(Math.PI*edge(x*16)),
  bead:x=>bevel(edge(x*8)/8)+.083*smooth(1-Math.abs(edge(x*8)-.069)*22),
  trellis(x,y){
    const a=edge(x*2+y*1.6),b=edge(x*2-y*1.6);
    return .5+.078*smooth(1-Math.min(a,b)*16)+.07*smooth(1-Math.abs(Math.hypot(a,b)-.087)*42);
  },
  slab:(x,y)=>grid(x,y,1.5,1.5,.003)
};
for(const [id,shape] of Object.entries(joints)){
  const [w,h]=({chevron:[.75,1],penny:[.72,.64],trellis:[.5,.625],slab:[1.5,1.5]})[id]??[1,1];
  await bake("joint-"+id,id==="slab"?768:512,(u,v)=>shape(u*w,v*h),id==="trellis"?3.8:id==="flutes"?1.55:1.28);
}
console.log(check?"Verified":"Baked",count,"linear normal pages,",bytes,"bytes");

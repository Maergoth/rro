// Bake a ring of cumulus relief around the horizon. No light direction or
// weather colours are stored. See relay_clouds.gdshaderinc for relighting.
import fs from "node:fs";

const width=2048, height=256, count=width*height;
let seed=7419;
function rand(){
  seed=(Math.imul(seed,1664525)+1013904223)>>>0;
  return seed/4294967296;
}
const clamp=x=>Math.max(0,Math.min(1,x));
const ease=x=>x*x*(3-2*x);
const mix=(a,b,t)=>a+(b-a)*t;
const at=(x,y)=>(x&(width-1))+width*y;
const depth=new Float32Array(count);
const shade=new Float32Array(count);
const random=Float32Array.from({length:256*256},()=>rand()-.5);
function noise(x,y){
  const u=Math.floor(x),v=Math.floor(y);
  const fetch=(i,j)=>random[(i&255)+256*(j&255)];
  const t=ease(x-u);
  return mix(mix(fetch(u,v),fetch(u+1,v),t),mix(fetch(u,v+1),fetch(u+1,v+1),t),ease(y-v));
}

// Soft union of smoothly bulging plumes. Flatten the lowest few metres
// near condensation level. Give nearer tufts their own shelves of shade.
function plume(cx,cy,cz,r,base,span,level){
  const sx=r*(1+.38*rand()),sy=r*(.78+.36*rand());
  const k=.36*r;
  for(let y=Math.max(0,Math.floor(cy-sy)); y<Math.min(height,cy+sy); y++){
    const dy=(y-cy)/sy;
    if(y<base-.17*span) continue;
    for(let x=Math.floor(cx-sx); x<cx+sx; x++){
      const d=1-dy*dy-((x-cx)/sx)**2;
      if(d<=0) continue;
      const i=at(x,y);
      const z=cz+r*Math.sqrt(d);
      const h=clamp(.5+.5*(z-depth[i])/k);
      depth[i]=mix(depth[i],z,h)+k*h*(1-h);
      shade[i]=mix(shade[i],ease(clamp((y-base+.07*span)/span))*.72+.28*Math.sqrt(d),h);
    }
  }
  if(level===0)return;
  const start=rand()*Math.PI;
  for(let i=0;i<8;i++){
    const a=start+i*2.4;
    const scale=.5+.43*rand();
    const x=scale*Math.cos(a),y=scale*Math.sin(a);
    plume(cx+x*sx,cy+y*sy,cz+.8*r*Math.sqrt(1-scale**2),r*(.21+.31*rand()),base,span,level-1);
  }
}
function bank(x,base,r,spread){
  for(let i=-5;i<=5;i++){
    const size=r*(.46+.62*rand())*(1-.63*Math.abs(i)/5);
    plume(x+spread*.1*i,base+size*(.4+.66*rand()),r*(.5+.55*rand()),size,base,1.65*r,2);
  }
}
// Asymmetrical banks and intervening clear lanes at several distances.
for(const args of [
  [42,59,34,135],[191,108,18,92],[248,121,8,56],[357,76,14,107],
  [493,91,43,201],[711,56,15,143],[774,167,17,118],
  [876,89,27,102],[929,136,18,122],[1052,48,13,125],
  [1280,102,14,96],[1414,70,42,202],[1538,104,16,77],
  [1744,85,25,125],[1807,117,13,59],[1903,61,11,70]
])bank(...args);

// Perturb the sampling domain before downsampling. The normal field stays
// broad and coherent while the outline breaks up into small wisps.
const page=Buffer.alloc(4+4*count);
page.write("RCL1");
function curl(x,y){
  return 7*noise(x/16,y/16)+3.6*noise(x/4,y/4)+1.5*noise(x/2,y/2)+noise(x,y);
}
for(let y=0;y<height;y++)for(let x=0;x<width;x++){
  let nx=0,ny=0,exposure=0,n=0;
  for(let j=0;j<3;j++)for(let i=0;i<3;i++){
    const u=x+i/3,v=y+j/3;
    const a=Math.round(u+curl(u,v)),b=Math.round(v+curl(u+62,v+113));
    const index=at(a,b),z=depth[index];
    if(!z) continue;
    const slope=(dx,dy)=>{
      const d=depth[at(a+dx,b+dy)]-z;
      return Math.max(-2.4,Math.min(2.4,d));
    };
    const dx=.48*(slope(-1,0)-slope(1,0))+.13*(slope(-3,0)-slope(3,0));
    const dy=.48*(slope(0,-1)-slope(0,1))+.13*(slope(0,-3)-slope(0,3));
    const inv=1/Math.hypot(1,dx,dy);
    nx+=dx*inv;ny+=dy*inv;
    exposure+=shade[index];
    n++;
  }
  if(!n) continue;
  const o=4+4*at(x,y);
  // Premultiply the relief as well so filtering into clear air stays soft.
  page[o]=Math.round(127.5*(nx+n)/9);
  page[o+1]=Math.round(127.5*(ny+n)/9);
  page[o+2]=Math.round(255*exposure/9);
  page[o+3]=Math.round(255*n/9);
}
fs.writeFileSync("artwork/3d/models/relay-clouds.bin",page);

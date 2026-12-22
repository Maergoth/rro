// Run from the repository root after installing the tools/art lock.
// A 25 cm repeat in local dish space. RG is tangent slope, B is the soft
// relief of crumb and peel, A isolates the cell rims for foam and droplets.
import {readFileSync,writeFileSync} from "node:fs";
import {strict as assert} from "node:assert";
import sharp from "sharp";
const file="artwork/3d/models/relief-meal.bin", n=512;
let seed=32014;
const random=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
const mod=(x,w)=>(x%w+w)%w;
const index=(x,y)=>mod(x,n)+n*mod(y,n);
const sat=u=>Math.max(0,Math.min(1,u));
const blend=u=>sat(u)**2*(3-2*sat(u));
const lerp=(a,b,v)=>a+(b-a)*v;
const byte=u=>Math.round(sat(u)*255);
function grain(w){
  const values=Float32Array.from({length:w*w},()=>random()-.5);
  return (x,y)=>{
    x*=w/n;
    y*=w/n;
    const i=Math.floor(x),j=Math.floor(y);
    const sample=v=>lerp(values[mod(v,w)*w+mod(i,w)],values[mod(v,w)*w+mod(i+1,w)],blend(x-i));
    return lerp(sample(j),sample(j+1),blend(y-j));
  };
}
const clusters=grain(8),toast=grain(23),pulp=grain(61),crumb=grain(162);
const height=Float32Array.from({length:n*n},(_,i)=>{
  const x=i%n,y=Math.floor(i/n),v=clusters(x,y);
  return .51+.13*v+.14*toast(x,y)+.16*pulp(x,y)+(.13+.08*v)*crumb(x,y);
});
const bubbles=new Float32Array(n*n);
// Pinholes collect in small islands. Unequal radii and a gently pinched
// outline give the broken rims the character of rising batter.
for(let i=0;i<4700;i++){
  const x=random()*n,y=random()*n;
  if(clusters(x,y)<-.18+random()*.3)continue;
  const r=1.4+4.9*random()**3,aspect=.74+.48*random(),angle=random()*Math.PI;
  const u=Math.cos(angle),v=Math.sin(angle),edge=Math.ceil(r*1.65),amount=.52+.48*random();
  for(let j=Math.floor(y)-edge;j<y+edge;j++)for(let k=Math.floor(x)-edge;k<x+edge;k++){
    const a=((k-x)*u+(j-y)*v)/r,b=((j-y)*u-(k-x)*v)/(r*aspect);
    const d=Math.hypot(a,b*(1+.18*a));
    if(d>=1.25)continue;
    const p=index(k,j);
    const core=blend((.83-d)*1.95),rim=blend((1.23-d)*2.6)*blend((d-.4)*2.35);
    height[p]+=amount*(.079*rim-.19*core);
    const bead=amount*(.45*rim-.27*core);
    if(Math.abs(bead)>Math.abs(bubbles[p]))bubbles[p]=bead;
  }
}
const pixels=Buffer.alloc(n*n*4);
for(let y=0;y<n;y++)for(let x=0;x<n;x++){
  const p=index(x,y),dx=height[index(x-1,y)]-height[index(x+1,y)],dy=height[index(x,y-1)]-height[index(x,y+1)];
  const strength=.5/Math.hypot(.76,dx,dy);
  pixels[4*p]=byte(.5+dx*strength);
  pixels[4*p+1]=byte(.5+dy*strength);
  pixels[4*p+2]=byte(height[p]);
  pixels[4*p+3]=byte(.5+bubbles[p]);
}
const page=await sharp(pixels,{raw:{width:n,height:n,channels:4}}).webp({lossless:true}).toBuffer();
assert.deepEqual(await sharp(page).raw().toBuffer(),pixels,"linear relief channel drift");
if(process.argv.includes("--check"))assert(readFileSync(file).equals(page),"Regenerate "+file);
else writeFileSync(file,page);
console.log("Serving detail",n,page.length);

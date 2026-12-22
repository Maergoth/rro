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
// Each new sheet holds six complete boards with 12 texels of bleed.
// Keep the original species and stain. Bend the grain around an occasional
// eye and grow fine springwood, medullary rays and pores at the final pitch.
async function mill(id,photo) {
  const oak=id==="oak-plank", n=1024;
  const source=oak?[[80,58,279,56],[5,123,250,56],[131,188,228,57],[5,254,283,58]]:
    [[96,75,263,72],[5,156,284,72],[5,237,226,72]];
  const height=new Float32Array(n*n), color=Buffer.alloc(3*n*n);
  let state=oak?8129:429;
  const rand=()=>((state=Math.imul(1664525,state)+1013904223>>>0)/4294967296-.5);
  const channels=[0,1,2];
  for(let strip=0;strip<6;strip++){
    const [x0,y0,w,h]=source[strip%source.length];
    const rays=Float32Array.from({length:360},rand);
    const phase=rand()*Math.PI, knotX=270+96*strip, knotY=strip===1?64:strip===4?95:-260;
    for(let x=0;x<n;x++){
      const u=clamp((x-12)/999),px=x0+u*(w-1),a=px|0;
      for(let y=0;y<(strip===5?184:168);y++){
        const row=y+strip*168, k=row*n+x,py=y0+clamp((y-12)/143)*(h-1),b=py|0;
        const dx=(x-knotX)*.28,dy=y-knotY,rad=Math.hypot(dx,dy);
        const turn=dy*.84*Math.exp(-rad*rad/770);
        const key=y+88+3.4*Math.sin(u*7.7+phase+y*.016)+1.2*Math.sin(u*24+phase+y*.082)-turn;
        const vein=mix(rays[key|0],rays[(key|0)+1],smooth(key%1));
        const streak=Math.sin(key*.637+Math.sin(key*.082+phase)*2.4+x*.003);
        const late=Math.max(0,streak)**6;
        const pore=rand()>.479 && vein<.14?1:0;
        const eye=Math.max(0,1-rad*.062),swirl=Math.sin(1.88*rad)*Math.max(0,1-rad*.032);
        const fleck=(oak?5:3)*Math.max(0,Math.sin(x*.26+y*.83+phase)*vein);
        const tone=vein*11+rand()*5+1.7-late*6.4-pore*13-eye*37+swirl*8+fleck;
        for(const c of channels){
          const p=3*(364*b+a)+c;
          const s=mix(mix(photo[p],photo[p+3],px-a),mix(photo[p+1092],photo[p+1095],px-a),py-b);
          color[3*k+c]=Math.round(clamp((s+tone*(oak?1:.78))/255)*255);
          if(c===1)height[k]=clamp(.76+tone*.0042+(s-(oak?120:65))*.00092-pore*.045);
        }
      }
    }
  }
  const rgb=await sharp(color,{raw:{width:n,height:n,channels:3}}).webp({lossless:true}).toBuffer();
  fs.writeFileSync(base+"relief-"+id+"-color.bin",rgb);
  await pack(id,height,n,.89);
}
// The unlit slate reference is one slab. The material cuts nine samples
// from it and applies the joints in metres so grout cannot repeat mid-tile.
async function slate(id){
  const {data,info}=await sharp("artwork/3d/sources/honed-slate.png").removeAlpha().raw().toBuffer({resolveWithObject:true});
  const n=info.width;
  assert.deepEqual([n,info.height,info.channels],[1254,1254,3]);
  const tone=Float32Array.from({length:n*n},(_,i)=>(data[i*3]+data[i*3+1]*2+data[i*3+2])/1020);
  const low=blur(tone,n,5);
  const height=tone.map((t,i)=>clamp(.62+.52*(low[i]-.38)+.98*(t-low[i])));
  await pack(id,height,n,1.23);
  const rgb=await sharp(data,{raw:{width:n,height:n,channels:3}}).webp({lossless:true}).toBuffer();
  fs.writeFileSync(base+"relief-"+id+"-color.bin",rgb);
}
const onlyBoards=process.argv.includes("--boards");
const closeUps=process.argv.includes("--close-ups");
for(const {file,id} of models.filter(m=>/^B0(0[1-9]|1[0-2])$/.test(m.key))){
  if(closeUps)break;
  if(process.argv.includes("--slate") && id!=="slate-tile")continue;
  if(onlyBoards && !id.endsWith("-plank"))continue;
  if(id==="slate-tile"){
    await slate(id);
    continue;
  }
  const glb=fs.readFileSync(base+file);
  const headerEnd=20+glb.readUInt32LE(12);
  const json=JSON.parse(glb.subarray(20,headerEnd));
  const view=json.bufferViews[json.images[0].bufferView];
  const start=headerEnd+8+view.byteOffset;
  const {data,info}=await sharp(glb.subarray(start,start+view.byteLength)).removeAlpha().raw().toBuffer({resolveWithObject:true});
  const n=info.width;
  assert.deepEqual([n,info.height,info.channels],[364,364,3]);
  if(id.endsWith("-plank")){
    await mill(id,data);
    continue;
  }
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
// A single rest-space lookup on a dressed character. Pack dyed threads,
// flowing hair strands and shallow skin pores separately so cloth, hair and
// skin never inherit each other's direction or highlights.
async function tailoring(){
  const n=512;
  const output=Buffer.alloc(n*n*3);
  const gear=Buffer.alloc(n*n*3);
  const strands=noise(164,16),pores=noise(356),warp=noise(118,8);
  for(let k=0;k<n*n;k++){
    const u=k%n/n,v=Math.floor(k/n)/n;
    const crossing=Math.sin(tau*(u*98+v*98))*.24+Math.sin(tau*(v*98-u*98))*.13;
    const curl=u+.006*Math.sin(tau*2*v)+.003*flake(u,v);
    output[k*3]=Math.round(255*clamp(.5+crossing+.17*fibre(u,v)+.19*grain(u,v)));
    output[k*3+1]=Math.round(255*clamp(.5+.55*strands(curl,v)+.42*warp(curl,v)+.09*Math.sin(tau*162*curl)));
    output[k*3+2]=Math.round(255*clamp(.5+.54*pores(u,v)+.24*grain(u,v)+.12*flake(u,v)));
    // The wrist, shoe and tool swatch is 25 cm wide in the bind pose.
    // Linear brushing, moulded grip stipple and kiln-fired enamel.
    gear[k*3]=Math.round(255*clamp(.5+.62*fibre(u,v)+.28*streak(u,v)+.16*grain(u,v)));
    gear[k*3+1]=Math.round(255*clamp(.5+.35*grain(u,v)+.27*pores(u,v)+.22*flake(u,v)));
    gear[k*3+2]=Math.round(255*clamp(.5+.19*broad(u,v)+.21*flake(u,v)+.09*grain(u,v)));
  }
  for(const [name,pixels] of [["tailoring",output],["accessory",gear]]){
    const bytes=await sharp(pixels,{raw:{width:n,height:n,channels:3}}).webp({lossless:true}).toBuffer();
    fs.writeFileSync(base+"relief-"+name+".bin",bytes);
  }
}
if(!onlyBoards&&!process.argv.includes("--slate"))await tailoring();
const finishes={
  coat(u,v){
    // A broad enamel dimple and sparse metallic flecks. Never move the
    // panel normal or break the continuous highlight along a window.
    const g=grain(u,v);
    return .55+.22*flake(u,v)+.25*pores(u,v)+.28*g+.14*smooth((g-.26)*5);
  },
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
for(const [name,fn] of Object.entries(onlyBoards||process.argv.includes("--slate")?{}:finishes)){
  if(closeUps&&name!=="coat")continue;
  const n=384;
  const h=Float32Array.from({length:n*n},(_,k)=>clamp(fn((k%n)/n,Math.floor(k/n)/n)));
  await pack(name,h,n,.78);
}

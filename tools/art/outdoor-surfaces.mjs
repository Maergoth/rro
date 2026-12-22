// Run with node tools/art/outdoor-surfaces.mjs. Each page covers two metres
// (1.5 for the aggregate). All strokes wrap, including the tips of grass
// blades. Linear RGBA8 stores two slopes, a pigment value and roughness.
// Bake the mip chains here so opening a door never decodes or filters art.
import {writeFileSync} from "node:fs";
import {strict as assert} from "node:assert";

const N=1024, mask=N-1, count=N*N;
const at=(x,y)=>(x&mask)+((y&mask)*N);
const lerp=(a,b,t)=>a+t*(b-a);
const clamp=x=>Math.max(0,Math.min(1,x));
let seed;
const random=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
const signed=()=>random()*2-1;

function field(nx,ny=nx){
  const values=Float32Array.from({length:nx*ny},signed);
  const result=new Float32Array(count);
  for(let y=0;y<N;y++){
    const i=y*ny/N|0,v=y*ny/N-i,lo=i*nx,hi=(i+1)%ny*nx;
    for(let x=0;x<N;x++){
      const j=x*nx/N|0,u=x*nx/N-j,k=(j+1)%nx;
      const a=lerp(values[lo+j],values[lo+k],u*u*(3-2*u));
      const b=lerp(values[hi+j],values[hi+k],u*u*(3-2*u));
      result[y*N+x]=lerp(a,b,v*v*(3-2*v));
    }
  }
  return result;
}

// Oriented brush dab. The second pass on a blade leaves a warm bevel along
// one edge. Aggregate gets a chipped shoulder and a shallow contact shadow.
function stroke(cx,cy,w,h,angle,ink,relief,blade=false){
  const a=Math.cos(angle), b=Math.sin(angle);
  const ex=Math.ceil(Math.abs(a)*w+Math.abs(b)*h),ey=Math.ceil(Math.abs(b)*w+Math.abs(a)*h);
  const skew=signed()*.23;
  for(let y=-ey;y<=ey;y++)for(let x=-ex;x<=ex;x++){
    const u=(x*a+y*b)/w,v=(y*a-x*b)/h;
    if(Math.abs(v)>1||Math.abs(u)>1.12)continue;
    const q=blade?Math.abs(u+skew*(1-v*v))+.54*v+.45:
      Math.max(Math.abs(u+v*skew),Math.abs(v),.67*Math.abs(u)+.7*Math.abs(v));
    if(q>1.08)continue;
    const i=at(cx+x,cy+y), alpha=clamp((1.08-q)*4)*clamp((1-Math.abs(v))*6);
    const light=blade?ink+v*.125-u*.075:ink+.065*(1-q)-.035*v;
    tone[i]=lerp(tone[i],light,alpha);
    height[i]=lerp(height[i],relief*(blade?.71+.2*v:1-.22*q),alpha);
    rough[i]=lerp(rough[i],(blade?.8:.69)+u*.07,alpha);
  }
}

const tone=new Float32Array(count),height=new Float32Array(count),rough=new Float32Array(count);
for(const [index,name] of ["lawn","paving","asphalt","gravel"].entries()){
  seed=20261221+index;
  const grass=index===0,paving=index===1,road=index===2;
  const clouds=field(6), chips=field(32), speckle=field(205), rake=field(11,451);
  for(let i=0;i<count;i++){
    const grain=signed(),fine=grain*.056+speckle[i]*.079;
    tone[i]=(grass?.32:paving?.501:road?.48:.379)+clouds[i]*.061+chips[i]*.046+fine;
    height[i]=.3+fine*.51+speckle[i]*.033+chips[i]*.09;
    rough[i]=.81+speckle[i]*.06+grain*.045;
    if(paving){
      tone[i]+=.036*rake[i];
      height[i]+=.024*rake[i];
    }
  }
  if(grass){
    // Groups lean in the direction of the sward, with occasional pale straw.
    for(let i=0;i<10800;i++){
      const x=random()*N|0,y=random()*N|0;
      const wind=clouds[at(x,y)]*2+signed()*1.56;
      const shade=chips[at(x,y)]*.08+clouds[at(x,y)]*.063+signed()*.074;
      for(let j=0;j<7;j++){
        const a=wind+signed()*1.3,h=3+random()*8;
        stroke(x-Math.round(Math.sin(a)*h),y+Math.round(Math.cos(a)*h),1+random()*2.25,h,a,
          .438+shade+j*.015+signed()*.09,.44+j*.053,true);
      }
    }
  }else{
    const total=paving?16800:road?98000:24300;
    for(let i=0;i<total;i++){
      const r=.75+random()**2*(paving?1.9:road?2.1:7.8);
      const x=random()*N|0,y=random()*N|0,a=random()*Math.PI,s=r*(.48+random()*.5);
      if(index===3)stroke(x,y+1,r+.7,s+.6,a,.26,.21);
      const pit=random()<(paving?.68:.15);
      stroke(x,y,r,s,a,(pit?.335:.57)+signed()*(paving?.09:.173),pit?.15:.52+random()*.2);
    }
  }
  const buffer=Buffer.alloc((count*4-1)/3*4);
  const strength=[.83,1.07,1.18,.92][index];
  for(let k=0;k<count;k++){
    const x=k&mask,y=k>>10;
    const dx=strength*(height[at(x-1,y)]-height[at(x+1,y)]);
    const dy=strength*(height[at(x,y-1)]-height[at(x,y+1)]);
    const scale=127/Math.hypot(1,dx,dy);
    buffer[k*4]=Math.round(127.5+dx*scale);
    buffer[k*4+1]=Math.round(127.5+dy*scale);
    buffer[k*4+2]=Math.round(255*clamp(tone[k]+signed()*.019));
    buffer[k*4+3]=Math.round(255*clamp(rough[k]));
  }
  let from=0,to=count*4;
  for(let n=N;n>1;n>>=1){
    const start=to;
    for(let y=0;y<n;y+=2)for(let x=0;x<n;x+=2)for(let c=0;c<4;c++){
      const k=from+(x+y*n)*4+c;
      buffer[to++]=Math.round((buffer[k]+buffer[k+4]+buffer[k+4*n]+buffer[k+4*n+4])*.25);
    }
    from=start;
  }
  assert.equal(to,buffer.length);
  console.log(name,buffer.length,"bytes, last mip",buffer.subarray(-4));
  writeFileSync("artwork/3d/models/outdoor-"+name+".bin",buffer);
}

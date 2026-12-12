// Offline orthographic studio. All model coordinates are in construction cells.
// Per-solid ray intersections, a common light rig, and one subpixel depth buffer
// keep the camera fixed while the models turn. No screen-space bitmap rotation.
import sharp from "sharp";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import {createHash} from "node:crypto";

const {sin,cos,sqrt,abs,min,max,PI}=Math;
const tex=await sharp("artwork/materials/surfaces.png").removeAlpha().resize(768,768).raw().toBuffer();
const finishes={
  oak:["#c3884e",0], walnut:["#72402a",1], pine:["#dfab78",2], marble:["#fae9d2",3],
  steel:["#bbc1c5",4,.58],plywood:["#b98a51",5], jade:["#0e634e",6], leather:["#975033",7],
  tape:["#c8c5b8",8,.12], gold:["#f2b74c",-1,.94],brass:["#cc8b3c",-1,.8],
  copper:["#c3704a",-1,.75],iron:["#3a4149",4,.28],chrome:["#d5e4ed",-1,.95],
  glass:["#195062",-1,.85],teal:["#15757a",8],red:["#b54031",7],green:["#275949",7],
  cream:["#f8e3b8",8],black:["#242731"],white:["#fbf7ee"],glow:["#fff0a4",-1,0,1],led:["#67ffed",-1,0,1]
};
const palettes={
  essential:["#667f8b","plywood","iron","#e0a031","#503632","#ba6253","#9b9a89"],
  craftsman:["walnut","walnut","brass","green","#331f22","green","brass"],
  endurance:["iron","steel","iron","#f77722","#212329","#a74324","steel"],
  hospitality:["cream","marble","copper","red","#53242b","red","chrome"],
  precision:["jade","marble","gold","#2ddac1","#122d34","teal","gold"],
  reclaimed:["pine","oak","copper","#6b906c","#523e32","#829068","iron"],
  commercial:["iron","steel","steel","#e17332","#2a333c","#b64438","steel"],
  premium:["walnut","steel","brass","teal","#1b3034","green","steel"],
  core:["walnut","oak","iron","teal","#282934","red","steel"],
};
palettes.iconic=palettes.precision;
palettes.seasonal=palettes.hospitality;
// Alternate interiors use a cool lacquer, dark stone and silver scheme.
const alternate={walnut:"oak",pine:"walnut",oak:"pine",gold:"chrome",chrome:"brass",brass:"copper",copper:"steel",red:"#543259",green:"#304b84",marble:"jade",jade:"marble",teal:"#873d62",cream:"#abe1e5",plywood:"pine",iron:"#35476b",steel:"iron",leather:"teal"};
function material(name,second){
  if(second)name=alternate[name]??name;
  let [color,surface=-1,shine=.06,emit=0]=finishes[name]??[name];
  assert.match(color,/^#[0-9a-f]{6}$/i);
  let [r,g,b]=[1,3,5].map(i=>Number.parseInt(color.slice(i,i+2),16));
  // Only remap the named furniture finishes. Produce, food and indicator
  // lights keep the color authored for the prop.
  return {r,g,b,surface,shine,emit};
}
export function scene(config={}){
  const {style="core",second=false}=config, parts=[];
  // Optional 3D authoring channels. The sprite renderer ignores these.
  let component = "";
  function mark(key){ component = key; }
  function anchor(label, x = 0, y = 0) {
    return config.recordSeat?.(label, X+x*cos(a)-y*sin(a), Y+x*sin(a)+y*cos(a), a);
  }
  let a=0,X=0,Y=0,Z=0;
  function group(x,y,z,rz,fn){
    const prev=[a,X,Y,Z];
    X+=x*cos(a)-y*sin(a);Y+=x*sin(a)+y*cos(a);Z+=z;a+=rz;
    fn();[a,X,Y,Z]=prev;
  }
  function add(type,x,y,z,hx,hy,hz,col,bevel,rz,rx,ry){
    rz+=a;
    const u=cos(rz),v=sin(rz),c=cos(rx),d=sin(rx),e=cos(ry),f=sin(ry);
    const axes=[[u*e-v*d*f,v*e+u*d*f,-c*f],[-v*c,u*c,d],[u*f+v*d*e,v*f-u*d*e,c*e]];
    assert.ok([x,y,z,hx,hy,hz,rz,rx,ry,bevel].every(Number.isFinite) && hx>0&&hy>=0&&hz>0,"Invalid solid: "+[x,y,z,hx,hy,hz,col]);
    const m=material(col,second);
    parts.push({type,x:X+x*cos(a)-y*sin(a),y:Y+x*sin(a)+y*cos(a),z:Z+z,hx,hy,hz,axes,m,
      ...(config.mesh ? {component,finish:col} : {}),
      bevel:min(hx*.98,hy*.98,hz*.98,bevel*(second?2.1:1))});
  }
  const box=(x,y,z,w,d,h,col,b=.025,rz=0,rx=0,ry=0)=>add(0,x,y,z,w/2,d/2,h/2,col,b,rz,rx,ry);
  const ball=(x,y,z,w,d,h,col,rz=0,rx=0,ry=0)=>add(1,x,y,z,w,d,h,col,0,rz,rx,ry);
  const cyl=(x,y,z,r,h,col,r2=r,rz=0,rx=0,ry=0)=>add(2,x,y,z,r,r2,h/2,col,.014,rz,rx,ry);
  function rod(x,y,z,U,V,W,r,col,r2=r){
    const dx=U-x,dy=V-y,dz=W-z;
    cyl((x+U)/2,(y+V)/2,(z+W)/2,r,Math.hypot(dx,dy,dz),col,r2,Math.atan2(dy,dx),0,Math.atan2(Math.hypot(dx,dy),dz));
  }
  const [body,top,trim,accent,dark,cloth,metal]=palettes[style]??palettes.core;
  return {...config,p:{body,top,trim,accent,dark,cloth,metal},box,ball,cyl,rod,group,parts,mark,anchor};
}

// Project each local basis into camera space. U points right, V down and D
// towards the lens. The portrait view has a level camera looking along +Y.
const px=32*Math.SQRT2*2, SS=2;
function project(parts,angle,portrait,scale){
  const a=angle*PI/180+(portrait?0:PI/4),cs=cos(a),sn=sin(a);
  const sv=portrait?0:.5,cv=sqrt(1-sv*sv);
  function view([x,y,z]){
    const forward=sn*x-cs*y;
    return [cs*x+sn*y,sv*forward-cv*z,cv*forward+sv*z];
  }
  return parts.map(part=>{
    const {x,y,z,hx,hy,hz,type}=part;
    const [u,v,depth]=view([x,y,z]),axes=part.axes.map(view);
    const span=i=>type===2 ? max(hx,hy)*Math.hypot(axes[0][i],axes[1][i])+abs(axes[2][i])*hz:
      abs(axes[0][i])*hx+abs(axes[1][i])*hy+abs(axes[2][i])*hz;
    return {...part,axes,u,v,depth,x0:Math.floor((u-span(0))*scale)-1,x1:Math.ceil((u+span(0))*scale)+1,
      y0:Math.floor((v-span(1))*scale)-1,y1:Math.ceil((v+span(1))*scale)+1};
  });
}
function raster(q,frame,layer){
  const {u,v,depth,hx:A,hy:B,hz:C,axes:[[xu,xv,xd],[yu,yv,yd],[zu,zv,zd]],type,bevel:R,m}=q;
  const {w,s,L,T,Z,N,X,Y,layerMap,color}=frame;
  const ix=1/(xd||1e-12),iy=1/(yd||1e-12),iz=1/(zd||1e-12);
  const slope=(B-A)/(2*C),rad=.5*(A+B);
  const qa=type===1?(xd/A)**2+(yd/B)**2+(zd/C)**2:xd*xd+yd*yd-(slope*zd)**2;
  for(let j=q.y0;j<=q.y1;j++){
    const b=(j+.5)/s-v;
    for(let i=q.x0;i<=q.x1;i++){
      const k=(j-T)*w+i-L,a=(i+.5)/s-u;
      let x=a*xu+b*xv,y=a*yu+b*yv,z=a*zu+b*zv,t;
      let nx=0,ny=0,nz=0;
      if(type===0){
        const x0=-x*ix,dx=A*abs(ix),y0=-y*iy,dy=B*abs(iy),z0=-z*iz,dz=C*abs(iz);
        t=min(x0+dx,y0+dy,z0+dz);
        if(t<max(x0-dx,y0-dy,z0-dz)||depth+t<Z[k]-.00001)continue;
        x+=xd*t;y+=yd*t;z+=zd*t;
        // Intersect the small rounded edge by stepping the rounded box field.
        if(R>0){
          for(let step=0;step<4;step++){
            nx=max(0,abs(x)-A+R);ny=max(0,abs(y)-B+R);nz=max(0,abs(z)-C+R);
            const h=sqrt(nx*nx+ny*ny+nz*nz)-R;
            if(h<.0002)break;
            t-=h;x-=h*xd;y-=h*yd;z-=h*zd;
          }
          if(nx*nx+ny*ny+nz*nz>(R+.001)**2)continue;
          if(x<0)nx=-nx;if(y<0)ny=-ny;if(z<0)nz=-nz;
        }else if(t===x0+dx)nx=Math.sign(x);else if(t===y0+dy)ny=Math.sign(y);else nz=Math.sign(z);
      }else if(type===1){
        const qb=x*xd/(A*A)+y*yd/(B*B)+z*zd/(C*C),qc=(x/A)**2+(y/B)**2+(z/C)**2-1;
        const disc=qb*qb-qa*qc;
        if(disc<0)continue;
        t=(sqrt(disc)-qb)/qa;
        x+=xd*t;y+=yd*t;z+=zd*t;
        nx=x/(A*A);ny=y/(B*B);nz=z/(C*C);
      }else{
        const rr=rad+z*slope,qb=x*xd+y*yd-rr*zd*slope,qc=x*x+y*y-rr*rr,disc=qb*qb-qa*qc;
        const cap=((zd>0?C:-C)-z)*iz;
        t=-Infinity;
        if(abs(zd)>1e-8 && (x+xd*cap)**2+(y+yd*cap)**2<=(zd>0?B:A)**2){
          t=cap;nz=zd>0?1:-1;
        }else if(disc>=0){
          const h=sqrt(disc);
          for(const root of [(h-qb)/qa,(-h-qb)/qa]){
            if(root>t && abs(z+zd*root)<=C)t=root;
          }
        }
        if(!Number.isFinite(t))continue;
        x+=xd*t;y+=yd*t;z+=zd*t;
        const len=sqrt(x*x+y*y)||1;
        if(!nz){nx=x/len;ny=y/len;nz=-slope}
        else if(R>0){
          const edge=max(0,1-(rad+z*slope-len)/R);
          nx=x/len*edge;ny=y/len*edge;
        }
      }
      const front=depth+t;
      if(front<Z[k]-.00001)continue;
      const inv=1/(sqrt(nx*nx+ny*ny+nz*nz)||1);
      const l=(nx*xu+ny*yu+nz*zu)*inv,h=(nx*xv+ny*yv+nz*zv)*inv,f=(nx*xd+ny*yd+nz*zd)*inv;
      if(f<-.01)continue;
      Z[k]=front; X[k]=l;Y[k]=h;N[k]=f;layerMap[k]=layer;
      const lit=max(0,-.54*l-.73*h+.423*f);
      const rim=max(0,.72*l-.66*h-.19*f);
      const highlight=max(0,-.34*l-.46*h+.82*f);
      const stripe=sin(8*(a+u)+3*(v+b)+2*h);
      const shine=m.shine*(10+max(0,stripe)*24+(1-f)**3*66+72*rim**6+110*highlight**24);
      const light=m.emit?1.1:.62+.51*lit+.18*rim-.036*b-.05*h;
      let tr=m.r,tg=m.g,tb=m.b;
      if(m.surface>=0){
        const U=abs(nx)>abs(ny)?y:x,V=abs(nz)>max(abs(nx),abs(ny))?y:z;
        const uv=(val)=>3+Math.floor(249*abs(((10+val*.87)%2)-1));
        const ti=3*((Math.floor(m.surface/3)*256+uv(V))*768+(m.surface%3)*256+uv(U));
        if(m.surface<=3||m.surface===5||m.surface===6){
          tr=tr*.25+tex[ti]*.75;tg=tg*.25+tex[ti+1]*.75;tb=tb*.25+tex[ti+2]*.75;
        }else{
          const fac=1+(tex[ti+1]-(m.surface===7?72:177))*.0028;
          tr*=fac;tg*=fac;tb*=fac;
        }
      }
      color[k*3]=tr*light+shine;color[k*3+1]=tg*light+shine*.97;color[k*3+2]=tb*(light+.035*l)+shine*.92;
    }
  }
}
// Screen-space contact shading. Use the normal to reject coplanar neighbours.
function finish(frame,target){
  const {w,h,Z,N,X,Y,layerMap,color,s}=frame;
  const out=Buffer.alloc(w*h*4),samples=[];
  for(let i=0;i<28;i++){
    const r=1.7+(i/28)**2*s*.42;
    const x=Math.round(cos(i*2.4)*r),y=Math.round(sin(i*2.4)*r);
    samples.push([x,y,x+y*w,x*x+y*y]);
  }
  let left=w,top=h,right=-1,bottom=-1;
  for(let k=0;k<Z.length;k++){
    if(!layerMap[k] || (target && layerMap[k]!==target))continue;
    const u=k%w,v=(k-u)/w;
    let ao=0;
    for(let j=0;j<samples.length;j++){
      const sample=samples[j],near=k+sample[2],dz=(Z[near]-Z[k])*s;
      if(!layerMap[near]||abs(dz)>s*.68||u+sample[0]<0||u+sample[0]>=w)continue;
      const dot=sample[0]*X[k]+sample[1]*Y[k]+dz*N[k];
      if(dot>.05)ao+=max(0,dot/sqrt(sample[3]+dz*dz)-.045)*(1-abs(dz)/(s*.68));
    }
    const light=max(.43,1-ao*.058);
    for(let j=0;j<3;j++)out[k*4+j]=min(255,max(0,Math.round(color[k*3+j]*light)));
    out[k*4+3]=255;
    left=min(left,u);top=min(top,v);right=max(right,u);bottom=max(bottom,v);
  }
  return {out,left,top,right,bottom};
}
export async function render(parts,angle,file,{portrait=false,base=[],density=px}={}){
  const s=density*SS,all=project(base.concat(parts),angle,portrait,s);
  const L=min(...all.map(q=>q.x0))-12,T=min(...all.map(q=>q.y0))-12;
  const w=max(...all.map(q=>q.x1))-L+13,h=max(...all.map(q=>q.y1))-T+13;
  const size=w*h;
  const frame={s,w,h,L,T,Z:new Float32Array(size).fill(-999),N:new Float32Array(size),X:new Float32Array(size),Y:new Float32Array(size),
    color:new Float32Array(size*3),layerMap:new Uint8Array(size)};
  all.forEach((q,i)=>raster(q,frame,i<base.length?1:2));
  const {out,left,top,right,bottom}=finish(frame,2);
  if(right===-1)return {rotation:angle,occluded:true};
  const x=Math.floor((L+left)/SS)-4,y=Math.floor((T+top)/SS)-4;
  const width=Math.ceil((L+right+1)/SS)-x+4,height=Math.ceil((T+bottom+1)/SS)-y+4;
  const image=await sharp(out,{raw:{width:w,height:h,channels:4}})
    .extract({left:x*SS-L,top:y*SS-T,width:width*SS,height:height*SS})
    .resize(width,height,{kernel:"linear"}).png().toBuffer();
  fs.mkdirSync(path.dirname(file),{recursive:true});
  fs.writeFileSync(file,image);
  return {rotation:angle,path:file,anchorPx:{x:-x,y:-y},width,height,sha256:createHash("sha256").update(image).digest("hex")};
}

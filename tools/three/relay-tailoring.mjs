// Build the interchangeable sewn and combed details once, in the common
// wardrobe bind space. The asset contains no actor choices or baked light.
import fs from "node:fs";
class V {
  constructor(x,y,z){Object.assign(this,{x,y,z});}
  clone(){return new V(this.x,this.y,this.z);}
  toArray(){return [this.x,this.y,this.z];}
  multiplyScalar(s){this.x*=s;this.y*=s;this.z*=s;return this;}
  addScaledVector(v,s){this.x+=v.x*s;this.y+=v.y*s;this.z+=v.z*s;return this;}
  sub(v){return this.addScaledVector(v,-1);}
  normalize(){return this.multiplyScalar(1/Math.hypot(this.x,this.y,this.z));}
  cross(v){
    const {x,y,z}=this;
    this.x=y*v.z-z*v.y;this.y=z*v.x-x*v.z;this.z=x*v.y-y*v.x;
    return this;
  }
  applyAxisAngle(axis,a){
    // The rotating section is always perpendicular to its axis.
    const across=axis.clone().cross(this);
    return this.multiplyScalar(Math.cos(a)).addScaledVector(across,Math.sin(a));
  }
}

const parts=[];
let part;
function begin(){
  part={points:[],normals:[],uv:[],dye:[],indices:[]};
  parts.push(part);
}
function vertex(p,n,u,v,r,g=0,b=0){
  part.points.push(...p.toArray());
  part.normals.push(...n.normalize().toArray());
  part.uv.push(u,v);
  part.dye.push(r,g,b,1);
}
function stitch(k,l,width){
  const i=part.points.length/3-width*2;
  part.indices.push(i+k,i+k+width,i+l,i+l,i+k+width,i+l+width);
}
function curve(a,b,c,d,t){
  const f=1-t;
  return a.clone().multiplyScalar(f**3).addScaledVector(b,3*t*f*f)
    .addScaledVector(c,3*t*t*f).addScaledVector(d,t**3);
}
// A broad mass rolls into a finer tip. Flutes run the full length of a
// lock and its painted value drops toward the scalp and the undercut.
function tuft(root,base,apex,tip,width,depth,shine,twist=0){
  const cp=[root,base,apex,tip].map(p=>new V(...p));
  const count=11, steps=12;
  let axis=new V(1,0,0);
  const at=t=>curve(...cp,t);
  for(let j=0;j<=steps;j++){
    const t=j/steps, mid=at(t);
    const tangent=at(t+.006).sub(at(t-.006)).normalize();
    if(j===0 && Math.abs(tangent.x)>.86)axis=new V(0,0,1);
    const cross=tangent.clone().cross(axis).normalize();
    axis=cross.clone().cross(tangent).normalize().applyAxisAngle(tangent,twist/steps);
    const normal=tangent.clone().cross(axis);
    const envelope=.013+(1-t)**.78*(.42+1.10*Math.sin(t*2.51));
    // Open the back seam so U follows the flutes at every section and V
    // follows the bend. A planar projection reverses halfway around a lock.
    for(let i=0;i<=count;i++){
      const a=i*Math.PI*2/count, c=Math.cos(a), s=Math.sin(a);
      const r=envelope*(.97+.055*Math.cos(a*3.+.4));
      const p=mid.clone().addScaledVector(axis,c*r*width).addScaledVector(normal,s*r*depth);
      const n=axis.clone().multiplyScalar(c*depth).addScaledVector(normal,s*width).normalize()
        .addScaledVector(tangent,.36*t*t-.09);
      vertex(p.multiplyScalar(.00116),n,i/count*.18,t*.137,shine,.26+.74*Math.sqrt(t),.5+.5*Math.sin(a*3.));
    }
    if(j)for(let k=0;k<count;k++)stitch(k,k+1,count+1);
  }
}
begin();
// Front part, broken fringe, elevated forelock and swept crown. All
// heads use the same socket. Values are in portrait millimetres, +Z front.
tuft([-10,82,22],[20,100,97],[-53,136,117],[-80,76,64],32,24,.29,-.55);
tuft([-38,68,45],[-34,137,77],[-87,110,42],[-102,66,21],29,25,.09,1.);
tuft([-5,84,43],[24,105,103],[45,58,124],[12,33,98],29,16,.23,-.84);
tuft([-14,82,48],[5,89,97],[-28,39,114],[-51,29,79],23,13,.41,.5);
tuft([10,82,39],[63,87,71],[69,26,91],[40,24,89],22,12,.14,.93);
tuft([6,68,29],[51,137,98],[97,102,53],[101,126,8],30,25,.46,-1.1);
tuft([-41,81,31],[-23,98,86],[-88,63,85],[-70,24,50],27,16,.19,-.64);
tuft([-34,55,29],[-77,88,73],[-106,42,21],[-88,5,12],24,15,.11,-.67);
tuft([48,38,49],[77,86,67],[92,37,36],[78,-3,18],18,15,.21,1.2);
tuft([7,104,25],[-30,146,75],[-44,134,4],[-73,161,-32],36,26,.09,.88);
tuft([-8,85,40],[5,151,87],[52,164,52],[68,146,-18],29,22,.29,1.3);
tuft([4,93,34],[16,150,81],[-44,151,29],[-25,186,20],25,18,.36,.62);
tuft([-1,85,21],[61,131,87],[96,92,94],[99,49,47],24,17,.14,-.62);
tuft([-38,82,53],[-13,93,114],[-35,76,125],[-78,45,67],14,9,.5,-.6);
// A few thin curls escape from the heavier masses. Each follows the
// tangent of the underlying lock before peeling into the light.
tuft([-40,73,43],[-29,129,61],[-109,94,30],[-118,119,12],16,12,.68,.6);
tuft([-3,87,36],[-64,173,103],[-65,101,64],[-106,122,49],15,16,.51,-.78);
tuft([-30,81,42],[-6,82,88],[-57,65,115],[-34,23,94],14,11,.5,.22);
tuft([16,96,18],[47,130,69],[113,129,46],[104,163,32],15,16,.57,.79);
tuft([-15,93,11],[6,190,42],[94,132,40],[72,170,50],13,9,.57,.14);
tuft([6,86,41],[39,94,101],[84,52,70],[99,94,48],14,11,.47,.5);
tuft([-16,93,28],[10,122,109],[-9,75,122],[15,52,109],9,7,.64,.3);
for(const side of [-1,1]){
  for(let j=0;j<5;j++){
    const x=(74-j*12)*side,y=26+j*17,z=15-j*14;
    tuft([x*.68,y,z],[x*1.42,y+54,z-16],[x*1.35,y+38,z-95],[x*1.1+side*9,y+20-j*5,z-115+j*8],
      22,21,.13+.055*j,side*.81);
  }
  tuft([57*side,29,6],[92*side,58,-29],[93*side,4,-15],[86*side,0,-49],19,18,.15,side);
  tuft([54*side,63,-24],[98*side,77,13],[98*side,41,-35],[112*side,47,-61],18,19,.18,side);
}

// One surface per attachment, using an RGB vertex swatch for contrasting
// piping, brushed brass and folded fabric. Absolute positions in metres.
function cloth(p,n,c,f=1){
  const swatch=c.match(/../g).map(k=>Math.pow(parseInt(k,16)/255,2.2)*f);
  vertex(p,n,p.x+.49*p.z,1-p.y-.16*p.z,...swatch);
}
function panel(rows,c,flip=false){
  const w=rows[0].length;
  for(let j=0;j<rows.length;j++){
    const row=rows[j];
    for(let i=0;i<w;i++){
      const a=row[Math.min(w-1,i+1)].clone().sub(row[Math.max(0,i-1)]);
      const b=rows[Math.min(rows.length-1,j+1)][i].clone().sub(rows[Math.max(0,j-1)][i]);
      cloth(row[i],a.cross(b).multiplyScalar(flip?-1:1),c);
    }
    // Godot uses clockwise faces. Double-sided materials flip the surface
    // normal on backfaces, so even a visible panel must wind outward.
    if(j)for(let k=0;k<w-1;k++)stitch(flip?k+1:k,flip?k:k+1,w);
  }
}
function stud(x,y,z,rx,ry,rz,c){
  for(let j=0;j<=7;j++){
    const a=(j/7-.5)*Math.PI*.999;
    for(let i=0;i<12;i++){
      const b=i*Math.PI/6,n=new V(Math.cos(a)*Math.sin(b),Math.sin(a),Math.cos(b)*Math.cos(a));
      cloth(new V(x+n.x*rx,y+n.y*ry,z+n.z*rz),n,c);
    }
    if(j)for(let k=0;k<12;k++)stitch(k,(k+1)%12,12);
  }
}
begin();
// A stand collar, ribbon folds throwing their own shadows and an enamel
// name pin with a tiny sunburst. The collar follows the spine, not the jaw.
const collar=[];
for(const [y,x,z] of [[1.439,.079,.07],[1.454,.072,.068],[1.478,.061,.054],[1.479,.052,.05],[1.473,.037,.034]]){
  const row=[];
  for(let i=0;i<=28;i++){
    const a=i*Math.PI/14;
    row.push(new V(x*Math.sin(a),y-.02*Math.pow(Math.max(0,Math.cos(a)),5),z*Math.cos(a)));
  }
  collar.push(row);
}
panel(collar,"fff3dd");
for(const s of [-1,1]){
  const rows=[];
  for(let j=0;j<=8;j++){
    const t=j/8,row=[];
    for(let i=0;i<=9;i++){
      const u=i/9;
      row.push(new V(s*(.004+.049*u),1.406+(t-.5)*(.017+.029*u)+.004*u,
        .117-.013*u+.008*Math.sin(t*Math.PI)+.005*Math.sin(t*3*Math.PI)*u));
    }
    rows.push(row);
  }
  panel(rows,"4a2034",s<0);
}
stud(0,1.406,.122,.014,.013,.011,"8e2e49");
function badge(l,r,h,b,d,c){
  const pin=(x,y)=>new V(x,y,.139-.52*(x-.053)-.33*(y-1.311)+d);
  panel([[pin(l,b),pin(r,b)],[pin(l,h),pin(r,h)]],c);
}
badge(.053,.122,1.336,1.307,0,"885030");
badge(.054,.121,1.335,1.309,.0017,"e7ae52");
badge(.056,.119,1.333,1.311,.0024,"fff2d4");
badge(.077,.114,1.327,1.324,.003,"703745");
badge(.077,.104,1.32,1.317,.003,"9f6241");
stud(.066,1.322,.133,.007,.007,.004,"aa3f27");

for(const s of [-1,1]){
  begin();
  // Chino cargo gusset and top flap follow the thigh. Keep the inner seam
  // out of the leg's sweep, even at full heel strike.
  function pocket(rows,c){
    const arc=rows.map(([y,r,lo,hi])=>Array.from({length:11},(_,i)=>{
      const a=lo+(hi-lo)*i/10;
      return new V(s*(.09+(.071+r)*Math.sin(a)),y,(.082+r)*Math.cos(a)-.027*s*(.699-y)/.164);
    }));
    panel(arc,c,s<0);
  }
  pocket([[.531,.008,.56,1.65],[.544,.014,.33,1.83],[.677,.014,.33,1.83],[.68,-.008,.33,1.83]],"a88862");
  pocket([[.537,.012,.6,1.61],[.55,.016,.38,1.78],[.665,.016,.38,1.78]],"e6cfab");
  pocket([[.613,.022,.67,1.42],[.629,.024,.30,1.87],[.678,.021,.30,1.87],[.688,-.003,.30,1.87]],"f0dcc0");
  stud(s*.174,.64,.05-s*.009,.006,.006,.006,"bf8950");
}
// A lathed strap sits over the wrist joint. Both bands use the same
// geometry and the forearm's direction for the two distinct bind poses.
begin();
function lathe(rows,c){
  const rings=rows.map(([y,r])=>Array.from({length:25},(_,j)=>{
    const a=j*Math.PI/12;
    return new V(r*Math.sin(a),y,r*.98*Math.cos(a));
  }));
  panel(rings,c);
}
lathe([[-.019,.021],[-.018,.029],[-.015,.032],[.012,.032],[.015,.03],[.015,.019]],"502b2a");
for(const y of [-.013,.01])lathe([[y,.032],[y+.001,.033],[y+.003,.033],[y+.004,.032]],"c7915e");
stud(0,0,.032,.016,.017,.004,"e1b365");
stud(0,0,.035,.013,.014,.003,"2d3037");
stud(.003,.002,.038,.0013,.006,.0008,"fff0d1");
stud(-.001,-.002,.038,.005,.0013,.0008,"fff0d1");
const pages=[Buffer.from("RTW1")];
for(const {points,normals,uv,dye,indices} of parts){
  // The tip of a swept lock may curl inward. Every flat panel and
  // fitting must face outwards along its own normals.
  if(points!==parts[0].points)for(let i=0;i<indices.length;i+=3){
    const [a,b,c]=indices.slice(i,i+3).map(index=>index*3);
    const p=index=>new V(...points.slice(index,index+3));
    const n=p(b).sub(p(a)).cross(p(c).sub(p(a)));
    if(n.x*normals[a]+n.y*normals[a+1]+n.z*normals[a+2]>0)
      throw Error("Back-facing tailoring panel");
  }
  pages.push(Buffer.from(new Uint32Array([points.length/3,indices.length]).buffer));
  for(const data of [points,normals,uv,dye]){
    if(!data.every(Number.isFinite))throw Error("Invalid tailoring data");
    pages.push(Buffer.from(new Float32Array(data).buffer));
  }
  pages.push(Buffer.from(new Uint32Array(indices).buffer));
}
fs.writeFileSync("artwork/3d/models/relay-tailoring.bin",Buffer.concat(pages));

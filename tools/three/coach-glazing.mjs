import assert from "node:assert/strict";
import {readFileSync,writeFileSync} from "node:fs";

// coachwork.py authors windshields as 13 x 7 curved panes and each section
// of the side glass as 7 x 7. Separate just these panels, preserving mirror
// backing, optics and opaque paint in the original draw. Do the work when
// staging the GLBs so pedestrians never rebuild or read back a car mesh.
export function stageGlazing(source,target,item){
  const bytes=readFileSync(source),end=20+bytes.readUInt32LE(12);
  const art=JSON.parse(bytes.subarray(20,end));
  const panes=art.materials.push({name:"CoachGlass",alphaMode:"BLEND",doubleSided:true})-1;
  const buffers=art.bufferViews.map(v=>bytes.subarray(end+8+(v.byteOffset??0),end+8+(v.byteOffset??0)+v.byteLength));
  const word=n=>{const b=Buffer.alloc(4);b.writeUInt32LE(n);return b;};
  function bind(id,array,width){
    const ref=art.accessors[id];
    assert(!ref.byteOffset&&!art.bufferViews[ref.bufferView].byteStride);
    const data=Buffer.from(array.buffer,array.byteOffset,array.byteLength);
    buffers[ref.bufferView]=data;
    ref.count=array.length/width;
  }
  function fresh(id){
    const a=structuredClone(art.accessors[id]);
    a.bufferView=art.bufferViews.push({...art.bufferViews[a.bufferView]})-1;
    return art.accessors.push(a)-1;
  }
  const frames=art.scenes[art.scene].nodes.map((root,i)=>{
    const body=art.nodes[root].children.map(k=>art.nodes[k]).find(n=>n.name.startsWith("body"));
    const parts=art.meshes[body.mesh].primitives;
    const surface=parts[0],glass=structuredClone(surface);
    const attr=surface.attributes;
    const get=(id,T)=>{
      const v=buffers[art.accessors[id].bufferView];
      return Array.from(new T(v.buffer,v.byteOffset,v.byteLength/T.BYTES_PER_ELEMENT));
    };
    assert.equal(art.accessors[surface.indices].componentType,5123);
    const pos=get(attr.POSITION,Float32Array),norm=get(attr.NORMAL,Float32Array),rgb=get(attr.COLOR_0,Uint8Array);
    const indices=get(surface.indices,Uint16Array),groups=[];
    // A disjoint set distinguishes a real pane from groups of adjacent
    // disconnected glass-coloured details on the mirrors and cargo body.
    const parent=new Map();
    function find(x){
      let p=parent.get(x);
      if(p==null){parent.set(x,x);return x;}
      if(p!==x){p=find(p);parent.set(x,p);}
      return p;
    }
    for(let j=0;j<indices.length;j+=3){
      const a=indices[j];
      if(rgb[4*a+3]!==2)continue;
      for(const b of [indices[j+1],indices[j+2]])parent.set(find(b),find(a));
    }
    const patches=new Map();
    for(const a of parent.keys()){
      const key=find(a);
      if(!patches.has(key))patches.set(key,[]);
      patches.get(key).push(a);
    }
    for(const patch of patches.values())if([91,49].includes(patch.length))groups.push(patch);
    const screens=groups.filter(g=>g.length===91);
    assert(screens.length===1||screens.length===2,"Unrecognized glass on "+item.code+" V"+i);
    assert(screens.length===1||groups.length>=6,"Missing side glass on "+item.code+" V"+i);
    const glassIds=new Set(groups.flat()),opaque=[],clear=[];
    for(let j=0;j<indices.length;j+=3){
      (glassIds.has(indices[j])?clear:opaque).push(indices[j],indices[j+1],indices[j+2]);
    }
    const pick=(g,k)=>g.map(v=>pos[v*3+k]);
    screens.sort((a,b)=>Math.max(...pick(b,0))-Math.max(...pick(a,0)));
    const pane=screens[0],feet=pane.filter(id=>pos[3*id+1]<Math.min(...pick(pane,1))+.016);
    const offset=body.translation?.[0]??0;
    const half=Math.max(...pick(pane,2)),front=Math.min(...pick(feet,0)),sill=Math.min(...pick(pane,1)),roof=Math.max(...pick(pane,1));
    const header=Math.min(...pick(pane,0));
    const frame={half,front:front+offset,sill,roof,header:header+offset,open:screens.length===1};
    // Locate the coachwork's actual enamel rear plate. Trucks and sports
    // cars have different belt heights and dimensions, even between trims.
    const plate=[];
    for(let j=0;j<pos.length/3;j++){
      if(pos[3*j]<0&&rgb[4*j]===255&&rgb[4*j+1]===188&&rgb[4*j+2]===78&&rgb[4*j+3]===0)plate.push(j);
    }
    assert(plate.length===48,"Missing rear plate on "+item.code+" V"+i);
    const lo=k=>Math.min(...pick(plate,k)),hi=k=>Math.max(...pick(plate,k));
    frame.plate=[lo(0)+offset,(hi(1)+lo(1))/2,hi(2),(hi(1)-lo(1))/2];
    assert(half>.56&&roof>sill+.24&&front>header,"Bad cabin on "+item.code+" V"+i);
    if(frame.open){
      // The open roadster already has sculpted seats and rollover hoops.
      // Retag its authored hide, inserts and steering rim with the same
      // trim controls as the enclosed cars (packed linear RGB).
      const tags=new Map([[0x5d180a,7],[0x73260f,7],[0xb7481a,10],[0x571f0c,9]]);
      for(let k=0;k<rgb.length;k+=4){
        if(rgb[k+3]!==0)continue;
        const key=rgb[k]<<16|rgb[k+1]<<8|rgb[k+2];
        rgb[k+3]=tags.get(key)??0;
      }
    }else{
      const rear=Math.max(...pick(screens[1],0));
      const rearSill=Math.min(...pick(screens[1],0))+.06;
      frame.rear=rearSill-.06+offset;
      frame.back=rear+offset;
      // The original continuous bonnet also sealed the cabin at the belt.
      // Lower its inner stations under the seats. Keep the shoulders,
      // wheel wells, wings, window gaskets and both outer decks untouched.
      let j=0;
      for(;j<pos.length/3&&pos[j*3]===pos[0];j++);
      assert.equal(j,11);
      for(let row=0;row<pos.length/3;row+=11){
        const x=pos[row*3];
        if(row&&x<=pos[(row-11)*3]||pos[(row+10)*3]!==x)break;
        if(x<rearSill+.025||x>front-.02)continue;
        for(let col=1;col<10;col++){
          const k=row+col;
          pos[3*k+1]-=Math.min(.27,(roof-sill)*.54);
          rgb.splice(4*k,4,3,5,9,0);
        }
      }
      cabin(pos,norm,rgb,opaque,{half,front,header,sill,roof,rear},item.variants[i].size[1],item.recipe);
    }
    assert(pos.length/3<65536);
    bind(surface.indices,Uint16Array.from(opaque),1);
    const paneVerts=[...glassIds],remap=new Map(paneVerts.map((id,j)=>[id,j]));
    glass.indices=fresh(surface.indices);
    bind(glass.indices,Uint16Array.from(clear,id=>remap.get(id)),1);
    for(const [key,values] of [["POSITION",pos],["COLOR_0",rgb],["NORMAL",norm]]){
      const id=fresh(attr[key]),size=key==="COLOR_0"?4:3;
      glass.attributes[key]=id;
      const stream=paneVerts.flatMap(v=>values.slice(size*v,size*v+size));
      bind(id,size===4?Uint8Array.from(stream):Float32Array.from(stream),size);
      if(key==="POSITION"){
        art.accessors[id].min=[0,1,2].map(k=>Math.min(...pick(paneVerts,k)));
        art.accessors[id].max=[0,1,2].map(k=>Math.max(...pick(paneVerts,k)));
      }
    }
    glass.material=panes;
    parts.push(glass);
    bind(attr.POSITION,Float32Array.from(pos),3);
    bind(attr.NORMAL,Float32Array.from(norm),3);
    bind(attr.COLOR_0,Uint8Array.from(rgb),4);
    return frame;
  });
  let length=0;
  const binary=[];
  for(const [i,data] of buffers.entries()){
    Object.assign(art.bufferViews[i],{byteOffset:length,byteLength:data.length});
    const pad=(-data.length)&3;
    length+=data.length+pad;
    binary.push(data,Buffer.alloc(pad));
  }
  art.buffers[0].byteLength=length;
  const raw=Buffer.from(JSON.stringify(art));
  const json=Buffer.concat([raw,Buffer.alloc((-raw.length)&3,32)]);
  writeFileSync(target,Buffer.concat([bytes.subarray(0,8),word(28+json.length+length),word(json.length),word(0x4e4f534a),
    json,word(length),word(0x004e4942),...binary]));
  return frames;
}

// Street-distance upholstery is part of the opaque body. Tags 7–9 take
// their pigments from the playable cockpit. No separate seat nodes, actor
// rigs, cameras or per-frame updates in a full lot of parked cars.
function cabin(pos,norm,rgb,indices,{half,front,header,sill,roof,rear},width,recipe){
  const gap=roof-sill;
  const at=Math.max(rear+.19,Math.min(header-.22,front-.80));
  const seat=Math.min(width*.18,half-.28);
  const ink=[3,5,8,0],chrome=[79,97,117,3],hide=[62,41,24,7],accent=[141,132,102,8],trim=[24,30,41,9];
  function vertex(x,y,z,n,color){
    pos.push(x,y,z);norm.push(...n);rgb.push(...color);
  }
  // Bevelled box with a pinched waist, shaped bolsters and raked back.
  function pad(x,y,z,d,h,w,paint,rake=0){
    const base=pos.length/3;
    for(const [v,m] of [[0,.77],[.13,1],[.86,1],[1,.75]]){
      for(let k=0;k<8;k++){
        const a=(k+.5)*Math.PI/4,c=Math.cos(a),s=Math.sin(a);
        const b=v===0?-.78:v===1?.78:0;
        const u=Math.sqrt(1-b*b);
        vertex(x+m*d*.54*c-v*rake,y+v*h,z+m*w*.54*s,[u*c,b,u*s],paint);
      }
    }
    for(let layer=0;layer<3;layer++)for(let k=0;k<8;k++){
      const p=base+layer*8+k,q=base+layer*8+(k+1)%8;
      indices.push(p,p+8,q,q,p+8,q+8);
    }
    for(let k=1;k<7;k++)indices.push(base,base+k,base+k+1,base+24,base+24+k+1,base+24+k);
  }
  const sporty=["hyper","wedge","tuner","rally","muscle"].includes(recipe);
  for(const s of [-1,1]){
    const z=seat*s,headY=sill+.50*gap;
    pad(at,sill-.17,z,.158,.17+gap*.42,.44,hide,.075);
    pad(at+.067,sill-.13,z,.083,.13+gap*.37,.33,ink,.075);
    for(const j of [-1,1]){
      pad(at+.048,sill-.117,z+j*.186,.119,.117+gap*.38,.083,hide,.076);
      pad(at-.051,headY-gap*.12,z+j*.072,.016,gap*.15,.016,chrome);
    }
    pad(at-.064,headY,z,.123,gap*.235,sporty?.29:.266,hide,.018);
    pad(at-.006,headY+.047*gap,z,.024,gap*.136,.196,sporty?trim:hide,.01);
    pad(at+.004,headY+.102*gap,z,.015,.01,.165,accent,.004);
    if(at-rear>1.05)pad(rear+.14,sill-.122,z,.231,.122+gap*.32,.444,hide,.021);
  }
  const dash=front-Math.min(.25,(front-at)*.25);
  pad(dash,sill-.16,0,.34,.242,half*1.83,ink);
  pad(dash-.14,sill-.02,0,.084,.044,half*1.77,trim);
  pad(dash-.12,sill+.025,-seat,.2,gap*.163,.361,ink);
  pad(dash-.16,sill+.036,0,.086,gap*.115,.216,trim);
  // Steering rim, horizontal spokes, horn boss and mirror.
  const x=dash-.241,y=sill+.032,r=Math.min(.167,gap*.33);
  const base=pos.length/3;
  for(let k=0;k<18;k++){
    const a=k*Math.PI/9,c=Math.cos(a),s=Math.sin(a);
    for(const u of [-.016,.016])vertex(x+(r+u)*c*.33,y+(r+u)*c,-seat+(r+u)*s,[.95,-.312,0],ink);
    const p=base+k*2,q=base+((k+1)%18)*2;
    indices.push(p,p+1,q,q,p+1,q+1);
  }
  pad(x,y-.025,-seat,.031,.041,r*2,ink);
  pad(x,y-.047,-seat,.065,.09,.116,trim);
  pad(header+.021,roof-.089,0,.05,.055,.205,ink);
  pad(header+.024,roof-.05,0,.021,.034,.019,chrome);
}

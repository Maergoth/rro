import assert from "node:assert/strict";
import {readFileSync,writeFileSync} from "node:fs";

// The body and trim share one draw, separate from the glass. Read the dominant linear RGB
// tagged PAINT during staging, before the mesh reaches a GPU. One reference
// per trim lets all cars reuse the same geometry and keep their original
// stripe, roof, tire and lamp pigments.
export function coachPigments(source){
  const bytes=readFileSync(source),end=20+bytes.readUInt32LE(12);
  const art=JSON.parse(bytes.subarray(20,end));
  return art.scenes[art.scene].nodes.map((root,i)=>{
    const node=art.nodes[root];
    assert.equal(node.name,"V"+i);
    const body=node.children.map(id=>art.nodes[id]).find(p=>p.name.startsWith("body"));
    const surface=art.meshes[body.mesh].primitives[0];
    const colors=art.accessors[surface.attributes.COLOR_0],view=art.bufferViews[colors.bufferView];
    assert(colors.type==="VEC4"&&colors.componentType===5121&&colors.normalized);
    const offset=end+8+(view.byteOffset??0)+(colors.byteOffset??0),counts=new Map();
    for(let j=0;j<colors.count;j++){
      const p=offset+j*(view.byteStride??4);
      if(bytes[p+3]!==1)continue;
      const key=bytes.readUIntBE(p,3);
      counts.set(key,(counts.get(key)??0)+1);
    }
    const [rgb,count]=[...counts].sort((a,b)=>b[1]-a[1])[0]??[];
    assert(count>500&&rgb>0,"Missing coachwork pigment "+source+" V"+i);
    return [rgb>>>16,(rgb>>8)&255,rgb&255];
  });
}

// The supplier turntable needs all six cars in a GLB. Walking the dealership
// only needs one. Package the selected tree with its original paint and wheels.
export function stageCarBays(source,target,count){
  const bytes=readFileSync(source),end=20+bytes.readUInt32LE(12);
  const art=JSON.parse(bytes.subarray(20,end).toString());
  const roots=art.scenes[art.scene].nodes;
  assert.equal(roots.length,count);
  function word(n){const b=Buffer.alloc(4);b.writeUInt32LE(n);return b;}
  for(const [i,root] of roots.entries()){
    const {asset,materials}=art;
    const nodes=[],meshes=[],bufferViews=[],accessors=[],parts=[];
    let size=0;
    function attribute(id){
      const a=art.accessors[id],v=art.bufferViews[a.bufferView];
      const start=end+8+(v.byteOffset??0);
      parts.push(bytes.subarray(start,start+v.byteLength));
      const bufferView=bufferViews.push({...v,byteOffset:size})-1;
      const pad=(-v.byteLength)&3;
      parts.push(Buffer.alloc(pad));
      size+=v.byteLength+pad;
      return accessors.push({...a,bufferView})-1;
    }
    function copy(index){
      const node=structuredClone(art.nodes[index]);
      const at=nodes.push(node)-1;
      if(node.children)node.children=node.children.map(copy);
      if(node.mesh!==undefined){
        const mesh=structuredClone(art.meshes[node.mesh]);
        for(const primitive of mesh.primitives){
          primitive.indices=attribute(primitive.indices);
          for(const key in primitive.attributes)primitive.attributes[key]=attribute(primitive.attributes[key]);
        }
        node.mesh=meshes.push(mesh)-1;
      }
      return at;
    }
    assert.equal(art.nodes[root].name,"V"+i);
    copy(root);
    const json=Buffer.from(JSON.stringify({asset,materials,scene:0,scenes:[{nodes:[0]}],nodes,meshes,bufferViews,accessors,buffers:[{byteLength:size}]}));
    const meta=Buffer.concat([json,Buffer.alloc((-json.length)&3,32)]);
    const result=Buffer.concat([bytes.subarray(0,8),word(28+meta.length+size),word(meta.length),word(0x4e4f534a),meta,word(size),word(0x004e4942),...parts]);
    writeFileSync(target+"-V"+i+".bin",result);
  }
}

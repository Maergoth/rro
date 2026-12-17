import assert from "node:assert/strict";
import {readFileSync,writeFileSync} from "node:fs";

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

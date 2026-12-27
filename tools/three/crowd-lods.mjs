// Bake index buffers only. The full wardrobe stays authoritative for skin weights,
// morphs, weave and face textures. No simplification runs in the game process.
import {MeshoptSimplifier as meshopt} from "meshoptimizer";
import {readFileSync,writeFileSync} from "node:fs";
import {constants,zstdCompressSync,zstdDecompressSync} from "node:zlib";
import assert from "node:assert/strict";

await meshopt.ready;
const types={5121:Uint8Array,5123:Uint16Array,5125:Uint32Array,5126:Float32Array};
const dims={SCALAR:1,VEC3:3};
const levels=[[.40,.002],[.16,.006],[.055,.015]];

function bake(file,id){
  const bytes=readFileSync(file),size=bytes.readUInt32LE(12);
  const scene=JSON.parse(bytes.toString("utf8",20,20+size));
  function read(index){
    const a=scene.accessors[index],v=scene.bufferViews[a.bufferView];
    assert.ok(!v.byteStride && !a.sparse && dims[a.type]);
    return new types[a.componentType](bytes.buffer,bytes.byteOffset+28+size+(v.byteOffset??0)+(a.byteOffset??0),a.count*dims[a.type]);
  }
  const panels=scene.meshes.flatMap(m=>m.primitives).filter(p=>
    !id.endsWith("_belt")||!["gold","leather"].includes(scene.materials[p.material].name));
  const parts=panels.map(p=>({
    pos:read(p.attributes.POSITION),indices:new Uint32Array(read(p.indices)),
    portrait:scene.materials[p.material].name.startsWith("portrait_")
  }));
  const count=parts.reduce((sum,p)=>sum+p.indices.length,0);
  if(count<900)return [];
  const arrays=[];
  for(const [ratio,error] of levels){
    let offset=0,used=0;
    const result=new Uint32Array(count);
    for(const p of parts){
      // Keep seams between different inks intact. Face UV edges in particular
      // must continue matching the surrounding skin in every level.
      const target=Math.max(24,Math.floor(p.indices.length*ratio/3)*3);
      const indices=target>=p.indices.length?p.indices:meshopt.simplify(p.indices,p.pos,3,target,
        p.portrait?error*.55:error,["LockBorder","ErrorAbsolute"])[0];
      for(let i=0;i<indices.length;i+=3){
        // Godot's GLTFDocument reverses the winding on import.
        result[used++]=indices[i]+offset;
        result[used++]=indices[i+2]+offset;
        result[used++]=indices[i+1]+offset;
      }
      offset+=p.pos.length/3;
    }
    assert.ok(used>0 && used<=count && used%3===0);
    arrays.push(result.subarray(0,used));
  }
  return arrays;
}

export function bakeCrowd(from,dest,parts,heroParts){
  const index={},chunks=[];
  let at=0;
  for(const id of Object.keys(parts)){
    if(!/^(cut_|slacks|derby$)/.test(id) && !heroParts.has(id))continue;
    const arrays=bake(from+"/"+id+".glb",id);
    if(!arrays.length)continue;
    index[id]=arrays.map(a=>{
      // Compress each level independently for random access. Keep the original
      // uint32 stream, including triangle order and exact skin/UV seam indices.
      const bytes=Buffer.from(a.buffer,a.byteOffset,a.byteLength);
      const packed=zstdCompressSync(bytes,{params:{[constants.ZSTD_c_compressionLevel]:5}});
      assert(zstdDecompressSync(packed).equals(bytes),id);
      const range=[at,bytes.length,packed.length];
      chunks.push(packed);
      at+=packed.length;
      return range;
    });
  }
  const header=Buffer.from(JSON.stringify(index));
  const prefix=Buffer.alloc(4);
  prefix.writeUInt32LE(header.length);
  writeFileSync(dest,Buffer.concat([prefix,header,...chunks]));
}

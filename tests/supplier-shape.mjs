import assert from "node:assert/strict";

// Project the supplier GLB at its catalog scale. Include all moving parts at
// rest and ignore paint, so a new livery cannot disguise an identical shape.
const size=96;
const views=[
  (x,y,z)=>[x,y],
  (x,y,z)=>[z,y],
  (x,y,z)=>[.63*x-.36*z,.65*y-.17*x-.30*z],
];

function fillTriangle(mask,offset,a,b,c){
  if(a[1]>b[1])[a,b]=[b,a];
  if(b[1]>c[1])[b,c]=[c,b];
  if(a[1]>b[1])[a,b]=[b,a];
  // Include the lower edge only, so horizontal edges never divide by zero.
  for(let y=Math.max(0,Math.ceil(a[1]));y<c[1] && y<size;y++){
    const lo=y<b[1]?a:b, hi=y<b[1]?b:c;
    const left=a[0]+(c[0]-a[0])*(y-a[1])/(c[1]-a[1]);
    const right=lo[0]+(hi[0]-lo[0])*(y-lo[1])/(hi[1]-lo[1]);
    const end=Math.min(size,Math.ceil(Math.max(left,right)));
    const row=offset+y*size;
    for(let x=Math.max(0,Math.ceil(Math.min(left,right)));x<end;x++)mask[row+x]=1;
  }
}

export function silhouette(model,bin,nodes,metres){
  const scale=(size-4)/metres;
  const mask=new Uint8Array(views.length*size*size);
  // The supplier exporter uses separate, tightly packed attributes.
  function data(id,type,components){
    const attr=model.accessors[id], view=model.bufferViews[attr.bufferView];
    assert.equal(attr.componentType,type===Float32Array?5126:5123);
    assert.equal(view.byteStride,undefined);
    const start=bin.byteOffset+(view.byteOffset??0)+(attr.byteOffset??0);
    return new type(bin.buffer,start,attr.count*components);
  }
  for(const node of nodes){
    assert(!node.rotation && !node.scale && !node.matrix,"Expected a translated supplier part");
    const [tx,ty,tz]=node.translation;
    for(const part of model.meshes[node.mesh].primitives){
      const xyz=data(part.attributes.POSITION,Float32Array,3);
      const indices=data(part.indices,Uint16Array,1);
      for(const [i,project] of views.entries()){
        const points=[];
        for(let j=0;j<xyz.length;j+=3){
          const [x,y]=project(xyz[j]+tx,xyz[j+1]+ty-metres/2,xyz[j+2]+tz);
          points.push([size/2+x*scale,size/2+y*scale]);
        }
        for(let j=0;j<indices.length;j+=3){
          fillTriangle(mask,i*size*size,points[indices[j]],points[indices[j+1]],points[indices[j+2]]);
        }
      }
    }
  }
  return mask;
}

export function shapeDifference(a,b){
  let changed=0,union=0;
  for(let i=0;i<a.length;i++){
    changed+=a[i]^b[i];
    union+=a[i]|b[i];
  }
  assert(union>0,"Empty silhouette");
  return changed/union;
}

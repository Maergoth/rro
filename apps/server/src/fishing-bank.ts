// Only the short approach roads matter to fishing. Resolve them on the
// compact survey, in the same order as district_roads.gd. No road graph,
// street chunks or player updates are needed for this check.
export function bankRoads(survey:Buffer,cols:number,fronts:ReadonlyMap<number,number>){
  const stride=cols+1,rows=survey.length/stride-1,edges=Buffer.from(survey);
  const connected=(i:number)=>edges[i]!&15||i%stride&&edges[i-1]!&1||
    i>=stride&&(edges[i-stride]!&2||i%stride&&edges[i-stride-1]!&4||i%stride<cols&&edges[i-stride+1]!&8);
  function approach(x:number,z:number,flag:number){
    const i=z*stride+x;
    // Older addresses and water lots may need a link to the nearest
    // street before the approach itself can be built.
    if(!connected(i)&&!connected(i+(flag===1?1:stride))){
      let best=Infinity,bx=x,bz=z;
      for(let r=1;r*r<=best&&r<=Math.max(cols,rows);r++){
        for(let v=Math.max(0,z-r);v<=Math.min(rows,z+r);v++){
          for(let u=Math.max(0,x-r);u<=Math.min(cols,x+r);u++){
            if(Math.max(Math.abs(v-z),Math.abs(u-x))!==r||!connected(u+v*stride))continue;
            const distance=(u-x)**2+(v-z)**2;
            if(distance<best){best=distance;bx=u;bz=v;}
          }
        }
      }
      for(let u=Math.min(x,bx);u<Math.max(x,bx);u++)edges[u+bz*stride]!|=1;
      for(let v=Math.min(z,bz);v<Math.max(z,bz);v++)edges[x+v*stride]!|=2;
    }
    edges[i]!|=flag;
  }
  for(const [id,sides] of fronts){
    const x=id%cols,z=Math.floor(id/cols);
    if(sides&1)approach(x,z,1);
    if(sides&2)approach(x,z+1,1);
    if(sides&8)approach(x,z,2);
    if(sides&16)approach(x+1,z,2);
  }
  // Bend diagonal streets around the approaches, including any bend
  // newly reached by an earlier detour.
  let changed=true;
  while(changed){
    changed=false;
    for(let n=0;n<edges.length;n++){
      if(!(edges[n]!&12))continue;
      const right=!!(edges[n]!&4),i=right?n:n-1,top=right?i+1:i,bottom=right?i:i+1;
      const above=edges[i]!&1||edges[top]!&2;
      if(!above&&!(edges[i+stride]!&1||edges[bottom]!&2))continue;
      edges[n]!&=right?~4:~8;
      edges[above?i:i+stride]!|=1;
      edges[above?top:bottom]!|=2;
      changed=true;
    }
  }
  return edges;
}

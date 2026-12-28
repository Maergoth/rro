// Indices and distances come directly from the street survey. A crossing
// only connects where the edges share a node, including the ends of bridges.
export type RoadNetwork={
  nodes:readonly (readonly [x:number,z:number])[];
  edges:readonly (readonly [from:number,to:number,rank:number,bridge:number,label:number])[];
  names:readonly string[];
};

type Join={a:number;b:number;score:number};

/** Return non-branching streets in travel order. Each source edge appears once. */
export function cityRoadGroups({nodes,edges,names}:RoadNetwork):number[][] {
  // A half-edge is indexed by 2*edge + end, pointing out of that end.
  // Fitting one continuation per end prevents a name from flooding a grid.
  const count=edges.length*2;
  const incident=Array.from(nodes,():number[]=>[]);
  const node=new Int32Array(count);
  const x=new Float64Array(count),z=new Float64Array(count);
  const length=new Float64Array(edges.length);
  const next=new Int32Array(count).fill(-1);
  const strength=new Float64Array(count);
  const labels=edges.map(e=>names[e[4]]??"");
  for(let i=0;i<edges.length;i++){
    const [u,v]=edges[i]!;
    const [ax,az]=nodes[u]!,[bx,bz]=nodes[v]!;
    const distance=Math.hypot(bx-ax,bz-az);
    length[i]=distance;
    const h=i*2;
    node[h]=u;node[h+1]=v;
    if(!distance)continue;
    incident[u]!.push(h);
    incident[v]!.push(h+1);
    x[h]=(bx-ax)/distance;z[h]=(bz-az)/distance;
    x[h+1]=-x[h]!;z[h+1]=-z[h]!;
  }

  for(const arms of incident){
    if(arms.length<2)continue;
    const crossing=arms.length>2;
    const options:Join[]=[];
    for(let i=0;i<arms.length;i++)for(let j=0;j<i;j++){
      const a=arms[i]!,b=arms[j]!,u=a>>1,v=b>>1;
      if(labels[u]&&labels[v]&&labels[u]!==labels[v])continue;
      const matched=!!labels[u]&&labels[u]===labels[v];
      const rank=Math.abs(edges[u]![2]-edges[v]![2]);
      const dot=-(x[a]!*x[b]!+z[a]!*z[b]!);
      const bend=Math.acos(Math.max(-1,Math.min(1,dot)))*180/Math.PI;
      // A winding residential block may turn more sharply than a through
      // movement at a junction. Don't join a side road to a ramp solely
      // because they meet at a shallow angle.
      const limit=matched?85:rank>1?0:rank===1?(crossing?18:35):(crossing?39:65);
      if(!limit||bend>limit)continue;
      options.push({a,b,score:bend+rank*16-(matched?45:0)});
    }
    options.sort((a,b)=>a.score-b.score);
    for(const option of options){
      const {a,b,score}=option;
      if(next[a]!==-1||next[b]!==-1)continue;
      // An unmarked, symmetric fork has no clear continuation. Give each
      // arm its own identity instead of arbitrarily picking the first.
      if(options.some(p=>p!==option&&next[p.a]===-1&&next[p.b]===-1&&
        p.score<=score+5&&(p.a===a||p.b===a||p.a===b||p.b===b)))continue;
      next[a]=b;next[b]=a;
      // Split a gap between disagreeing labels at its weakest join.
      const confidence=100-score+(crossing?0:8);
      strength[a]=strength[b]=confidence;
    }
  }

  const seen=new Uint8Array(edges.length);
  const groups:number[][]=[];
  const touched=new Int32Array(nodes.length).fill(-1);
  function follow(start:number){
    const path:number[]=[];
    let h=start;
    while(h>=0&&!seen[h>>1]){
      path.push(h);
      seen[h>>1]=1;
      h=next[h^1]!;
    }
    const loop=h===start;
    const cuts=new Set<number>();
    const size=path.length;
    // A few unlabelled segments often separate two surveyed names.
    // Break at the likeliest transition, favouring the middle on a tie.
    function split(from:number,to:number){
      let at=from+1,weakest=Infinity;
      for(let j=from+1;j<=to;j++){
        const candidate=strength[path[j%size]!]!;
        if(candidate<weakest||candidate===weakest&&j*2<=from+to+1){
          weakest=candidate;
          at=j;
        }
      }
      cuts.add(at%size);
    }
    let first=-1,last=-1,turnStart=0;
    for(let i=0;i<size;i++){
      const out=path[i]!;
      const label=labels[out>>1];
      if(label){
        if(last>=0&&label!==labels[path[last]!>>1])split(last,i);
        if(first<0)first=i;
        last=i;
      }
      // Two carriageways can meet in a short U at the end of a median.
      // Split the return instead of doubling the street's address range.
      // A closed roundabout is one road in its own right.
      if(!loop){
        let gap=0;
        for(let j=i-1;j>=turnStart&&gap<=65;j--){
          const incoming=path[j]!;
          if(x[out]!*x[incoming]!+z[out]!*z[incoming]!<-.88){
            split(j,i);
            turnStart=i;
            break;
          }
          gap+=length[incoming>>1]!;
        }
      }
    }
    if(loop&&first>=0&&labels[path[first]!>>1]!==labels[path[last]!>>1])split(last,first+size);
    // For a ring with multiple names, begin at a transition. No name
    // should split just because a tile happened to start halfway along it.
    const offset=loop&&cuts.size?cuts.values().next().value!:0;
    let chain:number[]=[];
    let mark=groups.length;
    for(let i=0;i<size;i++){
      const index=(i+offset)%size;
      const out=path[index]!;
      const a=node[out]!,b=node[out^1]!;
      if(i&&(cuts.has(index)||touched[b]===mark&&!(loop&&i===size-1&&b===node[path[offset]!]!))){
        groups.push(chain);
        chain=[];
        mark=groups.length;
      }
      touched[a]=touched[b]=mark;
      chain.push(out>>1);
    }
    groups.push(chain);
  }
  // Start from the lower-numbered open end. For a loop, use the lowest
  // indexed edge and travel from its lower-numbered node.
  for(const arms of incident)for(const h of arms)if(next[h]===-1&&!seen[h>>1])follow(h);
  for(let h=0;h<count;h+=2)if(!seen[h>>1])follow(node[h]!<=node[h+1]!?h:h+1);
  return groups.map(chain=>({chain,min:chain.reduce((a,b)=>Math.min(a,b))}))
    .sort((a,b)=>a.min-b.min).map(g=>g.chain);
}

// Coordinates are half-metre tiles. Elevation is measured in metres.
export type Flight={x:number;y:number;level:number};
export const STOREY=3;
export type CommercialGround={
  site?:{stairs:Flight[]};
  lot?:{obstacles?:{x:number;z:number;span:number}[]};
  parking?:{x:number;y:number;rotation:number;space:string}[];
  outside?:{x:number;z:number;rotation:number;sku:string;span?:number[]}[];
};

// A flight joins two landings. Only the bottom can be entered at ground
// level, only the top from above. Side rails prevent cutting across the void.
export function elevationAt(stairs:Flight[],x:number,y:number,prior:number){
  const floor=Math.round(prior/STOREY)*STOREY;
  for(const flight of stairs){
    const bottom=flight.level*STOREY;
    if(prior<bottom-.001 || prior>bottom+STOREY+.001)continue;
    const dx=x-flight.x,dz=y-flight.y;
    if(dx<=0 || dx>=3 || dz<=1 || dz>=7)continue;
    const h=bottom+(7-dz)*STOREY/6;
    if(Math.abs(h-prior)>.20 || dx<.35 || dx>2.65)return Infinity;
    return h;
  }
  return Math.abs(prior-floor)<.20?floor:Infinity;
}

// Ground-only agents route around the stair opening and all solid yard
// objects. Bare land remains a walkable connection between buildings.
export function groundBoxes(plan:CommercialGround,span?:(sku:string)=>readonly number[]){
  const boxes:number[][]=[];
  for(const o of plan.lot?.obstacles??[])
    boxes.push([o.x*2-o.span,o.z*2-o.span,o.x*2+o.span,o.z*2+o.span]);
  for(const o of plan.outside??[]){
    const dimensions=o.span??span?.(o.sku);
    if(!dimensions)continue;
    const wide=o.rotation%180!==0;
    const w=dimensions[wide?1:0]!,d=dimensions[wide?0:1]!;
    boxes.push([o.x*2-w,o.z*2-d,o.x*2+w,o.z*2+d]);
  }
  return boxes;
}

export function parkingBoxes(bays:CommercialGround["parking"]){
  const boxes:number[][]=[];
  for(const bay of bays??[])if(bay.space){
    const turned=bay.rotation%180!==0;
    boxes.push([bay.x,bay.y,bay.x+(turned?17:8),bay.y+(turned?8:17)]);
  }
  return boxes;
}

export function avoidGroundFixtures(free:Uint8Array,width:number,plan:CommercialGround){
  const boxes=groundBoxes(plan);
  for(const f of plan.site?.stairs??[])if(!f.level)boxes.push([f.x,f.y+1,f.x+3,f.y+7]);
  boxes.push(...parkingBoxes(plan.parking));
  for(const b of boxes){
    const first=Math.max(0,Math.floor(b[0]!+.5)),last=Math.min(width,Math.ceil(b[2]!-.5));
    for(let y=Math.max(0,Math.floor(b[1]!+.5));y<Math.min(free.length/width,Math.ceil(b[3]!-.5));y++)
      free.fill(0,y*width+first,y*width+last);
  }
}

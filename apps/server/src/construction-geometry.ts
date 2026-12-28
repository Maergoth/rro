// Both builders use the same grid. Home furniture can start on half cells,
// so test a cut only when the piece actually extends across its grid line.
export function dimensions(item:{width:number;height:number},rotation:number){
  return rotation===90||rotation===270
    ? {width:item.height,height:item.width}
    : {width:item.width,height:item.height};
}

export function fits(width:number,height:number,x:number,y:number,w=1,h=1){
  return x>=0 && y>=0 && x+w<=width && y+h<=height;
}

const sides=new Map([
  ["north",{dx:0,dy:-1,reverse:"south"}],["south",{dx:0,dy:1,reverse:"north"}],
  ["west",{dx:-1,dy:0,reverse:"east"}],["east",{dx:1,dy:0,reverse:"west"}],
]);

// An internal segment has one cut ID regardless of the face used to edit
// it. Never wrap a perimeter door around to the next row of floor cells.
export function wallSpan(width:number,height:number,x:number,y:number,edge:string){
  const side=sides.get(edge);
  if(!side)return;
  const nx=x+side.dx,ny=y+side.dy;
  const index=y*width+x;
  const next=fits(width,height,nx,ny)?ny*width+nx:null;
  const cut=next===null?null:2*Math.min(index,next)+Number(!side.dx);
  return {index,next,cut,nx,ny,reverse:side.reverse};
}

export function markWall(doors:Set<number>,cuts:Set<number>,span:NonNullable<ReturnType<typeof wallSpan>>,passage:boolean){
  if(span.cut!==null)cuts.add(span.cut);
  if(passage){
    doors.add(span.index);
    if(span.next!==null)doors.add(span.next);
  }
}

export function crossesWall(cuts:Set<number>,width:number,index:number,extendsWest:boolean,extendsNorth:boolean){
  return extendsWest&&cuts.has(2*(index-1)) || extendsNorth&&cuts.has(2*(index-width)+1);
}

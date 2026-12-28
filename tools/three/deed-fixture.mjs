// Two detached buildings, a 36 m workshop and a separate garage.
// The cottage touches the north-east deed corner. Both exits face the yard.
export function buildDeed(plan){
  const layout=structuredClone(plan);
  const {cells,walls,width,height}=layout;
  function floor(x,y,w,h){
    for(let j=y;j<y+h;j++)for(let i=x;i<x+w;i++)cells.push({x:i,y:j,surfaceId:"pattern-cement"});
  }
  function building(x,y,w,h){
    const wall=(x,y,edge,door=false)=>walls.push({x,y,edge,wallStyleId:"painted-plaster",openingType:door?"door":"solid"});
    floor(x,y,w,h);
    for(let i=x;i<x+w;i++){
      wall(i,Math.max(y-1,0),y?"south":"north");
      wall(i,y+h-1,"south",i===x+3);
    }
    for(let j=y;j<y+h;j++){
      wall(x-1,j,"east");wall(x+w-1,j,"east");
    }
  }
  floor(0,0,8,14);
  layout.garage={x:0,y:14};
  building(width-8,0,8,10);
  building(4,height-20,72,12);
  return layout;
}

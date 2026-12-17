export type SectionTable = {tableObjectId:string,seats:number,x:number,y:number,room?:string};

const compare=(a:string,b:string)=>a<b?-1:a>b?1:0;

// Recursively split the floor, giving each side a share of the seats proportional
// to its staff. Cut along a row, column or room boundary. The roster is in
// stable shift-slot order, but table discovery order can change with seating.
export function planSections(tables:readonly SectionTable[],serverIds:readonly string[]):Map<string,string>{
  const result=new Map<string,string>();
  const servers=[...new Set(serverIds)];
  const count=Math.min(servers.length,tables.length);
  if(!count)return result;

  function split(group:readonly SectionTable[],start:number,n:number){
    if(n===1){
      for(const table of group)result.set(table.tableObjectId,servers[start]!);
      return;
    }
    let seats=0,sumX=0,sumY=0,minX=Infinity,minY=Infinity,maxX=-Infinity,maxY=-Infinity;
    const rooms=new Map<string,number>();
    for(const {x,y,seats:s,room=""} of group){
      seats+=Math.max(1,s);
      sumX+=x;sumY+=y;
      minX=Math.min(minX,x);maxX=Math.max(maxX,x);
      minY=Math.min(minY,y);maxY=Math.max(maxY,y);
      rooms.set(room,(rooms.get(room)??0)+1);
    }
    const size=group.length;
    const span=Math.max(1,(maxX-minX)**2+(maxY-minY)**2);
    let best=Infinity,order=group,cut=0,left=0;
    for(const axis of ["x","y","room"] as const){
      if(axis==="room" && rooms.size===1)continue;
      const other=axis==="x"?"y":"x";
      const sorted=[...group].sort((a,b)=>(axis==="room"?compare(a.room??"",b.room??""):
        a[axis]-b[axis] || a[other]-b[other]) || compare(a.tableObjectId,b.tableObjectId));
      const seen=new Map<string,number>();
      let covered=0,x=0,y=0,divided=0;
      for(let i=1;i<size;i++){
        const table=sorted[i-1]!;
        covered+=Math.max(1,table.seats);
        x+=table.x;y+=table.y;
        const room=table.room??"";
        const num=(seen.get(room)??0)+1;
        seen.set(room,num);
        if(num===1)divided++;
        if(num===rooms.get(room))divided--;
        if(axis==="room" && divided)continue;
        for(let k=Math.floor(n/2);k<=Math.ceil(n/2);k++){
          if(i<k || size-i<n-k)continue; // Reserve at least one table for each server.
          // Measure seat imbalance in average tables and separation as a
          // fraction of the floor diagonal. For similar balances, favor
          // different rooms and well separated section centers.
          const imbalance=(covered-seats*k/n)/(seats/size);
          const dx=x/i-(sumX-x)/(size-i),dy=y/i-(sumY-y)/(size-i);
          const cost=imbalance**2+divided*0.5-(dx*dx+dy*dy)/span;
          if(cost<best){best=cost;order=sorted;cut=i;left=k;}
        }
      }
    }
    split(order.slice(0,cut),start,left);
    split(order.slice(cut),start+left,n-left);
  }

  split(tables,0,count);
  return result;
}

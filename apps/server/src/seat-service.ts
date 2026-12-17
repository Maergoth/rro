import {ApiError} from "./types.js";

const colors=["#3d85ce","#c95a42","#298770","#9858b6","#ca8b21","#44606f","#9f334e","#28778a","#5f8134","#c16b2a","#554fa4","#c83d85","#396e57","#ae764a","#394f90","#79474c"];
const voices=["m1","f1","m2","f2","m3","f3"];
export function tableParty(seed:Uint8Array,size:number,sides:string[],side:string) {
  const count=Math.max(1,Math.min(16,size));
  const diners=Array.from({length:count},(_,i)=>({seat:i+1,label:"Seat "+(i+1),color:colors[i]!}));
  const speakers=diners.map((_,i)=>voices[(seed[7]!+i)%6]!);
  const first=seed[8]!%count;
  const other=sides.filter(s=>s!==side);
  return {diners,speakers,positions:{
    main:first,side:first,second:(first+1+seed[9]!%Math.max(1,count-1))%count,
    drink:seed[10]!%count,starter:seed[11]!%count,dessert:seed[12]!%count,refill:seed[13]!%count,tone:0,
  },secondSide:other[seed[14]!%other.length]??side};
}
export type Seating=ReturnType<typeof tableParty>;
export type SeatPlan={seats:Seating["diners"],targets:number[],sides:string[]};
type Part={kind:string,label:string};

export function judgeSeats(seats:SeatPlan["seats"],targets:number[],parts:Part[],input:unknown,partial=false) {
  if(!Array.isArray(input) || input.length!==parts.length || ![...input].every(i=>Number.isInteger(i)&&i>=(partial?0:1)&&i<=seats.length))
    throw new ApiError(400,"Place every item in front of a guest.");
  const served=input.filter(Boolean).length;
  if(partial && (!served || served===parts.length))throw new ApiError(400,"No partial tray to save.");
  const places=new Set<string>();
  for(const [i,seat] of input.entries()){
    if(!seat)continue;
    const kind=parts[i]!.kind,key=kind+"/"+seat;
    if(places.has(key) && (kind==="drink" || seats.length>1))
      throw new ApiError(400,kind==="drink"?"Place one drink at each seat.":"Place one plate at each seat.");
    places.add(key);
  }
  // A handoff costs one second to notice plus two per place along the
  // shortest edge of the table. Both diners can move a plate at once.
  const distance=(from:number,to:number)=>Math.min(Math.abs(from-to),seats.length-Math.abs(from-to));
  const travel=(order:number[])=>order.map((s,i)=>input[i]?distance(input[i],s):0);
  let result=targets.slice(),moves=travel(result);
  if(parts.length>1 && parts.every(p=>p.kind==="drink" && p.label===parts[0]!.label)){
    // Identical glasses are interchangeable within this round. Earlier
    // partial handoffs may already have filled some of the table's seats.
    const remaining=targets.filter(seat=>!input.includes(seat));
    result=input.map(seat=>targets.includes(seat)?seat:remaining.shift()!);
    moves=travel(result);
  }
  if(parts[1]?.kind==="plate" && parts[0]?.label===parts[1].label){
    const swapped=[result[1]!,result[0]!,...result.slice(2)];
    const alt=travel(swapped);
    // Keep an already correct handoff. Use travel time to break ties.
    const cost=(m:number[])=>m.filter(Boolean).length*100+Math.max(...m)*10+m.reduce((a,b)=>a+b,0);
    if(cost(alt)<cost(moves)){result=swapped;moves=alt;}
  }
  const longest=Math.max(...moves);
  const wrong=moves.filter(Boolean).length;
  const accuracy=Math.round(100*(served-wrong)/served);
  if(!wrong)return {success:true,modifier:8,softened:false,outcome:"Everyone got their order",accuracy};
  const seconds=1+longest*2;
  const loss=moves.reduce((sum,d)=>sum+(d?d+1:0),0);
  return {success:false,modifier:-8*loss,softened:false,outcome:"Guests passed their orders around",
    accuracy,servingCorrection:{seats:result,seconds,loss}};
}

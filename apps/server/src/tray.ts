import {randomInt} from "node:crypto";
import {ApiError,type Database} from "./types.js";
import {trayContents} from "./service-pass.js";

export function trayDirt(db:Database,shift:string){
  const place=db.prepare(`SELECT r.sanitation,COALESCE(soil.uses,0) AS uses FROM service_shifts s
    JOIN restaurants r ON s.restaurant_id=r.id LEFT JOIN station_soil soil
    ON soil.restaurant_id=r.id AND soil.station='pass' WHERE s.id=?`).get(shift);
  return Math.min(100,Math.max(0,Math.round(100-Number(place?.sanitation??100)+Number(place?.uses??0)*2)));
}

type Load={id:string,quantity:number,tomato:boolean,extra?:string,includeDrink:boolean,drink:string,name:string,side:string,drinkCount?:number};
const encode=(x:number,y:number)=>Math.round(y)*1024+Math.round(x);

type Serving=ReturnType<typeof trayContents>;
type Part={kind:"plate"|"drink";label:string;plate:number;meal?:Serving["meals"][number];drinkArt?:Serving["drinks"][number]};
export type TrayGroup={taskId:string;items:(Part & {index:number})[]};

export function trayCount(c:Record<string,unknown>){
  return c.drinkOnly?Number(c.drinkTray??1):(c.quantity===2?2:1)+Number(!!c.includeDrink);
}

// Preserve recipe details and ticket indices. Handed-off items release
// capacity immediately and must never reappear when the load is rebalanced.
export function stillAboard(taskId:string,c:Record<string,unknown>):TrayGroup{
  const {meals,drinks}=trayContents(c);
  const plates=c.drinkOnly?0:c.quantity===2?2:1;
  const items:TrayGroup["items"]=[];
  for(let index=0;index<trayCount(c);index++){
    if((c.handedOut as number[]|undefined)?.[index])continue;
    if(index<plates){
      const meal=meals[index];
      items.push({index,kind:"plate",plate:index+1,label:String(meal?.id??c.menuId),...(meal?{meal}:{})});
    }else{
      const drinkArt=drinks[index-plates]??drinks[0];
      items.push({index,kind:"drink",plate:index-plates+1,label:String(c.drinkLabel??drinkArt?.id??c.drinkId),...(drinkArt?{drinkArt}:{})});
    }
  }
  return {taskId,items};
}

function singleLoad(meal:Load,dirty:number) {
  if(meal.drinkCount){
    // An opening round has one glass per cover. A refill is a single
    // glass. Centre incomplete rows around the actual mass.
    const count=meal.drinkCount,cols=Math.ceil(Math.sqrt(count));
    const r=36;
    const weights=Array<number>(count).fill(1),radii=Array<number>(count).fill(r);
    const parts=weights.map((_,i)=>({kind:"drink" as const,label:meal.drink,plate:i+1}));
    const centroid=weights.reduce((s,_,i)=>s+Math.floor(i/cols),0)/count;
    const sequence=weights.map((_,i)=>{
      const row=Math.floor(i/cols),width=Math.min(cols,count-row*cols);
      return encode(540+(2*r+4)*(i%cols-(width-1)/2),252+(2*r+4)*(row-centroid));
    });
    const balance={center:[540,252],radius:176,safe:18,dirty,weights,radii};
    return {balance,sequence,parts,assist:"Balance the drinks on the tray."};
  }
  const small=!!meal.extra || meal.tomato;
  const weight=small?2:meal.id==="house"?3:meal.id==="special"?4:5;
  const weights=meal.quantity===2?[weight,Math.max(2,weight-1)]:[weight];
  const radii=weights.map(()=>70);
  const parts:Part[]=weights.map((_,i)=>({kind:"plate",label:meal.name,plate:i+1}));
  const total=weights.reduce((a,b)=>a+b,0);
  const x=540,y=252;
  // One level example for automated players. Real players may choose
  // any layout that fits, including a mirror image or arbitrary rotation.
  const back=meal.includeDrink?Math.round(116/(total+1)):0;
  const sequence=weights.length===1?[encode(x,y+back)]:
    [encode(x-144*weights[1]!/total,y+back),encode(x+144*weights[0]!/total,y+back)];
  if(meal.includeDrink){
    weights.push(1);
    radii.push(36);
    parts.push({kind:"drink",label:meal.drink,plate:1});
    sequence.push(encode(x,y+back-116));
  }
  const balance={center:[x,y],radius:176,safe:18,dirty,weights,radii};
  return {balance,sequence,parts,assist:"Move the weight toward the center."};
}

export function loadTray(meal:Load,dirty:number,earlier:Part[]=[]){
  const plates=earlier.filter(p=>p.kind==="plate").length+(meal.drinkCount?0:meal.quantity===2?2:1);
  const drinks=earlier.filter(p=>p.kind==="drink").length+(meal.drinkCount||Number(!!meal.includeDrink));
  if(2*plates+drinks>8)throw new ApiError(409,"A large tray holds 8 drinks or 4 plates.");
  if(!earlier.length)return singleLoad(meal,dirty);
  if(!plates)return singleLoad({...meal,drinkCount:drinks},dirty);

  // A plate occupies one nest, or two glasses can share it. Keep the
  // input order (new ticket, then previous tickets) independent of the
  // geometry so every handoff still points to the right seat.
  const parts:Part[]=[...singleLoad(meal,dirty).parts,...earlier];
  const slots=plates+Math.ceil(drinks/2);
  const centers=slots===4?[[-72,-72],[72,-72],[-72,72],[72,72]]:
    slots===3?[[0,-84],[-73,42],[73,42]]:drinks===1?[[-42,0],[84,0]]:[[-72,0],[72,0]];
  let mealIndex=0,glassIndex=0;
  const sequence=parts.map(p=>{
    const cup=p.kind==="drink";
    const index=cup?glassIndex++:mealIndex++;
    const [x,y]=centers[cup?plates+(index>>1):index]!;
    const split=cup && (index%2===1 || index+1<drinks)?(index%2===1?1:-1):0;
    const dx=slots===4?26:slots===3?37:0;
    const dy=slots===4?-26*Math.sign(x!*y!):slots===3?0:37;
    return encode(540+x!+split*dx,252+y!+split*dy);
  });
  const weights=parts.map(p=>p.kind==="drink"?1:2),radii=parts.map(p=>p.kind==="drink"?36:70);
  const balance={center:[540,252],radius:176,safe:18,dirty,weights,radii};
  return {balance,sequence,parts,assist:"Move the weight toward the center."};
}

export function judgeTray(board:ReturnType<typeof loadTray>["balance"],inputs:unknown,roll=()=>randomInt(10_000)/10_000){
  if(!Array.isArray(inputs) || inputs.length!==board.weights.length || [...inputs].some(n=>
    !Number.isSafeInteger(n) || n<0 || n>=460*1024 || n%1024>=960))
    throw new ApiError(400,"Place all the food and drinks on the tray.");
  const positions=inputs.map(n=>({x:n%1024-board.center[0]!,y:Math.floor(n/1024)-board.center[1]!}));
  let x=0,y=0,mass=0;
  for(const [i,p] of positions.entries()){
    const r=board.radii[i]!,w=board.weights[i]!;
    if(Math.hypot(p.x,p.y)>board.radius-r+1)throw new ApiError(400,"Keep everything inside the tray.");
    for(let j=0;j<i;j++){
      const q=positions[j]!;
      if(Math.hypot(p.x-q.x,p.y-q.y)<r+board.radii[j]!-1)throw new ApiError(400,"Separate the plates and glasses.");
    }
    x+=w*p.x;
    y+=w*p.y;
    mass+=w;
  }
  const distance=Math.hypot(x,y)/mass;
  const accuracy=Math.round(100*(1-distance/board.radius));
  const risk=accuracy>=90?0:Math.min(1,Math.pow((distance-board.safe)/70,1.6)*(.48+.008*board.dirty));
  const spilled=risk>0 && roll()<risk;
  return {success:!spilled,modifier:spilled?-55:Math.max(-24,Math.round(8-distance*.30)),softened:false,
    outcome:spilled?"Tray spilled":accuracy>=90?"Steady tray":"Unsteady tray",
    accuracy,coverage:100,traySpilled:Number(spilled)};
}

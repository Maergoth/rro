import {randomInt} from "node:crypto";
import {ApiError,type Database} from "./types.js";

export function trayDirt(db:Database,shift:string){
  const place=db.prepare(`SELECT r.sanitation,COALESCE(soil.uses,0) AS uses FROM service_shifts s
    JOIN restaurants r ON s.restaurant_id=r.id LEFT JOIN station_soil soil
    ON soil.restaurant_id=r.id AND soil.station='pass' WHERE s.id=?`).get(shift);
  return Math.min(100,Math.max(0,Math.round(100-Number(place?.sanitation??100)+Number(place?.uses??0)*2)));
}

type Load={id:string,quantity:number,tomato:boolean,extra?:string,includeDrink:boolean,drink:string,name:string,side:string};
const encode=(x:number,y:number)=>Math.round(y)*1024+Math.round(x);

export function loadTray(meal:Load,dirty:number) {
  const small=!!meal.extra || meal.tomato;
  const weight=small?2:meal.id==="house"?3:meal.id==="special"?4:5;
  const weights=meal.quantity===2?[weight,Math.max(2,weight-1)]:[weight];
  const radii=weights.map(()=>70);
  const parts:{kind:"plate"|"drink",label:string,plate:number}[]=weights.map((_,i)=>({kind:"plate",label:meal.name,plate:i+1}));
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

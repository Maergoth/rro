import { createHash } from "node:crypto";
import { ApiError, type Database } from "./types.js";

// Dimensions are in half-metre grid cells. Every site has a street at the south edge.
export type Obstacle={id:string;kind:"Tree"|"Rock"|"Debris";x:number;z:number;span:number;costCents:number};
export interface Plot {
  id:string;area:string;name:string;width:number;height:number;form:number;function:number;priceCents:number;
  upkeepCents:number;structure:string;building:number[];marked:number;obstacles:Obstacle[];
}
export const starter:Plot={id:"crossroads",area:"Suburbs",name:"Crossroads Diner",width:32,height:40,form:5,function:5,
  priceCents:1000000,upkeepCents:2400,structure:"Furnished",building:[24,16],marked:2,obstacles:[]};
const districts=[
  {area:"City",names:["Market Street","Station Square","Old Pier Café"],width:28,height:36,price:15500,form:8,access:5,upkeep:56,clutter:2},
  {area:"Suburbs",names:["Orchard Road","Freight Yard","Crossroads Diner"],width:36,height:40,price:9900,form:5,access:8,upkeep:30,clutter:4},
  {area:"Rural",names:["Maple Field","Mill Road","Lakeside Inn"],width:48,height:48,price:5800,form:3,access:4,upkeep:12,clutter:7}
];

function quote(d:typeof districts[number],width:number,height:number,form:number,access:number,obstacles:Obstacle[],structure=0){
  const structureRate=d.area==="Rural"?3100:3900;
  return Math.max(320000,100*(d.price+((width-d.width)+(height-d.height))*155+structure*structureRate+
    (form-d.form+access-d.access)*450)-Math.round(obstacles.reduce((a,b)=>a+b.costCents,0)*.45));
}

// Appraise the current parcel as bare land. A furnished property's original
// price includes improvements that the owner may have since replaced.
export function landValueCents(plot:Plot|null,featuredPlot:number,lotScore:number){
  const d=districts.find(area=>area.area===plot?.area)??districts[Math.floor(featuredPlot/3)]!;
  const base=plot?quote(d,plot.width,plot.height,plot.form,plot.function,plot.obstacles):100*d.price;
  // Unvisited rivals have no saved parcel. Their address sets its type and value.
  return Math.round(base*(.8+.004*lotScore));
}

// A repeatable board per character. Reopening the screen cannot reroll the quotes.
// Store a copy at purchase so later balance changes leave the owner's site intact.
export function generatePlots(character:string):Plot[] {
  return districts.flatMap(d=>d.names.map((name,i)=>{
    const digest=createHash("sha256").update("rro-props-1/"+character+"/"+d.area+"/"+i).digest();
    let state=digest.readUInt32LE(0);
    const roll=(n:number)=>{state=(Math.imul(1664525,state)+1013904223)>>>0;return Math.floor(state/4294967296*n);};
    const width=d.width+roll(3)*4,height=d.height+roll(4)*2;
    const form=d.form+roll(4)-1,access=d.access+roll(4)-1;
    const building=i===0?[0,0]:i===1?[16+roll(4)*2,12+roll(3)*2]:[24,16];
    const marked=i;
    const obstacles:Obstacle[]=[];
    const n=d.clutter+roll(4);
    for(let k=0;k<120 && obstacles.length<n;k++){
      const kind=([["Debris","Debris","Rock","Tree"],["Tree","Rock","Debris","Tree"],["Tree","Tree","Rock","Debris"]][districts.indexOf(d)]![roll(4)]!) as Obstacle["kind"];
      const span=kind==="Tree"?2:kind==="Rock"?1.5:1.25;
      const x=1+roll(width-3)*.5,z=1+roll(height-3)*.5;
      if(i===0 && x<7 && z<7)continue; // Always leave a buildable first room.
      if(x-span/2<building[0]!*.5+.55 && z-span/2<building[1]!*.5+1.1)continue;
      if(x-span/2<marked*4 && z+span/2>height*.5-8.6)continue;
      if(obstacles.some(o=>Math.abs(o.x-x)<(span+o.span)/2+.25&&Math.abs(o.z-z)<(span+o.span)/2+.25))continue;
      const costCents=100*(({Tree:160,Rock:225,Debris:45})[kind]+10*roll(6));
      obstacles.push({id:"obstacle-"+obstacles.length,kind,x,z,span,costCents});
    }
    // Rural buildings keep a furnished opening within reach after the car and gear.
    // Even the largest, highest-stat inn costs at most $15,970 ($3,194 down) before clearing discounts.
    const priceCents=quote(d,width,height,form,access,obstacles,i);
    return {id:digest.toString("hex").slice(0,16),area:d.area,name,width,height,form,function:access,priceCents,
      upkeepCents:100*(d.upkeep+i*5+roll(6)),structure:["Vacant","Empty shell","Furnished"][i]!,building,marked,obstacles};
  }));
}

export const buildRate=1800;
export function property(db:Database,id:string):Plot {
  const row=db.prepare("SELECT site_json FROM restaurant_plots WHERE restaurant_id=?").get(id);
  if(row)return JSON.parse(String(row.site_json)) as Plot;
  const b=db.prepare("SELECT build_width,build_height FROM restaurants WHERE id=?").get(id);
  return {...starter,priceCents:0,upkeepCents:0,width:Math.max(32,Number(b?.build_width??0)+2),height:Math.max(40,Number(b?.build_height??0)+18)};
}

export function impact(plot:{form:number;function:number}){
  return {arrivalRate:1+(plot.form-5)*.06,access:plot.function-5,wear:1-(plot.function-5)*.075};
}

export function purchaseSpec(input:unknown,character:string){
  if(input===undefined)return starter;
  const site=generatePlots(character).find(p=>p.id===input);
  if(!site)throw new ApiError(400,"Unknown property.");
  return site;
}

export function debt(db:Database,id:string){
  return Number(db.prepare("SELECT debt_cents FROM restaurant_plots WHERE restaurant_id=?").get(id)?.debt_cents??0);
}

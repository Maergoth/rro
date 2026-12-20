import type {FurnitureDefinition} from "./types.js";

// Width includes the chairs. The two finishes for each shape use the same
// footprint and seat order so changing a finish never moves a diner.
export const diningSets:FurnitureDefinition[]=[];
for(const shape of ["round","square"]){
  for(let seats=2;seats<=8;seats++){
    const round=shape==="round",size=seats<4?3:seats<6?4:5;
    const costCents=(round?14000:9000)+seats*14500;
    diningSets.push({
      id:`table-${shape}-${seats}`,name:`${round?"Round":"Square"} table · ${seats} seats`,
      category:"Dining",style:round?"Heritage":"Modern",costCents,
      width:size,height:size,symbol:String(seats),tags:[],
      stats:{seats,ambience:round?3:2,comfort:round?1:2},
      durability:75,wearPerShift:.2,repairCostCents:Math.round(costCents*.22)
    });
  }
}
export const diningSetIds=new Set(diningSets.map(d=>d.id));
// Bar sections snap into the same two-cell-deep run as a well. Extra
// width at higher ranks would pull apart both the joints and the stools.
export const barModules:FurnitureDefinition[]=[1,2].map(seats=>({
  id:seats===1?"bar-seat":"bar-pair",name:seats===1?"Bar counter · one stool":"Bar counter · two stools",
  category:"Dining",style:"Heritage",costCents:seats===1?42000:68000,width:seats+1,height:2,
  symbol:String(seats),tags:["bar"],stats:{seats,ambience:2,comfort:1},
  durability:85,wearPerShift:.2,repairCostCents:seats===1?9200:14900
}));
export const barSections=new Set(barModules.map(d=>d.id));
// A two-stool module is still one purchased, movable piece of furniture.
// Keep the second place distinct for host reservations and interactions.
export const counterId=(id:string)=>id.endsWith("/2")?id.slice(0,-2):id;

// Collapse two stools for physical wear and FK integrity. Expand their
// individual numbers again for hosting, floor interactions and delivery.
export function expandStools(id:string,label:string,seats:number,second:boolean){
  const first=second?id+"/2":id;
  const [a,b]=label.split("+");
  return b?[{tableObjectId:first,label:a!,seats:1},{tableObjectId:second?id:id+"/2",label:b,seats:1}]:
    [{tableObjectId:first,label,seats}];
}
export const crewTables=new Set(["table-two","table-four","booth","banquette",...diningSetIds,...barSections]);

// In local east, south, west, north order. With two chairs along an
// edge the server stands between them. With one chair use the corners.
const squareEdges=[
  [0,1,0,1],[0,1,1,1],[1,1,1,1],[1,1,1,2],[1,2,1,2],[1,2,2,2],[2,2,2,2]
];

// The 5×5 dining sets reserve the full square for layout and service, but
// walkers only need to clear the tabletop and the chairs on each edge.
// Match dining_tables.gd in half-metre cells. A parked chair extends .54
// from the rim to its hip, .34 on the slide and .094 to the back. The
// wider of the two finishes spans .742, with paired hips at ±.51.
export function diningCollision(box:number[],id:string,rotation=0){
  if(id==="banquette" || id==="booth" || id==="banquette-section" || id.endsWith("-dining-booth")){
    // The long bench backs reach .66525 m from centre, past the default
    // .60 m stop. Double booths have their backs on local X instead.
    // Allow for both finishes and the wider rails at higher ranks. Keep
    // every pad below half a cell so a one-tile aisle stays traversable.
    const extraX=id==="banquette"?0:id==="reclaimed-dining-booth"?.2:.12;
    const extraY=id==="banquette" || id==="precision-dining-booth"?.26:.06;
    const [dx,dy]=rotation%180?[extraY,extraX]:[extraX,extraY];
    box[0]!-=dx;box[2]!+=dx;
    box[1]!-=dy;box[3]!+=dy;
    // A single additional value is the corner radius of a solid bench.
    box.push(.2);
    return;
  }
  if(!diningSetIds.has(id))return;
  const count=Number(id.slice(-1));
  if(count<6)return;
  const round=id.startsWith("table-round-");
  const radius=(round?[1.24,1.38,1.52]:[1.24,1.42,1.52])[count-6]!;
  // After the four original bounds: signed radius (negative for round),
  // chair back distance, then (outward unit vector, half width) per group.
  box.push(round?-radius:radius,radius+.98);
  const sides=round?count:4;
  for(let i=0;i<sides;i++){
    const seats=round?1:squareEdges[count-2]![i]!;
    const angle=rotation*Math.PI/180+(round?-Math.PI/2-i*2*Math.PI/count:i*Math.PI/2);
    box.push(+Math.cos(angle).toFixed(6),+Math.sin(angle).toFixed(6),seats===1?.371:.881);
  }
}

export function diningApproach(id:string,side:number,offset:number){
  const count=Number(id.slice(-1));
  if(id.startsWith("table-square-")){
    const chairs=squareEdges[count-2]![side];
    if(count<4)return !chairs;
    return chairs===2?offset<=.5:offset>=1;
  }
  if(id.startsWith("table-round-")){
    if(count===2)return side===0 || side===2;
    // The first chair faces south from the north edge. Prefer the gap
    // between the nearest two chairs on each side of the circle.
    const gap=(side+1)*count/4;
    return Number.isInteger(gap)?offset>=1:offset<=.5;
  }
  return true;
}

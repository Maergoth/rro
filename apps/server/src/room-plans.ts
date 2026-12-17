import type {ContentRegistry} from "./content.js";
import {venueBar,type VenueFormat} from "./npc-venues.js";

export type StarterObject=[definitionId:string,x:number,y:number,rotation:number];
type Position=[x:number,y:number,rotation:number];
type Plan={
  floor:string,wall:string,windows:"north"|"west"|"south"|null,
  objects:StarterObject[],
};

// All plans keep the street entrance, host, service doors, restroom and
// janitor dock in the same bays. Keep the original 15 fixture identities in
// order so a renovated NPC shop retains wear, fittings and table history.
type Seating=[two:Position,four:Position,two:Position,four:Position,booth:Position,
  four:Position,bench:Position,bench:Position];
type Line=[range:Position,prep:Position,pass:Position,dish:Position];
const line:Line=[[18,3,0],[20,5,0],[15,6,0],[20,11,90]];
const galley:Line=[[21,5,90],[17,10,180],[15,6,0],[15,12,0]];
const island:Line=[[18,6,0],[22,4,90],[15,9,180],[21,12,90]];
const backGrill:Line=[[18,11,180],[21,6,90],[15,6,0],[19,1,0]];

function room(floor:string,wall:string,windows:Plan["windows"],tables:Seating,
  [range,prep,pass,dish]:Line,bar:Position,plants:Position,...decor:StarterObject[]):Plan{
  return {floor,wall,windows,objects:[
    ["host-stand",0,2,0],["table-two",...tables[0]],["table-four",...tables[1]],["table-two",...tables[2]],
    ["service-station",...bar],["range",...range],["prep",...prep],["pass",...pass],
    ["dish-machine",...dish],["plants",...plants],["table-four",...tables[3]],["booth",...tables[4]],
    ["table-four",...tables[5]],["banquette",...tables[6]],["banquette",...tables[7]],...decor
  ]};
}

export const classic=room("sealed-concrete","painted-plaster",null,
  [[4,1,0],[9,1,0],[2,5,0],[9,5,0],[1,9,0],[9,9,0],[1,13,0],[8,13,0]],line,[15,10,0],[0,12,90]);

// Breakfast counter on the front window, long booths on the west wall
// and a row of movable four-tops across the back for larger families.
const counter=room("white-hex","subway-tile","west",
  [[5,5,0],[3,10,90],[10,5,0],[7,10,90],[4,1,0],[11,10,90],[0,4,270],[0,10,270]],
  galley,[10,1,0],[6,15,0],["espresso",10,0,0],["dry-storage-rack",20,15,180]);

// Long sight line through the bar to the back windows and a garden booth.
const harbor=room("oak-plank","painted-plaster","south",
  [[5,1,0],[1,9,0],[10,1,0],[5,9,0],[2,5,0],[9,9,0],[1,13,0],[8,13,0]],
  island,[10,4,0],[0,4,270],["large-planter",7,4,0],["dry-storage-rack",15,15,180]);

// A central spine of tables divides the fast lunch aisle from booth seating.
const market=room("commercial-vinyl","exposed-brick","north",
  [[10,5,0],[5,5,0],[10,9,0],[5,9,0],[0,9,270],[5,13,0],[4,1,0],[9,13,0]],
  backGrill,[10,1,0],[0,5,270],["oak-partition",3,8,90],["recycling",22,15,180]);

// Two alcoves flank an open service lane. The bar stays behind the pass.
const supper=room("walnut-plank","oak-panel","west",
  [[1,5,0],[6,1,0],[1,9,0],[6,5,0],[3,13,0],[6,9,0],[11,0,90],[11,10,90]],
  island,[15,12,0],[8,15,0],["oak-partition",4,5,90],["oak-partition",4,9,90]);

// Window booth, quick two-tops by the entrance and a rear coffee bar.
const bakery=room("pattern-cement","oak-panel","north",
  [[4,5,0],[4,9,0],[8,5,0],[8,9,0],[5,1,0],[4,13,0],[0,5,270],[8,13,0]],
  galley,[0,12,270],[10,0,0],["espresso",0,14,270],["large-planter",11,4,0]);

export function legacyRoomPlan(concept:string,style:string):Plan{
  if(/café|cafe|bakery|brunch/i.test(concept))return bakery;
  if(/noodle|lunch|market|pub/i.test(concept))return market;
  if(/grill|seafood|coastal|pacific|gulf/i.test(concept))return harbor;
  if(/diner|counter|breakfast/i.test(concept))return counter;
  if(/tasting|supper|seasonal|small plates/i.test(concept))return supper;
  switch(style){
    case "Modern":return supper;
    case "Diner":return counter;
    case "Natural":return harbor;
    case "Industrial":return market;
    default:return classic;
  }
}

// Keep v3 placements above for exact save matching. A new kitchen replaces
// only specific station positions. Existing IDs, finishes and wear survive.
// The northern service door feeds cold and dry storage. Dirty returns take
// the southern lane to the machine and sink, away from the hot line.
type Kitchen={
  range:Position;prep:Position;pass:Position;dish:Position;drinks:Position;
  move?:Record<number,Position>;
};
const kitchens=new Map<Plan,Kitchen>([
  // Two facing work surfaces. The server approaches the pass from the south.
  [classic,{range:[18,8,180],prep:[18,4,0],pass:[16,6,180],dish:[15,14,180],drinks:[12,3,90]}],
  // L-shaped line. Leave an aisle behind the machine to reach the back corner.
  [counter,{range:[22,6,90],prep:[19,4,0],pass:[17,6,270],dish:[14,10,270],drinks:[10,0,0],
    move:{15:[8,0,0]}}],
  // A free-standing grill and a prep station on the receiving side.
  [harbor,{range:[18,8,180],prep:[22,4,90],pass:[17,5,270],dish:[15,14,180],drinks:[10,4,0]}],
  // Three sides around the cooks, open to the perimeter on the right.
  [market,{range:[19,8,180],prep:[19,4,0],pass:[17,5,270],dish:[15,14,180],drinks:[10,1,0]}],
  [supper,{range:[22,5,90],prep:[18,4,0],pass:[17,6,270],dish:[15,14,180],drinks:[9,1,0]}],
  // Coffee and glassware share one counter in the dining room.
  [bakery,{range:[19,7,180],prep:[18,4,0],pass:[16,6,180],dish:[14,10,270],drinks:[11,0,0],
    move:{9:[6,0,0],15:[9,0,0]}}],
]);

export function roomPlan(concept:string,style:string,format?:VenueFormat,previous=false,priorBar=false):Plan{
  const original=legacyRoomPlan(concept,style);
  if(format)return diningHall(original,format,false,previous,priorBar);
  const k=kitchens.get(original)!;
  const positions:Record<string,Position>={range:k.range,prep:k.prep,pass:k.pass,"dish-machine":k.dish,
    "service-station":k.drinks,"dry-storage-rack":[21,0,0]};
  const objects=original.objects.map<StarterObject>((item,i)=>{
    const pos=k.move?.[i]??positions[item[0]];
    // Keep folded napkins and towels beside the drinks station.
    return pos?[item[0]==="espresso" && !previous?"linen-storage":item[0],...pos]:item;
  });
  if(!objects.some(o=>o[0]==="dry-storage-rack"))objects.push(["dry-storage-rack",21,0,0]);
  objects.push(["three-comp-sink",k.dish[2]===270?16:18,14,180]);
  // Even the compact classic NPC dining room has a street-facing window.
  return {...original,windows:original.windows??"north",objects};
}

// Recognize only the original large NPC plan when renovating existing saves.
function originalHallStations(format:VenueFormat){
  const {width:w,height:h,split:s,scale}=format;
  const grand=scale==="flagship",large=scale!=="district";
  const objects:StarterObject[]=[
    ["host-stand",0,2,0],["table-two",6,1,0],["table-two",10,1,0],["plants",3,0,0],
    ["service-station",s-4,1,0],["espresso",s-7,1,0],
    ["range",s+6,9,180],["prep",s+6,5,0],["pass",s+3,6,270],["bain-marie",s+3,10,270],
    ["dish-machine-high-temp",s+1,17,180],["three-comp-sink",s+6,17,180],
    ["dry-storage-rack",w-3,0,0],["walkin-rack",w-8,0,0],
    ["plancha-commercial",s+10,9,180],["prep-table-refrigerated",s+10,4,0],
    ["glass-rack-system",s+1,20,0],["chemical-cabinet",s+4,20,0],
    ["linen-storage",s+7,20,0],["large-planter",s-10,1,0],
    ["oak-partition",1,h-1,0],["oak-partition",s-4,h-1,0],
    ["convection-oven",w-3,13,90],["office-desk",w-4,h-2,180],["manager-console",w-8,h-2,180],
    ["water-station",s+1,h-6,270],["mop-sink",s+1,h-2,180],
    ["recycling",s+4,h-1,180],["dry-storage-rack",w-3,h-8,90],
  ];
  if(large)objects.push(
    ["six-burner-range",s+6,h-10,180],["prep-table-refrigerated",s+6,h-15,0],
    ["pass",s+3,h-13,270],["service-station",s+1,h-9,270],
    ["prep",w-5,h-12,90],["walkin-rack",w-3,8,90],
    ["linen-storage",s+12,h-3,180],["three-comp-sink",w-7,18,180],
    ["water-station",14,1,0],["large-planter",17,1,0]
  );
  if(grand)objects.push(
    ["six-burner-range",s+15,8,180],["prep-table-refrigerated",s+15,4,0],
    ["plancha-commercial",s+11,h-9,180],["prep",s+11,h-14,0],
    ["expo-pass-heated",s+13,13,180],["convection-oven",w-3,h-18,90],
    ["dry-storage-rack",w-4,23,90],["dry-storage-rack",w-9,23,90],
    ["prep-table-refrigerated",s+12,22,0],["three-comp-sink",s+12,26,180],
    ["water-station",23,1,0],["plants",26,1,0]
  );
  return objects;
}

// The receiving doors open into a two-tile aisle. Dry goods line the outside
// wall opposite the walk-in. Each cook works between prep and the hot line,
// with the pass at the end so runners stay out of that working aisle.
function hallStations({width:w,height:h,split:s,scale,cuisine}:VenueFormat,priorBar:boolean){
  const grand=scale==="flagship",large=scale!=="district";
  const objects:StarterObject[]=[
    ["host-stand",0,2,0],["table-two",6,1,0],["table-two",10,1,0],["plants",3,0,0],
    ["service-station",s-4,1,0],["service-station",s,h-7,270],
    ["range",s+6,9,180],["prep",s+6,5,0],["pass",s+3,6,270],["bain-marie",s+3,9,270],
    ["dry-storage-rack",w-3,0,0],["dry-storage-rack",w-6,0,0],["walkin-rack",w-9,0,0],
    ["large-planter",s-10,1,0],["oak-partition",1,h-1,0],["oak-partition",s-4,h-1,0],
    // Dirty returns use a separate crossover and drain into one wash line.
    ["dish-machine-high-temp",s+1,17,180],["three-comp-sink",s+5,17,180],
    ["glass-rack-system",s+1,20,0],["linen-storage",s+3,20,0],
    ["mop-sink",s+1,h-2,180],["chemical-cabinet",s+3,h-1,180],["recycling",s+5,h-1,180],
    ["office-desk",w-4,h-2,180],["manager-console",w-8,h-2,180],
  ];
  if(grand)objects.push(
    ["prep-table-refrigerated",s+9,4,0],["plancha-commercial",s+9,9,180],["convection-oven",s+12,9,180],
    ["dry-storage-rack",w-15,0,0],["dry-storage-rack",s+23,18,90],
    // A second galley alongside the central wash room serves the center section.
    ["expo-pass-heated",s+11,19,270],["prep-table-refrigerated",s+15,17,0],["prep",s+19,18,0],
    ["six-burner-range",s+15,22,180],["three-comp-sink",s+19,22,180],
    ["prep-table-refrigerated",s+13,h-15,0],["plancha-commercial",s+10,h-10,180],
    ["convection-oven",s+13,h-10,180],["three-comp-sink",s+16,h-10,180],
    ["plants",26,1,0]
  );
  else {
    // The smaller receiving bays leave room for a short return on the line.
    const y=large?10:9;
    objects.push(["plancha-commercial",s+9,y,0],["convection-oven",s+12,y,0],
      ["prep-table-refrigerated",s+10,y+4,180]);
  }
  if(large)objects.push(
    ["walkin-rack",w-12,0,0],["linen-storage",s+5,20,0],["large-planter",17,1,0],
    ["six-burner-range",s+6,h-10,180],["prep-table-refrigerated",s+6,h-15,0],
    ["pass",s+3,h-13,270],["prep",s+10,h-14,0]
  );
  if(scale==="hall")objects.push(["three-comp-sink",s+10,h-10,180]);
  // A north-side back bar beside the front service aisle. The bartender
  // faces the dining room, servers collect from the south edge of the rail.
  if(venueBar(cuisine)){
    const x=grand?21:large?13:16;
    objects.push(["bar-well",x,2,180]);
    if(!priorBar){
      // Trade a two-top for two stools without adding covers to the rush.
      // Keep the north aisle clear for staff and the south aisle for guests.
      const two=objects.findIndex(([sku,px])=>sku==="table-two" && px===10);
      objects[two]=["bar-pair",x-3,2,180];
      const planter=objects.find(([sku,px])=>sku==="large-planter" && (px===x-4 || px===x-2));
      if(planter)planter[1]=grand?15:10;
    }
  }
  return objects;
}

export function previousHall(format:VenueFormat){
  return diningHall(classic,format,true).objects;
}

function diningHall(original:Plan,format:VenueFormat,previous=false,priorSeating=previous,priorBar=false):Plan{
  const {scale,cuisine}=format;
  const grand=scale==="flagship",large=scale!=="district";
  const columns=grand?[1,8,15,21,27,34]:large?[1,7,13,19,25]:[0,6,12,18];
  const rows=grand?8:large?7:5;
  const objects=previous?originalHallStations(format):hallStations(format,priorBar);
  // Open ends on the long benches. Keep two adjoining columns movable
  // for large parties and leave continuous aisles for runners and hosts.
  const stagger=["garden","supper","pub"].includes(cuisine);
  for(let row=0;row<rows;row++){
    const y=5+5*row;
    for(const [i,x] of columns.entries()){
      const fixed=i===0 || i===columns.length-1 || (large && i===1) || (grand && i===4);
      if(fixed){
        // Exchange pairs of six-seat benches for a large party table and
        // a smaller companion table. Leave the joinable center aisle alone.
        if(!priorSeating && i>0 && (row===1 || row===3)){
          const shape=i===1 || (!large && stagger)?"square":"round";
          const seats=grand && i===4?(row===1?7:5):(row===1?8:4);
          objects.push([`table-${shape}-${seats}`,x,y-1,0]);
          continue;
        }
        const booth=row===0 && (i===0 || (grand && i===1));
        objects.push([booth?"booth":"banquette",x,y+(stagger && i===0 && row<rows-1?1:0),0]);
      }else objects.push(["table-four",x,y,0]);
    }
  }
  return {...original,windows:original.windows??"south",objects};
}

// Appraise a dormant restaurant without writing any layout rows.
export function defaultFurnishings(reg:ContentRegistry,plan:Plan=classic){
  return plan.objects.reduce((sum,[id])=>sum+(reg.furnitureById.get(id)?.costCents??0),0);
}

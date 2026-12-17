import {newId} from "./database.js";
import {ApiError} from "./types.js";
import {homeSurfaces as surfaces,homeWallStyles as styles} from "./finishes.js";

type Stat="stamina"|"dexterity"|"intellect"|"charisma"|"luck";
function item(id:string,name:string,width:number,height:number,dollars:number,stat:Stat,bonus:number){
  return {id,name,width,height,priceCents:dollars*100,category:id,stat,bonus};
}

export const games=[
  item("pool-table","Billiards · nine-ball",5,3,1450,"dexterity",.5),
  item("dart-board","Darts · 301",2,1,170,"dexterity",.2),
  item("pinball","Pinball machine",2,3,2200,"luck",.5)
];
export const storageLimit=200;
export const furnishings=[
  item("bed","Linen bed",3,4,280,"stamina",0.4),
  item("sofa","Lounge sofa",4,2,260,"charisma",0.3),
  item("wardrobe","Oak wardrobe",2,1,190,"charisma",0.2),
  item("bookcase","Library shelves",2,1,155,"intellect",0.2),
  item("coffee-table","Coffee table",2,1,85,"luck",0.1),
  item("nightstand","Nightstand",1,1,65,"intellect",0.1),
  item("armchair","Reading chair",2,2,150,"intellect",0.2),
  item("floor-lamp","Floor lamp",1,1,75,"dexterity",0.1),
  item("dresser","Chest of drawers",2,1,145,"dexterity",0.2),
  item("fridge","Refrigerator",2,2,350,"stamina",0.3),
  item("tv","Media console",3,1,295,"luck",0.2),
  item("desk","Writing desk",3,2,225,"intellect",0.3),
  item("table-two","Breakfast table",2,2,120,"charisma",0.2),
  item("chair","Dining chair",1,1,50,"stamina",0.1),
  item("plants","Herb garden",3,1,90,"luck",0.1),
  item("range","Home range",3,2,380,"dexterity",0.4),
  item("sink","Kitchen sink",2,2,160,"dexterity",0.2),
  item("toilet","Porcelain toilet",1,2,110,"stamina",0.1),
  item("shower","Rain shower",2,2,240,"charisma",0.3),
  item("washer","Laundry machine",2,2,285,"dexterity",0.3),
  ...games
];
const catalog=new Map(furnishings.map(def=>[def.id,def]));
export type OwnedItem={id:string;definitionId:string};
type Placement=OwnedItem & {x:number;y:number;rotation:number};
type Wall={x:number;y:number;edge:string;openingType:string;wallStyleId:string};
type Cell={x:number;y:number;surfaceId:string;roomTag:string;walkable:true};
type Footprint={width:number;height:number;objectLimit:number;bonusSlots:number;floorCount?:number};
type FloorPlan={width:number;height:number;walls:Wall[];cells:Cell[];objects:Placement[]};
type Stairs={x:number;y:number;width:number;height:number};
export type HomeLayout=FloorPlan & {stairs?:Stairs;upperFloors?:FloorPlan[]};

export function homeFloors(plan:HomeLayout):FloorPlan[]{
  return [plan,...(plan.upperFloors??[])];
}

function frontOpening(x:number,width:number){
  const inset=width<14?1:width<22?2:3;
  const distance=Math.min(x,width-1-x);
  return distance>=inset&&distance<inset+(width>=22?3:2)?"window":"solid";
}

// Older family homes have an uninterrupted solid wall on either side
// of the door. Residents can't build here. Update just that fixed template
// on read, keeping saved furniture, leases and owner-built walls intact.
export function readHomePlan(json:string,tenure:unknown):HomeLayout{
  const plan=JSON.parse(json) as HomeLayout;
  if(tenure==="family"){
    for(const w of plan.walls){
      if(w.edge==="south"&&w.y===plan.height-1&&w.openingType==="solid"){
        w.openingType=frontOpening(w.x,plan.width);
      }
    }
  }
  return plan;
}

export function homePlan(spec:Footprint & {id:string}):HomeLayout {
  const ground=floorPlan(spec,false);
  if(!spec.floorCount||spec.floorCount<=1)return ground;
  const stairs={x:Math.floor(spec.width/2)+1,y:spec.height-5,width:2,height:3};
  return {...ground,stairs,upperFloors:Array.from({length:spec.floorCount-1},()=>floorPlan(spec,true))};
}

function floorPlan({id,width,height}:Footprint & {id:string},upper:boolean):FloorPlan {
  const walls:Wall[]=[],cells:Cell[]=[];
  const entry=Math.floor(width/2),cut=Math.floor(width*.57),depth=Math.floor(height*.54);
  const loft=id==="loft",open=loft||id==="studio"||id==="plot";
  const bathWidth=id==="studio"?3:loft?4:id==="townhouse"?5:id==="estate"?6:0;
  const bathDepth=id==="estate"?6:4;
  function wall(x:number,y:number,edge:string,openingType:string,wallStyleId=loft?"exposed-brick":"painted-plaster"){
    walls.push({x,y,edge,openingType,wallStyleId});
  }
  for(let y=0;y<height;y++){
    wall(0,y,"west",y%7===3?"window":"solid");
    wall(width-1,y,"east",y%7===3?"window":"solid");
    for(let x=0;x<width;x++){
      const kitchen=!upper && !open && x>=cut && y<depth;
      const wood=id==="estate"||loft?"walnut-plank":"oak-plank";
      const bath=x>=width-bathWidth && y<bathDepth;
      cells.push({x,y,roomTag:"home",surfaceId:bath?"white-hex":kitchen?"terrazzo":wood,walkable:true});
      if(!y)wall(x,y,"north",x%6===2||x%6===3?"window":"solid");
      if(y===height-1)wall(x,y,"south",x===entry?(upper?"window":"door"):frontOpening(x,width));
    }
    if(!open && y<depth)wall(cut-1,y,"east","solid");
  }
  if(!open){
    for(let x=0;x<width;x++){
      wall(x,depth-1,"south",x===Math.floor(cut/2)||x===cut+3?"door":"solid");
    }
  }
  if(bathWidth){
    for(let y=0;y<bathDepth;y++)wall(width-bathWidth-1,y,"east","solid","subway-tile");
    for(let x=width-bathWidth;x<width;x++)wall(x,bathDepth-1,"south",
      x===width-Math.ceil(bathWidth/2)?"door":"solid","subway-tile");
  }
  // Leave the centre of the entry hall open. The townhouse has a study
  // off the hall and the estate has a second suite on the opposite side.
  if(id==="estate"||id==="townhouse"){
    for(let y=depth;y<height;y++){
      wall(entry-4,y,"east",y===height-4?"door":"solid","oak-panel");
      if(id==="estate")wall(entry+3,y,"east",y===height-4?"door":"solid","oak-panel");
    }
  }
  return {width,height,cells,walls,objects:[]};
}

function valid(ok:unknown,message:string):asserts ok{
  if(!ok)throw new ApiError(400,message);
}
function record(raw:unknown):Record<string,unknown>{
  valid(raw && typeof raw==="object" && !Array.isArray(raw),"Invalid floor plan.");
  return raw as Record<string,unknown>;
}
function at(raw:unknown,width:number,height:number){
  const {x,y}=record(raw);
  valid(typeof x==="number"&&typeof y==="number"&&Number.isInteger(x)&&Number.isInteger(y)
    &&x>=0&&y>=0&&x<width&&y<height,"Keep everything inside your home.");
  return {x,y};
}

function partitions(raw:unknown,prior:FloorPlan,renting:boolean,upper:boolean,stairs?:Stairs){
  const {width,height}=prior;
  valid(Array.isArray(raw)&&raw.length<=2*width*height+width+height,"Invalid wall count.");
  const walls:Wall[]=[],seen=new Set<string>(),doors=new Set<number>(),cuts=new Set<number>();
  const key=(w:Wall)=>[w.x,w.y,w.edge].join("/");
  const original=new Map(prior.walls.map(w=>[key(w),w]));
  const entrance=upper?(stairs!.y+stairs!.height-1)*width+stairs!.x:(height-1)*width+Math.floor(width/2);
  let exterior=0;
  for(const line of raw){
    const {x,y}=at(line,width,height);
    const {edge,openingType,wallStyleId}=record(line);
    valid(typeof edge==="string" && ["east","south","west","north"].includes(edge)
      && typeof openingType==="string" && typeof wallStyleId==="string" && styles.has(wallStyleId),"Unknown wall.");
    const w={x,y,edge,openingType,wallStyleId},id=key(w);
    valid(!seen.has(id),"Two walls share an edge.");
    seen.add(id);
    const before=original.get(id);
    valid(!renting || (before && before.wallStyleId===wallStyleId && before.openingType===openingType),"Rental walls cannot be changed.");
    const index=y*width+x;
    const outer=edge==="east"?x===width-1:edge==="south"?y===height-1:edge==="west"?x===0:y===0;
    if(outer){
      exterior++;
      const entry=!upper && index===entrance && edge==="south";
      valid(entry ? openingType==="door" : openingType==="solid"||openingType==="window","Keep the front door and exterior intact.");
      if(entry)doors.add(index);
    }else{
      valid((edge==="east"||edge==="south")&&(openingType==="solid"||openingType==="door"),"Use a partition or door between rooms.");
      const across=edge==="east"?1:width;
      cuts.add(2*index+Number(edge==="south"));
      if(openingType==="door"){doors.add(index);doors.add(index+across);}
    }
    walls.push(w);
  }
  valid(exterior===2*(width+height),"The exterior must be enclosed.");
  valid(!renting || walls.length===original.size,"Rental walls cannot be removed.");
  const steps=new Set<number>();
  if(stairs){
    for(let dy=0;dy<stairs.height;dy++)for(let dx=0;dx<stairs.width;dx++){
      const index=(stairs.y+dy)*width+stairs.x+dx;
      valid(!(dx&&cuts.has(2*(index-1))||dy&&cuts.has(2*(index-width)+1)),"Keep walls out of the stairwell.");
      if(dy===stairs.height-1)doors.add(index);
      else{
        valid(!doors.has(index),"Keep doors away from the stairs.");
        steps.add(index);
      }
    }
  }
  return {walls,doors,cuts,entrance,steps};
}

// Flood from the front door with furniture in place. Small unused gaps behind
// furniture are fine, but every doorway must connect to the entry and each
// structural room must be reachable, even when it has no furniture yet.
function checkAccess(width:number,height:number,entrance:number,walls:Wall[],doors:Set<number>,occupied:Set<number>){
  const solid=new Set<number>();
  for(const w of walls)if(w.openingType==="solid"&&(w.edge==="south"||w.edge==="east"))
    solid.add(2*(w.y*width+w.x)+Number(w.edge==="south"));
  const reachable=(blocked:Set<number>)=>{
    const seen=new Set([entrance]);
    for(const n of seen){
      const step=(next:number,edge:number)=>{if(!blocked.has(next)&&!solid.has(edge))seen.add(next);};
      if(n%width)step(n-1,2*(n-1));
      if(n%width<width-1)step(n+1,2*n);
      if(n>=width)step(n-width,2*(n-width)+1);
      if(n+width<width*height)step(n+width,2*n+1);
    }
    return seen;
  };
  valid(reachable(new Set()).size===width*height,"Add a door to each enclosed room.");
  const open=reachable(occupied);
  valid([...doors].every(n=>open.has(n)),"Leave a path from the front door to each room.");
}

export function prepareHome(spec:Footprint,prior:HomeLayout,inventory:OwnedItem[],renting:boolean,input:unknown){
  const {width,height}=spec;
  const raw=record(input);
  const floors=homeFloors(prior);
  // Existing one-storey homes keep their custom walls and furniture. Only
  // the server's purchased layout controls the number and location of levels.
  const stairs=prior.stairs;
  if(raw.stairs!==undefined){
    const proposed=record(raw.stairs);
    valid(stairs&&proposed.x===stairs.x&&proposed.y===stairs.y&&proposed.width===stairs.width&&proposed.height===stairs.height,
      "The staircase cannot be moved.");
  }
  const upper=raw.upperFloors===undefined?prior.upperFloors??[]:raw.upperFloors;
  valid(Array.isArray(upper)&&upper.length===floors.length-1,"Keep all the floors of this home.");
  const owned=new Map([...inventory,...floors.flatMap(f=>f.objects)].map(o=>[o.id,o.definitionId]));
  const used=new Set<string>(),counts=new Map<string,number>(),bonuses:Record<string,number>={};
  let cost=0;
  const [ground,...upperFloors]=floors.map((before,index)=>prepareFloor(before,index?record(upper[index-1]):raw,index>0));
  valid(owned.size+used.size<=storageLimit,"Sell a stored piece before buying more furniture.");
  const layout:HomeLayout=stairs?{...ground!,stairs,upperFloors}:ground!;
  return {layout,cost,bonuses,storage:Array.from(owned,([id,definitionId])=>({id,definitionId}))};

  function prepareFloor(before:FloorPlan,raw:Record<string,unknown>,upstairs:boolean):FloorPlan{
    if(upstairs)valid(raw.upperFloors===undefined&&raw.stairs===undefined,"Choose an existing floor.");
    valid(Array.isArray(raw.cells)&&raw.cells.length===width*height,"Provide a complete floor.");
    const cells:Cell[]=[],tiles=new Set<number>();
    for(const tile of raw.cells){
      const {x,y}=at(tile,width,height),index=y*width+x;
      const {surfaceId}=record(tile);
      valid(!tiles.has(index)&&typeof surfaceId==="string"&&surfaces.has(surfaceId),"Invalid or repeated floor tile.");
      tiles.add(index);
      cells[index]={x,y,surfaceId,walkable:true,roomTag:"home"};
    }
    const {walls,doors,cuts,entrance,steps}=partitions(raw.walls,before,renting,upstairs,stairs);
    valid(Array.isArray(raw.objects)&&raw.objects.length+used.size<=spec.objectLimit,"This home holds up to "+spec.objectLimit+" pieces.");
    const occupied=new Set<number>(steps),objects:Placement[]=[];
    for(const entry of raw.objects){
      const {x,y}=at(entry,width,height);
      const {id,definitionId,rotation}=record(entry);
      valid(typeof id==="string" && id.length>0 && id.length<=96 && !used.has(id),"Invalid or duplicate piece.");
      used.add(id);
      const def=typeof definitionId==="string"?catalog.get(definitionId):undefined;
      valid(def && typeof rotation==="number" && [0,90,180,270].includes(rotation),"Choose a valid piece and quarter turn.");
      const buy=id.startsWith("new-");
      if(buy)cost+=def.priceCents;
      else{
        valid(owned.get(id)===def.id,"That piece is not in your collection.");
        owned.delete(id);
      }
      const turned=rotation===90||rotation===270;
      const w=turned?def.height:def.width,h=turned?def.width:def.height;
      valid(x+w<=width&&y+h<=height,"Keep the whole piece inside your home.");
      for(let dy=0;dy<h;dy++)for(let dx=0;dx<w;dx++){
        const index=(y+dy)*width+x+dx;
        valid(!steps.has(index),"Keep the staircase clear.");
        valid(!occupied.has(index),"Furniture cannot overlap.");
        valid(!doors.has(index),"Keep both sides of each door clear.");
        valid(!(dx&&cuts.has(2*(index-1)) || dy&&cuts.has(2*(index-width)+1)),"Furniture cannot cross a wall.");
        occupied.add(index);
      }
      objects.push({id:buy?newId("piece"):id,definitionId:def.id,x,y,rotation});
      const count=(counts.get(def.category)??0)+1;
      counts.set(def.category,count);
      if(count<=spec.bonusSlots)bonuses[def.stat]=Math.round(((bonuses[def.stat]??0)+def.bonus)*10)/10;
    }
    checkAccess(width,height,entrance,walls,doors,occupied);
    return {width,height,cells,walls,objects};
  }
}

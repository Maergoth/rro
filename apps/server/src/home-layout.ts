import {newId} from "./database.js";
import {crossesWall,dimensions,fits,markWall,wallSpan} from "./construction-geometry.js";
import {lounge} from "./collection-lounge.js";
import {kitchen} from "./collection-kitchen.js";
import {decor} from "./collection-decor.js";
import {appliance} from "./collection-appliance.js";
import {arcade} from "./collection-arcade.js";
import {bathroom} from "./collection-bathroom.js";
import {tub} from "./collection-tub.js";
import {interior} from "./collection-interior.js";
import {ApiError} from "./types.js";
import {homeSurfaces as surfaces,homeWallStyles as styles,floorFinishes,wallFinishes} from "./finishes.js";

// A residential shell is paid for at purchase. Use the material price
// ranking from the shared palette, with five residential finish tiers.
function tilePrice(costCents:number){
  return 100*Math.max(1,Math.min(5,Math.round(costCents/2000)));
}
export const construction={
  maxFloors:20,stairsCents:25000,
  floors:{...Object.fromEntries(floorFinishes.filter(s=>surfaces.has(s.id)).map(s=>[s.id,tilePrice(s.costCents)])),
    "oak-plank":200,"walnut-plank":300,"white-hex":100,"slate-tile":200,"terrazzo":300,"pattern-cement":200} as Record<string,number>,
  walls:{...Object.fromEntries(wallFinishes.map(s=>[s.id,s.costCents])),
    "painted-plaster":3000,"exposed-brick":4600,"oak-panel":5200,"subway-tile":4200} as Record<string,number>,
  openings:{solid:0,door:6500,window:8800} as Record<string,number>,
  framingCents:0 // Older builders also read this field when quoting bare cells.
};

type Stat="stamina"|"dexterity"|"intellect"|"charisma"|"luck";
export const auctionSets=["royale","glacier","solstice"] as const;
const grades:Record<string,string>={
  harbor:"green",orchard:"green",metro:"blue",foundry:"blue",sakura:"blue",
  royale:"purple",glacier:"purple",solstice:"purple"
};
function grade(dollars:number){
  return dollars>=275?"blue":dollars>=100?"green":"gray";
}
type Design=readonly [string,string,number,number,number,Stat,number,string,string,string,string,("green"|"blue"|"purple"|"orange")?];
function series(family:string,rows:readonly Design[]){
  return rows.map(([id,name,width,height,dollars,stat,bonus,department,category,action,collection,tier])=>{
    const rarity=tier??grades[collection]??grade(dollars);
    return {id,name,width,height,priceCents:dollars*100,stat,bonus,department,category,action,collection,
      family,rarity,auctionOnly:rarity==="purple",rewardOnly:rarity==="orange",carpet:category==="carpet",
      ...(family==="appliance"&&id.startsWith("mini-")?{compact:true}:{})};
  });
}
function item(id:string,name:string,width:number,height:number,dollars:number,stat:Stat,bonus:number){
  return {id,name,width,height,priceCents:dollars*100,category:id,stat,bonus};
}

export const games=[
  item("pool-table","Billiards · 8 & 9 ball",5,3,1450,"dexterity",.5),
  item("dart-board","Darts · 301",2,1,170,"dexterity",.2),
  item("pinball","Pinball machine",2,3,2200,"luck",.5)
];
// One collection per character. Placing, storing and moving home transfer
// existing pieces within this allowance. Each type has its own bonus cap.
export const storageLimit=1_000;
const departments:Record<string,string[]>={
  "Living":["sofa","coffee-table","armchair","floor-lamp","tv"],
  "Bedroom":["bed","wardrobe","nightstand","dresser"],
  "Kitchen":["fridge","range","sink","counter","counter-sink","island","table-two","chair"],
  "Study":["desk","bookcase","plants"],
  "Bath & laundry":["toilet","shower","washer","vanity"],
  "Carpets":["rug","runner","kilim"],
  "Games":games.map(g=>g.id)
};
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
  item("counter","Maple countertop",2,1,115,"dexterity",0.1),
  item("counter-sink","Maple sink counter",2,1,225,"dexterity",0.2),
  item("island","Butcher block island",3,2,285,"stamina",0.2),
  item("vanity","Marble vanity",2,1,245,"charisma",0.2),
  item("rug","Indigo medallion carpet",4,3,135,"charisma",0.1),
  item("runner","Saffron hall runner",1,4,80,"luck",0.1),
  item("kilim","Ember kilim",5,4,185,"stamina",0.2),
  item("toilet","Porcelain toilet",1,2,110,"stamina",0.1),
  item("shower","Rain shower",2,2,240,"charisma",0.3),
  item("washer","Laundry machine",2,2,285,"dexterity",0.3),
  ...games
].map(def=>{
  const department=Object.keys(departments).find(key=>departments[key]!.includes(def.id))!;
  const carpet=department==="Carpets";
  return {...def,department,carpet,category:carpet?"carpet":def.category,action:"",family:"",collection:"",
    rarity:def.id==="range"?"green":grade(def.priceCents/100),auctionOnly:false,rewardOnly:false};
}).concat(series("lounge",lounge),series("kitchen",kitchen),series("decor",decor),
  series("appliance",appliance),series("interior",interior),
  series("arcade",arcade),series("bathroom",bathroom),series("tub",tub));
export const furnitureById=new Map(furnishings.map(def=>[def.id,def]));
export function saleValue(definitionId:string){
  const def=furnitureById.get(definitionId);
  if(!def)throw new ApiError(409,"That piece is no longer available.");
  if(def.rewardOnly)throw new ApiError(403,"Legendary shift rewards stay with the character who earned them.");
  return Math.floor(def.priceCents/2);
}
export type OwnedItem={id:string;definitionId:string};
type Placement=OwnedItem & {x:number;y:number;rotation:number};
type Switch={x:number;y:number;edge:string};
type Wall=Switch & {openingType:string;wallStyleId:string};
type Cell={x:number;y:number;surfaceId:string;roomTag:string;walkable:true;unfinished?:true};
type Footprint={width:number;height:number;objectLimit:number;bonusSlots:number;floorCount?:number;parcelShape?:unknown};
type Garage={x:number;y:number;width?:number;depth?:number};
type FloorPlan={width:number;height:number;walls:Wall[];cells:Cell[];sparse?:true;objects:Placement[];switches?:Switch[];buildSite?:true;garage?:Garage};
type Stairs={x:number;y:number;width:number;height:number};
export type HomeLayout=FloorPlan & {stairs?:Stairs;upperFloors?:FloorPlan[]};

export function homeFloors(plan:HomeLayout):FloorPlan[]{
  return [plan,...(plan.upperFloors??[])];
}

// Convert the paid house, including its fittings, into ordinary editable
// walls on a single parcel. Never accept dimensions or item IDs from a client.
export function openParcel(plan:HomeLayout,parcel:Pick<Footprint,"width"|"height">,front?:number,across=0){
  const width=Math.max(plan.width,parcel.width),height=Math.max(plan.height,parcel.height);
  const dx=Math.max(0,Math.min(width-plan.width,Math.floor(width/2)-Math.floor(plan.width/2)+across));
  const dy=front===undefined?Math.floor((height-plan.height)/2):Math.max(0,Math.min(height,front)-plan.height);
  const shift=<T extends {x:number;y:number}>(item:T)=>({...item,x:item.x+dx,y:item.y+dy});
  const edge=<T extends Switch>(item:T)=>{
    const w=shift(item);
    if(w.edge==="north"&&w.y>0){w.y--;w.edge="south";}
    if(w.edge==="west"&&w.x>0){w.x--;w.edge="east";}
    return w;
  };
  const [ground,...upperFloors]=homeFloors(plan).map((floor,index)=>{
    const next=floorPlan({id:"plot",width,height,objectLimit:storageLimit,bonusSlots:0},index>0);
    for(const old of floor.cells){
      const cell=shift(old);
      if(next.sparse)next.cells.push(cell);
      else next.cells[cell.y*width+cell.x]=cell;
    }
    next.objects=floor.objects.map(shift);
    next.walls=floor.walls.map(edge);
    next.switches=(floor.switches??[]).map(edge);
    return next;
  });
  const layout:HomeLayout=plan.stairs?{...ground!,stairs:shift(plan.stairs),upperFloors}:ground!;
  return {layout,dx,dy};
}

// Match HomeFacade.parcel_scale so the car clears a four metre opening
// and seven metre bay even on an oversized plan fitted to a smaller deed.
function garageFor(input:unknown,before:FloorPlan,cells:Cell[],walls:Wall[],pieces:Bounds[],shape:unknown,stairs?:Stairs){
  if(input==null)return;
  const {width,height}=before;
  const {x,y}=at(input,width,height+1);
  const fit=shape==="city"?1:Math.min(1,(shape==="wide"||shape==="block"?56:28)/width,
    (shape==="corner"||shape==="deep"||shape==="block"?54:26)/height);
  const span=Math.ceil(8/fit-1e-7),depth=Math.ceil(14/fit-1e-7);
  valid(before.buildSite&&x+span<=width&&y>=depth,"Allow four metres across and seven behind the garage door.");
  // Reserve a vehicle length to pull out, not an easement through the
  // entire parcel. The drive can turn after it clears the opening.
  const apron=before.sparse?Math.min(height,y+depth):height;
  const intersects=(a:number,b:number,w:number,h:number)=>a<x+span&&a+w>x&&b<apron&&b+h>y-depth;
  valid(!pieces.some(p=>intersects(p.x,p.y,p.w,p.h))&&(!stairs||!intersects(stairs.x,stairs.y,stairs.width,stairs.height)),
    "Move furniture and stairs out of the bay and driveway.");
  for(const w of walls){
    const horizontal=w.edge==="south"||w.edge==="north";
    const u=w.x+Number(w.edge==="east"),v=w.y+Number(w.edge==="south");
    valid(!intersects(u,v,Number(horizontal),Number(!horizontal))&&!(horizontal&&apron===height&&v===height&&u>=x&&u<x+span),
      "Keep the garage opening and its driveway clear of walls.");
  }
  for(let j=y-depth;j<y;j++)for(let i=x;i<x+span;i++)
    valid(!cells[j*width+i]!.unfinished,"Finish the garage floor before parking.");
  return {x,y,...(span!==8||depth!==14?{width:span,depth}:{})};
}

// The stairwell has no usable wall face on its inside. The landing does.
function canMount(wall:Wall,stairs?:Stairs){
  return wall.openingType==="solid"&&(!stairs||wall.x<stairs.x||wall.x>=stairs.x+stairs.width||
    wall.y<stairs.y||wall.y>=stairs.y+stairs.height-1);
}

// Match HomeDraft's fallback for older plans. Each finish gets its nearest
// solid panel. A second switch at the far end also controls the entry finish.
function defaultSwitches(level:FloorPlan,stairs?:Stairs,upper=false):Switch[]{
  const {width,height,cells}=level;
  const landing=upper?stairs:undefined;
  const startX=landing?.x??Math.floor(width/2),startY=landing?landing.y+landing.height-1:height-1;
  const entry=cells[startY*width+startX]!.surfaceId;
  const nearest=new Map<string,{at:Switch;distance:number}>();
  let farthest:Switch|undefined,longest=-1;
  for(const wall of level.walls){
    if(!canMount(wall,stairs))continue;
    const {x,y,edge}=wall;
    const finish=cells[y*width+x]!.surfaceId;
    const dx=2*(x-startX)+Number(edge==="east")-Number(edge==="west");
    const dy=2*(y-startY)+Number(edge==="south")-Number(edge==="north");
    const distance=dx*dx+dy*dy,at={x,y,edge};
    if(distance<(nearest.get(finish)?.distance??Infinity))nearest.set(finish,{at,distance});
    if(finish===entry&&distance>=longest){farthest=at;longest=distance;}
  }
  const result=Array.from(nearest.values(),item=>item.at);
  if(farthest&&farthest!==nearest.get(entry)?.at)result.push(farthest);
  return result;
}

function withSwitches(plan:HomeLayout){
  for(const [index,level] of homeFloors(plan).entries()){
    level.switches??=defaultSwitches(level,plan.stairs,index>0);
  }
  return plan;
}

function frontOpening(x:number,width:number){
  const inset=width<14?1:width<22?2:3;
  const distance=Math.min(x,width-1-x);
  return distance>=inset&&distance<inset+(width>=22?3:2)?"window":"solid";
}

// Keep dimensions and objects directly queryable. On a full deed even
// one level can span a million tiles. Store offsets for paved strips and
// skip untouched land instead of serializing a grid of bare ground.
type FinishRun=[number,string,1?];
type TileRun=[number,number,string];
function* pavedTiles(runs:unknown,width:number,height:number){
  valid(Array.isArray(runs)&&runs.length<=width*height,"Provide the finished floor strips.");
  let end=0;
  for(const run of runs){
    valid(Array.isArray(run)&&run.length===3,"Invalid floor strip.");
    const [start,count,surfaceId]=run;
    valid(Number.isInteger(start)&&Number.isInteger(count)&&start>=end&&count>0&&start+count<=width*height&&
      typeof surfaceId==="string"&&surfaces.has(surfaceId),"Invalid or overlapping floor strip.");
    end=start+count;
    for(let i=start;i<end;i++)yield {x:i%width,y:Math.floor(i/width),surfaceId,roomTag:"home",walkable:true as const};
  }
}

export function compactHomePlan(plan:HomeLayout|Pick<HomeLayout,"upperFloors">){
  function pack({cells,...level}:FloorPlan){
    if(level.sparse){
      if(cells.length<1024)return {...level,cells};
      const tileRuns:TileRun[]=[];
      for(const tile of cells){
        const offset=tile.y*level.width+tile.x,last=tileRuns.at(-1);
        if(last&&last[2]===tile.surfaceId&&last[0]+last[1]===offset)last[1]++;
        else tileRuns.push([offset,1,tile.surfaceId]);
      }
      return {...level,tileRuns};
    }
    const finishRuns:FinishRun[]=[];
    for(const tile of cells){
      const last=finishRuns.at(-1);
      if(last&&last[1]===tile.surfaceId&&!!last[2]===!!tile.unfinished)last[0]++;
      else finishRuns.push(tile.unfinished?[1,tile.surfaceId,1]:[1,tile.surfaceId]);
    }
    return {...level,finishRuns};
  }
  const ground="cells" in plan?pack(plan):{};
  return plan.upperFloors?{...ground,upperFloors:plan.upperFloors.map(pack)}:ground;
}

export function encodeHomePlan(plan:HomeLayout){
  return JSON.stringify((plan.upperFloors?.length??0)<2&&!homeFloors(plan).some(p=>p.sparse&&p.cells.length>=1024)?plan:compactHomePlan(plan));
}

function expandFinishes(level:FloorPlan & {finishRuns?:FinishRun[],tileRuns?:TileRun[]}){
  if(level.sparse&&level.tileRuns){
    level.cells=Array.from(pavedTiles(level.tileRuns,level.width,level.height));
    delete level.tileRuns;
    return;
  }
  if(!level.finishRuns)return;
  const {width,height}=level;
  const cells:Cell[]=[];
  for(const [count,surfaceId,unfinished] of level.finishRuns){
    if(!Number.isInteger(count)||count<=0||cells.length+count>width*height)
      throw new ApiError(409,"Invalid saved floor dimensions.");
    for(let i=0;i<count;i++){
      const index=cells.length;
      cells.push({x:index%width,y:Math.floor(index/width),surfaceId,roomTag:"home",walkable:true,
        ...(unfinished?{unfinished:true}:{})});
    }
  }
  if(cells.length!==width*height)throw new ApiError(409,"Incomplete saved floor.");
  level.cells=cells;
  delete level.finishRuns;
}

// Older family homes have an uninterrupted solid wall on either side
// of the door. Residents can't build here. Update just that fixed template
// on read, keeping saved furniture, leases and owner-built walls intact.
export function readHomePlan(json:string,tenure:unknown):HomeLayout{
  const plan=JSON.parse(json) as HomeLayout;
  // Early terrace plans ended a divider against the door jamb. Only adjust
  // the original pair if the new doorway is free on both sides.
  for(const room of homeFloors(plan)){
    expandFinishes(room);
    if(room.buildSite||room.width!==18||room.height!==16)continue;
    const door=room.walls.find(w=>w.x===5&&w.y===7&&w.edge==="south"&&w.openingType==="door");
    const replacement=room.walls.find(w=>w.x===4&&w.y===7&&w.edge==="south"&&w.openingType==="solid");
    if(!door||!replacement||door.wallStyleId!=="painted-plaster"||replacement.wallStyleId!==door.wallStyleId||
      !room.walls.some(w=>w.x===5&&w.y===8&&w.edge==="east"&&w.wallStyleId==="oak-panel"))continue;
    if(room.objects.some(obj=>{
      const def=furnitureById.get(obj.definitionId)!;
      return obj.x<5&&obj.x+(obj.rotation%180?def.height:def.width)>4&&obj.y<9&&obj.y+(obj.rotation%180?def.width:def.height)>7;
    }))continue;
    door.openingType="solid";
    replacement.openingType="door";
    if(room.switches)room.switches=room.switches.filter(s=>wallKey(s)!==wallKey(replacement));
  }
  if(tenure==="family"){
    for(const w of plan.walls){
      if(w.edge==="south"&&w.y===plan.height-1&&w.openingType==="solid"){
        w.openingType=frontOpening(w.x,plan.width);
      }
    }
  }
  return withSwitches(plan);
}

export function homePlan(spec:Footprint & {id:string}):HomeLayout {
  const ground=floorPlan(spec,false);
  if(ground.buildSite||!spec.floorCount||spec.floorCount<=1)return withSwitches(ground);
  const stairs={x:Math.floor(spec.width/2)+1,y:spec.height-5,width:2,height:3};
  return withSwitches({...ground,stairs,upperFloors:Array.from({length:spec.floorCount-1},()=>floorPlan(spec,true))});
}

// The family flat and the terrace share the same service wall. Keep the
// fitted kitchen and dining nook together on the east side, with room
// to stand at each appliance. IDs depend on insertion order.
export function terraceFittings(put:(id:string,x:number,y:number,rotation?:number)=>void,upper=false,family=false){
  put("bed",2,0);put("nightstand",1,0);put("wardrobe",5,0);put("dresser",0,5);
  const extraBed=()=>{put("bed",0,8);put("nightstand",3,8);};
  const study=()=>{put("desk",1,14,180);put("chair",2,13);put("bookcase",4,15,180);};
  if(family){extraBed();study();}
  put("toilet",7,0);put("shower",9,0);
  if(!family)study();
  if(!upper){
    put("range",15,0);put("fridge",11,0);put("sink",13,0);
    put("table-two",14,5);put("chair",13,5,270);put("chair",16,6,90);
    put("sofa",16,10,90);put("coffee-table",14,11,90);put("tv",12,10,270);
    put("floor-lamp",16,14);put("plants",6,8);
  }else{
    extraBed();put("bookcase",17,5,90);
    put("washer",11,0);put("sink",13,0);
    put("armchair",16,12,90);put("floor-lamp",16,14);put("plants",6,8);
  }
  put("vanity",7,4,180);
  if(upper){
    put("counter",15,0);put("rug",13,10);
    put("coffee-table",14,12,90);put("armchair",13,9);put("plants",15,8);
  }
}

function floorPlan({id,width,height}:Footprint & {id:string},upper:boolean):FloorPlan {
  // The grid reserves the buildable area only. Existing homes (including
  // plots sold with a shell) keep their saved walls and staircase.
  // A 500 m deed has one million half-metre cells. Store just the
  // finished tiles, in row order. A missing coordinate means bare soil.
  if(id==="plot"&&width*height>56*44)return {
    width,height,buildSite:true,sparse:true,walls:[],switches:[],objects:[],cells:[]
  };
  if(id==="plot")return {
    width,height,buildSite:true,walls:[],switches:[],objects:[],
    cells:Array.from({length:width*height},(_,i)=>({x:i%width,y:Math.floor(i/width),
      roomTag:"home",surfaceId:"pattern-cement",walkable:true,unfinished:true}))
  };
  const walls:Wall[]=[],cells:Cell[]=[];
  const entry=Math.floor(width/2),cut=Math.floor(width*.57),depth=Math.floor(height*.54);
  const ranch=id==="ranch",gallery=id==="gallery",manor=id==="manor";
  const cottage=id==="cottage",terrace=id==="townhouse";
  const loft=id==="loft",open=loft||id==="studio"||gallery||ranch||manor||cottage||terrace;
  const bathWidth=id==="studio"?3:loft?4:ranch?5:id==="estate"||gallery||manor?6:0;
  const bathDepth=id==="estate"||manor?6:4;
  function wall(x:number,y:number,edge:string,openingType:string,wallStyleId=loft||gallery?"exposed-brick":"painted-plaster"){
    walls.push({x,y,edge,openingType,wallStyleId});
  }
  for(let y=0;y<height;y++){
    wall(0,y,"west",y%7===3?"window":"solid");
    wall(width-1,y,"east",y%7===3?"window":"solid");
    for(let x=0;x<width;x++){
      const kitchen=terrace?x>=11&&y<(upper?4:5):cottage?x>=9&&y<5:
        id==="studio"?x>=width-3&&y>=height-2:manor?x<12&&y<(upper?4:8):
        !upper&&((!open||ranch)&&x>=cut&&y<depth||gallery&&x<10&&y<8);
      const wood=id==="estate"||loft||manor?"walnut-plank":gallery&&!upper?"slate-tile":"oak-plank";
      const bath=terrace?x>=7&&x<11&&y<5:cottage?x<5&&y>=7&&y<12:
        (x>=width-bathWidth||manor&&x<bathWidth)&&y<bathDepth;
      cells.push({x,y,roomTag:"home",surfaceId:bath?"white-hex":kitchen?"terrazzo":wood,walkable:true});
      if(!y)wall(x,y,"north",x%6===2||x%6===3?"window":"solid");
      if(y===height-1)wall(x,y,"south",x===entry?(upper?"window":"door"):frontOpening(x,width));
    }
    if(!open && y<depth)wall(cut-1,y,"east","solid");
  }
  if(cottage||terrace){
    // The bedroom and bathroom each have a private door into the hall.
    // The kitchen has a continuous worktop and opens toward the table.
    const split=terrace?8:7;
    for(let y=0;y<split;y++)wall(6,y,"east",y===split-2?"door":"solid");
    for(let x=0;x<7;x++)wall(x,split-1,"south","solid");
    if(terrace){
      for(let y=0;y<5;y++)wall(10,y,"east","solid","subway-tile");
      for(let x=7;x<11;x++)wall(x,4,"south",x===9?"door":"solid","subway-tile");
      for(let y=8;y<height;y++)wall(5,y,"east",y===12?"door":"solid","oak-panel");
    }else{
      for(let y=7;y<12;y++)wall(4,y,"east",y===9?"door":"solid","subway-tile");
      for(let x=0;x<5;x++)wall(x,11,"south","solid","subway-tile");
    }
  }
  if(!open){
    for(let x=0;x<width;x++){
      const roomDoor=Math.floor(cut/2);
      const kitchenDoor=id==="estate"?cut+1:cut+3;
      wall(x,depth-1,"south",x===roomDoor||x===kitchenDoor?"door":"solid");
    }
  }
  if(bathWidth){
    for(let y=0;y<bathDepth;y++)wall(width-bathWidth-1,y,"east","solid","subway-tile");
    for(let x=width-bathWidth;x<width;x++)wall(x,bathDepth-1,"south",
      x===width-Math.ceil(bathWidth/2)?"door":"solid","subway-tile");
  }
  // The estate has a suite on each side of the entry hall.
  if(id==="estate"){
    for(let y=depth;y<height;y++){
      wall(entry-4,y,"east",y===height-4?"door":"solid","oak-panel");
      wall(entry+3,y,"east",y===height-4?"door":"solid","oak-panel");
    }
  }
  // The ranch's two bedrooms both open into the great room. Harbor
  // keeps its exhibition floor clear and divides only the upper studio.
  if(ranch){
    for(let y=0;y<height;y++)wall(10,y,"east",y===4||y===13?"door":"solid","oak-panel");
    for(let x=0;x<=10;x++)wall(x,8,"south","solid","oak-panel");
  }
  if(gallery&&upper){
    for(let y=0;y<height;y++)wall(11,y,"east",y===12?"door":"solid");
    for(let x=12;x<width;x++)wall(x,8,"south",x===17||x===25?"door":"solid");
  }
  if(manor){
    for(const x of [11,23])for(let y=0;y<height;y++)
      wall(x,y,"east",y===10||y===20?"door":"solid","oak-panel");
    for(let x=0;x<width;x++){
      if(x<12||x>=24)wall(x,13,"south",x===6||x===29?"door":"solid");
      else wall(x,8,"south",x===entry?"door":"solid","oak-panel");
    }
    for(let y=0;y<bathDepth;y++)wall(bathWidth-1,y,"east","solid","subway-tile");
    for(let x=0;x<bathWidth;x++)wall(x,bathDepth-1,"south",x===2?"door":"solid","subway-tile");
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
function at(raw:unknown,width:number,height:number,scale=1){
  const {x,y}=record(raw);
  valid(typeof x==="number"&&typeof y==="number"&&Number.isInteger(x*scale)&&Number.isInteger(y*scale)
    &&x>=0&&y>=0&&x<width&&y<height,"Keep everything inside your home.");
  return {x,y};
}

const wallKey=(w:Switch)=>[w.x,w.y,w.edge].join("/");

function switchesFor(raw:unknown,before:FloorPlan,walls:Wall[],locked:boolean,stairs?:Stairs,upper=false):Switch[]{
  const prior=before.switches??defaultSwitches(before,stairs,upper);
  const solid=new Set(walls.filter(w=>canMount(w,stairs)).map(wallKey));
  // Older clients omit this field when moving furniture or editing a wall.
  // Preserve existing placements except on panels removed by that same edit.
  if(raw===undefined)return prior.filter(s=>solid.has(wallKey(s)));
  valid(Array.isArray(raw)&&raw.length<=solid.size,"Use at most one switch per solid wall segment.");
  const seen=new Set<string>();
  const rows=raw.map(value=>{
    const {x,y}=at(value,before.width,before.height),{edge}=record(value);
    valid(typeof edge==="string","Choose a wall for the switch.");
    const item={x,y,edge},key=wallKey(item);
    valid(solid.has(key),"Light switches need a solid wall outside the stairwell.");
    valid(!seen.has(key),"That wall segment already has a switch.");
    seen.add(key);
    return item;
  });
  if(locked&&(prior.length!==rows.length||prior.some(s=>!seen.has(wallKey(s)))))
    throw new ApiError(403,"Only owners can change light switches.");
  return locked?prior:rows;
}

function partitions(raw:unknown,prior:FloorPlan,renting:boolean,upper:boolean,stairs?:Stairs){
  const {width,height}=prior;
  valid(Array.isArray(raw)&&raw.length<=2*width*height+width+height,"Invalid wall count.");
  const walls:Wall[]=[],seen=new Set<string>(),doors=new Set<number>(),cuts=new Set<number>();
  const original=new Map(prior.walls.map(w=>[wallKey(w),w]));
  let wallCost=0;
  const entrance=upper?(stairs!.y+stairs!.height-1)*width+stairs!.x:(height-1)*width+Math.floor(width/2);
  let exterior=0;
  for(const line of raw){
    const {x,y}=at(line,width,height);
    const {edge,openingType,wallStyleId}=record(line);
    valid(typeof edge==="string"
      && typeof openingType==="string" && typeof wallStyleId==="string" && styles.has(wallStyleId),"Unknown wall.");
    const span=wallSpan(width,height,x,y,edge);
    valid(span,"Unknown wall.");
    const w={x,y,edge,openingType,wallStyleId},id=wallKey(w);
    valid(!seen.has(id),"Two walls share an edge.");
    seen.add(id);
    const before=original.get(id);
    valid(!renting || (before && before.wallStyleId===wallStyleId && before.openingType===openingType),"Rental walls cannot be changed.");
    if(span.next===null){
      exterior++;
      const entry=!upper && span.index===entrance && edge==="south";
      valid(prior.sparse||!entry||openingType==="door","Keep the front door intact.");
      valid(openingType==="solid"||openingType==="window"||(!upper&&openingType==="door"),
        "Exterior doors must be on the ground floor.");
    }else{
      valid((edge==="east"||edge==="south")&&(openingType==="solid"||openingType==="door"||prior.buildSite&&openingType==="window"),"Use a partition or door between rooms.");
    }
    markWall(doors,cuts,span,openingType==="door");
    if(!before||before.wallStyleId!==wallStyleId||before.openingType!==openingType)
      wallCost+=construction.walls[wallStyleId]!+construction.openings[openingType]!;
    walls.push(w);
  }
  valid(prior.buildSite||exterior===2*(width+height),"The exterior must be enclosed.");
  if(prior.buildSite&&!prior.sparse&&!upper)doors.add(entrance); // The gate stays clear before the first wall goes up.
  valid(!renting || walls.length===original.size,"Rental walls cannot be removed.");
  const steps=new Set<number>();
  if(stairs){
    for(let dy=0;dy<stairs.height;dy++)for(let dx=0;dx<stairs.width;dx++){
      const index=(stairs.y+dy)*width+stairs.x+dx;
      valid(!crossesWall(cuts,width,index,dx>0,dy>0),"Keep walls out of the stairwell.");
      valid(!doors.has(index),"Keep doors away from the stairs and landing.");
      if(dy===stairs.height-1)doors.add(index);
      else{
        steps.add(index);
      }
    }
  }
  return {walls,doors,cuts,entrance,steps,wallCost};
}

// Tile centres and half-steps are valid walking positions. Keep the contour
// of each obstacle blocked too, so a half-tile gap never counts as a path.
type Bounds={x:number;y:number;w:number;h:number;carpet:boolean};
function checkAccess(width:number,height:number,entrance:number,walls:Wall[],doors:Set<number>,steps:Set<number>,pieces:Bounds[],validate=true,terrace?:Cell[],yard=false){
  const stride=width*2+1,last=height*2*stride,blocked=new Uint8Array(last+stride);
  const center=(i:number)=>(2*Math.floor(i/width)+1)*stride+2*(i%width)+1;
  for(const w of walls){
    if(w.openingType==="door")continue;
    const i=(w.y+Number(w.edge==="south"))*2*stride+(w.x+Number(w.edge==="east"))*2;
    const n=w.edge==="east"||w.edge==="west"?stride:1;
    blocked[i]=blocked[i+n]=blocked[i+2*n]=1;
  }
  // Detached buildings may face any side of the parcel. Include every
  // open edge in the outdoor flood, but never start inside a solid wall.
  const outside:number[]=[];
  if(yard){
    const gap=(i:number,edge:number)=>{if(!blocked[center(i)+edge])outside.push(center(i));};
    for(let x=0;x<width;x++){gap(x,-stride);gap((height-1)*width+x,stride);}
    for(let y=0;y<height;y++){gap(y*width,-1);gap((y+1)*width-1,1);}
  }
  blocked.fill(1,0,stride);
  blocked.fill(1,last);
  for(let i=stride;i<last;i+=stride)blocked[i]=blocked[i+stride-1]=1;
  const queue=new Int32Array(blocked.length);
  const reachable=()=>{
    const seen=new Uint8Array(blocked.length);
    let end=0;
    function add(n:number){
      if(!blocked[n]&&!seen[n]){seen[n]=1;queue[end++]=n;}
    }
    if(yard){for(const seed of outside)add(seed);}
    else add(center(entrance));
    for(let i=0;i<end;i++){
      const n=queue[i]!;
      add(n-1);add(n+1);add(n-stride);add(n+stride);
    }
    return seen;
  };
  if(validate){
    const empty=reachable();
    for(let n=0;n<width*height;n++)valid(terrace?.[n]?.unfinished||empty[center(n)],"Add a door to each enclosed room.");
  }
  // A staircase across a narrow passage can split an otherwise open room.
  // Check the structure separately so furniture may still sit against a wall.
  if(steps.size){
    for(const i of steps){
      const n=center(i);
      for(const row of [n-stride,n,n+stride])blocked.fill(1,row-1,row+2);
    }
    if(validate){
      const standing=reachable();
      for(let i=0;i<width*height;i++)valid(terrace?.[i]?.unfinished||steps.has(i)||standing[center(i)],"Keep a path around the stairs.");
    }
  }
  for(const {x,y,w,h,carpet} of pieces)if(!carpet)
    for(let iy=y*2;iy<=(y+h)*2;iy++)blocked.fill(1,iy*stride+x*2,iy*stride+(x+w)*2+1);
  const open=validate&&!doors.size?blocked:reachable();
  valid([...doors].every(n=>open[center(n)]),"Leave a path from the front door to each room.");
  return {open,center};
}

// Waking uses the same half-tile flood as the builder, including rotated
// and half-tile furniture. Avoid moving a player behind a sealed partition.
export function reachableForWake(plan:HomeLayout,floor:number){
  const {width,height,stairs}=plan;
  const level=homeFloors(plan)[floor]!;
  const entrance=floor&&stairs?(stairs.y+stairs.height-1)*width+stairs.x:(height-1)*width+Math.floor(width/2);
  const steps=new Set<number>();
  if(stairs)for(let dy=0;dy<stairs.height-1;dy++)for(let dx=0;dx<stairs.width;dx++)
    steps.add((stairs.y+dy)*width+stairs.x+dx);
  const pieces=level.objects.map(({x,y,definitionId,rotation})=>{
    const def=furnitureById.get(definitionId)!;
    const {width:w,height:h}=dimensions(def,rotation);
    return {x,y,w,h,carpet:def.carpet};
  });
  const {open,center}=checkAccess(width,height,entrance,level.walls,new Set(),steps,pieces,false,undefined,!!level.sparse&&!floor);
  return (x:number,y:number)=>!!open[center(y*width+x)];
}

export function prepareHome(spec:Footprint,prior:HomeLayout,inventory:OwnedItem[],renting:boolean,input:unknown,saleIds:unknown=[]){
  // The saved grid belongs to this home, even if today's listing has a different footprint.
  const {width,height}=prior;
  const raw=record(input);
  const floors=homeFloors(prior);
  // One aligned shaft connects all levels. Every extension buys another
  // flight, even when several floors are built together in a single draft.
  const upper=raw.upperFloors===undefined?prior.upperFloors??[]:raw.upperFloors;
  valid(Array.isArray(upper)&&upper.length>=floors.length-1,"Keep all the floors of this home.");
  valid(upper.length<construction.maxFloors,`Homes can have at most ${construction.maxFloors} floors.`);
  const added=upper.length+1-floors.length;
  let stairs=prior.stairs;
  if(added){
    if(renting)throw new ApiError(403,"Only owners can add floors.");
    valid(raw.stairs!==undefined,"Add stairs to unlock upper floors.");
    stairs??={x:0,y:0,width:2,height:3};
  }
  if(raw.stairs!==undefined){
    const proposed=record(raw.stairs);
    valid(stairs&&upper.length>0&&proposed.width===stairs.width&&proposed.height===stairs.height,
      "Keep the staircase size at two tiles wide and three tiles deep.");
    const {x,y}=at(proposed,width-stairs.width+1,height-stairs.height+1);
    valid(!renting||x===stairs.x&&y===stairs.y,"The staircase cannot be moved without ownership.");
    stairs={...stairs,x,y};
  }
  // Prebuilt homes keep their original floors. New levels always start
  // bare, so submitting an already finished floor still incurs its cost.
  while(floors.length<=upper.length)floors.push(floorPlan({...spec,width,height,id:"plot"},true));
  const owned=new Map([...inventory,...floors.flatMap(f=>f.objects)].map(o=>[o.id,o.definitionId]));
  valid(Array.isArray(saleIds)&&saleIds.length<=storageLimit,"Choose owned furniture to sell.");
  let saleCents=0;
  for(const id of saleIds){
    const definition=typeof id==="string"&&owned.get(id);
    valid(definition,"Choose each owned piece for sale only once.");
    valid(!id.startsWith("deed-"),"This furnishing stays with the home.");
    saleCents+=saleValue(definition);
    // A sold ID cannot also be placed on either floor or returned to storage.
    owned.delete(id);
  }
  const used=new Set<string>(),counts=new Map<string,number>(),bonuses:Record<string,number>={};
  let cost=0,constructionCents=added*construction.stairsCents;
  const [ground,...upperFloors]=floors.map((before,index)=>prepareFloor(before,index?record(upper[index-1]):raw,index>0));
  valid(owned.size+used.size<=storageLimit,"Sell a stored piece before buying more furniture.");
  const layout:HomeLayout=stairs?{...ground!,stairs,upperFloors}:ground!;
  return {layout,cost:cost+constructionCents,constructionCents,saleCents,bonuses,storage:Array.from(owned,([id,definitionId])=>({id,definitionId}))};

  function prepareFloor(before:FloorPlan,raw:Record<string,unknown>,upstairs:boolean):FloorPlan{
    if(upstairs){
      valid(raw.upperFloors===undefined&&raw.stairs===undefined,"Choose an existing floor.");
      // {} keeps this floor (or accepts its new bare shell). Only the
      // furniture list needs to travel when that is all that changed.
      const keys=Object.keys(raw);
      const sameShaft=stairs?.x===prior.stairs?.x&&stairs?.y===prior.stairs?.y;
      if(!keys.length&&!before.objects.length&&(!before.walls.length||sameShaft))return before;
      if(keys.every(key=>key==="objects"))raw={...before,...raw};
    }
    let inputTiles:Iterable<unknown>;
    if(raw.tileRuns!==undefined){
      valid(before.sparse&&raw.cells===undefined,"Use a single floor layout.");
      inputTiles=pavedTiles(raw.tileRuns,width,height);
    }else{
      valid(Array.isArray(raw.cells)&&(before.sparse?raw.cells.length<=width*height:raw.cells.length===width*height),"Provide a complete floor.");
      inputTiles=raw.cells;
    }
    const earth:Cell={x:-1,y:-1,surfaceId:"pattern-cement",roomTag:"home",walkable:true,unfinished:true};
    const priorTiles=before.sparse?new Map(before.cells.map(tile=>[tile.y*width+tile.x,tile])):undefined;
    const cells:Cell[]=[],tiles=new Set<number>();
    if(before.sparse){cells.length=width*height;cells.fill(earth);}
    for(const tile of inputTiles){
      const {x,y}=at(tile,width,height),index=y*width+x;
      const {surfaceId,unfinished}=record(tile);
      valid(!tiles.has(index)&&typeof surfaceId==="string"&&surfaces.has(surfaceId),"Invalid or repeated floor tile.");
      tiles.add(index);
      const old=priorTiles?priorTiles.get(index)??earth:before.cells[index]!;
      valid(unfinished===undefined || (unfinished===true&&((old.unfinished&&surfaceId===old.surfaceId)||
        (before.buildSite&&!renting&&surfaceId==="pattern-cement"))),"Invalid unfinished floor.");
      if(!unfinished&&(old.surfaceId!==surfaceId||old.unfinished!==unfinished))
        constructionCents+=construction.floors[surfaceId]!;
      cells[index]={x,y,surfaceId,walkable:true,roomTag:"home",...(unfinished?{unfinished:true}:{})};
    }
    const {walls,doors,cuts,entrance,steps,wallCost}=partitions(raw.walls,before,renting,upstairs,stairs);
    if(renting&&cells.some((tile,i)=>{
      const old=priorTiles?priorTiles.get(i)??earth:before.cells[i]!;
      return tile.surfaceId!==old.surfaceId||tile.unfinished!==old.unfinished;
    }))
      throw new ApiError(403,"Rental floors are fixed. Use carpets to change the look.");
    const switches=switchesFor(raw.switches,before,walls,renting,stairs,upstairs);
    constructionCents+=wallCost;
    valid(Array.isArray(raw.objects)&&raw.objects.length+used.size<=spec.objectLimit,"This home holds up to "+spec.objectLimit+" pieces.");
    const occupied:Bounds[]=[],objects:Placement[]=[];
    for(const entry of raw.objects){
      const {x,y}=at(entry,width,height,2);
      const {id,definitionId,rotation}=record(entry);
      valid(typeof id==="string" && id.length>0 && id.length<=96 && !used.has(id),"Invalid or duplicate piece.");
      used.add(id);
      const def=typeof definitionId==="string"?furnitureById.get(definitionId):undefined;
      valid(def && typeof rotation==="number" && [0,90,180,270].includes(rotation),"Choose a valid piece and quarter turn.");
      const buy=id.startsWith("new-");
      if(buy){
        valid(!def.auctionOnly,"Win this piece at the world auction and place it from storage.");
        valid(!def.rewardOnly,"Earn this piece after a shift and place it from storage.");
        cost+=def.priceCents;
      }
      else{
        valid(owned.get(id)===def.id,"That piece is not in your collection.");
        owned.delete(id);
      }
      const {width:w,height:h}=dimensions(def,rotation);
      valid(fits(width,height,x,y,w,h),"Keep the whole piece inside your home.");
      valid(!occupied.some(p=>p.carpet===def.carpet&&x<p.x+p.w&&y<p.y+p.h&&x+w>p.x&&y+h>p.y),"Furniture cannot overlap.");
      for(let iy=Math.floor(y);iy<y+h;iy++)for(let ix=Math.floor(x);ix<x+w;ix++){
        const index=iy*width+ix;
        valid(!steps.has(index),"Keep the staircase clear.");
        valid(!cells[index]!.unfinished,"Finish the floor before placing furniture.");
        valid(!doors.has(index),"Keep both sides of each door clear.");
        valid(!crossesWall(cuts,width,index,ix>x,iy>y),"Furniture cannot cross a wall.");
      }
      occupied.push({x,y,w,h,carpet:def.carpet});
      objects.push({id:buy?newId("piece"):id,definitionId:def.id,x,y,rotation});
      const count=(counts.get(def.category)??0)+1;
      counts.set(def.category,count);
      if(count<=spec.bonusSlots)bonuses[def.stat]=Math.round(((bonuses[def.stat]??0)+def.bonus)*100)/100;
    }
    const requested=raw.garage===undefined?before.garage:raw.garage;
    valid(!upstairs||requested==null,"A garage must open onto the street.");
    const garage=garageFor(requested,before,cells,walls,occupied,spec.parcelShape,stairs);
    valid(!renting||garage?.x===before.garage?.x&&garage?.y===before.garage?.y,"Only owners can change garage doors.");
    checkAccess(width,height,entrance,walls,doors,steps,occupied,true,upstairs&&before.buildSite?cells:undefined,!!before.sparse&&!upstairs);
    return {width,height,...(before.sparse?{sparse:true as const,cells:cells.filter(tile=>!tile.unfinished)}:{cells}),walls,objects,switches,...(before.buildSite?{buildSite:true as const}:{}),...(garage?{garage}:{})};
  }
}

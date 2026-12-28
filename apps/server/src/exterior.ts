import {transaction} from "./database.js";
import {areaAt,businessLots,location,parcelAt,residencePoint,residentialFeatures,seed} from "./district-lots.js";
import {cityLot,isCityLot,type CityLot} from "./city-world.js";
import {requireCityGround} from "./property-sign.js";
import {homeSnapshot,readResidencePlan} from "./home-snapshot.js";
import type {HomeLayout} from "./home-layout.js";
import {ApiError,type Database} from "./types.js";

const roofs=["gable","hip","flat","shed","mansard"];
const colors=["cream","sand","terracotta","chestnut","slate","sage","pine","ocean","sky","berry","gold","white"];
const surfaces=["grass","stone","brick","gravel","slate","timber","sand","tile"];
const props=["maple","cypress","palm","cherry","topiary","hedge","lavender","roses","urn","planter","bench",
  "chair","lamp","lantern","fountain","birdbath","mailbox","fence","rock","bistro","sign","bollard"];

// Keep stock residences identical on approach, on tour, at purchase and
// when opening the exterior editor. A saved design always takes precedence.
const streetPaint=[
  ["cream","gable","pine"],["terracotta","hip","slate"],["sky","gable","ocean"],["white","hip","chestnut"],
  ["sand","gable","slate"],["sage","hip","pine"],["cream","hip","ocean"],["sand","gable","chestnut"],
  ["sage","gable","slate"],["white","hip","slate"],["sky","hip","slate"],["cream","gable","chestnut"],
  ["white","gable","slate"],
  ["cream","hip","slate"],
  ["sand","shed","slate"],
  ["terracotta","gable","slate"],
  ["chestnut","gable","slate"],
  ["sand","hip","slate"],
  ["white","flat","slate"],
  ["cream","mansard","slate"],
  ["sand","mansard","slate"],
  ["white","mansard","slate"],
  ["cream","hip","terracotta"],
  ["sand","hip","terracotta"],
  ["cream","flat","terracotta"],
  ["gold","flat","chestnut"],
  ["terracotta","flat","cream"],
  ["sky","flat","white"],
  ["sage","flat","cream"],
  ["chestnut","shed","pine"]
] as const;
// Keep the same sequence as city_residence.gd. One colourway per deed,
// independent of the owner, floor, furniture, visit and viewing distance.
const regionalPaint:Record<string,readonly number[]>={
  "jp-kanto":[9,12,13,4,14,9,18],
  "jp-kansai":[12,4,3,13,8,14,9],
  "gb-london":[15,4,16,15,17,9],
  "gb-northwest":[15,16,1,15,4,16],
  "fr-idf":[19,20,19,21,9],
  "fr-provence":[22,3,23,7,11],
  "mx-central":[24,23,25,22,26],
  "mx-yucatan":[27,24,28,25,2,26],
  "us-gulf-coast":[0,2,3,6,8,10,11],
  "us-mid-atlantic":[15,16,4,11,8,9],
  "us-pacific-northwest":[14,8,5,29,13,0],
  "ca-british-columbia":[29,8,7,5,14,9],
  "ca-great-lakes":[1,16,5,11,10,4]
};
export function modelFacade(model:unknown,site?:CityLot){
  if(site&&(site.model==="house"||site.model==="studio")){
    let h=0;
    for(const c of site.id)h=(31*h+c.charCodeAt(0))%65521;
    const choices=regionalPaint[site.region];
    const [wallColorId,styleId,colorId]=streetPaint[choices?choices[h%choices.length]!:h%12]!;
    return {wallColorId,roof:{styleId,colorId}};
  }
  if(model==="ranch")return {roof:{styleId:"hip",colorId:"pine"},wallColorId:"sand"};
  if(model==="gallery")return {roof:{styleId:"flat",colorId:"slate"},wallColorId:"terracotta"};
  if(model==="manor")return {roof:{styleId:"mansard",colorId:"ocean"},wallColorId:"cream"};
  return undefined;
}

function check(ok:unknown,message:string):asserts ok{
  if(!ok)throw new ApiError(400,message);
}
function record(value:unknown){
  check(value&&typeof value==="object"&&!Array.isArray(value),"Invalid exterior.");
  return value as Record<string,unknown>;
}
function option(value:unknown,allowed:string[]){
  check(typeof value==="string"&&allowed.includes(value),"Choose a finish from the catalog.");
  return value;
}
// The original front garden keeps its coordinates. Rows run back through
// the house into its rear yard, then into any adjoining land. The first
// extra column is always 14, even when the garage is moved to the outside.
function homeYard(region:string,lot:number,shape:unknown,plan:ReturnType<typeof homeSnapshot>,hasGarage:boolean,grounds:unknown,garageSide?:string){
  const {width,height}=plan;
  const parcel=parcelAt(lot,shape??"single",undefined,region);
  const entry=Math.floor(width/2)*.5+.25;
  // Match HomeFacade's metre footprint and half-cell porch setback. The
  // parked address is stable even though its rendered garage moved over.
  const other=width*.5-entry;
  const lawn=plan.buildSite||!grounds||grounds==="lawn";
  const extension=lawn&&(parcel.shape==="wide"||parcel.shape==="block")?7:0;
  const rear=lawn&&parcel.back===2?14:0;
  if(plan.buildSite){
    const fit=isCityLot(lot)?1:Math.min(1,(14+extension*2)/(width*.5),(13+rear)/(height*.5));
    const front=Math.max(0,height*.5*fit-8-rear)-.5;
    const center=7-extension;
    const {x,facing}=residencePoint(region,lot);
    const flip=garageSide?garageSide==="left":(x%40<20?1:-1)!==facing;
    const opening=plan.garage?.width??8;
    const bay=plan.garage?center+((plan.garage.x+opening/2-Math.floor(width/2))*.5*fit)*(flip?-1:1):null;
    const envelope=(gap:number)=>({
      left:Math.floor(center-width*.25*fit-gap),right:Math.ceil(center+width*.25*fit+gap),
      back:Math.floor(front-height*.5*fit-gap),front:Math.max(0,Math.ceil(front+gap))
    });
    return {parcel,extension,house:envelope(0),access:envelope(.85),uncovered:true,custom:{center,bay}};
  }
  const scale=Math.min(1,(4.75+extension)/entry,(4.25+extension)/other,(8+rear)/(height*.5));
  // Reserve both orientations of an asymmetric floor plan. Switching the
  // garage can never move an approved tile or prop into a wall or exit.
  const span=Math.max(entry*scale-.25,other*scale+.25),depth=height*.5*scale;
  const envelope=(gap:number)=>({
    left:Math.floor(4.8-extension-span-gap),right:Math.ceil(4.8-extension+span+gap),back:Math.floor(-.5-depth-gap)
  });
  return {parcel,extension,house:envelope(0),access:envelope(.85),...(!hasGarage?{uncovered:true}:{})};
}
type Yard=ReturnType<typeof homeYard>;
type PriorGarden={cells:{x:number;y:number}[];objects:{x:number;y:number}[]};
function grid(value:unknown,limit:number,yard?:Yard,props=false,prior?:PriorGarden){
  check(Array.isArray(value)&&value.length<=limit,"Too many items in the yard.");
  const used=new Set<number>();
  // Old plots allowed a few extra border cells. Preserve saved landscaping
  // on repaint. Once a piece is moved, its old tile remains reserved.
  const retained=new Set((props?prior?.objects:prior?.cells)?.map(({x,y})=>x+28*y));
  return value.map(item=>{
    const row=record(item),{x,y}=row;
    check(typeof x==="number"&&Number.isInteger(x)&&x>=0&&typeof y==="number"&&Number.isInteger(y)&&y<5,
      "Keep the design inside the yard.");
    if(yard){
      const {parcel}=yard;
      check(x<14*parcel.across&&y>=5-14*parcel.back&&!(parcel.shape==="corner"&&x>=14&&y< -9),
        "Keep the design inside the lot boundary.");
      if(!retained.has(x+28*y)){
        // The second frontage is stored outwards from the shared boundary.
        const local=x>=14&&yard.extension?13-x:x;
        const box=props?yard.access:yard.house;
        if(yard.custom&&"front" in box&&typeof box.front==="number"){
          const {center,bay}=yard.custom;
          check(y>=box.front||y<box.back||local<box.left||local>=box.right,"Keep the house and its exits clear.");
          if(props&&y>=box.front)
            check(Math.abs(local+.5-center)>=1.5&&(bay===null||Math.abs(local+.5-bay)>=2.5),"Keep the entrance and driveway clear.");
        }else{
          check(y>=-1||y<box.back||local<box.left||local>=box.right,"Keep the house and its exits clear.");
          check(x>=14||yard.uncovered||y>=-1||y<(props?-8:-7)||x<(props?9:10),"Keep the garage clear.");
          if(props)check((y!==-1||local>=14)&&(y<0||![4,5,6].includes(local+yard.extension)&&(x>=14||yard.uncovered||x<9)),"Keep the entrance and driveway clear.");
        }
      }
    }else{
      check(x<12&&y>=0,"Keep the design inside the yard.");
      if(props)check(x!==5&&x!==6,"Keep the entrance clear.");
    }
    check(!used.has(x+28*y),"This space is already taken.");
    used.add(x+28*y);
    return {x,y,row};
  });
}
function validate(raw:unknown,yard?:Yard,priorSide?:string,priorGarden?:string,prior?:PriorGarden){
  const input=record(raw),roof=record(input.roof);
  // Older clients only send landscaping. Preserve an existing bay when they
  // repaint. Only the two mirrored, clear driveway positions are buildable.
  const garageSide=input.garageSide===undefined?priorSide:option(input.garageSide,["left","right"]);
  check(yard||!garageSide,"Only homes have a garage.");
  const grounds=input.grounds===undefined?priorGarden:option(input.grounds,["lawn","orchard","terrace","flowers"]);
  check((yard?.parcel.squares??1)>1||!grounds,"Select a larger home lot to landscape the extra grounds.");
  return {
    ...(garageSide?{garageSide}:{}),
    ...(grounds?{grounds}:{}),
    roof:{styleId:option(roof.styleId,roofs),colorId:option(roof.colorId,colors)},
    wallColorId:option(input.wallColorId,colors),
    cells:grid(input.cells,yard?196*yard.parcel.squares:60,yard,false,prior).map(({x,y,row})=>({x,y,surfaceId:option(row.surfaceId,surfaces)})),
    objects:grid(input.objects,24*(yard?.parcel.squares??1),yard,true,prior).map(({x,y,row})=>{
      const rotation=row.rotation;
      check(typeof rotation==="number"&&[0,90,180,270].includes(rotation),"Rotate in quarter turns.");
      return {x,y,definitionId:option(row.definitionId,props),rotation,colorId:option(row.colorId,colors)};
    })
  };
}

export function exterior(db:Database,id:string,kind:unknown,site:unknown,edit?:Record<string,unknown>,loadedPlan?:HomeLayout,session?:string){
  check((kind==="home"||kind==="restaurant")&&typeof site==="string","Choose a property.");
  const home=kind==="home";
  const apply=()=>{
    // Scope grants to the current property, including when a lease changes.
    // A key or permission to move furniture never grants exterior edits.
    const place=home?db.prepare(`SELECT h.listing_id AS type,h.tenure,s.area,s.lot,s.unit_floor,r.name,${loadedPlan?"NULL AS layout_json":"h.layout_json"},s.region_id,p.shape
      FROM residential_sites s JOIN player_housing h ON s.character_id=h.character_id JOIN regions r ON r.id=s.region_id
      LEFT JOIN residential_parcels p ON p.site_id=s.site_id
      WHERE s.site_id=? AND s.character_id=?`).get(site,id)
    :db.prepare(`SELECT r.name,r.concept AS type,d.cell,d.region_id,g.capacity FROM restaurants r
      JOIN district_sites d ON d.restaurant_id=r.id JOIN regions g ON g.id=d.region_id
      WHERE r.id=? AND r.owner_character_id=? AND r.status='active'`).get(site,id);
    if(!place)throw new ApiError(403,"You can only customize your own property.");
    if(home&&edit&&!loadedPlan&&isCityLot(place.lot))
      requireCityGround(db,id,session??"",String(place.region_id),place.lot);
    if(home&&place.tenure==="family")throw new ApiError(403,"Only your parents can change the family home's exterior.");
    const saved=db.prepare(`SELECT version,design FROM property_exteriors WHERE ${home?"home_id":"restaurant_id"}=?`).get(site);
    let version=Number(saved?.version??0);
    let design:ReturnType<typeof validate>=saved?JSON.parse(String(saved.design)):
      {roof:{styleId:home?"gable":"flat",colorId:"slate"},wallColorId:"cream",
        ...(home?modelFacade(place.type,isCityLot(place.lot)?cityLot(String(place.region_id),Number(place.lot)):undefined):{}),cells:[],objects:[]};
    const rental=place.tenure==="rent";
    const city=home&&isCityLot(place.lot)?{cityLot:true}:{};
    const snapshot=home?{...homeSnapshot(loadedPlan??readResidencePlan(String(place.layout_json),place.tenure,place.type,place.area),true),...city}:undefined;
    const features=snapshot?.buildSite?{hasGarage:!!snapshot.garage,buildSite:true,planWidth:snapshot.width,planHeight:snapshot.height,
      ...(snapshot.garage?{garage:snapshot.garage}:{})}:home?residentialFeatures(place.type,place.area,String(place.region_id),Number(place.lot),snapshot?.levels.length,Number(place.unit_floor)):undefined;
    const yard=snapshot?homeYard(String(place.region_id),Number(place.lot),place.shape,snapshot,features?.hasGarage??true,edit?record(edit.exterior).grounds??design.grounds:design.grounds,design.garageSide):undefined;
    if(edit){
      if(edit.version!==version)throw new ApiError(409,"The exterior changed. Reopen to see the new design.");
      const next=validate(edit.exterior,yard,design.garageSide,design.grounds,home?design:undefined);
      if(rental&&(next.garageSide!==design.garageSide||next.roof.styleId!==design.roof.styleId||next.roof.colorId!==design.roof.colorId||next.wallColorId!==design.wallColorId))
        throw new ApiError(403,"Renters can customize the yard only.");
      check(!snapshot?.buildSite||next.garageSide===design.garageSide,"Move this garage on the floor plan.");
      check(!features||features.hasGarage||next.garageSide===design.garageSide,"This property has no garage to move.");
      if(features&&"apartmentStories" in features)
        throw new ApiError(403,"The apartment grounds and stairwell are shared. Build inside your flat.");
      design=next;
      version++;
      db.prepare(`INSERT INTO property_exteriors(home_id,restaurant_id,version,design) VALUES(?,?,?,?)
        ON CONFLICT DO UPDATE SET version=excluded.version,design=excluded.design`).run(home?site:null,home?null:site,version,JSON.stringify(design));
    }
    let area=String(place.area);
    if(!home){
      const lot=businessLots(String(place.region_id),Number(place.capacity))[Number(place.cell)]!;
      const p=location(lot);
      area=areaAt(p.x,p.z);
    }
    const address=home?residencePoint(String(place.region_id),Number(place.lot)):undefined;
    const flipPlan=address?(address.x%40<20?1:-1)!==address.facing:undefined;
    return {version,name:home?"My home":place.name,style:seed(String(place.type))%10,area,
      ...(home?{yard,regionId:place.region_id,...address,...features,...city}:{}),...(place.shape?{parcelShape:place.shape}:{}),
      stories:snapshot?.levels.length??1,snapshot,flipPlan,rental,exterior:design};
  };
  // The unified builder already runs in the home transaction. Read-only
  // snapshots must never acquire a world write lock or another savepoint.
  return edit&&!db.isTransaction?transaction(db,apply):apply();
}

import {transaction} from "./database.js";
import {areaAt,businessLots,location,seed} from "./district-lots.js";
import {homeSnapshot} from "./home-snapshot.js";
import {readHomePlan} from "./home-layout.js";
import {ApiError,type Database} from "./types.js";

const roofs=["gable","hip","flat","shed","mansard"];
const colors=["cream","sand","terracotta","chestnut","slate","sage","pine","ocean","sky","berry","gold","white"];
const surfaces=["grass","stone","brick","gravel","slate","timber","sand","tile"];
const props=["maple","cypress","palm","cherry","topiary","hedge","lavender","roses","urn","planter","bench",
  "chair","lamp","lantern","fountain","birdbath","mailbox","fence","rock","bistro","sign","bollard"];

export function modelFacade(model:unknown){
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
function grid(value:unknown,limit:number){
  check(Array.isArray(value)&&value.length<=limit,"Too many items in the yard.");
  const used=new Set<number>();
  return value.map(item=>{
    const row=record(item),{x,y}=row;
    check(typeof x==="number"&&Number.isInteger(x)&&x>=0&&x<12&&typeof y==="number"&&Number.isInteger(y)&&y>=0&&y<5,
      "Keep the design inside the yard.");
    check(!used.has(x+12*y),"This space is already taken.");
    used.add(x+12*y);
    return {x,y,row};
  });
}
function validate(raw:unknown,home:boolean,expanded:boolean,priorSide?:string,priorGarden?:string){
  const input=record(raw),roof=record(input.roof);
  // Older clients only send landscaping. Preserve an existing bay when they
  // repaint. Only the two mirrored, clear driveway positions are buildable.
  const garageSide=input.garageSide===undefined?priorSide:option(input.garageSide,["left","right"]);
  check(home||!garageSide,"Only homes have a garage.");
  const grounds=input.grounds===undefined?priorGarden:option(input.grounds,["lawn","orchard","terrace","flowers"]);
  check(expanded||!grounds,"Select a larger home lot to landscape the extra grounds.");
  return {
    ...(garageSide?{garageSide}:{}),
    ...(grounds?{grounds}:{}),
    roof:{styleId:option(roof.styleId,roofs),colorId:option(roof.colorId,colors)},
    wallColorId:option(input.wallColorId,colors),
    cells:grid(input.cells,60).map(({x,y,row})=>({x,y,surfaceId:option(row.surfaceId,surfaces)})),
    objects:grid(input.objects,24).map(({x,y,row})=>{
      check(x!==5&&x!==6&&(!home||x<9),"Keep the entrance and driveway clear.");
      const rotation=row.rotation;
      check(typeof rotation==="number"&&[0,90,180,270].includes(rotation),"Rotate in quarter turns.");
      return {x,y,definitionId:option(row.definitionId,props),rotation,colorId:option(row.colorId,colors)};
    })
  };
}

export function exterior(db:Database,id:string,kind:unknown,site:unknown,edit?:Record<string,unknown>){
  check((kind==="home"||kind==="restaurant")&&typeof site==="string","Choose a property.");
  const home=kind==="home";
  return transaction(db,()=>{
    // Scope grants to the current property, including when a lease changes.
    // A key or permission to move furniture never grants exterior edits.
    const place=home?db.prepare(`SELECT h.listing_id AS type,h.tenure,s.area,s.lot,r.name,h.layout_json,s.region_id,p.shape
      FROM residential_sites s JOIN player_housing h ON s.character_id=h.character_id JOIN regions r ON r.id=s.region_id
      LEFT JOIN residential_parcels p ON p.site_id=s.site_id
      WHERE s.site_id=? AND s.character_id=?`).get(site,id)
    :db.prepare(`SELECT r.name,r.concept AS type,d.cell,d.region_id,g.capacity FROM restaurants r
      JOIN district_sites d ON d.restaurant_id=r.id JOIN regions g ON g.id=d.region_id
      WHERE r.id=? AND r.owner_character_id=? AND r.status='active'`).get(site,id);
    if(!place)throw new ApiError(403,"You can only customize your own property.");
    if(home&&place.tenure==="family")throw new ApiError(403,"Only your parents can change the family home's exterior.");
    const saved=db.prepare(`SELECT version,design FROM property_exteriors WHERE ${home?"home_id":"restaurant_id"}=?`).get(site);
    let version=Number(saved?.version??0);
    let design:ReturnType<typeof validate>=saved?JSON.parse(String(saved.design)):
      {roof:{styleId:home?"gable":"flat",colorId:"slate"},wallColorId:"cream",
        ...(home?modelFacade(place.type):{}),cells:[],objects:[]};
    const rental=place.tenure==="rent";
    if(edit){
      if(edit.version!==version)throw new ApiError(409,"The exterior changed. Reopen to see the new design.");
      const next=validate(edit.exterior,home,!!place.shape,design.garageSide,design.grounds);
      if(rental&&(next.garageSide!==design.garageSide||next.roof.styleId!==design.roof.styleId||next.roof.colorId!==design.roof.colorId||next.wallColorId!==design.wallColorId))
        throw new ApiError(403,"Renters can customize the yard only.");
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
    const snapshot=home?homeSnapshot(readHomePlan(String(place.layout_json),place.tenure),true):undefined;
    const address=home?location(Number(place.lot)):undefined;
    const flipPlan=address?(address.x%40<20?1:-1)!==address.facing:undefined;
    return {version,name:home?"My home":place.name,style:seed(String(place.type))%10,area,
      ...(place.shape?{parcelShape:place.shape,regionId:place.region_id,...address}:{}),
      stories:snapshot?.levels.length??1,snapshot,flipPlan,rental,exterior:design};
  });
}

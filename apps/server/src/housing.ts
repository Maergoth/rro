import {createHash} from "node:crypto";
import {midnight,worldDate} from "./calendar.js";
import {newId,transaction} from "./database.js";
import {construction,encodeHomePlan,furnishings,furnitureById,homeFloors,homePlan,openParcel,prepareHome,saleValue,storageLimit,terraceFittings,type HomeLayout,type OwnedItem} from "./home-layout.js";
import {exteriorDoor,homeSnapshot,readResidencePlan} from "./home-snapshot.js";
import {homeTerms,loanSummary,openLoan,payInstallment} from "./home-loan.js";
import {assertCanShop,assertOffClock,wardrobeSummary} from "./style-shop.js";
import {ApiError,type Database} from "./types.js";
import {houseShares,visitorLimit} from "./home-occupancy.js";
import {reconcileBeds} from "./home-sleep.js";
import {exterior,modelFacade} from "./exterior.js";
import {regionalTime} from "./regional-time.js";
import {wallet} from "./wallet.js";
import {Parlor} from "./parlor.js";
import {requireCityGround,requireSign} from "./property-sign.js";
import {cityHome,cityHouses,cityLot,getCity,isCityLot,localLandFactor,type CityLot} from "./city-world.js";
import {cityPlayer,doorstep} from "./city-presence.js";
import {ensureCityPresence,resumeCity,saveReturn} from "./city-presence-store.js";

import {apartmentUnit,assignAddress,availableAreas,inspectParcel,isApartment,residencePoint,parcelAt,parcelSize,parcelSizes,requestedParcel,residentialFeatures,seed,selectUnit,vacancyMap} from "./district-lots.js";

// Game values are a tenth of our reference prices. Rent is quoted monthly
// in the model and billed weekly, including in a short calendar month.
const models=[
  {id:"studio",name:"Market Studio",width:10,height:8,bonusSlots:1,rent:1200,price:125000,
    description:"A compact living space with a tiled bathroom."},
  {id:"loft",name:"Foundry Loft",width:14,height:10,bonusSlots:1,rent:1600,price:185000,
    description:"Exposed brick, a separate bathroom and an open living area."},
  {id:"cottage",name:"Garden Cottage",width:16,height:14,bonusSlots:2,rent:2000,price:265000,
    description:"A separate bedroom and a tiled kitchen off the living room."},
  {id:"townhouse",name:"Terrace House",width:18,height:16,bonusSlots:3,rent:2500,price:385000,
    description:"Wide living space with room for a home office."},
  {id:"estate",name:"Hillcrest Estate",width:24,height:20,bonusSlots:5,rent:4150,price:740000,
    description:"Walnut floors and two suites off a central hall."},
  {id:"ranch",name:"Juniper Ranch",width:28,height:18,bonusSlots:3,rent:2900,price:450000,
    description:"A single-storey ranch with two private rooms beside a wide, open kitchen."},
  {id:"gallery",name:"Harbor Gallery",width:30,height:22,bonusSlots:5,rent:4950,price:895000,
    description:"A brick gallery with an open ground floor and a split upstairs studio."},
  {id:"manor",name:"Linden Manor",width:36,height:28,bonusSlots:6,rent:6900,price:1280000,
    description:"Two floors of suites around a grand hall, with twin baths and a library wing."},
  {id:"plot",name:"Custom Build",width:22,height:18,bonusSlots:4,rent:0,price:55000,
    description:"Start with empty land. Lay floors and build walls, doors and stairs to suit your plans."}
].map(model=>({...model,floorCount:["townhouse","estate","gallery","manor","plot"].includes(model.id)?2:1}));
const detached={...models[0]!,id:"house",name:"Garden House",
  description:"A furnished home with a private entrance and its own grounds."};

// One half-metre grid follows the legal boundaries of the deed. Its
// centre is independent of both the road entrance and the editor camera.
function cityFoundation(site:CityLot){
  const width=Math.floor(site.width*2),height=Math.floor(site.depth*2);
  return site.lateral?{width:height,height:width}:{width,height};
}

function onParcel(base:typeof models[number],shape:unknown,area:unknown="suburb"){
  const model={...base,objectLimit:storageLimit};
  if(area==="city"){
    if(model.id==="studio")return {...model,width:12,height:8,name:"Studio apartment"};
    if(model.id==="loft")return {...model,width:14,height:9,name:"Loft apartment"};
  }
  if(model.id!=="plot")return model;
  const {across,back}=parcelSize(shape);
  const width=area==="country"?(across===2?56:36):22*across;
  const height=area==="country"?(back===2?44:28):(back===2?34:18);
  return {...model,width,height};
}

const family={
  id:"family",name:"Family home",width:18,height:16,objectLimit:24,bonusSlots:0,floorCount:1,incomePercent:2,
  parents:[{name:"Mom",x:12.5,y:5.5,yaw:-Math.PI/2},{name:"Dad",x:12.5,y:12.5,yaw:Math.PI/2}]
};

function familyPlan(){
  const plan=homePlan({...family,id:"townhouse"});
  const place=(definitionId:string,x:number,y:number,rotation=0)=>{
    plan.objects.push({id:"family-"+plan.objects.length,definitionId,x,y,rotation});
  };
  // The study is the player's bedroom. Family possessions never enter the
  // character's collection, including when an old lease ends with items stored.
  terraceFittings(place,false,true);
  return plan;
}

type Residence={
  shape:string|null;area?:string;lot:number|null;
  character_id:string;version:number;region_id:string|null;listing_id:string|null;tenure:"own"|"rent"|"family"|null;
  price_cents:number;rent_cents:number;due_day:number|null;layout_json:string|null;
  storage_json:string;bonuses_json:string;notice:string;
};
function homeAddress(db:Database,id:string){
  const site=db.prepare(`SELECT s.site_id,s.lot,s.unit_floor,s.address,p.shape,s.area,s.region_id,h.listing_id,
    CASE WHEN s.area='city' AND h.listing_id IN ('studio','loft') THEN
      CASE WHEN NOT coalesce(json_extract(h.layout_json,'$.buildSite'),0)
        THEN 1+coalesce(json_array_length(h.layout_json,'$.upperFloors'),0) END END AS levels
    FROM residential_sites s JOIN player_housing h ON h.character_id=s.character_id
    LEFT JOIN residential_parcels p ON p.site_id=s.site_id WHERE s.character_id=?`).get(id);
  const parcel=site?parcelAt(Number(site.lot),site.shape??"single",site.address,String(site.region_id)):null;
  const apartment=site?.levels?apartmentUnit(site.listing_id,site.area,String(site.region_id),Number(site.lot),Number(site.levels),Number(site.unit_floor)):undefined;
  return {siteId:String(site?.site_id??""),address:parcel?.address??"",parcel,...apartment,
    ...(isCityLot(site?.lot)?{cityLot:true}:{})};
}
function residenceArea(db:Database,id:string) {
  return String(db.prepare("SELECT area FROM residential_sites WHERE character_id=?").get(id)?.area??"suburb");
}
function listings(db:Database,regionId:string,area:unknown,shape:unknown="single",site?:CityLot){
  if(area!=="city"&&area!=="suburb"&&area!=="country")throw new ApiError(400,"Choose a neighbourhood.");
  if(site&&site.area!==area)throw new ApiError(409,"Check the neighbourhood on the sale sign.");
  const region=db.prepare("SELECT name,cost_index FROM regions WHERE id=?").get(regionId);
  if(!region)throw new ApiError(404,"Select a region on the map.");
  const factor=Math.pow(2,(Number(region.cost_index)-72)/40)*(site?localLandFactor(site):({city:1.4,suburb:1,country:.75})[area]);
  const size=parcelSize(shape);
  // Apartments share the land. Private deeds price excess land at the
  // same rate as the neighbouring 56 m squares on the market map.
  const extra=site?(site.model==="studio"?0:Math.max(0,site.width*site.depth/(56*56)-1)):size.squares-1;
  const choices=site?[...models,detached].filter(model=>model.id===site.model):models;
  if(!choices.length)throw new ApiError(409,"This address has no property for sale.");
  return choices.map(model=>{
    const {price,rent,...spec}=onParcel(model,shape,area);
    if(site){
      const plan=cityHome(site)?.layout;
      if(plan)Object.assign(spec,{width:plan.width,height:plan.height,floorCount:homeFloors(plan).length});
      else if(model.id==="plot")Object.assign(spec,cityFoundation(site),{floorCount:1});
      else throw new ApiError(409,"The furnished plan for this home is unavailable.");
      if(site.model==="house")spec.description=(site.homePlan==="terrace"
        ?"Two furnished floors with a study and upstairs bedrooms."
        :"A furnished cottage with a separate bedroom and kitchen.")+
        (site.hasGarage?" Includes a garage.":" Street parking.");
    }
    // The base price includes the first square. Price each adjoining
    // garden at the same local land rate, including when renting.
    const rentCents=rent?100*Math.round((rent+extra*450)*factor*12/520):0;
    // Value the survey, not the density of its construction grid. A roomier
    // country site keeps its original purchase, financing and resale basis.
    const rights=spec.id==="plot"?(size.across===2?36:22)*(size.back===2?28:18)*1100:0;
    const priceCents=10000*Math.round((price+rights+extra*35000)*factor/1000);
    if(isApartment(spec.id,area)){
      spec.description=`${Math.round(spec.width*spec.height*0.25/0.09290304)} sq ft with a shared stairwell, private door and curb parking. ${spec.description}`;
    }
    return {...spec,regionId,area,regionName:String(region.name),rentCents,
      monthlyCents:Math.round(rentCents*52/12),priceCents,terms:homeTerms(priceCents)};
  });
}

export function housingParcels(db:Database,regionId:string,area:string,shape:string){
  const offers=listings(db,regionId,area,shape);
  return {regionId,area,size:parcelSize(shape),listings:offers,...vacancyMap(db,regionId,area,shape)};
}

export function housingOptions(db:Database){
  const offers=db.prepare("SELECT id,capacity FROM regions ORDER BY id").all().flatMap(row=>{
    const region=String(row.id);
    return availableAreas(db,region,Number(row.capacity)).flatMap(area=>listings(db,region,area));
  });
  return {incomePercent:family.incomePercent,listings:offers,parcelSizes};
}

function read(db:Database,id:string){
  return db.prepare(`SELECT h.*,p.shape,s.area,s.lot FROM player_housing h LEFT JOIN residential_sites s ON s.character_id=h.character_id
    LEFT JOIN residential_parcels p ON p.site_id=s.site_id WHERE h.character_id=?`).get(id) as Residence|undefined;
}
function savedCitySite(row:Residence){
  return row.region_id&&isCityLot(row.lot)?cityLot(row.region_id,row.lot):undefined;
}
function unpack(row:Residence):HomeLayout{
  if(!row.layout_json)throw new ApiError(409,"Choose a home first.");
  return readResidencePlan(row.layout_json,row.tenure,row.listing_id,row.area);
}
function storage(row:Residence):OwnedItem[]{return JSON.parse(row.storage_json) as OwnedItem[];}
function possessions(row:Residence){
  // The family template is on loan. Only stored purchases follow the player out.
  const placed=row.layout_json&&row.tenure!=="family"?homeFloors(unpack(row)).flatMap(f=>f.objects):[];
  return [...storage(row),...placed];
}
export function ownedFurniture(db:Database,id:string){
  const row=read(db,id);
  return row?possessions(row).map(piece=>piece.definitionId):[];
}

// Called only by settlement, under its write transaction. Bumping the home
// version prevents an older open builder from discarding a delivery.
export function deliverFurniture(db:Database,id:string,itemId:string,bid:number,now:number){
  const def=furnitureById.get(itemId);
  if(!def?.auctionOnly)return false;
  db.prepare("INSERT OR IGNORE INTO player_housing(character_id) VALUES(?)").run(id);
  const row=read(db,id)!;
  if(possessions(row).length>=storageLimit)return false;
  row.storage_json=JSON.stringify([...storage(row),{id:newId("piece"),definitionId:itemId}]);
  commit(db,row,now,"World auction · "+def.name+" delivered to storage",-bid);
  return true;
}
// Keep this track append-only. Each character earns each prize once. Full
// collections bank deliveries until a sale frees space, even between homes.
const prizes=["coronet-range","solar-shower","crown-toilet","aurora-bath"];
const prizeInterval=3;
export function furnitureProgress(db:Database,id:string){
  const row=db.prepare("SELECT * FROM furniture_merit WHERE character_id=?").get(id);
  const hours=Number(row?.hours??0),delivered=Number(row?.delivered??0);
  const last=Number(row?.last_count??0);
  return {hours,delivered,interval:prizeInterval,shiftId:row?.last_shift??null,
    recent:prizes.slice(delivered-last,delivered).map(key=>furnitureById.get(key)!.name),
    next:furnitureById.get(prizes[delivered]??"")?.name??null,pending:Math.floor(hours/prizeInterval)-delivered};
}

function deliverPrizes(db:Database,id:string,at:number,shift?:string){
  const progress=furnitureProgress(db,id);
  if(progress.pending<=0)return;
  db.prepare("INSERT OR IGNORE INTO player_housing(character_id) VALUES(?)").run(id);
  const row=read(db,id)!;
  const count=Math.min(progress.pending,storageLimit-possessions(row).length);
  if(count<=0)return;
  const awards=prizes.slice(progress.delivered,progress.delivered+count).map(key=>furnitureById.get(key)!);
  row.storage_json=JSON.stringify([...storage(row),...awards.map(p=>({id:newId("piece"),definitionId:p.id}))]);
  commit(db,row,at,"Shift reward · "+awards.map(p=>p.name).join(", ")+" delivered to storage",0);
  db.prepare("UPDATE furniture_merit SET delivered=delivered+?,last_shift=?,last_count=? WHERE character_id=?")
    .run(count,shift??null,count,id);
}

// Under the clock-out transaction, credit only the incremental hours of a
// rejoined shift. Automated tasks never count towards the work requirement.
export function creditFurniture(db:Database,id:string,shift:string,hours:number,at:number){
  const row=db.prepare("SELECT hands_on,prize_hours FROM shift_work WHERE shift_id=? AND character_id=?").get(shift,id);
  if(!row)return;
  const eligible=Math.min(hours,Math.floor(Number(row.hands_on)/3));
  const delta=eligible-Number(row.prize_hours);
  if(delta<=0)return;
  db.prepare("UPDATE shift_work SET prize_hours=? WHERE shift_id=? AND character_id=?").run(eligible,shift,id);
  const maximum=prizeInterval*prizes.length;
  db.prepare(`INSERT INTO furniture_merit(character_id,hours) VALUES(?,?)
    ON CONFLICT(character_id) DO UPDATE SET hours=MIN(?,hours+excluded.hours)`).run(id,Math.min(maximum,delta),maximum);
  deliverPrizes(db,id,at,shift);
}

function proceeds(price:number){return Math.floor(price*9/10);}

export function homeModel(listingId:string,shape:unknown="single",area:unknown="suburb"){
  return listingId==="family"?family:onParcel(listingId==="house"?detached:models.find(m=>m.id===listingId)!,shape,area);
}

export function housingSummary(db:Database,id:string){
  const row=db.prepare(`SELECT listing_id,region_id AS regionId,r.name AS regionName,tenure
    FROM player_housing h JOIN regions r ON r.id=h.region_id WHERE h.character_id=?`).get(id);
  if(!row)return null;
  return {name:homeModel(String(row.listing_id)).name,area:residenceArea(db,id),...homeAddress(db,id),regionId:row.regionId,regionName:row.regionName,tenure:row.tenure};
}

// Only claimed units override the locally generated city. Public landings
// remain visible to everyone. Never send an occupant's ID, private layout
// or inventory to a passer-by without a key or an active invitation.
function cityResidenceRows(db:Database,region:string,viewer:string,now:number){
  return db.prepare(`SELECT s.site_id,s.character_id,s.address,s.lot,s.unit_floor,h.version,h.listing_id,
      h.tenure,h.layout_json,d.design,d.version AS garden,a.visitor_id,v.visit_id
    FROM residential_sites s JOIN player_housing h USING(character_id)
    LEFT JOIN property_exteriors d ON d.home_id=s.site_id
    LEFT JOIN home_access a ON a.owner_id=s.character_id AND a.visitor_id=? AND (a.invite_until IS NULL OR a.invite_until>?)
      AND (SELECT count(*) FROM home_visitors g WHERE g.owner_id=s.character_id AND g.character_id<>s.character_id
        AND g.character_id<>a.visitor_id AND g.expires_at>?)<${visitorLimit}
    LEFT JOIN home_visitors v ON v.owner_id=s.character_id AND v.character_id=? AND v.expires_at>?
    WHERE s.region_id=? AND s.lot>=100000 ORDER BY s.lot,s.unit_floor`).all(viewer,now,now,viewer,now,region);
}

export function cityResidences(db:Database,region:string,viewer:string,now=Date.now()){
  return describeResidences(cityResidenceRows(db,region,viewer,now),region,viewer);
}

// A street report acknowledges the last complete ownership view. A key
// expiring must invalidate that view even when no wall or furniture moved.
// The server always checks access before constructing a changed response.
export function cityResidenceUpdate(db:Database,region:string,viewer:string,now:number,known:unknown){
  const sites=cityResidenceRows(db,region,viewer,now);
  const stamp=sites.map(r=>[r.site_id,r.lot,r.unit_floor,cityLot(region,Number(r.lot)).address,r.version,r.listing_id,r.tenure,
    r.garden,r.character_id,r.visitor_id!=null,r.visit_id!=null]);
  const homesRevision=createHash("sha256").update(JSON.stringify([region,viewer,stamp])).digest("base64url");
  return known===homesRevision?{homesRevision}:{homesRevision,homes:describeResidences(sites,region,viewer)};
}

function describeResidences(sites:ReturnType<typeof cityResidenceRows>,region:string,viewer:string){
  return sites.map(row=>{
    const lot=Number(row.lot),site=cityLot(region,lot);
    const mine=viewer===row.character_id,accessible=mine||!!row.visitor_id||!!row.visit_id;
    const plan=readResidencePlan(String(row.layout_json),row.tenure,row.listing_id,site.area);
    const snapshot={...homeSnapshot(plan,accessible),cityLot:true};
    const used=accessible?new Set(homeFloors(plan).flatMap(floor=>floor.objects.map(o=>o.definitionId))):undefined;
    const features=plan.buildSite?{buildSite:true,planWidth:plan.width,planHeight:plan.height,hasGarage:!!plan.garage,
      ...(plan.garage?{garage:plan.garage}:{})}:
      residentialFeatures(row.listing_id,site.area,region,lot,snapshot.levels.length,Number(row.unit_floor));
    return {lot,cityLot:true,siteId:String(row.site_id),address:site.address,listingId:String(row.listing_id),
      ...(site.tower?{tower:true}:{}),...(site.paved?{paved:true}:{}),
      version:Number(row.version),mine,accessible,ownerId:accessible?String(row.character_id):"",canBuild:mine&&row.tenure==="own",
      ...residencePoint(region,lot),area:site.area,stories:snapshot.levels.length,snapshot,...features,
      ...(plan.buildSite?{foundation:{x:site.x+site.width/2,z:site.z+site.depth/2}}:{}),
      ...(used?{layout:plan,furniture:furnishings.filter(def=>used.has(def.id))}:{}),
      exteriorVersion:Number(row.garden??0),exterior:row.design?JSON.parse(String(row.design)):modelFacade(row.listing_id,site)??{}};
  });
}

// Only this visitor sees the surveyed shell. Do not allocate a site, grant a
// key, claim the land or populate the preview with their stored belongings.
function tourAt(parcel:ReturnType<typeof inspectParcel>,offer:ReturnType<typeof listings>[number],plan:HomeLayout,floor:number){
  const {lot,shape,address,area}=parcel;
  const hour=Number(regionalTime(offer.regionId).localTime.slice(0,2));
  const city=isCityLot(lot)?{cityLot:true}:{};
  const snapshot={...homeSnapshot(plan,true),...city};
  const stories=snapshot.levels.length;
  return {tour:true,id:"tour-"+lot,kind:"home",residential:true,mine:false,accessible:true,ownerId:"",
    ...residencePoint(offer.regionId,lot),address,area,parcelShape:shape,name:offer.name,style:seed(offer.id)%10,lit:hour<6||hour>=18,
    stories,snapshot,...city,exterior:modelFacade(offer.id,isCityLot(lot)?cityLot(offer.regionId,lot):undefined)??{},
    ...("tower" in parcel?{tower:true}:{}),...("paved" in parcel?{paved:true}:{}),
    ...residentialFeatures(offer.id,area,offer.regionId,lot,stories,floor),
    ...(plan.buildSite?{customLot:true,buildSite:true,planWidth:plan.width,planHeight:plan.height}:{})};
}

// The phone compares the nearest actual address of each model and land
// size. It can route to a sign, but only the sign can start a purchase.
function cityListings(db:Database,viewer:string,region:string,area?:string,starting=false){
  const city=getCity(region),player=cityPlayer(db,viewer);
  const [x,z]=player?.regionId===region?[player.x,player.z]:city.trip.unit.sign;
  // Before a player has moved in there is no meaningful nearest address.
  // Keep a stable sample per character from every part of this region.
  const selection=starting?seed(viewer+"/"+region):0;
  const occupied=new Map<number,Set<number>>();
  for(const row of db.prepare("SELECT lot,unit_floor FROM residential_sites WHERE region_id=? AND lot>=100000").all(region)){
    const key=Number(row.lot),units=occupied.get(key)??new Set<number>();
    units.add(Number(row.unit_floor));
    occupied.set(key,units);
  }
  const nearest=new Map<string,{site:CityLot;distance:number}>();
  for(const collection of [city.ordinary,city.lots,city.belt.lots])for(const site of collection){
    if(area!==undefined&&site.area!==area)continue;
    const units=occupied.get(site.lot);
    if(units&&(units.has(0)||units.size>=site.stories-1))continue;
    const key=starting?[site.model,site.homePlan,site.stories,site.area,
      Math.floor(site.centerX/4000),Math.floor(site.centerZ/3000),site.width*site.depth<300?"compact":"wide"].join("/"):
      [site.model,site.homePlan,site.stories,site.width,site.depth].join("/");
    const distance=starting?seed(String(selection^site.lot)):(site.sign[0]-x)**2+(site.sign[1]-z)**2;
    if(distance<(nearest.get(key)?.distance??Infinity))nearest.set(key,{site,distance});
  }
  return [...nearest.values()].sort((a,b)=>a.distance-b.distance).map(({site})=>{
    const parcel=inspectParcel(db,region,site.lot,site.shape);
    return {...listings(db,region,site.area,site.shape,site)[0]!,parcel,address:parcel.address,stories:site.stories};
  });
}

export function housing(db:Database,id:string,regionId?:string,preview?:string,area?:string,shape?:string,streetLot?:number,requestedFloor?:number,cityMarket=false,starting=false){
  const row=read(db,id);
  const region=regionId||row?.region_id||String(db.prepare("SELECT home_region_id FROM characters WHERE id=?").get(id)?.home_region_id??"us-mid-atlantic");
  const currentArea=residenceArea(db,id);
  const parcel=streetLot===undefined?undefined:inspectParcel(db,region,streetLot,shape??"single");
  const site=isCityLot(streetLot)?cityLot(region,streetLot):undefined;
  if(requestedFloor!==undefined&&(!parcel||preview===undefined))throw new ApiError(400,"Choose an apartment to tour.");
  const floor=parcel&&preview!==undefined?selectUnit(parcel,preview,requestedFloor):0;
  const offers=listings(db,region,parcel?.area??area??currentArea,shape,site).filter(model=>!parcel?.sharedModel||model.id===parcel.sharedModel);
  const tour=offers.find(m=>m.id===preview);
  if(preview!==undefined&&!tour)throw new ApiError(404,"This home is unavailable.");
  const sample=tour?surveyPlan(tour,site):undefined;
  const tourSite=tour&&parcel&&sample?tourAt(parcel,tour,sample,floor):undefined;
  const plan=row?.region_id&&!tour?unpack(row):undefined;
  const loan=row?.tenure==="own"&&!tour?loanSummary(db,id):null;
  const home=tour ? {
    ...tour,listingId:tour.id,tenure:"preview",saleCents:0,nextRentAt:null,layout:sample!,
    ...(tourSite?{parcel,address:tourSite.address,floorCount:tourSite.stories,...(site?{cityLot:true}:{}),
      ...("apartmentFloor" in tourSite?{apartmentFloor:tourSite.apartmentFloor,apartmentStories:tourSite.apartmentStories}:{})}:{})
  }:row?.tenure==="family" ? {
    ...family,...housingSummary(db,id)!,listingId:"family",rentCents:0,monthlyCents:0,priceCents:0,saleCents:0,nextRentAt:null,layout:plan!
  }:row?.region_id ? {
    ...listings(db,row.region_id,currentArea,row.shape??"single",savedCitySite(row)).find(m=>m.id===row.listing_id)!,
    width:plan!.width,height:plan!.height,listingId:row.listing_id,...homeAddress(db,id),tenure:row.tenure,rentCents:row.rent_cents,loan,
    ...(row.tenure==="own"?{priceCents:row.price_cents}:{}),saleCents:row.tenure==="own"?proceeds(row.price_cents)-(loan?.balanceCents??0):0,
    nextRentAt:row.due_day===null?null:midnight(row.due_day),layout:plan!,floorCount:homeFloors(plan!).length
  }:null;
  const outside=plan&&home&&"siteId" in home&&home.siteId&&row?.tenure!=="family"?
    exterior(db,id,"home",home.siteId,undefined,plan):undefined;
  const history=db.prepare(`SELECT occurred_at AS at,description,amount_cents AS amountCents
    FROM housing_receipts WHERE character_id=? ORDER BY version DESC LIMIT 12`).all(id);
  return {version:row?.version??0,area:offers[0]!.area,...(parcel?{streetParcel:parcel}:{}),regionId:region,cashCents:wallet(db,id).cashCents,listings:offers,home,parcelSizes,
    ...(cityMarket&&!parcel&&!tour&&!home&&db.prepare("SELECT 1 FROM characters WHERE id=? AND home_region_id=?").get(id,region)?{familyRate:family.incomePercent}:{}),
    ...(cityMarket&&!parcel&&!tour?{cityListings:cityListings(db,id,region,area,starting)}:{}),
    preview:!!tour,...(tourSite?{tourSite}:{}),...(outside?{outside}:{}),furniture:furnishings,construction,storageLimit,inventory:row&&!tour?storage(row):[],
    wardrobe:wardrobeSummary(db,id,plan?{owner:id,layout:plan}:undefined),
    ...(plan?houseShares(db,id):{bonuses:{} as Record<string,number>}),
    history,notice:row?.notice??""};
}

// Layout, ownership and the shared balance are committed in one SQLite transaction.
// Never accept a client price, character, home size or stat contribution.
function commit(db:Database,row:Residence,now:number,description:string,amount:number){
  const id=row.character_id;
  if(amount&&!db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=? AND cash_cents+?>=0").run(amount,id,amount).changes)
    throw new ApiError(409,"Your account cannot cover this purchase.");
  db.prepare(`UPDATE player_housing SET version=version+1,region_id=?,listing_id=?,tenure=?,price_cents=?,rent_cents=?,
    due_day=?,layout_json=?,storage_json=?,bonuses_json=?,notice=? WHERE character_id=?`)
    .run(row.region_id,row.listing_id,row.tenure,row.price_cents,row.rent_cents,row.due_day,row.layout_json,
      row.storage_json,row.bonuses_json,description,id);
  db.prepare("INSERT INTO housing_receipts(character_id,version,occurred_at,description,amount_cents) VALUES(?,?,?,?,?)")
    .run(id,row.version+1,now,description,amount);
  // A busy builder can save hundreds of edits. Keep the recent activity
  // shown by the market without accumulating a row for every edit forever.
  db.prepare("DELETE FROM housing_receipts WHERE character_id=? AND version<=?").run(id,row.version+1-12);
}

// Called inside character checkout or the owner's visit transaction. An
// existing lease, home, or stored collection must survive sign-in unchanged.
export function ensureResidence(db:Database,id:string,now:number,regionId?:string,area?:unknown,choice?:unknown){
  const prior=read(db,id);
  if(prior?.tenure)return;
  const region=regionId??String(db.prepare("SELECT home_region_id FROM characters WHERE id=?").get(id)?.home_region_id??"us-mid-atlantic");
  const capacity=db.prepare("SELECT capacity FROM regions WHERE id=?").get(region);
  if(!capacity)throw new ApiError(404,"Select a region on the map.");
  const parcel=requestedParcel(choice,region)??cityListings(db,id,region).find(p=>p.id==="house")?.parcel;
  if(!parcel||!isCityLot(parcel.lot)||cityLot(region,parcel.lot).model!=="house")
    throw new ApiError(409,"Choose an available family home.");
  const category=cityLot(region,parcel.lot).area;
  if(choice&&area!==undefined&&area!==category)throw new ApiError(409,"Refresh the address on your map.");
  if(!prior)db.prepare("INSERT INTO player_housing(character_id) VALUES(?)").run(id);
  const row=prior??read(db,id)!;
  assignAddress(db,id,region,category,parcel,now,"house");
  row.tenure="family";
  row.region_id=region;
  row.listing_id=family.id;
  row.layout_json=JSON.stringify(familyPlan());
  commit(db,row,now,"Moved in with parents",0);
}

export function chooseStartingHome(db:Database,id:string,choice:Record<string,unknown>,now=Date.now()){
  const {action,regionId,area}=choice;
  if(typeof regionId!=="string"||!regionId)throw new ApiError(400,"Choose a home region.");
  if(read(db,id)?.tenure)throw new ApiError(409,"You already have a home.");
  let site:CityLot;
  if(action==="family"){
    ensureResidence(db,id,now,regionId,area,choice.parcel);
    site=cityLot(regionId,Number(read(db,id)!.lot));
  }else if(action==="visit"){
    // Selecting a first address buys nothing. Persist only the public
    // pavement so even a disconnect before the first frame returns here.
    const parcel=requestedParcel(choice.parcel,regionId);
    if(!parcel||!isCityLot(parcel.lot))throw new ApiError(400,"Choose a listed address.");
    site=cityLot(regionId,parcel.lot);
    if(site.area!==area)throw new ApiError(409,"Refresh the address on your map.");
    inspectParcel(db,regionId,site.lot,site.shape);
  }else throw new ApiError(409,"Visit the sale sign to buy or rent a home.");
  const {x,y,z,yaw}=doorstep(site);
  ensureCityPresence(db);
  saveReturn(db).run(id,regionId,site.revision,x,y,z,yaw);
  resumeCity(db).run(id,regionId);
  db.prepare("UPDATE characters SET home_region_id=?,home_country_id=(SELECT country_id FROM regions WHERE id=?) WHERE id=?")
    .run(regionId,regionId,id);
}

// Only the earning character contributes. Deposits, starting cash and the
// rest of the roster's shared balance never enter this calculation.
export function creditShiftIncome(db:Database,id:string,gross:number){
  if(gross<=0)return 0;
  const atHome=db.prepare("SELECT 1 FROM player_housing WHERE character_id=? AND tenure='family'").get(id);
  const contribution=atHome?Math.round(gross*family.incomePercent/100):0;
  db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(gross-contribution,id);
  return contribution;
}

function pack(row:Residence){
  const packed=homeFloors(unpack(row)).flatMap((f,floor)=>f.objects.map(obj=>({...obj,floor})));
  row.storage_json=JSON.stringify([...storage(row),...packed].filter(item=>!item.id.startsWith("deed-")));
  row.region_id=null;
  row.listing_id=null;
  row.tenure=null;
  row.due_day=null;
  row.price_cents=0;
  row.rent_cents=0;
  row.bonuses_json="{}";
  row.layout_json=null;
}

function surveyPlan(offer:ReturnType<typeof listings>[number],site?:CityLot){
  const layout=site&&cityHome(site)?.layout;
  if(!layout)return homePlan(offer);
  return deedPlan(layout);
}

function deedPlan(layout:HomeLayout){
  // The catalog is shared across cities. A saved plan must never mutate
  // another preview. Fixtures can be moved or stored but convey with the
  // deed, so cycling through short leases cannot mint saleable inventory.
  const plan=structuredClone(layout);
  for(const level of homeFloors(plan))for(const item of level.objects)item.id="deed-"+item.id;
  return plan;
}

// Only the exact, unedited layouts shipped with the earlier street
// catalogue qualify. A moved chair, stored fixture, changed switch or
// painted panel makes a home ineligible. Preserve all IDs used by beds,
// cabinets and wardrobes, and do not repack the resident's inventory.
export function retrofitStockHomes(db:Database){
  if(!db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES ('fitted_kitchens_v2','1')").run().changes)return;
  const stock=new Map<string,()=>HomeLayout>([
    ["016a77431f776a8269f30ba193aa7d49def5e89fc9ccb32a9a01c509396db968",familyPlan],
    ["f49998479ef19708fbe35fac1cbbb8b5e596809f396cd0246cf8ee6f01c9606f",()=>deedPlan(cityHouses.studio.layout)],
    // The first fitted studio had cooking appliances but no serving surface.
    ["0b910501e5fd1c576880d388d99525f697da2ae7e5f19985aca97f450e150df6",()=>deedPlan(cityHouses.studio.layout)],
    ["94b3fc2fc5b23291bf7669613af13f1f025b4cb672ec649bd9f12f4aadfc9c26",()=>deedPlan(cityHouses.cottage.layout)],
    ["09fb33f95844d6ef1688356c6484155c8cc746dac4ecb703643946e1cb23f796",()=>deedPlan(cityHouses.terrace.layout)],
    ["bf6943befdfd478fa84ad1c9d98f2419327445a641c70f3a4d763db063a85982",()=>deedPlan(cityHouses.manors[0]!.layout)],
    ["015d4702813d5f9b81f83860deb704ca13e411a1bb4ae659a3637528f950104a",()=>deedPlan(cityHouses.manors[1]!.layout)],
    ["e5d93b28c2c9639246e7dc911c21aa3f8ae00edcefe83dfa75e82c3983847d74",()=>deedPlan(cityHouses.manors[2]!.layout)]
  ]);
  const read=db.prepare("SELECT listing_id,layout_json,json_array_length(storage_json) AS stored FROM player_housing WHERE character_id=?");
  const save=db.prepare("UPDATE player_housing SET layout_json=?,bonuses_json=?,version=version+1 WHERE character_id=?");
  for(const {character_id} of db.prepare("SELECT character_id FROM player_housing WHERE listing_id IN ('family','studio','house','manor')").all()){
    const row=read.get(character_id!)!;
    const json=String(row.layout_json);
    const replacement=stock.get(createHash("sha256").update(json).digest("hex"));
    if(!replacement)continue;
    const plan=replacement();
    const ids=new Map(homeFloors(plan).flatMap(f=>f.objects.map(o=>[o.id,o.definitionId] as const)));
    if(ids.size+Number(row.stored)>storageLimit||homeFloors(JSON.parse(json)).some(f=>f.objects.some(o=>ids.get(o.id)!==o.definitionId)))continue;
    const bonuses=prepareHome(homeModel(String(row.listing_id)),plan,[],false,plan).bonuses;
    save.run(encodeHomePlan(plan),JSON.stringify(bonuses),character_id!);
  }
}

// Try the previous spots once on arrival. Only server-packed belongings have
// coordinates. Explicitly stored items stay put, including any that no longer fit.
function furnish(row:Residence,offer:ReturnType<typeof listings>[number],site?:CityLot){
  const plan=surveyPlan(offer,site),floors=homeFloors(plan);
  const items=storage(row) as (OwnedItem&{floor?:number;x:number;y:number;rotation:number})[];
  if(site){
    if(items.length+floors.reduce((n,f)=>n+f.objects.length,0)>storageLimit)
      throw new ApiError(409,"Make room in storage for the furniture included with this home.");
    const edit=prepareHome(offer,plan,items,row.tenure==="rent",plan);
    row.layout_json=encodeHomePlan(edit.layout);
    row.storage_json=JSON.stringify(edit.storage);
    row.bonuses_json=JSON.stringify(edit.bonuses);
    return;
  }
  // Downsizing can put hundreds of previous positions outside the new floor.
  // Leave those packed without trying a series of full layout validations.
  const fitting=items.filter(o=>{
    const floor=o.floor===undefined?undefined:floors[o.floor],def=furnitureById.get(o.definitionId);
    return floor&&def&&o.x+(o.rotation%180?def.height:def.width)<=floor.width
      &&o.y+(o.rotation%180?def.width:def.height)<=floor.height;
  });
  if(offer.id==="plot"||!fitting.length){
    row.layout_json=JSON.stringify(plan);
    return;
  }
  const draft=structuredClone(plan),target=homeFloors(draft);
  const apply=()=>prepareHome(offer,plan,items,row.tenure==="rent",draft);
  const attempt=(start:number,end:number):void=>{
    if(start>=end)return;
    for(let i=start;i<end;i++)target[fitting[i]!.floor!]!.objects.push(fitting[i]!);
    try{apply();}
    catch(error){
      if(!(error instanceof ApiError)||error.status!==400)throw error;
      for(let i=end-1;i>=start;i--)target[fitting[i]!.floor!]!.objects.pop();
      if(end-start>1){
        const mid=Math.floor((start+end)/2);
        attempt(start,mid);
        attempt(mid,end);
      }
    }
  };
  attempt(0,Math.min(fitting.length,offer.objectLimit));
  const edit=apply();
  if(edit.cost)throw new ApiError(409,"Stored furniture could not be moved at no charge.");
  row.layout_json=encodeHomePlan(edit.layout);
  row.storage_json=JSON.stringify(edit.storage);
  row.bonuses_json=JSON.stringify(edit.bonuses);
}

// A second player can enter the preview footprint between aiming and saving.
function checkVisitors(db:Database,owner:string,editor:string,before:HomeLayout,after:HomeLayout,now:number){
  const others=db.prepare("SELECT x,y,floor FROM home_visitors WHERE owner_id=? AND character_id<>? AND expires_at>?")
    .all(owner,editor,now);
  if(!others.length)return;
  const stair=after.stairs;
  if(stair&&(stair.x!==before.stairs?.x||stair.y!==before.stairs?.y)
    &&others.some(({x,y})=>Number(x)>stair.x-.35&&Number(x)<stair.x+stair.width+.35
      &&Number(y)>stair.y-.35&&Number(y)<stair.y+stair.height+.35))
    throw new ApiError(409,"Someone is standing on the proposed stairs or landing.");
  const priorFloors=homeFloors(before);
  for(const [index,level] of homeFloors(after).entries()){
    const prior=new Map(priorFloors[index]?.objects.map(o=>[o.id,o]));
    for(const obj of level.objects){
      const prev=prior.get(obj.id);
      if(prev && prev.x===obj.x && prev.y===obj.y && prev.rotation===obj.rotation)continue;
      const def=furnitureById.get(obj.definitionId)!;
      if(def.carpet)continue;
      const width=obj.rotation%180?def.height:def.width,height=obj.rotation%180?def.width:def.height;
      if(others.some(({x,y,floor})=>floor===index&&Number(x)>obj.x-.35&&Number(x)<obj.x+width+.35&&Number(y)>obj.y-.35&&Number(y)<obj.y+height+.35))
        throw new ApiError(409,"Someone is standing there. Wait for them to move.");
    }
  }
}

// Called inside the authenticated visit transaction. The visitor gets no
// inventory, purchasing or building authority, even in an owned home.
export function rearrangeHome(db:Database,owner:string,editor:string,name:string,version:unknown,layout:unknown,now:number){
  Parlor.checkHomeEdit(db,editor,owner);
  const row=read(db,owner);
  if(!row || row.version!==version)throw new ApiError(409,"The home changed. Refresh before saving.");
  if(row.tenure==="family")throw new ApiError(403,"Family furniture stays in place.");
  const plan=unpack(row);
  if(!layout || typeof layout!=="object" || Array.isArray(layout))throw new ApiError(400,"Provide your furniture layout.");
  const input:Record<string,unknown>={cells:plan.cells,walls:plan.walls,...layout};
  if(Array.isArray(input.upperFloors)){
    if(input.upperFloors.length!==(plan.upperFloors?.length??0))throw new ApiError(400,"Choose an existing floor.");
    input.upperFloors=input.upperFloors.map((change,index)=>{
      if(!change||typeof change!=="object"||Array.isArray(change))throw new ApiError(400,"Provide your furniture layout.");
      return {...plan.upperFloors![index],...change};
    });
  }
  const edit=prepareHome({...homeModel(row.listing_id!,row.shape??"single"),parcelShape:savedCitySite(row)?"city":row.shape},plan,[],true,input);
  const before=homeFloors(plan);
  if(edit.cost || edit.storage.length || homeFloors(edit.layout).some((level,n)=>level.cells.some((c,i)=>c.surfaceId!==before[n]!.cells[i]!.surfaceId)))
    throw new ApiError(403,"You can only rearrange furniture already in the room.");
  checkVisitors(db,owner,editor,plan,edit.layout,now);
  row.layout_json=encodeHomePlan(edit.layout);
  commit(db,row,now,name+" rearranged the furniture",0);
}

// Charge by civil due date, including missed boundaries in order across a roster.
// A failed renewal never partially debits the wallet or destroys a collection.
export function settleHousing(db:Database,now=Date.now()){
  const today=worldDate(now).ordinal;
  const next=db.prepare(`SELECT character_id,due_day FROM player_housing WHERE due_day<=?
    UNION ALL SELECT character_id,due_day FROM home_loans WHERE due_day<=?
    ORDER BY due_day,character_id LIMIT 1`);
  if(!next.get(today,today))return;
  transaction(db,()=>{
    let due;
    while((due=next.get(today,today))){
      const row=read(db,String(due.character_id))!;
      const day=Number(due.due_day);
      const listingId=row.listing_id;
      const name=homeModel(listingId!).name;
      const cash=wallet(db,row.character_id).cashCents;
      if(row.tenure==="own"){
        const loan=loanSummary(db,row.character_id)!;
        if(cash>=loan.dueCents){
          const final=payInstallment(db,row.character_id);
          commit(db,row,midnight(day),name+(final?" · loan paid off":" · monthly payment"),-loan.dueCents);
        }else{
          const net=proceeds(row.price_cents)-loan.balanceCents;
          pack(row);
          commit(db,row,midnight(day),"Payment missed. Home sold, loan cleared and belongings stored.",net);
        }
      }else if(cash>=row.rent_cents){
        row.due_day=day+7;
        commit(db,row,midnight(day),name+" · weekly rent",-row.rent_cents);
      }else{
        pack(row);
        commit(db,row,midnight(day),"Rent was short. Your lease ended and your furniture is in storage.",0);
      }
    }
  });
}

// Public checkout follows the same sign the player can reach on foot. Starting
// housing is assigned separately, before the character has a street presence.
export function housingCheckout(db:Database,id:string,session:string,body:Record<string,unknown>,now=Date.now()){
  if(body.action==="save"){
    const address=db.prepare("SELECT region_id,lot FROM residential_sites WHERE character_id=?").get(id);
    if(address&&isCityLot(address.lot)){
      if(body.regionId!==address.region_id)throw new ApiError(409,"Check your home address.");
      const ground=requireCityGround(db,id,session,String(address.region_id),address.lot,now);
      return changeHousing(db,id,body,now,ground);
    }
  }
  if(body.action==="buy"||body.action==="rent"){
    const parcel=requestedParcel(body.parcel,body.regionId);
    const home=read(db,id);
    const conversion=body.action==="buy"&&home?.tenure==="rent"&&home.region_id===body.regionId&&
      home.listing_id===body.listingId&&(body.area===undefined||body.area===residenceArea(db,id))&&
      (!parcel||parcel.lot===homeAddress(db,id).parcel?.lot)&&
      (body.apartmentFloor===undefined||body.apartmentFloor===homeAddress(db,id).apartmentFloor);
    if(!conversion)requireSign(db,id,session,body.regionId,parcel?.lot,now);
  }
  return changeHousing(db,id,body,now);
}

export function changeHousing(db:Database,id:string,body:Record<string,unknown>,now=Date.now(),ground?:ReturnType<typeof requireCityGround>){
  return transaction(db,()=>{
    assertCanShop(db,id);
    assertOffClock(db,id);
    if(body.action!=="sell-item" && body.action!=="pay-off")Parlor.checkHomeEdit(db,id,id);
    db.prepare("INSERT OR IGNORE INTO player_housing(character_id) VALUES(?)").run(id);
    const row=read(db,id)!;
    if(row.version!==body.version)throw new ApiError(409,"Your home changed. Reopen Homes to refresh.");
    if(typeof body.regionId!=="string")throw new ApiError(400,"Choose a region.");
    const currentArea=residenceArea(db,id);
    const parcel=requestedParcel(body.parcel,body.regionId);
    const area=body.area===undefined?currentArea:body.area;
    const sameModel=row.listing_id===body.listingId&&row.region_id===body.regionId&&currentArea===area;
    const same=sameModel&&(!parcel||parcel.lot===homeAddress(db,id).parcel?.lot)&&
      (body.apartmentFloor===undefined||body.apartmentFloor===homeAddress(db,id).apartmentFloor);
    const site=parcel&&isCityLot(parcel.lot)?cityLot(body.regionId,parcel.lot):undefined;
    const offers=listings(db,body.regionId,area,parcel?.shape??(same?row.shape:null)??"single",site);
    function confirm(description:string,amount:number){
      // The quote can reject a changed price. Only server data sets the amount.
      if(body.expectedCents!==undefined && body.expectedCents!==amount)
        throw new ApiError(409,"The price changed. Reopen Homes to review the new total.");
      commit(db,row,now,description,amount);
    }
    switch(body.action){
      case "family":{
        if(row.tenure)throw new ApiError(409,"Move out of your previous home first.");
        if(!db.prepare("SELECT 1 FROM characters WHERE id=? AND home_region_id=?").get(id,body.regionId))
          throw new ApiError(409,"Choose your home region to move in with family.");
        ensureResidence(db,id,now,body.regionId,"suburb");
        return housing(db,id,body.regionId);
      }
      case "buy":
      case "rent":{
        const offer=offers.find(m=>m.id===body.listingId);
        const rent=body.action==="rent";
        if(!offer||rent&&!offer.rentCents)throw new ApiError(400,"Choose an available home.");
        const convert=!rent&&row.tenure==="rent"&&same;
        if(convert&&savedCitySite(row)&&(!site||(site.model==="studio"&&body.apartmentFloor===undefined)))
          throw new ApiError(409,"Review this rental address before buying.");
        if(body.apartmentFloor!==undefined&&!parcel)throw new ApiError(400,"Choose the apartment address.");
        const floor=parcel&&!convert&&body.apartmentFloor!==undefined?
          selectUnit(inspectParcel(db,offer.regionId,parcel.lot,parcel.shape),offer.id,body.apartmentFloor):0;
        if(convert&&parcel&&parcel.shape!==(row.shape??"single"))throw new ApiError(409,"Review your current rental lot before buying.");
        const finance=body.payment==="loan";
        if((body.payment!==undefined&&body.payment!=="cash"&&!finance)||(finance&&rent))
          throw new ApiError(400,"Choose a valid way to pay.");
        const move=!!row.tenure&&row.tenure!=="family"&&!convert;
        if(move&&(body.move!==true||same))throw new ApiError(409,"Review your move before replacing this home.");
        if((move||finance||parcel)&&!Number.isSafeInteger(body.expectedCents))throw new ApiError(409,"Review the total before continuing.");
        const credit=move&&row.tenure==="own"?proceeds(row.price_cents)-(loanSummary(db,id)?.balanceCents??0):0;
        if(row.tenure==="family"||move){
          // Release the address, visitors and keys together. A failed
          // purchase rolls back the entire transition, including this step.
          if(move)pack(row);
          db.prepare("UPDATE player_housing SET tenure=NULL,listing_id=NULL,region_id=NULL,layout_json=NULL,due_day=NULL WHERE character_id=?").run(id);
        }
        row.region_id=offer.regionId;
        row.listing_id=offer.id;
        row.tenure=rent?"rent":"own";
        row.price_cents=offer.priceCents;
        row.rent_cents=offer.rentCents;
        row.due_day=rent?worldDate(now).ordinal+7:null;
        if(!convert){
          assignAddress(db,id,offer.regionId,offer.area,parcel,now,offer.id,floor);
          furnish(row,offer,site);
        }
        const debit=finance?openLoan(db,id,offer.priceCents,worldDate(now).ordinal,body.loanTotalCents):rent?offer.rentCents:offer.priceCents;
        confirm((move?"Moved · ":"")+(rent?"Rented ":finance?"Financed ":"Bought ")+offer.name,credit-debit);
        break;
      }
      case "pay-off":{
        const loan=loanSummary(db,id);
        if(!loan||row.tenure!=="own"||body.expectedCents!==-loan.balanceCents)
          throw new ApiError(409,"Review the remaining loan balance.");
        db.prepare("DELETE FROM home_loans WHERE character_id=?").run(id);
        confirm("Home loan paid off",-loan.balanceCents);
        break;
      }
      case "move-out":
      case "sell":{
        const sale=body.action==="sell";
        if(row.tenure!==(sale?"own":"rent"))throw new ApiError(409,"This home cannot be released that way.");
        const amount=sale?proceeds(row.price_cents)-(loanSummary(db,id)?.balanceCents??0):0;
        pack(row);
        confirm((sale?"Home sold":"Lease ended")+". Furniture moved to storage.",amount);
        break;
      }
      case "sell-item":{
        const items=storage(row),piece=items.find(o=>o.id===body.itemId);
        const def=piece&&furnitureById.get(piece.definitionId);
        if(!piece||!def)throw new ApiError(409,"Select a piece in storage.");
        if(piece.id.startsWith("deed-"))throw new ApiError(409,"This furnishing stays with the home.");
        const refund=saleValue(def.id);
        row.storage_json=JSON.stringify(items.filter(o=>o!==piece));
        confirm("Sold "+def.name,refund);
        deliverPrizes(db,id,now);
        break;
      }
      case "save":{
        if(row.tenure==="family")throw new ApiError(403,"Family furniture stays in place.");
        const plan=unpack(row);
        const apartment=!plan.buildSite&&isApartment(row.listing_id,currentArea);
        if(body.expandLot===true){
          if(row.tenure!=="own"||plan.buildSite)throw new ApiError(403,"Choose an owned house to open its lot.");
          if(apartment)
            throw new ApiError(403,"The apartment grounds and stairwell are shared. Build inside your flat.");
          if(body.outside!==undefined||body.saleIds!==undefined||body.layout!==undefined)
            throw new ApiError(400,"Save other changes before opening the lot.");
          const city=savedCitySite(row);
          const parcel=city?cityFoundation(city):homeModel("plot",row.shape??"single",currentArea);
          // Leave the approach on the same side when the walls become editable.
          const offset=city?.lateral?city.centerX-city.x-city.width/2:city?city.centerZ-city.z-city.depth/2:0;
          const front=city?Math.round(parcel.height/2+2*offset*city.facing-3):undefined;
          // Match the stock porch pivot to the nearest half-metre column.
          const axis=city?.lateral?-city.centerZ:city?.centerX??0;
          const inward=(axis%40+40)%40<20?1:-1;
          const across=city?.model==="house"?Math.round(1.6*inward*city.facing):0;
          const {layout,dx,dy}=openParcel(plan,parcel,front,across);
          // A new coordinate frame is a shared change. Preserve positions,
          // occupancy, stair landings and piece IDs without selling anything.
          db.prepare("UPDATE home_visitors SET map_width=?,map_height=?,x=x+?,y=y+? WHERE owner_id=?")
            .run(layout.width,layout.height,dx,dy,id);
          row.layout_json=encodeHomePlan(layout);
          reconcileBeds(db,id,layout);
          confirm("Opened the full lot for building",0);
          break;
        }
        const spec=homeModel(row.listing_id!,row.shape??"single");
        const edit=prepareHome({...spec,parcelShape:savedCitySite(row)?"city":row.shape},plan,storage(row),row.tenure==="rent",body.layout,body.saleIds);
        if(savedCitySite(row)&&!ground)
          throw new ApiError(409,"Stand on your property to save construction.");
        if(apartment&&(homeFloors(edit.layout).length!==homeFloors(plan).length||edit.layout.walls.some(w=>exteriorDoor(edit.layout,w))))
          throw new ApiError(403,"Keep the apartment on its own floors with one door to the landing.");
        if((edit.saleCents||body.expectedSaleCents!==undefined)
          &&(body.expectedSaleCents!==edit.saleCents||body.expectedCents!==edit.saleCents-edit.cost))
          throw new ApiError(409,"Review the furniture sale and the new total before saving.");
        checkVisitors(db,id,id,plan,edit.layout,now);
        reconcileBeds(db,id,edit.layout);
        const floorCount=homeFloors(edit.layout).length;
        if(floorCount!==homeFloors(plan).length)
          db.prepare("UPDATE home_visitors SET floor_count=? WHERE owner_id=?").run(floorCount,id);
        row.storage_json=JSON.stringify(edit.storage);
        row.layout_json=encodeHomePlan(edit.layout);
        row.bonuses_json=JSON.stringify(edit.bonuses);
        const label=edit.constructionCents?"Home construction"+(edit.cost>edit.constructionCents?" and furniture":""):edit.cost?"Purchased furniture":"Home updated";
        confirm(edit.saleCents?(edit.cost?label+" and sold furniture":"Sold furniture"):label,edit.saleCents-edit.cost);
        // Both revisions, the wallet and all inventory changes commit together.
        // The deed chooses the property. A submitted site ID never does.
        if(body.outside!==undefined){
          if(!body.outside||typeof body.outside!=="object"||Array.isArray(body.outside))
            throw new ApiError(400,"Provide a yard design and its version.");
          exterior(db,id,"home",homeAddress(db,id).siteId,body.outside as Record<string,unknown>,edit.layout);
        }
        if(edit.saleCents)deliverPrizes(db,id,now);
        break;
      }
      default:throw new ApiError(400,"Choose a housing action.");
    }
    return housing(db,id,body.regionId,undefined,offers[0]!.area);
  });
}

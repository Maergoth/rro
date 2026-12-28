import {transaction} from "./database.js";
import {stoppedOnRoad} from "./parking-ground.js";
import {businessAddress} from "./city-world.js";
import {vehicleAt} from "./vehicle-geometry.js";
import {streetEntrance} from "./layout-service.js";
import {areaAt,businessLots,carShop,chunkSize,dealerSites,depth,districtUtilities,location,occupiedHomes,parcelLots,seed,streetAddress,streetOffers,width} from "./district-lots.js";
import {apartmentVacancies,buildingAt,businessLand,listedToday,residentialFeatures,shopShape,streetModel} from "./district-lots.js";
import {accessibleHomes,leaveHome} from "./home-visits.js";
import {nearbyFrontages} from "./home-snapshot.js";
import {modelFacade} from "./exterior.js";
import {treasureMap} from "./fishing.js";
import {deviceProfile} from "./personal-devices.js";
import {regionalTime} from "./regional-time.js";
import {restaurantWeather} from "./restaurant-weather.js";
import {seatingNow} from "./shift-prep.js";
import {checkedBay,checkStop,curbOffset,guestParking,streetStop,takenBays,TOW_DELAY} from "./street-parking.js";
import {leaveStreet,streetPlayer} from "./street-presence.js";
import {energyState,recordMeters} from "./vehicle-energy.js";
import {condition} from "./vitals.js";
import {ApiError,type Database} from "./types.js";

type Request=Record<string,unknown>;
type Position={x:number,z:number};
type Building=[lot:number,style:number,stories:number];
const cols=width/20;

function coordinate(value:unknown,limit:number){
  if(typeof value!=="number"||!Number.isFinite(value)||value<0||value>limit)
    throw new ApiError(400,"Stay within this district.");
  return value;
}
// Perimeter roads run half a lane past the district edge, so a car on the
// outer lane reports a position just outside it. Stream the nearest point
// inside the district, but still reject anything that is not nearby.
function streamCoordinate(value:unknown,limit:number){
  if(typeof value!=="number"||!Number.isFinite(value)||value<-20||value>limit+20)
    throw new ApiError(400,"Stay within this district.");
  return Math.min(limit,Math.max(0,value));
}
function createChunk(region:string,cx:number,cz:number){
  const buildings:Building[]=[];
  for(let x=cx*chunkSize+10;x<Math.min(width,(cx+1)*chunkSize);x+=20){
    for(let z=cz*chunkSize+10;z<Math.min(depth,(cz+1)*chunkSize);z+=20){
      const lot=Math.floor(x/20)+Math.floor(z/20)*cols;
      const building=buildingAt(region,lot);
      if(building)buildings.push(building);
    }
  }
  return buildings;
}

// The saved layer contains background shells only. Real occupants mask the
// corresponding lot, so re-opening a district never duplicates a building.
function scenery(db:Database,region:string,center:Position,occupied:Set<number>,night:boolean,now:number,reserved?:ReadonlySet<number>){
  const apartments=reserved?apartmentVacancies(db,region):undefined;
  const cx=Math.floor(Math.min(center.x,width-1)/chunkSize),cz=Math.floor(Math.min(center.z,depth-1)/chunkSize);
  const read=db.prepare("SELECT buildings_json FROM street_chunks WHERE region_id=? AND x=? AND z=?");
  const write=db.prepare("INSERT INTO street_chunks(region_id,x,z,buildings_json) VALUES(?,?,?,?)");
  const chunks=[];
  for(let x=Math.max(0,cx-1);x<=cx+1&&x*chunkSize<width;x++){
    for(let z=Math.max(0,cz-1);z<=cz+1&&z*chunkSize<depth;z++){
      const saved=read.get(region,x,z);
      const lots:Building[]=saved?JSON.parse(String(saved.buildings_json)):createChunk(region,x,z);
      if(!saved)write.run(region,x,z,JSON.stringify(lots));
      const stock=reserved?new Map<number,string>():undefined;
      const buildings=lots.filter(([lot])=>!occupied.has(lot)).map(([lot,style,stories])=>{
        const p=location(lot);
        // Houses on quieter streets and business frontages share the saved
        // scenery seed. Shopping never changes what is actually on the lot.
        const model=streetModel(style,stories);
        const listingId=model&&listedToday(region,lot,now)?model:"";
        stock?.set(lot,listingId);
        return {id:"lot-"+lot,kind:"scenery",name:"",...p,area:areaAt(p.x,p.z),style,stories,...(listingId?{listingId}:{}),
          ...(model?{dwelling:true,...residentialFeatures(model,areaAt(p.x,p.z),region,lot)}:{}),
          lit:night&&lot%5!==0,mine:false,accessible:false};
      });
      const sales=stock?streetOffers(region,x,z,reserved!,stock):undefined;
      if(sales&&apartments)for(const [lot,flat] of apartments){
        const point=location(lot);
        if(Math.floor(point.x/chunkSize)===x&&Math.floor(point.z/chunkSize)===z)
          sales.push([lot,"single",flat.model]);
      }
      chunks.push({x,z,buildings,...(sales?{sales}:{})});
    }
  }
  return chunks;
}
export function vehicle(db:Database,id:string){
  const car=db.prepare(`SELECT sku,paint_seed,damage FROM personal_vehicles LEFT JOIN vehicle_contracts USING(character_id,sku)
    WHERE character_id=? AND selected=1`).get(id);
  if(car)return {sku:String(car.sku),paintSeed:Number(car.paint_seed),damage:Number(car.damage??0)};
  return {sku:db.prepare("SELECT 1 FROM starting_car_offers WHERE character_id=? AND sku='bike'").get(id)?"bike":"",paintSeed:0,damage:0};
}
function parking(db:Database,id:string,sku:string,region:string,now:number){
  const row=streetStop(db,id,sku,region,now);
  if(!row)return null;
  if(row.kind==="garage"){
    // A prior build gave every property a bay. Resolve old parking against
    // the deed so newly uncovered sites collect their vehicle at the curb.
    const site=homeParking(db,id);
    if(site?.site_id===row.placeId)return garageSlot(site);
  }
  return row;
}

function homeParking(db:Database,id:string){
  return db.prepare(`SELECT s.site_id,s.region_id,s.lot,s.area,h.listing_id,
    json_extract(h.layout_json,'$.buildSite','$.width','$.height','$.garage') AS plan FROM residential_sites s
    JOIN player_housing h ON h.character_id=s.character_id WHERE s.character_id=? AND s.lot<100000`).get(id);
}
// The saved garage address is stable across edits. Only the street renderer
// projects the actual opening onto the lot, even before its shell streams in.
function streetFeatures(site:Record<string,unknown>,region:string,lot:number){
  const [custom,width,height,bay]=site.plan?JSON.parse(String(site.plan)):[];
  if(!custom)return residentialFeatures(site.listing_id,site.area,region,lot,1+Number(site.upper??0),Number(site.unit_floor??0));
  const span=bay?.width??8,depth=bay?.depth??14;
  const garage=bay&&[bay.x,bay.y,span,depth].every(Number.isInteger)&&span>=8&&depth>=14&&
    bay.x>=0&&bay.x+span<=width&&bay.y>=depth&&bay.y<=height?
    {x:bay.x,y:bay.y,...(span===8&&depth===14?{}:{width:span,depth})}:null;
  return {buildSite:true,planWidth:width,planHeight:height,hasGarage:!!garage,...(garage?{garage}:{})};
}
function garageSlot(site:Record<string,unknown>){
  const p=location(Number(site.lot));
  if(!streetFeatures(site,String(site.region_id),Number(site.lot)).hasGarage)
    return {kind:"street",placeId:"",x:p.x,z:p.z+p.facing*7.2,yaw:p.facing<0?-Math.PI/2:Math.PI/2};
  return {kind:"garage",placeId:String(site.site_id),x:p.x+(p.x%40===10?5:-5),z:p.z,yaw:p.facing===1?Math.PI:0};
}

function park(db:Database,id:string,region:string,sku:string,input:Request,now=Date.now()){
  if(!sku||input.vehicle!==sku)throw new ApiError(409,"Your selected vehicle changed.");
  const {kind}=input;
  let x=coordinate(input.x,width),z=coordinate(input.z,depth);
  let yaw=0,garage:string|null=null,lot:string|null=null,bay:number|null=null,towAt:number|null=null;
  let fallback;
  if(kind==="lot"){
    const slot=checkedBay(db,region,id,sku,input);
    ({x,z,yaw,bay}=slot);
    if(bay===null)fallback={kind:"street",x,z,yaw,placeId:""};
    else lot=slot.placeId;
  }else if(kind==="garage"){
    const home=homeParking(db,id);
    if(!home||home.region_id!==region||home.site_id!==input.placeId)throw new ApiError(403,"Use your own garage.");
    const bay=garageSlot(home);
    if(bay.kind!=="garage")throw new ApiError(409,"This address has curb parking.");
    if(x!==bay.x||z!==bay.z)throw new ApiError(400,"Move closer to your garage.");
    garage=bay.placeId;
    yaw=bay.yaw;
  }else if(kind==="street"){
    const dx=Math.abs(x-40*Math.round(x/40)),dz=Math.abs(z-40*Math.round(z/40));
    const offset=dz<dx?curbOffset(x,40*Math.round(z/40)):curbOffset(40*Math.round(x/40),z);
    const curb=(n:number)=>Math.abs(n-offset)<.01||Math.abs(n-2.8)<.01;
    const segment=(n:number)=>n%40>=8&&n%40<=32;
    if(typeof input.yaw!=="number"||!Number.isFinite(input.yaw))throw new ApiError(400,"Choose a parking direction.");
    if(input.stopped===true){
      yaw=Math.atan2(Math.sin(input.yaw),Math.cos(input.yaw));
      const car=vehicleAt({x,z,yaw},sku);
      checkStop(db,region,id,sku,car);
      if(stoppedOnRoad(db,region,car)&&sku!=="bike"){
        // Retrying a lost response cannot restart the grace period.
        const prior=db.prepare(`SELECT tow_at FROM street_parking WHERE character_id=? AND sku=? AND region_id=?
          AND abs(x-?)<.01 AND abs(z-?)<.01`).get(id,sku,region,x,z);
        towAt=Number(prior?.tow_at??now+TOW_DELAY);
      }
    }else if(curb(dz)&&segment(x))yaw=Math.sin(input.yaw)<0?-Math.PI/2:Math.PI/2;
    else if(curb(dx)&&segment(z))yaw=Math.cos(Number(input.yaw))<0?Math.PI:0;
    else throw new ApiError(400,"Park beside the curb, clear of the intersection.");
    if(input.stopped!==true)checkStop(db,region,id,sku,vehicleAt({x,z,yaw},sku));
  }else throw new ApiError(400,"Choose a curb, marked space or garage.");
  db.prepare(`INSERT INTO street_parking(character_id,sku,region_id,x,z,yaw,garage_id,lot_id,bay,tow_at) VALUES(?,?,?,?,?,?,?,?,?,?)
    ON CONFLICT(character_id,sku) DO UPDATE SET region_id=excluded.region_id,x=excluded.x,z=excluded.z,
    yaw=excluded.yaw,garage_id=excluded.garage_id,lot_id=excluded.lot_id,bay=excluded.bay,
    tow_at=excluded.tow_at,towed_at=NULL`).run(id,sku,region,x,z,yaw,garage,lot,bay,towAt);
  return {ok:true,...(towAt?{towAt,serverTime:now}:{}),...(fallback?{parking:fallback}:{})};
}

// Called in the damage transaction. Never accept a destination from the
// driver. A legacy character without a house can collect at Motor Row.
export function towHome(db:Database,id:string,region:string,sku:string,moveDriver=true){
  const home=homeParking(db,id);
  let slot:ReturnType<typeof garageSlot>;
  if(home){
    region=String(home.region_id);
    slot=garageSlot(home);
  }else{
    const city=db.prepare("SELECT capacity FROM regions WHERE id=?").get(region)!;
    const shop=carShop(dealerSites(db,region,Number(city.capacity))[0]!);
    slot={kind:"street",placeId:"",x:shop.x+6,z:shop.z-10+2.8,yaw:-Math.PI/2};
  }
  park(db,id,region,sku,{...slot,vehicle:sku});
  if(moveDriver)db.prepare("INSERT OR REPLACE INTO district_returns(character_id,kind,region_id,site_id) VALUES(?,'street',?,?)")
    .run(id,region,slot.placeId);
  return {regionId:region,parking:slot};
}

export function commute(db:Database,id:string,body:Request,now=Date.now()){
  if(typeof body.action!=="string"||!["start","frontage","chunks","park","places","atlas"].includes(body.action)||typeof body.regionId!=="string")
    throw new ApiError(400,"Select a district and travel action.");
  const region=body.regionId;
  return transaction(db,()=>{
    const city=db.prepare("SELECT name,capacity FROM regions WHERE id=?").get(region);
    if(!city)throw new ApiError(404,"Unknown district.");
    if(body.action!=="atlas"&&db.prepare("SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL").get(id))
      throw new ApiError(409,"Leave the restaurant before heading out.");
    if(body.action==="park"){
      const {sku}=vehicle(db,id);
      const result=park(db,id,region,sku,body,now);
      recordMeters(db,id,sku,body,true);
      // A disconnect between stepping out and the next walking report
      // must not restore the previous driver in the middle of the lane.
      const current=streetPlayer(db,id,now);
      if(current?.vehicle===sku&&!current.preview)leaveStreet(db,id);
      db.prepare(`UPDATE district_returns SET vehicle='',x=NULL,z=NULL,yaw=NULL
        WHERE character_id=? AND region_id=? AND kind='street' AND vehicle=?`).run(id,region,sku);
      return {...result,energy:energyState(db,id,sku,now)};
    }
    const [h,m]=regionalTime(region,now).localTime.split(":").map(Number);
    const hour=h!+m!/60,night=hour<6||hour>=18;
    const lots=businessLots(region,Number(city.capacity));
    const {sites:utilities,publicSites,occupied}=districtUtilities(db,region,Number(city.capacity));
    if(body.action==="chunks"){
      const center={x:streamCoordinate(body.x,width),z:streamCoordinate(body.z,depth)};
      for(const row of db.prepare("SELECT cell FROM district_sites WHERE region_id=?").all(region))
        for(const n of parcelLots(lots[Number(row.cell)]!,"block"))occupied.add(n);
      occupiedHomes(db,region,occupied);
      const reserved=body.shopHomes===true?new Set([...occupied,...businessLand(lots)]):undefined;
      return {chunks:scenery(db,region,center,occupied,night,now,reserved),frontages:nearbyFrontages(db,region,id,now,center)};
    }
    const canDine=!!db.prepare("SELECT 1 FROM employments WHERE character_id=? AND region_id=? AND status='active'").get(id,region);
    // Crew members choose a job at the entrance. This only grants a route to
    // the crew leader's local business. Ready still validates and hires them.
    const crew=db.prepare(`SELECT m.leader_id,c.home_region_id FROM crew_members m JOIN characters c ON c.id=m.character_id
      WHERE m.character_id=?`).get(id);
    const crewLeader=crew?.home_region_id===region?crew.leader_id:null;
    const businesses=db.prepare(`SELECT r.id,r.name,r.owner_character_id,r.is_npc,r.concept,d.cell,r.build_width,r.build_height,
        s.id AS shift_id,s.state,s.service_mode,s.manual_close,s.door_locked,s.opened_at,s.closes_at,
        s.last_seating_minutes,s.seating_limit,e.role_id,f.design
      FROM district_sites d JOIN restaurants r ON r.id=d.restaurant_id
      LEFT JOIN property_exteriors f ON f.restaurant_id=r.id
      LEFT JOIN service_shifts s ON s.restaurant_id=r.id AND s.state IN ('open','crew-call','closing')
      LEFT JOIN employments e ON e.restaurant_id=r.id AND e.character_id=? AND e.status='active'
      WHERE d.region_id=? AND r.status='active' ORDER BY d.cell`).all(id,region);
    const invited=new Map(accessibleHomes(db,id,now).map(v=>[v.ownerId,v.ownerName]));
    const homes=db.prepare(`SELECT s.character_id,s.site_id,s.lot,s.unit_floor,s.area,s.address,h.listing_id,h.tenure,
      json_remove(f.design,'$.cells','$.objects') AS design,p.shape,
      json_array_length(h.layout_json,'$.upperFloors') AS upper,
      json_extract(h.layout_json,'$.buildSite','$.width','$.height','$.garage') AS plan
      FROM residential_sites s JOIN player_housing h INDEXED BY housing_frontage ON s.character_id=h.character_id
      LEFT JOIN residential_parcels p ON p.site_id=s.site_id
      LEFT JOIN property_exteriors f ON f.home_id=s.site_id WHERE s.region_id=? AND s.lot<100000 ORDER BY s.lot`).all(region)
      .map(row=>{
        const owner=String(row.character_id),mine=owner===id,friend=invited.get(owner);
        const lot=Number(row.lot);
        for(const ground of parcelLots(lot,row.shape))occupied.add(ground);
        const lotType=row.listing_id==="plot";
        return {id:String(row.site_id),kind:"home",residential:true,...(lotType?{customLot:true}:{}),
          ...(mine?{canBuild:row.tenure==="own"}:{}),name:mine?"My home":friend?friend+"’s home":"Private home",
          ...streetFeatures(row,region,lot),...(row.shape?{parcelShape:row.shape}:{}),
          ...location(lot),address:String(row.address??streetAddress(lot)),area:row.area,style:seed(String(row.listing_id))%10,stories:1+Number(row.upper??0),
          lit:night,mine,accessible:mine||!!friend,ownerId:mine||friend?owner:"",exterior:row.design?JSON.parse(String(row.design)):modelFacade(row.listing_id)??{}};
      });
    const shops=businesses.map(b=>{
      const lot=lots[Number(b.cell)]!;
      const shape=shopShape(lot,occupied);
      for(const n of parcelLots(lot,"block"))occupied.add(n);
      const p=location(lot),mine=b.owner_character_id===id;
      const crew=!!crewLeader&&b.owner_character_id===crewLeader&&!mine&&!b.role_id;
      const serving=b.state==="open"&&b.service_mode==="open"&&!seatingNow(b,now).lastSeatingReached;
      return {id:String(b.id),kind:"restaurant",name:String(b.name),address:businessAddress(region,Number(b.cell))||streetAddress(lot),...p,area:areaAt(p.x,p.z),cell:b.cell,
        shopShape:shape,buildWidth:Number(b.build_width),buildHeight:Number(b.build_height),
        entrance:streetEntrance(db,String(b.id),Number(b.build_height),Number(b.build_width))??{x:2.5,y:.5,edge:"north"},
        style:seed(String(b.concept))%10,stories:1,lit:!!b.shift_id||!!b.is_npc,mine,exterior:b.design?JSON.parse(String(b.design)):{},
        accessible:mine||crew||!!b.role_id||canDine&&(serving||!!b.is_npc&&!b.shift_id),crew,
        roleId:b.role_id??"",isNpc:!!b.is_npc,shiftId:b.shift_id??"",serving};
    });
    // Planning indoors never opens a visit, reserves a bay or enters the street.
    if(body.action==="atlas"){
      const places=[...homes.filter(home=>home.accessible),...shops,...utilities,...publicSites]
        .map(p=>({id:p.id,name:p.name,address:p.address,x:p.x,z:p.z,kind:p.kind,...("parkingLot" in p?{parkingLot:p.parkingLot}:{})}));
      return {regionId:region,places,width,depth};
    }
    const {sku,paintSeed,damage}=vehicle(db,id);
    const parked=parking(db,id,sku,region,now);
    const taken=takenBays(db,region,id,sku);
    const places=[...homes,...shops,...utilities,...publicSites]
      .map(p=>taken.has(p.id)?{...p,takenBays:taken.get(p.id)}:p);
    // Keys and invitations can change during a drive. A light refresh returns
    // the GPS places alone, without scenery, frontages or leaving a home.
    const chart=treasureMap(db,id,region,now);
    const guests=guestParking(db,region);
    const gps={places,...(guests.length?{guestParking:guests}:{}),...(chart?{treasureMap:chart}:{})};
    if(body.action==="places")return {regionId:region,...gps};
    const target=places.find(p=>p.id===body.destinationId);
    if(body.destinationId&&!target?.accessible)throw new ApiError(409,"That address is no longer available.");
    if(target){
      const devices=deviceProfile(db,id);
      if(!devices.phone&&!devices.workTablet)throw new ApiError(403,"Use a phone or tablet to set a destination.");
    }
    const exit=places.find(p=>p.id===body.originId);
    const residence=homes.find(p=>p.mine);
    const previous=body.action==="start"&&body.resume===true&&!target&&!exit&&db.prepare(`
      SELECT x,y,z,yaw,vehicle FROM district_returns WHERE character_id=? AND region_id=? AND kind='street' AND x IS NOT NULL`).get(id,region);
    const resume=previous?{x:Number(previous.x),z:Number(previous.z),yaw:Number(previous.yaw),
      ...(!previous.vehicle&&Number(previous.y)>0?{y:Number(previous.y)}:{}),
      vehicle:previous.vehicle===sku?sku:""}:null;
    const near=resume??(!exit&&!target?parked:null)??{x:width/2,z:depth/2};
    const start={...location(Math.max(0,Math.min(cols-1,Math.floor(near.x/20)))+cols*Math.max(0,Math.min(depth/20-1,Math.floor(near.z/20)))),
      kind:"start",name:"District parking",id:""};
    const origin=exit??(resume||!target&&parked||residence===target?undefined:residence)??start;
    // Looking out a window must never end a visit. Leaving is a separate action.
    if(body.action==="start"){
      leaveHome(db,id);
      if(!resume)db.prepare("INSERT OR REPLACE INTO district_returns(character_id,kind,region_id,site_id) VALUES(?,'street',?,?)")
        .run(id,region,origin.id);
    }
    return {regionId:region,regionName:city.name,width,depth,hour,weather:restaurantWeather(region,now),vehicle:sku,paintSeed,damage,origin,destination:target??{},
      energy:energyState(db,id,sku,now),vitals:condition(db,"",id,now),
      parking:parked??{},...(parked&&"towAt" in parked?{serverTime:now}:{}),...(resume?{resume}:{}),...gps,inCrew:!!crew,chunks:scenery(db,region,origin,occupied,night,now),frontages:nearbyFrontages(db,region,id,now,origin)};
  });
}

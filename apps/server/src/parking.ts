import { buildRate, debt, property } from "./plots.js";
import { newId } from "./database.js";
import type { ContentRegistry, SupplierItem } from "./content.js";
import { ApiError, type Database } from "./types.js";
import {commercialSite} from "./commercial-site-record.js";

type Socket = "space" | "front" | "side";
export function parkingSlot(item: SupplierItem) {
  if(item.zone!=="Parking")return undefined;
  return item.socket==="bay"?"space":item.socket;
}

export function bayOptions(reg: ContentRegistry) {
  return reg.supplies.flatMap(item=>{
    const slot=parkingSlot(item);
    return slot ? item.variants.map(v=>({
      slot, sku:v.key, priceCents:v.priceCents, name:`${item.name} · ${v.tier} ${v.style}`
    })) : [];
  });
}

type Bay = Record<Socket,string> & {index:number; blocked:boolean; vehicle:string; x:number; y?:number;rotation?:number;frontZ?:number; sideX?:number; noseZ?:number};
// Each stripe owns one stop across its nose, one accessory and one reserved vehicle.
// Coordinates are metres from the south wall. Allow the 3.71 m wide food truck.
export function parking(db: Database, id: string): Bay[] {
  const plan=commercialSite(db,id);
  if(plan){
    const bays=plan.bays.map(b=>({...b,blocked:false,vehicle:""}));
    applyReservations(db,id,bays);
    return bays;
  }
  const site=lotSize(db,id);
  const count=site.bays;
  const b=db.prepare("SELECT build_width,build_height FROM restaurants WHERE id=?").get(id)!;
  const bays:Bay[]=Array.from({length:count},(_,index)=>({
    index, blocked:Number(b.build_height)*.5>site.street && Number(b.build_width)*.5>index*4, space:index<site.marked?"marked-parking-bay-00":"", front:"", side:"", vehicle:"",
    x:index*4+2, frontZ:1.43, sideX:index*4+3.48, noseZ:1.78
  }));
  for(const row of db.prepare("SELECT bay_index,slot,sku FROM parking_mounts WHERE restaurant_id=?").all(id)){
    const b=bays[Number(row.bay_index)];
    if (b) b[row.slot as Socket]=String(row.sku);
  }
  applyReservations(db,id,bays);
  return bays;
}

function applyReservations(db:Database,id:string,bays:Bay[]){
  for(const row of db.prepare("SELECT bay_index,occupant FROM parking_reservations WHERE restaurant_id=?").all(id)){
    const b=bays.find(b=>b.index===row.bay_index);
    // Keep personal identities out of layout snapshots.
    if (b) b.vehicle=String(row.occupant).startsWith("driver:") ? "driver"+b.index : String(row.occupant);
  }
}

export function reserve(db: Database, id:string, occupant:string, optional=false) {
  if(db.prepare("SELECT 1 FROM parking_reservations WHERE restaurant_id=? AND occupant=?").get(id,occupant)) return true;
  const bay=parking(db,id).find(b=>b.space&&!b.blocked&&!b.vehicle);
  if (!bay) {
    if(optional) return false;
    throw new ApiError(409,"No free marked bay. Add one in the studio or take a vehicle home.");
  }
  db.prepare("INSERT INTO parking_reservations(restaurant_id,bay_index,occupant) VALUES(?,?,?)").run(id,bay.index,occupant);
  return true;
}

export function changeMount(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>) {
  if(commercialSite(db,id))throw new ApiError(409,"Move or fit parking in the lot plan.");
  const index=body.bay;
  if(typeof index!=="number"||!Number.isInteger(index))throw new ApiError(400,"Choose a bay number.");
  const bay=parking(db,id)[index];
  if(!bay||bay.blocked)throw new ApiError(400,"This frontage has no such bay.");
  const slot=body.slot;
  if(slot!=="space" && slot!=="front" && slot!=="side") throw new ApiError(400,"Unknown socket.");
  if(slot!=="space" && !bay.space)throw new ApiError(409,"Mark a parking space first.");
  if(body.replaceSku!==undefined && body.replaceSku!==bay[slot])throw new ApiError(409,"This fitting changed. Refresh the lot first.");
  let cost=0, sku="";
  if(body.remove===true){
    if(!bay[slot]) throw new ApiError(409,"Nothing to remove.");
    if(slot==="space"){
      if(bay.vehicle)throw new ApiError(409,"Release the vehicle first.");
      if (bay.front||bay.side){
        if(body.clearFittings!==true)throw new ApiError(409,"Release the vehicle and remove both fittings first.");
        // Older saves may have individual fittings. Clear them only on explicit whole-bay removal.
        db.prepare("DELETE FROM parking_mounts WHERE restaurant_id=? AND bay_index=? AND slot IN ('front','side')").run(id,index);
      }
    }
  } else {
    const option=bayOptions(reg).find(o=>o.sku===body.sku);
    if(!option || option.slot!==slot)throw new ApiError(400,"This item cannot attach here.");
    if(bay[slot] && (body.replaceSku!==bay[slot]||bay[slot]===option.sku))throw new ApiError(409,"This socket is occupied.");
    const site=lotSize(db,id);
    if(slot==="space" && site.obstacles.some(o=>overlap({x:o.x,z:o.z,w:o.span,d:o.span},{x:bay.x,z:site.street+4.3,w:4,d:8.6})))
      throw new ApiError(409,"Clear obstacles in this bay first.");
    if(slot==="space" && lotProps(db,id).some(p=>overlap(bounds(reg,p),{x:bay.x,z:lotSize(db,id).street+4.3,w:4,d:8.6})))
      throw new ApiError(409,"Move free-standing items clear before marking this bay.");
    cost=option.priceCents;
    sku=option.sku;
    if(!db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=? AND treasury_cents>=?").run(cost,id,cost).changes)
      throw new ApiError(409,"Insufficient restaurant funds.");
  }
  // An explicit empty space overrides a starter stripe after removal.
  db.prepare(`INSERT INTO parking_mounts VALUES(?,?,?,?) ON CONFLICT(restaurant_id,bay_index,slot)
    DO UPDATE SET sku=excluded.sku`).run(id,index,slot,sku);
  return cost;
}

export function depart(db:Database, character:string) {
  db.prepare("DELETE FROM parking_reservations WHERE occupant=?").run("driver:"+character);
  db.prepare("UPDATE personal_vehicles SET parked_at=NULL WHERE character_id=?").run(character);
}

// A free marked bay may show an employee's car while they are clocked in.
// These cosmetic cars never reserve space or affect XP or construction.
export function parkedDrivers(db:Database,id:string){
  const drivers=db.prepare(`SELECT v.sku,v.paint_seed,c.damage,v.character_id FROM shift_presences p
    JOIN service_shifts s ON s.id=p.service_shift_id
    JOIN personal_vehicles v ON v.character_id=p.character_id AND v.selected=1
    LEFT JOIN vehicle_contracts c ON c.character_id=v.character_id AND c.sku=v.sku
    WHERE s.restaurant_id=? AND s.state IN ('open','closing') AND p.kind='employee' AND p.left_at IS NULL
    ORDER BY p.joined_at,p.character_id`).all(id);
  if(!drivers.length)return [];
  const free=parking(db,id).filter(bay=>bay.space&&!bay.blocked&&!bay.vehicle);
  return drivers.slice(0,free.length).map(({sku,paint_seed,damage,character_id},i)=>({
    bay:"driver"+free[i]!.index,sku:sku!,paintSeed:Number(paint_seed),damage:Number(damage??0),
    plateId:String(character_id).replace(/^character_/,"").replaceAll("-","").slice(0,12).toUpperCase()
  }));
}


export function lotSize(db:Database,id:string) {
  const plot=property(db,id);
  return {...plot,bays:Math.floor(plot.width/8),street:plot.height*.5-8.6,buildRate};
}

// Keep both budgets independent. Expanding the kitchen never forces a
// player to remove existing garden pieces or vice versa.
export function objectLimit(width:number,height:number){
  return Math.max(24,Math.min(300,Math.floor(width*height/6)));
}
export function outdoorLimit(lot:{width:number;height:number}){
  return Math.max(12,Math.min(96,Math.floor(lot.width*lot.height/32)));
}

type Prop={id:string;sku:string;x:number;z:number;rotation:number};
type Box={x:number;z:number;w:number;d:number};
export function lotProps(db:Database,id:string){
  return db.prepare("SELECT id,sku,x,z,rotation FROM lot_props WHERE restaurant_id=? ORDER BY id").all(id) as Prop[];
}
function overlap(a:Box,b:Box){
  return Math.abs(a.x-b.x)*2<a.w+b.w && Math.abs(a.z-b.z)*2<a.d+b.d;
}

export function groundItem(reg:ContentRegistry,sku:string){
  for (const item of reg.supplies){
    if(!item.ground)continue;
    const variant=item.variants.find(v=>v.key===sku);
    if(variant)return {...variant,span:item.ground};
  }
  throw new ApiError(400,"This object needs a different placement surface.");
}
export function bounds(reg:ContentRegistry,p:Prop){
  const [w,d]=groundItem(reg,p.sku).span;
  return {x:p.x,z:p.z,...(p.rotation%180?{w:d,d:w}:{w,d})};
}
function coversRoom(box:Box,w:number,h:number){
  return w>0&&h>0&&box.x-box.w/2<w*.5+.4&&box.z-box.d/2<h*.5+.95;
}

export function checkBuilding(db:Database,reg:ContentRegistry,id:string,w:number,h:number) {
  const lot=lotSize(db,id);
  // The sidewalk is beyond the parcel. Expansion carries the exterior door
  // onto the new boundary, so the last metre is buildable too.
  if(w>lot.width || h>lot.height)throw new ApiError(409,"This wing would cross the property line.");
  if(parking(db,id).some(b=>b.space&&w*.5>b.index*4&&h*.5>lot.street))
    throw new ApiError(409,"Clear the marked bays in the path of this wing first.");
  if(lot.obstacles.some(o=>coversRoom({x:o.x,z:o.z,w:o.span,d:o.span},w,h)))throw new ApiError(409,"Clear obstacles in the building footprint first.");
  if(lotProps(db,id).some(p=>coversRoom(bounds(reg,p),w,h)))throw new ApiError(409,"Move the outdoor furniture out of the way first.");
}

// All changes run in the layout transaction. Prices and footprint bounds are server owned.
export function changeLot(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>) {
  const size=lotSize(db,id), bays=parking(db,id), props=lotProps(db,id);
  const action=body.action;
  if(action==="clear"){
    if(commercialSite(db,id))throw new ApiError(409,"Clear obstructions in the lot plan.");
    const site=property(db,id);
    const o=site.obstacles.find(o=>o.id===body.id);
    if(!o)throw new ApiError(404,"Obstacle already cleared.");
    site.obstacles=site.obstacles.filter(v=>v!==o);
    db.prepare("UPDATE restaurant_plots SET site_json=? WHERE restaurant_id=?").run(JSON.stringify(site),id);
    return {costCents:o.costCents,ref:o.id};
  }
  if(action==="borrow"||action==="repay"){
    const balance=debt(db,id);
    const delta=action==="borrow"?100000:-Math.min(100000,balance);
    if(!delta||(delta>0 && balance+delta>5000000))throw new ApiError(409,"Owner credit ranges from $0 to $50,000.");
    if(!db.prepare("UPDATE restaurant_plots SET debt_cents=debt_cents+? WHERE restaurant_id=?").run(delta,id).changes)
      throw new ApiError(409,"This site has no loan account.");
    return {costCents:-delta,ref:action};
  }
  if(commercialSite(db,id))throw new ApiError(409,"Move outdoor furniture in the lot plan.");
  const old=props.find(p=>p.id===body.id);
  if(action==="place" && props.length>=outdoorLimit(size))
    throw new ApiError(409,"This lot holds up to "+outdoorLimit(size)+" outdoor pieces.");
  if(action!=="place"&&!old)throw new ApiError(404,"Lot object not found.");
  if(old && body.replaceSku!==undefined && old.sku!==body.replaceSku)throw new ApiError(409,"The item has changed.");
  if(action==="remove"){
    db.prepare("DELETE FROM lot_props WHERE restaurant_id=? AND id=?").run(id,old!.id);
    return {costCents:0,ref:old!.id};
  }
  if(action!=="place" && action!=="move" && action!=="swap")throw new ApiError(400,"Unknown lot action.");
  const key=action==="place"?newId("lot"):old!.id;
  const sku=action==="move"?old!.sku:String(body.sku);
  const item=groundItem(reg,sku);
  if(action==="swap" && old?.sku===sku)throw new ApiError(409,"Already installed.");
  const {x,z,rotation}=action==="swap"?old!:body;
  if(typeof x!=="number"||typeof z!=="number"||!Number.isInteger(x*4)||!Number.isInteger(z*4)||
     typeof rotation!=="number"||![0,90,180,270].includes(rotation))throw new ApiError(400,"Use a quarter-metre position and a quarter turn.");
  const box=bounds(reg,{id:key,sku,x,z,rotation});
  const room=db.prepare("SELECT build_width AS w,build_height AS h FROM restaurants WHERE id=?").get(id)!;
  if(box.x-box.w/2<0||box.z-box.d/2<0||box.x+box.w/2>size.width*.5||box.z+box.d/2>size.height*.5||coversRoom(box,Number(room.w),Number(room.h)))
    throw new ApiError(409,"Keep objects inside the property and clear of the building.");
  if(size.obstacles.some(o=>overlap(box,{x:o.x,z:o.z,w:o.span,d:o.span})))throw new ApiError(409,"Clear the obstacle first.");
  if(bays.some(b=>b.space&&overlap(box,{x:b.x,z:size.street+4.3,w:4,d:8.6})))throw new ApiError(409,"A marked bay must stay clear.");
  if(props.some(p=>p.id!==key&&overlap(box,bounds(reg,p))))throw new ApiError(409,"This object overlaps another fitting.");
  if(action==="place")db.prepare("INSERT INTO lot_props VALUES(?,?,?,?,?,?)").run(key,id,sku,x,z,rotation);
  else db.prepare("UPDATE lot_props SET sku=?,x=?,z=?,rotation=? WHERE restaurant_id=? AND id=?").run(sku,x,z,rotation,id,key);
  return {costCents:action==="move"?0:item.priceCents,ref:key};
}

import {location} from "./district-lots.js";
import {prepareOnce} from "./statements.js";
import {servicePort} from "./vehicle-geometry.js";
import type {Database} from "./types.js";

type Handle={session:string;key:string;socket:string;lease:number;at:number;started?:number;
  place:string;region:string;lane:number;electric:boolean;sku:string;x:number;z:number;yaw:number};
export const handles=new WeakMap<Database,Map<string,Handle>>();
export const handleLifetime=120_000;

// A foot report at a pump can also show the car left beside it. Do not
// trust client-supplied vehicle data, parking coordinates or handle IDs.
const stop=prepareOnce(`SELECT f.first_lot,p.sku,p.x,p.z,p.yaw,v.paint_seed,c.damage
  FROM district_fuel f JOIN street_parking p ON p.region_id=f.region_id
  JOIN personal_vehicles v ON v.character_id=p.character_id AND v.sku=p.sku AND v.selected=1
  LEFT JOIN vehicle_contracts c ON c.character_id=v.character_id AND c.sku=v.sku
  WHERE f.region_id=? AND f.branch=? AND p.character_id=? AND p.sku<>'bike'
    AND p.lot_id IS NULL AND p.garage_id IS NULL`);

export function parkedAtPump(db:Database,id:string,region:string,body:Record<string,unknown>,x:number,z:number){
  const station=body.forecourt;
  if(typeof station!=="string"||!/^fuel-[0-4]$/.test(station))return;
  const row=stop(db).get(region,Number(station.slice(5)),id);
  if(!row)return;
  const lot=location(Number(row.first_lot)),sx=lot.x+10,sz=lot.z;
  const px=Number(row.x),pz=Number(row.z),lane=Math.sign(px-sx);
  if(Math.hypot(x-sx,z-sz)>17||Math.abs(px-sx-lane*3.7)>2.15||!lane||Math.abs(pz-sz)>7)return;
  return {station,sx,sz,lane,vehicle:String(row.sku),x:px,z:pz,yaw:Number(row.yaw),
    paintSeed:Number(row.paint_seed),damage:Number(row.damage??0),connected:body.connected===true,trigger:body.trigger===true};
}

// A handle is attached to one server lease. A stale or reordered owner
// report must not make it appear on two cars after it changes hands.
export function visibleStop(db:Database,id:string,now:number,owner:{regionId:string;session:string;x:number;z:number},
  car:NonNullable<ReturnType<typeof parkedAtPump>>){
  const {station,lane,vehicle,x,z,yaw,paintSeed,damage}=car;
  const pose={vehicle,x,z,yaw,paintSeed,damage};
  const h=handles.get(db)?.get(id);
  if(!h||h.session!==owner.session||h.region!==owner.regionId||h.place!==station||now-h.at>handleLifetime||
    h.lane!==lane||h.sku!==vehicle||h.x!==x||h.z!==z||h.yaw!==yaw)return pose;
  const port=servicePort(pose,vehicle,{x:car.sx,z:car.sz},lane,h.electric);
  if(Math.hypot(owner.x-port.px,owner.z-port.pz)>7)return pose;
  const connected=car.connected&&Math.hypot(owner.x-port.fx,owner.z-port.fz)<=2.55;
  return {...pose,handle:{station,lane,electric:h.electric,connected,pumping:connected&&car.trigger&&h.started!==undefined}};
}

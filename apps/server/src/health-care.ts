import type {ContentRegistry} from "./content.js";
import {transaction} from "./database.js";
import {clinicSites} from "./district-lots.js";
import {cityPlayer} from "./city-presence.js";
import {atCounter,cityServices} from "./city-services.js";
import {markWorkPoints,near} from "./floor-work.js";
import {getLayout} from "./layout-service.js";
import {streetPlayer} from "./street-presence.js";
import {ApiError,type Database} from "./types.js";
import {condition,restoreHealth} from "./vitals.js";

type Body=Record<string,unknown>;

function clinic(db:Database,id:string,session:string,body:Body,now:number){
  const city=cityPlayer(db,id,now);
  const peer=city??streetPlayer(db,id,now);
  if(!peer||peer.mode!=="foot"||peer.session!==session||peer.regionId!==body.regionId||
    db.prepare("SELECT 1 FROM home_visitors WHERE character_id=? AND expires_at>?").get(id,now))
    throw new ApiError(409,"Walk to the clinic after clocking out.");
  const site=city?cityServices(db,city.regionId).find(place=>
    place.kind==="clinic"&&place.id===body.clinicId&&atCounter(city,place)):
    clinicSites(db,peer.regionId).find(place=>place.id===body.clinicId);
  const {x,z}=body;
  if(!site||typeof x!=="number"||!Number.isFinite(x)||typeof z!=="number"||!Number.isFinite(z)||
    Math.hypot(peer.x-site.x,peer.z-site.z)>5||Math.hypot(x-peer.x,z-peer.z)>2)
    throw new ApiError(409,"Walk inside and face the clinic reception desk.");
}

export function healthCare(db:Database,reg:ContentRegistry,id:string,session:string,body:Body,now=Date.now()){
  return transaction(db,()=>{
    const {action}=body;
    const current=db.prepare(`SELECT p.kind,p.service_shift_id,p.position_x,p.position_y,p.elevation,s.restaurant_id
      FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
      WHERE p.character_id=? AND p.left_at IS NULL AND s.state IN ('crew-call','open','closing')`).get(id);
    const shift=current?.kind==="employee"?String(current.service_shift_id):"";
    if(action!=="view"&&action!=="doctor"&&action!=="first-aid"&&action!=="mental")
      throw new ApiError(400,"Choose a treatment.");
    if(action==="doctor"&&current)throw new ApiError(409,"Leave the restaurant before visiting the doctor.");
    if(action==="first-aid"||action==="mental"){
      if(!shift||body.shiftId!==shift)throw new ApiError(403,"Clock in at this restaurant for staff care.");
      const lock=db.prepare("SELECT care_until FROM character_vitals WHERE character_id=?").get(id);
      if(Number(lock?.care_until??0)>now)throw new ApiError(409,"Wait for the care timer before taking another break.");
    }
    const layout=shift?getLayout(db,reg,String(current!.restaurant_id),false):undefined;
    if(layout)markWorkPoints(layout,reg);
    const read=()=>condition(db,shift,id,now,now,layout);
    let vitals=read(),paidCents=0;
    if(action!=="view"){
      if(action==="doctor"){
        clinic(db,id,session,body,now);
        paidCents=vitals.doctorCents;
        if(body.priceCents!==undefined&&body.priceCents!==paidCents)throw new ApiError(409,"Check the clinic fee again.");
        if(!db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?")
          .run(paidCents,id,paidCents).changes)throw new ApiError(409,"Insufficient shared funds for this visit.");
      }else if(action==="mental"){
        if(!vitals.recoverySpot)throw new ApiError(409,"Go to the walk-in or the outdoor service pad first.");
      }else{
        const kit=vitals.firstAid;
        if(!kit||!current||!near(current,{...kit,label:"First aid kit",reach:3},layout)||
          (kit.dx||kit.dy)&&(Number(current.position_x)-kit.x)*kit.dx+(Number(current.position_y)-kit.y)*kit.dy<=0)
          throw new ApiError(409,"Stand by the first aid kit.");
      }
      restoreHealth(db,id,now,vitals,action);
      vitals=read();
    }
    const cashCents=Number(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id)!.cash_cents);
    return {vitals,cashCents,paidCents,serverTime:now};
  });
}

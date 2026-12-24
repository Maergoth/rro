import {discountPercent,retail} from "./attributes.js";
import {ApiError,type Database} from "./types.js";

// households.phone keeps its original meanings of 0 (none) and 1 (the
// original handset). Additional models have permanent, distinct numbers.
const models=[
  {code:1,id:"slate",name:"Slate One",price:15900},
  {code:2,id:"tide",name:"Tide Mini",price:19900},
  {code:3,id:"ridge",name:"Ridge Pro",price:26900},
  {code:4,id:"harbor",name:"Harbor Tab",price:36900},
  {code:5,id:"basic",name:"Brick 5",price:0}
];

export function deviceCatalog(discount=0,starter=false){
  return models.filter(m=>starter||m.id!=="basic").map(({id,name,price})=>({id,name,price:retail(price,discount)}));
}

export function deviceModel(code:number){
  return models.find(model=>model.code===code)?.id??"";
}

export function deviceProfile(db:Database,id:string){
  const row=db.prepare(`SELECT (SELECT phone FROM households WHERE character_id=?) AS phone,
    EXISTS(SELECT 1 FROM character_inventory WHERE character_id=?
      AND item_id IN ('host-seating-tablet','owner-operations-tablet') AND quantity>0) AS workTablet`).get(id,id)!;
  const phoneModel=deviceModel(Number(row.phone));
  return {phone:!!phoneModel,phoneModel,workTablet:!!row.workTablet};
}

// Called only from within the checkout or household transaction. Receipts
// bind the price to this model, and replacing a device is an explicit choice.
export function buyDevice(db:Database,id:string,offer:Record<string,unknown>,current:number,discount:number){
  const model=models.find(m=>m.id===offer.model);
  if(!model||current&&model.id==="basic")throw new ApiError(400,"Choose a listed phone or tablet.");
  if(current===model.code)throw new ApiError(409,"You already own this device.");
  if(current && offer.replace!==deviceModel(current))throw new ApiError(409,"Review the device you are replacing.");
  const price=retail(model.price,discount);
  if(offer.price!==price)throw new ApiError(409,"The device price changed. Check your choices.");
  if(!db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?").run(price,id,price).changes)
    throw new ApiError(409,"Insufficient shared funds for this device.");
  return model.code;
}

export function startingDevice(db:Database,id:string,offer?:Record<string,unknown>){
  if(deviceProfile(db,id).phone){
    if(offer)throw new ApiError(409,"You already have a device.");
    return;
  }
  // Older clients omit the pick. Everyone leaves checkout with GPS and the system apps.
  const code=buyDevice(db,id,offer??{model:"basic",price:0},0,discountPercent(db,id));
  // The first grocery delivery is dated on first opening the pantry at
  // home. Buying a phone before choosing an address must not age it.
  db.prepare(`INSERT INTO households(character_id,revision,phone,provisions) VALUES(?,1,?,'{}')
    ON CONFLICT(character_id) DO UPDATE SET phone=excluded.phone,revision=revision+1`).run(id,code);
}

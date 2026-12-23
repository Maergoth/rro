import {tailoring} from "./creator.js";
import {cabinetsAtHome,hangersPerCabinet,type LoadedHome} from "./home-cabinets.js";
import {STARTER_SKILL_POINTS} from "./database.js";
import {requireStartingCar} from "./starting-car.js";
import {itemMonthlyCents} from "./ratings.js";
import {workCharm} from "./fishing-gear.js";
import {ApiError, type Database} from "./types.js";
import {characterHardship} from "./hardship.js";

import {GEAR_PER_ATTRIBUTE} from "./attributes.js";

type Purchase = {id:string, label:string, priceCents:number, rating:{stat:string,value:number}};
type Clothing = Purchase & {kind:"clothes", field:"top"|"legs"|"shoes", value:number};
type Accessory = Purchase & {kind:"accessory", slot:string, w:number, h:number};
const columns=4, rows=3;
const bodySlots=new Set(["belt","ears","nose","bracelet","socks","scent","cream"]);

const clothes:Clothing[] = (["top","legs","shoes"] as const).flatMap(field=>
  tailoring[field].map(({label,priceCents,stat,rating},index):Clothing=>({
    id:field+"-"+(index+1),field,value:index+1,kind:"clothes",label,priceCents,rating:{stat,value:rating}
  })));
const accessories:Accessory[] = [
  {id:"canvas-belt",kind:"accessory",slot:"belt",label:"Canvas web belt",priceCents:2100,w:1,h:1,rating:{stat:"stamina",value:7}},
  {id:"leather-belt",kind:"accessory",slot:"belt",label:"Saddle leather belt",priceCents:5300,w:1,h:1,rating:{stat:"charisma",value:11}},
  {id:"star-belt",kind:"accessory",slot:"belt",label:"Lucky star buckle",priceCents:8200,w:1,h:1,rating:{stat:"luck",value:14}},
  {id:"cologne",kind:"accessory",slot:"scent",label:"Bergamot cologne",priceCents:6200,w:1,h:2,rating:{stat:"charisma",value:12}},
  {id:"cedar-cologne",kind:"accessory",slot:"scent",label:"Cedar & sage cologne",priceCents:3700,w:1,h:2,rating:{stat:"intellect",value:9}},
  {id:"socks",kind:"accessory",slot:"socks",label:"Cushioned socks",priceCents:1400,w:1,h:1,rating:{stat:"stamina",value:8}},
  {id:"compression-socks",kind:"accessory",slot:"socks",label:"Marathon socks",priceCents:3100,w:1,h:1,rating:{stat:"stamina",value:13}},
  {id:"charm",kind:"accessory",slot:"bracelet",label:"Clover bracelet",priceCents:4700,w:2,h:1,rating:{stat:"luck",value:12}},
  {id:"opal-cuff",kind:"accessory",slot:"bracelet",label:"Silver opal cuff",priceCents:7200,w:2,h:1,rating:{stat:"charisma",value:14}},
  {id:"hand-cream",kind:"accessory",slot:"cream",label:"Grip balm",priceCents:2600,w:1,h:1,rating:{stat:"dexterity",value:8}},
  {id:"mint-balm",kind:"accessory",slot:"cream",label:"Cooling mint balm",priceCents:1900,w:1,h:1,rating:{stat:"stamina",value:6}},
  {id:"puzzle-book",kind:"accessory",slot:"book",label:"Pocket crosswords",priceCents:2200,w:1,h:2,rating:{stat:"intellect",value:10}},
  {id:"earring-single",kind:"accessory",slot:"ears",label:"Single earring",priceCents:1800,w:1,h:1,rating:{stat:"charisma",value:8}},
  {id:"earring-pair",kind:"accessory",slot:"ears",label:"Earring pair",priceCents:3800,w:2,h:1,rating:{stat:"charisma",value:12}},
  {id:"nose-ring",kind:"accessory",slot:"nose",label:"Nose ring",priceCents:2400,w:1,h:1,rating:{stat:"luck",value:10}},
  {id:"towel",kind:"accessory",slot:"towel",label:"Service towel",priceCents:3000,w:2,h:2,rating:{stat:"dexterity",value:14}},
  {id:"pocket-notebook",kind:"accessory",slot:"notebook",label:"Pocket notebook",priceCents:4200,w:2,h:2,rating:{stat:"intellect",value:14}},
  {id:"lucky-coin",kind:"accessory",slot:"coin",label:"Lucky coin",priceCents:1600,w:1,h:1,rating:{stat:"luck",value:7}},
  {id:"timer",kind:"accessory",slot:"timer",label:"Pocket watch",priceCents:5400,w:2,h:1,rating:{stat:"intellect",value:13}},
];
// Suggestions are a shop filter only. All jobs can wear any personal item.
const preferredRoles:Record<string,string[]>={
  charisma:["server","manager","host-busser"],stamina:["dishwasher","cook","host-busser"],
  dexterity:["cook","chef","dishwasher","bartender"],intellect:["manager","chef","server","bartender"],
  luck:["manager","cook","dishwasher","chef","server","host-busser","bartender"],
};
export const styleCatalog = [...clothes, ...accessories].map(item=>{
  const {stat,value}=item.rating;
  // Round each piece before stacking so its label, total and task effects agree.
  const tenths=Math.round(value*10/GEAR_PER_ATTRIBUTE);
  const upkeep=itemMonthlyCents(item.priceCents);
  return {...item,rating:{stat,value:tenths*GEAR_PER_ATTRIBUTE/10},preferredRoleIds:preferredRoles[stat]!,
    effect:"+"+(tenths/10)+" "+stat[0]!.toUpperCase()+stat.slice(1),
    worn:item.kind==="accessory" && bodySlots.has(item.slot),
    monthlyCents:item.id==="top-2"?Math.round(upkeep/2):upkeep};
});
const byId=new Map(styleCatalog.map(item=>[item.id,item]));

// Run once for pre-shop worlds. Previously selected styles remain available after
// changing outfits. Legacy toggles become real items with a zero-cost receipt.
export function migrateStyles(db:Database):void {
  if (!db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('style_shop_v1','1')").run().changes) return;
  db.exec(`INSERT INTO style_profiles(character_id,role_id,pending)
    SELECT c.id,c.active_role_id,0 FROM characters c
    WHERE c.xp>0 OR c.skill_points<>${STARTER_SKILL_POINTS} OR EXISTS(SELECT 1 FROM starting_builds WHERE character_id=c.id)
    OR EXISTS(SELECT 1 FROM skill_unlocks WHERE character_id=c.id)`);
  const insert=db.prepare("INSERT INTO style_items(character_id,item_id,price_cents,slot,x,y) VALUES(?,?,0,?,?,?)");
  for (const row of db.prepare("SELECT id,creator_json FROM characters WHERE creator_json IS NOT NULL").all()) {
    const look=JSON.parse(String(row.creator_json));
    for (const item of clothes) {
      if (look[item.field]===item.value) insert.run(row.id!,item.id,null,null,null);
    }
    if (look.earrings) insert.run(row.id!,"earring-pair","ears",0,0);
    if (look.towel) insert.run(row.id!,"towel","towel",2,0);
    if (look.earrings || look.towel) {
      db.prepare("UPDATE characters SET creator_json=? WHERE id=?")
        .run(JSON.stringify({...look,earrings:false,towel:false}),row.id!);
    }
  }
}

import {discountPercent,retail} from "./attributes.js";

export function equippedStyles(db:Database,id:string){
  return db.prepare("SELECT item_id FROM style_items WHERE character_id=? AND slot IS NOT NULL ORDER BY item_id")
    .all(id).map(row=>String(row.item_id)).filter(item=>byId.has(item));
}

export function ownedGarments(db:Database,id:string){
  return db.prepare(`SELECT i.item_id AS id,i.price_cents AS paid,s.item_id AS known,s.wardrobe_id,s.hanger FROM style_items i
    LEFT JOIN home_wardrobe_slots s USING(character_id,item_id) WHERE i.character_id=? ORDER BY i.rowid`).all(id)
    .filter(row=>byId.get(String(row.id))?.kind==="clothes");
}

export function wardrobeSummary(db:Database,id:string,loaded?:LoadedHome,used=ownedGarments(db,id).length){
  const capacity=cabinetsAtHome(db,id,loaded).length*hangersPerCabinet;
  return {capacity,used,free:Math.max(0,capacity-used)};
}

// Packed, worn and inherited clothes still count. Someone who moved into
// a smaller home can keep their clothes, but cannot buy past its capacity.
function reserveHanger(db:Database,id:string){
  const cabinets=cabinetsAtHome(db,id),owned=ownedGarments(db,id);
  if(owned.length<cabinets.length*hangersPerCabinet){
    for(const {id:wardrobe} of cabinets){
      const filled=new Set(owned.filter(row=>row.wardrobe_id===wardrobe).map(row=>Number(row.hanger)));
      for(let hanger=0;hanger<hangersPerCabinet;hanger++)if(!filled.has(hanger))return {wardrobe,hanger};
    }
  }
  throw new ApiError(409,"Wardrobe full");
}

export function styleShop(db:Database,id:string,activeRoleId:string,chooseTeam:boolean) {
  const discount=discountPercent(db,id);
  const profile=db.prepare("SELECT role_id,pending FROM style_profiles WHERE character_id=?").get(id);
  // Purchases of retired items remain in old saves, outside the active wardrobe.
  const items=db.prepare("SELECT item_id,slot,x,y,price_cents FROM style_items WHERE character_id=? ORDER BY item_id").all(id)
    .filter(item=>byId.has(String(item.item_id)));
  const clothing=items.filter(item=>byId.get(String(item.item_id))?.kind==="clothes");
  const resaleCents=Object.fromEntries(clothing.map(item=>[String(item.item_id),Math.floor(Number(item.price_cents)/2)]));
  // Pre-existing worn jewelry keeps its slot and bonus. Ignore its former
  // bag coordinates immediately, without a write or a second purchase.
  const active=items.filter(item=>item.slot);
  const carried=active.filter(item=>!bodySlots.has(String(item.slot)))
    .map(item=>({itemId:String(item.item_id),x:Number(item.x),y:Number(item.y)}));
  return {roleId:profile?.role_id??activeRoleId,pending:chooseTeam && !!profile?.pending,
    discount,catalog:discount?styleCatalog.map(item=>({...item,priceCents:retail(item.priceCents,discount)})):styleCatalog,
    owned:items.map(item=>String(item.item_id)),columns,rows,carried,resaleCents,
    wardrobe:wardrobeSummary(db,id,undefined,clothing.length),
    equipped:active.map(item=>String(item.item_id))};
}

export function assertCanShop(db:Database,id:string):void {
  if (!db.prepare("SELECT 1 FROM style_profiles WHERE character_id=?").get(id))
    throw new ApiError(409,"Spend your starting skill points before shopping.");
  requireStartingCar(db,id);
}

// Another client can clock the worker in while this window has a draft open.
// Kept separate from the creation gate so owned items still work on shift.
export function clockedIn(db:Database,id:string):boolean {
  return !!db.prepare(`SELECT 1 FROM shift_presences WHERE character_id=?
    AND kind='employee' AND left_at IS NULL LIMIT 1`).get(id);
}

export function assertOffClock(db:Database,id:string):void {
  if (clockedIn(db,id)) throw new ApiError(409,"Clock out before shopping. You can still use the gear you already own.");
}

export function assertOutfitUnchanged(saved:unknown,look:Record<string,unknown>):void {
  const prior=saved?JSON.parse(String(saved)):{};
  for(const field of ["top","legs","shoes"])
    if(look[field]!==(prior[field]??0))throw new ApiError(403,"Change clothes at a wardrobe.");
}

// Moving an item or replacing a carried bonus frees its slot for the fit test only.
// Validate the entire rectangle before changing any existing placement.
function place(db:Database,id:string,item:Accessory,body:Record<string,unknown>):void {
  const placements=db.prepare("SELECT item_id,slot,x,y FROM style_items WHERE character_id=? AND slot IS NOT NULL")
    .all(id) as {item_id:string,slot:string,x:number,y:number}[];
  const previous=placements.find(row=>row.item_id===item.id);
  const obstacles=placements.filter(row=>row.slot!==item.slot && !bodySlots.has(row.slot)).map(row=>({
    ...row, shape:accessories.find(entry=>entry.id===row.item_id)!
  }));
  function fits(x:number,y:number) {
    return x>=0 && y>=0 && x+item.w<=columns && y+item.h<=rows &&
      obstacles.every(r=>x+item.w<=r.x || r.x+r.shape.w<=x || y+item.h<=r.y || r.y+r.shape.h<=y);
  }
  let x=body.x,y=body.y;
  if (x===undefined && y===undefined) {
    if (previous) throw new ApiError(409,"Already carried. Pick a new cell to move it.");
    const cell=Array.from({length:columns*rows},(_,i)=>[i%columns,Math.floor(i/columns)] as const)
      .find(([a,b])=>fits(a,b));
    if (!cell) throw new ApiError(409,"No free space. Unequip or move another item first.");
    [x,y]=cell;
  }
  if (typeof x!=="number" || typeof y!=="number" || !Number.isInteger(x) || !Number.isInteger(y))
    throw new ApiError(400,"Choose a whole column and row.");
  if (previous?.x===x && previous.y===y) throw new ApiError(409,"Already in that cell.");
  if (!fits(x,y)) throw new ApiError(409,"This item does not fit there.");
  db.prepare("UPDATE style_items SET slot=NULL,x=NULL,y=NULL WHERE character_id=? AND slot=?").run(id,item.slot);
  db.prepare("UPDATE style_items SET slot=?,x=?,y=? WHERE character_id=? AND item_id=?").run(item.slot,x,y,id,item.id);
}

// Called in the same write transaction as the training gate and wallet debit.
export function changeStyle(db:Database,id:string,body:Record<string,unknown>):void {
  assertCanShop(db,id);
  const action=body.action;
  if (action==="continue") {
    db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
    return;
  }
  const item=typeof body.itemId==="string" ? byId.get(body.itemId) : undefined;
  if (!item) throw new ApiError(404,"That style is unavailable.");
  const owned=db.prepare("SELECT slot FROM style_items WHERE character_id=? AND item_id=?").get(id,item.id);
  if (action==="buy") {
    assertOffClock(db,id);
    if (owned) throw new ApiError(409,"You already own this item.");
    const hanger=item.kind==="clothes"?reserveHanger(db,id):null;
    const price=retail(item.priceCents,discountPercent(db,id));
    const debit=db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?")
      .run(price,id,price);
    if (!debit.changes) throw new ApiError(409,"Insufficient shared funds.");
    db.prepare("INSERT INTO style_items(character_id,item_id,price_cents) VALUES(?,?,?)").run(id,item.id,price);
    if(hanger)db.prepare("INSERT INTO home_wardrobe_slots(character_id,item_id,wardrobe_id,hanger) VALUES(?,?,?,?)")
      .run(id,item.id,hanger.wardrobe,hanger.hanger);
    return;
  }
  if (action!=="equip" && action!=="unequip") throw new ApiError(400,"Unknown style action.");
  if (!owned) throw new ApiError(403,"Buy this item first.");
  if (item.kind==="accessory") {
    if(action==="equip" && item.worn){
      if(body.x!==undefined || body.y!==undefined)throw new ApiError(400,"Equip this item in its own slot.");
      if(owned.slot===item.slot)throw new ApiError(409,"Already wearing this item.");
      // The schema requires coordinates on any active slot. These values
      // are outside the bag and never travel in the carried-item list.
      db.prepare("UPDATE style_items SET slot=NULL,x=NULL,y=NULL WHERE character_id=? AND slot=?").run(id,item.slot);
      db.prepare("UPDATE style_items SET slot=?,x=-1,y=-1 WHERE character_id=? AND item_id=?").run(item.slot,id,item.id);
    } else if (action==="equip") {
      place(db,id,item,body);
    } else {
      db.prepare("UPDATE style_items SET slot=NULL,x=NULL,y=NULL WHERE character_id=? AND item_id=?").run(id,item.id);
    }
    return;
  }
  throw new ApiError(403,"Change clothes at a wardrobe.");
}

// Ratings join ordinary equipment before weighting. Stored items stay inert.
export function styleRatings(db:Database,id:string){
  const result:Record<string,number>={};
  if(characterHardship(db,id).styleDisabled)return result;
  const charm=workCharm(db,id);
  if(charm)result[charm.stat]=charm.value;
  const rows=db.prepare(`SELECT i.item_id,i.slot,c.creator_json FROM style_items i
    JOIN characters c ON c.id=i.character_id WHERE i.character_id=?`).all(id);
  const look=rows[0]?.creator_json ? JSON.parse(String(rows[0].creator_json)) : {};
  for(const row of rows){
    const item=byId.get(String(row.item_id));
    if(!item?.rating || (item.kind==="clothes" ? look[item.field]!==item.value : row.slot!==item.slot))continue;
    const {stat,value}=item.rating;
    result[stat]=(result[stat]??0)+value;
  }
  return result;
}

import {creatorPatch} from "./creator.js";
import {STARTER_SKILL_POINTS} from "./database.js";
import {requireStartingCar} from "./starting-car.js";
import {itemMonthlyCents} from "./ratings.js";
import {ApiError, type Database} from "./types.js";

type Purchase = {id:string, label:string, priceCents:number, rating?:{stat:string,value:number},
  effect:string, applies:"party"|"controlled"|"house"|"controlled-party"|"risk"|"controlled-house", bonus:number};
type Clothing = Purchase & {kind:"clothes", field:"top"|"legs"|"shoes", value:number};
type Accessory = Purchase & {kind:"accessory", slot:string, w:number, h:number};
const columns=4, rows=3;
const bodySlots=new Set(["belt","ears","nose","bracelet","socks","scent","cream"]);

const clothes:Clothing[] = [
  {id:"top-1", kind:"clothes", field:"top", value:1, label:"Casual overshirt", priceCents:9500,
    applies:"controlled", bonus:1, effect:"Helps with careful work"},
  {id:"top-2", kind:"clothes", field:"top", value:2, label:"Spill-resistant denim", priceCents:6500, rating:{stat:"charisma",value:8},
    applies:"risk", bonus:1, effect:"+8 Charisma rating · Low upkeep"},
  {id:"legs-1", kind:"clothes", field:"legs", value:1, label:"Chinos", priceCents:5000,
    applies:"party", bonus:1, effect:"Helps you serve guests"},
  {id:"legs-2", kind:"clothes", field:"legs", value:2, label:"Stretch cargo pants", priceCents:7800,
    applies:"house", bonus:0, rating:{stat:"stamina",value:12}, effect:"+12 Stamina rating"},
  {id:"shoes-1", kind:"clothes", field:"shoes", value:1, label:"Court shoes", priceCents:7500,
    applies:"house", bonus:1, effect:"Helps with work around the house"},
];
const accessories:Accessory[] = [
  {id:"canvas-belt",kind:"accessory",slot:"belt",label:"Canvas web belt",priceCents:2100,w:1,h:1,
    applies:"house",bonus:0,rating:{stat:"stamina",value:7},effect:"+7 Stamina rating"},
  {id:"leather-belt",kind:"accessory",slot:"belt",label:"Saddle leather belt",priceCents:5300,w:1,h:1,
    applies:"party",bonus:0,rating:{stat:"charisma",value:11},effect:"+11 Charisma rating"},
  {id:"star-belt",kind:"accessory",slot:"belt",label:"Lucky star buckle",priceCents:8200,w:1,h:1,
    applies:"house",bonus:0,rating:{stat:"luck",value:14},effect:"+14 Luck rating"},
  {id:"cologne",kind:"accessory",slot:"scent",label:"Bergamot cologne",priceCents:6200,w:1,h:2,
    applies:"party",bonus:1,rating:{stat:"charisma",value:12},effect:"+12 Charisma rating · Guest service"},
  {id:"cedar-cologne",kind:"accessory",slot:"scent",label:"Cedar & sage cologne",priceCents:3700,w:1,h:2,
    applies:"house",bonus:0,rating:{stat:"intellect",value:9},effect:"+9 Intellect rating"},
  {id:"socks",kind:"accessory",slot:"socks",label:"Cushioned socks",priceCents:1400,w:1,h:1,
    applies:"house",bonus:0,rating:{stat:"stamina",value:8},effect:"+8 Stamina rating"},
  {id:"compression-socks",kind:"accessory",slot:"socks",label:"Marathon socks",priceCents:3100,w:1,h:1,
    applies:"house",bonus:0,rating:{stat:"stamina",value:13},effect:"+13 Stamina rating"},
  {id:"charm",kind:"accessory",slot:"bracelet",label:"Clover bracelet",priceCents:4700,w:2,h:1,
    applies:"house",bonus:0,rating:{stat:"luck",value:12},effect:"+12 Luck rating"},
  {id:"opal-cuff",kind:"accessory",slot:"bracelet",label:"Silver opal cuff",priceCents:7200,w:2,h:1,
    applies:"party",bonus:0,rating:{stat:"charisma",value:14},effect:"+14 Charisma rating"},
  {id:"hand-cream",kind:"accessory",slot:"cream",label:"Grip balm",priceCents:2600,w:1,h:1,
    applies:"house",bonus:0,rating:{stat:"dexterity",value:8},effect:"+8 Dexterity rating"},
  {id:"mint-balm",kind:"accessory",slot:"cream",label:"Cooling mint balm",priceCents:1900,w:1,h:1,
    applies:"house",bonus:0,rating:{stat:"stamina",value:6},effect:"+6 Stamina rating"},
  {id:"puzzle-book",kind:"accessory",slot:"book",label:"Pocket crosswords",priceCents:2200,w:1,h:2,
    applies:"house",bonus:0,rating:{stat:"intellect",value:10},effect:"+10 Intellect rating"},
  {id:"earring-single", kind:"accessory", slot:"ears", label:"Single earring", priceCents:1800, w:1, h:1,
    applies:"party", bonus:1, effect:"+1 score per guest task phase"},
  {id:"earring-pair", kind:"accessory", slot:"ears", label:"Earring pair", priceCents:3800, w:2, h:1,
    applies:"party", bonus:2, effect:"+2 score per guest task phase"},
  {id:"nose-ring", kind:"accessory", slot:"nose", label:"Nose ring", priceCents:2400, w:1, h:1,
    applies:"controlled", bonus:1, effect:"+1 score per controlled action"},
  {id:"towel", kind:"accessory", slot:"towel", label:"Service towel", priceCents:3000, w:2, h:2,
    applies:"house", bonus:3, effect:"+3 score per house task phase"},
  {id:"pocket-notebook", kind:"accessory", slot:"notebook", label:"Pocket notebook", priceCents:4200, w:2, h:2,
    applies:"controlled-party", bonus:3, effect:"+3 on controlled guest actions"},
  {id:"lucky-coin", kind:"accessory", slot:"coin", label:"Lucky coin", priceCents:1600, w:1, h:1,
    applies:"risk", bonus:1, effect:"+1 score per risky action"},
  {id:"timer", kind:"accessory", slot:"timer", label:"Pocket watch", priceCents:5400, w:2, h:1,
    applies:"controlled-house", bonus:2, effect:"+2 on controlled house actions"},
];
// Suggestions are a shop filter only. All jobs can wear any personal item.
const preferredRoles:Record<string,string[]>={
  charisma:["server","manager","host-busser","owner"],stamina:["dishwasher","cook","host-busser"],
  dexterity:["cook","chef","dishwasher"],intellect:["owner","manager","chef","server"],
  luck:["owner","manager","cook","dishwasher","chef","server","host-busser"],
  party:["server","host-busser"],controlled:["chef","cook","dishwasher","server"],
  house:["dishwasher","manager","host-busser"],"controlled-party":["server","chef","cook"],
  risk:["owner","manager","chef"],"controlled-house":["dishwasher","manager","owner"],
};
export const styleCatalog = [...clothes, ...accessories].map(item=>({...item,
  preferredRoleIds:preferredRoles[item.rating?.stat??item.applies]!,
  worn:item.kind==="accessory" && bodySlots.has(item.slot),
  monthlyCents:item.id==="top-2"?Math.round(itemMonthlyCents(item.priceCents)/2):itemMonthlyCents(item.priceCents)}));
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

export function styleShop(db:Database,id:string,activeRoleId:string,chooseTeam:boolean) {
  const profile=db.prepare("SELECT role_id,pending FROM style_profiles WHERE character_id=?").get(id);
  // Purchases of retired items remain in old saves, outside the active wardrobe.
  const items=db.prepare("SELECT item_id,slot,x,y FROM style_items WHERE character_id=? ORDER BY item_id").all(id)
    .filter(item=>byId.has(String(item.item_id)));
  // Pre-existing worn jewelry keeps its slot and bonus. Ignore its former
  // bag coordinates immediately, without a write or a second purchase.
  const active=items.filter(item=>item.slot);
  const carried=active.filter(item=>!bodySlots.has(String(item.slot)))
    .map(item=>({itemId:String(item.item_id),x:Number(item.x),y:Number(item.y)}));
  return {roleId:profile?.role_id??activeRoleId,pending:chooseTeam && !!profile?.pending,
    catalog:styleCatalog,owned:items.map(item=>String(item.item_id)),columns,rows,carried,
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

export function assertStyleOwnership(db:Database,id:string,look:Record<string,unknown>):void {
  for (const item of clothes) {
    if (look[item.field]===item.value && !db.prepare("SELECT 1 FROM style_items WHERE character_id=? AND item_id=?").get(id,item.id))
      throw new ApiError(403,"Buy "+item.label+" before wearing it.");
  }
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
    const debit=db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?")
      .run(item.priceCents,id,item.priceCents);
    if (!debit.changes) throw new ApiError(409,"Insufficient personal funds.");
    db.prepare("INSERT INTO style_items(character_id,item_id,price_cents) VALUES(?,?,?)").run(id,item.id,item.priceCents);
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
  const person=db.prepare("SELECT creator_json,primary_color,secondary_color,hair_color FROM characters WHERE id=?").get(id)!;
  const look=person.creator_json ? JSON.parse(String(person.creator_json)) : {
    head:0,hair:1,tone:5,broad:false,beard:0,top:0,apron:2,legs:0,shoes:0,earrings:false,towel:false,
    primary:String(person.primary_color).slice(1),secondary:String(person.secondary_color).slice(1),
    hair_primary:String(person.hair_color).slice(1),hair_secondary:"5c473b",
  };
  if (action==="unequip" && look[item.field]!==item.value) throw new ApiError(409,"That style is no longer worn.");
  look[item.field]=action==="equip"?item.value:0;
  const patch=creatorPatch(look);
  db.prepare("UPDATE characters SET creator_json=?,hair_style=?,skin_tone=? WHERE id=?").run(patch.record,patch.hairStyle,patch.skinTone,id);
}

// Ratings join ordinary equipment before weighting. Stored items stay inert.
export function styleRatings(db:Database,id:string){
  const result:Record<string,number>={};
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

export function accessoryScore(db:Database,id:string,party:boolean,controlled:boolean):number {
  // Clothes follow the saved outfit. Body slots and packed bonuses both
  // require an active, owned item.
  const owned=db.prepare(`SELECT i.item_id,i.slot,c.creator_json FROM style_items i
    JOIN characters c ON c.id=i.character_id WHERE i.character_id=?`).all(id);
  const look=owned[0]?.creator_json ? JSON.parse(String(owned[0].creator_json)) : {};
  const applies={party,controlled,house:!party,"controlled-party":controlled && party,
    risk:!controlled,"controlled-house":controlled && !party};
  let score=0;
  for (const row of owned) {
    const item=byId.get(String(row.item_id));
    if (!item || !applies[item.applies]) continue;
    if (item.kind==="clothes" ? look[item.field]===item.value : row.slot===item.slot) score+=item.bonus;
  }
  return score;
}

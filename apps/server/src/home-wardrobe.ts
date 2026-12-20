import {bumpDraftRevision,draftRevision} from "./character-checkout.js";
import {characterLook} from "./character-look.js";
import {furnitureById,homeFloors,type HomeLayout} from "./home-layout.js";
import {assertOffClock,changeStyle,styleCatalog,styleShop} from "./style-shop.js";
import {ApiError,type Database} from "./types.js";

const garments=new Set(styleCatalog.filter(item=>item.kind==="clothes").map(item=>item.id));
const capacity=6;

// Called inside the resident's live visit transaction. Nothing in a visitor
// snapshot includes the owner's closet or which clothes they have packed.
export function useWardrobe(db:Database,id:string,body:Record<string,unknown>){
  assertOffClock(db,id);
  const {wardrobeId,operation,itemId}=body;
  const room=db.prepare(`SELECT h.layout_json,p.floor,p.x,p.y FROM player_housing h
    JOIN home_visitors p USING(character_id) WHERE h.character_id=?`).get(id)!;
  const levels=homeFloors(JSON.parse(String(room.layout_json)) as HomeLayout);
  const wardrobe=(o:{definitionId:string})=>furnitureById.get(o.definitionId)?.category==="wardrobe";
  const cabinet=levels[Number(room.floor)]?.objects.find(o=>o.id===wardrobeId && wardrobe(o));
  if(!cabinet)throw new ApiError(409,"That wardrobe is no longer on this floor.");
  const {width,height}=furnitureById.get(cabinet.definitionId)!;
  const [w,d]=cabinet.rotation%180?[height,width] as const:[width,height] as const;
  const distance=(delta:number,span:number)=>Math.max(0,-delta,delta-span);
  if(Math.hypot(distance(Number(room.x)-cabinet.x,w),distance(Number(room.y)-cabinet.y,d))>5.31)
    throw new ApiError(409,"Walk closer to the wardrobe.");

  const placed=new Set(levels.flatMap(f=>f.objects.filter(wardrobe).map(o=>o.id)));
  const owned=db.prepare(`SELECT i.item_id AS id,s.item_id AS known,s.wardrobe_id,s.hanger FROM style_items i
    LEFT JOIN home_wardrobe_slots s USING(character_id,item_id) WHERE i.character_id=? ORDER BY i.rowid`).all(id)
    .filter(o=>garments.has(String(o.id)));
  const slots=Array.from({length:capacity},()=>"");
  for(const row of owned)if(row.wardrobe_id===wardrobeId)slots[Number(row.hanger)]=String(row.id);
  const assign=(key:string,pos:number)=>{
    db.prepare(`INSERT INTO home_wardrobe_slots(character_id,item_id,wardrobe_id,hanger) VALUES(?,?,?,?)
      ON CONFLICT(character_id,item_id) DO UPDATE SET wardrobe_id=excluded.wardrobe_id,hanger=excluded.hanger`)
      .run(id,key,pos<0?null:cabinet.id,pos<0?null:pos);
    const old=slots.indexOf(key);
    if(old>=0)slots[old]="";
    if(pos>=0)slots[pos]=key;
  };
  // Only new purchases are hung automatically. Explicitly packed garments
  // stay packed. A stored or sold cabinet never makes any item inaccessible.
  const available=owned.filter(o=>!o.wardrobe_id||!placed.has(String(o.wardrobe_id)));
  if(operation==="open"){
    for(const row of available){
      if(row.known)continue;
      const free=slots.indexOf("");
      if(free<0)break;
      assign(String(row.id),free);
    }
  }else{
    if(typeof itemId!=="string"||!owned.some(o=>o.id===itemId))throw new ApiError(403,"Choose a garment you own.");
    if(operation==="hang"){
      if(!available.some(o=>o.id===itemId))throw new ApiError(409,"That piece already has a hanger.");
      const free=slots.indexOf("");
      if(free<0)throw new ApiError(409,"Pack a piece to free up a hanger.");
      assign(itemId,free);
    }else{
      if(!slots.includes(itemId))throw new ApiError(409,"Select a piece hanging in this wardrobe.");
      if(operation==="pack")assign(itemId,-1);
      else if(operation==="equip"||operation==="unequip"){
        if(body.revision!==draftRevision(db,id))throw new ApiError(409,"Your outfit changed. Reopen the wardrobe.");
        changeStyle(db,id,{action:operation,itemId});
        bumpDraftRevision(db,id);
      }else throw new ApiError(400,"Choose a wardrobe action.");
    }
  }
  const profile=db.prepare("SELECT * FROM characters WHERE id=?").get(id)!;
  const appearance=characterLook(profile,styleShop(db,id,String(profile.active_role_id),false).equipped);
  if(operation==="equip"||operation==="unequip"||operation==="open")
    db.prepare("UPDATE home_visitors SET appearance=? WHERE character_id=?").run(JSON.stringify(appearance),id);
  return {slots,packed:available.map(o=>String(o.id)).filter(key=>!slots.includes(key))
    .concat(operation==="pack"?[String(itemId)]:[]),appearance,draftRevision:draftRevision(db,id)};
}

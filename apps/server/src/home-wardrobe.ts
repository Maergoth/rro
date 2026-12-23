import {bumpDraftRevision,draftRevision} from "./character-checkout.js";
import {characterLook} from "./character-look.js";
import {creatorPatch} from "./creator.js";
import {cabinetsAtHome,hangersPerCabinet} from "./home-cabinets.js";
import {assertOffClock,ownedGarments,styleCatalog,styleShop} from "./style-shop.js";
import {ApiError,type Database} from "./types.js";
import {wallet} from "./wallet.js";

// Only a resident's authenticated visit may mutate their garments. A
// roommate sees the same furniture with a separate private rail.
export function useWardrobe(db:Database,id:string,body:Record<string,unknown>){
  assertOffClock(db,id);
  const {wardrobeId,operation,itemId}=body;
  const room=db.prepare("SELECT floor,x,y FROM home_visitors WHERE character_id=?").get(id)!;
  const cabinets=cabinetsAtHome(db,id);
  const cabinet=cabinets.find(c=>c.id===wardrobeId&&c.floor===room.floor);
  if(!cabinet)throw new ApiError(409,"That wardrobe is no longer on this floor.");
  const distance=(delta:number,span:number)=>Math.max(0,-delta,delta-span);
  if(Math.hypot(distance(Number(room.x)-cabinet.x,cabinet.width),distance(Number(room.y)-cabinet.y,cabinet.height))>5.31)
    throw new ApiError(409,"Walk closer to the wardrobe.");

  const placed=new Set(cabinets.map(c=>c.id));
  const owned=ownedGarments(db,id);
  const slots=Array.from({length:hangersPerCabinet},()=>"");
  for(const row of owned)if(row.wardrobe_id===wardrobeId)slots[Number(row.hanger)]=String(row.id);
  const packed=new Set(owned.filter(o=>!o.wardrobe_id||!placed.has(String(o.wardrobe_id))).map(o=>String(o.id)));
  const assign=(key:string,pos:number)=>{
    db.prepare(`INSERT INTO home_wardrobe_slots(character_id,item_id,wardrobe_id,hanger) VALUES(?,?,?,?)
      ON CONFLICT(character_id,item_id) DO UPDATE SET wardrobe_id=excluded.wardrobe_id,hanger=excluded.hanger`)
      .run(id,key,pos<0?null:cabinet.id,pos<0?null:pos);
    if(pos<0){
      slots[slots.indexOf(key)]="";
      packed.add(key);
    }else{
      slots[pos]=key;
      packed.delete(key);
    }
  };
  const profile=db.prepare("SELECT * FROM characters WHERE id=?").get(id)!;
  let saleCents=0;
  if(operation==="open"){
    // Hang pre-wardrobe saves and garments from a previous address or a
    // removed cabinet. An explicit pack remains packed until hung again.
    for(const row of owned){
      if(!packed.has(String(row.id))||row.known&&row.wardrobe_id===null)continue;
      const free=slots.indexOf("");
      if(free<0)break;
      assign(String(row.id),free);
    }
  }else{
    const receipt=owned.find(o=>o.id===itemId);
    const item=styleCatalog.find(entry=>entry.id===itemId);
    if(!receipt||!item||item.kind!=="clothes")throw new ApiError(403,"Choose a garment you own.");
    const look=profile.creator_json?JSON.parse(String(profile.creator_json)):{
      head:0,hair:1,tone:5,broad:false,beard:0,top:0,apron:2,legs:0,shoes:0,earrings:false,towel:false,
      primary:String(profile.primary_color).slice(1),secondary:String(profile.secondary_color).slice(1),
      hair_primary:String(profile.hair_color).slice(1),hair_secondary:"5c473b",
    };
    const worn=look[item.field]===item.value;
    const index=slots.indexOf(item.id);
    if(operation==="hang"){
      if(!packed.has(item.id))throw new ApiError(409,"That piece already has a hanger.");
      const free=slots.indexOf("");
      if(free<0)throw new ApiError(409,"Pack a piece to free up a hanger.");
      assign(item.id,free);
    }else{
      // A worn item may be packed if its cabinet disappeared. Let the
      // player return to their free outfit even when the rail is full.
      const fromPack=packed.has(item.id)&&(operation==="sell"||operation==="unequip");
      if(index<0&&!fromPack)throw new ApiError(409,"Select a piece hanging in this wardrobe.");
      if(worn&&(operation==="pack"||operation==="sell"))throw new ApiError(409,"Take this piece off first.");
      if(operation==="pack")assign(item.id,-1);
      else if(operation==="equip"||operation==="unequip"||operation==="sell"){
        if(body.revision!==draftRevision(db,id))throw new ApiError(409,"Your outfit changed. Reopen the wardrobe.");
        if(operation==="sell"){
          saleCents=Math.floor(Number(receipt.paid)/2);
          db.prepare("DELETE FROM style_items WHERE character_id=? AND item_id=?").run(id,item.id);
          db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(saleCents,id);
          if(index>=0)slots[index]="";
          packed.delete(item.id);
        }else{
          if(operation==="unequip"&&!worn)throw new ApiError(409,"That style is no longer worn.");
          look[item.field]=operation==="equip"?item.value:0;
          const patch=creatorPatch(look);
          db.prepare("UPDATE characters SET creator_json=?,hair_style=?,skin_tone=? WHERE id=?")
            .run(patch.record,patch.hairStyle,patch.skinTone,id);
          profile.creator_json=patch.record;
          profile.hair_style=patch.hairStyle;
          profile.skin_tone=patch.skinTone;
        }
        bumpDraftRevision(db,id);
      }else throw new ApiError(400,"Choose a wardrobe action.");
    }
  }
  const shop=styleShop(db,id,String(profile.active_role_id),false);
  const appearance=characterLook(profile,shop.equipped);
  if(operation==="equip"||operation==="unequip"||operation==="open")
    db.prepare("UPDATE home_visitors SET appearance=? WHERE character_id=?").run(JSON.stringify(appearance),id);
  return {slots,packed:[...packed],appearance,draftRevision:draftRevision(db,id),styleShop:shop,saleCents,...wallet(db,id)};
}

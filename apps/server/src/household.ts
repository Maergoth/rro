import {furnitureById} from "./home-layout.js";
import {cityPlayer} from "./city-presence.js";
import {discountPercent,retail} from "./attributes.js";
import type {ContentRegistry} from "./content.js";
import {transaction} from "./database.js";
import {RESTED_XP_LIMIT,restedXp} from "./rested-xp.js";
import {assertOffClock} from "./style-shop.js";
import {buyDevice,deviceCatalog,deviceModel} from "./personal-devices.js";
import {ApiError,type Database} from "./types.js";

// Shelf life in days, breakfast portions per supplier pack.
const packs:Record<string,[number,number]>={
  "egg-carton":[14,6],"bakery-loaf":[5,5],"milk-carton":[6,4],"fruit-crate":[5,6],
  "leafy-vegetables":[4,5],"canned-tomatoes":[90,4],"flour-sack":[60,12],"meat-tray":[3,6],
};
const recipes=[
  {id:"omelet",name:"Omelet",uses:["egg-carton"],xp:50},
  {id:"toast",name:"French toast",uses:["bakery-loaf","milk-carton","egg-carton"],xp:100},
  {id:"cakes",name:"Fruit pancakes",uses:["flour-sack","milk-carton","fruit-crate"],xp:100},
  {id:"skillet",name:"Breakfast hash",uses:["meat-tray","leafy-vegetables","canned-tomatoes"],xp:125}
];
type Lot={key:string,portions:number,until:number};
type Stock={lots:Lot[],meal?:{id:string,name:string,xp:number,until:number}};
const day=86400000;
export function hasPremiumPhone(db:Database,id:string){
  const model=deviceModel(Number(db.prepare("SELECT phone FROM households WHERE character_id=?").get(id)?.phone));
  return !!model&&model!=="basic";
}
export function hasPhone(db:Database,id:string){
  return !!db.prepare("SELECT phone FROM households WHERE character_id=?").get(id)?.phone;
}

export function household(db:Database,reg:ContentRegistry,id:string,session:string,body:Record<string,unknown>,now=Date.now()){
  return transaction(db,()=>{
    assertOffClock(db,id);
    if(!db.prepare("SELECT 1 FROM sessions WHERE id=? AND character_id=? AND expires_at>?").get(session,id,now))
      throw new ApiError(401,"Sign in to this character again.");
    const home=db.prepare("SELECT layout_json,version FROM player_housing WHERE character_id=? AND tenure IS NOT NULL").get(id);
    if(!home)throw new ApiError(409,"Move into a home first.");
    const row=db.prepare("SELECT * FROM households WHERE character_id=?").get(id);
    let revision=Number(row?.revision??0),phone=Number(row?.phone??0),last=Number(row?.breakfast_at??0),earned=0,expired=0;
    const pantry=row?JSON.parse(String(row.provisions)):null;
    const stock:Stock=pantry?.lots?pantry:{lots:[{key:"egg-carton",portions:2,until:now+14*day}]};
    const discount=discountPercent(db,id);
    const catalog=Object.entries(packs).map(([key,[days,portions]])=>{
      const item=reg.supplies.find(s=>s.id===key)!;
      const variant=item.variants[0]!;
      return {key,sku:variant.key,name:item.name,price:retail(variant.priceCents,discount),days,portions};
    });
    const devices=deviceCatalog(discount),device=devices[0]!.price;
    const action=body.action;
    if(action!=="view"&&body.revision!==revision)throw new ApiError(409,"The pantry changed. Check your supplies again.");
    if(body.source==="phone"&&!phone)throw new ApiError(403,"Get a cellphone from the paper first.");
    stock.lots=stock.lots.filter(lot=>{
      if(lot.until>now)return true;
      expired+=lot.portions;
      return false;
    });
    const stale=!!stock.meal&&stock.meal.until<=now;
    if(stale)delete stock.meal;
    const debit=(price:number)=>{
      if(body.price!==price)throw new ApiError(409,"The quote changed. Please refresh.");
      if(!db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?").run(price,id,price).changes)
        throw new ApiError(409,"Insufficient shared funds.");
    };
    if(action==="phone"){
      // Older newspaper clients offered just the Slate One.
      phone=buyDevice(db,id,body.model===undefined?{...body,model:"slate"}:body,phone,discount);
    }else if(action==="order"){
      if(!Array.isArray(body.items)||!body.items.length||body.items.length>12||stock.lots.length+body.items.length>24)
        throw new ApiError(400,"Order up to 12 packs. The pantry holds 24.");
      let total=0;
      for(const sku of body.items){
        const pack=catalog.find(p=>p.sku===sku);
        if(!pack)throw new ApiError(400,"Choose a listed grocery pack.");
        total+=pack.price;
        stock.lots.push({key:pack.key,portions:pack.portions,until:now+day*pack.days});
      }
      debit(total);
      stock.lots.sort((a,b)=>a.until-b.until);
    }else if(action==="cook"||action==="eat"){
      // A street visit is established by walking over the threshold. Only the
      // server knows that token, the floor and the position within the room.
      const street=body.street===true;
      const here=street?db.prepare(`SELECT v.floor,v.x,v.y FROM home_visitors v JOIN residential_sites s
        ON s.character_id=v.owner_id WHERE v.character_id=? AND v.owner_id=? AND v.session_id=?
        AND v.visit_id LIKE 'city-%' AND v.expires_at>? AND s.site_id=?`).get(id,id,session,now,String(body.siteId)):
        db.prepare(`SELECT floor FROM home_visitors WHERE character_id=? AND owner_id=?
          AND session_id=? AND visit_id=? AND visit_id NOT LIKE 'city-%' AND expires_at>?`).get(id,id,session,String(body.visitId),now);
      if(!here)throw new ApiError(403,"Use your kitchen at home.");
      if(street){
        const walker=cityPlayer(db,id,now);
        if(!walker?.visiting||walker.mode!=="foot"||walker.session!==session||walker.journey!==body.journey||
            body.ownerId!==id||home.version!==body.version)
          throw new ApiError(409,"Walk back to the kitchen and check the appliance again.");
      }
      const plan=JSON.parse(String(home.layout_json));
      const floors=[plan,...(plan.upperFloors??[])];
      const installed=(name:string,local=false)=>floors.some((floor,index)=>(!local||index===here.floor)&&
        floor.objects.some((o:{id:string,definitionId:string,x:number,y:number,rotation:number})=>{
          const def=furnitureById.get(o.definitionId);
          if(!def||o.definitionId!==name&&def.action!==name)return false;
          if(!local)return true;
          if(o.id!==body.fixture)return false;
          if(!street)return true;
          const width=o.rotation%180?def.height:def.width,height=o.rotation%180?def.width:def.height;
          const x=Number(here.x)-o.x,y=Number(here.y)-o.y;
          return Math.hypot(Math.max(0,-x,x-width),Math.max(0,-y,y-height))<=5.4;
        }));
      if(action==="cook"){
        if(!installed("fridge")||!installed("range",true))throw new ApiError(409,"Use a range and refrigerator.");
        if(stock.meal)throw new ApiError(409,"Finish the last plate first.");
        const recipe=recipes.find(r=>r.id===body.recipe);
        if(!recipe)throw new ApiError(400,"Choose a breakfast.");
        for(const key of recipe.uses){
          const lot=stock.lots.find(l=>l.key===key&&l.portions>0);
          if(!lot)throw new ApiError(409,"Check the fridge for missing ingredients.");
          lot.portions--;
        }
        stock.lots=stock.lots.filter(l=>l.portions>0);
        const herbs=recipe.id==="omelet"&&body.herbs===true&&installed("plants");
        stock.meal={id:recipe.id,name:herbs?"Herb omelet":recipe.name,xp:recipe.xp+(herbs?25:0),until:now+7200000};
      }else{
        if(!["table-two","coffee-table","island","counter"].some(name=>installed(name,true)))throw new ApiError(409,"Sit down to eat at a table.");
        if(!stock.meal)throw new ApiError(409,"That meal is no longer fresh.");
        if(!last||last+8*3600000<=now){
          earned=Math.min(stock.meal.xp,RESTED_XP_LIMIT-restedXp(db,id));
          if(earned>0){
            db.prepare(`INSERT INTO rested_xp(character_id,remaining) VALUES(?,?)
              ON CONFLICT(character_id) DO UPDATE SET remaining=remaining+excluded.remaining`).run(id,earned);
            last=now;
          }
        }
        delete stock.meal;
      }
    }else if(action!=="view")throw new ApiError(400,"Choose a household action.");
    // No calendar job or heartbeat. Reconcile dated batches on entry and use.
    if(!pantry?.lots||expired||stale||action!=="view"){
      db.prepare(`INSERT INTO households(character_id,revision,phone,provisions,breakfast_at) VALUES(?,?,?,?,?)
        ON CONFLICT(character_id) DO UPDATE SET revision=excluded.revision,phone=excluded.phone,
        provisions=excluded.provisions,breakfast_at=excluded.breakfast_at`).run(id,++revision,phone,JSON.stringify(stock),last);
    }
    const cash=Number(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id)!.cash_cents);
    return {revision,phone:!!phone,phoneModel:deviceModel(phone),device,devices,discount,expired,stale,earned,cash,now,bonusAt:last?last+8*3600000:0,catalog,recipes,...stock};
  });
}

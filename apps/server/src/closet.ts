import {newId,transaction} from "./database.js";
import type {ContentRegistry} from "./content.js";
import {ApiError,type Database} from "./types.js";
import {timerSource} from "./burners.js";
import {EGG_TIMER_ID} from "./work-gear.js";
import {wornEditions} from "./gear-stats.js";
import {requireFit} from "./vitals.js";

// Each physical copy has one owner and at most one borrower. A worker can
// carry one house tool alongside personal gear, including when covering.
export function closet(db:Database,reg:ContentRegistry,character:string,body:Record<string,unknown>){
  return transaction(db,()=>{
    const shift=String(body.shiftId??"");
    const presence=db.prepare(`SELECT s.restaurant_id house,p.role_id duty,r.is_npc npc,
        r.owner_character_id owner,r.treasury_cents funds
      FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id JOIN restaurants r ON r.id=s.restaurant_id
      WHERE p.service_shift_id=? AND p.character_id=? AND p.kind='employee' AND p.left_at IS NULL
      AND s.state IN ('crew-call','open','closing') AND r.status='active'`).get(shift,character);
    if(!presence)throw new ApiError(403,"Clock in as an employee to use this closet.");
    const action=body.action??"list";
    if(action!=="list" && action!=="return")requireFit(db,shift,character);
    const house=String(presence.house);
    const manage=presence.owner===character || presence.duty==="manager";
    const timer=reg.roleEquipmentById.get(EGG_TIMER_ID)!;
    const stock=reg.content.roleEquipment.items.filter(item=>item.restaurantOnly && !item.lootOnly && item.id!==timer.id);
    // NPC operators supply a starter kit. Player restaurants start empty.
    if(presence.npc && !presence.owner && db.prepare("INSERT OR IGNORE INTO npc_closet VALUES (?)").run(house).changes){
      const insert=db.prepare("INSERT INTO house_stock(id,restaurant_id,item_id,acquired_at) VALUES(?,?,?,?)");
      for(const item of stock)if(item.kind==="equipment" && !item.edition)insert.run(newId("stock"),house,item.id,Date.now());
    }
    const shared=action==="timer" || (action==="buy" && body.itemId===timer.id);
    const item=shared?timer:stock.find(i=>i.id===body.itemId);
    if(action==="buy" || shared){
      if(!manage)throw new ApiError(403,"Only the owner or manager on duty can buy supplies.");
      if(!item)throw new ApiError(400,"Select restaurant equipment.");
      if(shared && timerSource(db,reg,house))throw new ApiError(409,"This kitchen already has an egg timer.");
      if(!db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=? AND treasury_cents>=?")
        .run(item.priceCents,house,item.priceCents).changes)throw new ApiError(409,"Insufficient restaurant funds.");
      const serial=newId("stock"),now=Date.now();
      db.prepare("INSERT INTO house_stock(id,restaurant_id,item_id,acquired_at) VALUES(?,?,?,?)").run(serial,house,item.id,now);
      db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,character_id,category,amount_cents,reference_type,reference_id,created_at)
        VALUES(?,?,?,'closet-purchase',?,'stock',?,?)`).run(newId("ledger"),house,character,-item.priceCents,serial,now);
    }else if(action==="borrow" || action==="return"){
      if(!item)throw new ApiError(400,"Select restaurant equipment.");
      if(action==="return"){
        if(!db.prepare("UPDATE house_stock SET borrower=NULL,shift_id=NULL WHERE shift_id=? AND borrower=? AND item_id=?")
          .run(shift,character,item.id).changes)throw new ApiError(409,"You are not carrying that tool.");
      }else{
        const unit=db.prepare("SELECT id FROM house_stock WHERE restaurant_id=? AND borrower IS NULL AND item_id=? ORDER BY acquired_at LIMIT 1")
          .get(house,item.id);
        if(!unit)throw new ApiError(409,"The last copy is out. Choose another tool.");
        const previous=db.prepare("SELECT id,item_id FROM house_stock WHERE borrower=? AND shift_id=?").get(character,shift);
        if(previous?.item_id===item.id)throw new ApiError(409,"You already have one.");
        if(previous)db.prepare("UPDATE house_stock SET borrower=NULL,shift_id=NULL WHERE id=?").run(previous.id!);
        db.prepare("UPDATE house_stock SET borrower=?,shift_id=? WHERE id=?").run(character,shift,unit.id!);
      }
    }else if(action!=="list")throw new ApiError(400,"Unknown closet action.");
    if(action!=="list")db.prepare("UPDATE service_shifts SET version=version+1 WHERE id=?").run(shift);
    const duty=String(presence.duty);
    const equipped=wornEditions(db,reg,character,duty,shift).get(duty);
    const rows=db.prepare(`SELECT i.item_id itemId,c.name holder,i.borrower=? mine FROM house_stock i
      LEFT JOIN characters c ON c.id=i.borrower WHERE i.restaurant_id=? ORDER BY i.acquired_at`).all(character,house);
    return {manage,duty:presence.duty,treasuryCents:manage?db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house)!.treasury_cents:null,
      timerSource:timerSource(db,reg,house),
      eggTimer:{id:timer.id,iconId:timer.iconId,priceCents:timer.priceCents,monthlyCents:timer.monthlyCents},
      stock:stock.map(item=>{
        const copies=rows.filter(r=>r.itemId===item.id);
        const setPieces=item.edition?.members.filter(member=>equipped?.has(member.id)).length??0;
        return {id:item.id,available:copies.filter(row=>!row.holder).length,total:copies.length,
          ...(item.edition?{setPieces,setActive:setPieces>=item.edition.required}:{}),
          holders:copies.filter(row=>row.holder).map(row=>row.holder),mine:copies.some(row=>row.mine)};
      })};
  });
}

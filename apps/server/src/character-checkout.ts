import type {ContentRegistry} from "./content.js";
import {addCharacter,selectCharacter} from "./auth.js";
import {transaction} from "./database.js";
import {equipInventoryItem,purchaseInventoryItem,unequipInventoryItem,useInventoryItem} from "./inventory-service.js";
import {buyStartingCar,requireStartingCar} from "./starting-car.js";
import {changeStyle,assertCanShop} from "./style-shop.js";
import {train,training} from "./training.js";
import {ApiError,type AuthenticatedAccount,type Database} from "./types.js";

export function draftRevision(db:Database,id:string) {
  const row=db.prepare(`SELECT generation,
    COALESCE((SELECT value FROM application_meta WHERE key=?),'0') AS revision
    FROM careers WHERE character_id=?`).get("checkout:"+id,id);
  return id+"."+String(row?.generation)+"."+String(row?.revision);
}

function fields(value:unknown) {
  if(!value || typeof value!=="object" || Array.isArray(value))throw new ApiError(400,"Check the character choices.");
  return value as Record<string,unknown>;
}

export function nextLineupSeed(db:Database,account:AuthenticatedAccount) {
  const slots=db.prepare("SELECT count(*) AS n FROM characters WHERE account_id=?").get(account.id);
  return draftRevision(db,account.characterId)+":"+slots?.n;
}

// Only intents cross the wire. Prices, ownership, bag geometry and eligibility
// use the same rules as individual transactions. A late error rolls back all of them.
export function checkout(db:Database,reg:ContentRegistry,source:AuthenticatedAccount,token:string,
    body:Record<string,unknown>,applyAppearance:(account:AuthenticatedAccount,creator:unknown)=>void) {
  return transaction(db,()=>{
    if(body.revision!==draftRevision(db,source.characterId))throw new ApiError(409,"Your saved character changed. Reopen the creator.");
    if(!Array.isArray(body.changes) || body.changes.length>512)throw new ApiError(400,"Invalid shopping list.");
    const creating=body.newCharacter===true;
    const name=typeof body.name==="string" ? body.name.replace(/\s+/g," ").trim() : "";
    if(creating || body.name!==undefined){
      if(name.length<2 || name.length>40 || /[<>\x00-\x1f]/.test(name))throw new ApiError(400,"Choose a name of 2–40 characters.");
      if(db.prepare("SELECT 1 FROM characters WHERE account_id=? AND name=? COLLATE NOCASE AND id<>?")
          .get(source.id,name,creating?"":source.characterId))throw new ApiError(409,"Choose a different name from your other characters.");
      if(!body.training)throw new ApiError(409,"Choose a name during character creation.");
    }
    const seed=creating?nextLineupSeed(db,source):undefined;
    const account=creating?addCharacter(db,reg,source,name):source;
    const id=account.characterId;
    if(name&&!creating)db.prepare("UPDATE characters SET name=? WHERE id=?").run(name,id);
    if(training(db,reg,id).starter && (!body.training || !body.creator))
      throw new ApiError(409,"Finish your appearance and training first.");
    if(body.training)train(db,reg,id,fields(body.training),seed);
    if(body.car)buyStartingCar(db,reg,id,fields(body.car));
    requireStartingCar(db,id);
    if(body.changes.length)assertCanShop(db,id);
    for(const entry of body.changes){
      const change=fields(entry);
      switch(change.kind) {
        case "style":
          if(change.action==="continue")throw new ApiError(400,"Finish the draft after shopping.");
          changeStyle(db,id,change);
          break;
        case "purchase":purchaseInventoryItem(db,reg,account,change);break;
        case "equip":equipInventoryItem(db,reg,account,change);break;
        case "unequip":unequipInventoryItem(db,reg,account,change);break;
        case "use":useInventoryItem(db,reg,account,change);break;
        default:throw new ApiError(400,"Unknown gear choice.");
      }
    }
    if(body.creator!==undefined)applyAppearance(account,body.creator);
    if(body.finishSetup===true)changeStyle(db,id,{action:"continue"});
    if(body.training && body.finishSetup!==true)throw new ApiError(409,"Finish your starting gear choices.");
    db.prepare(`INSERT INTO application_meta(key,value) VALUES(?, '1')
      ON CONFLICT(key) DO UPDATE SET value=CAST(value AS INTEGER)+1`).run("checkout:"+id);
    if(creating)selectCharacter(db,source,token,id);
  });
}

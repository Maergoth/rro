import type {ContentRegistry} from "./content.js";
import {transaction} from "./database.js";
import {ApiError,type AuthenticatedAccount,type Database} from "./types.js";
import {characterLook} from "./character-look.js";
import {draftRevision,bumpDraftRevision} from "./character-checkout.js";
import {assertCanShop,changeStyle,styleCatalog,styleShop} from "./style-shop.js";
import {getInventoryState,equipInventoryItem,unequipInventoryItem,useInventoryItem} from "./inventory-service.js";

// The catalog and skill tree are already in bootstrap. Send only this player's
// holdings and the outfit shown in the character preview when a bag is opened.
export function personalInventory(db:Database,account:AuthenticatedAccount):Record<string,unknown> {
  const state=getInventoryState(db,account);
  const id=account.characterId;
  const {owned,carried,equipped,wardrobe,resaleCents}=styleShop(db,id,String(state.activeRoleId),false);
  const row=db.prepare("SELECT creator_json,outfit,primary_color,secondary_color,skin_tone,hair_style,hair_color FROM characters WHERE id=?").get(id)!;
  return {...state,characterId:id,draftRevision:draftRevision(db,id),appearance:characterLook(row,equipped),
    styleShop:{owned,carried,equipped,wardrobe,resaleCents}};
}

export function manageInventory(db:Database,reg:ContentRegistry,account:AuthenticatedAccount,input:Record<string,unknown>) {
  return transaction(db,()=>{
    const id=account.characterId;
    const {itemId,action,roleId,slotId,replaceId,expectedQuantity}=input;
    if(input.revision!==draftRevision(db,id))throw new ApiError(409,"Your inventory changed. Check the refreshed items.");
    if(typeof itemId!=="string"||typeof action!=="string"||!["equip","unequip","use"].includes(action))
      throw new ApiError(400,"Choose an item and an inventory action.");
    assertCanShop(db,id);
    const style=styleCatalog.find(item=>item.id===itemId);
    if(style){
      if(style.kind==="clothes")throw new ApiError(403,"Change clothes at a wardrobe.");
      changeStyle(db,id,input);
    }else if(action==="use"){
      if(!Number.isInteger(expectedQuantity))throw new ApiError(400,"Confirm how many you own.");
      useInventoryItem(db,reg,account,{itemId,roleId,expectedQuantity});
    }else{
      if(typeof roleId!=="string"||typeof slotId!=="string")throw new ApiError(400,"Choose a job and equipment slot.");
      // A failed replacement must leave the original item and event history intact.
      if(action==="unequip"||replaceId!==undefined){
        const old=unequipInventoryItem(db,reg,account,{roleId,slotId});
        if(old.itemId!==(action==="unequip"?itemId:replaceId))throw new ApiError(409,"Your equipment changed. Check the refreshed items.");
      }
      if(action==="equip")equipInventoryItem(db,reg,account,{roleId,slotId,itemId});
    }
    bumpDraftRevision(db,id);
    const result=personalInventory(db,account);
    if(style?.worn)db.prepare("UPDATE home_visitors SET appearance=? WHERE character_id=?").run(JSON.stringify(result.appearance),id);
    return result;
  });
}

import {houseDispensers} from "./bar-access.js";
import type {ContentRegistry} from "./content.js";
import {restaurantMenu} from "./menu.js";
import {totalCuts,unreservedMains} from "./protein-stock.js";
import {ApiError,type Database} from "./types.js";
import {visitMenu} from "./visit-menu.js";

// A fresh copy of the posted menu, independent of any party's frozen
// choices. Picking one up must never create a visit or reserve a portion.
export function staffMenu(db:Database,registry:ContentRegistry,house:string,character:string){
  const now=Date.now();
  const shift=db.prepare(`SELECT s.id FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
    WHERE p.character_id=? AND p.kind='employee' AND p.role_id='server' AND p.left_at IS NULL
    AND s.restaurant_id=? AND s.state='open' AND s.opened_at<=? AND s.closes_at>?`).get(character,house,now,now);
  if(!shift)throw new ApiError(403,"Clock in as a server here to read the guest menu.");
  const shiftId=String(shift.id);
  const dispensers=houseDispensers(db,registry,house);
  const board=restaurantMenu(db,house,!!dispensers?.gunCapacity,dispensers);
  const menu=visitMenu(db,house,registry,board);
  const stock=unreservedMains(db,shiftId,totalCuts(db,house),board);
  const soldOut=menu.filter(item=>item.course==="main" && !stock.get(item.slot)).map(item=>item.id);
  return {shiftId,menu,soldOut};
}

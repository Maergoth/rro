import type {Database} from "./types.js";
import {assortment} from "./menu-board.js";

type ActiveMenu=Parameters<typeof assortment>[0];
const rates={includedRecipes:6,extraRecipeCents:1500,includedDressings:4,dressingUpkeepCents:500};

// One standing cost for the board. A dressing is part of the assortment
// only while at least one of the listed dishes actually offers it.
export function menuRates(menu:ActiveMenu){
  const {recipes,dressings}=assortment(menu);
  const menuUpkeepCents=Math.max(0,recipes-rates.includedRecipes)*rates.extraRecipeCents
    +Math.max(0,dressings-rates.includedDressings)*rates.dressingUpkeepCents;
  return {...rates,menuUpkeepCents};
}

// Reuse the restaurant's ownership intervals. Freeze the rate in cents
// so the last save before midnight never reprices earlier days. The menu
// write and the rate change run inside the same restaurant transaction.
export function recordMenuUpkeep(db:Database,id:string,menu:ActiveMenu,at=Date.now()){
  const rate=menuRates(menu).menuUpkeepCents;
  const previous=db.prepare(`SELECT sku,acquired_at FROM house_assets
    WHERE source='menu' AND unit=? AND released_at IS NULL`).get(id);
  if(Number(previous?.sku??0)===rate)return;
  if(previous){
    // Multiple edits at a single instant have zero billable duration.
    if(previous.acquired_at===at)
      db.prepare("DELETE FROM house_assets WHERE source='menu' AND unit=? AND released_at IS NULL").run(id);
    else db.prepare("UPDATE house_assets SET released_at=? WHERE source='menu' AND unit=? AND released_at IS NULL").run(at,id);
  }
  if(rate)db.prepare(`INSERT INTO house_assets(restaurant_id,source,unit,sku,acquired_at)
    SELECT id,'menu',id,?,? FROM restaurants WHERE id=? AND is_npc=0 AND status='active'`)
    .run(String(rate),at,id);
}

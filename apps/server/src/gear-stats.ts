import type { ContentRegistry } from "./content.js";
import {characterHardship} from "./hardship.js";
import type { Database, EditionEffect, EditionWorkTag, RoleEquipmentDefinition } from "./types.js";

import {toolWork} from "./gear-catalog.js";
export {gearStats} from "./gear-catalog.js";

type Boost = { id: number; itemId: string; quantity: number };

// A copy can appear in several saved outfits. Only the duty actually worn
// contributes, and stale or incompatible rows never enable an effect.
function wornGear(db:Database,reg:ContentRegistry,character:string,duty?:string,disabled=characterHardship(db,character).gearDisabled){
  const outfits=new Map<string,Map<string,RoleEquipmentDefinition>>();
  if(disabled)return outfits;
  const equipped=db.prepare(`SELECT l.role_id role,l.slot_id slot,l.item_id id
    FROM character_role_loadouts l JOIN character_inventory i
      ON i.character_id=l.character_id AND i.item_id=l.item_id AND i.quantity>0
    WHERE l.character_id=? AND (? IS NULL OR l.role_id=?)`).all(character,duty??null,duty??null);
  for(const row of equipped){
    const role=String(row.role),slot=String(row.slot);
    const item=reg.roleEquipmentById.get(String(row.id));
    if(!item || item.restaurantOnly || item.kind!=="equipment" || !item.allowedRoleIds.includes(role) ||
      !item.equipSlots.includes(slot) || !reg.content.roleEquipment.roleSlots[role]?.includes(slot))continue;
    if(!outfits.has(role))outfits.set(role,new Map());
    outfits.get(role)!.set(item.id,item);
  }
  return outfits;
}

// A loan completes the worn set even if this worker is covering another
// station. Its base stats still only apply to the matching job's tasks.
export function currentLoans(db:Database,character:string,shift?:string){
  return db.prepare(`SELECT h.id,h.item_id,p.role_id FROM shift_presences p
    JOIN house_stock h ON h.shift_id=p.service_shift_id AND h.borrower=p.character_id
    JOIN service_shifts s ON s.id=h.shift_id AND s.restaurant_id=h.restaurant_id
    WHERE p.character_id=? AND p.kind='employee' AND p.left_at IS NULL
      AND s.state IN ('crew-call','open','closing') AND (? IS NULL OR h.shift_id=?)`)
    .all(character,shift??null,shift??null);
}

export function wornEditions(db:Database,reg:ContentRegistry,character:string,duty?:string,shift?:string){
  const worn=wornGear(db,reg,character,duty);
  for(const row of currentLoans(db,character,shift)){
    const item=reg.roleEquipmentById.get(String(row.item_id)),role=String(row.role_id);
    if(!item?.restaurantOnly || !item.edition || (duty && role!==duty))continue;
    if(!worn.has(role))worn.set(role,new Map());
    worn.get(role)!.set(item.id,item);
  }
  return worn;
}

// Generate character-specific previews without mutating shared content.
export function editionPreview(db:Database,reg:ContentRegistry,character:string){
  const worn=wornEditions(db,reg,character);
  return (item:RoleEquipmentDefinition):RoleEquipmentDefinition=>{
    const edition=item.edition;
    if(!edition)return item;
    const equippedByRole:Record<string,number>={},activeByRole:Record<string,boolean>={},
      specialtyActiveByRole:Record<string,boolean>={};
    for(const role of item.allowedRoleIds){
      const count=edition.members.filter(member=>worn.get(role)?.has(member.id)).length;
      equippedByRole[role]=count;
      activeByRole[role]=count>=edition.required;
      specialtyActiveByRole[role]=count>=edition.required;
    }
    return {...item,edition:{...edition,equippedByRole,activeByRole,specialtyActiveByRole}};
  };
}

type WorkStep = {
  activityId:string;
  context?:Record<string,unknown>;
  first:boolean; final:boolean; controlled:boolean; success:boolean; guest:boolean;
  rush:boolean; late:number; pressure:number; timing:number;
};

// Tags describe the actual activity. A plate can travel through the kitchen,
// pass, dining room and dish pit. A worker covering any of them qualifies.
const tagged:Record<EditionWorkTag,string>={
  dishwashing:`dishwasher-soil-treatment dishwasher-rack-geometry dishwasher-cycle-cadence dishwasher-specialty-ware`,
  plating:`cook-plating-assembly chef-plate-inspection chef-pickup-orchestration`,
  cooking:`cook-mise-plan cook-knife-prep cook-batch-scaling cook-heat-control cook-doneness-read chef-refire-recovery`,
  orders:`server-contextual-greeting server-beverage-discovery server-seat-order server-menu-interview server-allergy-confirmation server-dessert-check-read`,
  payments:`manager-comp-void-control server-split-payment server-checkout-handoff`,
  seating:`host-busser-arrival-dialogue host-busser-reservation-graph host-busser-escort-handoff host-busser-seating-graph host-busser-table-combine manager-seating-throttle`,
  team:`manager-lineup-deployment manager-operations-board manager-seating-throttle
    manager-labor-breaks manager-incident-command manager-coaching-intervention manager-close-control
    chef-ticket-rail chef-call-acknowledgment chef-pickup-orchestration chef-kitchen-coaching
    cook-pickup-sync cook-station-handoff server-course-conductor host-busser-escort-handoff bartender-pickup`,
  money:`manager-comp-void-control manager-close-control
    server-split-payment server-checkout-handoff chef-yield-order-guide`,
  drinks:`server-contextual-greeting server-beverage-discovery server-pour-setup
    bartender-pour bartender-mix bartender-garnish bartender-blend bartender-ice bartender-pickup bartender-service`,
  cleaning:`dishwasher-intake-triage dishwasher-scrape-waste dishwasher-soil-treatment dishwasher-rack-geometry
    dishwasher-cycle-cadence dishwasher-clean-inspection dishwasher-pit-priority dishwasher-clean-distribution
    dishwasher-specialty-ware dishwasher-breakage-containment dishwasher-pit-close
    host-busser-prebus-circuit host-busser-reset-sequence host-busser-spill-containment
    host-busser-restroom-entry-standard host-busser-closing-room cook-clean-as-you-go manager-sanitation-walk bartender-clean bartender-glassware`,
  plates:`cook-plating-assembly chef-plate-inspection chef-pickup-orchestration
    server-tray-route server-delivery-seat-match host-busser-prebus-circuit host-busser-stack-balance
    host-busser-reset-sequence dishwasher-intake-triage dishwasher-soil-treatment dishwasher-rack-geometry
    dishwasher-cycle-cadence dishwasher-clean-inspection dishwasher-clean-distribution dishwasher-specialty-ware`,
  kitchen:`cook-product-rotation cook-mise-plan cook-knife-prep cook-batch-scaling cook-station-setup
    cook-heat-control cook-doneness-read cook-allergy-lane cook-pickup-sync cook-plating-assembly
    cook-clean-as-you-go cook-equipment-anomaly cook-station-handoff
    chef-line-check chef-ticket-rail chef-call-acknowledgment chef-pickup-orchestration chef-plate-inspection
    chef-taste-calibration chef-refire-recovery chef-availability-control chef-haccp-decision
    chef-yield-order-guide chef-waste-review chef-kitchen-coaching
    dishwasher-intake-triage dishwasher-scrape-waste dishwasher-soil-treatment dishwasher-rack-geometry
    dishwasher-machine-setup dishwasher-cycle-cadence dishwasher-clean-inspection dishwasher-pit-priority
    dishwasher-clean-distribution dishwasher-specialty-ware dishwasher-preventative-maintenance dishwasher-pit-close`,
  heat:`cook-heat-control cook-doneness-read chef-refire-recovery`,
  guests:`server-party-pre-read server-contextual-greeting server-menu-interview server-seat-order
    server-allergy-confirmation server-delivery-seat-match server-two-bite-check server-attention-circuit
    server-recovery-conversation server-dessert-check-read server-split-payment server-checkout-handoff
    host-busser-arrival-dialogue host-busser-seating-graph host-busser-escort-handoff
    manager-guest-recovery`,
  tables:`host-busser-reservation-graph host-busser-seating-graph host-busser-escort-handoff
    host-busser-table-combine host-busser-prebus-circuit host-busser-stack-balance
    host-busser-reset-sequence host-busser-closing-room manager-seating-throttle`,
};
const tagsByTask=new Map<string,Set<EditionWorkTag>>();
for(const tag of Object.keys(tagged) as EditionWorkTag[]){
  for(const activity of tagged[tag].split(/\s+/)){
    if(!tagsByTask.has(activity))tagsByTask.set(activity,new Set());
    tagsByTask.get(activity)!.add(tag);
  }
}
export function workTags(activityId:string,context?:Record<string,unknown>){
  if(typeof context?.surface==="string"){
    const tags:EditionWorkTag[]=["cleaning"];
    if(/^(table|chairs):/.test(context.surface))tags.push("tables");
    if(["prep","pass","grill","sink"].includes(context.surface))tags.push("kitchen");
    return tags;
  }
  const tags=new Set(tagsByTask.get(activityId));
  if(context?.drinkOnly){tags.delete("plates");tags.add("drinks");}
  return [...tags];
}

export function editionBonus(db:Database,reg:ContentRegistry,character:string,duty:string,_taskRole:string,step:WorkStep,shift?:string){
  const pieces=wornEditions(db,reg,character,duty,shift).get(duty);
  if(!pieces)return 0;
  const losses={late:Math.max(0,step.late),miss:Math.max(0,-step.timing)};
  const tags=workTags(step.activityId,step.context);
  const apply=({trigger,amount}:EditionEffect,scope:EditionEffect)=>{
    if(trigger in tagged)return tags.includes(trigger as EditionWorkTag)?amount:0;
    if(!tags.includes(scope.trigger as EditionWorkTag))return 0;
    if(trigger==="late" || trigger==="miss"){
      const recovery=Math.min(losses[trigger],amount);
      losses[trigger]-=recovery;
      return recovery;
    }
    return step.rush?amount:0;
  };
  const applied=new Set<string>();
  let total=0;
  for(const item of pieces.values()){
    const edition=item.edition;
    if(!edition)continue;
    const key=edition.setId??item.id;
    if(applied.has(key) || edition.members.filter(m=>pieces.has(m.id)).length<edition.required)continue;
    applied.add(key);
    total+=apply(edition.generalEffect,edition.roleEffect);
    total+=apply(edition.roleEffect,edition.roleEffect);
  }
  return Math.min(8,total);
}

// Peek first. A rejected or rolled-back action must not spend a queued use.
export function gearForAction(db: Database, registry: ContentRegistry, character: string, role: string, shift?: string, duty=role,
  activityId?:string,context?:Record<string,unknown>) {
  const {gearDisabled}=characterHardship(db,character);
  const worn=wornGear(db,registry,character,duty,gearDisabled).get(duty);
  const items=Array.from(worn?.keys()??[],itemId=>({itemId}));
  const queued = gearDisabled?undefined:db.prepare("SELECT id, item_id AS itemId, quantity FROM queued_gear WHERE character_id=? AND role_id=? ORDER BY id LIMIT 1")
    .get(character, role) as Boost | undefined;
  const boost=queued && !registry.roleEquipmentById.get(queued.itemId)?.restaurantOnly ? queued : undefined;
  if (boost) items.push(boost);
  const unit=shift ? currentLoans(db,character,shift)[0] : undefined;
  const tool=unit && registry.roleEquipmentById.get(String(unit.item_id));
  const applies=tool?.restaurantOnly && (activityId?
    toolWork[tool.artId]?.slice(1).some(key=>key===activityId || workTags(activityId,context).includes(key as EditionWorkTag)):
    tool.allowedRoleIds.includes(role));
  if(applies)items.push({itemId:tool.id});
  const stats: Record<string, number> = {};
  for (const { itemId } of items) {
    const item=registry.roleEquipmentById.get(itemId);
    const gains = item?.roleStats[role] ?? (item?.restaurantOnly?item.roleStats[item.allowedRoleIds[0]!]:item?.roleStats[duty]) ?? {};
    for (const [id, value] of Object.entries(gains)) stats[id] = (stats[id] ?? 0) + value;
  }
  return { stats, boost, consume:applies && tool.kind==="consumable"?unit?.id:null };
}

export function spendBoost(db: Database, boost: Boost): void {
  if (boost.quantity === 1) db.prepare("DELETE FROM queued_gear WHERE id=?").run(boost.id);
  else db.prepare("UPDATE queued_gear SET quantity=quantity-1 WHERE id=?").run(boost.id);
}

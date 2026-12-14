import type { ContentRegistry } from "./content.js";
import type { Database, EditionEffect, EditionWorkTag, RoleDefinition, RoleEquipmentDefinition, RoleEquipmentTier } from "./types.js";

const bonus: Record<RoleEquipmentTier, number> = { basic: 8, professional: 10, specialist: 13, premium: 16 };

// Work gear uses the same five stats as the character sheet.
const statByItem: Record<string, string> = {
  "economy-nonslip-shoes": "dexterity",
  "compression-service-shoes": "stamina",
  "magnetic-pocket-flashlight": "dexterity",
  "manager-service-clipboard": "intellect",
  "manager-radio-headset": "luck",
  "manager-floor-plan-folio": "intellect",
  "manager-recovery-cards": "charisma",
  "manager-morale-candy-tin": "charisma",
  "manager-incident-seal-kit": "luck",
  "owner-leather-ledger": "intellect",
  "owner-operations-tablet": "intellect",
  "owner-lease-calculator": "intellect",
  "owner-tasting-notebook": "intellect",
  "owner-networking-cards": "charisma",
  "owner-market-scout-pass": "intellect",
  "server-click-pen": "intellect",
  "server-waterproof-order-pad": "intellect",
  "server-waiters-corkscrew": "luck",
  "server-cork-tray": "dexterity",
  "server-palate-mints": "charisma",
  "server-stain-rescue-pen": "luck",
  "dish-high-pressure-nozzle": "dexterity",
  "dish-silicone-rack-hook": "dexterity",
  "dish-digital-test-reader": "dexterity",
  "dish-steam-gauntlets": "stamina",
  "dish-enzymatic-detergent": "stamina",
  "dish-deliming-pouch": "dexterity",
  "chef-forged-knife": "luck",
  "chef-folding-thermometer": "intellect",
  "chef-plating-tweezers": "luck",
  "chef-tasting-spoon-wallet": "intellect",
  "chef-diamond-sharpening-strip": "luck",
  "chef-palate-rinse": "intellect",
  "cook-fish-turner": "dexterity",
  "cook-bottle-holster": "intellect",
  "cook-chainmail-cut-glove": "dexterity",
  "cook-pan-seasoning-wipe": "intellect",
  "cook-burn-gel-sachet": "stamina",
  "host-reservation-book": "intellect",
  "host-seating-tablet": "intellect",
  "host-brass-crumb-scraper": "intellect",
  "host-bus-tub-harness": "stamina",
  "host-sanitizer-caddy-refill": "intellect",
  "host-guest-activity-pack": "charisma",
};

// Shared tool art identifies the same implement on ordinary and set pieces.
// The same rule supplies the short closet label and actual eligibility.
const toolWork:Record<string,[string,...string[]]>={
  "magnetic-pocket-flashlight":["Inspections & repairs","dishwasher-preventative-maintenance","dishwasher-clean-inspection","manager-sanitation-walk","cook-equipment-anomaly"],
  "manager-service-clipboard":["Crew coordination","team"],
  "manager-radio-headset":["Crew coordination","team"],
  "manager-floor-plan-folio":["Seating","seating"],
  "manager-recovery-cards":["Guest recovery","manager-guest-recovery","server-recovery-conversation"],
  "manager-incident-seal-kit":["Incident response","manager-incident-command","dishwasher-breakage-containment","host-busser-spill-containment"],
  "owner-leather-ledger":["Accounts & payments","money"],
  "owner-operations-tablet":["Crew coordination","team"],
  "owner-lease-calculator":["Accounts & payments","money"],
  "owner-networking-cards":["Guest conversations","guests"],
  "owner-market-scout-pass":["Cost planning","chef-yield-order-guide","chef-waste-review","manager-close-control"],
  "server-waterproof-order-pad":["Taking orders","orders"],
  "server-waiters-corkscrew":["Drink service","drinks"],
  "server-cork-tray":["Carrying orders","server-tray-route","server-delivery-seat-match"],
  "server-stain-rescue-pen":["Spills","host-busser-spill-containment","dishwasher-breakage-containment"],
  "dish-high-pressure-nozzle":["Washing dishes","dishwashing"],
  "dish-silicone-rack-hook":["Dish racks","dishwasher-rack-geometry","dishwasher-clean-distribution","dishwasher-cycle-cadence"],
  "dish-digital-test-reader":["Dish machine","dishwasher-machine-setup","dishwasher-cycle-cadence","dishwasher-preventative-maintenance","dishwasher-rack-geometry"],
  "dish-steam-gauntlets":["Washing dishes","dishwashing"],
  "dish-enzymatic-detergent":["Washing dishes","dishwashing"],
  "dish-deliming-pouch":["Dish machine care","dishwasher-preventative-maintenance","dishwasher-machine-setup"],
  "chef-forged-knife":["Slicing","cook-knife-prep"],
  "chef-folding-thermometer":["Cooking temperatures","heat"],
  "chef-plating-tweezers":["Plating","plating"],
  "chef-tasting-spoon-wallet":["Tasting & inspection","chef-taste-calibration","chef-line-check","chef-plate-inspection"],
  "chef-diamond-sharpening-strip":["Slicing","cook-knife-prep"],
  "chef-palate-rinse":["Tasting & inspection","chef-taste-calibration","chef-line-check","chef-plate-inspection"],
  "cook-fish-turner":["Grilling","heat"],
  "cook-bottle-holster":["Plating","plating"],
  "cook-chainmail-cut-glove":["Slicing","cook-knife-prep"],
  "cook-pan-seasoning-wipe":["Grilling","heat"],
  "cook-burn-gel-sachet":["Grilling","heat"],
  "host-reservation-book":["Seating","seating"],
  "host-seating-tablet":["Seating","seating"],
  "host-brass-crumb-scraper":["Clearing tables","host-busser-prebus-circuit","host-busser-reset-sequence"],
  "host-bus-tub-harness":["Clearing tables","host-busser-prebus-circuit","host-busser-reset-sequence","host-busser-stack-balance"],
  "host-sanitizer-caddy-refill":["Cleaning","cleaning"],
  "host-guest-activity-pack":["Greeting guests","server-contextual-greeting","host-busser-arrival-dialogue"],
};

export function gearStats(item: RoleEquipmentDefinition, roles: ReadonlyMap<string, RoleDefinition>): RoleEquipmentDefinition["roleStats"] {
  if(item.restaurantOnly && toolWork[item.artId])item.taskLabel=toolWork[item.artId]![0];
  if (item.edition) return item.roleStats;
  return Object.fromEntries(item.allowedRoleIds.map(roleId => {
    const weights = roles.get(roleId)!.attributeWeights;
    // A flashlight helps a dishwasher with repairs and the floor crew with checks.
    const stat = (item.id==="magnetic-pocket-flashlight" && roleId!=="dishwasher" ? "intellect" : statByItem[item.id])
      ?? Object.entries(weights).filter(([, weight]) => weight > 0).sort((a, b) => b[1] - a[1])[0]?.[0];
    if (!stat) throw new Error(`${item.id} has no weighted stat for ${roleId}.`);
    return [roleId, { [stat]: bonus[item.qualityTier] }];
  }));
}

type Boost = { id: number; itemId: string; quantity: number };

// A copy can appear in several saved outfits. Only the duty actually worn
// contributes, and stale or incompatible rows never enable an effect.
function wornGear(db:Database,reg:ContentRegistry,character:string,duty?:string){
  const equipped=db.prepare(`SELECT l.role_id role,l.slot_id slot,l.item_id id
    FROM character_role_loadouts l JOIN character_inventory i
      ON i.character_id=l.character_id AND i.item_id=l.item_id AND i.quantity>0
    WHERE l.character_id=? AND (? IS NULL OR l.role_id=?)`).all(character,duty??null,duty??null);
  const outfits=new Map<string,Map<string,RoleEquipmentDefinition>>();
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
    cook-pickup-sync cook-station-handoff server-course-conductor host-busser-escort-handoff`,
  money:`manager-comp-void-control manager-close-control
    server-split-payment server-checkout-handoff chef-yield-order-guide`,
  drinks:`server-contextual-greeting server-beverage-discovery server-pour-setup`,
  cleaning:`dishwasher-intake-triage dishwasher-scrape-waste dishwasher-soil-treatment dishwasher-rack-geometry
    dishwasher-cycle-cadence dishwasher-clean-inspection dishwasher-pit-priority dishwasher-clean-distribution
    dishwasher-specialty-ware dishwasher-breakage-containment dishwasher-pit-close
    host-busser-prebus-circuit host-busser-reset-sequence host-busser-spill-containment
    host-busser-restroom-entry-standard host-busser-closing-room cook-clean-as-you-go manager-sanitation-walk`,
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
  const worn=wornGear(db,registry,character,duty).get(duty);
  const items=Array.from(worn?.keys()??[],itemId=>({itemId}));
  const queued = db.prepare("SELECT id, item_id AS itemId, quantity FROM queued_gear WHERE character_id=? AND role_id=? ORDER BY id LIMIT 1")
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

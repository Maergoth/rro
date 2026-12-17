import type {ContentRegistry} from "./content.js";
import type {Database, EditionTrigger, EditionEffect, RoleEquipmentDefinition, RoleEquipmentSlotDefinition} from "./types.js";

// Reuse existing house purchases, art and monthly upkeep for the shared timer.
export const EGG_TIMER_ID="cook-four-channel-timer";
// Original personal notebook and pen IDs, indexed by their enduring set.
const retired:Record<string,[string,string]>={
  "rush-hour":["manager-rush-board","manager-rush-hour-pen"],
  "carbon-copy":["owner-carbon-ledger","owner-carbon-copy-pen"],
  "the-regular":["server-the-regular-book","server-signed-pen"],
  "high-tide":["dish-tide-hook","dishwasher-high-tide-pen"],
  "tasting-flight":["chef-sampler-roll","chef-tasting-flight-pen"],
  "on-the-line":["cook-spring-turner","cook-on-the-line-pen"],
  "gilt-welcome":["host-gilt-book","host-busser-gilt-welcome-pen"],
};

// Ownership follows the inventory ID. The house tool is never personal loot.
const restaurantTools = new Set([
  "nightcap-tool",
  ...Object.keys(retired).map(set=>set+"-tool"),
  "magnetic-pocket-flashlight", "manager-service-clipboard", "manager-radio-headset",
  "manager-floor-plan-folio", "manager-recovery-cards", "manager-incident-seal-kit",
  "owner-leather-ledger", "owner-operations-tablet", "owner-lease-calculator",
  "owner-networking-cards", "owner-market-scout-pass", "server-waterproof-order-pad",
  "server-waiters-corkscrew", "server-cork-tray", "server-stain-rescue-pen",
  "dish-high-pressure-nozzle", "dish-silicone-rack-hook", "dish-digital-test-reader",
  "dish-steam-gauntlets", "dish-enzymatic-detergent", "dish-deliming-pouch",
  "chef-forged-knife", "chef-folding-thermometer", "chef-plating-tweezers",
  "chef-tasting-spoon-wallet", "chef-diamond-sharpening-strip", "chef-palate-rinse",
  "cook-fish-turner", EGG_TIMER_ID, "cook-bottle-holster",
  "cook-chainmail-cut-glove", "cook-pan-seasoning-wipe", "cook-burn-gel-sachet",
  "host-reservation-book", "host-seating-tablet", "host-brass-crumb-scraper",
  "host-bus-tub-harness", "host-sanitizer-caddy-refill", "host-guest-activity-pack",
]);

export function isRestaurantTool(itemId: string): boolean {
  return restaurantTools.has(itemId);
}

export function personalRoleSlots(roleSlots: Record<string,string[]>, items: RoleEquipmentDefinition[]) {
  const slots = new Set(items.filter(item => !item.restaurantOnly).flatMap(item => item.equipSlots));
  return Object.fromEntries(Object.entries(roleSlots).map(([role, ids]) => [role, ids.filter(id => slots.has(id))]));
}

// Run before installing the ownership triggers. Preserve acquisition dates and
// the original purchase receipts. A retired pen becomes a personal emblem,
// never a transferable claim against a restaurant's stock.
export function migrateEditionIds(db:Database,reg:ContentRegistry,today:number) {
  if(!db.prepare("INSERT OR IGNORE INTO application_meta VALUES('house_sets_v1','1')").run().changes)return;
  for(const [set,oldIds] of Object.entries(retired)){
    const pieces=reg.content.roleEquipment.items.filter(item=>item.edition?.setId===set);
    for(const [index,oldId] of oldIds.entries()){
      const item=pieces.find(i=>i.edition!.slotLabel===(index?"Emblem":"Shirt"));
      if(!item)continue;
      const id=item.id;
      const copies=db.prepare(`SELECT old.character_id worker,old.quantity+COALESCE(current.quantity,0)-999 excess
        FROM character_inventory old LEFT JOIN character_inventory current
          ON current.character_id=old.character_id AND current.item_id=?
        WHERE old.item_id=? AND excess>0`).all(id,oldId);
      db.prepare(`INSERT INTO character_inventory
        SELECT character_id,?,quantity,acquired_at,updated_at FROM character_inventory WHERE item_id=?
        ON CONFLICT(character_id,item_id) DO UPDATE SET quantity=MIN(999,quantity+excluded.quantity),
          acquired_at=MIN(acquired_at,excluded.acquired_at),updated_at=MAX(updated_at,excluded.updated_at)`).run(id,oldId);
      db.prepare("UPDATE personal_ownership SET item_id=? WHERE source='gear' AND item_id=?").run(id,oldId);
      for(const row of copies){
        db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?")
          .run(Number(row.excess)*item.priceCents,row.worker!);
        db.prepare("INSERT INTO personal_ownership VALUES(?,'gear',?,?,?,NULL)")
          .run(row.worker!,id,Date.now(),-Number(row.excess));
      }
      const slots=JSON.stringify(Object.fromEntries(item.allowedRoleIds.map((role,i)=>[role,item.equipSlots[i]])));
      // Keep any existing occupant in a contested slot. Deleting only the
      // retired inventory row clears any unswappable loadout via its FK.
      db.prepare(`UPDATE OR IGNORE character_role_loadouts SET item_id=?,slot_id=json_extract(?, '$.'||role_id)
        WHERE item_id=?`).run(id,slots,oldId);
      db.prepare("DELETE FROM character_inventory WHERE item_id=?").run(oldId);
      db.prepare(`UPDATE shift_loot SET item_id=?,price_cents=MIN(price_cents,?)
        WHERE state='open' AND item_id=?`).run(id,item.priceCents,oldId);
      db.prepare(`UPDATE world_shop_days SET item_id=?,price_cents=MIN(price_cents,?)
        WHERE day>=? AND item_id=?`).run(id,item.priceCents,today,oldId);
    }
  }
}

// Pre-closet saves keep ownership and receipts. Detach work tools and unwear
// limited editions that now use a different slot, without disturbing other gear.
export function migratePersonalGear(db: Database, registry: ContentRegistry): void {
  const toolIds = JSON.stringify([...restaurantTools]);
  db.prepare("DELETE FROM queued_gear WHERE item_id IN (SELECT value FROM json_each(?))").run(toolIds);
  db.prepare("DELETE FROM character_role_loadouts WHERE item_id IN (SELECT value FROM json_each(?))").run(toolIds);
  const editions = registry.content.roleEquipment.items.filter(item => item.lootOnly);
  const slots = Object.fromEntries(editions.map(item => [item.id, item.equipSlots]));
  db.prepare(`DELETE FROM character_role_loadouts AS worn
    WHERE EXISTS (SELECT 1 FROM json_each(?) AS reward
      WHERE reward.key=worn.item_id AND worn.slot_id NOT IN (SELECT value FROM json_each(reward.value)))`).run(JSON.stringify(slots));
}

// Reuse saved slot IDs. Ordinary notebooks and server pens keep their place.
// The house loan uses house_stock independently of these personal slots.
const slotNames = ["Shirt","Pen","Shoes","Emblem"];
const placements:Record<string,string[]> = {
  "manager":["manager-reference","manager-operations","manager-attire","manager-kit"],
  "owner":["owner-portfolio","owner-tech","owner-attire","owner-accessory"],
  "server":["server-carry","server-order","server-attire","server-utility"],
  "bartender":["bar-uniform","bar-book","bar-attire","bar-utility"],
  "dishwasher":["dish-utility","dish-wash","dish-protective","dish-chemistry"],
  "chef":["chef-reference","chef-blade","chef-attire","chef-precision"],
  "cook":["cook-utility","cook-station","cook-attire","cook-precision"],
  "host-busser":["host-utility","host-desk","host-attire","host-reset"],
};
const slotLabels = new Map(Object.values(placements).flatMap(ids=>ids.map((slot,i)=>[slot,slotNames[i]!] as const)));
export function personalSlot(slot:RoleEquipmentSlotDefinition){
  const label=slotLabels.get(slot.id);
  if(!label)return slot;
  const name=["server-order","bar-book"].includes(slot.id)?"Pen or notes":label==="Shirt" && !["server-carry","bar-uniform"].includes(slot.id)?"Shirt or notes":label;
  return {...slot,label:name,description:"Personal "+name.toLowerCase()+" slot for this duty."};
}

// These are points on the current task step. The three conditional effects
// only apply to the actions named by the companion bonus.
const actions:Record<Exclude<EditionTrigger,"rush"|"miss"|"late">,string>={
  team:"staffing, ticket calls and handoffs",
  money:"checks, closing and stock orders",
  drinks:"drink orders, pours and refills",
  cleaning:"cleaning and clearing dishes",
  plates:"plating, serving and clearing",
  kitchen:"cooking, expo and dish duty",
  heat:"grilling and refiring food",
  guests:"greeting and serving guests",
  tables:"seating, clearing and resetting tables",
  dishwashing:"washing and racking dishes",
  plating:"plating and checking dishes",
  cooking:"prepping and cooking food",
  orders:"greeting guests and taking orders",
  payments:"splitting and settling checks",
  seating:"seating and escorting guests",
};
function effectText(effect:EditionEffect){
  const {trigger,amount}=effect;
  if(trigger==="rush")return `+${amount} more on those steps during a rush`;
  if(trigger==="late")return `Up to ${amount} fewer points lost for being late on those steps`;
  if(trigger==="miss")return `Up to ${amount} fewer points lost for mistakes on those steps`;
  return `+${amount} points per step for ${actions[trigger]}`;
}

export type ShiftReward = {
  id:string; artId:string; roleId:string; slotId:string;
  name:string; description:string; rarity:"purple"|"orange";
  stat:string; priceCents:number; restaurantOnly?:boolean;
  setId?:string; setName?:string; special?:EditionTrigger; specialty?:EditionTrigger;
};

const families:Record<string,string>={
  "owner-tasting-notebook":"Shirt",
  "compression-service-shoes":"Shoes",
  "economy-nonslip-shoes":"Shoes",
  "manager-morale-candy-tin":"Emblem",
};
const setOrder=["Shirt","Shoes","Emblem","House tool"];
const pieceLabel=(piece:ShiftReward)=>piece.restaurantOnly?"House tool":families[piece.artId]!;

export function compileWorkItems(stock: RoleEquipmentDefinition[], rewards: ShiftReward[]) {
  const catalog=new Map<string,RoleEquipmentDefinition>();
  for (const item of stock) {
    const shared=item.id===EGG_TIMER_ID ? {
      name:"Egg timer", description:"Built into select grills and ovens. Set it at the appliance.",
      equipSlots:[], modifiers:{}, requiredRoleLevel:1,
    }:{};
    catalog.set(item.id,{...item,...shared,artId:item.id,lootOnly:false,restaurantOnly:isRestaurantTool(item.id),rarity:item.qualityTier==="basic"?"green":"blue"});
  }
  for (const reward of rewards) {
    const {id,artId,name,description,priceCents,rarity,stat,roleId,slotId}=reward;
    const source=catalog.get(artId);
    const slotLabel=pieceLabel(reward),position=slotNames.indexOf(slotLabel);
    const house=reward.restaurantOnly===true;
    if (!source || source.edition || source.restaurantOnly!==house || !slotLabel || !placements[roleId] ||
        isRestaurantTool(id)!==house || (house ? (rarity!=="purple" || id!==reward.setId+"-tool" ||
          source.kind!=="equipment" || !source.allowedRoleIds.includes(roleId) || !source.equipSlots.includes(slotId))
          : placements[roleId]![position]!==slotId))
      throw new Error(`${id} must reference the correct equipment family, owner, role and slot.`);
    if (!id || catalog.has(id) || !name || !description || !stat || !["purple","orange"].includes(rarity) ||
        !Number.isSafeInteger(priceCents) || priceCents<=0)
      throw new Error(`Invalid shift reward ${id}.`);
    const purple=rarity==="purple";
    const pieces=purple?rewards.filter(r=>r.setId===reward.setId)
      .sort((a,b)=>setOrder.indexOf(pieceLabel(a))-setOrder.indexOf(pieceLabel(b))):[reward];
    const rules=pieces.filter(r=>r.special || r.specialty || r.setName);
    const rule=rules[0];
    if (!rule?.special || !rule.specialty || !(Object.hasOwn(actions,rule.special) || ["rush","late","miss"].includes(rule.special)) || !Object.hasOwn(actions,rule.specialty)
      || rules.length!==1 || (purple && (!reward.setId || !rule.setName || pieces.length!==4 ||
        pieces.some((p,i)=>pieceLabel(p)!==setOrder[i] || p.roleId!==roleId || p.rarity!=="purple")))
      || (!purple && (reward.setId || reward.setName)))
      throw new Error(`Invalid edition rules for ${id}.`);
    const allowedRoleIds=house?[roleId]:[roleId,...Object.keys(placements).filter(role=>role!==roleId)];
    const generalEffect={trigger:rule.special,amount:purple?3:4};
    const roleEffect={trigger:rule.specialty,amount:purple?2:3};
    const [first,second]=Object.hasOwn(actions,rule.special)?[generalEffect,roleEffect]:[roleEffect,generalEffect];
    const edition={
      roleId,slotLabel,setId:reward.setId??null,setName:rule.setName??null,required:purple?2 as const:1 as const,
      members:pieces.map(piece=>({id:piece.id,name:piece.name,slotLabel:pieceLabel(piece)})),
      special:effectText(first),specialty:effectText(second),generalEffect,roleEffect,
    };
    // Only the fallback icon comes from the base family. Every edition has
    // its own model, stats and source of purchase. Emblems are durable.
    const {useEffects, ...base}=source;
    const category=house?"tool":slotLabel==="Shoes"?"footwear":slotLabel.toLowerCase();
    catalog.set(id,{
      ...base,id,artId,name,description,priceCents,rarity,lootOnly:!house,restaurantOnly:house,requiredRoleLevel:1,edition,
      preferredRoleIds:[roleId],
      kind:"equipment",durability:source.durability??90,stackLimit:1,modifiers:{},category,
      qualityTier:purple?"specialist":"premium",allowedRoleIds,equipSlots:house?[slotId]:allowedRoleIds.map(role=>placements[role]![position]!),
      roleStats:Object.fromEntries(allowedRoleIds.map(role=>[role,{[stat]:purple?22.5:30}])),
      tags:[house?"house-tool":"shift-reward",roleId,category],
    });
  }
  return [...catalog.values()];
}

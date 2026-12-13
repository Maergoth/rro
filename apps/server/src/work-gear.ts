import type {ContentRegistry} from "./content.js";
import type {Database, EditionTrigger, RoleEquipmentDefinition, RoleEquipmentSlotDefinition} from "./types.js";

// Reuse existing house purchases, art and monthly upkeep for the shared timer.
export const EGG_TIMER_ID="cook-four-channel-timer";
// Ownership follows the inventory ID, even when editions share a model or a name changes.
const restaurantTools = new Set([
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

// Reuse each duty's four saved slot IDs. The original notebook, pen and shoe
// editions keep their exact locations when an old save is upgraded.
const slotNames = ["Notebook","Pen","Shoes","Keepsake"];
const placements:Record<string,string[]> = {
  "manager":["manager-reference","manager-operations","manager-attire","manager-kit"],
  "owner":["owner-portfolio","owner-tech","owner-attire","owner-accessory"],
  "server":["server-carry","server-order","server-attire","server-utility"],
  "dishwasher":["dish-utility","dish-wash","dish-protective","dish-chemistry"],
  "chef":["chef-reference","chef-blade","chef-attire","chef-precision"],
  "cook":["cook-utility","cook-station","cook-attire","cook-precision"],
  "host-busser":["host-utility","host-desk","host-attire","host-reset"],
};
const slotLabels = new Map(Object.values(placements).flatMap(ids=>ids.map((slot,i)=>[slot,slotNames[i]!] as const)));
export function personalSlot(slot:RoleEquipmentSlotDefinition){
  const label=slotLabels.get(slot.id);
  if(!label)return slot;
  return {...slot,label:slot.id==="server-order"?"Pen or notes":label,
    description:"Personal "+label.toLowerCase()+" slot for this duty."};
}

const effectText:Record<EditionTrigger,(n:number)=>string>={
  first:n=>"+"+n+" quality on opening steps",
  final:n=>"+"+n+" quality on finishing steps",
  opening:n=>"+"+n+" quality on controlled opening steps",
  success:n=>"+"+n+" quality on successful minigames",
  guest:n=>"+"+n+" quality on table orders",
  house:n=>"+"+n+" quality on non-table tasks",
  team:n=>"+"+n+" quality on team coordination",
  money:n=>"+"+n+" quality on budgets and payments",
  drinks:n=>"+"+n+" quality on drink orders and pours",
  cleaning:n=>"+"+n+" quality on cleaning tasks",
  plates:n=>"+"+n+" quality while handling plates",
  kitchen:n=>"+"+n+" quality on kitchen work",
  heat:n=>"+"+n+" quality on hot food and timing",
  guests:n=>"+"+n+" quality on guest interactions",
  tables:n=>"+"+n+" quality on seating and table resets",
  rush:n=>"+"+n+" quality on dinner rush tickets",
  late:n=>"Recover up to "+n+" quality lost to late work",
  miss:n=>"Recover up to "+n+" quality from a miss",
};

export type ShiftReward = {
  id:string; artId:string; roleId:string; slotId:string;
  name:string; description:string; rarity:"purple"|"orange";
  stat:string; priceCents:number;
  setId?:string; setName?:string; special?:EditionTrigger; specialty?:EditionTrigger;
};

const models:Record<string,string>={
  "owner-tasting-notebook":"Notebook",
  "server-click-pen":"Pen",
  "compression-service-shoes":"Shoes",
  "economy-nonslip-shoes":"Shoes",
  "manager-morale-candy-tin":"Keepsake",
};

export function compileWorkItems(stock: RoleEquipmentDefinition[], rewards: ShiftReward[]) {
  const catalog=new Map<string,RoleEquipmentDefinition>();
  for (const item of stock) {
    const shared=item.id===EGG_TIMER_ID ? {
      name:"Egg timer", description:"One reusable kitchen alarm shared by the entire restaurant.",
      equipSlots:[], modifiers:{}, requiredRoleLevel:1,
    }:{};
    catalog.set(item.id,{...item,...shared,artId:item.id,lootOnly:false,restaurantOnly:isRestaurantTool(item.id),rarity:item.qualityTier==="basic"?"green":"blue"});
  }
  for (const reward of rewards) {
    const {id,artId,name,description,priceCents,rarity,stat,roleId,slotId}=reward;
    const source=catalog.get(artId);
    const slotLabel=models[artId],position=slotNames.indexOf(slotLabel!);
    if (!source || source.lootOnly || source.restaurantOnly || !slotLabel || !placements[roleId] ||
        placements[roleId]![position]!==slotId || isRestaurantTool(id))
      throw new Error(`${id} must reference personal equipment for the specified role and slot.`);
    if (!id || catalog.has(id) || !name || !description || !stat || !["purple","orange"].includes(rarity) ||
        !Number.isSafeInteger(priceCents) || priceCents<=0)
      throw new Error(`Invalid shift reward ${id}.`);
    const purple=rarity==="purple";
    const pieces=purple?rewards.filter(r=>r.setId===reward.setId):[reward];
    const rules=pieces.filter(r=>r.special || r.specialty || r.setName);
    const rule=rules[0];
    if (!rule?.special || !rule.specialty || !Object.hasOwn(effectText,rule.special) || !Object.hasOwn(effectText,rule.specialty)
      || rules.length!==1 || (purple && (!reward.setId || !rule.setName || pieces.length!==4 ||
        new Set(pieces.map(p=>p.slotId)).size!==4 || pieces.some(p=>p.roleId!==roleId || p.rarity!=="purple")))
      || (!purple && (reward.setId || reward.setName)))
      throw new Error(`Invalid edition rules for ${id}.`);
    const allowedRoleIds=[roleId,...Object.keys(placements).filter(role=>role!==roleId)];
    const generalEffect={trigger:rule.special,amount:purple?3:4};
    const roleEffect={trigger:rule.specialty,amount:purple?2:3};
    const edition={
      roleId,slotLabel,setId:reward.setId??null,setName:rule.setName??null,required:purple?2 as const:1 as const,
      members:pieces.map(piece=>({id:piece.id,name:piece.name,slotLabel:models[piece.artId]!})),
      special:effectText[generalEffect.trigger](generalEffect.amount),
      specialty:effectText[roleEffect.trigger](roleEffect.amount),generalEffect,roleEffect,
    };
    // An edition uses the same model and icon, never the source item's
    // consumable behavior or task modifiers. A keepsake is a durable tin.
    const {useEffects, ...base}=source;
    catalog.set(id,{
      ...base,id,artId,name,description,priceCents,rarity,lootOnly:true,requiredRoleLevel:1,edition,
      kind:"equipment",durability:source.durability??90,stackLimit:1,modifiers:{},category:slotLabel==="Shoes"?"footwear":slotLabel.toLowerCase(),
      qualityTier:purple?"specialist":"premium",allowedRoleIds,equipSlots:allowedRoleIds.map(role=>placements[role]![position]!),
      roleStats:Object.fromEntries(allowedRoleIds.map(role=>[role,{[stat]:purple?22:30}])),
      tags:["shift-reward",roleId,slotLabel.toLowerCase()],
    });
  }
  return [...catalog.values()];
}

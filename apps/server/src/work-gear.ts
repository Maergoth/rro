import type {ContentRegistry} from "./content.js";
import type {Database, RoleEquipmentDefinition} from "./types.js";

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
  const slots = Object.fromEntries(editions.map(item => [item.id, item.equipSlots[0]]));
  db.prepare(`DELETE FROM character_role_loadouts AS worn
    WHERE EXISTS (SELECT 1 FROM json_each(?) AS reward
                  WHERE reward.key=worn.item_id AND reward.value<>worn.slot_id)`).run(JSON.stringify(slots));
}

// Inventory IDs describe ownership. Art IDs identify a compatible icon and
// wearable mesh. A limited edition can use the same rig as the shop model.
export type ShiftReward = {
  id: string;
  artId: string;
  roleId: string;
  slotId: string;
  name: string;
  description: string;
  rarity: "purple" | "orange";
  stat: string;
  priceCents: number;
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
    if (!source || source.lootOnly || source.restaurantOnly || source.kind!=="equipment" ||
        !source.allowedRoleIds.includes(roleId) || !source.equipSlots.includes(slotId) || isRestaurantTool(id))
      throw new Error(`${id} must reference personal equipment for the specified role and slot.`);
    if (!id || catalog.has(id) || !name || !description || !stat || !["purple","orange"].includes(rarity) ||
        !Number.isSafeInteger(priceCents) || priceCents<=0)
      throw new Error(`Invalid shift reward ${id}.`);
    catalog.set(id,{
      ...source, id, artId, name, description, priceCents, rarity, lootOnly:true, requiredRoleLevel:1,
      qualityTier:rarity==="orange"?"premium":"specialist",
      allowedRoleIds:[roleId],equipSlots:[slotId],
      roleStats:{[roleId]:{[stat]:rarity==="orange"?30:22}},
      tags:[...source.tags,"shift-reward"],
    });
  }
  return [...catalog.values()];
}

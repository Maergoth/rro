import type { ContentRegistry } from "./content.js";
import type { Database, RoleDefinition, RoleEquipmentDefinition, RoleEquipmentTier } from "./types.js";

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
  "cook-four-channel-timer": "luck",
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

export function gearStats(item: RoleEquipmentDefinition, roles: ReadonlyMap<string, RoleDefinition>): RoleEquipmentDefinition["roleStats"] {
  if (item.lootOnly) return item.roleStats;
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

// Peek first. A rejected or rolled-back action must not spend a queued use.
export function gearForAction(db: Database, registry: ContentRegistry, character: string, role: string, shift?: string) {
  const worn = db.prepare("SELECT item_id AS itemId FROM character_role_loadouts WHERE character_id=? AND role_id=?")
    .all(character, role) as Array<{ itemId: string }>;
  const items=worn.filter(row=>!registry.roleEquipmentById.get(row.itemId)?.restaurantOnly);
  const queued = db.prepare("SELECT id, item_id AS itemId, quantity FROM queued_gear WHERE character_id=? AND role_id=? ORDER BY id LIMIT 1")
    .get(character, role) as Boost | undefined;
  const boost=queued && !registry.roleEquipmentById.get(queued.itemId)?.restaurantOnly ? queued : undefined;
  if (boost) items.push(boost);
  const unit=shift ? db.prepare("SELECT id,item_id FROM house_stock WHERE shift_id=? AND borrower=?")
    .get(shift,character) : undefined;
  const tool=unit && registry.roleEquipmentById.get(String(unit.item_id));
  if(tool?.restaurantOnly && tool.allowedRoleIds.includes(role))items.push({itemId:tool.id});
  const stats: Record<string, number> = {};
  for (const { itemId } of items) {
    const gains = registry.roleEquipmentById.get(itemId)?.roleStats[role] ?? {};
    for (const [id, value] of Object.entries(gains)) stats[id] = (stats[id] ?? 0) + value;
  }
  return { stats, boost, consume:tool?.kind==="consumable" && tool.allowedRoleIds.includes(role)?unit?.id:null };
}

export function spendBoost(db: Database, boost: Boost): void {
  if (boost.quantity === 1) db.prepare("DELETE FROM queued_gear WHERE id=?").run(boost.id);
  else db.prepare("UPDATE queued_gear SET quantity=quantity-1 WHERE id=?").run(boost.id);
}

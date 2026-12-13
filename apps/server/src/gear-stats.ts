import type { ContentRegistry } from "./content.js";
import type { Database, RoleDefinition, RoleEquipmentDefinition, RoleEquipmentTier } from "./types.js";

const bonus: Record<RoleEquipmentTier, number> = { basic: 8, professional: 10, specialist: 13, premium: 16 };

// Choose the first relevant stat a duty actually scores. Shared items can have
// different benefits on different duties, without adding extra character stats.
const priorities: Record<string, string[]> = {
  "economy-nonslip-shoes": ["coordination", "stamina", "composure"],
  "compression-service-shoes": ["stamina", "composure"],
  "magnetic-pocket-flashlight": ["mechanical", "organization", "memory"],
  "manager-service-clipboard": ["organization"],
  "manager-radio-headset": ["composure"],
  "manager-floor-plan-folio": ["organization"],
  "manager-recovery-cards": ["empathy"],
  "manager-morale-candy-tin": ["empathy"],
  "manager-incident-seal-kit": ["composure"],
  "owner-leather-ledger": ["memory"],
  "owner-operations-tablet": ["organization"],
  "owner-lease-calculator": ["organization"],
  "owner-tasting-notebook": ["memory"],
  "owner-networking-cards": ["empathy"],
  "owner-market-scout-pass": ["organization"],
  "server-click-pen": ["memory"],
  "server-waterproof-order-pad": ["memory"],
  "server-waiters-corkscrew": ["composure"],
  "server-cork-tray": ["coordination"],
  "server-palate-mints": ["empathy"],
  "server-stain-rescue-pen": ["composure"],
  "dish-high-pressure-nozzle": ["mechanical"],
  "dish-silicone-rack-hook": ["coordination"],
  "dish-digital-test-reader": ["mechanical"],
  "dish-steam-gauntlets": ["stamina"],
  "dish-enzymatic-detergent": ["stamina"],
  "dish-deliming-pouch": ["mechanical"],
  "chef-forged-knife": ["composure"],
  "chef-folding-thermometer": ["memory"],
  "chef-plating-tweezers": ["composure"],
  "chef-tasting-spoon-wallet": ["palate"],
  "chef-diamond-sharpening-strip": ["composure"],
  "chef-palate-rinse": ["palate"],
  "cook-fish-turner": ["coordination"],
  "cook-four-channel-timer": ["composure"],
  "cook-bottle-holster": ["organization"],
  "cook-chainmail-cut-glove": ["coordination"],
  "cook-pan-seasoning-wipe": ["palate"],
  "cook-burn-gel-sachet": ["stamina"],
  "host-reservation-book": ["memory"],
  "host-seating-tablet": ["organization"],
  "host-brass-crumb-scraper": ["organization"],
  "host-bus-tub-harness": ["stamina"],
  "host-sanitizer-caddy-refill": ["organization"],
  "host-guest-activity-pack": ["empathy"],
};

export function gearStats(item: RoleEquipmentDefinition, roles: ReadonlyMap<string, RoleDefinition>): RoleEquipmentDefinition["roleStats"] {
  if (item.lootOnly) return item.roleStats;
  return Object.fromEntries(item.allowedRoleIds.map(roleId => {
    const weights = roles.get(roleId)!.attributeWeights;
    const stat = priorities[item.id]?.find(id => (weights[id] ?? 0) > 0)
      ?? Object.entries(weights).filter(([, weight]) => weight > 0).sort((a, b) => b[1] - a[1])[0]?.[0];
    if (!stat) throw new Error(`${item.id} has no weighted stat for ${roleId}.`);
    return [roleId, { [stat]: bonus[item.qualityTier] }];
  }));
}

type Boost = { id: number; itemId: string; quantity: number };

// Peek first. A rejected or rolled-back action must not spend a queued use.
export function gearForAction(db: Database, registry: ContentRegistry, character: string, role: string) {
  const items = db.prepare("SELECT item_id AS itemId FROM character_role_loadouts WHERE character_id=? AND role_id=?")
    .all(character, role) as Array<{ itemId: string }>;
  const boost = db.prepare("SELECT id, item_id AS itemId, quantity FROM queued_gear WHERE character_id=? AND role_id=? ORDER BY id LIMIT 1")
    .get(character, role) as Boost | undefined;
  if (boost) items.push(boost);
  const stats: Record<string, number> = {};
  for (const { itemId } of items) {
    const gains = registry.roleEquipmentById.get(itemId)?.roleStats[role] ?? {};
    for (const [id, value] of Object.entries(gains)) stats[id] = (stats[id] ?? 0) + value;
  }
  return { stats, boost };
}

export function spendBoost(db: Database, boost: Boost): void {
  if (boost.quantity === 1) db.prepare("DELETE FROM queued_gear WHERE id=?").run(boost.id);
  else db.prepare("UPDATE queued_gear SET quantity=quantity-1 WHERE id=?").run(boost.id);
}

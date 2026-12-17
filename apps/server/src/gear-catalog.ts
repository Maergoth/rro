import type {RoleDefinition, RoleEquipmentDefinition, RoleEquipmentTier} from "./types.js";

// 2.5 rating units per tenth of an attribute, from +0.3 through +0.6.
const bonus: Record<RoleEquipmentTier, number> = { basic: 7.5, professional: 10, specialist: 12.5, premium: 15 };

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
export const toolWork:Record<string,[string,...string[]]>={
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
  "server-waterproof-order-pad":["Taking orders","orders","bartender-service"],
  "server-waiters-corkscrew":["Drink service","drinks"],
  "server-cork-tray":["Carrying orders","server-tray-route","server-delivery-seat-match","bartender-pickup"],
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

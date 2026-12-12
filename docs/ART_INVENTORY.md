# Art inventory and binding map

Use the [production list](../planning/SPRITE_LIST.md) to find each furniture or inventory image and the [art specification](SPRITE_SPEC.md) to place it. This companion maps the visual references outside that list. Counts describe **definitions and states**. For delivered files and test evidence, see the [README](../README.md). Proposed art keys below are design references only. Keep them out of save data.

Source filenames refer to the [core pack](../packages/game-data/core/), [server](../apps/server/src/) or [Godot scripts](../apps/client-godot/scripts/). The [manifest](../packages/game-data/manifest.json) selects packs. Section numbers refer to the [game design document](GAME_DESIGN_DOCUMENT.md).

## 1. Counting rules and current bindings

- `furniture.json` has 16 definitions, `furniture-production.json` adds 210 and [seasonal furniture](../packages/game-data/seasonal/summer-street-fair/furniture.json) adds 3. The 229 objects comprise 40 Dining, 39 Service, 50 Kitchen, 39 Utility, 27 Decor, 20 Storage and 14 Office.
- The target is 229 overhead images, 1,832 isometric views (229 objects × two styles × four directions) and 45 upright inventory icons, or 2,106 images. Attachments, construction and UI are tracked separately.
- For each asset ID, resolve `artwork/isometric/<assetId>/<rotation>.png` or `artwork/isometric/<assetId>/alt-<rotation>.png`. Use 0, 90, 180 or 270 for the rotation. Both designs share a footprint and gameplay definition.
- `restaurant_floor.gd::texture_for` resolves the asset ID then the furniture ID under `res://assets/objects/generated/`. `inventory_panel.gd::make_icon` normalizes periods and slashes in `iconId` to hyphens in `res://assets/items/`. Empty slots use initials. Isometric pictures require a projection-aware renderer.
- The ten original SVGs in [assets](../apps/client-godot/assets/) include eight furniture fallbacks `objects/{dish-machine,host-stand,plant,prep-table,range,service-station,table-four,table-two}.svg`, a spill `objects/spill.svg` and the brand mark `ui/rro-mark.svg`. `draw_incident` uses circles.

## 2. Construction and rooms

`construction.json`, `layout-service.ts`, `builder_palette.gd` and `restaurant_floor.gd` define the placement rules. The starting 24 × 16 grid stores 0.5 m cells. Preserve persisted grid units independently of artistic scale. The overhead renderer uses colored cells and lines. These 18 asset IDs exist in data.

| Finish | ID | Art key | Charge | Visual cue |
|---|---|---|---|---|
| Sealed Concrete | `sealed-concrete` | `floor-sealed-concrete` | $12 / cell | sealed aggregate |
| Quarry Tile | `quarry-tile` | `floor-quarry-tile` | $22 / cell | warm grout |
| White Hex Tile | `white-hex` | `floor-white-hex` | $31 / cell | small hexagons |
| Slate Tile | `slate-tile` | `floor-slate-tile` | $42 / cell | dark stone |
| Oak Plank | `oak-plank` | `floor-oak-plank` | $48 / cell | honey grain |
| Walnut Plank | `walnut-plank` | `floor-walnut-plank` | $66 / cell | dark planks |
| Terrazzo | `terrazzo` | `floor-terrazzo` | $72 / cell | scattered chips |
| Patterned Cement Tile | `pattern-cement` | `floor-pattern-cement` | $56 / cell | repeat motif |
| Commercial Vinyl | `commercial-vinyl` | `floor-commercial-vinyl` | $18 / cell | thin seams |
| Kitchen Rubber Flooring | `rubber-kitchen` | `floor-rubber-kitchen` | $36 / cell | raised dots |
| Entry Mat System | `entry-mat` | `floor-entry-mat` | $29 / cell | ribbed insert |
| Outdoor Paver | `outdoor-paver` | `floor-outdoor-paver` | $35 / cell | outdoor joints |
| Painted Plaster | `painted-plaster` | `wall-painted-plaster` | $35 / edge | plaster cap |
| Subway Tile | `subway-tile` | `wall-subway-tile` | $65 / edge | staggered grout |
| Exposed Brick | `exposed-brick` | `wall-exposed-brick` | $82 / edge | brick courses |
| Oak Panel | `oak-panel` | `wall-oak-panel` | $115 / edge | panel rails |
| Glass Partition | `glass-partition` | `wall-glass-partition` | $145 / edge | glazing frame |
| Stainless Kitchen Wall | `stainless-kitchen` | `wall-stainless-kitchen` | $125 / edge | brushed steel |

`upsertWall` accepts five opening values on `north`, `east`, `south`, `west`. Check 6 × 5 × 4 = 120 material, opening and edge combinations before collapsing shared edges. The builder exposes six solid walls, a service door and an arch. The server seeds an ordinary door too.

| Opening | Rule |
|---|---|
| `solid` | Continuous wall. Block passage. |
| `door` | Regular entrance and walkable threshold. |
| `service-door` | Back-of-house panel with a distinct walkable opening. |
| `window` | Glazing in a wall. Block passage. |
| `arch` | Free passage with visible posts. |

The [construction manifest](../planning/construction-manifest.json) maps 152 files in `artwork/construction/`. Resolve `floors/<assetId>.png` for 12 diamonds, `wall-<style ID>-<opening>/<rotation>.png` for 120 edge views, and `utility-<utility ID>/<rotation>.png` for 20 utility views. Place each 128 × 64 floor by the center (64, 32). Read `anchorPx` for upright pieces.

**Utilities.** `power`, `gas`, `water`, `drain`, `ventilation`. Use five distinguishable symbols with labels. Keep utility availability separate from the decorative finish.

**Rooms.** Seed tags are `dining`, `kitchen` and `storage`. Expansion adds `unassigned`. Room labels are open-ended. §9.1 calls for kitchen stations, pass and service, dirty/clean dish sides, host and waiting area, dining sections, storage and walk-in, bathrooms, office, entrances/exits, accessible paths and sanitation zones. Combine floors, signs and fixtures. The catalog has no dedicated bathroom fixtures.

**Overlays.** Preserve `operational`, `worn` and `broken` indicators over each collection. A taped Essential counter can be fully repaired. Share artwork for selection, placement, drag and rotation. Render invalid footprints, edge snaps, affordability, repair, resale, expansion and pending confirmation separately.

## 3. Avatar and equipment attachments

`appearance.json` supplies `classic`, `apron`, `chef-coat`, `manager-jacket`, `utility`. Five silhouettes and six paired palettes give 30 preset combinations before free color selection. `main.gd::show_character` exposes two color pickers and an outfit selector. The preview, live avatar and guest party markers currently use procedural shapes.

| Palette | Primary | Secondary |
|---|---|---|
| `house-green` | `#2f684f` | `#d6a84b` |
| `oxblood` | `#6f2838` | `#e5c6a5` |
| `navy` | `#243d5c` | `#d9d5c9` |
| `charcoal` | `#303638` | `#d98b4b` |
| `cream` | `#e7ddc5` | `#4d5a4e` |
| `plum` | `#5e345f` | `#d2a24c` |

The [character manifest](../planning/character-manifest.json) maps four body and hair variants (`person` 0–3) across the five silhouettes. Each of the 20 bases has six precolored uniforms with views `0`, `90`, `180`, `270` and `front`. These 600 images live at `artwork/characters/<outfit>-<person>/<palette>-<view>.png`. Use `front` for a portrait, never as a fifth floor direction. These are still poses. The current color pickers permit additional colors beyond the six renders.

For future free tinting, keep primary fabric and secondary trim masks off skin, hair, footwear and tools. Align the midpoint between feet across facings. Preserve the chosen silhouette on role changes. Review rest, walking, turning, reaching, carrying, putting away and sitting. These are proposed pose checks. No face or hair catalog exists in the pack.

`roles.json` supplies seven role identities. `role-equipment.json` binds 28 slots, four per role. Guests have a separate visit context.

| Role | Identity | Branch IDs | Slot IDs |
|---|---|---|---|
| `manager` | ◆ `#6fb0a1` | `flow`, `people`, `compliance` | `manager-operations`, `manager-reference`, `manager-attire`, `manager-kit` |
| `owner` | ◇ `#e3ad38` | `hospitality`, `capital`, `expansion` | `owner-portfolio`, `owner-tech`, `owner-attire`, `owner-accessory` |
| `server` | ● `#d94c38` | `timing`, `sales`, `recovery` | `server-order`, `server-carry`, `server-attire`, `server-utility` |
| `dishwasher` | ▦ `#69a7c2` | `flow`, `chemistry`, `reliability` | `dish-wash`, `dish-chemistry`, `dish-protective`, `dish-utility` |
| `chef` | ▲ `#f0d59a` | `cuisine`, `expo`, `leadership` | `chef-blade`, `chef-precision`, `chef-attire`, `chef-reference` |
| `cook` | ◒ `#ef7d4d` | `stations`, `mise`, `tempo` | `cook-station`, `cook-precision`, `cook-attire`, `cook-utility` |
| `host-busser` | ◆ `#a5b66f` | `door`, `room`, `support` | `host-desk`, `host-reset`, `host-attire`, `host-utility` |

### All 31 equippable objects and 14 consumables

Use [I001–045](../planning/SPRITE_LIST.md) for inventory icon paths. For world gear, find `gear` on the matching person and outfit, then select the exact item ID and view. The 20 bases × 31 objects × 5 views produce 3,100 lookups. Of those, 484 explicitly return `occluded: true` and need no draw. The remaining 2,616 visible lookups reuse 734 PNGs in `artwork/characters/gear/`. Uniform color leaves the body silhouette unchanged, so no palette multiplier applies to the gear files.

Subtract each layer’s `anchorPx` from the same projected origin before drawing. A fully hidden layer is valid. Never substitute a mirrored view or an inventory icon. The table gives each [authored mount](../tools/art/character.mjs) in local model coordinates. A dash means there is no equippable overlay. The final column describes a possible later interaction pose or single-use cue.

| Ref | Item ID | Type | Valid slots | Mount | Future interaction |
|---|---|---|---|---|---|
| I001 | `economy-nonslip-shoes` | equipment | `manager-attire`, `owner-attire`, `server-attire`, `dish-protective`, `chef-attire`, `cook-attire`, `host-attire` | Feet | Feet |
| I002 | `compression-service-shoes` | equipment | `manager-attire`, `owner-attire`, `server-attire`, `dish-protective`, `chef-attire`, `cook-attire`, `host-attire` | Feet | Feet |
| I003 | `magnetic-pocket-flashlight` | equipment | `manager-kit`, `owner-accessory`, `server-utility`, `dish-utility`, `chef-reference`, `cook-utility`, `host-utility` | Chest +X | Pocket clip, hand during inspection |
| I004 | `manager-service-clipboard` | equipment | `manager-operations` | Hand −X | Forearm and hand |
| I005 | `manager-radio-headset` | equipment | `manager-operations` | Ear +X | Ear and headband |
| I006 | `manager-floor-plan-folio` | equipment | `manager-reference` | Hand +X | Under arm, opens at desk |
| I007 | `manager-recovery-cards` | equipment | `manager-reference` | Hand +X | Hand during recovery |
| I008 | `manager-morale-candy-tin` | consumable | — | — | Open tin |
| I009 | `manager-incident-seal-kit` | consumable | — | — | Seal on report |
| I010 | `owner-leather-ledger` | equipment | `owner-portfolio` | Hand −X | Hand or desktop |
| I011 | `owner-operations-tablet` | equipment | `owner-tech` | Hand +X | Two hands |
| I012 | `owner-lease-calculator` | equipment | `owner-accessory` | Chest +X | Hand or desk |
| I013 | `owner-tasting-notebook` | equipment | `owner-portfolio` | Hand −X | Notebook in hand |
| I014 | `owner-networking-cards` | consumable | — | — | Card hand-off |
| I015 | `owner-market-scout-pass` | consumable | — | — | Pass held briefly |
| I016 | `server-click-pen` | equipment | `server-order` | Chest −X | Hand or pocket |
| I017 | `server-waterproof-order-pad` | equipment | `server-order` | Hand −X | Off hand |
| I018 | `server-waiters-corkscrew` | equipment | `server-carry` | Hand +X | Hand at tableside |
| I019 | `server-cork-tray` | equipment | `server-carry` | Hand +X | Level carry at palm |
| I020 | `server-palate-mints` | consumable | — | — | Open mint tin |
| I021 | `server-stain-rescue-pen` | consumable | — | — | Spot-treatment prop |
| I022 | `dish-high-pressure-nozzle` | equipment | `dish-wash` | Hand −X | Hand at wash station |
| I023 | `dish-silicone-rack-hook` | equipment | `dish-wash` | Hand −X | Hand retrieving rack |
| I024 | `dish-digital-test-reader` | equipment | `dish-chemistry` | Chest −X | Hand during test |
| I025 | `dish-steam-gauntlets` | equipment | `dish-protective` | Both arms | Both hands and forearms |
| I026 | `dish-enzymatic-detergent` | consumable | — | — | Dose at machine |
| I027 | `dish-deliming-pouch` | consumable | — | — | Pouch at machine |
| I028 | `chef-forged-knife` | equipment | `chef-blade` | Hand −X, closed roll | Hand at prep station |
| I029 | `chef-folding-thermometer` | equipment | `chef-precision` | Hand +X | Hand during check |
| I030 | `chef-plating-tweezers` | equipment | `chef-precision` | Hand +X | Hand at plating |
| I031 | `chef-tasting-spoon-wallet` | equipment | `chef-reference` | Chest center | Waist pouch |
| I032 | `chef-diamond-sharpening-strip` | consumable | — | — | Station care prop |
| I033 | `chef-palate-rinse` | consumable | — | — | Rinse cup |
| I034 | `cook-fish-turner` | equipment | `cook-station` | Hand −X | Hand at station |
| I035 | `cook-four-channel-timer` | equipment | `cook-precision` | Chest −X | Clipped timer |
| I036 | `cook-bottle-holster` | equipment | `cook-utility` | Belt | Belt with bottles |
| I037 | `cook-chainmail-cut-glove` | equipment | `cook-attire` | Hand +X | One gloved hand |
| I038 | `cook-pan-seasoning-wipe` | consumable | — | — | Wipe at station |
| I039 | `cook-burn-gel-sachet` | consumable | — | — | Sachet on use |
| I040 | `host-reservation-book` | equipment | `host-desk` | Hand −X | Host desk or forearm |
| I041 | `host-seating-tablet` | equipment | `host-desk` | Hand −X | Hand-held tablet |
| I042 | `host-brass-crumb-scraper` | equipment | `host-reset` | Hand +X | Hand at table |
| I043 | `host-bus-tub-harness` | equipment | `host-reset` | Shoulders / torso | Shoulder straps and tub |
| I044 | `host-sanitizer-caddy-refill` | consumable | — | — | Refill at caddy |
| I045 | `host-guest-activity-pack` | consumable | — | — | Guest hand-off pack |

The two footwear choices compete for one slot within each role. Gauntlets compete with shoes in `dish-protective`, and the glove competes with shoes in `cook-attire`. A tray and order pad may coexist, but draw only what the pose can carry. Clear held props on interruption, swap, unequip, disconnect and consumption. `inventory-service.ts` remains authoritative for ownership and slots.

## 4. World, styles and season

`world.json` supplies coordinates and flags to `world_globe.gd`. The live globe uses geometric land, ocean, latitude lines and markers with idle, hover and selection states. `main.gd` builds region lists. §§4 and 20 call for visible logistics, supply vehicles, sanitation infrastructure, concepts and temporary markets. Use movable transparent markers.

| Country ID | Country | Region ID | Region | Licenses | Seed houses |
|---|---|---|---|---|---|
| `us` | United States | `us-mid-atlantic` | Mid-Atlantic | 12 | 4 |
| `us` | United States | `us-pacific-northwest` | Pacific Northwest | 8 | 2 |
| `us` | United States | `us-gulf-coast` | Gulf Coast | 9 | 2 |
| `ca` | Canada | `ca-great-lakes` | Great Lakes | 8 | 2 |
| `ca` | Canada | `ca-british-columbia` | British Columbia | 7 | 1 |
| `mx` | Mexico | `mx-central` | Central Highlands | 9 | 2 |
| `mx` | Mexico | `mx-yucatan` | Yucatán Coast | 7 | 1 |
| `gb` | United Kingdom | `gb-london` | Greater London | 11 | 2 |
| `gb` | United Kingdom | `gb-northwest` | North West | 8 | 1 |
| `fr` | France | `fr-idf` | Île-de-France | 10 | 2 |
| `fr` | France | `fr-provence` | Provence | 8 | 1 |
| `jp` | Japan | `jp-kanto` | Kantō | 10 | 2 |
| `jp` | Japan | `jp-kansai` | Kansai | 8 | 1 |

### All 23 seed restaurants

Six countries and 13 regions hold 115 licenses at launch. The seed fills 20%. Share five proposed exterior markers `map-{heritage,modern,diner,natural,industrial}`. Keep names, capacity and concept labels dynamic.

| Region | House ID | Name | Concept | Style |
|---|---|---|---|---|
| `us-mid-atlantic` | `rr-bellwether` | The Bellwether | Neighborhood Bistro | Heritage |
| `us-mid-atlantic` | `rr-common-table` | Common Table | Modern American | Modern |
| `us-mid-atlantic` | `rr-night-owl` | Night Owl Noodles | Late-Night Noodles | Diner |
| `us-mid-atlantic` | `rr-harbor-light` | Harbor Light Grill | Coastal Grill | Natural |
| `us-pacific-northwest` | `rr-evergreen` | Evergreen Cafe | Seasonal Cafe | Natural |
| `us-pacific-northwest` | `rr-cascade` | Cascade Supper Club | Supper Club | Heritage |
| `us-gulf-coast` | `rr-cypress` | Cypress & Salt | Gulf Kitchen | Heritage |
| `us-gulf-coast` | `rr-pelican` | The Copper Pelican | Seafood House | Diner |
| `ca-great-lakes` | `rr-junction` | Junction House | Gastropub | Industrial |
| `ca-great-lakes` | `rr-sugar-maple` | Sugar Maple | Brunch Room | Natural |
| `ca-british-columbia` | `rr-tidepine` | Tide & Pine | Pacific Kitchen | Natural |
| `mx-central` | `rr-comal` | Casa Comal | Regional Cocina | Heritage |
| `mx-central` | `rr-luciernaga` | Luciérnaga | Night Market | Diner |
| `mx-yucatan` | `rr-ceiba` | La Ceiba | Coastal Cocina | Natural |
| `gb-london` | `rr-larder` | The Green Larder | Modern British | Heritage |
| `gb-london` | `rr-platform` | Platform Nine | All-Day Dining | Industrial |
| `gb-northwest` | `rr-loom` | The Loom Room | Neighborhood Dining | Industrial |
| `fr-idf` | `rr-petit-service` | Petit Service | Contemporary Bistro | Modern |
| `fr-idf` | `rr-quatre` | Quatre Saisons | Market Dining | Heritage |
| `fr-provence` | `rr-soleil` | Maison Soleil | Provençal Kitchen | Natural |
| `jp-kanto` | `rr-yoru` | Yoru Shokudō | Late-Night Shokudō | Diner |
| `jp-kanto` | `rr-sora` | Sora Counter | Seasonal Counter | Modern |
| `jp-kansai` | `rr-noren` | Noren Alley | Small Plates | Heritage |

`concepts-styles.json` provides six founding choices `Neighborhood Bistro`, `All-Day Cafe`, `Modern Diner`, `Seasonal Kitchen`, `Noodle House`, `Coastal Grill`. Neighborhood Bistro and Coastal Grill overlap the seed list, giving 27 distinct concepts. Founding styles are `Heritage`, `Modern`, `Diner`, `Natural`, `Industrial`. Contemporary occurs in furniture too. `world-rules.json` adds 12 first and 12 last name parts for NPC businesses.

**Regional signals.** Proposed `resource-<id>` markers for `produce`, `seafood`, `labor`, `fuel` and `sanitation` can depict produce crates, seafood trays, rosters, fuel and municipal cleaning. Pair them with `map-supply-vehicle` and `map-sanitation-infrastructure` for §§10–12. Use labels and shapes for job openings, demand, prices, regulations, active incidents, inspections, storms and shortages.

**Season.** The [event pack](../packages/game-data/seasonal/summer-street-fair/events.json) includes `street-fair-week`, accent `#e3ad38`, tags `summer`, `market`, `outdoor`. Show F227–229 as patio two-top, drinks cart and canopy. Resolve dates and modifiers from the server. §16 allows extra cosmetics, recipes, ingredients, guest archetypes, objectives, incidents, licenses and rewards. The pack creates no IDs for those.

## 5. Service, food and incidents

`live-service.ts::PARTY_CHAIN` has 12 linked activities. The order is arrival dialogue, greeting, beverage discovery, menu interview, seat order, heat control, plate inspection, delivery by seat, two-bite check, dessert/check read, split payment and reset. Current party states include `waiting`, `ordering`, `dining` and `departed`. A rivalry request can set `custom-request` as a phase.

Guest occasions are quick meal, business dinner, birthday, date night and regular visit. Traits are patient, menu-curious, time-sensitive, quiet and high-touch. Represent party size, table, patience, satisfaction and service status independently of the character. Use visible interaction cues alongside dialogue.

The following are proposed reusable art keys for §§8–12 and 20. No recipe, supplier lot, ingredient, vehicle, container or per-dish asset registry is present. Do not infer a dish count from restaurant names.

| Proposed key or family | Visual states and gameplay meaning |
|---|---|
| `course-drinks` | Ordered, poured, delivered, refill. |
| `course-appetizers` | Early course on pass, served, cleared. |
| `course-mains` | Prep, heat, rest, finish, ready, delivered, refire. |
| `course-dessert` | Available, ordered, plated, cleared. |
| `course-after-meal` | Final service, check requested, payment, departure, review. |
| `service-ticket` | Entered, held/fired, station work, pass ready, table complete, run, accepted/refire/recovery. Keep modifiers and allergy flags visible. |
| `service-container` | Ingredient vs prepared item, received, sealed/open, use-by, temperature, quarantine or recall. Distinguish FEFO and FIFO sorting. |
| `service-dirty-dishes` | Soil, scrape, soak, separate breakage. |
| `service-rack` | Intake, sorted, loaded, wash, drying, inspection. |
| `service-clean-dishes` | Inspected, returned to station, table reset. |
| `service-work-pin` | Available, claimed, handed off, late, done. Communicate action range and readiness separately. |
| `incident-spill` | Live incident type spill. Show location, hazard, containment and recovery without hiding objects. |

§12 also names contamination, temperature, damage, chemical setup, handwashing, tool separation, sanitation grades, waste, pests, inspector load, water events, allergies, fire, harassment, accessibility and injury. These are scenario concepts. Use a shared severity indicator plus explicit text, avoiding reliance on red alone. Only a spill currently has its own positioned incident creation path.

## 6. UI, work and progression

`main.gd` owns login, region selection, home, work search, region restaurants, shift, guest panel, shift summary, restaurant management, founding, inventory, character and skills. `task_panel.gd` owns the work queue and actions. `builder_palette.gd` owns floor, wall and furniture catalogs. `inventory_panel.gd` owns the role shop and loadout. Keep labels and prices in UI controls. §§20–21 call for dark teal surfaces, tomato actions, mustard emphasis, warm paper, legible type, accessible focus cues, non-color feedback and reduced motion.

`rivalry.ts` defines five guest requests `special-request`, `allergy-declaration`, `split-check`, `impatient-pace`, `tasting-menu`. The five dimensions are `timing-window`, `precision`, `memory-order`, `coordination-handoff`, `interruptions`. The three intensities are `light`, `focused`, `expert`. Give the target, cost, counterplay and result their own readable state.

### Activity map

`activities.json` defines 89 activities. Their 267 phases share 12 animated panel patterns in `minigame_stage.gd` across lanes `now`, `next`, `prevent`, `admin`. The table preserves complete IDs. The current controlled and risky actions are separate buttons.

| Panel | Live drawing | Count | Activity IDs |
|---|---|---|---|
| `dialogue` | Three connected conversation steps | 10 | `manager-guest-recovery`, `manager-coaching-intervention`, `owner-vendor-negotiation`, `owner-community-hosting`, `server-contextual-greeting`, `server-beverage-discovery`, `server-menu-interview`, `server-recovery-conversation`, `chef-kitchen-coaching`, `host-busser-arrival-dialogue` |
| `orchestration` | Five queue bars | 9 | `manager-operations-board`, `manager-seating-throttle`, `manager-incident-command`, `server-course-conductor`, `dishwasher-pit-priority`, `chef-ticket-rail`, `chef-refire-recovery`, `cook-mise-plan`, `host-busser-seating-graph` |
| `allocation` | Reserve meter | 7 | `manager-lineup-deployment`, `owner-cash-runway`, `owner-capital-portfolio`, `owner-purchase-authorization`, `owner-maintenance-portfolio`, `chef-availability-control`, `chef-yield-order-guide` |
| `scheduling` | Shift timeline | 2 | `manager-labor-breaks`, `host-busser-reservation-graph` |
| `evidence` | Record checklist | 13 | `manager-comp-void-control`, `manager-incident-reconstruction`, `manager-close-control`, `owner-policy-desk`, `owner-insurance-lease`, `server-allergy-confirmation`, `server-split-payment`, `server-checkout-handoff`, `dishwasher-pit-close`, `chef-haccp-decision`, `chef-waste-review`, `cook-product-rotation`, `cook-station-handoff` |
| `diagnosis` | Symptom and test diagram | 16 | `manager-sanitation-walk`, `owner-brand-watch`, `server-two-bite-check`, `server-dessert-check-read`, `dishwasher-intake-triage`, `dishwasher-soil-treatment`, `dishwasher-clean-inspection`, `dishwasher-breakage-containment`, `chef-line-check`, `chef-plate-inspection`, `chef-taste-calibration`, `cook-doneness-read`, `cook-equipment-anomaly`, `host-busser-wait-forecast`, `host-busser-room-scan`, `host-busser-restroom-entry-standard` |
| `memory` | Six numbered cards | 5 | `server-party-pre-read`, `server-seat-order`, `server-delivery-seat-match`, `chef-call-acknowledgment`, `cook-batch-scaling` |
| `precision` | Moving point and target | 4 | `server-pour-setup`, `dishwasher-scrape-waste`, `dishwasher-specialty-ware`, `cook-knife-prep` |
| `packing` | Two-row rack | 3 | `dishwasher-rack-geometry`, `cook-plating-assembly`, `host-busser-stack-balance` |
| `route` | Linked stops | 7 | `server-tray-route`, `server-attention-circuit`, `dishwasher-clean-distribution`, `cook-clean-as-you-go`, `host-busser-escort-handoff`, `host-busser-prebus-circuit`, `host-busser-closing-room` |
| `process` | Gauge and needle | 9 | `dishwasher-machine-setup`, `dishwasher-cycle-cadence`, `dishwasher-preventative-maintenance`, `chef-pickup-orchestration`, `cook-heat-control`, `cook-allergy-lane`, `cook-pickup-sync`, `host-busser-reset-sequence`, `host-busser-spill-containment` |
| `construction` | Clearance grid | 4 | `owner-menu-engineering`, `owner-site-expansion`, `cook-station-setup`, `host-busser-table-combine` |

`task-modes.json` describes ten prototype modes. §8 and [role design](ROLE_GAMEPLAY_OPEN_SHIFTS.md) expand these into workstation concepts. Keep those entries distinct from the 12 current grammar functions.

| Mode ID | Renderer | GDD workstation |
|---|---|---|
| `cook` | `timing` | Heat & Timing |
| `expo` | `timing` | Expo Rhythm |
| `serve` | `service` | Steps of Service |
| `dishes` | `rack` | Rack Logic |
| `seat` | `seating` | Room Geometry |
| `clean` | `coverage` | One-Pass Clean |
| `triage` | `decision` | Triage Board |
| `allocate` | `allocation` | Capital Allocation |
| `paperwork` | `paperwork` | Closeout & Compliance |
| `rotation` | `fifo` | Walk-In Rotation |

§8.10 groups 21 example records into seven sets. Reuse one editable form with dynamic evidence and ownership fields.

| Role | Three design scenarios |
|---|---|
| `manager` | overtime variance, incident report, cooler corrective action |
| `owner` | P&L coding, invoice match, cash variance |
| `server` | tender correction, tip declaration, void/refire reason |
| `dishwasher` | machine specification, sanitizer test, glass breakage |
| `chef` | cook log, cooling, allergen matrix |
| `cook` | prep/date label, waste log, unmarked product |
| `host-busser` | accessibility notes, wait quote, table sanitation |

### All progression nodes

`attributes.json` defines `composure`, `coordination`, `palate`, `stamina`, `memory`, `empathy`, `organization`, `mechanical`. `content.ts` expands `role-progression.json` in place of the short role samples. Render 4 fundamentals and 3 branches of 8 per role. The resulting 196 nodes can share a locked, available and learned treatment plus prerequisite connectors. The six sample skills on each `roles.json` entry add no extra nodes.

| Role | Track | Skill IDs |
|---|---|---|
| `manager` | `fundamentals` | `manager-fundamental-1`, `manager-fundamental-2`, `manager-fundamental-3`, `manager-fundamental-4` |
| `manager` | `flow` | `manager-flow-1`, `manager-flow-2`, `manager-flow-3`, `manager-flow-4`, `manager-flow-5`, `manager-flow-6`, `manager-flow-7`, `manager-flow-8` |
| `manager` | `people` | `manager-people-1`, `manager-people-2`, `manager-people-3`, `manager-people-4`, `manager-people-5`, `manager-people-6`, `manager-people-7`, `manager-people-8` |
| `manager` | `compliance` | `manager-compliance-1`, `manager-compliance-2`, `manager-compliance-3`, `manager-compliance-4`, `manager-compliance-5`, `manager-compliance-6`, `manager-compliance-7`, `manager-compliance-8` |
| `owner` | `fundamentals` | `owner-fundamental-1`, `owner-fundamental-2`, `owner-fundamental-3`, `owner-fundamental-4` |
| `owner` | `hospitality` | `owner-hospitality-1`, `owner-hospitality-2`, `owner-hospitality-3`, `owner-hospitality-4`, `owner-hospitality-5`, `owner-hospitality-6`, `owner-hospitality-7`, `owner-hospitality-8` |
| `owner` | `capital` | `owner-capital-1`, `owner-capital-2`, `owner-capital-3`, `owner-capital-4`, `owner-capital-5`, `owner-capital-6`, `owner-capital-7`, `owner-capital-8` |
| `owner` | `expansion` | `owner-expansion-1`, `owner-expansion-2`, `owner-expansion-3`, `owner-expansion-4`, `owner-expansion-5`, `owner-expansion-6`, `owner-expansion-7`, `owner-expansion-8` |
| `server` | `fundamentals` | `server-fundamental-1`, `server-fundamental-2`, `server-fundamental-3`, `server-fundamental-4` |
| `server` | `timing` | `server-timing-1`, `server-timing-2`, `server-timing-3`, `server-timing-4`, `server-timing-5`, `server-timing-6`, `server-timing-7`, `server-timing-8` |
| `server` | `sales` | `server-sales-1`, `server-sales-2`, `server-sales-3`, `server-sales-4`, `server-sales-5`, `server-sales-6`, `server-sales-7`, `server-sales-8` |
| `server` | `recovery` | `server-recovery-1`, `server-recovery-2`, `server-recovery-3`, `server-recovery-4`, `server-recovery-5`, `server-recovery-6`, `server-recovery-7`, `server-recovery-8` |
| `dishwasher` | `fundamentals` | `dishwasher-fundamental-1`, `dishwasher-fundamental-2`, `dishwasher-fundamental-3`, `dishwasher-fundamental-4` |
| `dishwasher` | `flow` | `dishwasher-flow-1`, `dishwasher-flow-2`, `dishwasher-flow-3`, `dishwasher-flow-4`, `dishwasher-flow-5`, `dishwasher-flow-6`, `dishwasher-flow-7`, `dishwasher-flow-8` |
| `dishwasher` | `chemistry` | `dishwasher-chemistry-1`, `dishwasher-chemistry-2`, `dishwasher-chemistry-3`, `dishwasher-chemistry-4`, `dishwasher-chemistry-5`, `dishwasher-chemistry-6`, `dishwasher-chemistry-7`, `dishwasher-chemistry-8` |
| `dishwasher` | `reliability` | `dishwasher-reliability-1`, `dishwasher-reliability-2`, `dishwasher-reliability-3`, `dishwasher-reliability-4`, `dishwasher-reliability-5`, `dishwasher-reliability-6`, `dishwasher-reliability-7`, `dishwasher-reliability-8` |
| `chef` | `fundamentals` | `chef-fundamental-1`, `chef-fundamental-2`, `chef-fundamental-3`, `chef-fundamental-4` |
| `chef` | `cuisine` | `chef-cuisine-1`, `chef-cuisine-2`, `chef-cuisine-3`, `chef-cuisine-4`, `chef-cuisine-5`, `chef-cuisine-6`, `chef-cuisine-7`, `chef-cuisine-8` |
| `chef` | `expo` | `chef-expo-1`, `chef-expo-2`, `chef-expo-3`, `chef-expo-4`, `chef-expo-5`, `chef-expo-6`, `chef-expo-7`, `chef-expo-8` |
| `chef` | `leadership` | `chef-leadership-1`, `chef-leadership-2`, `chef-leadership-3`, `chef-leadership-4`, `chef-leadership-5`, `chef-leadership-6`, `chef-leadership-7`, `chef-leadership-8` |
| `cook` | `fundamentals` | `cook-fundamental-1`, `cook-fundamental-2`, `cook-fundamental-3`, `cook-fundamental-4` |
| `cook` | `stations` | `cook-stations-1`, `cook-stations-2`, `cook-stations-3`, `cook-stations-4`, `cook-stations-5`, `cook-stations-6`, `cook-stations-7`, `cook-stations-8` |
| `cook` | `mise` | `cook-mise-1`, `cook-mise-2`, `cook-mise-3`, `cook-mise-4`, `cook-mise-5`, `cook-mise-6`, `cook-mise-7`, `cook-mise-8` |
| `cook` | `tempo` | `cook-tempo-1`, `cook-tempo-2`, `cook-tempo-3`, `cook-tempo-4`, `cook-tempo-5`, `cook-tempo-6`, `cook-tempo-7`, `cook-tempo-8` |
| `host-busser` | `fundamentals` | `host-busser-fundamental-1`, `host-busser-fundamental-2`, `host-busser-fundamental-3`, `host-busser-fundamental-4` |
| `host-busser` | `door` | `host-busser-door-1`, `host-busser-door-2`, `host-busser-door-3`, `host-busser-door-4`, `host-busser-door-5`, `host-busser-door-6`, `host-busser-door-7`, `host-busser-door-8` |
| `host-busser` | `room` | `host-busser-room-1`, `host-busser-room-2`, `host-busser-room-3`, `host-busser-room-4`, `host-busser-room-5`, `host-busser-room-6`, `host-busser-room-7`, `host-busser-room-8` |
| `host-busser` | `support` | `host-busser-support-1`, `host-busser-support-2`, `host-busser-support-3`, `host-busser-support-4`, `host-busser-support-5`, `host-busser-support-6`, `host-busser-support-7`, `host-busser-support-8` |

## 7. Acceptance checklist

1. Match the catalog and data IDs before approving coverage. Check hashes and actual imported texture paths. Reject fallbacks masquerading as completed bindings.
2. Verify both views of each opening against walkability and pick targets. A material swap must preserve opening type, placement and save identity.
3. Render employee, NPC and guest states across directions. Check both clothing channels, held objects, hidden hands, seating, collision anchors and role transitions.
4. Follow one guest from arrival through payment and reset. Require distinct cues for held tickets, late food, clean versus dirty dishes, spill resolution and inconsistent records.
5. Review the same shift at reduced motion, without color cues and with enlarged labels. Ensure all new art remains readable without obscuring selection or focus. Record integration gaps separately from source-art gaps.

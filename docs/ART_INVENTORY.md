# Art inventory and binding map

Start with the [browsable item directory](../artwork/directory.html) for 465 entries and the [model handoff](MODEL_HANDOFF.md) for Blender, Godot and animation. The [sprite list](../planning/SPRITE_LIST.md) and [art specification](SPRITE_SPEC.md) document the 2D reference set. Save gameplay IDs. Resolve model and icon keys from those IDs at display time.

Source filenames refer to the [core pack](../packages/game-data/core/), [server](../apps/server/src/) or [Godot scripts](../apps/client-godot/scripts/). The [manifest](../packages/game-data/manifest.json) selects packs. Section numbers refer to the [game design document](GAME_DESIGN_DOCUMENT.md).

**Reading the audit.** The `artProductionQueue` value in [Godot validation](../tools/validate-godot-project.mjs) counts the catalog, including completed artwork. This revision lists 234 furniture records and 45 role items. Use the two `remaining` fields for missing bindings. Both were zero in the headless check. For surface response, moving parts and installed review, see the [world plan](WORLD_VISUAL_PLAN.md) and [handoff](NEXT_PATCH.md#december-31-restart-handoff).

## 1. Counting rules and current bindings

- `furniture.json` has 16 definitions, `furniture-production.json` adds 210 and [seasonal furniture](../packages/game-data/seasonal/summer-street-fair/furniture.json) adds 3. The 229 objects comprise 40 Dining, 39 Service, 50 Kitchen, 39 Utility, 27 Decor, 20 Storage and 14 Office.
- [The 3D catalog](../artwork/3d/models/catalog.json) has 607 GLBs. Its 458 furniture models share 229 gameplay IDs. For a placement, use the definition ID to find the model and its footprint. Use the instance ID for occupancy, fittings, wear and selection.
- [The supplier index](../artwork/3d/operations/index.json) has 264 families, including 12 personal garage models, 7 fleet models, 13 parking entries and 11 restroom entries. Each GLB offers Patchwork, Service and Signature in Line and Arc styles. The 1,584 variants are indexed separately from the main directory.
- The 2D set contains 229 overhead furniture images, 1,832 isometric views and 45 base gear icons. Resolve `artwork/isometric/<assetId>/<rotation>.png` or `alt-<rotation>.png` for the four quarter turns. All 35 limited editions have separate [wardrobe](../artwork/3d/wardrobe/index.json) models and matching WebP renders.
- The ten original SVGs in [assets](../apps/client-godot/assets/) include eight furniture fallbacks `objects/{dish-machine,host-stand,plant,prep-table,range,service-station,table-four,table-two}.svg`, a spill `objects/spill.svg` and the brand mark `ui/rro-mark.svg`. `draw_incident` uses circles.

## 2. Construction and rooms

The [server layout](../apps/server/src/layout-service.ts) and [Godot room](../apps/client-godot/scripts/iso_room.gd) use 0.5 m cells. A furnished starter is 24 × 16. Its public door opens north at (2, 0). An east-facing divider at x = 13 spans all rows, with a two-cell service opening at y = 7 and 8. Render the actual `layout.walls`, `layout.entrance` and `layout.collision` so custom builds and expansions stay aligned. The following 18 finishes have stable IDs.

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

**Rooms** use `dining`, `kitchen`, `storage` and `unassigned` on expansion. The furnished room has two two-tops, four tables for four including a booth, and two six-seat banquettes. Read `party.tableObjectId` to find the reserved model. Draw the visit marker at its center and route the worker to the free edge in `checkSpots`. A customer without an assigned table gets no table pin. See [floor-visits.ts](../apps/server/src/floor-visits.ts) and [the floor tests](../tests/floor-visits.test.mjs).

**Condition and placement** use `operational` for new objects and `placed` after ordinary service. Worn objects continue to work. Broken or disabled objects supply no usable table or burner. Keep condition separate from cosmetic tier, and show blocked doorways, rotation, occupied footprints and cost before committing.

## 3. Avatar and equipment attachments

The live [creator](../apps/client-godot/scripts/creator.gd) uses the [Fine Contour wardrobe](../artwork/3d/wardrobe/index.json). Both builds share 20 numbered faces, 20 hair models plus a shaved option, skin swatches, two hair colors and two clothing colors. The final head scale is 150%. The six palettes below belong to the original studio uniform comparison set.

| Palette | Primary | Secondary |
|---|---|---|
| `house-green` | `#2f684f` | `#d6a84b` |
| `oxblood` | `#6f2838` | `#e5c6a5` |
| `navy` | `#243d5c` | `#d9d5c9` |
| `charcoal` | `#303638` | `#d98b4b` |
| `cream` | `#e7ddc5` | `#4d5a4e` |
| `plum` | `#5e345f` | `#d2a24c` |

The [character manifest](../planning/character-manifest.json) maps 600 reference poses in `artwork/characters/<outfit>-<person>/<palette>-<view>.png`. Use `front` for portraits. The live 3D presenter attaches garments and equipment to a shared skeleton.

Check the same actor at rest, walking, turning, carrying, sitting and standing. Swap a head and garment independently. Confirm hair dyes leave skin untouched and the clothing channels follow each equipped piece. Changing a duty must preserve the character’s chosen build and style.

The [live registry](../apps/server/src/content.ts) loads seven working roles. Four authored slots per role describe compatible art. Restaurant loans use a separate reservation. Legacy Owner IDs in source artwork refer to the original catalog. Owners now work one of the duties below.

| Role | Identity | Branch IDs | Slot IDs |
|---|---|---|---|
| `manager` | ◆ `#6fb0a1` | `flow`, `people`, `compliance` | `manager-operations`, `manager-reference`, `manager-attire`, `manager-kit` |
| `bartender` | ▽ `#bf7cca` | `mixing`, `frozen`, `stock` | `bar-book`, `bar-uniform`, `bar-attire`, `bar-utility` |
| `server` | ● `#d94c38` | `timing`, `sales`, `recovery` | `server-order`, `server-carry`, `server-attire`, `server-utility` |
| `dishwasher` | ▦ `#69a7c2` | `flow`, `chemistry`, `reliability` | `dish-wash`, `dish-chemistry`, `dish-protective`, `dish-utility` |
| `chef` | ▲ `#f0d59a` | `cuisine`, `expo`, `leadership` | `chef-blade`, `chef-precision`, `chef-attire`, `chef-reference` |
| `cook` | ◒ `#ef7d4d` | `stations`, `mise`, `tempo` | `cook-station`, `cook-precision`, `cook-attire`, `cook-utility` |
| `host-busser` | ◆ `#a5b66f` | `door`, `room`, `support` | `host-desk`, `host-reset`, `host-attire`, `host-utility` |

### Base artwork and ownership

[I001–I045](../planning/SPRITE_LIST.md) cover 31 wearable or held models and 14 consumable icons. **Six are regular personal shop items** — I001 and I002 shoes, I008 candy, I013 Pocket Notebook, I016 Balanced Service Pen and I020 mints. The other 39 belong in the restaurant closet. The owner or manager buys stock with house funds. Each employee may borrow one available copy. Returning it or leaving the shift releases it. The `restaurantOnly` flag and [closet service](../apps/server/src/closet.ts) govern availability.

The table records source rig mounts and slot compatibility. Restaurant tools use their original mount when borrowed. For 2D reference overlays, read the character manifest’s `gear` entry and subtract `anchorPx` from the projected origin. An `occluded` result means no draw. For live gear, match `artId` against the catalog.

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
| I013 | `owner-tasting-notebook` | equipment | `manager-reference`, `owner-portfolio`, `server-order`, `dish-utility`, `chef-reference`, `cook-utility`, `host-utility` | Hand −X | Notebook in hand |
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

### Limited editions I046–I080

These IDs index the original art set. The live equipment registry has 85 entries, including five Bartender items. Look up `nightcap-tool`, `bartender-aurora-shoes`, `nightcap-shirt`, `bartender-nightcap-shoes` and `bartender-nightcap-tin` by stable ID.

The 80 inventory entries have 45 original models and 35 unique skinned editions. The regular personal shop sells six green or blue items. The restaurant closet holds the other 39 base items. Qualifying shift offers and the World shop supply the 28 personal editions. The house buys seven Epic tools through the closet. Preserve each purchase ID, price and monthly upkeep. In the [item directory](../artwork/directory.html#I046), open any Epic piece and choose **View all four** to see its set. The source directory also offers a **Save 3D model** link. The standalone HTML keeps the rendered icons.

| Epic set | Recognizable design | Shirt with pen | House tool | Shoes | Emblem | Standalone Legendary |
|---|---|---|---|---|---|---|
| [Rush Hour](../artwork/directory.html#I046) | Navy and tangerine, winged train wheel | I046 | I060 | I061 | I062 | I047 Lucky Laces |
| [Carbon Copy](../artwork/directory.html#I048) | Graphite and ice blue, layered diamonds | I048 | I063 | I064 | I065 | I049 Founder’s Oxfords |
| [The Regular](../artwork/directory.html#I050) | Berry and cream, heart | I066 | I050 | I067 | I068 | I051 Orbit Shoes |
| [High Tide](../artwork/directory.html#I052) | Ocean blue and mint, breaking wave | I052 | I069 | I070 | I071 | I053 Turbine Shoes |
| [Tasting Flight](../artwork/directory.html#I054) | Oxblood and brass, three feathers | I054 | I072 | I073 | I074 | I055 Lucky Penny Loafers |
| [On the Line](../artwork/directory.html#I056) | Charcoal and red, checks and flame | I056 | I075 | I076 | I077 | I057 Hot Streak Sneakers |
| [Gilt Welcome](../artwork/directory.html#I058) | Jade and gold, sunburst key | I058 | I078 | I079 | I080 | I059 Cloudstep Shoes |

Use the exact purchase ID to read `editions[id]` in the [wardrobe index](../artwork/3d/wardrobe/index.json). Its `model` selects `<model>.glb` and the purchase ID selects `<id>.webp`. For example, Orbit Shoes use [ed_server_orbit_tray.glb](../artwork/3d/wardrobe/ed_server_orbit_tray.glb) and [server-orbit-tray.webp](../artwork/3d/wardrobe/server-orbit-tray.webp). The older name remains stable for saves. Keep `artId` for the base item family and fallback art. The standalone I008 candy remains consumable.

Any duty can wear each piece. Two distinct purple pieces from one set activate both effects and add its left cuff. Four add a matching right cuff with no further stat bonus. Two pairs from different sets show one cuff per set. Each orange item enables both of its own effects alone. A trigger checks the actual work, including coverage. The [wardrobe](../artwork/3d/outfit_gear.gd) rebuilds these visuals when equipment changes. See [the Blender workflow](MODEL_HANDOFF.md#limited-edition-workflow) for model, icon and fit checks.

## 4. World, styles and season

The world globe leads to 13 district maps. [Neighborhood](../apps/client-godot/scripts/neighborhood.gd) draws a marker for each occupied site or available listing. Use `market.cells`, `sites` and the selected cell’s coordinates for previews. `capacity` is the total number of addresses. Weekly availability can be smaller.

| Country ID | Country | Region ID | Region | Addresses | Seed houses |
|---|---|---|---|---|---|
| `us` | United States | `us-mid-atlantic` | Mid-Atlantic | 70 | 14 |
| `us` | United States | `us-pacific-northwest` | Pacific Northwest | 50 | 10 |
| `us` | United States | `us-gulf-coast` | Gulf Coast | 45 | 9 |
| `ca` | Canada | `ca-great-lakes` | Great Lakes | 40 | 8 |
| `ca` | Canada | `ca-british-columbia` | British Columbia | 35 | 7 |
| `mx` | Mexico | `mx-central` | Central Highlands | 60 | 12 |
| `mx` | Mexico | `mx-yucatan` | Yucatán Coast | 40 | 8 |
| `gb` | United Kingdom | `gb-london` | Greater London | 70 | 14 |
| `gb` | United Kingdom | `gb-northwest` | North West | 35 | 7 |
| `fr` | France | `fr-idf` | Île-de-France | 60 | 12 |
| `fr` | France | `fr-provence` | Provence | 40 | 8 |
| `jp` | Japan | `jp-kanto` | Kantō | 70 | 14 |
| `jp` | Japan | `jp-kansai` | Kansai | 35 | 7 |

### Seed restaurants

The [world data](../packages/game-data/core/world.json) assigns 130 NPC restaurants to 650 addresses across 13 regions. Bind each name, style and concept by restaurant ID. Read live staff, open shifts and nearby opponents from current world data.

| Region | House ID | Name | Concept | Style |
|---|---|---|---|---|
| `us-mid-atlantic` | `rr-bellwether` | The Bellwether | Neighborhood Bistro | Heritage |
| `us-mid-atlantic` | `rr-common-table` | Common Table | Modern American | Modern |
| `us-mid-atlantic` | `rr-night-owl` | Night Owl Noodles | Late-Night Noodles | Diner |
| `us-mid-atlantic` | `rr-harbor-light` | Harbor Light Grill | Coastal Grill | Natural |
| `us-mid-atlantic` | `rr-us-mid-atlantic-01` | Brass Finch | Breakfast Counter | Diner |
| `us-mid-atlantic` | `rr-us-mid-atlantic-02` | Penn Station Grill | Seafood House | Natural |
| `us-mid-atlantic` | `rr-us-mid-atlantic-03` | Heron Pier | Lunch Bar | Industrial |
| `us-mid-atlantic` | `rr-us-mid-atlantic-04` | Broad Street Rye | Neighborhood Bistro | Heritage |
| `us-mid-atlantic` | `rr-us-mid-atlantic-05` | The Canal Lock | Tasting Room | Modern |
| `us-mid-atlantic` | `rr-us-mid-atlantic-06` | Foxglove Kitchen | Bakery Café | Natural |
| `us-mid-atlantic` | `rr-us-mid-atlantic-07` | South Ferry | Breakfast Counter | Diner |
| `us-mid-atlantic` | `rr-us-mid-atlantic-08` | Crab & Cask | Seafood House | Natural |
| `us-mid-atlantic` | `rr-us-mid-atlantic-09` | Magnolia Steps | Lunch Bar | Industrial |
| `us-mid-atlantic` | `rr-us-mid-atlantic-10` | Pennant House | Neighborhood Bistro | Heritage |
| `us-pacific-northwest` | `rr-evergreen` | Evergreen Cafe | Seasonal Cafe | Natural |
| `us-pacific-northwest` | `rr-cascade` | Cascade Supper Club | Supper Club | Heritage |
| `us-pacific-northwest` | `rr-us-pacific-northwest-01` | Fern & Alder | Seafood House | Natural |
| `us-pacific-northwest` | `rr-us-pacific-northwest-02` | Steel Bridge Café | Lunch Bar | Industrial |
| `us-pacific-northwest` | `rr-us-pacific-northwest-03` | Cedar Pot | Neighborhood Bistro | Heritage |
| `us-pacific-northwest` | `rr-us-pacific-northwest-04` | The Chinook | Tasting Room | Modern |
| `us-pacific-northwest` | `rr-us-pacific-northwest-05` | Blue Spruce | Bakery Café | Natural |
| `us-pacific-northwest` | `rr-us-pacific-northwest-06` | Pearl District Pies | Breakfast Counter | Diner |
| `us-pacific-northwest` | `rr-us-pacific-northwest-07` | Cloudbreak | Seafood House | Natural |
| `us-pacific-northwest` | `rr-us-pacific-northwest-08` | The Rain Line | Lunch Bar | Industrial |
| `us-gulf-coast` | `rr-cypress` | Cypress & Salt | Gulf Kitchen | Heritage |
| `us-gulf-coast` | `rr-pelican` | The Copper Pelican | Seafood House | Diner |
| `us-gulf-coast` | `rr-us-gulf-coast-01` | Pelican Wharf | Lunch Bar | Industrial |
| `us-gulf-coast` | `rr-us-gulf-coast-02` | Cypress Quay | Neighborhood Bistro | Heritage |
| `us-gulf-coast` | `rr-us-gulf-coast-03` | Bayou Red | Tasting Room | Modern |
| `us-gulf-coast` | `rr-us-gulf-coast-04` | The Night Boat | Bakery Café | Natural |
| `us-gulf-coast` | `rr-us-gulf-coast-05` | Port Mercy | Breakfast Counter | Diner |
| `us-gulf-coast` | `rr-us-gulf-coast-06` | Key Lime Club | Seafood House | Natural |
| `us-gulf-coast` | `rr-us-gulf-coast-07` | Oyster Ladder | Lunch Bar | Industrial |
| `ca-great-lakes` | `rr-junction` | Junction House | Gastropub | Industrial |
| `ca-great-lakes` | `rr-sugar-maple` | Sugar Maple | Brunch Room | Natural |
| `ca-great-lakes` | `rr-ca-great-lakes-01` | Niagara Hall | Neighborhood Bistro | Heritage |
| `ca-great-lakes` | `rr-ca-great-lakes-02` | Blue Canoe | Tasting Room | Modern |
| `ca-great-lakes` | `rr-ca-great-lakes-03` | Canal Street Bakes | Bakery Café | Natural |
| `ca-great-lakes` | `rr-ca-great-lakes-04` | The Loons | Breakfast Counter | Diner |
| `ca-great-lakes` | `rr-ca-great-lakes-05` | Maple Crossing | Seafood House | Natural |
| `ca-great-lakes` | `rr-ca-great-lakes-06` | Copper Oar | Lunch Bar | Industrial |
| `ca-british-columbia` | `rr-tidepine` | Tide & Pine | Pacific Kitchen | Natural |
| `ca-british-columbia` | `rr-ca-british-columbia-01` | Burrard Bay | Tasting Room | Modern |
| `ca-british-columbia` | `rr-ca-british-columbia-02` | Pacific Fir | Bakery Café | Natural |
| `ca-british-columbia` | `rr-ca-british-columbia-03` | The Floatplane | Breakfast Counter | Diner |
| `ca-british-columbia` | `rr-ca-british-columbia-04` | Sooke Smokehouse | Seafood House | Natural |
| `ca-british-columbia` | `rr-ca-british-columbia-05` | Grouse Lookout | Lunch Bar | Industrial |
| `ca-british-columbia` | `rr-ca-british-columbia-06` | Cedar Steam | Neighborhood Bistro | Heritage |
| `mx-central` | `rr-comal` | Casa Comal | Regional Cocina | Heritage |
| `mx-central` | `rr-luciernaga` | Luciérnaga | Night Market | Diner |
| `mx-central` | `rr-mx-central-01` | El Mirador | Bakery Café | Natural |
| `mx-central` | `rr-mx-central-02` | Casa Cobre | Breakfast Counter | Diner |
| `mx-central` | `rr-mx-central-03` | Maíz de Oro | Seafood House | Natural |
| `mx-central` | `rr-mx-central-04` | Flor del Valle | Lunch Bar | Industrial |
| `mx-central` | `rr-mx-central-05` | La Estación | Neighborhood Bistro | Heritage |
| `mx-central` | `rr-mx-central-06` | Los Cantaritos | Tasting Room | Modern |
| `mx-central` | `rr-mx-central-07` | Patio de Pino | Bakery Café | Natural |
| `mx-central` | `rr-mx-central-08` | La Plaza Chica | Breakfast Counter | Diner |
| `mx-central` | `rr-mx-central-09` | El Comal Rojo | Seafood House | Natural |
| `mx-central` | `rr-mx-central-10` | Agua Clara | Lunch Bar | Industrial |
| `mx-yucatan` | `rr-ceiba` | La Ceiba | Coastal Cocina | Natural |
| `mx-yucatan` | `rr-mx-yucatan-01` | Ceiba Azul | Breakfast Counter | Diner |
| `mx-yucatan` | `rr-mx-yucatan-02` | Casa Coral | Seafood House | Natural |
| `mx-yucatan` | `rr-mx-yucatan-03` | El Faro | Lunch Bar | Industrial |
| `mx-yucatan` | `rr-mx-yucatan-04` | Brisa de Sal | Neighborhood Bistro | Heritage |
| `mx-yucatan` | `rr-mx-yucatan-05` | Cenote Verde | Tasting Room | Modern |
| `mx-yucatan` | `rr-mx-yucatan-06` | Sol de Lima | Bakery Café | Natural |
| `mx-yucatan` | `rr-mx-yucatan-07` | Puerto Naranja | Breakfast Counter | Diner |
| `gb-london` | `rr-larder` | The Green Larder | Modern British | Heritage |
| `gb-london` | `rr-platform` | Platform Nine | All-Day Dining | Industrial |
| `gb-london` | `rr-gb-london-01` | Night Bus | Seafood House | Natural |
| `gb-london` | `rr-gb-london-02` | Blackfriars Bakehouse | Lunch Bar | Industrial |
| `gb-london` | `rr-gb-london-03` | The Crooked Bell | Neighborhood Bistro | Heritage |
| `gb-london` | `rr-gb-london-04` | Regent Arcade | Tasting Room | Modern |
| `gb-london` | `rr-gb-london-05` | Lion & Hare | Bakery Café | Natural |
| `gb-london` | `rr-gb-london-06` | Little Bow | Breakfast Counter | Diner |
| `gb-london` | `rr-gb-london-07` | Thames Table | Seafood House | Natural |
| `gb-london` | `rr-gb-london-08` | Penny Lane Pies | Lunch Bar | Industrial |
| `gb-london` | `rr-gb-london-09` | Crown & Oat | Neighborhood Bistro | Heritage |
| `gb-london` | `rr-gb-london-10` | The Saffron Fox | Tasting Room | Modern |
| `gb-london` | `rr-gb-london-11` | Rookery Yard | Bakery Café | Natural |
| `gb-london` | `rr-gb-london-12` | Southbank Slices | Breakfast Counter | Diner |
| `gb-northwest` | `rr-loom` | The Loom Room | Neighborhood Dining | Industrial |
| `gb-northwest` | `rr-gb-northwest-01` | The Ship Canal | Lunch Bar | Industrial |
| `gb-northwest` | `rr-gb-northwest-02` | Cotton Exchange | Neighborhood Bistro | Heritage |
| `gb-northwest` | `rr-gb-northwest-03` | Northern Quarter | Tasting Room | Modern |
| `gb-northwest` | `rr-gb-northwest-04` | The Red Mill | Bakery Café | Natural |
| `gb-northwest` | `rr-gb-northwest-05` | Ancoats Oven | Breakfast Counter | Diner |
| `gb-northwest` | `rr-gb-northwest-06` | Canal Basin | Seafood House | Natural |
| `fr-idf` | `rr-petit-service` | Petit Service | Contemporary Bistro | Modern |
| `fr-idf` | `rr-quatre` | Quatre Saisons | Market Dining | Heritage |
| `fr-idf` | `rr-fr-idf-01` | Café des Lilas | Neighborhood Bistro | Heritage |
| `fr-idf` | `rr-fr-idf-02` | Chez Henri | Tasting Room | Modern |
| `fr-idf` | `rr-fr-idf-03` | Rue des Pommes | Bakery Café | Natural |
| `fr-idf` | `rr-fr-idf-04` | Le Petit Pont | Breakfast Counter | Diner |
| `fr-idf` | `rr-fr-idf-05` | Maison Noisette | Seafood House | Natural |
| `fr-idf` | `rr-fr-idf-06` | La Verrière | Lunch Bar | Industrial |
| `fr-idf` | `rr-fr-idf-07` | Tour de Sel | Neighborhood Bistro | Heritage |
| `fr-idf` | `rr-fr-idf-08` | Les Halles Vertes | Tasting Room | Modern |
| `fr-idf` | `rr-fr-idf-09` | Au Chat Blanc | Bakery Café | Natural |
| `fr-idf` | `rr-fr-idf-10` | Le Moulin Bleu | Breakfast Counter | Diner |
| `fr-provence` | `rr-soleil` | Maison Soleil | Provençal Kitchen | Natural |
| `fr-provence` | `rr-fr-provence-01` | Le Petit Port | Tasting Room | Modern |
| `fr-provence` | `rr-fr-provence-02` | Chez Manon | Bakery Café | Natural |
| `fr-provence` | `rr-fr-provence-03` | La Pinède | Breakfast Counter | Diner |
| `fr-provence` | `rr-fr-provence-04` | Le Marché du Sud | Seafood House | Natural |
| `fr-provence` | `rr-fr-provence-05` | Maison Romarin | Lunch Bar | Industrial |
| `fr-provence` | `rr-fr-provence-06` | Calanque Bleue | Neighborhood Bistro | Heritage |
| `fr-provence` | `rr-fr-provence-07` | Le Citron | Tasting Room | Modern |
| `jp-kanto` | `rr-yoru` | Yoru Shokudō | Late-Night Shokudō | Diner |
| `jp-kanto` | `rr-sora` | Sora Counter | Seasonal Counter | Modern |
| `jp-kanto` | `rr-jp-kanto-01` | Ueno Kitchen | Bakery Café | Natural |
| `jp-kanto` | `rr-jp-kanto-02` | Kanda Station | Breakfast Counter | Diner |
| `jp-kanto` | `rr-jp-kanto-03` | Sakura Terrace | Seafood House | Natural |
| `jp-kanto` | `rr-jp-kanto-04` | Asakusa Lantern | Lunch Bar | Industrial |
| `jp-kanto` | `rr-jp-kanto-05` | Hikari Bento | Neighborhood Bistro | Heritage |
| `jp-kanto` | `rr-jp-kanto-06` | Kawasaki Grill | Tasting Room | Modern |
| `jp-kanto` | `rr-jp-kanto-07` | Akane Counter | Bakery Café | Natural |
| `jp-kanto` | `rr-jp-kanto-08` | Yuzu Garden | Breakfast Counter | Diner |
| `jp-kanto` | `rr-jp-kanto-09` | Sumida House | Seafood House | Natural |
| `jp-kanto` | `rr-jp-kanto-10` | Shonan Bay | Lunch Bar | Industrial |
| `jp-kanto` | `rr-jp-kanto-11` | Chiba Street | Neighborhood Bistro | Heritage |
| `jp-kanto` | `rr-jp-kanto-12` | The Ninth Platform | Tasting Room | Modern |
| `jp-kansai` | `rr-noren` | Noren Alley | Small Plates | Heritage |
| `jp-kansai` | `rr-jp-kansai-01` | Naniwa Table | Breakfast Counter | Diner |
| `jp-kansai` | `rr-jp-kansai-02` | Kobe Harbor | Seafood House | Natural |
| `jp-kansai` | `rr-jp-kansai-03` | Momo Alley | Lunch Bar | Industrial |
| `jp-kansai` | `rr-jp-kansai-04` | Uji Green | Neighborhood Bistro | Heritage |
| `jp-kansai` | `rr-jp-kansai-05` | The Dotonbori | Tasting Room | Modern |
| `jp-kansai` | `rr-jp-kansai-06` | Nara Oak | Bakery Café | Natural |

`concepts-styles.json` provides six founding choices `Neighborhood Bistro`, `All-Day Cafe`, `Modern Diner`, `Seasonal Kitchen`, `Noodle House`, `Coastal Grill`. Neighborhood Bistro and Coastal Grill overlap the seed list, giving 27 distinct concepts. Founding styles are `Heritage`, `Modern`, `Diner`, `Natural`, `Industrial`. Contemporary occurs in furniture too. `world-rules.json` adds 12 first and 12 last name parts for NPC businesses.

**Regional signals.** Proposed `resource-<id>` markers for `produce`, `seafood`, `labor`, `fuel` and `sanitation` can depict produce crates, seafood trays, rosters, fuel and municipal cleaning. Pair them with `map-supply-vehicle` and `map-sanitation-infrastructure` for §§10–12. Use labels and shapes for job openings, demand, prices, regulations, active incidents, inspections, storms and shortages.

**Season.** The [event pack](../packages/game-data/seasonal/summer-street-fair/events.json) includes `street-fair-week`, accent `#e3ad38`, tags `summer`, `market`, `outdoor`. Show F227–229 as patio two-top, drinks cart and canopy. Resolve dates and modifiers from the server. §16 allows extra cosmetics, recipes, ingredients, guest archetypes, objectives, incidents, licenses and rewards. The pack creates no IDs for those.

## 5. Service, food and incidents

[The live service chain](../apps/server/src/live-service.ts) starts with arrival, greeting and drinks. Take the order, prepare the ingredients, cook, plate and deliver. Multi-course orders repeat prep through delivery for the next course. Then check back, handle dessert or another request, settle the bill and reset the table. See [Activities](ACTIVITIES.md) for paid training, extra orders and handoff rules.

Guest occasions are quick meal, business dinner, birthday, date night and regular visit. Traits are patient, menu-curious, time-sensitive, quiet and high-touch. Represent party size, table, patience, satisfaction and service status independently of the character. Use visible interaction cues alongside dialogue.

Use [menu.ts](../apps/server/src/menu.ts) for meal components and drink recipes and [service-pass.ts](../apps/server/src/service-pass.ts) for prepared plates. The visual states below are an art checklist. Some states remain planned.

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

The live [floor event layer](../apps/client-godot/scripts/floor_events.gd) displays triggered work, including spills, dish backlog and waste. Use text and recognizable props to distinguish jobs, even without color. Broader inspection, contamination, injury and sanitation events remain design concepts.

## 6. UI, work and progression

`main.gd` routes career screens. `task_panel.gd` manages work selection, `activity_round.gd` opens a chosen station, `builder_palette.gd` supplies construction catalogs and `work_gear.gd` formats equipment cards. Keep labels, quantities, prices, keyboard focus and selection feedback legible at all supported display scales.

`rivalry.ts` defines five guest requests `special-request`, `allergy-declaration`, `split-check`, `impatient-pace`, `tasting-menu`. The five dimensions are `timing-window`, `precision`, `memory-order`, `coordination-handoff`, `interruptions`. The three intensities are `light`, `focused`, `expert`. Give the target, cost, counterplay and result their own readable state.

### Activity map

The [live activity directory](ACTIVITIES.md#activity-directory) maps 88 playable IDs to 16 challenge types. The table groups those same IDs by their 12 source grammars. The core file retains 11 Owner records for older designs. See [content loading](../apps/server/src/content.ts) and [station routing](../apps/client-godot/scripts/activity_round.gd).

| Source category | Prototype drawing | Count | Activity IDs |
|---|---|---|---|
| `dialogue` | Three connected conversation steps | 8 | `manager-guest-recovery`, `manager-coaching-intervention`, `server-contextual-greeting`, `server-beverage-discovery`, `server-menu-interview`, `server-recovery-conversation`, `chef-kitchen-coaching`, `host-busser-arrival-dialogue` |
| `orchestration` | Five queue bars | 9 | `manager-operations-board`, `manager-seating-throttle`, `manager-incident-command`, `server-course-conductor`, `dishwasher-pit-priority`, `chef-ticket-rail`, `chef-refire-recovery`, `cook-mise-plan`, `host-busser-seating-graph` |
| `allocation` | Reserve meter | 4 | `manager-lineup-deployment`, `bartender-restock`, `chef-availability-control`, `chef-yield-order-guide` |
| `scheduling` | Shift timeline | 2 | `manager-labor-breaks`, `host-busser-reservation-graph` |
| `evidence` | Record checklist | 11 | `manager-comp-void-control`, `manager-incident-reconstruction`, `manager-close-control`, `server-allergy-confirmation`, `server-split-payment`, `server-checkout-handoff`, `dishwasher-pit-close`, `chef-haccp-decision`, `chef-waste-review`, `cook-product-rotation`, `cook-station-handoff` |
| `diagnosis` | Symptom and test diagram | 15 | `manager-sanitation-walk`, `server-two-bite-check`, `server-dessert-check-read`, `dishwasher-intake-triage`, `dishwasher-soil-treatment`, `dishwasher-clean-inspection`, `dishwasher-breakage-containment`, `chef-line-check`, `chef-plate-inspection`, `chef-taste-calibration`, `cook-doneness-read`, `cook-equipment-anomaly`, `host-busser-wait-forecast`, `host-busser-room-scan`, `host-busser-restroom-entry-standard` |
| `memory` | Six numbered cards | 6 | `bartender-service`, `server-party-pre-read`, `server-seat-order`, `server-delivery-seat-match`, `chef-call-acknowledgment`, `cook-batch-scaling` |
| `precision` | Moving point and target | 7 | `bartender-pour`, `bartender-garnish`, `bartender-blend`, `server-pour-setup`, `dishwasher-scrape-waste`, `dishwasher-specialty-ware`, `cook-knife-prep` |
| `packing` | Two-row rack | 5 | `bartender-glassware`, `bartender-pickup`, `dishwasher-rack-geometry`, `cook-plating-assembly`, `host-busser-stack-balance` |
| `route` | Linked stops | 7 | `server-tray-route`, `server-attention-circuit`, `dishwasher-clean-distribution`, `cook-clean-as-you-go`, `host-busser-escort-handoff`, `host-busser-prebus-circuit`, `host-busser-closing-room` |
| `process` | Gauge and needle | 12 | `bartender-mix`, `bartender-ice`, `bartender-clean`, `dishwasher-machine-setup`, `dishwasher-cycle-cadence`, `dishwasher-preventative-maintenance`, `chef-pickup-orchestration`, `cook-heat-control`, `cook-allergy-lane`, `cook-pickup-sync`, `host-busser-reset-sequence`, `host-busser-spill-containment` |
| `construction` | Clearance grid | 2 | `cook-station-setup`, `host-busser-table-combine` |

`task-modes.json` describes ten prototype modes. Use [role design](ROLE_GAMEPLAY_OPEN_SHIFTS.md) to trace their original workstation concepts.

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

The five shared stats are Stamina, Intellect, Dexterity, Charisma and Luck. Each job has Fundamentals and three named groups. The table lists the 196 original passive skills. [Mastery](../apps/server/src/mastery.ts) adds 12 active abilities. All 208 can reach three ranks. [Shared passives](../apps/server/src/web-talents.ts) add 70 single-rank skills, raising the level cap to 694. [The interactive web](../apps/client-godot/scripts/skill_graph.gd) draws job colors, rank marks, lightning bolts for abilities and four sizes of shared passives directly on its canvas.

| Role | Track | Skill IDs |
|---|---|---|
| `manager` | `fundamentals` | `manager-fundamental-1`, `manager-fundamental-2`, `manager-fundamental-3`, `manager-fundamental-4` |
| `manager` | `flow` | `manager-flow-1`, `manager-flow-2`, `manager-flow-3`, `manager-flow-4`, `manager-flow-5`, `manager-flow-6`, `manager-flow-7`, `manager-flow-8` |
| `manager` | `people` | `manager-people-1`, `manager-people-2`, `manager-people-3`, `manager-people-4`, `manager-people-5`, `manager-people-6`, `manager-people-7`, `manager-people-8` |
| `manager` | `compliance` | `manager-compliance-1`, `manager-compliance-2`, `manager-compliance-3`, `manager-compliance-4`, `manager-compliance-5`, `manager-compliance-6`, `manager-compliance-7`, `manager-compliance-8` |
| `bartender` | `fundamentals` | `bartender-fundamental-1`, `bartender-fundamental-2`, `bartender-fundamental-3`, `bartender-fundamental-4` |
| `bartender` | `mixing` | `bartender-mixing-1`, `bartender-mixing-2`, `bartender-mixing-3`, `bartender-mixing-4`, `bartender-mixing-5`, `bartender-mixing-6`, `bartender-mixing-7`, `bartender-mixing-8` |
| `bartender` | `frozen` | `bartender-frozen-1`, `bartender-frozen-2`, `bartender-frozen-3`, `bartender-frozen-4`, `bartender-frozen-5`, `bartender-frozen-6`, `bartender-frozen-7`, `bartender-frozen-8` |
| `bartender` | `stock` | `bartender-stock-1`, `bartender-stock-2`, `bartender-stock-3`, `bartender-stock-4`, `bartender-stock-5`, `bartender-stock-6`, `bartender-stock-7`, `bartender-stock-8` |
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

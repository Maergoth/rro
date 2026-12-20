# Back of house gameplay review

The timing tables below record December 15, 2026 trials with 256 seats, 22 burners and 29 staff at Harbor Light. See the [December 20 service replays](../performance/SERVICE-CAPACITY.md) for current bartender paths and [server trials](../performance/DEC20-SOAK.md) for mixed workloads. These runs have different loads and clocks.

## Changes in this pass

| Area | Player-visible change | Where to verify |
| --- | --- | --- |
| Bar service | Buy a Cocktail bar & blender in Service. Leave both aisles open. Mix at the bottles, then collect glasses from [slots 1–8](BARTENDER.md) on the opposite rail. The floor plan marks Bar. Equipment changes protect drinks being mixed and glasses awaiting pickup. Selling the last well or moving its rail against a wall while orders wait rolls back. | [Bar test](../../tests/bar-well.test.mjs), [3D check](../../tools/three/check-bar-well.gd) |
| Existing venues | Harbor Light and selected large dinner venues gain a well. Stock layouts upgrade between shifts. Customized rooms and small cafés keep their layouts. | [Room planning](../../apps/server/src/room-plans.ts), [layout upgrade](../../apps/server/src/layout-service.ts), [venue tests](../../tests/room-plans.test.mjs) |
| Drinks in the world | Six glass profiles carry the drink color and garnish from the rail to the tray and table. Liquid drops as guests sip. The cabinet uses a combined static mesh. Bottles, blender jar and drinks can move independently. | [Well](../../apps/client-godot/scripts/bar_well.gd), [glassware](../../apps/client-godot/scripts/bar_glass.gd), [table drinks](../../apps/client-godot/scripts/table_glass.gd) |
| Hot line and prep | The side list puts uncovered demand first. Make counts subtract batches in progress and held portions. At the pass, staff see which sides still need starting, which are cooking, and which need a cook to finish at the grill or take out of the oven. | [Server tests](../../tests/side-batches.test.mjs), [client check](../../tools/three/check-side-batches.gd) |
| Supplies | Empty protein drawers point to the walk-in if reserve exists. Prep and stock displays reduce repeated instructions and show capacity and reserves. | [Drawer check](../../tools/three/check-produce-drawer.gd), [opening line](../../tools/three/check-opening-line.gd) |
| Hands and scraps | Cutting a portobello or handling tofu adds ordinary prep soil. Raw eggs, seafood and meat fully soil hands with distinct reasons. Live prep scraps fill the prep can once. Expired stock recorded offline stays on the waste ledger without filling a later shift’s bins. | [Contact rules](../../apps/server/src/hygiene.ts), [prep tests](../../tests/whole-cuts.test.mjs) |
| Cleaning | Dry work shows and sounds like the tool being used. Dish feedback indicates when to scour, scrub or release for the machine. Light marks can still wear the machine. | [Wash check](../../tools/three/check-wash-hold.gd), [sound check](../../tools/three/check-restaurant-sound.gd), [residue tests](../../tests/dish-toughness.test.mjs) |

## Harbor Light service timing

Build the server, then run `node tools/three/profile-flagship.mjs 900` or use `1350` to expose the dish backlog. The disposable server seats 256 guests at 50 tables at once. The profiler records work after timing ends, including private tasks. Look at the first completion, oldest waiting task and completed count for each step alongside the tick duration. An NPC can be walking toward an open task while it remains available to players. A table counts once if at least one guest has received that item. It may still need other seats served.

| Service at 900 seconds | Tables with drinks | Tables with food | Burners in use |
| --- | ---: | ---: | ---: |
| Two initial runs | 48–50 | 0–1 | 17–18 |
| Two runs after correcting orders and pickups | 47–50 | 6–8 | 17 |
| After adjusting dish assignments too | 47 | 6 | 12 |

In one initial run the first drinks arrived at 237 seconds. The meal order opened another 120 seconds later and a server finished taking it at 673 seconds. All 50 opening pours had finished by then. These runs used one 60–120 second reading period from seating. In the December 20 build only menu-curious guests need that delay. Staff who just poured briefly prefer to pick up that tray. Staff who delivered it can take the order before walking away. Hot plates get pickup priority while older work continues to gain priority. Travel, cooking and handoffs still take place. One later run saw the first drinks at 141 seconds and the first order at 163. See [NPC delivery checks](../../tests/npc-delivery.test.mjs). Managers can also assign a substitute to a working bar and send them back to their regular job.

The first 1,350-second trace showed 1,279 dishwasher staff-seconds spent sorting and hauling waste and only 522 scrubbing or loading racks. Every scrap triggered a trip, and a second washer needed 25 pieces in the queue. Live pits now offer a second full load at six pieces and a third at nine, subject to clean shelf space. An NPC sorts a can when it reaches eight of twelve units or has waited 150 seconds. Players can sort earlier. Up to two idle bussers can carry clean loads or tied bags while one stays available at the door. NPCs still walk to the pit or bag, then to storage or the dumpster. See [handoff and conservation checks](../../tests/npc-pit-carry.test.mjs).

| Service at 1,350 seconds | Dirty pieces | Dirty pans included | Clean awaiting storage | Stored | Waste | Tables with drinks / food |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Before changing dish work | 78 | 13 | 9 | 30 | 21 | 50 / 11 |
| After changing dish work | 27 | 0 | 6 | 74 | 14 | 50 / 11 |

These are individual runs with randomized orders. The second still had 27 dirty items and a prep queue. Median and p95 server tick times with snapshots were 25.93 / 43.14 ms and 31.50 / 50.30 ms respectively, with other tests running on the machine. Measure repeated runs in isolation before drawing performance conclusions. Separately, reusing the crew’s layout for bar, stock and cleaning reduced a paired floor lookup from 4.02 to 1.89 ms median and 5.36 to 2.19 ms p95 across 80 local samples. That timing covers just the lookup.

## December 20 follow-up to the kitchen review

1. **Side stock and benches.** [Side batches](../../apps/server/src/side-batches.ts) account for the four stocked produce ingredients. Other staples retain the food-cost calculation. The [bench and relief test](../../tests/side-batches.test.mjs) checks the last available portions, occupation of a named bench and takeover after departure. Further planning could distinguish daily side targets from live demand.
2. **Carrying and holding.** Pick up a pan at its source before storing the batch or returning it. An interruption restores unserved portions to the source with their original clock. Holding preserves fractional freshness. Plating checks stock again and records batch and quality per portion alongside the ticket average. Carrying waste all the way to a bin is a separate design question.
3. **Shortages.** Office purchasing lists [low bar ingredients](BARTENDER.md#what-the-business-supplies) and dishes that use low protein stock. Keep testing missing produce at prep and the precise moment a dish should become unavailable at the POS. Existing orders must retain their prices and any promised portions.
4. **Give each cold station its own stock.** [drawer](../../apps/server/src/drawers.ts) uses the highest installed rank per drawer kind across the whole restaurant. Filling the line currently moves excess stock straight back to the walk-in. Track the lot, drawer and carried load separately. Let staff choose which surplus to return. Keep the original expiry, thickness and purchase cost through every move. Test two stocked grills on opposite ends of Harbor Light, replacement of a drawer and an employee leaving mid-carry.
5. **Close the dish and glass loop.** [activeDishMachine](../../apps/server/src/dish-machine.ts) selects one working pit. [pitState](../../apps/server/src/dishware.ts) counts completed storage loads for the shift. That count is historical. Plating does not spend a stored plate, and a bar glass is not yet a reusable rack item. Track available dishes by shape, split dirty queues by pit and charge one clean glass on a kept drink. Return it on bussing or discard. Include a recovery path for a broken machine, full clean shelf or absent dishwasher so a short crew can keep working.
6. **Scale consumables to the building.** [Restroom supplies](../../apps/server/src/sanitation.ts) share a restaurant-wide reserve, with a refill at 12 visits and no soap at 24. [Waste bins](../../apps/server/src/trash-cans.ts) use three locations with capacity 12 each. Tie supplies to individual cabinets, count visits by room, and expose actual replacement orders on the computer. Check whether another bin near the bar reduces hauling time without blocking either aisle. Test a busy service against a café before changing these limits.

## Verification for the next playtest

- Visit the existing Harbor Light between shifts. Check the bar on the host map, approach the bottle side, fill each numbered slot, then collect from the opposite aisle. Confirm no second station appears after another shift. Repeat with a custom venue and a café.
- At the pass, order two of one side. Start one portion, then let its timer expire. Look for separate prompts to finish one and start one. Store a second batch and confirm that serving the first ticket updates both counts.
- Cut one vegetable portion and one fish portion, wash, and intentionally discard a bad cut. Check the changed hand warning, physical can fill and single waste entry. Sort the bag and walk it to the dumpster.
- Release the sponge with light residue, then scour an old pan. Confirm release starts one cycle and listen for distinct wet, broom and vacuum sounds. Check rewash, maintenance and returning clean items to storage.
- On the same camera route with the same settings, record occupied seats, queue length, client frame time, server tick duration, snapshot bytes and the timestamps of long frames. Compare ordinary service against a full flagship. The simulated load measures server work. Capture client frames separately to assess rendering stalls.

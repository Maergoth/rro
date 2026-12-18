# Visual polish queue

Updated December 17, 2026. Start with the closest view that a player can reach. Check day and night, both graphics paths, clipping and frame cost. Keep cosmetic work local to the active area.

## Resumed backlog · December 17

- [x] Take first drinks by seat, split well and fountain work, preserve handoffs and credit only missing glasses.
- [x] Batch compatible NPC pours and deliveries. Reopen unfinished work when a runner leaves. Protect in-progress pours at another well. Pace new walk-ins when several tables have overdue drinks.
- [x] Flag low bottles at the well and put blocked recipes and required quantities first in office purchasing.
- [x] Preview access, fit, stock, price and upkeep in the builder. Show which dishes depend on low protein stock.
- [x] Add consent, turns, rematches and disconnect recovery to [online pool and darts](design/PARLOR.md).
- [x] Check a [300-connection crowd](performance/ROOM-CAPACITY.md), reduce repeated packet work and cache unchanged rooms. Compare [paced arrivals with 256 simultaneous guests](performance/SERVICE-CAPACITY.md).
- [x] Profile [disk-backed rooms](performance/ROOM-CAPACITY.md) under movement, ordering and reconnection. Split work across turns and measure delivery, input batches and cold arrivals independently.
- [x] Record isolated server delays at 40 ms, trace recent work, and separate crowded-room head turns from the room reads. Repeat the staff and order tests with real reconnects. See [timing results](performance/ROOM-CAPACITY.md#timing-the-last-few-stalls).
- [ ] Check the next play log for delays outside restaurant ticks. The old 121.7 ms sample predates HTTP route counts. Use `npm run perf:hitches` to identify request bursts and isolate a repeatable case.
- [ ] Run a sustained mixed-room soak with overlapping writes, employees arriving during service and a slow receiver. Compare pauses over 40 ms with the worst input, read, delivery and reconnect timings. Check how often concurrent writes force a room rebuild.
- [x] Show itemized food, shared starters, extra glasses, refusals and exact discounted shares on the terminal and handheld. Keep the same amounts through split payment.
- [ ] Test substitutions and proactive refunds with a delivery en route. Preserve a guest’s original order time and never create a second charge.
- [ ] Follow the [gameplay review](design/SYSTEMS_REVIEW.md) for kitchen transfers, early split requests and practice.

## Service and travel playtest · December 17

- [x] Add modular single and paired seats to the bar, with staff and guest aisles, service, menu placement, installed price, editor validation and stock hall upgrade.
- [x] Print and sound real bar orders, clear paper on the last ticket and hide time guidance without training. Read the physical menu at the host stand.
- [x] Remove Risky / Controlled and critical rolls. Fix deferred orders blocking cleaning and require staff to fetch a mop.
- [x] Verify drink variety, order readiness, extra drinks with food, mixed trays and coffee and tea service.
- [x] Settle the bartender share of net sales. Check Payroll, discounts and departures.
- [x] Leave the restaurant at its curb. Check parked cars, skipping, the cursor and stale dealer destinations.
- [x] Fit the radio into the dash. Verify lights, driver and passenger controls across the vehicle range.
- [x] Connect district terrain, roads, custom pins and route planning. Vary buildings and restaurants. Check both sides of home windows.
- [x] Browse housing and jobs from a vehicle, home computer, paper or handheld phone.
- [x] Form parties at home. Offer a passenger seat with consent or travel independently.
- [x] Purchase, place and play pool, darts and pinball at home and in restaurants. Check watcher entry, interrupted joins, disconnects and takeover.
- [x] Let diners get up, come back, call a server, eat in portions and burn their mouth on hot drinks. Keep the one-hour limit.
- [x] Give Escape a shared game menu, with separate confirmation before leaving. Keep the desktop pointer free during automated checks.

### What to check next

- Record visitor order-to-pour and pour-to-delivery times during a busy shift with staff covering other sections. The observed mint tea did arrive. The old sequence put a second greeting between ordering and preparation. The new service path records the greeting when the visitor orders and sends the drink to the work queue.
- Compare the busiest venues before changing the second-round rate. Look separately at eligible adults, parties with children, menus, ingredient shortages, drinks actually served, and refunds. New venues draw on 13 regional menus. Existing menus and playlists stay as saved.
- Profile larger spectator groups before extending the games. The local player owns physics. The server checks venue access, reach and the machine reservation. Only viewers who open that machine subscribe. While watched, poses sync up to six times per second. A host can now approve a second player in pool or darts. A new host starts a fresh game.
- Use headless fixtures and disposable saves. The district paths are a simplified version of the source roads. Check narrow turns and parking again if changing tile scale, street widths or the road generator.

## Current pass

- [x] Replace the angular garage bodies and block glass across 12 models and 72 trims. Keep the cabin, purchases, sizes, and steering pivots consistent across showroom, street and windows.
- [x] Seat the Switchback spoiler directly on the hatch lip. Verify rear glazing clearance and the low supercar fenders.
- [x] Remove the solid rectangular shadow patches under the cars. Check the contact at the tires from walking height.
- [x] Address the mismatch between passing traffic and the player fleet. Wheels should roll and rear lamps should respond to braking.
- [x] Add local motor, tire, bicycle and impact audio. Hold Shift to reach 80 mph by car or sprint on a bike.
- [x] Vary performance by model. Invite passengers, keep occupants together through loading and exits, let passengers use the radio, their own window and climate controls.
- [x] Sweep vehicle footprints against scenery, traffic and pedestrians. Store collision wear on that vehicle and include it in upkeep. Add dealer restoration and trade-in with a confirmed net price.
- [x] Check street scenery around the lot. The repeated balloon crowns and flat background frontages in the inspection view need depth and variation.
- [x] Review shared vehicle model loading, repeated trim deletion and the cost of switching models.
- [x] Confirm the first launch uses Vulkan + DLSS where installed and Quality where supported. Preserve saved preferences and recover from graphics startup failure.
- [x] Restrict the N shortcut to clocked-in employees and keep the home camera captured when pressing N.
- [x] Finish character creation before vehicle, housing and personal shopping. Resume the walkable dealer with the server's six starting offers and free bicycle, then browse housing from the new ride.
- [x] Put a newspaper outside the residence. Provide the same personal shopping from an owned cellphone and keep purchases authoritative.
- [x] Tie Stamina and Intellect to health pools, Dexterity to movement, Charisma to prices. Explain the secondary task benefits across roles.
- [x] Correct the mismatched inward and outward palm rotation at rest. Preserve action and grip poses.
- [x] Replace the duplicate drawer, solid clothing blocks and cabinet props. Check actual travel, interrupted close, wardrobe doors, nightstand and bedside lighting.
- [x] Warm and reuse household water effects. OpenGL recorded 0.120 ms for the first interaction and 0.081 / 0.077 ms after it. No pipeline compilation on those clicks.
- [x] Offer job search from the driver seat when unemployed. Show real vacancies on arrival and through home devices, without sending returning drivers back through first-car setup.
- [x] Match residential openings inside and outside. Retain the saved floor plan and window views without reviving unoccupied rooms.
- [x] Give each wardrobe a limited rail, browse owned clothing in place, and change without opening a shop. Check door clearance and protect close-up and visitor views when changing and showering.
- [x] Connect the pantry to real supplier items, elapsed freshness, cooking, breakfast and benefits. Avoid background simulation of empty homes.
- [x] Replace the block pan, dishes, mug and washer contents. Check what happens when interrupted and when other players visit.
- [x] Fix the oak floor. Sharp rectangular color changes cross the board grain between real plank ends. Verify all surface tiers under angled light.
- [x] Compare Ultra RT with Ultra, including shadows, bounce lighting and reflections, on the same indoor scene. Check the actual active effects. Keep reliable shadows and remove any unusable mode from the preset and individual controls.
- [x] Confirm the two shader paths using the same 256 diners and 27 staff. Ultra RT kept four lamp shadows and contact shading at 9.34 ms p95 versus Ultra at 9.10 ms p95, measured at 1280 × 720 with DLSS Quality.
- [x] Connect rotating inventory, finance terms, rarity benefits, repairs and trade equity to the same checkout math as the first-car lot. Confirm an interrupted purchase leaves the wallet alone.
- [x] Give both vehicle occupants music controls and let the restaurant computer control music for the whole shift. Check all 100 titles, ten genres and floating titles in guest view.
- [x] Replace top-down aiming in the social fixture. Test right-click, outfit and item inspection, messages, mute, People, stock purchase and loan return from a first-person shift.
- [x] Instrument load and run the mixed 100-player simulation plus the 300-connection employee contention test. See [room capacity](performance/ROOM-CAPACITY.md).

## Follow-up checks

- [x] Reduce synchronous room output. The disk-backed 300-connection test went from 5.03 to 2.10 MB/s. Consecutive private orders now cost 139 ms per tick at p95, down from 240 ms in the same short scenario.
- [x] Test a reconnect burst with 290 other players still subscribed. Rejoining ten staff took 317 ms, down from 1.71 seconds. Keep duty and click order through an overlapping connection or a refresh of the room.
- [x] Split click latency into the outgoing queue, host and transport/polling. Include the slowest complete action in the [hitch report](performance/DIAGNOSTICS.md#find-a-delayed-interaction). Recover from a missing room update without dropping receipts.
- [x] Correct the two lowest fender crowns. Shorten the windshield feet to keep pillars out of the wheel wells and fit the hood folds to their stamped panels. Recheck all 72 trims in both graphics paths.
- [x] Preserve the proportions of wide properties. Show the full width through 18 tiles and scale larger shells uniformly into the available street lot. Check windows and garage approach on the estate.
- [x] Trace the parked hitch. On a cold Vulkan start, 29 pipelines compiled in one frame with 104 ms of draw and present time. Warm the parked view during home arrival. Warm runs peaked at 15–20 ms. Keep recording cold starts separately.
- [x] Trace the 77 ms second frame at the front door. Warm the three glass pipelines in the hidden parked preview. A fresh profile using the player's graphics settings compiled zero additional pipelines on exit. See the [transition measurements](performance/DIAGNOSTICS.md#leaving-home-and-boarding-a-vehicle).
- [x] Spread interrupted boarding across frames. Peak added work was 3.54 ms on Vulkan. Check cancellation, lost focus and repeated clicks. Only target the newspaper when looking at the paper on the pavement.
- [x] Exercise the first lot, cash, credit, bike, payment failure and the subsequent housing map using server-generated stock. Test an actual vehicle purchase, arriving off duty, saving the restaurant roof and returning outside after a meal. Wait for career refresh before opening the property studio and confirm keyboard focus returns on close.
- [x] Replace the studio's blank restaurant windows with the same window illustrations used on the street. Capture actual pane transforms instead of searching by paint color. Check a repaint replaces all four panes. Add a framed sign, awning rail, window trim, brass pulls, kick plate and sconces.
- [x] Replace spherical tree crowns and solid hedge blocks with the district's foliage mesh. Give palms distinct fronds, maples and cherries branched crowns, and cypresses tiered foliage. Detail patio place settings, planters, bench hardware, urns and the coffee sign. Verify selection, rotation, moving, undo, conflict recovery and rental restrictions in the studio.
- [x] Profile the worst tick in each interval. Share permanent floor geometry between movement and work and reuse the workstation layout only for safe sequences. Verify ten staff reconnections, repeated greetings, slow-reader recovery, uninterrupted receipts and privacy. See the [room measurements](performance/ROOM-CAPACITY.md#same-room-with-38-private-parties-and-29-staff).

## Next multiplayer and performance work

- [x] Creator exit uses the same scaled controls as the underlying screen. Replayed Cancel, close, Escape and discard with a name-only edit and verified the wallet and roster.
- [x] Delete a selected character by confirming their name. Keep one character for sign-in and preserve shared funds, earned history and accrued costs. Resolve outstanding business, service, visitor and financing obligations before deletion.
- [x] Shorten action windows to 50 ms while retaining 1 Hz world ticks. [Measured competing clicks, retries, CPU and traffic](performance/ROOM-CAPACITY.md#action-timing-checkpoint).
- [ ] Exercise delayed and mixed-version clients, stale commands, lost focus and disconnects across fast settlement and payment boundaries.
- [ ] Start the [server and client multithreading plan](performance/MULTITHREADING.md). Compare async compression with a small encoding worker pool against the latest 38.17 ms maximum. Then test independent room workers and CPU-only client work. Preserve receipts, privacy, nearby 60 Hz animation and the persistent world. Measure queue, transfer and database costs before expanding worker counts.
- [ ] Measure sustained service on a dedicated host over the Internet. Simulate delayed connections, slow readers and dropped connections during payment. Check 99th-percentile click delays, backlog, storage and transfer over hours.
- [ ] Support one authenticated character per guest seat, table invitations and permissions, simultaneous orders, checks and disconnect recovery. Keep the live visitor limit until actual diner load and privacy tests pass.
- [ ] Repeat the home and street measurements at the player's full desktop resolution with a real downloaded street. The hidden cold preview still has a 55 ms peak frame. Check first activation of every new outdoor material in an occupied neighborhood.

# Gameplay and visual polish queue

## Alpha 2 follow-up

See the [change log](ALPHA_2_CHANGES.md) for the full furniture pack, light switches, rental rules and shift rewards. Two player reports still need installed checks. They keep `npm run check:alpha` open even though the 35 tracked scenarios passed. For later work see the [restart handoff](NEXT_PATCH.md#december-31-restart-handoff).

- [ ] On the affected NVIDIA PC, check that DLSS stays available under Display and the saved preset survives two launches. Windows selects Vulkan automatically. The repeated DLSS-G enable and disable loop is a separate report and neither tester could reproduce it.
- [ ] Compare walking against mouse look in live service. The [motion capture](design/PLAYTEST-DEC20.md#graphics-and-launch-checks) measured residual temporal softness even at similar frame times.

## December 20 status

The [Windows playtest](https://github.com/Maergoth/rro/releases/tag/playtest-50592022433-1) contains client and server changes from [`b825853`](https://github.com/Maergoth/rro/commit/b8258538d66def92b3b265ed01026ce68c5f59a6). The [verification run](https://github.com/Maergoth/rro/actions/runs/50592022371) and [package checks](https://github.com/Maergoth/rro/actions/runs/50592022433) passed. Players can reopen the existing launcher. The host needs to restart through the server launcher for the new world rules to take effect. Publishing does not restart a running world.

**143 of 143 playtest entries checked on develop.** All 35 [Alpha 2 acceptance checks](ALPHA_BACKLOG.md) also passed on `develop`. See the [rehearsals and test limits](ALPHA_ROADMAP.md#verification-on-develop). The Internet trial is deferred by request.

| December 20 follow-up | Evidence on develop |
| --- | --- |
| [Daily bonus shares](#progression-and-affordability) | Simulated the same worker with relief enabled and disabled, a restart and a change of duties. |
| [Windows server cleanup](#launchers-sign-in-and-release-communication) | Started and stopped a real server, recovered from a failed update and verified the next successful upgrade preserved accounts and logs. |
| [First use of outdoor materials](#next-multiplayer-and-performance-work) | Tested 195 groups in the 4K street scene. Peak isolated interval was 5.16 ms. |
| [Internet load trial](#next-multiplayer-and-performance-work) | Deferred by request. Only isolated local runs are on record. |

Checkmarks record completed changes or investigations. In the [local server trials](performance/DEC20-SOAK.md#alpha-2-follow-up), five ten-second intervals exceeded 40 ms at baseline and none did in the last 150-second run. The server still owns mutations on one thread.

Use this queue and the [active checks](ALPHA_BACKLOG.md) to verify [Alpha 2 (0.2)](ALPHA_ROADMAP.md). See the [release gate](V1_RELEASE_GATE.md) and [human rehearsals](design/SYSTEMS_REVIEW.md#further-rehearsal-work). The [December 12 recovery plan](IMPLEMENTATION_PLAN.md) is historical.

For visual review, start at the closest view a player can reach. Check day and night, both graphics paths, clipping and frame cost. Keep cosmetic work local to the active area. Use existing captures unless a rendered test has been requested.

## Multiplayer playtest · December 19

The [playtest report](design/PLAYTEST-DEC20.md) covers progression, affordability, shared-state checks and graphics results. See the [service replays](performance/SERVICE-CAPACITY.md), [local server trials](performance/DEC20-SOAK.md) and [4K client timings](performance/MULTITHREADING.md#street-loading-on-december-20) for measurements and limits. A checked task records the implementation or investigation. The real Internet run was deferred.

### Cross-system review — How can this be exploited? How can someone break this?

Run both questions against each existing system and each new feature. Use disposable worlds. Record the expected result, what actually happened, the fix and a repeatable regression check.

- [x] Trace each source and use of money, inventory, XP and skill points. Compare the account wallet, receipts, restaurant books and ownership before and after each operation. Check negative balances, rounding drift, duplicate rewards, lost items and unearned XP.
- [x] Review incentives across tips, refunds, discounts, subsidies, training, dining bonuses, wagers, trade-ins, loans, rent, storage and moving. Compare net results for ordinary play, idle time, alternate characters sharing a wallet and repeated buy/sell or place/remove cycles.
- [x] Check the same action arriving twice, including double-clicks, held inputs, lost acknowledgements, retries after reconnect and two sessions for one account. Confirm one charge, one item transfer and one reward. Reopening a receipt must not repeat settlement.
- [x] Exercise simultaneous actions by different people and NPCs. Cover the last serving, drink or seat, tray pickups, recooks, shared check payments, tips, inventory, property sales, build edits and wager settlement. Only one actor can consume an exclusive item or claim the same payout.
- [x] Interrupt actions before and after saving. Disconnect, restart, change characters, revoke access or cross a day boundary. Check recovery of balances, reservations, orders, permissions, vehicles and furniture without stale locks or duplicate transfers.
- [x] Verify server ownership, availability, prices, quantities and limits at the time of the action. Include stale UI, expired offers, full storage and invalid or out-of-range input. Failed actions must leave shared state consistent.
- [x] Add repeatable checks to the test suite for each confirmed fault. Retest with concurrent players, track server costs and flag stalls over 40 ms.

### Service failures and recovery

- [x] Reproduce the root beer delivery with the server approaching from different sides. Match the delivery view to the actual seats, guests and facing of each table, including booths and joined seats. A correct handoff must reach the intended guest.
- [x] Stop rejected handoffs consuming drinks. If the wrong guest passes a drink to the correct person, credit that seat once. Otherwise keep it on the tray for another attempt. Check duplicate clicks and interrupted delivery.
- [x] Gather everyone ready for the same course into one order, including refills. Only take a single refill when just one guest wants one.
- [x] Let staff deliver partial orders. Allow a full minute from the first delivery to finish the rest without a split-delivery penalty. Check both sides of the cutoff and keep track of outstanding items.
- [x] Add **Recook** at the pass. Pick a table, seat and item for an NPC to remake after a spill or poor result. Track the replacement through pickup without charging the guest twice.

### Street multiplayer and returning players

- [x] Verify [nearby street players](https://github.com/Maergoth/rro/commit/8290fcb) with two updated clients and an updated server. Start outside the same house, check the current block and its eight neighbors, then cross a boundary, enter a home and return.
- [x] Retest “Reconnecting to the district” on the outside lanes after the [edge correction](https://github.com/Maergoth/rro/commit/51fab58). Distinguish dropped connections from normal area changes and check recovery without losing passengers.
- [x] Restore the logout location on sign-in and preserve the vehicle's actual parked position. Test indoor, street and in-vehicle reconnects and a destination that has become inaccessible.
- [x] Prevent garage parking from leaving the passenger inside a wall. Check narrow spaces, both door sides and blocked exits.
- [x] Let a player click an occupied car to request a ride. Ask the driver to accept or decline. Handle a full car or a driver leaving during the request.
- [x] Smooth the passenger's view of the driver's motion. Compare interpolation and more frequent updates between occupants on turns, braking and poor connections. Measure traffic per car.
- [x] Let passengers use their phones and open the map while the driver moves.

### Vehicles, directions and phones

- [x] Move door operation off the radio and onto the door. Replace the floating panel with controls fitted to each dashboard and vehicle tier.
- [x] Remember the selected radio station between trips and add volume control. Muffle and quiet vehicle sounds with the windows up.
- [x] Fit the window glass to each door across the fleet. Check raised, lowered and partly open positions with the doors open and closed.
- [x] Give drivers without GPS clear directions to work. Keep built-in navigation specific to equipped cars. Include a clickable car mount with every phone so it can provide GPS in other cars.
- [x] Assign addresses to homes. Make the map, street layout, route lines and water crossings agree with the roads players actually drive. Retire the misleading grid overlay.
- [x] Refresh the map, destination list and door prompt when a key or invitation changes during travel. [Street presence](../apps/client-godot/scripts/street_players.gd) compares the accessible homes in each reply and [refreshes places](../apps/client-godot/scripts/travel.gd) when they change. A driver can keep the map open. Visibility depends on the next successful response.
- [x] Use regional speed and temperature units consistently across instruments, maps and displays (mph or km/h, °F or °C).
- [x] Let players find online players, manage friends and exchange messages from the phone, including during a shift.
- [x] Offer several phone minigames during shifts. Return to the active shift when the phone closes.
- [x] Add an in-game phone camera and a social feed for taking, posting and viewing photos.

### Bar, training and shift interactions

- [x] Include bartenders in NPC restaurant staffing rotations and make bartender shifts available at player-run bars.
- [x] Raise bar seating to the correct counter height. Treat each modular seat as an individual table in the bartender's section, outside the server rotation. Allow staff and NPCs to combine seats for parties during busy service.
- [x] Clear the printer ticket with the completed drinks when they are sold. Keep the ticket visible while any items remain open.
- [x] Fit up to eight drinks into the space used by four large slots. Verify loading, selective pickup and delivery across two trips.
- [x] Remove the shop button from clock-in.
- [x] Let employees sit down. Block the table from seating while occupied and offer training only to seated staff. Replace the separate training block and release the seat on standing, clock-out or disconnect.
- [x] Clarify menu training. Make the dish to study, expected action and completion condition apparent on the first attempt.
- [x] Show the target cut at the start of prep, fade the guide, then accept and score any cut according to accuracy.
- [x] Animate handwashing at the sink, including what happens if the employee steps away.

### Progression and affordability

- [x] Award dining XP bonuses for visiting other restaurants and ordering expensive meals. Define how they stack and expire.
- [x] Show active XP bonuses at a glance. Put progress bars for the two skills closest to leveling in the header with exact progress and bonus details on hover.
- [x] Make skill points spendable from the character progression tab while clocked in. Verify saved points and benefits after the shift.
- [x] Derive character level from learned ranks across all jobs. One character can reach level 694 with 208 three-rank skills and 70 one-rank passives. Keep the first rank, saved XP and banked points. Verify spending in another job and closing the panel during purchase. See [career checks](ALPHA_CAREER.md#char-03--one-skill-web).
- [x] Estimate how many one-hour shifts buy a home or a nice car. Compare take-home income after recurring expenses across roles, regions and price tiers before changing payouts.
- [x] **Daily bonus shares.** [Payroll](ECONOMY.md) pays $100 per open hour up to $1,000 per world day with at least one settled check. [Staffing tests](../tests/service-bonus-staff.test.mjs) verify that empty slots with relief off earn no share. The server counts real worker time and NPC coverage through handoffs, clock-outs and restarts.
- [x] Test the bonus on a closed day, a six-hour day ($600) and days of ten hours or more ($1,000). Two hours out of 20 eligible worker-hours earn 10% ($60 or $100 respectively) before any performance adjustment. Cover no eligible workers, overlapping shifts, reopenings, midnight, restart and repeat settlement. Total credits must stay within the daily cap.

### Homes, moving and building

- [x] Make the initial cost of a custom home the lot price, cheaper than a finished house. Charge for actual construction, including walls, floor area and currently free floor placement. Check the preview against the saved bill.
- [x] Offer home financing with a disclosed fixed surcharge and repayment schedule. Keep the total fixed over time.
- [x] Store belongings on move-out and carry them to the new home. Keep items that do not fit available in storage. Verify no loss or duplication on a failed move.
- [x] Audit each home layout for usable doors, clearance and distinct floor plans. Start with the Terrace House doorway divider and trees clipping through homes.
- [x] Add half-grid placement. Check snapping, collision, rotation and reloading in first-person and overhead build modes.
- [x] Expand the home catalog and organize it into browsable categories. Include carpets, standalone countertops and matching counter and sink combinations.

### Character creator and graphics

- [x] Add a scrollbar to face selection and keep character rotation and zoom usable while the color picker or another dialog is open.
- [x] Add hex color input to each picker. Keep the value and wheel synchronized and handle invalid input.
- [x] Apply primary and secondary clothing colors to distinct visible areas of the starting outfit. Check the saved look beyond the undershirt.
- [x] Stop the Vulkan + RTX launch path from opening an extra console. Verify the packaged launcher and shortcuts.
- [x] Trace the repeated “Force disabling DLSS-G” and “Enabling DLSS-G” warnings on viewport 1. Check whether frame generation is toggling during steady play and measure its effect on frame timing independently of the console.
- [x] Reproduce the disappearing Vulkan + DLSS choice. Keep renderer and upscaling labels consistent and retain supported settings across starts without toggling away and back.
- [x] Isolate ray-traced reflections appearing on walls and excessive table shine. Vary lighting and reflections independently at the same camera position.
- [x] Find and fix the flickering bar texture at close range and oblique angles.
- [x] Compare motion while walking with smooth mouse look at the same frame cap. Inspect movement timing, interpolation and temporal rendering for the reported blur.

### Pool, darts and pinball

- [x] Offer eight-ball and nine-ball rules. Use player names for turns and results in place of “Player 1” and “Player 2”.
- [x] Reduce excessive ball friction and smooth motion for players and observers. Test replaying shots locally from starting positions, angle and power, then reconciling the final positions. Check late joins and avoid streaming every frame.
- [x] Offer an agreed in-game wager before pool, darts or pinball begins. Handle declines, insufficient funds, disconnects and a single payout or refund per game.

### Launchers, sign-in and release communication

- [x] **Old server builds.** [Tested an upgrade](../tests/update-retention-server.test.mjs) after actual startup, including failed launch and recovery. [Log archives](WINDOWS_RELEASES.md) preserve server history outside retired builds. Running copies, unknown contents and user data remain protected.
- [x] Recheck sign-up and login with a current client and server, then with an older server. Require a character name only in the creator. Route players with no completed characters to creation and returning players to their roster. Show a clear update message for an incompatible server.

- [x] With every feature push, distinguish **client** changes from **server** changes. Report what has actually published and state separately whether players must reopen their launcher and whether the host must restart or update the server.

### Screenshot references

The ten originals are kept locally in `run/playtests/2026-12-19/`. The numbers follow the playtest submission.

| Capture | What to reproduce |
| --- | --- |
| 01 · Radio | The DOOR button sits beside LOW and MAP below the climate controls. Check the 21°C readout against the region too. |
| 02 · Clock-in | At Cypress Quay, **Choose your duty** shows Shop beside Service Standards for a bartender during off hours. |
| 03 · Wall | Faint rectangular shapes appear on plaster next to the sconce above a two-top. Compare wall and tabletop separately. |
| 04 · Bar seating | The counter reaches the seated guest's shoulders and intersects the menu and hands. Check reading, drinking and eating poses. |
| 05 · Console | The NVIDIA console alternates viewport 1 warnings at `dlss.cpp:518` and `streamline_context.cpp:239`. |
| 06 · Drink rail | Four gold circles span the full pickup area. Verify eight smaller targets remain easy to select. |
| 07 · Glass | Inspect the side window's upper edge, front pillar and mirror from inside the vehicle. |
| 08 · Header | Check the space between Cypress Quay and the bartender timer for XP progress. Keep the role, time and shortcuts readable. |
| 09 · Bar GIF | Track flicker across the grooves of the drainboard beneath the dispensers. |
| 10 · Map | The square grid obscures the angled streets and curved road underneath. Compare a real commute with the route shown. |

## Resumed backlog · December 17

- [x] Take first drinks by seat, split well and fountain work, preserve handoffs and credit only missing glasses.
- [x] Batch compatible NPC pours and deliveries. Reopen unfinished work when a runner leaves. Protect in-progress pours at another well. Pace new walk-ins when several tables have overdue drinks.
- [x] Flag low bottles at the well and put blocked recipes and required quantities first in office purchasing.
- [x] Preview access, fit, stock, price and upkeep in the builder. Show which dishes depend on low protein stock.
- [x] Add consent, turns, rematches and disconnect recovery to [online pool and darts](design/PARLOR.md).
- [x] Check a [300-connection crowd](performance/ROOM-CAPACITY.md), reduce repeated packet work and cache unchanged rooms. Compare [paced arrivals with 256 simultaneous guests](performance/SERVICE-CAPACITY.md).
- [x] Profile [disk-backed rooms](performance/ROOM-CAPACITY.md) under movement, ordering and reconnection. Split work across turns and measure delivery, input batches and cold arrivals independently.
- [x] Record isolated server delays at 40 ms, trace recent work, and separate crowded-room head turns from the room reads. Repeat the staff and order tests with real reconnects. See [timing results](performance/ROOM-CAPACITY.md#timing-the-last-few-stalls).
- [x] Check the next play log for delays outside restaurant ticks. The old 121.7 ms sample predates HTTP route counts. Use `npm run perf:hitches` to identify request bursts and isolate a repeatable case.
- [x] Run a sustained mixed-room soak with overlapping writes, employees arriving during service and a slow receiver. Compare pauses over 40 ms with the worst input, read, delivery and reconnect timings. Check how often concurrent writes force a room rebuild.
- [x] Show itemized food, shared starters, extra glasses, refusals and exact discounted shares on the terminal and handheld. Keep the same amounts through split payment.
- [x] Test substitutions and proactive refunds with a delivery en route. Preserve a guest’s original order time and never create a second charge.
- [x] Follow the [gameplay review](design/SYSTEMS_REVIEW.md) for kitchen transfers, early split requests and practice.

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
- [x] Escape closes the active view first. In ordinary play it opens the phone. **Utilities** holds Options, Support and the two exit choices. Confirm before leaving. Keep automated checks headless.

### Follow-up results

- [x] Replayed busy Chesapeake and Harbor Light visits. Fixed the bartender leaving a stool request stranded. See [order, mixing and delivery timings](performance/SERVICE-CAPACITY.md).
- [x] Compared repeat drinks, age eligibility, mixed-age parties, menu choices, stock and refunds in two 75-minute shifts. Kept the current second-round rate pending a larger sample.
- [x] Use [server-validated match outcomes](design/PARLOR.md) and local replay. Only spectators opening a machine subscribe. Recheck larger spectator groups before raising the current limits.
- Use headless fixtures and disposable saves. The district paths are a simplified version of the source roads. Check narrow turns and parking again if changing tile scale, street widths or the road generator.

## Earlier vehicle, home and graphics work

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
- [x] Exercise delayed and mixed-version clients, stale commands, lost focus and disconnects across fast settlement and payment boundaries.
- [x] Start the [server and client multithreading plan](performance/MULTITHREADING.md). Compare async compression with a small encoding worker pool against the latest 38.17 ms maximum. Then test independent room workers and CPU-only client work. Preserve receipts, privacy, nearby 60 Hz animation and the persistent world. Measure queue, transfer and database costs before expanding worker counts.
- **Deferred at Ryan’s request.** Measure sustained service on a dedicated host over the Internet. Simulate delayed connections, slow readers and dropped connections during payment. Check 99th-percentile click delays, backlog, storage and transfer over hours. The [local soak](performance/DEC20-SOAK.md) covers a shorter run with simulated latency.
- [x] Support one authenticated character per guest seat, table invitations and permissions, simultaneous orders, checks and disconnect recovery. Keep the live visitor limit until actual diner load and privacy tests pass.
- [x] **First use of outdoor materials.** [Measured 950 surfaces in 195 groups](performance/MULTITHREADING.md#first-use-of-outdoor-materials) at 3840 × 2160 on an RTX 5090. [Per-group results](performance/STREET-MATERIALS.csv) show no isolated interval above 16.67 ms. The separate initial viewport and sky draw measured 28.34 ms. A warm driver cache can affect subsequent measurements.

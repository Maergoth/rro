# Gameplay review and implementation queue

Updated December 20, 2026. The [playtest checklist](../POLISH.md#december-20-status) records what shipped and the remaining findings. The [release report](PLAYTEST-DEC20.md) gives reproduction details. Start at the [shift handoff](SHIFT_HANDOFF.md) for venue details, office controls and verification commands.

- [Front of house](FOH_AUDIT.md) covers host charts, escort, menu placement, spoken orders, notes, POS, checkbacks, handoffs and split checks.
- [Back of house](BOH_AUDIT.md) covers receiving, storage, prep, cooking, holding, bar equipment, dish flow, hygiene and waste.
- [Careers and businesses](CAREER_AUDIT.md) covers hiring, pay, training, gear, building, access and balance.
- [Bar service](BARTENDER.md) follows one order from ID check to pickup, delivery and settlement.
- [Performance](../performance/README.md) separates graphics work, receiving a snapshot, running the simulation and waiting for staff.

## What changed after the first review

| Observed problem | Change and evidence |
| --- | --- |
| Guests waited again after reading their menus during drink service. Finished plates lost priority to fresh work. | NPCs use the seating clock for the first order and prioritize physical handoffs. The [stress runner](../../tools/three/profile-flagship.mjs) reports time to first completion and oldest waiting work per stage. A ready guest still needs an available employee. |
| The dish crew made trips for tiny amounts of waste while dirty pans piled up. | [Coworker scheduling](../../apps/server/src/live-service.ts) lets waste accumulate during service, dispatches concurrent work sooner and lets idle bussers help. [Regression cases](../../tests/npc-pit-carry.test.mjs) cover working loads and bags. At 1,350 simulated seconds two unseeded runs had 78 versus 27 dirty pieces and 30 versus 74 stored. Both had 11 tables with food. This comparison covers two shifts. The latest separate rotating-camera run had 15 tables with food, 35 dirty pieces and 76 stored after 1,350 simulated seconds. It still had 107 waiting cook tasks and 34 waiting prep tasks. Those counts describe work items, not distinct parties. |
| A checked drink could lose its last ingredient, block the queue or remain attached to a disconnected employee. | The [bar](../../apps/server/src/bar-service.ts) protects other recipes when an employee overpours, skips recipes awaiting a shipment, reopens a released well, and remakes only undelivered glasses on an abandoned tray. [Tests](../../tests/bar-service.test.mjs) include two WebSockets contending for one well and two employees finishing one partial delivery. |
| A guest's extra glass changed everyone’s split equally. The checkback could invent requests. | [Seat shares](../../apps/server/src/pos-checks.ts) now assign bar extras to the actual guest and prorate discounts. [Checkbacks](../../apps/server/src/checkback.ts) use presence, served food and actual drink state. A quiet visit needs no supply task. |
| The business could advertise a job at a blocked well. A player could finish an entire shift mixing with no equipment offer. | Hiring, payroll controls and the crew roster use working access. Committed mixing and stock work count toward offers. The clock-out statement includes paid time by known duty rate, settled tips and the shared balance. |
| An ordinary cleanup update could cost a frame. | The client reuses dish parts, food meshes, can shells, clothing templates and activity props. Food ages through a masked colour change. The [hitch guide](../performance/DIAGNOSTICS.md) covers both ends of the connection. |

## December 17 follow-up

- [Per-seat orders](FOH_AUDIT.md) now reach the bar and drink station independently. The first check keeps the spoken request, entered choice, modifier, price, seat, original time and server handoff. An existing shared visit stays valid. In the nine-person test eight guests were served and only the missing wine was credited.
- [Restaurant equipment](CAREER_AUDIT.md) shows routes, working sides, fit, capacity, price and upkeep before purchase. Protein orders identify affected menu items. The office bar page lists waiting drinks, quantities and inbound stock.
- [Service measurements](../performance/SERVICE-CAPACITY.md) cover a café, a paced opening and 256 simultaneous arrivals. A full rail and a growing heat queue were the clearest bottlenecks in the forced fill. Coworkers combine compatible pours and trays. A sustained bar backlog across parties now slows new walk-ins.
- The terminal and handheld show each diner’s share alongside the itemized check. The refusal path preserves the actual quoted price even when two plates on a tray cost different amounts. Compare the [receipt tests](../../tests/order-refusals.test.mjs) and [split checks](FOH_AUDIT.md).
- [Online pool and darts](PARLOR.md) have turn handoff, consent, spectators, rematches and recovery on disconnect. [Crowd tests](../performance/ROOM-CAPACITY.md) measure simulation, publication, employee input and reconnect pauses separately.

## December 19 follow-up

- Walk to a table short of a drink to offer a wait, a replacement or a refund. The [bar checks](../../tests/bar-service.test.mjs) and [shared guest checks](../../tests/dining-visit.test.mjs) verify the waiting clock, stock and seat charges.
- [Side batches](../../tests/side-batches.test.mjs) reserve tracked produce when work starts. Recipes also use ordinary house supplies for untracked staples and shortfalls. A cook can pick up a finished batch at its original station, carry it to a free well or return it. Leaving the shift releases the pan at the source with its original age. Servings draw from the actual batch and the dish crew receives its empty pan once.
- The [dinner replays](../performance/SERVICE-CAPACITY.md) trace an authenticated guest and NPC coworkers in two large venues through payment. They exposed a bartender who could be assigned to a waiting visitor while still targeting the well.
- The [front-of-house audit](FOH_AUDIT.md) records the early split, partial handoff and seated practice changes.

## December 20 review

The [release report](PLAYTEST-DEC20.md) links the tests for the 624-rank progression system, meal bonuses, service handoffs, moving, phone privacy and multiplayer stakes. The Chesapeake replay in [service capacity](../performance/SERVICE-CAPACITY.md) now completes all 45 well drinks. The [mixed-room trial](../performance/DEC20-SOAK.md) cut 99th-percentile movement receipt time from 1,068 to 345 ms. Five of 15 measurement windows still crossed the 40 ms stall threshold.

Review the [open items](../POLISH.md#december-20-status) before reporting completion. The server cleanup check skipped folders containing normal logs. The service payout still includes empty positions when NPC coverage is off. The outdoor measurements cover a route, with individual material checks outstanding. Keep the Internet trial deferred.

## Further rehearsal work

These are separate acceptance scenarios. Automated component checks cover portions of them. They still need an end-to-end rehearsal before sign-off.

1. **Repeat the dinner rush with a disconnected runner.** Compare held, served and missing orders through payment and refunds. Include cross-section relief and a handoff after a disconnect. Keep player discretion and the existing physical trips.
2. **Connect the remaining business decisions.** Keep one shared player wallet and a distinct treasury for each business. Give late tip credits and hardship restrictions a visible reason in the existing account history. Preserve private staff access, owner-only tools, revocation and wage locks.
3. **Run a two-client rehearsal.** Use headless clients for automation. A host escorts a party, a server opens notes during speech, a bartender mixes while another employee runs the tray, a guest requests a remake or waiver, and a different employee closes the split. Stop the runner after one glass, reconnect, change the handheld subscription and rotate computer access. Compare the remaining tasks, printed total, discount, revenue, wages and tip against the ledger. Verify that wrong-side and through-wall actions never change state. The automated socket test covers a subset of this journey.

## Presentation and controls to check during that rehearsal

| System | What to look for |
| --- | --- |
| First-person controls and [notes](../../apps/client-godot/scripts/server_notepad.gd) | Test N during speech, a pour, checkout and order entry. Verify pointer capture returns, typed text survives and right-drag ink stays on its page. Check arrow selection, E and Escape. Keep feedback by the affected object and show a floor hint only on a missed interaction. |
| Guest cues, sound and social play | Follow actual menus, check presenters, glass level, staff trips and the [friend star](../../apps/client-godot/scripts/live_diners.gd). Test behind a partition and in a busy booth. Listen for [room sounds](../../apps/client-godot/scripts/room_foley.gd) across closed doors. Check that chat, voice and personal notes never appear in performance logs. |
| Kitchen and hygiene | Watch two active stations from the aisle. Visible heat, timers and darkening should stay attached to the right food. Compare a worn dish machine, a pan and a recently cleared plate. Verify handwashing after high-soil work and the exposure recorded at service. |
| Feedback and training | Keep detailed results in the existing report. Sit at an empty dining table to train. Run the three well drills and then rehearse pickup, guest delivery and closing with **Run a table**. Verify that standing frees the seat. |
| [Display](../../apps/client-godot/scripts/video_settings.gd) and performance | Measure a fixed view before testing upscaling. Compare application frame intervals against perceived smoothness separately. FSR2 and supported Streamline DLSS paths have different capabilities. Frame generation requires an available supported backend. Check restart and fallback on the installed build. The paired measurements used no frame generation. |

The earlier isolated Godot walkthrough reached 17 training activities, including beer and wine, mixed drinks and frozen drinks. For current counts use the [release evidence](PLAYTEST-DEC20.md#release-and-scope). Rerun the relevant checks when changing the service chain.

Keep player progress out of synthetic runs. Update the relevant review when a gap closes, with a failing case, fix, and measured outcome where available.

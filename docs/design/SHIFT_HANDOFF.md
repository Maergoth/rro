# December 20 handoff

This handoff records the December 20 release. For the current source and the next installed checks, see the [restart handoff](../NEXT_PATCH.md#december-31-restart-handoff) and [world plan](../WORLD_VISUAL_PLAN.md).

[Playtest checklist](../POLISH.md#december-20-status) · [Windows release and evidence](PLAYTEST-DEC20.md) · [Performance measurements](../performance/DEC20-SOAK.md) · [Server updates](../WINDOWS_RELEASES.md)

All 35 [Alpha 2 checks](../ALPHA_BACKLOG.md) passed on `develop`. Start integration with the [multiplayer dinner rush](../ALPHA_DINING.md), then follow the [remaining rehearsals](../ALPHA_ROADMAP.md#verification-on-develop) and [restore procedure](../WORLD_RECOVERY.md). Leave the Internet trial deferred. Keep automated checks headless with disposable accounts and local databases. Use existing captures unless a rendered test is explicitly requested.

Use this as the checkpoint when resuming work. Source files and tests are authoritative. Preserve saves, active shifts and player-edited floor plans. Do profiling with a disposable in-memory shift and a test Godot profile. The current server and renderer can run on the same PC.

## Where to start

1. **Open the [systems review](SYSTEMS_REVIEW.md).** The detailed audits cover [front of house](FOH_AUDIT.md), [kitchen, storage and cleaning](BOH_AUDIT.md) and [careers and ownership](CAREER_AUDIT.md). Treat the [playtest checklist](../POLISH.md) as the record of this pass. The reviews also include follow-up rehearsals.
2. **Check the busiest shift.** Find Work highlights large venues. The original Harbor Light Grill fixture in Baltimore D2 in the Mid-Atlantic has 256 seats, 22 burners and 29 staff slots. The fixed 1440p replay improved from 22.10 to 9.64 ms median. Use the [paired stress run](../performance/README.md) for live traffic and the [log guide](../performance/DIAGNOSTICS.md) after a Play.cmd session. Keep the original player save intact.
3. **Trace one whole party.** See [bar service](BARTENDER.md) for the well, table and office paths. Two WebSocket employees now cover contested claims, retries and disconnects in an automated test. The next manual check is a player shift with two game windows, a partially served tray, a replacement runner and the same open check. Verify the greeter receives the tip. In the [75-minute Chesapeake replay](../performance/SERVICE-CAPACITY.md), routing the bartender to the counter restored all 45 well deliveries. The second venue still had four glasses open at the cutoff.

## Current implementation and decisions

- **NPC seating.** Read the [dinner replay and capacity model](../playtests/NPC-SEATING.md). NPC hosts share a rolling 15-minute guest target. Apply the same forecast before automatic walk-ins reserve tables. Keep the player host's next party available and never interrupt an escort. Use `tests/npc-seating.test.mjs` and `tests/host-service.test.mjs` for coverage. Keep the full 256-guest load fixture separate from ordinary service.
- **Host lighting.** Standard, alternate and pro desks use a warm pendant when the owner hasn't placed a light overhead. In `artwork/3d/look_render.gd`, contact shadows must only darken the underlying color. Use the GPU scene `tools/three/check-host-light.gd` with staged art and rim lighting off to check for bright shadow trails and test the dimmed desk. Run `tools/three/check-ink.gd` to verify outlines separately.

- **Employer closures.** Settle active contracts and pending applications when an NPC venue fails. Release its parking and keep its job reviews. Older saves run the same repair on load. The work card explains the closure until the next job. In Baltimore, a new operator takes over the 256-seat hall when a district site is available. Chesapeake Supper Club is the first successor. The original and replacement businesses have separate records. Check `tests/employer-closure.test.mjs`, `tests/room-plans.test.mjs` and `tools/three/check-district-jobs.gd`.

- **Sections and tips.** Check the automatic seat balance against [the planner tests](../../tests/section-planner.test.mjs). Verify manual overrides, editing conflicts and a substituted worker on the office computer. The first greeting captures the tip and turn. Follow [the service tests](../../tests/server-tips.test.mjs) for quiet periods, coverage and handoff.
- **Host stand.** Section colors follow the assigned server across the stand, POS and office. Seating a party fills the circle. A cross marks a block. Any employee at the stand can mark one physical table for the shift, including an occupied table or one in a joined group. NPC hosts reroute until they start escorting. Players can still choose a marked table. Check [the shared state tests](../../tests/table-blocks.test.mjs) and run `node tools/three/host-floor-fixture.mjs --harbor` for the 50-table view.
- **Greetings.** Hover or use the arrows to preview the guest’s face. Submit two distinct lines together. A pair of smiles or frowns changes satisfaction by four points either way. A mixed pair is neutral. The server keeps the impression across a handoff. Check `tools/three/conversation-fixture.mjs` and `tools/three/check-guest-reaction.gd` for order transitions and a guest still reading.
- **Light and weather.** The shift snapshot supplies simulated regional weather, local sunrise and sunset. Use `tools/three/check-weather.gd` with an isolated Harbor Light fixture to compare the same windows at dawn, noon, dusk and night, then check rain and the dimmer. Use `tools/three/check-prints.gd` to check the 16 framed prints.
- **Indoor light.** With local lights enabled, the dimmer uses ambient energies of 0.03, 0.072 and 0.16. Direct fixture strength stays at 54%, 76% and 100% respectively. [Ultra shadows](../../apps/client-godot/scripts/restaurant_shadows.gd) keep one fixed lamp and track up to three more under both Ultra presets. Compare the dark plaster between Harbor Light’s bar sconces, the tabletop under a pendant and the windows at noon. Low lighting has a separate fill for visibility without fixture lights.

- **Dining rooms.** The two finishes of F004 now have a continuous six-seat top. Round and square sets cover 2–8 seats. The server registers footprints and service positions in `dining-tables.ts`. Client seating, floor plans and icons use `dining_tables.gd`. Stock NPC halls exchange pairs of banquettes between shifts, preserving table IDs, wear and total capacity. Leave edited and owner layouts alone.
- **Walking past tables.** The six- to eight-seat sets retain their placement footprint. Movement checks the tabletop and chair groups separately. Keep client prediction and server collision in sync with `tools/three/check-walk-playback.gd` and `tests/room-plans.test.mjs`.
- **Ordering.** Stock NPC menus have 7–16 mains. Owner menus accept 1–18 distinct entrées. A diner speaks and submits their entrée and side together. The order pad reports `eyeContactMs` for the original line. The server bounds it by elapsed speech and applies up to 10% to that action, capped at 100. Deferred entry preserves the original speaker's bonus. The office computer stays separate from POS functions.

To verify seating after rebuilding or changing furniture, run these from the repository root with the Godot console executable in `$env:GODOT`. The geometry check samples the actual tabletop triangles under each place setting in both finishes. The room tests cover reachability, rotations, upgraded equipment and existing saves.

```powershell
npm.cmd run build:server
node --test tests/room-plans.test.mjs tests/owner-equipment.test.mjs tests/house-entrees.test.mjs tests/order-attention.test.mjs tests/floor-access.test.mjs
& $env:GODOT --headless --path apps/client-godot --script (Resolve-Path tools/three/check-dining-tables.gd).Path
```

| Area | In the build | Follow-up |
| --- | --- | --- |
| Venue design | The flagship has 220 main seats and 36 in a private room, two drink stations, a separate office, dish room and janitor closet. Four stalls and two sinks serve its guests. Its walk-in is 12 × 9 half-metre cells. | Walk receiving → storage → prep → heat → pass and return used dishes without crossing the hot line. Observe the host queue and a rush of restroom trips. Test after closing and reopening an old save. |
| Storage and prep | The large room and shelf display follow the venue and inventory. Drawers keep their own limits. Refrigerated prep counters support prep, ovens run timed side batches, and timers belong to equipped stations. | Physical shelf volume does not impose a new purchase cap. Decide how to handle an incoming order that exceeds reserve space before implementing one. Check older owned floor plans with only one walk-in. |
| Taking orders | Press N to take notes. A fixed POS uses the floor plan and party history. Tableside sending requires a paid handheld plan. Deferred orders continue through all seats and wait for entry. The greeter keeps the tip. | Rotate servers after taking notes. Test add-ons, joined tables, retries, another employee's refill and a guest leaving before production. A remake must not bill twice. |
| Checks | The POS lists a meal cover and item supplements. Printing is an in-game receipt. One 5%, 10% or 20% discount can add 2, 4 or 8 happiness up to the cap and reduce restaurant receipts. A changed total requires reprinting. | Reconcile outstanding credits, print, split and settlement against the ledger. Test fully refunded and mixed NPC/player parties. |
| Drinks and friends | Redo clears the entire current drink before Keep. Time still passes. A friend has a faint, depth-tested gold star. | Inspect stars across walls, adjacent booths and glasses. Check Redo after the final bottle, a partial tray and reconnect. |
| Finances | One shared account balance, separate restaurant treasury. Hourly wages pay at clock-out. Twelve broke weeks apply account penalties without automatic character deletion. | Keep owner controls and staff permissions separate from account spending. Watch for negative treasury effects after discounts and recurring costs. |

The room pass applies [The Food Corridor's guide](https://www.thefoodcorridor.com/toolkit-guide/facility-design-and-equipment/) to customer traffic, throughput, the amount of cold storage, and separation of food from dirty returns and chemicals. Check [venue rooms](../../apps/server/src/venue-rooms.ts), [facilities](../../apps/server/src/facilities.ts) and [room tests](../../tests/room-plans.test.mjs) before moving doors. Rebuild stock plans between shifts. Never regenerate a player's custom room as a side effect of loading a shift.

## Company computer

At work, staff need a reachable office desk or manager console. Fixed and handheld POS devices handle guest service only. Owners can also open Computer in the restaurant studio. Keep frequent actions a single level below Overview. Keep full editors for detailed catalogues.

| Page | Purpose |
| --- | --- |
| Overview | Treasury, last seven settled days, guest feedback, capacity, sanitation, upkeep, debt, repairs, orders and buyout estimate |
| Ledger | Recent restaurant transactions and financing |
| Crew and Calendar | Role wages, NPC cover, weekly opening days and exceptions. Existing shift rates stay fixed. |
| Orders | Food and prep, menu and prices, supplier catalogue, vehicles and handheld POS. Initial tuning is $1,200 including the first month, then $24 monthly. Expiry leaves fixed terminals usable. |
| Bar | Order replacement bottles, edit extra drink prices and availability. Primary drink prices follow the main menu. |
| Equipment | Locate by station and grid position, inspect condition, repair or upgrade an installed item. Keep floor placement in the builder. |
| Deliveries | Send an available vehicle on a valid route, track its return, collect once. Distinguish fleet revenue from incoming stock shipments. |
| Advertising | Set one monthly budget for a player-owned venue. The owner and an on-duty Manager with Purchasing access can save. Other Managers can read the current plan after unlocking. Confirm the treasury cost before increasing it. |
| Access | Owner sets one shared staff password per business and copies it to share privately. Enable purchases, equipment and dispatch separately. Staff unlock for 20 minutes at the computer. Changing a password or grants revokes prior sessions. NPC companies are read-only. |

Access belongs on the server. Never log passwords or put them in snapshots. Test clock-out, switching characters, walking away, password rotation, insufficient funds and two workers buying the last offer. Use [company-computer.ts](../../apps/server/src/company-computer.ts), [company_computer.gd](../../apps/client-godot/scripts/company_computer.gd), [supplier](../../apps/server/src/supplier.ts) and [POS checks](../../apps/server/src/pos-checks.ts). A future staff directory or individual access keys should preserve the current revocation rules.

## Verification after a context change

- Run `npm run verify` for the full gate. For focused work, compile with `npm run build:server`. Test with `node --test --test-concurrency=2 tests/*.test.mjs` under a disposable TEMP directory. Include the local guest voice bank when installed.
- Set GODOT to the Godot 4.4.1 console executable. Use isolated APPDATA and LOCALAPPDATA. Run `node tools/validate-godot-project.mjs` and the `computer`, `host-floor`, `drink-tray`, `stove` and `menu` scripts as `node tools/three/<name>-fixture.mjs`. Check logs for script errors even on exit code zero.
- Exercise the in-world stove with the stove fixture. Run `node tools/three/pan-fixture.mjs --shared` for two cooks, six full burners, handoff and retained heat.
- Use the [Windows playtest launchers](../WINDOWS_RELEASES.md) for the published game. `Play.cmd` creates a local source session. Keep the running world intact during profiling.

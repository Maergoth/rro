# Front of house playthrough and next steps

Scope includes the host stand, table conversation, notes, POS, handoff, service, payment and practice. This audit combines a code review, scripted Godot interactions and isolated server shifts. It does not establish pacing or frame times for a full human shift. See [Bartender and table service](BARTENDER.md) for well controls, purchasing and server rules.

## Walkthrough for the next playtest

1. **Host.** At Harbor Light Grill, try a small party and then a party needing joined tables. Click a table on the chart. Click again to cycle overlapping groups and confirm the group from the list. Walk the party over. Compare placing menus at each occupied place setting with piling them up before anyone sits. Return to the stand and check section colors and **Empty**, **Sat** and **Blocked**. An NPC must skip a blocked table. A human can choose to seat it.
2. **Server without a tablet.** Greet, take an immediate drink order and compare a menu-curious party that needs more time. The portrait reaction describes the earlier greeting. Asking for a repeat costs 2 satisfaction. For alcohol, check the party's IDs before taking notes. Open notes with N, record seats and modifiers, go to the POS, select the table and send the order. Compare the charge with the spoken request. A mistaken drink selection currently prompts a correction and bills the intended drink.
3. **Server with a tablet.** Repeat at a venue with active handheld service. Try interrupting an order and returning to it. The interrupted order costs 4 satisfaction. The greeter keeps the table tip even if another employee runs the tray.
4. **Second round.** Have an NPC start a table. During the meal, select it on the POS and open Bar round. Choose a seat, check ID for alcohol and send. Confirm the seat shows its pending drink and the receipt reflects the order. A second order at that seat must wait for delivery. Test an underage seat, the two-drink limit, a frozen nonalcoholic alternative and a depleted ingredient. After service, verify one charge and the original order time.
5. **Bartender.** Compare a single pour, a multi-ingredient drink and a frozen drink. Release too early, then overpour a spirit. Inspect the rejected measure before using Redo. Fill all eight pickup positions. Select four glasses from the runner’s side, deliver and return for the rest. Check the paper before and after the last pickup. Try a second employee taking over after a released claim. Confirm restocking consumes reserve and a rejected attempt consumes only time.
6. **Close.** Print, discount and recheck the amount. Order an extra drink on a still-open check, then verify that the old printout needs replacing. When the guests request a split, move the boundary across the seat with the extra drink. Its charge should move to the other check. Complete payment and confirm the bar tab is unavailable. Compare the paid total, discount and individual additions against the receipt.
7. **Training.** At an empty dining table, sit with **E** and open training with **T**. Run all three bar drills from Bartender or Manager practice. Fail a blend, redo it, pass and close the drill. Stand with **E**. Confirm the table opens for seating. Check that the exercise changed no live ticket, reserve, check or guest. The threshold is 85 points. Rested XP is awarded at most once per shift and the bank caps at 1,000.

## Fixes in this pass

- **Host charts.** Dense chart clicks use the nearest table center. Repeated clicks cycle joins. The stand and POS keep the static floor drawing while the highlight moves. This removes repeated drawing work during hover. Measure it in a crowded shift before assigning an FPS gain.
- **Order clarity.** The earlier greeting reaction has a specific label. The portrait and interruption controls show their satisfaction costs. A party ID check works with notes and direct submission. Failure leaves the check available for another attempt.
- **First drinks.** A server hears each new NPC diner’s choice. The party can include coffee, wine and a shake. A mixed-age party keeps nonalcoholic choices for younger guests. The well and drink station can work in parallel. Refills repeat the right diner’s drink, and a refusal removes that seat’s charge. [Joined-table checks](../../tests/bar-pos.test.mjs) trace nine people through order entry, pickup and reprinting.
- **POS.** A greeted table can accept a bar round during the meal, even when its first server left no itemized history. The round and seat survive refreshes. Pending glasses show their stage. The POS shows sold-out options as disabled. The server checks again on submission and subtracts queued and in-progress measures from loaded bottles and reserves once. Kept drinks have already consumed their stock.
- **Split checks.** Use **By seat** on an itemized terminal or handheld check to preview the exact amount due at each seat. **Items** restores the receipt. Single-seat meals, first drinks and extra glasses follow their diner. The cover, table appetizer and legacy group quantities divide evenly. A refused main removes its own quoted supplement and that guest’s cover. The diner still pays for shared food and other delivered items. House credits and discounts apply proportionally, with leftover pennies going to the largest fractional shares. A changed total invalidates the printout. The [mixed tray test](../../tests/order-refusals.test.mjs) checks the waiver, shared appetizer, stale print, discount and payment amounts.
- **Practice.** Training uses the same well, recipe timing, blend, garnish and scoring as live mixing. Practice results stay visible. A failed attempt can be redone without reserving a real glass.
- **Bar well.** A full pickup rail blocks further claims. Selecting a ticket with a short bottle opens the stock page at the missing ingredient. Automatic continuation skips blocked orders. If another well empties a bottle while you mix, the current glass remains on the mat while you restock.
- **Two-bite check.** On arrival the server records the seated guests, actual plate choices and remaining drink levels. Requests prioritize the lowest nonalcoholic glasses at or below half. A pending refill or another bar round rules out a water request for that seat. Finger foods can prompt napkins and greens a fork. No guest speaks while away from the table. A quiet visit lets the server continue with no supply task. The request stays fixed while the server answers. A side glass of water does not refill a paid drink.

### December 19 checks

- [A requested split](../../tests/bar-pos.test.mjs) starts at greeting. Its seat boundaries persist through close. Discounts and voids recompute the displayed amounts.
- [Shortage handling](../../tests/bar-service.test.mjs) keeps the original guest, price and clock. If stock arrives before a substitution, the original order stands. [Shared tables](../../tests/dining-visit.test.mjs) refund only the affected seat.
- [Handoff checks](../../tools/three/check-service-actions.gd) project a root beer order from eight angles around a booth joined to a two-top. The same test checks the disappearing cut guide and interrupted handwashing. [Partial delivery](../../tests/floor-access.test.mjs) tests both sides of the one-minute grace period, interruptions and duplicate clicks.
- Seated training includes a pickup, seat delivery and closing sequence. The three well drills still run independently of the physical tray exercise.

## Follow-up ideas outside the December 20 checklist

| Priority | Observation | Implementation and acceptance test |
| --- | --- | --- |
| 1 | A drink entered incorrectly is automatically corrected. A worker can select the wrong destination. These mistakes have different consequences. | Show the correction and let the server fix the line before sending. In `order_pad.gd` keep the speaker's requested line and the server's draft separate. Test correction, cancellation, a wrong table and notes re-entry without revealing the right table in the conversation. |
| 2 | A two-bite visit infers the need for spare utensils from the actual meal. The extra supplies and side water have no persistent table props. | Track napkin use and dropped cutlery per place setting before introducing more requests. Show a side glass without replacing the original drink. Check clearing, a returning guest and a table with no needs. |
| 2 | The host practice exercise does not rehearse the full escort and placement sequence. Mixing and tray practice are individual exercises. A full run from the POS to the guest would connect them. | Add one isolated visit to `practice.ts` and `practice.gd` that reuses live interaction controls. Exercise a host escort, server with notes, ID check, frozen drink, pickup and correct seat. Show one actionable reason after a failed step. |
| 2 | A crowded chart remains difficult at small resolutions. The live host escort chart and stand use different drawing paths. | Share geometry and hit testing between `host_escort.gd` and `host_floor.gd`. Test the 256-seat venue at 1280×720 with keyboard and mouse. Add pan or focused zoom only if labels still overlap. |
| 3 | Restocking moves measured stock through a button. Ice and garnish have no separate inventory. Patrons can sit at modular counter seats. | Start with a physical bottle pickup from the reserve rack. Test interruption, dropped bottles and nearby staff. Plan direct bar tabs and tips separately before changing payroll. |

The current per-item refusal threshold is 30 minutes in `order-refusals.ts`. The suggested 40-minute window for a guest who has received no food is a separate balance decision. Test a delayed individual course and a wholly unserved guest before changing either rule.

## Repeatable checks

Use a disposable Godot user profile. Run from the repository root with Godot 4.4 available as `$env:GODOT`. Fixtures use isolated accounts. No production login or progress reset is needed.

```powershell
node node_modules/typescript/bin/tsc -p apps/server/tsconfig.json
node --test --test-concurrency=2 tests/bar-pos.test.mjs tests/bar-service.test.mjs tests/floor-access.test.mjs tests/practice.test.mjs tests/order-refusals.test.mjs tests/bartender.test.mjs
node --test --test-concurrency=2 tests/host-service.test.mjs tests/table-checkin.test.mjs tests/server-tips.test.mjs tests/menu.test.mjs tests/dining-visit.test.mjs tests/recook-flow.test.mjs
node --test --test-concurrency=2 tests/served-meals.test.mjs tests/restaurant-servings.test.mjs tests/visual-tasks.test.mjs tests/reorders.test.mjs
node tools/validate-godot-project.mjs
& $env:GODOT --headless --path apps/client-godot --script ../../tools/three/check-bar-work.gd
& $env:GODOT --headless --path apps/client-godot --script ../../tools/three/check-order-entry.gd
& $env:GODOT --headless --path apps/client-godot --script ../../tools/three/check-service-actions.gd
node tools/three/host-floor-fixture.mjs
node tools/three/stove-fixture.mjs --host
```

Still needed in a two-client shift are a terminal and handheld racing for the last glass, a runner disconnect during a partial tray, an expiring handheld subscription while editing and a guest departure with a claimed drink. Verify the final checks, ticket release and stock ledger together.

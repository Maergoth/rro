# Bartender and table service

Install a working well, then attach single or paired bar seats. Keep the aisle on each side clear for staff and guests. The host can seat each stool separately or join adjacent seats. Each working well adds a bartender slot at a player property. NPC venues can also hire and schedule bartenders. The nearest bartender covers their own counter section outside the regular table rotation. Other employees can cover with their own training. The greeter keeps the table tip. See [bar seating and earnings tests](../../tests/bar-service.test.mjs).

**Payroll.** The owner sets the bartender share in Payroll. It defaults to 5% of eligible bar sales after discounts and refunds. Earnings follow the glasses each worker made and appear separately from hourly pay and server tips. Serving another character on your account does not earn you a commission.

## A round during a shift

1. **Order at the table.** Listen for one drink per seat on new NPC visits. In a mixed-age group, eligible adults can order alcohol while younger guests choose soft drinks. A round already in progress on an older save keeps its original choice. Check IDs when prompted before taking notes or sending an alcoholic round. With an active handheld subscription, enter it there. Otherwise take notes with N, walk to the POS, select the table and send the order. Mixed drinks without alcohol go to a working bar when available. Ordinary soft drinks stay at the drink station. Servers can take additional drink requests with a course.
2. **Order another glass.** Open an active check at the terminal or on an enabled handheld, pick a seat and check ID for alcohol. The in-game house policy is 21+ and two alcoholic drinks per seat per visit. Pending orders count toward that limit. An occupied seat shows its current order. Offer a shake after cutoff. Alcohol has no free automatic top-up. For regular refills, **Check on guests & refills** gathers everyone present who wants another nonalcoholic drink and whose glass is at most half full. The same seats cannot be requested again while the order is outstanding.
3. **Mix at the well.** A new ticket sounds the printer. Click it for open orders. The paper previews up to four lines. Upgraded wells also have a display. Choose a ticket on the bottle side, left-click a bottle, aim at the glass or blender, then hold right click to pour. Release to stop. Left click again to put an unused bottle back. Follow the recipe in order, blend frozen drinks and add the garnish. Redo starts over. Each well allows one active bartender. Leaving releases the claim. A stale claim reopens after two minutes.

   **Hand off the drink.** Drag the glass and its ticket to the drink pass in either order. The ticket moves from the printer to one of eight pickup spots with its glass. The printer clears when the last open order leaves. For a guest seated at this counter, drag the glass straight to the marked guest instead. This works even with a full pass. The server checks the seat and deducts stock once when it accepts either handoff.
4. **Run the tray.** Approach the opposite side. Select the glasses for this trip. Two runners can share a round. The rail holds eight glasses, so you can take four and come back for the other four. The first saved handoff starts the round’s [60-second grace period](../ACTIVITIES.md#follow-an-order-to-the-pass). Each line retains its original price and clock through a remake. A guest who passes the glass across the table completes the handoff. A rejected glass stays on your tray. A spill or discard requires another pour. The first round advances service only after the last glass. Additional rounds stay on the existing check.
5. **Close out.** First drinks use the menu and price in effect when the guests arrived. Their seats appear on the check, including any refunded line. Extra glasses are individual lines, billable once on delivery. They invalidate a printed total. A split assigns each extra glass to the guest who ordered it. Only undelivered items expire, and each affected seat contributes zero satisfaction. Closing frees unserved pickup spots. Use the POS for viewing, printing or discounting a check.

**Working with coworkers.** An NPC bartender can prepare up to a litre of a matching recipe on one ticket. Stock, free pickup spots and the glasses on a human bartender’s mat limit the batch. Runners collect up to four glasses for one table at the same well. Every glass keeps its seat, recipe and original clock. If a runner disappears, the well reopens any undelivered orders that still belong to the table.

## What the business supplies

The company computer’s **Bar** page appears with an installed well. Order reserve units, toggle additional drinks and set prices. Primary drinks follow the main menu. The venue shares a back bar across its wells. Each product begins with one open unit and two in reserve, once per business. Working stock holds two units. Reserve holds twelve. Purchase costs come out of the restaurant treasury immediately, with one minute to delivery. Load replacement bottles at the well. NPC venues can replenish their own supplies.

The order display flags **Load**, **En route** and **Out**. Select the affected ticket to find the ingredient. At the office, **Bar → Stock** puts shortages first. The row lists affected drinks and the shortfall after reserve stock. The highlighted purchase covers outstanding demand after deliveries, up to the rack limit. An incoming delivery must arrive before another order for the same product. A drink on the pickup rail has already used its ingredients.

| Service | Current recipes |
| --- | --- |
| Beer and wine | Lager, amber ale, red and white wine |
| Cocktails | Rum and cola, bellini, sunset, citrus sour and ginger mule |
| Frozen | Island punch with alcohol, vanilla, chocolate, berry and banana shakes without alcohol |

The server records measured milliseconds per ingredient, converts to ml using that dispenser’s rate, checks elapsed time and judges blend time and garnish. A pour outside the allowed range must be retried. The well also asks for a redo if an overpour would take another glass’s last reserved measure. Serving quality combines mixing and delivery. Handling glasses affects hygiene. For drills, sit at an empty dining table with **E** and press **T**. Bartender and Manager training use the same drink controls with no live order, bottle debit or bill. Stand with **E** to release the table. Main-menu drink slots without working bar equipment use ordinary alternatives until equipment returns.

## Code and checks

- [Inventory and scoring](../../apps/server/src/bar-stock.ts), [orders, staffing and handoff](../../apps/server/src/bar-service.ts), [physical access](../../apps/server/src/bar-access.ts), [POS accounting](../../apps/server/src/pos-checks.ts) and [expiry](../../apps/server/src/order-refusals.ts).
- [Well controls](../../apps/client-godot/scripts/bar_work.gd), [order entry](../../apps/client-godot/scripts/pos_orders.gd) and [office](../../apps/client-godot/scripts/company_computer.gd).
- After compiling, run `node --test tests/bar*.test.mjs`. Run the Godot console under a disposable profile with `--headless --path apps/client-godot --script ../../tools/three/check-bar-work.gd`, then run `node tools/three/computer-fixture.mjs` with GODOT set. Keep the employee’s own save out of these tests.

## Checks and scope

In the [75-minute service replays](../performance/SERVICE-CAPACITY.md), Chesapeake completed all 45 well glasses after the bartender route fix. Harbor Light completed 46 of 50 with four still open at cutoff. Neither replay recorded a refunded party. These are single seeded shifts.

- [Two real sockets](../../tests/bar-service.test.mjs) exercise exclusive claims, disconnect before Keep, duplicate Keep and loss of a carried tray. The old tray expires. Unserved seats return to the queue with their original bill and order clock. An incoming shipment can delay a recipe without blocking other drinks. A second automated case hands the last glass to a replacement server after a mid-round disconnect. Still test the same scenario in an interactive playtest and a tablet expiring between ordering and sending.
- [Mixed first rounds](../../tests/bar-pos.test.mjs) cover joined tables, IDs, corrections, split shares and refunds. For a waiting drink blocked by a shortage, walk to the table and offer a wait, a same-price nonalcoholic alternative or a cancellation. The [shipment tests](../../tests/bar-service.test.mjs) verify that a delivery reaching stock before the swap preserves the original order.
- The current well draws from a shared reserve. A physical trip to a bottle rack, open tabs and separate glass shapes in the dish pit remain design work.
- Tune the house policy, grace period for NPC cover, stock bundle sizes and blend timing against actual shifts. These are game balance values.

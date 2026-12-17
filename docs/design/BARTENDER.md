# Bartender and table service

The first playable version serves the dining room. Harbor Light Grill in Baltimore D2 is the 256-seat test venue. Look for a bar in Find Work. The bartender role includes hourly pay, training, gear, skills and a shift slot at each working well. Other employees can cover with their own stats and training. The greeter keeps the table tip.

## A round during a shift

1. **Order at the table.** A party shares its first drink choice. A mixed-age party chooses a nonalcoholic round. Check IDs when prompted before taking notes or sending an alcoholic round. With an active handheld subscription, enter it there. Otherwise take notes with N, walk to the POS, select the table and send the order. Ordinary soft drinks go to the drink station.
2. **Order another glass.** Open an active check at the terminal or on an enabled handheld, pick a seat and check ID for alcohol. The in-game house policy is 21+ and two alcoholic drinks per seat per visit. Pending orders count toward that limit. An occupied seat shows its current order. Offer a shake after cutoff. Alcohol has no free automatic top-up.
3. **Mix at the well.** Work on the bottle side. Pick a ticket, measure ingredients in sequence, blend frozen recipes and finish the garnish. Redo starts the glass again and costs time. Keep commits the measured volumes once and places a glass on one of four pickup spots. Each well allows one active bartender. Leaving a pour releases it, and a stale claim reopens after two minutes.
4. **Run the tray.** Approach the opposite side. Collect compatible glasses, balance the tray and bring it to the right seat. Each line retains its original price and clock through a remake. A wrong guest, spill or discarded glass needs a fresh pour. The first round advances service only after the last glass. Additional rounds stay on the existing check.
5. **Close out.** The original order goes through existing menu pricing. Extra glasses are individual lines, billable once on delivery. They invalidate a printed total. A split assigns each extra glass to the guest who ordered it. Only undelivered items expire, and each affected seat contributes zero satisfaction. Closing frees unserved pickup spots. Use the POS for viewing, printing or discounting a check.

## What the business supplies

The company computer’s **Bar** page appears with an installed well. Order reserve units, toggle additional drinks and set prices. Primary drinks follow the main menu. The venue shares a back bar across its wells. Each product begins with one open unit and two in reserve, once per business. Working stock holds two units. Reserve holds twelve. Purchase costs come out of the restaurant treasury immediately, with one minute to delivery. Load replacement bottles at the well. NPC venues can replenish their own supplies.

| Service | Current recipes |
| --- | --- |
| Beer and wine | Lager, amber ale, red and white wine |
| Cocktails | Rum and cola, bellini, sunset, citrus sour and ginger mule |
| Frozen | Island punch with alcohol, vanilla, chocolate, berry and banana shakes without alcohol |

The server records measured milliseconds per ingredient, converts to ml using that dispenser’s rate, checks elapsed time and judges blend time and garnish. A pour outside the allowed range must be retried. The well also asks for a redo if an overpour would take another glass’s last reserved measure. Serving quality combines mixing and delivery. Handling glasses affects hygiene. Training uses the same drink controls with no live order, bottle debit or bill. Main-menu drink slots without working bar equipment use ordinary alternatives until equipment returns.

## Code and checks

- [Inventory and scoring](../../apps/server/src/bar-stock.ts), [orders, staffing and handoff](../../apps/server/src/bar-service.ts), [physical access](../../apps/server/src/bar-access.ts), [POS accounting](../../apps/server/src/pos-checks.ts) and [expiry](../../apps/server/src/order-refusals.ts).
- [Well controls](../../apps/client-godot/scripts/bar_work.gd), [order entry](../../apps/client-godot/scripts/pos_orders.gd) and [office](../../apps/client-godot/scripts/company_computer.gd).
- After compiling, run `node --test tests/bar*.test.mjs`. Run the Godot console under a disposable profile with `--headless --path apps/client-godot --script ../../tools/three/check-bar-work.gd`, then run `node tools/three/computer-fixture.mjs` with GODOT set. Keep the employee’s own save out of these tests.

## Next checks and remaining design gaps

- [Two real sockets](../../tests/bar-service.test.mjs) exercise exclusive claims, disconnect before Keep, duplicate Keep and loss of a carried tray. The old tray expires. Unserved seats return to the queue with their original bill and order clock. An incoming shipment can delay a recipe without blocking other drinks. A second automated case hands the last glass to a replacement server after a mid-round disconnect. Still test the same scenario in two game windows and a tablet expiring between ordering and sending.
- The first spoken drink is still a party selection. Move it to independent choices by seat so one diner can order tea while another chooses wine. Preserve the order conversation, actual bill, kitchen routing, ID checks and original tip owner.
- The current well draws from a shared reserve. A physical trip to a bottle rack, direct bar seating, open tabs, separate glass shapes in dish, guest requests to reorder, and split tips between bar and table staff remain design work. Keep hourly pay separate from any future tip-sharing rule.
- Tune the house policy, grace period for NPC cover, stock bundle sizes and blend timing against actual shifts. These are game balance values.

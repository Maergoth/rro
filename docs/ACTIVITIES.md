# Live activities and shift cleanup

## Play a table

The [quiet floor](../artwork/review/career-first-person.png) opens with the ticket list hidden. Press **V** to switch views, use **WASD** to walk and **E** or **F** to interact. **Tab** toggles tickets. **N** opens private handwritten notes. **C** shows your character, [profession](../artwork/review/duty-profession.png) and performance. Reading a sheet never pauses cooking or guest waits.

[Choose one of nine seats](../apps/server/src/crew.ts). Host / Busser, Server and Cook each have two. Chef, Dishwasher and Manager each have one. A working owner takes a regular seat, keeps the property controls and earns XP from the same tickets as the rest of the crew. The title grants no separate actions or XP.

The [turnover board](../artwork/review/career-host-turnover.png) reflects what the Server left on the table. Clear remaining plates to the tub, then wipe each place. Lay a runner for a spotless party. An unfinished reset at closing cannot erase the tip and review from a paid check with no requests outstanding. Unfinished work earns no automatic credit.

Follow the table number through arrival, greeting, drinks, optional appetizer, main order, prep, cooking, plating, delivery, check-in, optional dessert, payment and reset. Greet within two minutes. Take refills while guests eat. Both the main and repeat order chains carry `handoff` in the snapshot and final acknowledgment. A server finishing an order sees **Cook next**. A chef finishing plating sees **Server next**. A standalone PvP challenge, cleanup ticket or practice round has no handoff.

Use `party.order.mains` for the menu offered on arrival, `main` for the selected meal and `quantity` for the number of plates the kitchen must produce. Individual diners choose one item at a time. The server groups matching dishes for different seats. A pair creates two heat-control tickets. The first completed plate shows **Other plate pending** until the second is ready. Both cooks feed one plating ticket. Reset posts the review only after all extra requests finish. If one is outstanding, the reset shows **Guest request pending** and the party stays in `servicePhase = "last-request"`. Finishing the last request then releases the table and posts exactly one review.

**Visit cap.** Measure one real hour from admission for all parties, including visiting players. Reorders and reconnects leave that deadline intact. Clear unfinished work, claims and pans on departure. Preserve already paid results once and leave unpaid work as a walkout. Return the physical table through turnover.

Live work comes from arrivals, orders, repeat requests, incidents, actual cleanup and equipment faults. An empty queue can stay empty. The rehearsal fixture alone rotates filler work. Select a ticket to preview its game. Press **Start activity** for your station, **Start cover** to help another station or **Resume** for a ticket you already hold. Finish the ticket’s one to three steps or use **Return ticket** or Esc to hand off the remaining work. Your score uses your training for the task’s role and includes a coverage penalty when your assigned role differs. A server can stay at dish to clear a rush, but a trained dishwasher can usually clear a larger batch.

## The table and the plate

Read the course target on the ticket. A starter gets eight minutes from accepting its order. After serving the starter, return for the main order. Accepting the main starts a fresh 15-minute target, even if the table waited before ordering. Each added order gets its own clock. The wait for someone to take that order is separate.

| Course | Aim to serve by | No wait loss through | Wait loss accelerates after |
| --- | ---: | ---: | ---: |
| Grilled tomato starter | 8:00 | 9:00 | 16:00 |
| Burger or steak main | 15:00 | 16:30 | 30:00 |

These are real minutes and seconds. Serve earlier when the food is ready. Each course gets the longer of one minute or 10% extra. A 30-second target would allow 1:30. The targets leave room to manage several orders on the [same grill](../artwork/review/career-recipe-target-duo.png). Keep the grace calculation off the live ticket.

The [pass](../artwork/review/career-pass-progress.png) shows ready count, oldest age and average quality lost on ready plates. Hover for individual losses. The clock starts as each plate comes off heat. Plating and carrying the tray count. A guest can be unhappy about a fresh meal that took too long or a stale plate served well before the target.

- **Quality.** Twelve seconds are free. Over the next quarter of its intended cooking time, capped at 150 seconds, it loses up to 30 points. Use the actual cut, requested finish and heat stages. Average the losses at delivery, halve that average and round up for the food penalty. Keep the employee’s execution score intact. Preserve the old double-duration curve for saved plates with under 30 seconds of heat.
- **Return.** Combine workmanship, intended heat time and private standards. At 50 standards and 85 quality or higher a 480-second burger can be returned after 252 seconds on the pass. The strictest guests may reject it much earlier. Friends skip returns. See [plate timing](../apps/server/src/plate-timing.ts).
- **Replacement.** Keep the diner, bill and promised delivery time. Re-prep only affected portions. A replacement consumes its own available stock and starts a new lamp clock. Protect promised portions. If stock is gone or the replacement is refused, end the loop with at least 16 points of food loss for that delivery.
- **Delivery.** Apply one wait assessment to the course, even when two cooks share it. The [receipt](../artwork/review/career-recipe-target-receipt.png) keeps whole seconds beyond the target (`mealLateSeconds`), the grace indicator (`mealInGrace`) and actual wait deduction (`mealWaitPenalty`) separate. Remakes keep the original time and incur only any increase in that deduction.

## Follow an order to the pass

1. Match your greeting to the guest. Listen once for the first drink, then recall it from the menu. Serve coffee hot by default. Guests call out cold coffee, specify hot or cold for black or mint tea and simply name a soda. Pass the actual temperature to the bar even when the guest leaves it implicit. The first round goes straight to the bar unless Drink Forgiveness defers it to the first food tray. Pour plain soda once, lime soda twice or Sunset in three measures.
2. Take any appetizer order after drinks. Serve it before taking the main and side. Listen for the requested finish or topping and a second diner’s side when applicable. Pull [prepared ingredients](#prep-ingredients) first. Slice missing types only. A pair of mains needs two [portions](#order-kitchen-stock) and two free burners to cook simultaneously. The last completed pan opens plating.
3. An employee’s `pass` list shows actual food at the counter. Each row carries `table`, `partyId`, `course`, `courses`, `name`, `cut`, `side`, the pending `drink` or null and numbered `plates` with `ready` and `readyAt`. A partially finished pair shows `waiting` and an empty `taskId`. At `plating` the ID selects the Chef ticket. At `ready` it selects the Server ticket. Confirm `claimedByCharacterId` before trying to claim it.
4. The Chef plates the order. Balance plates and any deferred drink together. Move the heavy side toward the center. At the table, give each order to its guest from memory. Collect a drinks-only order at Drinks before going to the table. The pass row disappears on delivery.
5. Give guests 90 seconds for first bites during local rush or 120 seconds otherwise. Check back while they eat. The ordinary clear window is 15 or 18 minutes from delivering the main, including check-back time. A late check adds no second full wait. Handle optional dessert, refills and extra orders before collecting payment. Rush runs 07:00–10:00, 11:00–14:00 and 17:00–20:00 in local restaurant time.

**Carry one tray.** In live walking shifts, send `floor.pickup {taskId}` at the service station for a `drinkOnly` ticket. Check the carrier and `context.drinkCarried`, walk to the table and claim the seat activity there. For food, balancing the plates advances the ticket to the carrying phase. The [tray](../artwork/review/career-tray-carry.png) stays with one worker. Releasing a drink returns pickup to the station. A hard fall discards a spilled drink and sends a remake to Drinks. For spilled food, send dishes to the pit, replate cold courses and recook mains only from available stock. A shortage hurts the review. Charge the original order only once.

**Restroom upkeep.** Guest traffic consumes supplies and soils the sink independently. The Host / Busser refill opens at 12 uses. At 24 the dispensers are empty, inspectors can flag them and staff must refill or wash at the dish station. Fit all three refills at the sink. A separate Dishwasher task appears at 16 uses to scrub the basin. Cover either job from any role. The closing cleaning bill leaves supplies unchanged.

**Wash between jobs.** Watch `hygiene.dirty` and `reason`. Dirty cleanup or 20 minutes since clock-in or the last wash creates a reminder. Keep washing plates if needed. Before touching food, return the tool, finish or release the current task and walk to the dish station or restroom sink. Send `hygiene.wash {}` and stay there for five seconds until `washingUntil` passes. Movement or disconnect cancels the wash. No score, XP or cash is awarded. An exposed delivery has a 12% chance to produce one illness complaint worth −24 food review points. Resolve once per delivered tray and cap the complaint at one per party. Discarded drinks and returned plates cannot trigger it.

### Set the menu

The [recipe directory](menu/index.html) maps 210 choices into 16 slots. The owner before opening and the working owner, Chef or Manager in service can [choose recipes](../artwork/review/menu-prices.png). Keep slot IDs stable for tickets and send `variations[slot]` as the chosen recipe ID. Set `prices[slot]` in cents from 0 to 6,000. A main adds the supplement to the regional base and band. Other prices are direct. Sides stay included.

Use the menu preview with `covers` from 1 to 80, default 24, for the [hourly forecast](../artwork/review/menu-profit.png). Each plan returns `laborCents`, `overheadCents`, `revenueCents`, `suppliesCents`, `profitCents` and `breakEven`. Zero break-even means the plan cannot cover costs within the forecast. Refresh when dishes, prices, band or guest count changes. Previewing leaves existing orders alone.

## Prep and training-only shifts

Read the shift snapshot before offering guest entry or station work. At every fresh work shift, the first five minutes belong to the crew and count toward operating costs. Employees can clock in, change equipment and start drills. When an NPC coworker replaces an absent player, the original clock continues. On a fresh opening the first two guests queue outside. Three more join at minute three. Check `shift.openingQueue` before admission. Its IDs become the real party IDs on entry. A queued group cannot start a ticket, take a table, accrue lateness or consume regional demand before admission.

| Snapshot field | Client behavior |
| --- | --- |
| `shift.prepUntil` | Epoch milliseconds or null. Use server time for the countdown. When prep expires, normal service begins unless the crew declared training. |
| `shift.closedTraining` | While true, keep guest entry closed for the entire shift. No live work, income or loot. Normal expenses continue. |
| `shift.trainingAvailable` | The shift is in prep and the restaurant’s monthly allowance remains available. Check worker permission separately. |
| `canDeclareTraining` | The clocked-in titleholder or Manager may declare training now. The titleholder can work any duty. |

During prep, send `POST /v1/shift/training` with `{shiftId}` once the crew decides to close for training. On `{closedTraining: true}`, end training one hour after shift start. The allowance belongs to the restaurant and follows the scheduled start month in New York. Switching workers never grants another use. Starting a personal drill does not consume the allowance.

**Check.** Open a restaurant. At 4:59, an authorized worker can still declare training. At 5:00, a normal shift opens and can no longer switch. Keep ordinary service open through minute 61. For a declared hour, check that the regional pool loses no diners to that venue, visits remain blocked, the crew can equip and practice, the ledger contains operating costs and no second declaration is available that month.

## Train during open service

Clock in as an employee during prep, open service or a [training-only shift](CAREER.md#prepare-for-service) to practice any role. You can browse stations and recipes without reserving space. Finish or hand off claimed work first. A pan still cooking under your name also blocks training. The first drill reserves the smallest available dining table for the session. Leave Training before claiming live work. If every usable table is busy, wait for one to open. Practice is free. Drills use the same recipes, assistance and scoring as live service. They pay no money or XP directly. Your first successful exercise in a shift fills your [rested XP](CAREER.md#rested-xp) to 1,000 for live tickets. The shift clock continues. During public service, guests keep arriving.

Use `POST /v1/character/practice` for the common operations below. [Practice pans](#practice-on-several-burners) also have start and cancel requests.

| Operation | Request and result |
| --- | --- |
| Browse | Send `shiftId` and optionally `roleId` for station `kinds`, the current `menu` and your `tableLabel` or null. Browsing takes no table. |
| Start | Add `kind` and a unique `requestId`. For a menu drill include `menuId`, `drinkId`, zero-based `phase` and the course number. For the duo, use `course: 1` for grilled tomato and `course: 2` for onion steak. An unnumbered drill practices the stand-alone main. Retry with the same request ID. Read `example`, `challenge`, `tableLabel` and `tableObjectId` from the sample. Subsequent drills reuse the table. A full room returns HTTP 409. |
| Check | Submit the same shift, role, kind, returned `example` and `inputs`. A repeated submission returns the first verdict. Only the first success per worker per shift refills rested XP. Finishing a drill keeps the table while you remain in Training. |
| Leave | Send `{shiftId, leave: true}` on exit. Retrying returns `{left: true}`. Disconnect, clock-out or closing also release the table. Discard the old sample and use a new request ID after release. |

**Passing an exercise.** Require `success` and `modifier >= 0`. A station drill without `menuId` counts as one phase, even when the server picks a complex recipe. For menu drills, use the returned `phaseCount`. Pass all phases in order on the same station, pairing and course during one table reservation. A failed phase can be retried. Starting at the last phase gives feedback only.

**Rested XP fields.** Read `restedXp` from the preview, sample, verdict or the worker’s shift view. Previews, samples and grades include `restedClaimed` for the current shift. The verdict’s `restedGranted` reports the amount added to the reserve. A balance of 600 gains 400 on the first qualifying success. An already full reserve uses that shift’s refill and adds zero. A retry returns the recorded verdict. Display the returned balance rather than adding the grant again.

The shift snapshot lists `trainingTables` with `tableLabel`, `tableObjectId`, `characterId` and `displayName`. Use the object ID to mark the real furniture unavailable for guests. Verify with two workers and one spare table. The second worker can browse but must wait to start. Release the first reservation and confirm the second worker can use that table. Neither wallet nor treasury should change from the drills.

For the order drill, phases 0, 1 and 2 practice the main, side and drink. In live service use the separate conversation protocol below. In the drill use `recipe.orderPart` to select the illustration set, `recipe.options` for labels and `recipe.optionIds` for art IDs in that exact order. `challenge.target` indexes the filtered list, so a one-item menu always uses index 0. For other drills read `phaseCounts[kind]` on the selected course or `drinkChoices[].steps` at the bar. A drill starts only if its pairing and phase are still on the menu. Invalid selections cannot reserve a table.

### Practice on several burners

Click once to start a pan. Let go and the food keeps cooking. Drag the food a quarter turn to line up the grill marks, then click the action button again to flip at the right color. For the next challenge, start the butter and sweep it across the steak three times, or stir the onions through half a turn. Each technique has its own finish button. Practice allows about a second on either side of the target and requires the correct motion. A good live flip can still save a plate with weak marks.

Choose a spare practice burner to start another menu item automatically. Switch back to find the first cut at its saved angle with more time on the heat. All these exercises share the trainee’s one dining table. They use separate practice burners, up to three per trainee or fewer on a smaller working range. If there is no working range, training supplies three. Drills use standard medium cuts and consume no restaurant stock or live burners. Practice stages run for the same real durations as service. Switching pans preserves each clock. Retry clears the completed attempt’s heat, angle, motion and result before a new start.

Use `POST /v1/character/practice` for each operation. Keep a separate `example` and server start time for every pan.

| Operation | Contract |
| --- | --- |
| Request | The usual Cook `sear` drill includes `practiceBurners` and `panScale` in milliseconds per unit of heat. |
| Heat | Send `{shiftId,roleId:"cook",kind:"sear",example,startCooking:true}`. Read `{example,panScale,heatedMs}`. Retrying returns elapsed heat time from the original start. A full set of active burners rejects a new start with 409. |
| Finish | Submit the example with `inputs:[0,motion]`. The server computes heat from elapsed time and checks deadlines from the start of cooking. Use 90° ± 8° for the cut, exactly three strokes for butter and at least 164° for onions. Expired pans free capacity but retain their failed result. |
| Back | `{shiftId,cancelCooking:true}` clears all practice pans and keeps the table. Leaving Training with `{shiftId,leave:true}` releases the table too. Neither action stops the [shared egg timer](#shared-egg-timer). |

## Notice a table and take a repeat order

A visitor can call for another dish from the end of the greeting until payment starts. High-touch NPCs ask once for another of their main after the first delivery. **Order more** and **Challenge** have separate rules.

| Decision | Game rule |
| --- | --- |
| Order another dish | Send `guest.reorder` with `{main: "special"}`. Use the menu offered when the guest sat down. An extra burger or butter-basted steak costs $8. An onion steak costs $25. Debit once and wait for delivery before ordering again. No challenge allowance is consumed. |
| Notice the table | A fixed roll from 1 to 100 belongs to this worker and this call. Reveal it when full seconds waiting + 20 per **Read the Table** rank reaches that roll. Polling and changing seats cannot reroll. Even an untrained worker can spot the call by second 100. |
| Read the cue | After the check succeeds, show **Glancing around** until second 40, **Looking for service** until 80, **Waving** until 120, then **Still waiting**. The worker who finished the greeting gets priority in their queue. A human Server's NPC partner waits 105 seconds before covering an unanswered call. |
| Answer | Any worker who spots it may select **Start activity** or **Start cover**. Preview has no effect. The first manual check at the table or claim of a spotted call records arrival and starts 75 seconds for intake. Returning the ticket preserves both times. Each full second of response beyond 120 costs two service points at intake completion, capped at 18. Use the larger loss from response, late completion, quality or misses. |
| Serve | The Server records the dish and side. The Cook slices any ingredient types still short, then grills each plate. When all plates are ready, the Chef plates them together and the Server delivers. Main and repeat plates never share a plating ticket. Hold payment in `awaiting-delivery` if necessary. Score and charge supplies for each Cook ticket. Each Cook and Chef task also adds a dirty dish. |
| Compete | Submit one `guest.challenge` at a time. Each accepted challenge uses one visit slot and charges once. Wait for cooldown before another request. A challenge cannot target a regular reorder. Reject an explicit quantity above one on `guest.course`, `guest.reorder` and `guest.challenge` without a debit. Preserve both plates on an existing paired ticket. |

Only the guest receives their live `order.reorder` status and response deadline. Filter join, HTTP and WebSocket data through `LiveService.view`. Reject a guessed call ID before the observer's check succeeds. Check again on claim. Once answered, the ticket is visible for handoff.

## Check in person

Click any table badge or choose it under **Locations**. WASD interrupts the walk. Press **F** near the destination for a direct check. The controls look the same whether or not a guest wants anything. A check at a quiet table does not pre-answer a future request.

- `floor.check {spotId}` accepts a party ID or `kitchen`. The server assigns reachable approaches to real furniture. Overflow parties and rooms without fixtures use neutral floor positions. The A* route respects doors, walls, collisions and walking speed. Manual range is 1.25 grid cells without wall or diagonal corner crossings.
- Read the current state on arrival. If the guests want to order, record the first response once and share the open ticket with the crew. **View ticket** opens a preview. Only **Start activity** or **Start cover** begins the game. Walking to a departed party never transfers a check to its replacement.
- At Kitchen, sample all of your pans and the Cook and Chef ticket times. Each checked time is a private, frozen reading that clears after seven seconds. In an activity, only cues already earned by this worker can appear above the station. The worker's pan takes precedence over table calls and kitchen warnings.

## Guests and feedback

A party reserves one reachable table with enough seats. Prebuilt houses have two two-tops, four four-tops, two banquettes for six and a two-cell service door. A full house passes new NPC arrivals to the next eligible venue. A visitor needs a free table. Block moving or selling occupied tables.

[Live diners](../apps/client-godot/scripts/live_diners.gd) use the entrance and collision map to reach the reserved furniture. The table transform and seat anchors determine chair movement, posture and place settings. Drink delivery shows cups. Meal delivery starts eating. Departure sends the party back along its route. Walking, posing and returning a chair never advance a ticket. Verify the walk, meal, exit and quarter turn with `tools/three/check-diners.gd`.

Open **My scores** to compare input match, final score and the worker’s running performance by plate, guest or task. The [assessment](../apps/server/src/work-assessment.ts) contains completed actions only. See [how tips work](CAREER.md#shift-loot) and [how work affects reviews](CAREER.md#earn-reviews-and-recover-a-table).

## Order kitchen stock

**Availability.** The first delivery is instant. A crew can size it to the first tickets, but heat always requires real stock. After the first purchase, count only ready portions and pieces the crew has prepared. Unopened meat and pending shipments cannot meet a protein reservation. Garnish shortages add prep work and leave the dish available. Placing an order reserves a protein type. The cook chooses the specific cut. Once there is only one portion available, a group can order only one plate of that dish on arrival. Reject later requests for sold-out portions before charging a visitor. If every main sells out, a new party can visit a rival.

A player restaurant starts with an empty drawer. Open **Kitchen stock** from Career or the menu editor. The titleholder, a hired Chef on or off the clock, or an employee currently covering the Chef station can order for that restaurant. Check availability against the planned menu before admitting guests. Fill cart for opening suggests 25 ready portions. On a burger-only menu, expect 25 patties for $31.25. Edit the cart before confirming. A pair of plates uses two pieces. Slicing vegetables prepares the garnishes and never creates meat.

| Menu item | Protein | Ready portion | Whole package for five | NPC portions | NPC packages |
| --- | --- | ---: | --- | ---: | ---: |
| House burger | `patty` | $1.25 | Ground beef roll · $5 | 500 | 5 |
| Butter-basted steak | `steak` | $3.50 | Strip loin · $14 | 200 | 3 |
| Onion steak duo | `medallion` | $5.50 | Tenderloin · $22 | 100 | 2 |

**Delivery.** The restaurant’s first successful purchase arrives immediately with free shipping. Later deliveries take 24 real hours with Standard for free, four hours with Express for $15 or one hour with Rush for $35. Pay from the restaurant treasury at checkout. Deliveries continue while the crew is away. The first stock read at or after the deadline adds the shipment once. All stock ages from scheduled arrival, including whole cuts and raw packs. NPC restaurants start stocked and top up to the targets above and four raw packs of each ingredient on their first stock read each UTC day. No player restaurant receives that refill.

**Inspect.** Send authenticated `GET /v1/restaurants/{id}/proteins`. Read `eligible`, `firstOrder`, `catalog`, `shipping`, `stock`, `wholeStock`, `meatDates`, `ingredients`, `pantry`, `pending`, `treasuryCents` and `serverTime`. Only eligible buyers receive the treasury balance and pending orders. Prices are in cents and times are Unix milliseconds. Each catalog entry gives `protein`, `menuId`, `label`, `unitCents`, `standardSeconds` for medium, `wholeLabel`, `wholeCents` and `yieldCount`. Each delivery option gives `id`, `hours` and `feeCents`.

**Buy.** Send authenticated `POST /v1/restaurants/{id}/proteins`. Use a positive integer count on each line. Combine [whole cuts](../artwork/review/career-stock-whole.png), ready meat and [ingredients](../artwork/review/career-stock-ingredients-first.png). Each item allows one `whole` line and one `portions` line. The 500-serving cap counts every whole cut or pack as five. Ready meat orders always include a standard piece and orders of five or more of one type include all thicknesses. Whole cuts cost 20% less per portion and arrive unsliced.

```json
{
  "requestId": "opening-001",
  "firstOrder": true,
  "shipping": "standard",
  "items": [
    {"protein": "patty", "portions": 20},
    {"protein": "steak", "portions": 5},
    {"protein": "steak", "whole": 1},
    {"protein": "medallion", "portions": 5},
    {"ingredient": "tomato", "whole": 2},
    {"ingredient": "tomato", "portions": 8}
  ]
}
```

**Verify.** Expect HTTP 200 with refreshed stock and a `receipt`. For this opening order, `subtotalCents` and `totalCents` are 8800, `shippingCents` is zero, `instant` is true and `dueAt` equals `orderedAt`. The ledger records one `protein-purchase` of −8800 cents. Expect 30 ready pieces in `stock` and `{"protein":"steak","units":1}` in `wholeStock`. The tomato row in `pantry` reports two packs and eight ready portions. On the receipt `unitCents` is 350 for each ready steak and 1400 for the whole loin. The same basket sent with a new ID, `firstOrder: false` and `shipping: "express"` costs 10300 cents. Its receipt stays in `pending` until `dueAt`, 14,400,000 milliseconds later.

**Retry.** Reuse the original request ID and body after a timeout. The buyer receives the same receipt with current stock. A different buyer or basket using that ID gets HTTP 409. Send `firstOrder: true` when the buyer expects instant delivery. If another buyer already secured it, return 409 and ask for a delivery speed. Insufficient funds also return 409. Invalid baskets return 400 and unauthorized buyers get 403. Failed purchases leave the treasury, stock and first delivery allowance intact. See [ordering and fulfillment](../apps/server/src/protein-stock.ts).

**Settle.** At close, credit completed priced grill tickets against supplies and completed regular portions for departed parties against operating cost. Each plate credits purchased protein and prepared ingredients at their ready unit prices, including portions sliced in house. Both charges stop at zero. Five steaks receive $17.50 of credit against eligible costs. Buying a $14 loin saves the kitchen $3.50. Shipping and waste stay paid. Complimentary NPC stock receives no credit.

## Prep ingredients

Open **Prep ahead → Ingredients** during prep or service. Any clocked-in employee can slice packs after leaving Training. A guest, an employee in a closed training session or a crew in cleanup cannot spend stock. The [board](../artwork/review/career-portion-ingredients.png) uses the same art and swipe coordinates as a live prep ticket.

| Ingredient | Bulk pack | Ready portion | Quality window · discarded at |
| --- | ---: | ---: | ---: |
| Tomato | $1.00 | $0.25 | 5 days · day 6 |
| Basil | $0.60 | $0.15 | 3 days · day 4 |
| Onion | $1.20 | $0.30 | 7 days · day 9 |
| Cheese | $1.80 | $0.45 | 10 days · day 12 |

**Slice.** Read the employee snapshot’s `pantry` row. When `whole > 0`, its `board` gives three guides. Send `kitchen.prep` with a unique `runId` of up to 100 characters, `ingredient` and 99 packed `inputs` for three strokes of 33 equally spaced path samples. Grade accuracy as `round(precision × coverage / 100)`. Coverage below 75 or accuracy below 40 returns 400 with the pack intact. On success, consume one pack. Final quality of 85+ yields five portions, 65–84 yields four and lower passing scores yield three. Record unused pieces as trim. The [receipt](../artwork/review/career-portion-prepared.png) includes `accuracy`, `quality`, `portions`, `trim`, `expiresAt` and [XP](#matching-duty-xp). Retrying the same run returns the saved result. A second worker competing for the last pack gets 409.

**Rotate stock.** These are game balance settings only. Count real days from scheduled delivery, even offline. Through the quality window, basil loses 20%, tomato 15%, onion 12%, cheese 10%. Afterward quality drops to zero by discard. Whole packs age at half speed. Slicing halves remaining time and preserves current quality. Read `whole`, `portions`, earliest `expiresAt`, `expiring` quantity and cumulative `wasted` from each pantry row. Use first-expiring stock first, then lot ID. At expiry discard leftovers and record the loss once. Trim and spoilage are already paid at checkout. Do not debit them again.

**Fill a ticket.** When a course or reorder reaches the kitchen, [allocate](../apps/server/src/pantry.ts) one prepared serving of each required ingredient per plate. Record `preparedUsed` and the credit on each plate before anyone claims it. A full match goes straight to grill. A shortfall creates one board containing only ingredient types still needed in `prepNeeds`. Regular made-to-order supplies cover missing pieces. For two butter-basted steaks with two prepared tomatoes and one basil, use all three portions, credit $0.40 to the first plate and $0.25 to the second, and show only basil on the board. Returning the ticket never deducts stock again.

## Portion meat

During prep or open service, any clocked-in employee can choose **Prep ahead → Portion meat**. Leave Training first. Guests, training-only shifts and closing crews cannot prepare stock. Select a whole package and follow the [four guides](../artwork/review/career-portion-board.png) from left to right. Swipe all the way across each highlighted guide. The fourth valid swipe submits the batch automatically. Until then the package remains available to coworkers.

**Command.** Send `kitchen.portion` with a unique `runId` of up to 100 characters, the package protein and four swipes. On a board 1,000 units wide, record each stroke’s horizontal position at the top, middle and bottom crossings. The guide centers are 200, 400, 600 and 800. All three integer positions must be within 90 units of that stroke’s center.

```json
{
  "runId": "loin-001",
  "protein": "steak",
  "inputs": [[176,176,176],[400,400,400],[600,600,600],[812,812,812]]
}
```

**Widths.** Compute each boundary as `(top + 2 × middle + bottom) / 4`. A standard piece spans 200 units. The [server](../apps/server/src/protein-prep.ts) fits all four boundaries together to minimize squared position error while the two outer edges stay fixed. Each piece can span 176, 188, 200, 212 or 224 units. The corresponding thicknesses are −12%, −6%, 0%, +6% and +12%. Their sum must be zero. No cut creates extra meat.

**Result.** Consume one package, add five pieces to `proteinDrawer` and award 10 XP to `cook/mise` in one transaction. Return `runId`, `protein`, `thicknesses`, `accuracy` and `growth`. The [result](../artwork/review/career-portion-result.png) for this example is `[-12,12,0,6,-6]` at 90% accuracy. At medium, the [five steaks](../artwork/review/career-portion-drawer.png) take 422.4, 537.6, 480, 508.8 and 451.2 seconds respectively. To score alignment, average the absolute distance from the guide using the same 1, 2, 1 weights, then round `100 × (1 − mean distance / 90)`. Every completed batch yields five pieces and [character XP](#matching-duty-xp).

**Use by.** In the game, ready meat falls from 100% to 85% quality in seven days and to zero by day nine. Whole cuts age at half speed. Existing promises can reserve the minimum shortfall without restoring quality. Each plate takes the lowest freshness of its garnishes at prep and its protein at first heat. This scales the guest’s food quality at handoff and can affect reviews and returns. Cook execution and XP remain separate. Read the first expiry, quantity due and waste for each protein in `meatDates`. Within the requested thickness, use the earliest expiry first. The worker still chooses the thickness.

**Contention.** The first valid submission takes the last package. Reject the second worker’s attempt with 409. A matching retry by the same employee in the same shift with the same run ID and protein returns the original receipt without stock or XP changes. Invalid cuts return 400 before consumption.

## Read kitchen timing

The due time of a Cook or Chef ticket stays on the server. Add **Pan Sense** and **Doneness Read** ranks up to three for the Cook. Use **Ticket Watch** for the Chef. At zero ranks the queue shows no timing clue. Otherwise each ticket gives up to 6 seconds of warning per rank, less a fixed offset of 0–4.95 seconds per worker. Show **Coming up**, then **Due now** in the last four seconds, then **Behind**. A paid challenge may still have a separate input deadline.

**Read the drawer.** Preview the requested finish and standard time in `recipe.portion.doneness` and `baseSeconds`. Before starting heat, choose a cut from the matching row in the [grill drawer](../apps/client-godot/scripts/protein_drawer.gd). Employees see each stocked bin in `snapshot.proteinDrawer` as `{"protein":"steak","thickness":-6,"portions":3}`. A missing bin is empty. The five labels show −12%, −6%, 0%, +6% and +12%. Standard is selected first when available. Change the selection freely until the pan starts. A highlighted cut still belongs to the shared kitchen.

[At the grill](../artwork/review/career-pan-start.png), choose **Start grilling**. Drag around the selected cut’s center until the guide reads 90°, or use the left and right arrow keys. Only the selected food rotates. Match the browning to the sample and choose **Flip now**. The same controls work in Training. Release the start button immediately. Each pan keeps heating while you rotate the food, check it or work on something else. The flip or lift is a separate click.

**Standard time.** Seconds at normal thickness for the first flip, rounded to one decimal using the server’s heat targets. Butter-basted steak then takes 60 seconds of basting. Onion steak adds 60 seconds of basting and 90 seconds of stirring. Chicken always uses the fully cooked finish. Practice uses medium for these three dishes.

| Cut | Rare | Medium rare | Medium | Medium well | Well done |
| --- | ---: | ---: | ---: | ---: | ---: |
| House burger | 364.9 | 422.3 | 480 | 537.7 | 595.1 |
| Butter-basted steak | 364.8 | 422.4 | 480 | 537.6 | 595.2 |
| Onion steak | 319.1 | 369.8 | 420 | 470.3 | 520.9 |

**Estimate the return.** Think in terms of `baseSeconds × (1 + thicknessPct / 100)`. A medium butter-basted steak takes about 422.4 seconds at −12% or 537.6 at +12%. Allow time to wind the dial, travel back and look at the crust. Starting the pan leaves the [shared egg timer](#shared-egg-timer) untouched. The player decides whether to use it and enters their own duration. A hot pan keeps cooking regardless of the dial.

| Ordered dish | Cuts on the prep board | Actions on each burner | Plating order |
| --- | --- | --- | --- |
| House burger | Tomato | Quarter-turn the patty and flip at the guest’s requested finish. | Burger |
| Butter-basted steak | Tomato and basil | Quarter-turn and flip at the requested finish. Start basting and sweep between the two dots three times. Lift the steak when the butter turns golden. | Steak, herb butter |
| Duo starter | Tomato | Quarter-turn the tomato and flip at golden brown. | Grilled tomato |
| Onion steak duo | Onion, cheese and basil | Quarter-turn and flip at the requested finish. Baste as above. Start the onions and stir around the pan rim through half a turn. Lift at amber. | Steak, caramelized onion, basil |

**Grill marks.** A timed flip can save a meal with imperfect marks. For a successful flip take the absolute difference from 90°. Allow 8° each way. Subtract `round(14 × max(0, difference − 8) / 82)` from the usual +8 quality. Missing the quarter turn entirely gives −6. Perfect marks cannot save late or burnt food. The recorded match starts with the percentage match to target heat and loses up to one quarter proportionally to angular error.

**Butter and onions.** On a timed success, use the same +8 starting modifier. For butter subtract `round(14 × abs(strokes − 3) / 3)`. For onions subtract `round(14 × max(0, 164 − degrees) / 164)`. The displayed match measures against 3 strokes or 180° even when the quality modifier allows a little error. The left and right arrows also work. Alternate sides for butter and keep turning in one direction for onions.

**Start.** For a claimed visual sear, send `kitchen.start` with `{"taskId":"task_a","phase":0,"thicknessPct":-6}`. The server derives the protein from the recipe and validates the claim, phase, burner and chosen bin together. The earliest valid start takes one portion and a burner. If another cook took the last piece, return 409 and ask for another selection. An invalid bin returns 400. Omitting `thicknessPct` uses the closest available cut to standard. Reject a duplicate start or stale phase. No rejected start takes a portion.

**Keep the cut.** Bind the pan to the appliance and free position. Assign the lowest unused display number and stamp the accepted start time. Return the pan label, `panScale` and the confirmed `portion` including `thicknessPct`. Keep that piece for the ticket across switches and handoffs. Basting, cooking onions and grilling the tomato course take no further meat. A repeat order needs fresh stock. NPC cooks use the same drawer. An attended sear occupies the active work slot and cannot be scored through ordinary `task.action`.

**Shared capacity.** Sum the installed furniture definitions’ `burners` values. Count installed surfaces in `operational`, `placed` or `worn` state with wear below 100. Both six-burner range models provide six each. Two cooks on one range can start three each or divide the six however they like. A pan stays on the same appliance and keeps its display number even when another range is sold. Moving or selling a hot appliance fails. Turning, burning, expiring or abandoning a pan releases that position. NPC sears require a free burner and resolve in one simulation pass.

| Source | What the client receives |
| --- | --- |
| Builder layout `kitchen` | Working `capacity` and `disabled` burner count. Show the total and flag repairs. |
| Shift snapshot `kitchen` | Adds `occupied`, `available`, `timerSource` and a `burners` array of active pans. Each entry has `slot`, `applianceId`, `position`, `taskId`, `label`, `workerId` and `workerName`. |
| [Board](../artwork/review/career-pan-shared.png) and [large kitchens](../artwork/review/career-pan-grid.png) | Show six slots per page. Show coworkers’ names publicly and keep heat readings, warning rolls and turn controls private to the cook. |

**Time.** Browning equals `floor(elapsed server milliseconds / panScale)`. For meat, divide the thickness-adjusted time in milliseconds by target heat to get `panScale`. For later stages divide `stageSeconds × 1000` by target heat. Price and rivalry never speed up a cut. A pan burns at target + tolerance + 300. The live step deadline runs from claim or transition. Waiting to start the pan eats into that time.

**Switch cuts.** Show up to 12 grill positions per page, including food being cooked by others. Selecting your other hot cut sends `kitchen.focus {from,fromPhase,taskId,phase,rotation}`. Validate both claims and phases in one transaction. Keep each clock, burner, warning roll, angle and portion. Return the original `portion` and `panScale` for the selected meat. Reject coworker transfers. The **Grill orders** list stays open through a switch. Selecting an open ticket leaves the first cut cooking and requests a separate claim. Each new live pan needs an explicit start and a free burner. A full range still lets the cook switch among their own hot pans.

**Step away.** `kitchen.leave {taskId,phase,rotation}` frees the active work slot. Keep the same heat, claim, deadline and sensing roll. Start another task or another pan. There is no release or reset of hot cookware. A passing sensing check can identify each pan even over a different station game. Success chances are 0%, 45%, 75% and 100% across ranks 0–3. Early warning starts 125 browning units per rank before the good window. No worker sees another cook’s roll or future cue.

**Inspect and turn.** Tap the pan, press F or right-click for a 650 ms reading. When away, walk back to Kitchen for a seven-second snapshot with separate buttons for each pan. An in-person reading always works and gives up to 400 browning units of warning. **Open grill** sends `kitchen.focus {taskId,phase}` to resume your own unattended pan at the stove with its saved angle. **Turn now** acts immediately on that one pan. `kitchen.turn {taskId,phase,rotation,action?}` uses the server’s current heat regardless of the last sample. The cook can turn an attended pan directly. After stepping away, the cook must be back at the stove and free of other active work. An attended success continues the ticket. An away turn reopens any remaining steps.

**Failure.** Burn, deadline expiry or abandonment of an active pan advances that step once for 5/100. A missed step can lose the paid sale and hurt the review. A failed final step earns no payout or XP. Other pans keep their clocks. Returning a ticket before the pan starts is still allowed.

**Test.** Run `node tools/three/sense-fixture.mjs --walk --render` and `node tools/three/pan-fixture.mjs --render`. Both use disposable data. Add `--shared` to the pan test to see two cooks, a full stove, repairs and a second appliance. Check the kitchen in person, reopen the pan at 90°, rotate to 100°, switch to a second pan at 90° and return. The first still shows 100° and all six burners stay occupied. `tests/burners.test.mjs` covers competing starts and equipment changes. The pan test accelerates heating and travel. The server tests in `tests/reorders.test.mjs` verify timing with a controlled clock. Check routing separately with `tests/floor-visits.test.mjs`.

Test with `node --test tests/reorders.test.mjs tests/rivalry-v1.test.mjs` after building the server. `node tools/three/guest-fixture.mjs --render` exercises both tabs in Godot.

### Shared egg timer

One countdown serves the crew during prep, training and public service. It gives a sound and a visible reminder. The cook still has to check and turn the food. The alarm cannot sense doneness, stop heat, extend a deadline or act on a ticket. A running alarm follows the crew after leaving the grill, even if the setter clocks out. It expires with that shift. Visitors cannot read or adjust it.

**Supply.** A working Premium or Iconic cooking surface with burners includes a timer. Otherwise the on-duty titleholder or Manager can spend $59 from the treasury in **Closet**. Send `POST /v1/shift/closet` with `{shiftId,action:"timer",itemId:"cook-four-channel-timer"}`. The reusable house timer costs $1.18 per month, prorated. It needs no loan or personal slot. A second purchase is blocked while either source exists. The closet returns the catalog entry in `eggTimer`. On shift, `kitchen.timerSource` is `"built-in"`, `"house"` or `null`, in that priority.

**Controls.** Hold the mouse button on **Egg timer** until the bar fills. Drag up to add time or back down to reduce it. Release when the dial says **Release to start**. The server requires at least two seconds of winding. Releasing early or at zero cancels. The first eligible employee to start winding reserves the dial. Use a fresh command ID for each action and reuse the same `grip` throughout one gesture.

| Realtime command | Server check and effect |
| --- | --- |
| `timer.wind {grip}` | Require a nonempty string of at most 80 characters. Reserve the idle dial for the employee at the accepted input time. An unfinished wind expires after 30 seconds or on clock-out. |
| `timer.set {grip,seconds}` | Only the winding employee can start this countdown. Require a whole 1–3,600 seconds. Set `dueAt` from the accepted release time. Leave a running timer in place if another employee tries to wind it. |
| `timer.clear {grip}` | **Stop** is available to the setter, on-duty Manager or on-duty titleholder. A stale grip cannot clear a newer countdown. |

Successful commands and employee snapshots expose `eggTimer` as `null` or `{name,worker,grip,windingAt,dueAt}`. Times use epoch milliseconds. A null `dueAt` means someone is winding. The server keeps the expired alarm visible for five seconds so each client can ring once per grip.

## Client and server contract

Join via `POST /v1/shifts/{id}/join`, then authenticate and subscribe on `/v1/realtime`. Read `snapshot.tasks[]` and `snapshot.cleanup`. Use one command ID per input submission. Retry an unacknowledged command with the same ID. On validation failure, read the latest snapshot before submitting a corrected command.

Use the [synchronized clock and packet rules](ARCHITECTURE.md#realtime-contract). The example packs a claim, a dispatch sequence and a handoff within one second. Move inputs keep their order relative to station checks. The client renders from the ticket’s prepared steps while the [action bar](../artwork/review/career-network.png) awaits confirmation.

```json
{
  "type":"commands","shiftId":"shift_id","sentAt":1800000001000,
  "commands":[
    {"id":"job-41","issuedAt":1800000000120,"type":"task.claim","shiftId":"shift_id","payload":{"taskId":"task_id","visual":true}},
    {"id":"job-42","issuedAt":1800000000680,"type":"task.action","shiftId":"shift_id","payload":{"taskId":"task_id","phase":0,"inputs":[2,0,4]}},
    {"id":"job-43","issuedAt":1800000000910,"type":"task.release","shiftId":"shift_id","payload":{"taskId":"task_id"}}
  ]
}
```

The host merges individual inputs by accepted click time. First valid click wins each contested resource. The 150 ms collection allowance does not extend a cooking or scoring window. Resolve receipts independently. On a lost claim, discard predictions for that ticket and show one warning. Retain other actions. Test with `node --test tests/first-input.test.mjs tests/input-batches.test.mjs tests/burners.test.mjs`.

1. Preview `task.challengeKind`, `ownerRoleId`, `primary`, `phaseIndex`, `phaseCount`, `context.cleanup` and optional `handoff`. The table deadline `dueAt` already runs in the queue. Preview never starts a step timer or claims work. For `context.conversation` never expose the guest’s unrecorded answer on a ticket, tooltip or kitchen preview.
2. A visual claim returns `{taskId, claimed, offRole, rolePenalty, phaseIndex, challenge}`. The claimed task also exposes the challenge in snapshots. A character can actively work one ticket and leave other pans cooking while the crew has enough burners. An attended pan uses both one active work slot and one shared burner. Claiming the same phase again keeps the original clock and target. If a perk reserved the ticket, the worker holding the reservation must still claim it visually before playing. A perk such as Drink Forgiveness can instead defer the step until food arrives.
3. For ordinary activities read `challenge` as `{kind, seed, variant, target, sequence, tolerance, timeLimitMs, assist}`. Use the ticket’s phase count. The server checks every submitted phase. For a live conversational order show the line only while listening. A seen phase skips the line on reclaim. Wait for the server’s next challenge before showing the guest’s reaction. Never project a future line, hidden answer or correct modifier in feedback.
4. Send the current zero-based `phase` and an array of whole numbers. The optional `action` must be one of the current phase’s actions. Omitting it chooses the first, controlled action. Choosing the second takes a risk. Neither changes the required inputs. The server checks ownership, elapsed time and the submitted inputs.
5. Replies include `success`, `score`, `outcome`, `softened`, `challengeModifier`, `pressure`, `completed`, `nextPhaseIndex` and score components. An accepted miss advances the phase. A stale phase, another worker’s claim, an impossible hold or malformed input does not. Read the next challenge from the current snapshot. A completed ticket disappears and the final reply includes `growth`. Table results also include `guestResult` with `dimension`, `delta`, `cents` and `served`.
6. Release or clock out to let someone else resume. A release retains earned step scores, phase, due time and visual mode. The next claimant retains the existing deadline. NPCs can complete unclaimed work during service. A paid order or rivalry challenge requires a visual claim in career play. Legacy controls remain available only for ordinary tickets that have never been claimed visually.

### Input and scoring

| Games | Inputs for one step | Result |
|---|---|---|
| live sear | Server timestamps for start and turn | See [live searing](#read-kitchen-timing). |
| practice sear | Server start, then `[0,motion]` | See [practice on several burners](#practice-on-several-burners). |
| Bar · pour | Menu tickets use `[slot, hold ms]` with a zero-based position in `mix.slots`. Plain soda uses slot 0. Setup without a recipe uses `[hold ms]`. | Each ingredient takes one step. Target ms = portion in ml × ms per ml for that bottle. A wrong bottle loses 45 points. The rack stays fixed across live steps and staff changes. Each practice ingredient uses the same reserved table. |
| Pour timing | Hold 0–5000 ms. | Reject reported holds longer than elapsed server time plus 250 ms. Outside the target window, subtract 22 plus one per 16 ms past the edge, capped at 58. |
| prep | 33 packed positions per ingredient | Swipe along each guide in recipe order. Either direction works. |
| inspect | One packed point per actual component in `parts` | Place every component within 60 pixels of its target. |
| tray with `balance` | One packed center per plate or drink | Balance the combined load. Several layouts can succeed. |
| tray with guest seats | One seat number per part, starting at 1 | Serve each item from memory. Identical plates are interchangeable. |
| order with `conversation` | `[choiceIndex, modifierIndex, laughAtMs]` | Use −1 for no modifier or no laugh. For the greeting supply `[toneIndex, -1, -1]`. |
| dispatch | Three indices from 0 to 4 | Match the displayed sequence in order. |
| reset | Four or five indices from 0 to 4 | Clear the table in the displayed order. |
| scrub, spill | [Sponge positions](#clean-plates-and-spills) that remove dirt | Clear every spot in any order. No timeout or late penalty. |
| rack, trash | Three destination indices from 0 to 2, one for each object in its original left-to-right position | Drag in any order. More than one piece may belong in a rack or bin. The server scores all three against `sequence`. One, two or three mistakes cost 34, 44 or 54 before assistance. |
| maintenance | One replacement index from 0 to 2 | Fit the matching part. Drag the pointer to the green sector and release within ±14.3°. The client waits for alignment. The server validates the part and subtracts 40 for a mismatch. |
| practice or legacy order, seat, staff | One zero-based option index | Match `recipe.options` for a menu order or one of three generic choices. A wrong choice costs 40 before assistance. |

**Slicing.** Use 960 × 440 local pixels for prep and plating. Pack integers as `y * 1024 + x`. For each ingredient resample its entire stroke to 33 evenly spaced positions by arc length. The [server](../apps/server/src/visual-tasks.ts) also accepts three samples from older clients. A clean cut covers at least 80% of the guide. Keep root-mean-square distance within tolerance, peak distance within 1.4 times tolerance, backtracking at most two pixels and excess travel `max(0, travel / max(1, progress) − 1.04)` at most 0.12. Report precision and coverage separately.

**Tray.** On a 960 × 460 board, the [tray](../apps/server/src/tray.ts) has center (540, 252) and radius 176. Keep each plate or drink completely inside and separate. Grade the distance from the load’s weighted center to the tray center. Accuracy of at least 90% is safe. A dirty tray increases spill risk when unbalanced.

**Seat memory.** Assign plates using the seat and speaker from the original request. Swap identical plates if that reduces corrections. For a wrong seat, diners spend one second noticing and two per place along the shortest route around the table. Use the longest route because diners can move dishes simultaneously. A four-seat table with one plate on the opposite side takes five seconds to correct. See [seat service](../apps/server/src/seat-service.ts).

For dispatch and reset, count every incorrect position, including repeated taps. The loss is `24 + round(30 × wrong / length)`.

Use active rivalry rank R, from 0 to 3. The larger of `orderCents` and `stakesCents` sets tier T. This keeps pressure on a premium dish through prep, grill, plating and service without charging again. Below 800 cents is tier 0, 800–1799 is tier 1 and 1800 or more is tier 2. A drink supplement posts once, on the bar ticket or the first delivery for Drink Forgiveness. The same drink never posts at both stations.

- Start with 230 browning units at the live grill or the drink’s `toleranceMs` at the bar. Multiply the final grill tolerance by `panScale` to get milliseconds. Subtract `15 × T`. Subtract another `20 × R` on Precision challenges only. For Server pours add 40 ms per rank of **Steady Pour** to both sides of the target. Orange fizz allows ±310 ms at tier 0 with two ranks. Sunset allows ±130 ms at tier 1 with no ranks.
- Outside the sponge games, a rival challenge or a tier 1–2 order has a separate step limit of `max(3500, 11000 − 2000 × R − 750 × T)` ms. On a timed meat flip, add `ceil(baseSeconds × 1120)` ms for the thickest possible cut at this finish. For other timed heat stages add `stageSeconds × 1000` ms instead. When `challenge.timeLimitMs` is positive, subtract `task.elapsedMs` to initialize the countdown on every snapshot. The server times each step from claim or the prior accepted input. Late input counts as a miss with a base loss of 40, even if accurate. A zero step limit normally leaves the ticket deadline in force. Scrub and spill have no deadline.
- Each point of Luck above 5 adds a 1% chance to halve the miss penalty in practice and service. Each safety rank in the ticket’s duty adds one percentage point. Round the halved penalty up. The server rolls that chance once per miss. Softening reduces the score loss. It leaves the missed step in the guest’s history.

The controlled base is 87 and the risky base is 42. Add the challenge modifier, [stat, gear and matching tree bonuses](CAREER.md#stat-weights-by-duty), furniture, accessory bonus and proficiency. Subtract lateness, coverage and kitchen pressure. Clamp to 5–100. For games other than scrub and spill, each full second past the table deadline costs 2 points, capped at 30. House tasks lose 3 per full five seconds, capped at 28. Apply the [learned starter effects](CAREER.md#what-the-starting-skills-do) for the first or final step and for a correct match. Only trained perks that specify lateness reduce late penalties. The rounded mean of the ticket’s step scores determines batch size. Risky nonfinal steps on route, precision or process jobs scoring 55 or less can cause a spill. Cleanup actions cannot create another spill.

### Matching duty XP

[Clock in](../artwork/review/career-stock-duty.png) for a job to add 10% of completed matching work’s base XP to character XP. Check the active employee’s shift role against the ticket’s assigned job (`ownerRoleId`). Carry tenths between jobs and shifts per character. Covering earns normal XP and leaves the carry unchanged. For a live ticket use `max(8, round(score / 4))` before commute, rested or rivalry bonuses. Read `personalXp` and `dutyBonus` from the completion receipt. Role XP and skill XP receive no multiplier.

Both **Prep ahead** tabs use Cook duty and `round(quality / 10)` base character XP. A perfect batch pays 11 character XP to a Cook and 10 to a covering Server. Both earn 10 Mise en Place XP. No role XP, cash, commute, rested draw, reviews or loot come from the batch.

A human completing a table ticket gets 20 XP in its primary skill. A house ticket, including cleanup, grants 10 XP. Every 100 XP grants one skill point in that primary. Spend it to raise its starting passive or buy a linked perk. The single starter point counts toward the three-rank cap on the chosen passive. A character who starts with Steady Pour can spend the points earned at 100 and 200 Drinks XP to reach ranks two and three. [Practice](#train-during-open-service) uses the same challenge generator and judge. It creates no live ticket, expense or guest. Rested XP increases personal character XP on live work only. The amounts that advance skills and roles stay the same.

### Clean plates and spills

**Play.** Hold and drag the sponge through the dirt on a plate or across a spill. Sweep through clusters in any order. Wipe every spot, including the edges, to advance. Each of the three rounds has its own mess. There is no cutoff or late penalty. Moving efficiently can improve the batch quality. Unfinished dishes continue to slow the kitchen, and work after close costs [overtime](#cleanup-and-operating-costs).

**Coverage.** Use a 460 × 440 play area. Generate 5–7 clusters of 3–5 dirt patches. Sample each center and up to eight points at radius 15 px. Discard duplicates and points outside the 145 px circle around (230, 220). Grazing an edge clears only that part of the stain. The sponge radius starts at 32 px. **Deep Scrub** adds 8 px per rank, for 40, 48 and 56 px. For each contact send the center as an integer `x + 512 × y`. Record a center only when it clears at least one new spot. One sweep can clear several. Submit at most one center per original spot. The server applies the radius inclusively and rejects invalid or incomplete coverage with status 400 and no progress.

**Quality.** For a dense board let `W = 500 × ceil(sample count / 9)` in milliseconds. Older boards with at most 35 samples use `500 × sample count`. A complete round earns `round(8 × W / (W + elapsedMs))` before the other score modifiers. With 180 samples in 10 seconds that adds 4. More time gradually reduces the bonus toward zero. The server skips the separate late penalty and any priced or rival timer. The usual three-round mean determines the dish batch. At a mean of 60, a scrub clears up to 20 pieces. At 80 it clears up to 24. A spill ticket clears one spill.

**Working surfaces.** When a station crosses its soil threshold the server opens one `dishwasher-clean-inspection` ticket with `context.surface`. This is a single untimed wipe using the same coverage rule. Preview it through Sanitation, a floor mark or the idle suggestion. At completion remove only that station's dirt and show `restored` sanitation points. A chair job belongs to the physical table ID. An active wipe holds those seats. A preview does not. A failed inspection cuts appeal in half for up to 24 hours. The closing bill removes 80% of the remaining dirt at each station. Friend parties leave no new dirt or dishes. Food critics use ordinary appearances and tickets through payment. Their review reveals the table and puts greater weight on food. See [special visitors](CAREER.md#friends-and-food-critics) and [work areas and inspection rules](CAREER.md#keep-the-room-clean).

**Check.** Clean the same board in opposite orders. With equal elapsed time, both earn the same bonus. Submit a path that misses one spot and confirm the phase stays open. Finish a slow round after the old deadline and confirm it still counts without a late deduction.

## Paid orders and guest recovery

For the restaurant’s decision, see [Choose which order to save](CAREER.md#choose-which-order-to-save). The guest uses `guest.challenge` with `{challenge, intensity, dimension}` and an optional `targetTaskId` for their own untouched ticket. A standalone request creates a supplementary ticket. Payment creates work without changing satisfaction or review evidence. Keep the guest’s actual spend in `rivalry.costCents` separate from the base price in `context.orderCents`.

Charge each ordered upgrade once. A plate books its price at the grill. A drink books its price at the bar or on the first tray if deferred. The original tomato course is included in the duo. The ingredient estimate follows the recipe baseline. Editing what guests pay does not change that baseline. Deduct [prepaid portions](#order-kitchen-stock) before charging the balance. A good ticket earns its sale at departure. The price band applies separately per guest, locked at seating. Test the deferred case in `tests/crew-mastery.test.mjs` by switching from Premium to Value before the tray leaves.

For example, an Expert tasting request costs the visitor $60. Its $25 base price gives tier 2. The defending chef has 3.5 seconds per plating step. The sale requires no misses, an average of at least 70, and less than one full second of lateness. A completed dish uses $20 of supplies even if service fails. A successful dish earns $25 when the visit finishes, giving the restaurant $5 before shared costs. Abandoned visits earn no sale. A separate defense bonus requires controlled actions and an average of 72, 76 or 80 at Light, Focused or Expert respectively.

At each table ticket completion, compare the score loss `max(0, 2 × ceil((70 − mean score) / 5))`, missed-step loss `3 × misses`, and lateness loss `2 × full seconds overdue`. Use only the largest. Multiply by 1, 1.5 or 2 for tiers 0, 1 or 2, round up and cap at 18. With no loss, an average of 80 earns one point of praise and 95 earns two, up to four per dimension per party. The server records these results in review evidence.

Use `party.recovery.eligible` to show a recoverable complaint to the on-duty manager. Read `options[].offset`, `costCents` and `affordable` before confirmation. A confirmed `manager.recover` takes `{partyId, choice}`, where `choice` is `apology`, `dish` or `comp`. Only the first accepted command can spend restaurant funds or change the table. Details and examples are in [Service recovery](design/SERVICE_RECOVERY.md).

## Activity directory

All 78 activity IDs use the role prefix, a hyphen and the suffix below. For example, `dishwasher-scrape-waste` uses the trash game. The 15 minigames share validation across roles. Both kitchen roles use prep.

| Role prefix | Game | Activity suffixes |
|---|---|---|
| manager | staff | lineup-deployment, operations-board, labor-breaks, guest-recovery, coaching-intervention |
| manager | dispatch | seating-throttle, comp-void-control, sanitation-walk, incident-command, incident-reconstruction, close-control |
| server | order | party-pre-read, contextual-greeting, menu-interview, seat-order, allergy-confirmation, two-bite-check, recovery-conversation, dessert-check-read, split-payment, checkout-handoff |
| server | pour | beverage-discovery, pour-setup |
| server | tray | course-conductor, tray-route, delivery-seat-match, attention-circuit |
| dishwasher | rack | intake-triage, rack-geometry, pit-priority, clean-distribution |
| dishwasher | trash | scrape-waste |
| dishwasher | scrub | soil-treatment, machine-setup, cycle-cadence, clean-inspection, specialty-ware, pit-close |
| dishwasher | spill | breakage-containment |
| dishwasher | maintenance | preventative-maintenance |
| chef | prep | line-check, ticket-rail, call-acknowledgment, pickup-orchestration, refire-recovery, yield-order-guide, kitchen-coaching |
| chef | inspect | plate-inspection, taste-calibration, availability-control, haccp-decision, waste-review |
| cook | prep | product-rotation, mise-plan, knife-prep, batch-scaling, station-setup, allergy-lane, plating-assembly, clean-as-you-go, equipment-anomaly, station-handoff |
| cook | sear | heat-control, doneness-read, pickup-sync |
| host-busser | seat | reservation-graph, wait-forecast, arrival-dialogue, seating-graph, escort-handoff, table-combine, room-scan |
| host-busser | reset | prebus-circuit, stack-balance, reset-sequence, spill-containment, closing-room |
| host-busser | restock | restroom-entry-standard |

## Cleanup and operating costs

A career shift persists one workload in SQLite. Rehearsals retain their fixed timer. All amounts are cents. A snapshot during closing can look like this.

```json
{
  "shift": {"state":"closing"},
  "cleanup": {
    "dishes":10, "trash":5, "spills":0, "maintenance":0,
    "workers":2, "perMinuteCents":400, "overtimeCents":600, "penalty":0,
    "capacity":{"scrub":28,"rack":35,"trash":30},
    "relief":{"batches":2,"crewCents":300,"extraCents":540}
  }
}
```

| Source | Work created |
|---|---|
| Food delivery | Each diner adds two pieces of tableware to `cleanup.incoming`. Later courses and reorders add two per extra portion. Guests still have these pieces, so they cannot enter a wash or slow the kitchen yet. |
| Table cleared | The dessert check sends those pieces to the sink and adds one unit of trash per cover. The table reset picks up any late extras. Last call collects all leftovers before pricing relief. Each 24 cleared covers add a spill, each 64 a maintenance job. |
| Heat control or plating | Each cooking ticket adds one pan. Plating adds one rackable piece. |
| Knife prep or batch scaling | One dish and one unit of trash per completed ticket. |
| Equipment anomaly | One maintenance job. |
| Spill incident | A host gets the immediate containment ticket. Dish receives one spill for cleanup. |

Only tickets marked `context.cleanup` remove work. When a batch finishes, generate another ticket if its queue still has work. Filler jobs never reduce a queue. A worker may claim a cleanup ticket regardless of their duty slot.

| `context.cleanup` | Activity suffix | Units removed on completion |
|---|---|---|
| dishes | soil-treatment or rack-geometry | `2 + floor(mean score / 20)` groups of four pieces for scrubbing or five for a rack. Reserve one piece per other claimed or started load. Unopened tickets disappear if the sink empties. |
| trash | scrape-waste | `5 × (1 + floor(mean score / 20))` units, capped at the remaining count |
| spills | breakage-containment | One spill |
| maintenance | preventative-maintenance | One job |

Open one dish ticket per 24 pieces or fraction thereof, up to three simultaneous loads. Keep tickets already in progress when another worker finishes. The other queues normally have one ticket each. Distinct incidents can also create their own tickets. For every Cook and Chef step, including NPC work, subtract `clamp(floor((dishes + trash + 8 × spills + 8 × maintenance − 40) / 6), 0, 18)`. The snapshot exposes this deduction as `cleanup.penalty`. The individual step reports the applied value as `pressure`. The final cleanup receipt includes `cleared`, `kitchenBefore` and `kitchenAfter`.

**Small loads.** When a fresh scrub ticket has `rackSteps`, offer **Quick rack** beside **Scrub**. Send `dishMethod: "rack"` with the visual `task.claim` to switch the same ticket to two sorting rounds. A regular claim keeps three scrubbing rounds. Recheck the load and ownership on the server. Return a conflict and refresh if another player has claimed it, if there is already a rack, or if another arrival has taken the sink over 24 pieces. A handoff preserves the chosen activity and progress.

`cleanup.pans` is a subset of `cleanup.dishes`. Scrubbing handles pans first, then tableware. Racks can only handle tableware. Both methods train the corresponding skill normally and return the actual `cleared` count, including `pansCleared`. With 11 pieces and three pans, a good quick rack clears eight pieces and leaves three pans. A good scrub can finish all 11 in one visit. An early wash still earns full action XP.

**Example of a kitchen bottleneck.** Clearing the first 24 covers produces 48 dishes, 24 trash and one spill. Weighted work reaches 80, so the kitchen loses 6 points per step. A dishwasher who scores 80 on a rack clears 30 dishes. The next kitchen step loses only 1 point. Clearing the spill reduces the deduction to zero.

### Last call

In a live walking shift, `shift.manualClose` means the clock counts up. A player owner or on-duty Manager has `shift.canClose`. If neither is clocked in, any employee can act. All employee players can operate the door in NPC shops. Send `shift.door {locked:true}` and check `shift.doorLocked`. The queue leaves, new arrivals stop and occupied tables continue. Send `{locked:false}` on the same command to reopen.

Once locked and every party has finished, send `shift.close {}`. Work switches to `closing`. Cleanup tickets retain progress. The titleholder can leave a closing crew behind. Leaving during service as the final employee instead forces unpaid parties to walk out and charges relief immediately. An accidental disconnect locks the door and allows 90 seconds to return.

- Charge the facility $2 per elapsed minute and $1 per elapsed minute for each clocked human employee, including the owner on duty. Guests and NPCs add no labor. Accumulate elapsed milliseconds and round each cost category once to the nearest cent. The current rate is zero outside closing.
- Authenticated heartbeats maintain presence. On silent timeout or server restart, stop billing at the last saved heartbeat. Do not charge a crew for offline hours.
- After the final exit, relief charges $1.50 per remaining batch. Price each load at 80 quality. Start with `scrubs = ceil(pans / 24)` and fill any spare space with tableware. The total is `scrubs + ceil(max(0, dishes − 24 × scrubs) / 30) + ceil(trash / 25) + spills + maintenance`. In live walking shifts, the final exit settles immediately. Timed simulations still allow 36 seconds per batch for up to three minutes.
- Settlement posts separate `closing-labor`, `closing-facility` and `closing-relief` rows for positive costs. Apply them to treasury once within the same transaction as the ordinary shift ledger. When cleanup crosses midnight, charge daily fixed upkeep once on each service date and book shift receipts and overtime on the actual closing date. Accrue the $310 hourly operating baseline until service ends. A 90-minute shift costs $465 before extras. One employee staying one minute longer to clean adds $3.

**Example of the decision to stay.** Two employees each spend one minute closing. If one stays another 20 seconds to finish the final batch, total overtime is $5.00. If both leave at one minute, the house pays $4.00 in overtime plus $1.50 for relief. Staying saves $0.50. At 30 seconds the two choices cost the same.

## Verification

Build the server and run the focused tests from the repository root.

```sh
node node_modules/typescript/bin/tsc -p apps/server/tsconfig.json
node --no-warnings --test tests/visual-tasks.test.mjs tests/cleanup.test.mjs tests/career.test.mjs tests/service-recovery.test.mjs
node --no-warnings --test tests/working-hours.test.mjs tests/drink-pickup.test.mjs tests/hygiene.test.mjs
node --no-warnings --test tests/burners.test.mjs tests/practice.test.mjs tests/egg-timer.test.mjs tests/cut-doneness.test.mjs tests/protein-orders.test.mjs tests/whole-cuts.test.mjs
node --no-warnings --test tests/duty-xp.test.mjs tests/rested-xp.test.mjs tests/commute-xp.test.mjs
```

[Visual tests](../tests/visual-tasks.test.mjs) cover all games, invalid inputs, phase replay, perks, assistance and NPC handoffs. [Cleanup tests](../tests/cleanup.test.mjs) cover parallel work, pressure, handoffs, logout, orphaned sessions, restart, overtime and a month boundary. [Career tests](../tests/career.test.mjs) cover daily receipts and deferred settlement.

Run `node tools/three/menu-fixture.mjs --render` to check that releasing the start button leaves the pan cooking and switching practice slots preserves heat. Run `node tools/three/pan-fixture.mjs --shared --render` to check reopening a live pan, switching on a full range and retaining its turn angle. Run `node tools/three/portion-fixture.mjs --render` to check the board, results and drawer. [Whole-cut tests](../tests/whole-cuts.test.mjs) cover mixed shipments, guide alignment, ingredient credits and batch replay. [Stock tests](../tests/protein-orders.test.mjs) cover authorization, deliveries, purchase retries and two cooks racing for the last portion. [Cut tests](../tests/cut-doneness.test.mjs) check what the cook sees before and after heating, how browning varies and that the dial stays idle. [Timer tests](../tests/egg-timer.test.mjs) cover crew contention, wind duration, access, clock-out and built-in equipment.

With Godot staged and `GODOT` set to its executable, run `node tools/three/order-fixture.mjs --render` and `node tools/three/recovery-fixture.mjs --render`. They use isolated in-memory restaurants. Inspect `run/models/career-expensive.png`, `career-deadline.png` and `career-recovery.png` for the ticket preview, step countdown and manager confirmation.

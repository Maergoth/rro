# Live activities and shift cleanup

## Play a table

Walk the floor in first person with **WASD**. Aim at a table or station. Approach its working side and press **E** when prompted. A missed attempt briefly marks the available positions. Pick an action with the arrow keys and **E**, or click it. **N** opens [private notes for orders and split checks](CAREER.md#notes-and-pos) and **C** shows your [profession](CAREER.md#character-growth) and performance. Reading a sheet never pauses cooking or guest waits.

### Customize your shift HUD

The shared header follows you at home, on the street, at a table and on shift. Use **C** for your character or **I** for Inventory, including **Fishing** and **Catch**. Open **Tab** to see the controls for your current activity.

On the phone, open **Utilities → Options → Graphics → Edit UI**. **Overall scale** changes the size of the interface. Choose **Shift**, **Street**, **Home**, **Dining** or **Bag** to adjust individual panels. The header is shared across activities. Both scale controls cover 75% to 150%. Large panels shrink to fit small screens.

Drag a panel across the grid. Mint guides mark edges and red guides mark the center as it snaps into alignment. Hold **Alt** to drag freely. The arrow keys nudge by one pixel, or ten with **Shift**. Resize with the mouse wheel, the gold corner grip or **−** and **+**. Use **Move panel** to get the controls out of your way.

**Physical** starts on the left and **Mental** on the right. Low meters show their names and remaining points even when the game is muted. Choosing an occupied corner with an anchor button swaps the meters. Free dragging moves just the selected meter.

- Each meter can appear **Always**, **After a cost** or at **Low only**. Both appear in the Shift menu and during exhaustion. A meter at or below a quarter of its maximum always appears on the active floor.
- **Essential only** hides routine prompts. You can still press **E** and see clock-out, washing, recovery and timer cues. **Handoffs only** skips nearby coaching and keeps direct messages when another employee greets your table.
- **Copy active role** copies the layout from the role you’re working into the selected role. **Reset role** restores its defaults. **Save layout** applies all edits and remembers them on this device in `user://shift-hud.json`. Changing duty loads that role’s layout. **Cancel** or **Escape** discards unsaved edits. A failed save leaves the editor open so you can retry.

### Working the floor

[Choose a crew slot](../apps/server/src/crew.ts). Working bar wells add [Bartender](design/BARTENDER.md) slots. Read the printer and mix at the well during service. For drills, [sit at a dining table](#train-during-open-service). A working owner takes a regular seat, keeps the property controls and earns XP from the same tickets as the rest of the crew. The title grants no separate actions or XP.

**Seating a party.** At the stand, use the section colors to see expected coverage. **Empty**, **Sat** and **Blocked** describe availability. NPC hosts avoid blocked tables. A player can override that mark. A table occupied by a seated employee stays unavailable until they stand. A bar stool counts as its own place in the bartender’s section and can join a neighbor for a party. Choose a table and lead the guests there. Drag a menu to each seat. Guests notice the wait and how far they have to reach. Stepping away preserves the reservation and menus already placed. A clocked-in Server with free hands can choose **Read guest menu** at the stand to browse a physical copy.

The [turnover board](../artwork/review/career-host-turnover.png) reflects what the Server left on the table. Clear remaining plates to the tub, then wipe each place. Lay a runner for a spotless party. An unfinished reset at closing cannot erase the tip and review from a paid check with no requests outstanding. Unfinished work earns no automatic credit.

Follow the table number through arrival, greeting, drinks, optional appetizer, main order, prep, cooking, plating, delivery, check-in, optional dessert, payment and reset. Greet within two minutes. Take refills while guests eat. Both the main and repeat order chains carry `handoff` in the snapshot and final acknowledgment. A server finishing an order sees **Cook next**. A chef finishing plating sees **Server next**. A standalone PvP challenge, cleanup ticket or practice round has no handoff.

Use `party.order.mains` for the menu offered on arrival, `main` for the selected meal and `quantity` for the number of plates the kitchen must produce. Individual diners choose one item at a time. The server groups matching dishes for different seats. A pair creates two heat-control tickets. The first completed plate shows **Other plate pending** until the second is ready. Both cooks feed one plating ticket. Reset posts the review only after all extra requests finish. If one is outstanding, the reset shows **Guest request pending** and the party stays in `servicePhase = "last-request"`. Finishing the last request then releases the table and posts exactly one review.

For a multi-step dinner tray, successful prompts, checks or placements share that ticket’s normal health cost. A failed step or a spilled tray still costs a full attempt. While guests read the menu or your batches cook, use the first aid kit for physical health and the walk-in or service pad for a mental break.

**Visit cap.** Measure one real hour from admission for all parties, including visiting players. Reorders and reconnects leave that deadline intact. Clear unfinished work, claims and pans on departure. Preserve already paid results once and leave unpaid work as a walkout. Return the physical table through turnover.

Live work comes from arrivals, orders, repeat requests, incidents, actual cleanup and equipment faults. An empty queue can stay empty. Start a job at its station, cover a teammate or resume a claim. **Return ticket** or **Esc** hands unfinished work back. An unattended pan keeps cooking until someone takes it over or it burns. Anyone can help at dish, with performance based on the task’s role and the worker’s training.

**Stay at the station.** The [activity screen](../apps/client-godot/scripts/activity_round.gd) can start the next dish load, another conversation at the same table or the same prep, plating or pour job at the same spot. Only unclaimed work already waiting when the ticket clears qualifies. A correction, exhaustion or a blocked action stops the sequence. Pickups, changes of station and starting heat always require a separate action.

**Finish a ticket.** After the last guest reaction or correction, the final result stays open until you click **Continue** or press **E** or **Enter**. Later arrivals leave it in place. At the grill, continuing takes you back to any remaining orders.

**Recover on shift.** Use the first aid kit near the light switch to restore five Physical Health. Take a mental break in the walk-in or on the service pad by the dumpster to restore five Mental Health. You can use either treatment once per minute. At zero health you can still walk to care. Unfinished jobs return to the queue while hot pans keep cooking under your name. Both [health balances](../apps/server/src/vitals.ts) carry across shifts. Each day restores 10% of what you’re missing, including days away.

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

1. Greet the party promptly. Most NPC tables can give their opening drink order immediately. Guests studying the menu can take 60–120 seconds from seating. Listen for each seat’s choice and check IDs when prompted. Coffee defaults to hot. Guests specify cold coffee and the temperature of black or mint tea. Mixed drinks go to the [well](design/BARTENDER.md) when available, including nonalcoholic mixes. Ordinary soft drinks stay at the drink station. Drink Forgiveness can defer drinks to the food tray.

   During **Greet**, hover or use the arrows to see the guest smile or frown. Choose two different lines by clicking, pressing E or Enter, or using 1–4. Two smiles add four satisfaction points. Two frowns cost four. A mixed reaction leaves satisfaction unchanged. The party remembers the impression on later orders.

   Follow the speaking guest. Move the pointer down to use the tablet or the notepad (**N**). Looking down stops eye contact. Move back up to look at the speaker. Enter notes by hand. At the fixed POS or on a subscribed tablet, select the table, enter each seat’s items and send the course together. The greeter keeps the table tip even if someone else runs the tray. See [Notes and POS](CAREER.md#notes-and-pos).

   If you break off an order while the guests are speaking, the party loses 4 satisfaction. Leaving after the greeting while they read is fine.
2. Take any appetizer order after drinks. Serve it before taking each diner's entrée and side in one request. Keep the pointer over their words for up to a 10% service bonus. Listen for the finish, toppings and any changes to the side. Pull [prepared ingredients](#prep-ingredients) first. Slice missing types only. A pair of mains needs two [portions](#order-kitchen-stock) and two free burners to cook simultaneously. The last completed pan opens plating.
3. An employee’s `pass` list shows actual food at the counter. Each row carries `table`, `partyId`, `course`, `courses`, `name`, `cut`, `side`, the pending `drink` or null and numbered `plates` with `ready` and `readyAt`. A partially finished pair shows `waiting` and an empty `taskId`. At `plating` the ID selects the Chef ticket. At `ready` it selects the Server ticket. Confirm `claimedByCharacterId` before trying to claim it. The heated pass shows cooked food and ready plates. Hot sides waiting at the range sit on the narrow rear rail. Cold prep stays at prep. The action list hides zero-ready rows. The full kitchen queue still includes unfinished seats. A ready plate can leave while a different ticket for the same table is still cooking. The badges are whole seat numbers, and both POS layouts sort those numbers ascending.
4. The Chef plates the order. Balance plates and any deferred drink together. Move the heavy side toward the center. At the table, give each order to its guest from memory. Collect a drinks-only order at Drinks before going to the table. The pass row disappears on delivery.
5. Check back two minutes after the main arrives. Eating time starts at delivery, so a late check adds no second full wait. Watch for guests finishing their meal. Handle optional dessert, refills and extra orders before collecting payment. Visits last up to one hour. The same service targets apply throughout the day.
6. Select **Print check** at the register and take the bill to the table or bar seat. A service tablet lets you present it directly. Choose **Present check** to hear the split and receipt request. Make any corrections at the POS. Print a new copy after changes if you use paper.

**Stage drinks.** Keep each pour at the fountain or redo the current drink. Collect up to four drinks on a small tray from the drinks station or eight on a large tray from the pass. Each plate uses two spaces. Sibling tickets are reserved during balancing. Releasing the load returns those tickets together. The bar has a separate eight-position pickup rail. Collect the glasses you need from the runner’s side.

**Split deliveries.** Match seats to the actual table as seen from your approach. A diner who passes a misplaced glass to its intended guest completes that delivery. A rejected glass stays on the tray. A partial delivery records the seats already served. Finish the rest of the same round or course within 60 seconds of the first saved handoff, including when several runners are involved. More than 60 seconds costs four service points once. [Split timing](../apps/server/src/service-pass.ts) is separate from the order deadline and time under the lamp.

**Recook.** At the heated pass choose **Recook**, the table, the plate by seat and **Spilled** or **Poor quality**. The [server](../apps/server/src/checkin-requests.ts) rechecks the place setting and stock. A cleared or already replaced plate cannot be requested again. The replacement keeps the original order time and seat. Collect the remake for delivery without a second guest charge. If sold out, offer a substitution or remove the item from the bill.

**Carry one tray.** The tray follows the worker’s heading and stays level when they look up or down. In live walking shifts, send `floor.pickup {taskId}` at the service station for a `drinkOnly` ticket. Check the carrier and `context.drinkCarried`, walk to the table and claim the seat activity there. For food, balancing the plates advances the ticket to the carrying phase. The [tray](../artwork/review/career-tray-carry.png) stays with one worker. Releasing a drink returns pickup to the station. A hard fall discards a spilled drink and sends a remake to Drinks. For spilled food, send dishes to the pit, replate cold courses and recook mains only from available stock. A shortage hurts the review. Charge the original order only once.

**Restroom upkeep.** At the opening drink order, each ordinary NPC diner has a 45% chance to take a restroom break 4–16 minutes later. They wait for a gap in service and use the room one at a time. Their place, plate and glass stay at the table. A blocked room postpones visits. A neglected restroom can lead to a reported clog.

**Check supplies at the sink.** The host/busser gets separate tasks for the basin and dispensers. Check toilet paper, towels and soap individually. Each starts with 24 uses. A guest trip uses all three, while washing hands uses soap and a towel. Restocking comes due at 12 uses and basin cleaning at 16. Early maintenance gives no task credit. Supplies and dirt carry over to the next shift, including after paid closing cleanup. See the [persistence test](../tests/sanitation.test.mjs).

**Wash between jobs.** Players and NPCs accumulate hand soil privately. Menus add 5, ingredient prep 12, restocking 25, routine wiping 40 and spill cleanup 60. Dirty dishes, raw meat, trash, drain repair and restroom cleaning set it to 100. Time adds one per 15 seconds of service. At 80 the worker sees a reminder. Walk to a stocked restroom sink or the dish station, select **Wash hands** and stay for five seconds. Watch the washing animation. Moving away interrupts the wash. There is no separate cash or XP reward.

**Food handling.** Each course tracks the highest exposure during preparation and handoff. Spilled or returned orders are discarded. The worst exposure actually delivered determines one illness roll at departure. Risk is zero through 50 soil and rises linearly to 5% at 100. A complaint costs 24 satisfaction and 24 food review points and caps the review at 1.5 stars.

**Checking drinks.** Each NPC diner [decides once](../apps/server/src/meal-sequence.ts) whether they want a second drink. The chance is about 75% for a quick meal or time-sensitive guest, 85% for an ordinary visit and 92% for a birthday or date night. The menu and remaining budget must allow the drink. Each glass gets its own `servedAt` and `emptyAt` on delivery. A 300 mL glass usually lasts 6–11 minutes.

Choose **Check on guests & refills** when a glass is **half full or lower**. One request groups every present diner who wants another eligible drink and has reached that mark. If only one qualifies, take just that order. Skip guests in the restroom and never refill alcohol automatically. The ticket reserves each included seat so the same request cannot fire again with dinner. Only delivery refills the glass. New dinner refills stop five minutes before the visit limit.

### Set the menu

The [recipe directory](menu/index.html) maps 210 choices into 16 slots. The owner before opening and the working owner, Chef or Manager in service can [choose recipes](../artwork/review/menu-prices.png). Keep slot IDs stable for tickets and send `variations[slot]` as the chosen recipe ID. Set `prices[slot]` in cents from 0 to 6,000. A main adds the supplement to the regional base and band. Other prices are direct. Sides stay included.

Use the menu preview with `covers` from 1 to 80, default 24, for the [hourly forecast](../artwork/review/menu-profit.png). Each plan returns `laborCents`, `overheadCents`, `revenueCents`, `suppliesCents`, `profitCents` and `breakEven`. Zero break-even means the plan cannot cover costs within the forecast. Refresh when dishes, prices, band or guest count changes. Previewing leaves existing orders alone.

## Prep and training-only shifts

Read the shift snapshot before offering guest entry or station work. On a fresh player-opened shift, the first five minutes belong to the crew and count toward operating costs. Employees can clock in, change equipment and start drills. When an NPC coworker replaces an absent player, the original clock continues.

**Opening queue.** A party of two waits outside at 0:00. Three more guests join at 3:00. Admission can start at 5:00 and 5:10 respectively, with at least ten seconds between groups. Each party leaves if still waiting a minute after its scheduled entry. Until admission, `shift.openingQueue` reserves no table, starts no ticket or deadline and uses no regional demand. Each group keeps its ID on entry.

| Snapshot field | Client behavior |
| --- | --- |
| `shift.prepUntil` | Epoch milliseconds or null. Use server time for the countdown. When prep expires, normal service begins unless the crew declared training. |
| `shift.closedTraining` | While true, keep guest entry closed for the entire shift. No live work, income or loot. Normal expenses continue. |
| `shift.trainingAvailable` | The shift is in prep and the restaurant’s monthly allowance remains available. Check worker permission separately. |
| `canDeclareTraining` | The clocked-in titleholder or Manager may declare training now. The titleholder can work any duty. |

During prep, send `POST /v1/shift/training` with `{shiftId}` once the crew decides to close for training. On `{closedTraining: true}`, end training one hour after shift start. The allowance belongs to the restaurant and follows the scheduled start month in New York. Switching workers never grants another use. Starting a personal drill does not consume the allowance.

**Check.** Open a restaurant. At 4:59, an authorized worker can still declare training. At 5:00, a normal shift opens and can no longer switch. Keep ordinary service open through minute 61. For a declared hour, check that the regional pool loses no diners to that venue, visits remain blocked, the crew can equip and practice, the ledger contains operating costs and no second declaration is available that month.

## Train during open service

Clock in during prep, open service or a [training-only shift](CAREER.md#prepare-for-service). Finish or release claimed work, including hot pans, and set down tools and supplies. Approach an empty dining table and press **E** to sit. A bar stool cannot host a drill. Press **T** for Training while seated. You can close the training panel and remain seated. Press **E** to stand and release the table before taking live work. Guests keep arriving during open service.

In **Menu training**, read the dish and drink under **Study**. Choose a station, pass each step in order and retry missed steps. Practice uses the live recipes and grading rules without using stock or creating a sale. Drills pay no immediate XP. Clocked time earns the posted wage. The first successful exercise of a shift fills your [rested XP](CAREER.md#rested-xp) to 1,000 for live work.

**Practice by role** lets you cover any job without changing your duty. Your table stays reserved when you switch jobs. Pick **Run a table** to balance a tray, deliver two meals and a drink to the right seats, then split the bill. The example uses the restaurant’s dishes, sides, drink and prices. No guest is charged.

| Role | What to practice |
| --- | --- |
| Host / Busser | Choose the smallest clean table that fits and set one menu per guest. Collect empty settings in the bus tub during a meal. After guests leave, clear every setting and wipe the crumbs. Match restroom supplies to their dispensers. |
| Server | Preview the guest’s reactions and choose two greeting lines. Enter the displayed table number, entrée, requested finish and side on the order pad. Click the guest after they finish to replay the order for free. Make a drink, load a tray, bring supplies to the right seats or divide a check into seat groups and send the requested receipt. |
| Dishwasher | Wash a dish, scour baked-on residue from a pan or wash a full rack before sorting it. Practice mopping, sorting waste and fitting the correct washer part. |
| Cook and Chef | Follow the prep guides at your pace. Cook on the practice burners or plate a whole dish. Follow the prompts for sides and finishing touches on that recipe. |
| Bartender | Measure a glass, build and garnish a cocktail or blend a frozen drink in the practice well. |
| Manager | Match tasks to roles or send help to the three most urgent stations in order. Cross-training uses the skills you learned in the job you’re covering. |

After a miss, read the correction below the station. **Retry step** repeats that part of the recipe. **Repeat drill** starts the pairing again from the first step. If a grade response is lost, **Retry check** resends the same work for the saved result. **Back** closes the exercise without releasing your seat.

Use `POST /v1/character/practice` for the common operations below. [Practice pans](#practice-on-several-burners) also have start and cancel requests.

| Operation | Request and result |
| --- | --- |
| Sit | Send `shiftId` and `sit` set to the table object ID. The [practice service](../apps/server/src/practice.ts) verifies distance, availability and the worker’s hands before reserving the table. |
| Browse | Send `shiftId` and optionally `roleId` for station `kinds`, the current `menu` and your `tableLabel`. A walking shift requires a seat before browsing or starting a drill. |
| Start | Add `kind` and a unique `requestId`. For a menu drill include `menuId`, `drinkId`, zero-based `phase` and the course number. For the duo, use `course: 1` for grilled tomato and `course: 2` for onion steak. An unnumbered drill practices the stand-alone main. Retry with the same request ID. Read `example`, `challenge`, `tableLabel` and `tableObjectId` from the sample. Subsequent drills reuse the table. A full room returns HTTP 409. |
| Check | Submit the same shift, role, sample `kind`, returned `example` and `inputs`. A spoken order also requires `tableNumber`. Keep the station key even if `challenge.kind` names a shared control, such as `scrub` for a pan. A repeated submission returns the first verdict. Only the first successful drill per worker per shift refills rested XP. |
| Leave | Send `{shiftId, leave: true}` to stand up. Retrying returns `{left: true}`. Disconnect, clock-out or closing also release the table. Discard the old sample and use a new request ID after release. |

**Passing an exercise.** Require `success` and `modifier >= 0`. Follow the sample’s `phaseCount`. For chef plating, carry the first sample’s `plating` selection into each later request. Pass every phase in order on the same station, dish, side, drink and course during one table reservation. Starting at the last phase gives feedback only. Prep and plating allow time to study the guides. Heat, blending and pours still use their station clocks.

**Rested XP fields.** Read `restedXp` from the preview, sample, verdict or the worker’s shift view. Previews, samples and grades include `restedClaimed` for the current shift. The verdict’s `restedGranted` reports the amount added to the reserve. A balance of 600 gains 400 on the first qualifying success. An already full reserve uses that shift’s refill and adds zero. A retry returns the recorded verdict. Display the returned balance rather than adding the grant again.

The shift snapshot lists `trainingTables` with `tableLabel`, `tableObjectId`, `characterId` and `displayName`. Use the object ID to mark the real furniture unavailable for guests. Verify with two workers and one spare table. The second worker cannot sit or begin a drill there. Release the first reservation and confirm the second worker can use that table. Neither wallet nor treasury should change from the drills.

In **Menu training → Order**, phases 0, 1 and 2 practice recognizing the main, side and drink. Use `recipe.orderPart` for the category, `recipe.options` for labels and `recipe.optionArtIds` for the current artwork. `challenge.target` indexes the filtered list, so a one-item menu always uses index 0. **Server → Take the order** uses the conversation and pad controls below. Replaying a practice line is local and never changes satisfaction. For other drills read `phaseCounts[kind]` on the selected course or `drinkChoices[].steps` at the bar. A drill starts only if its pairing and phase are still on the menu. Invalid selections cannot reserve a table.

### Make a drink

Select a drink in **Menu training** or open **Make a drink** under Server or Manager. Practice uses a private copy of the counter at your table. Follow the recipe in order and release each tap in the green band. The card tracks your measures as you go. For coffee, set the temperature, tamp the grounds and fill the mug. For tea, heat and fill first, then lower the bag and lift it in the green band. Choose **Redo** to empty the glass or **Keep drink** (**E**) to check it. A [working bar](design/BARTENDER.md) sends its mixed drinks to a practice well with the selected recipe, blender and garnish.

The [drink drill](../apps/server/src/practice-drink.ts) uses `kind: "pour"` and one graded phase for the entire drink. The menu’s `steps` counts actions at the selected station. For a fountain, read `challenge` and then `drink.more` in order. Submit one `inputs` array of `{inputs,elapsedMs}` records on Keep. Every tap must pass. A hot drink sends one record with `[0,temperatureC,pressureOrSteepMs,pumpMs]`. A sample with `drink.well` uses the bartender drill’s `{pours,blendMs,garnish}` and 85-point pass mark. Practice creates no live ticket, tray or stock charge.

### Practice on several burners

The [training camera](../apps/client-godot/scripts/practice_surface.gd) looks down on a separate three-burner practice view. Choose a practice portion, start a pan and compare it with the reference card. Press **F** or right-click to check temperature. Flip once where requested. Drag a quarter turn only for crosshatched steaks. Basting needs three sweeps and onions need a half stir. Practice and service both use the server’s elapsed time.

Select another practice burner or its dish name to start a second recipe. Switch back to find the first cut at its saved angle with more time on the heat. Training uses one dining table and up to three practice burners per trainee, capped by working capacity. Without a working surface it offers three. Every trainee has an independent copy of the range. Training leaves customer pans, live burner capacity, the floor camera and kitchen stock intact even when all live burners are occupied. Drills use standard medium cuts and the same recipe durations as service. **Retry burner** resets the selected attempt. **Reset grill** clears all practice pans. Leaving the station restores the player’s view.

Use `POST /v1/character/practice` for each operation. Keep a separate `example` and server start time for every pan.

| Operation | Contract |
| --- | --- |
| Request | The usual Cook `sear` drill includes `practiceBurners` and `panScale` in milliseconds per unit of heat. |
| Heat | Send `{shiftId,roleId:"cook",kind:"sear",example,startCooking:true}`. Read `{example,panScale,heatedMs}`. Retrying returns elapsed heat time from the original start. A full set of active burners rejects a new start with 409. |
| Finish | Submit the example with `inputs:[0,motion,flips]`. The server computes heat from elapsed time. The motion records a crosshatch turn, butter sweeps or onion stirring where applicable. |
| Back | `{shiftId,cancelCooking:true}` clears all practice pans and keeps the table. Leaving Training with `{shiftId,leave:true}` releases the table too. Neither action stops the [shared egg timer](#shared-egg-timer). |

## Notice a table and take a repeat order

A visitor can call for another dish from the end of the greeting until payment starts. High-touch NPCs ask once for another of their main after the first delivery. **Order more** and **Challenge** have separate rules.

| Decision | Game rule |
| --- | --- |
| Order another dish | Send `guest.reorder` with `{main: "special"}`. Use the menu offered when the guest sat down. An extra burger or butter-basted steak costs $8. An onion steak costs $25. Debit once and wait for delivery before ordering again. No challenge allowance is consumed. |
| Notice the table | A fixed roll from 1 to 100 belongs to this worker and this call. Reveal it when full seconds waiting + 20 per **Read the Table** rank reaches that roll. Polling and changing seats cannot reroll. Even an untrained worker can spot the call by second 100. |
| Read the cue | After the check succeeds, show **Glancing around** until second 40, **Looking for service** until 80, **Waving** until 120, then **Still waiting**. The greeter has priority. A human Server’s NPC partner waits at least 105 seconds on an unanswered call and observes the five-minute gap since the last visit while the greeter is on duty. |
| Answer | Any worker who spots it may select **Start activity** or **Start cover**. Preview has no effect. The first manual check at the table or claim of a spotted call records arrival and starts 75 seconds for intake. Returning the ticket preserves both times. Each full second of response beyond 120 costs two service points at intake completion, capped at 18. Use the larger loss from response, late completion, quality or misses. |
| Serve | The Server records the dish and side. The Cook slices any ingredient types still short, then grills each plate. When all plates are ready, the Chef plates them together and the Server delivers. Main and repeat plates never share a plating ticket. Hold payment in `awaiting-delivery` if necessary. Score and charge supplies for each Cook ticket. Prep adds a dirty dish and waste. Each grill ticket adds a pan. |
| Compete | Submit one `guest.challenge` at a time. Each accepted challenge uses one visit slot and charges once. Wait for cooldown before another request. A challenge cannot target a regular reorder. Reject an explicit quantity above one on `guest.course`, `guest.reorder` and `guest.challenge` without a debit. Preserve both plates on an existing paired ticket. |

Only the guest receives their live `order.reorder` status and response deadline. Filter join, HTTP and WebSocket data through `LiveService.view`. Reject a guessed call ID before the observer's check succeeds. Check again on claim. Once answered, the ticket is visible for handoff.

## Table checks and check-ins

Walk within reach of the table or grill and aim at it. Press **E** or **F** to pick an action. A check at a quiet table cannot answer a future request.

- `floor.check {spotId}` accepts a party ID or `kitchen`. In a live shift the server verifies distance and line of sight. Only the first ordinary interaction by each employee at the party’s table costs 1 satisfaction and 1 point of service evidence. Repeat visits and off-table work at the host stand, pass and bar are free.
- `table.checkin {partyId}` is the separate **Manager check-in** option. After the opening drink order, any nearby employee except the greeter can choose it directly. A prior visit by that worker leaves them eligible. Award 5 satisfaction and 5 service evidence once per party. A joined table shares the same receipt. Resolve the final review through the normal scoring rules.
- Read the current state on arrival. If the guests want to order, record the first response once and share the open ticket with the crew. **View ticket** opens a preview. Only **Start activity** or **Start cover** begins the game. Walking to a departed party never transfers a check to its replacement.
- At Kitchen, sample all of your pans and the Cook and Chef ticket times. Each checked time is a private, frozen reading that clears after seven seconds. In an activity, only cues already earned by this worker can appear above the station. The worker's pan takes precedence over table calls and kitchen warnings.

## Guests and feedback

A party reserves a reachable table or group of tables with enough seats. Floor plans vary. Harbor Light Grill seats 256 across the main dining room and a private room. A full house passes new NPC arrivals to the next eligible venue. A visitor needs a free table. Block moving or selling occupied tables.

[Live diners](../apps/client-godot/scripts/live_diners.gd) use the entrance and collision map to reach the reserved furniture. The table transform and seat anchors determine chair movement, posture and place settings. Drink delivery shows cups. Meal delivery starts eating. Departure sends the party back along its route. Walking, posing and returning a chair never advance a ticket. Mid-meal joins show diners already seated. Dishwasher wear and unrelated furniture changes leave occupied tables intact. Verify these cases with `tools/three/check-diners.gd`.

During a shift, use **C → Performance** to review recent work, tip attribution and bonus information. Live activities report outcomes. Practice gives an immediate grade. At clock-out, review your own performance and guest feedback. The [assessment](../apps/server/src/work-assessment.ts) uses completed work. See [how tips work](CAREER.md#shift-loot) and [how work affects reviews](CAREER.md#earn-reviews-and-recover-a-table).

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

**Work the stove.** Approach a range and press **E** for an [overhead view](../apps/client-godot/scripts/grill_camera.gd) of that appliance. **Grill orders** lists your hot pans there first, then waiting orders. You can switch pans even when all burners are full. To start a new order, claim it, select a cut and a free burner, then choose **Start grilling**.

Focus a pan to see the target color, internal temperature, grill marks and sides. `grillMarks` can be `none`, `parallel` or `crosshatch`. Only `crosshatch` enables rotating the cut. For a hot side, send `kitchen.side {taskId,phase}`. Its start time survives a switch or a later cooking stage. The final stage requires the side to be ready.

**Standard time.** Seconds at normal thickness to reach the target temperature, rounded to one decimal using the server’s heat targets. Butter-basted steak then takes 60 seconds of basting. Onion steak adds 60 seconds of basting and 90 seconds of stirring. Chicken always uses the fully cooked finish. Practice uses medium for these three dishes.

| Cut | Rare | Medium rare | Medium | Medium well | Well done |
| --- | ---: | ---: | ---: | ---: | ---: |
| House burger | 364.9 | 422.3 | 480 | 537.7 | 595.1 |
| Butter-basted steak | 364.8 | 422.4 | 480 | 537.6 | 595.2 |
| Onion steak | 319.1 | 369.8 | 420 | 470.3 | 520.9 |

**Estimate the return.** Think in terms of `baseSeconds × (1 + thicknessPct / 100)`. A medium butter-basted steak takes about 422.4 seconds at −12% or 537.6 at +12%. Allow time to wind the dial, travel back and look at the crust. Starting the pan leaves the [shared egg timer](#shared-egg-timer) untouched. The player decides whether to use it and enters their own duration. A hot pan keeps cooking regardless of the dial.

| Ordered dish | Cuts on the prep board | Actions on each burner | Plating order |
| --- | --- | --- | --- |
| House burger | Tomato | Flip the patty once. Finish at the requested temperature. | Burger |
| Butter-basted steak | Tomato and basil | Crosshatch, flip once and finish at the requested temperature. Start basting and sweep between the two dots three times. Lift the steak when the butter turns golden. | Steak, herb butter |
| Duo starter | Tomato | Finish the tomato at the requested temperature. | Grilled tomato |
| Onion steak duo | Onion, cheese and basil | Crosshatch, flip once and finish at the requested temperature. Baste as above. Start the onions and stir around the pan rim through half a turn. Lift at amber. | Steak, caramelized onion, basil |

**Grill quality.** [Temperature accuracy](../apps/server/src/grill-cooking.ts) starts at 100 and loses two points per degree Fahrenheit off target. Missing a required flip costs 20%. Each extra flip after the first costs 10%. The result scales the quality score after skill and equipment bonuses.

**Butter and onions.** On a timed success, use the same +8 starting modifier. For butter subtract `round(14 × abs(strokes − 3) / 3)`. For onions subtract `round(14 × max(0, 164 − degrees) / 164)`. The displayed match measures against 3 strokes or 180° even when the quality modifier allows a little error. The left and right arrows also work. Alternate sides for butter and keep turning in one direction for onions.

**Start.** For a claimed visual sear, send `kitchen.start` with `{"taskId":"task_a","phase":0,"applianceId":"range_1","position":2,"thicknessPct":-6,"handCut":false}`. The server derives the protein from the recipe and validates the claim, phase, appliance in reach, free one-based position and chosen bin together. The earliest valid start takes one portion and a burner. If another cook took the last piece, return 409 and ask for another selection. An invalid bin returns 400. On-foot players must explicitly select a thickness and source. Reject a duplicate start or stale phase. No rejected start takes a portion.

**Keep the cut.** Bind the pan to the appliance and free position. Assign the lowest unused display number and stamp the accepted start time. Return the pan label, `panScale` and the confirmed `portion` including `thicknessPct`. Keep that piece for the ticket across switches and handoffs. Basting, cooking onions and grilling the tomato course take no further meat. A repeat order needs fresh stock. NPC cooks use the same drawer. An attended sear occupies the active work slot and cannot be scored through ordinary `task.action`.

**Shared capacity.** Sum the installed furniture definitions’ `burners` values. Count installed surfaces in `operational`, `placed` or `worn` state with wear below 100. Both six-burner range models provide six each. Each range allows one active cook at a time and several unattended pans. A pan stays on the same appliance and keeps its display number even when another range is sold. Moving or selling a hot appliance fails. Finishing, burning, expiring or abandoning a pan releases that position. NPCs share the same physical burner pool.

| Source | What the client receives |
| --- | --- |
| Builder layout `kitchen` | Working `capacity` and `disabled` burner count. Show the total and flag repairs. |
| Shift snapshot `kitchen` | `appliances` gives each `id` and `count`. `burners` lists the active pans with `slot`, `applianceId`, `position`, `taskId`, `label`, `workerId` and `workerName`. `position` counts from one on that surface. `slot` is the kitchen-wide display number. |
| Live stove | Draw every pan on the matching appliance. `context.panArt` provides the dish and coarse heat stage. Individual readings, warning rolls and turning controls stay with the cook. |

**Time.** Browning equals `floor(elapsed server milliseconds / panScale)`. For meat, divide the thickness-adjusted time in milliseconds by target heat to get `panScale`. For later stages divide `stageSeconds × 1000` by target heat. Price and rivalry never speed up a cut. A pan burns at target + tolerance + 300. The live step deadline runs from claim or transition. Waiting to start the pan eats into that time.

**Switch cuts.** Selecting another hot pan sends `kitchen.focus {from,fromPhase,taskId,phase,rotation}`. Preserve both clocks, burners, readings, flips and portions. A cook can take over an unattended pan. An appliance already in use by another cook is unavailable. A free burner is needed only to start a new pan.

**Step away.** `kitchen.leave {taskId,phase,rotation}` frees the active work slot. Keep the same heat, claim, deadline and sensing roll. Start another task or another pan. There is no release or reset of hot cookware. A passing sensing check can identify each pan even over a different station game. Success chances are 0%, 45%, 75% and 100% across ranks 0–3. Early warning starts 125 browning units per rank before the good window. No worker sees another cook’s roll or future cue.

**Check and finish.** Tap the pan, press **F** or right-click for `kitchen.check`. The response includes internal temperature, flip readiness and a 10-second cooldown. `kitchen.flip` changes sides without finishing the step. **Finish** sends `kitchen.turn {taskId,phase,rotation,finish:true,action?}` and uses current heat. **Open grill** resumes an unattended pan.

**Failure.** Burn, deadline expiry or abandonment of an active pan advances that step once for 5/100. A missed step can lose the paid sale and hurt the review. A failed final step earns no XP. Hourly pay continues. Other pans keep their clocks. Returning a ticket before the pan starts is still allowed.

**Test.** Run `node tools/three/stove-fixture.mjs` for selection, side cooking, temperature checks, repeated flips, crosshatching and pan handoffs. `node tools/three/drink-tray-fixture.mjs` checks loading, balance and delivery for 1, 4 and 16 guests, plus a single refill. Both use disposable data. `tests/burners.test.mjs` covers competing starts and equipment changes.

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

Fast action clients use 50 ms action windows. The host orders inputs by accepted click time. Movement can settle every quarter second while the [world clock](performance/DEC20-SOAK.md#what-changed) still ticks once per second. First valid click wins each contested resource. The 150 ms collection allowance does not extend a cooking or scoring window. Resolve receipts independently. On a lost claim, discard predictions for that ticket and show one warning. Retain other actions. Test with `node --test tests/first-input.test.mjs tests/input-batches.test.mjs tests/burners.test.mjs`.

1. Preview `task.challengeKind`, `ownerRoleId`, `primary`, `phaseIndex`, `phaseCount`, `context.cleanup` and optional `handoff`. The table deadline `dueAt` already runs in the queue. Preview never starts a step timer or claims work. For `context.conversation` never expose the guest’s unrecorded answer on a ticket, tooltip or kitchen preview.
2. A visual claim returns `{taskId, claimed, offRole, rolePenalty, phaseIndex, challenge}`. The claimed task also exposes the challenge in snapshots. A character can actively work one ticket and leave other pans cooking while the crew has enough burners. An attended pan uses both one active work slot and one shared burner. Claiming the same phase again keeps the original clock and target. If a perk reserved the ticket, the worker holding the reservation must still claim it visually before playing. A perk such as Drink Forgiveness can instead defer the step until food arrives.
3. For ordinary activities read `challenge` as `{kind, seed, variant, target, sequence, tolerance, timeLimitMs, assist}`. Use the ticket’s phase count. The server checks every submitted phase. For a live conversational order show the line only while listening. A seen phase skips the line on reclaim. Wait for the server’s next challenge before showing the guest’s reaction. Never project a future line, hidden answer or correct modifier in feedback.
4. Send the current zero-based `phase` and an array of whole numbers. If a legacy caller supplies `action`, it must belong to that phase. Live play uses one scoring path. The server checks ownership, elapsed time and submitted inputs.
5. Replies include `success`, `score`, `outcome`, `softened`, `challengeModifier`, `pressure`, `completed`, `nextPhaseIndex` and score components. An ordinary accepted miss advances the phase. A `rewash` or `retrySort` response keeps the same phase and returns the board to finish. A stale phase, another worker’s claim, an impossible hold or malformed input does not. Read the next challenge from the current snapshot. A completed ticket disappears and the final reply includes `growth`. Table results also include `guestResult` with `dimension`, `delta`, `cents` and `served`.
6. Release or clock out to let someone else resume. A release retains earned step scores, phase, due time and visual mode. The next claimant retains the existing deadline. NPCs can complete unclaimed work during service. A paid order or rivalry challenge requires a visual claim in career play. Legacy controls remain available only for ordinary tickets that have never been claimed visually.

### Input and scoring

| Games | Inputs for one step | Result |
|---|---|---|
| live sear | Server timestamps for start and finish | See [live searing](#read-kitchen-timing). |
| practice sear | Server start, then `[0,motion]` | See [practice on several burners](#practice-on-several-burners). |
| Fountain · pour | Each tap uses `[slot, hold ms]` with a zero-based position in `mix.slots`. Plain soda uses slot 0. Setup without a recipe uses `[hold ms]`. | Target ms = portion in ml × ms per ml for that tap. A wrong tap loses 45 points. The tap order stays fixed across live steps and staff changes. [Practice](#make-a-drink) checks the whole glass on Keep. |
| Pour timing | Hold 0–5000 ms. | Reject reported holds longer than elapsed server time plus 250 ms. Outside the target window, subtract 22 plus one per 16 ms past the edge, capped at 58. |
| prep | 33 packed positions per ingredient | Swipe along each guide in recipe order. Either direction works. |
| inspect | One packed point per actual component in `parts` | Place every component within 60 pixels of its target. |
| tray with `balance` | One packed center per plate or drink | Balance the combined load. Several layouts can succeed. |
| tray with guest seats | One seat number per part, starting at 1 | Serve each item from memory. Identical plates are interchangeable. |
| greeting with `conversation.greeting` | Two different approach IDs | Choose two of `warm`, `playful`, `direct`, `formal`. Both choices count equally. The server applies the result once for the party. |
| order with `conversation` | `[choiceIndex, modifierIndex, laughAtMs]` | Use −1 for no modifier or no laugh. |
| order with `conversation.withSide` | `[mainId, modifierIndex, laughAtMs, sideId, sideModifierIndex]` | One submission per diner. Index changes within the selected menu item. Use −1 for an empty list and 0 for an unchanged item with options. |
| dispatch | Three indices from 0 to 4 | Match the displayed sequence in order. |
| reset | Four or five indices from 0 to 4 | Clear the table in the displayed order. |
| scrub, spill | [Sponge or mop positions](#clean-plates-and-spills) | Release both buttons to submit a machine wash, even with no contact. Wipes and spills require full coverage. None has a cutoff. |
| rack, trash | Destination indices 0–2, one per object in original order | Drag in any order. Clean storage uses the actual 1–3 washed pieces. Waste sorting uses the items shown. Wrong bins on live carry jobs return `retrySort` and keep the load in place. |
| maintenance | One replacement index from 0 to 2 | Fit the matching part. Drag the pointer to the green sector and release within ±14.3°. The client waits for alignment. The server validates the part and subtracts 40 for a mismatch. |
| menu recognition, staff or legacy order and seat | One zero-based option index | Match `recipe.options` for a menu order or one of three generic choices. A wrong choice costs 40 before assistance. |

**Slicing.** Remember the angle as the guide fades. A tap shorter than two pixels prompts a retry. The client submits even a short or missed drag for grading against the original guide. Use 960 × 440 local pixels for prep and plating. Pack integers as `y * 1024 + x`. For each ingredient resample its entire stroke to 33 evenly spaced positions by arc length. The [server](../apps/server/src/visual-tasks.ts) also accepts three samples from older clients. A clean cut covers at least 80% of the guide. Keep root-mean-square distance within tolerance, peak distance within 1.4 times tolerance, backtracking at most two pixels and excess travel `max(0, travel / max(1, progress) − 1.04)` at most 0.12. Report precision and coverage separately.

**Tray.** On a 960 × 460 board, the [tray](../apps/server/src/tray.ts) has center (540, 252) and radius 176. Keep each plate or drink completely inside and separate. Grade the distance from the load’s weighted center to the tray center. Accuracy of at least 90% is safe. A dirty tray increases spill risk when unbalanced.

**Seat memory.** Assign plates using the seat and speaker from the original request. Swap identical plates if that reduces corrections. For a wrong seat, diners spend one second noticing and two per place along the shortest route around the table. Use the longest route because diners can move dishes simultaneously. A four-seat table with one plate on the opposite side takes five seconds to correct. See [seat service](../apps/server/src/seat-service.ts).

For dispatch and reset, count every incorrect position, including repeated taps. The loss is `24 + round(30 × wrong / length)`.

Use active rivalry rank R, from 0 to 3. The larger of `orderCents` and `stakesCents` sets tier T. This keeps pressure on a premium dish through prep, grill, plating and service without charging again. Below 800 cents is tier 0, 800–1799 is tier 1 and 1800 or more is tier 2. A drink supplement posts once, on the bar ticket or the first delivery for Drink Forgiveness. The same drink never posts at both stations.

- Start with 230 browning units at the live grill or the drink’s `toleranceMs` at the bar. Multiply the final grill tolerance by `panScale` to get milliseconds. Subtract `15 × T`. Subtract another `20 × R` on Precision challenges only. For Server pours add 40 ms per rank of **Steady Pour** to both sides of the target. Orange fizz allows ±310 ms at tier 0 with two ranks. Sunset allows ±130 ms at tier 1 with no ranks.
- Outside the sponge games, a rival challenge or a tier 1–2 order has a separate step limit of `max(3500, 11000 − 2000 × R − 750 × T)` ms. On a timed meat flip, add `ceil(baseSeconds × 1120)` ms for the thickest possible cut at this finish. For other timed heat stages add `stageSeconds × 1000` ms instead. When `challenge.timeLimitMs` is positive, subtract `task.elapsedMs` to initialize the countdown on every snapshot. The server times each step from claim or the prior accepted input. Late input counts as a miss with a base loss of 40, even if accurate. A zero step limit normally leaves the ticket deadline in force. Scrub and spill have no deadline.
- Each permanent Luck point above 5 and each safety rank in the ticket’s duty adds 10 percentage points to the chance of halving a miss penalty in practice and service, capped at 100%. Round the halved penalty up. The server rolls that chance once per miss. Softening reduces the score loss. It leaves the missed step in the guest’s history.

Live steps start at 87. A failed action can score 5. Add the challenge modifier, [stat, gear and matching tree bonuses](CAREER.md#stat-weights-by-duty), furniture, accessory bonus and proficiency. Subtract lateness, fatigue, coverage and kitchen pressure. Clamp to 5–100. For games other than scrub and spill, each full second past the table deadline costs 2 points, capped at 30. House tasks lose 3 per full five seconds, capped at 28. Apply the [learned starter effects](CAREER.md#what-the-starting-skills-do) for the first or final step and for a correct match. Only trained perks that specify lateness reduce late penalties.

### Matching duty XP

[Clock in](../artwork/review/career-stock-duty.png) for a job to add 10% of completed matching work’s base XP to character XP. Check the active employee’s shift role against the ticket’s assigned job (`ownerRoleId`). Carry tenths between jobs and shifts per character. Covering earns normal XP and leaves the carry unchanged. For a live ticket use `max(8, round(score / 4))` before commute, rested or rivalry bonuses. Read `personalXp` and `dutyBonus` from the completion receipt. Role XP and skill XP receive no multiplier.

Both **Prep ahead** tabs use Cook duty and `round(quality / 10)` base character XP. A perfect batch pays 11 character XP to a Cook and 10 to a covering Server. Both earn 10 Mise en Place XP. No role XP, cash, commute, rested draw, reviews or loot come from the batch.

A completed table ticket earns 20 class XP in its job. House work, including cleanup, earns 10. All four groups within a job share one bar. Every 100 class XP or 1,000 personal XP grants one point usable in any job. Press **C → Profession** to choose a job, inspect its XP and follow a path on the [skill tree](CAREER.md#character-growth). Hover over the header for current progress and bonus details.

Each learned skill adds one character level. Unspent points do not increase it. Steady Pour, its Practice step and its Mastery step each count once. A character can learn [all 694 skills](ALPHA_CAREER.md#char-03--one-skill-web) across seven jobs. Equipment uses its own role requirement. Practice builds rested XP, which increases personal XP on live work without multiplying skill or role progress.

### Clean plates and spills

**Wash one piece.** Hold left and drag for a wide sponge, or hold right for a smaller scouring pad. Press the other button before releasing the first to switch tools. The last button pressed wins while both are held. Release both to run the machine immediately, even after missing the dish. For keyboard play, move with arrows, hold Space to scrub and add Shift to scour. Release Space to rinse. Live racks advance one piece at a time. The rack drill washes all three together before sorting.

**Read the stain.** Each dish keeps its plating time and residue through the table, tub and pit. Used grill pans go to the dish pit for hand scrubbing. Move the scouring pad back and forth with the right mouse button. Scouring applies three times the sponge strength on pans and twice on ordinary dishes. Most drying happens between minutes 5 and 45. Move off a dark spot and back for another pass. Faint marks will come off in the rinse, which removes up to 65 HP per spot. Stubborn marks return on the same piece with their remaining HP. A rewash earns no XP.

**Coverage.** The [wash station](../apps/client-godot/scripts/wash_station.gd) uses a 460 × 440 field. The sponge starts at 32 px and 100 power. Each point of Stamina or Dexterity above 5 adds 7 power on shift, up to 60 extra. Each **Deep Scrub** rank adds 8 px of reach and 12 power. The pad gives up 11 px of reach for twice the sponge damage on tracked live dishes.

**Input.** Read `challenge.stains` for actual HP, `power`, `scour` and `machine`. Send `x + 512 × y` with bit 18 marking a stroke start and bit 19 selecting scour. The server counts contact once per sample until the pad exits and returns. Supply at most nine input positions per original sample. Send `[]` for an empty rinse.

**Quality.** Speed influences the score without a deadline. The [server](../apps/server/src/visual-tasks.ts) scales the speed bonus by the amount of soil and the share removed by hand. A rinse that leaves residue saves the remaining HP for the next pass. Every cycle adds wear. Leaving more for the pump increases filter load. A filter service appears at 60 wear and removes 55. A breakdown at 100 requires repair. The load always contains the actual pieces washed.

**Spills and surfaces.** Take the mop bucket from the cleaning station, walk it to the spill, drag across every wet patch and return the bucket. One spill ticket clears one spill. A surface wipe or mop submission must reach every mark. There is no automatic rinse on the floor.

**Working surfaces.** When a station crosses its soil threshold the server opens one `dishwasher-clean-inspection` ticket with `context.surface`. This is a single untimed wipe using the same coverage rule. Start it at the affected area. At completion remove only that station's dirt and show `restored` sanitation points. A chair job belongs to the physical table ID. An active wipe holds those seats. A preview does not. A failed inspection cuts appeal in half for up to 24 hours. The closing bill removes 80% of remaining dirt on ordinary surfaces. The restroom sink and dispensers are excluded. Friend parties leave no new dirt or dishes. Food critics use ordinary appearances and tickets through payment. Their review reveals the table and puts greater weight on food. See [special visitors](CAREER.md#friends-and-food-critics) and [work areas and inspection rules](CAREER.md#keep-the-room-clean).

**Check.** Rinse a dark patch with more than 65 HP left. Confirm the same piece returns with 65 fewer HP on that patch. Clear it and verify the load advances once. Miss a wet spot on the floor and confirm the mop job stays open. A slow finish still counts without a late deduction.

## Paid orders and guest recovery

For the restaurant’s decision, see [Choose which order to save](CAREER.md#choose-which-order-to-save). The guest uses `guest.challenge` with `{challenge, intensity, dimension}` and an optional `targetTaskId` for their own untouched ticket. A standalone request creates a supplementary ticket. Payment creates work without changing satisfaction or review evidence. Keep the guest’s actual spend in `rivalry.costCents` separate from the base price in `context.orderCents`.

Charge each ordered upgrade once. A plate books its price at the grill. A drink books its price at the bar or on the first tray if deferred. The original tomato course is included in the duo. The ingredient estimate follows the recipe baseline. Editing what guests pay does not change that baseline. Deduct [prepaid portions](#order-kitchen-stock) before charging the balance. A good ticket earns its sale at departure. The price band applies separately per guest, locked at seating. Test the deferred case in `tests/crew-mastery.test.mjs` by switching from Premium to Value before the tray leaves.

For example, an Expert tasting request costs the visitor $60. Its $25 base price gives tier 2. The defending chef has 3.5 seconds per plating step. The sale requires no misses, an average of at least 70, and less than one full second of lateness. A completed dish uses $20 of supplies even if service fails. A successful dish earns $25 when the visit finishes, giving the restaurant $5 before shared costs. Abandoned visits earn no sale. A separate defense bonus uses a [rounded average](../apps/server/src/rivalry.ts) of 72, 76 or 80 at Light, Focused or Expert respectively.

At each table ticket completion, compare the score loss `max(0, 2 × ceil((70 − mean score) / 5))`, missed-step loss `3 × misses`, and lateness loss `2 × full seconds overdue`. Use only the largest. Multiply by 1, 1.5 or 2 for tiers 0, 1 or 2, round up and cap at 18. With no loss, an average of 80 earns one point of praise and 95 earns two, up to four per dimension per party. The server records these results in review evidence.

Use `party.recovery.eligible` to show a recoverable complaint to the on-duty manager. Read `options[].offset`, `costCents` and `affordable` before confirmation. A confirmed `manager.recover` takes `{partyId, choice}`, where `choice` is `apology`, `dish` or `comp`. Only the first accepted command can spend restaurant funds or change the table. Details and examples are in [Service recovery](design/SERVICE_RECOVERY.md).

## Activity directory

The [core catalog](../packages/game-data/core/activities.json) contains 88 working-duty IDs and 11 owner entries. The directory lists the seven working duties. The owner clocks in to a regular duty. Join the role prefix to the suffix with a hyphen. The [challenge mapping](../apps/server/src/visual-tasks.ts) maps these 88 IDs to 16 challenge kinds. Live well orders use the [dedicated mixing controls](design/BARTENDER.md).

| Role prefix | Game | Activity suffixes |
|---|---|---|
| manager | staff | lineup-deployment, operations-board, labor-breaks, guest-recovery, coaching-intervention |
| manager | dispatch | seating-throttle, comp-void-control, sanitation-walk, incident-command, incident-reconstruction, close-control |
| server | order | party-pre-read, contextual-greeting, menu-interview, seat-order, allergy-confirmation, two-bite-check, recovery-conversation, dessert-check-read, split-payment, checkout-handoff |
| server | pour | beverage-discovery, pour-setup |
| server | tray | course-conductor, tray-route, delivery-seat-match, attention-circuit |
| bartender | pour | pour, mix, garnish, blend, ice, restock, clean, glassware |
| bartender | tray | pickup, service |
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

## Hourly wages

Read `GET /v1/restaurants/{id}/wages` before clock-in. It returns role rates in cents per hour, `canEdit`, `locked`, `minCents` and `maxCents`. The owner can send `PUT` to the same path with changed rates, for example `{"rates":{"server":1650}}`. Accept whole cents from 1,000 through 7,500. Each shift copies its rates into duty slots. If an employee join includes a stale `expectedHourlyCents`, refresh the offer and let the employee decide again.

The shift accrues the rate of the clocked role. Changing duties closes one interval. Clock-out credits the accumulated wage plus pending tips once. Later confirmed tips go straight to the shared wallet on the worker’s account. Task completion awards progression. Check [the hourly rates, NPC coverage and tips](ECONOMY.md#hourly-pay).

**Daily service bonus.** A settled check qualifies a restaurant for $100 per open hour, up to $1,000 per world day. Regional reviews scale the pool to 75–100%. The share follows eligible worker-hours including NPC time alongside humans. Empty stations with relief disabled take no share. A player can earn at most $100 per hour actually worked. [Payout examples](ECONOMY.md) explain the day boundary, overlap and staffing. Wages, tips and the bartender’s share of bar sales are separate.

## Cleanup and operating costs

A career shift persists one workload in SQLite. Rehearsals retain their fixed timer. Amounts are cents. This closing snapshot shows the difference between the pit’s current contents and the relief crew’s batch sizes.

```json
{
  "shift": {"state":"closing"},
  "cleanup": {
    "dishes":10, "trash":5, "spills":0, "maintenance":0,
    "workers":2, "perMinuteCents":400, "overtimeCents":600, "penalty":0,
    "pit":{"machineId":"pit_1","dirty":10,"waiting":0,"clean":0,"stored":14,
           "dirtyCapacity":18,"cleanCapacity":6},
    "capacity":{"scrub":28,"rack":35,"trash":30},
    "relief":{"batches":2,"crewCents":300,"extraCents":540}
  }
}
```

| Source | Work created |
|---|---|
| Food delivery | Each ordinary setting adds two pieces to `cleanup.incoming`. The meal determines the plate residue. The smaller piece carries light residue. These pieces are still at the table and do not slow the kitchen. |
| Table cleared | In a walking shift, collect the settings in a bus tub. **Unload dirty dishes** at the pit transfers the pieces and one waste unit per cover. Friend parties leave no dirty settings. Clearing a fixed number of covers never creates a spill or fault. |
| Heat control | Each completed cooking ticket adds one pan. Plating starts the age of its place setting. |
| Knife prep or batch scaling | One dish and one unit of trash per completed ticket. |
| Equipment anomaly | One maintenance job. |
| Spill incident | An actual spill opens cleanup at the spill location. |

**Receiving and storage.** `cleanup.pit` identifies the active machine. Pick a working unit first, then the largest clean rack. Dirty dishes beyond the receiving limit wait in order. Washed pieces use clean capacity until put away, including stacks in transit. New loads reserve clean slots. If none are free, store a clean stack first. `stored` counts pieces put away this shift. The older `cleanup.capacity` values show commercial loads at 100 quality. The relief quote uses 80 quality.

| Installed [dish machine](../apps/server/src/dish-machine.ts) | Dirty side | Clean side |
| --- | ---: | ---: |
| Standard | 18 | 6 |
| Essential or Reclaimed | 21 | 7 |
| Endurance, Hospitality or Craftsman | 24 | 8 |
| Precision | 30 | 10 |
| High temperature | 36 | 12 |

**Load selection.** Each load contains one to three pieces. **Scrub dishes** prioritizes pans. **Wash a rack** takes tableware only. With up to 24 dirty pieces, some tableware and no existing rack ticket, `rackSteps` offers a fresh ticket the `dishMethod:"rack"` option. The server binds the pieces at claim. Completed pieces and rinsed residue survive a handoff. With enough clean slots, a second wash ticket opens at 25 pieces and a third at 49. The next wash can start automatically. Carrying a stack always takes a separate action.

| Work | Finish it in a walking shift |
| --- | --- |
| Clean dishes | **Pick up clean dishes** at the machine with `floor.pickup {taskId}`. Carry `context.cleanLoad` to the pass, or the service station if the restaurant has no pass. Choose **Store clean dishes** and drag each piece to its matching rack. |
| Waste | The sink, prep counter and pass have separate open cans. `cleanup.cans` provides their positions, counts and capacities. Each holds 12 units before overflow. Sort at the actual can to empty it and create a tied bag. |
| Bag | Pick up the bag beside its can with `floor.pickup {taskId}`. Carry it to an exterior doorway and choose **Take out trash**. `floor.unload {bagTaskId,x,y}` completes the trip. Wash hands before handling food. |
| Spill | Take the mop bucket from the cleaning station, clear every wet patch at the spill and return the bucket before changing jobs. |
| Maintenance | Service a worn filter at the machine or address the reported fault at its location. A broken washer needs a paid repair. |

**Kitchen pressure.** For each Cook and Chef step, including NPC work, subtract `clamp(floor((dishes + trash + 8 × spills + 8 × maintenance − 40) / 6), 0, 18)`. The snapshot exposes `cleanup.penalty`, and the receipt records `cleared`, `kitchenBefore` and `kitchenAfter`. With 36 dirty pieces, 12 waste units and one spill, the deduction is 2 points. Mopping the spill cuts it to 1. Washing three pieces brings it to zero.

### Last call

In a live walking shift, `shift.manualClose` means the clock counts up. A player owner or on-duty Manager has `shift.canClose`. If neither is clocked in, any employee can act. All employee players can operate the door in NPC shops. Send `shift.door {locked:true}` and check `shift.doorLocked`. The queue leaves, new arrivals stop and occupied tables continue. Send `{locked:false}` on the same command to reopen.

Once locked and every party has finished, send `shift.close {}`. Work switches to `closing`. Cleanup tickets retain progress. The titleholder can leave a closing crew behind. Leaving during service as the final employee instead forces unpaid parties to walk out and charges relief immediately. An accidental disconnect locks the door and allows 90 seconds to return.

- Charge $2 per elapsed minute of closing for the facility. Each human on duty, including the owner, still earns the posted rate for their role. Guests and NPCs add no closing labor. Accrue actual milliseconds and carry fractions of a cent across changes of duty. The closing rate is zero outside closing.
- Authenticated heartbeats maintain presence. On silent timeout or server restart, stop billing at the last saved heartbeat. Do not charge a crew for offline hours.
- After the final exit, relief charges $1.50 per remaining batch. The quote uses commercial loads at 80 quality. Start with `scrubs = ceil(pans / 24)` and fill any spare space with tableware. The total is `scrubs + ceil(max(0, dishes − 24 × scrubs) / 30) + ceil(trash / 25) + spills + maintenance + ceil(clean / 12) + tied bags`. In live walking shifts, the final exit settles immediately. Timed simulations still allow 36 seconds per batch for up to three minutes.
- Settlement posts separate `closing-labor`, `closing-facility` and `closing-relief` rows for positive costs. Apply them to treasury once within the same transaction as the ordinary shift ledger. When cleanup crosses midnight, charge daily fixed upkeep once on each service date and book shift receipts and overtime on the actual closing date. Staffed service accrues $77.50 in overhead per hour plus actual wages. One Server at $15/hour staying one extra minute to close adds $2.25.

**Example of the decision to stay.** A Host at $30/hour can finish the last load in 20 seconds. Staying costs $0.67 for the facility and $0.17 in wages. Leaving immediately costs $1.50 in relief. Staying saves $0.66.

## Verification

Build the server and run the focused tests from the repository root.

```sh
node node_modules/typescript/bin/tsc -p apps/server/tsconfig.json
node --no-warnings --test tests/visual-tasks.test.mjs tests/cleanup.test.mjs tests/career.test.mjs tests/service-recovery.test.mjs
node --no-warnings --test tests/working-hours.test.mjs tests/drink-pickup.test.mjs tests/hygiene.test.mjs
node --no-warnings --test tests/shift-prep.test.mjs tests/forced-recovery.test.mjs tests/restaurant-servings.test.mjs tests/table-checkin.test.mjs tests/host-service.test.mjs
node --no-warnings --test tests/dish-toughness.test.mjs tests/dish-machine.test.mjs tests/pit-carry.test.mjs tests/trash-cans.test.mjs
node --no-warnings --test tests/burners.test.mjs tests/practice.test.mjs tests/egg-timer.test.mjs tests/cut-doneness.test.mjs tests/protein-orders.test.mjs tests/whole-cuts.test.mjs
node --no-warnings --test tests/duty-xp.test.mjs tests/rested-xp.test.mjs tests/commute-xp.test.mjs
node --no-warnings --test tests/starter-ranks.test.mjs tests/service-bonus.test.mjs tests/bar-pos.test.mjs tests/bar-service.test.mjs
node --no-warnings --test tests/floor-access.test.mjs tests/spilled-food.test.mjs tests/dining-visit.test.mjs tests/dining-shift.test.mjs
```

[Visual tests](../tests/visual-tasks.test.mjs) cover all games, invalid inputs, phase replay, perks, assistance and NPC handoffs. [Cleanup tests](../tests/cleanup.test.mjs) cover parallel work, pressure, handoffs, logout, orphaned sessions, restart, overtime and a month boundary. [Career tests](../tests/career.test.mjs) cover daily receipts and deferred settlement.

Run `node tools/three/menu-fixture.mjs` to check that releasing the start button leaves the pan cooking and switching practice slots preserves heat. Run `node tools/three/pan-fixture.mjs --shared` to check two cooks on the same physical range. A seventh order must stay blocked while a cook takes over an unattended pan, switches burners and returns to the original turn angle and heat. Use existing captures for visual checks unless a rendered test is requested. [Burner tests](../tests/burners.test.mjs) also exercise disabled equipment and multiple ranges. [Live cooking tests](../tests/visual-tasks.test.mjs) check burns and [order tests](../tests/reorders.test.mjs) check abandonment. Run `node tools/three/portion-fixture.mjs` to check the board, results and drawer. [Whole-cut tests](../tests/whole-cuts.test.mjs) cover mixed shipments, guide alignment, ingredient credits and batch replay. [Stock tests](../tests/protein-orders.test.mjs) cover authorization, deliveries, purchase retries and two cooks racing for the last portion. [Cut tests](../tests/cut-doneness.test.mjs) check what the cook sees before and after heating, how browning varies and that the dial stays idle. [Timer tests](../tests/egg-timer.test.mjs) cover crew contention, wind duration, access, clock-out and built-in equipment.

With Godot staged and `GODOT` set to its executable, run `node tools/three/practice-fixture.mjs` for the seated role controls, interrupted orders, lost grade responses and **Run a table**. Run `node tools/three/order-fixture.mjs` and `node tools/three/recovery-fixture.mjs` for service. These checks use isolated in-memory restaurants. For visual review, inspect existing captures `run/models/career-expensive.png`, `career-deadline.png` and `career-recovery.png` for the ticket preview, step countdown and manager confirmation.

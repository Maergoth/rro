# Live activities and shift cleanup

## Play a table

Follow the table number through arrival, greeting, drinks, menu, order, cooking, inspection, delivery, check-in, dessert, payment and reset. Both the main and repeat order chains carry `handoff` in the snapshot and final acknowledgment. A server finishing an order sees **Cook next**. A chef finishing inspection sees **Server next**. A standalone PvP challenge, cleanup ticket or practice round has no handoff.

Use `party.order.mains` for the menu offered on arrival, `main` for the selected meal and `quantity` for how many plates to cook. A double order creates two heat-control tickets. The first completed plate shows **Other plate pending** until the second is ready. Both cooks feed one inspection. Reset posts the review only after all extra requests finish. If one is outstanding, the reset shows **Guest request pending** and the party stays in `servicePhase = "last-request"`. Finishing the last request then releases the table and posts exactly one review.

Select a ticket to preview its game. Press **Start activity** for your station, **Start cover** to help another station or **Resume** for a ticket you already hold. Finish all three steps or use **Return ticket** or Esc to hand off the remaining work. Your score uses your training for the task’s role and includes a coverage penalty when your assigned role differs. A server can stay at dish to clear a rush, but a trained dishwasher can usually clear a larger batch.

At home, use [Training](../artwork/review/career-menu-school.png) to pair one enabled meal and drink. Try the order, prep, grill, inspection, pour and tray stations before joining. Live tickets retain the party’s saved menu and show the dish, ingredients and sequence. See [the recipe table](CAREER.md#choose-which-order-to-save) for each target. Practice does not consume a ticket, supplies or shift time.

## Notice a table and take a repeat order

A visitor can call for another dish from the end of the greeting until payment starts. High-touch NPCs ask once for another of their main after the first delivery. **Order more** and **Challenge** have separate rules.

| Decision | Game rule |
| --- | --- |
| Order a round | Send `guest.reorder` with `{main: "special", quantity: 2}`. Check the **seated** menu. A House plate or special costs $8 extra, a tasting costs $25. Debit the entire amount once. Wait until delivery before asking again. No challenge allowance is consumed. |
| Notice the table | A fixed roll from 1 to 100 belongs to this worker and this call. Reveal it when full seconds waiting + 20 per **Read the Table** rank reaches that roll. Polling and changing seats cannot reroll. Even an untrained worker can spot the call by second 100. |
| Read the cue | After the check succeeds, show **Glancing around** until second 40, **Looking for service** until 80, **Waving** until 120, then **Still waiting**. The worker who finished the greeting gets priority in their queue. A human Server's NPC partner waits 105 seconds before covering an unanswered call. |
| Answer | Any worker who spots it may select **Start activity** or **Start cover**. Preview has no effect. The first manual check at the table or claim of a spotted call records arrival and starts 75 seconds for intake. Returning the ticket preserves both times. Each full second of response beyond 120 costs two service points at intake completion, capped at 18. Use the larger loss from response, late completion, quality or misses. |
| Serve | The intake makes one Cook ticket per plate. Both must finish before the extra Chef inspection, then a Server delivers. Main and repeat plates never share an inspection. Hold payment in `awaiting-delivery` if necessary. Score and charge supplies for each Cook ticket. Each Cook and Chef task also adds a dirty dish. |
| Compete | `guest.challenge` can carry `quantity: 2` only for new specials or tastings on a menu with doubles enabled. Round the unit price first. Commit both receipts or neither. Two tickets consume both visit slots. Neither ticket can target a regular reorder. |

Only the guest receives their live `order.reorder` status and response deadline. Filter join, HTTP and WebSocket data through `LiveService.view`. Reject a guessed call ID before the observer's check succeeds. Check again on claim. Once answered, the ticket is visible for handoff.

## Check in person

Click any table badge or choose it under **Locations**. WASD interrupts the walk. Press **F** near the destination for a direct check. The controls look the same whether or not a guest wants anything. A check at a quiet table does not pre-answer a future request.

- `floor.check {spotId}` accepts a party ID or `kitchen`. The server assigns reachable approaches to real furniture. Overflow parties and rooms without fixtures use neutral floor positions. The A* route respects doors, walls, collisions and walking speed. Manual range is 1.25 grid cells without wall or diagonal corner crossings.
- Read the current state on arrival. If the guests want to order, record the first response once and share the open ticket with the crew. **View ticket** opens a preview. Only **Start activity** or **Start cover** begins the game. Walking to a departed party never transfers a check to its replacement.
- At Kitchen, sample all of your pans and the Cook and Chef ticket times. Each checked time is a private, frozen reading that clears after seven seconds. In an activity, only cues already earned by this worker can appear above the station. The worker's pan takes precedence over table calls and kitchen warnings.

## Read kitchen timing

The due time of a Cook or Chef ticket stays on the server. Add **Pan Sense** and **Doneness Read** ranks up to three for the Cook. Use **Ticket Watch** for the Chef. At zero ranks the queue shows no timing clue. Otherwise each ticket gives up to 6 seconds of warning per rank, less a fixed offset of 0–4.95 seconds per worker. Show **Coming up**, then **Due now** in the last four seconds, then **Behind**. A paid challenge may still have a separate input deadline.

[At the grill](../artwork/review/career-pan-start.png), compare the browning cut to the plated example. In live service tap **Start pan**, then **Turn now**. Practice remains a single hold-and-release drill. Neither shows the numeric target.

**Start.** A worker with a claimed visual sear sends `kitchen.start {taskId,phase}`. The server checks the shared kitchen when the pan starts. Claiming a ticket alone reserves no space. Bind the pan to a free appliance and position, assign the lowest unused display number, stamp the accepted start time and return the pan label and scale. Reject a duplicate start, stale phase or a start without a free working burner. An attended sear occupies the active work slot. A live sear cannot be scored through ordinary `task.action`.

**Shared capacity.** Sum the installed furniture definitions’ `burners` values. Only operational or worn equipment below 100 wear contributes. Both six-burner range models provide six each. Two cooks on one range can start three each or divide the six however they like. A pan stays on the same appliance and keeps its display number even when another range is sold. Moving or selling a hot appliance fails. Turning, burning, expiring or abandoning a pan releases that position. NPC sears require a free burner and resolve in one simulation pass.

| Source | What the client receives |
| --- | --- |
| Builder layout `kitchen` | Working `capacity` and `disabled` burner count. Show the total and flag repairs. |
| Shift snapshot `kitchen` | Adds `occupied`, `available` and a `burners` array of active pans. Each entry has `slot`, `applianceId`, `position`, `taskId`, `label`, `workerId` and `workerName`. |
| [Board](../artwork/review/career-pan-shared.png) and [large kitchens](../artwork/review/career-pan-grid.png) | Show six slots per page. Show coworkers’ names publicly and keep heat readings, warning rolls and turn controls private to the cook. |

**Time.** Each pan’s browning value is floor(elapsed server milliseconds / scale). For normal plates the scale is 8 and a target of 950–2100 takes 7.6–16.8 seconds. A pan burns at target + tolerance + 300. With a paid or rival step deadline, use the smaller of 8 and timeLimitMs / burn threshold. The deadline runs from the start of the step. Waiting to start the pan eats into that time.

**Step away.** `kitchen.leave {taskId,phase}` frees the active work slot. Keep the same heat, claim, timer and roll. Start another task or another pan. There is no release or reset of hot cookware. A passing sensing check can identify each pan even over a different station game. Success chances are 0%, 45%, 75% and 100% across ranks 0–3. Early warning starts 125 browning units per rank before the good window. No worker sees another cook’s roll or future cue.

**Inspect and turn.** Tap the pan, press F or right-click for a 650 ms reading. When away, walk back to Kitchen for a seven-second snapshot with separate buttons for each pan. An in-person reading always works and gives up to 400 browning units of warning. `kitchen.turn {taskId,phase,action?}` uses the server’s current heat regardless of the last sample. The cook can turn an attended pan directly. After stepping away, the cook must be back at the stove and free of other active work. An attended success continues the ticket. An away turn reopens any remaining steps.

**Failure.** Burn, deadline expiry or abandonment of an active pan advances that step once for 5/100. A missed step can lose the paid sale and hurt the review. A failed final step earns no payout or XP. Other pans keep their clocks. Returning a ticket before the pan starts is still allowed.

**Test.** Run `node tools/three/sense-fixture.mjs --walk --render` and `node tools/three/pan-fixture.mjs --render`. Both use disposable data. Add `--shared` to the pan test to see two cooks, a full stove, repairs and a second appliance. `tests/burners.test.mjs` covers competing starts and equipment changes. The pan test accelerates heating and travel. The server tests in `tests/reorders.test.mjs` verify timing with a controlled clock. Check routing separately with `tests/floor-visits.test.mjs`.

Test with `node --test tests/reorders.test.mjs tests/rivalry-v1.test.mjs` after building the server. `node tools/three/guest-fixture.mjs --render` exercises both tabs in Godot.

## Client and server contract

Join via `POST /v1/shifts/{id}/join`, then authenticate and subscribe on `/v1/realtime`. Read `snapshot.tasks[]` and `snapshot.cleanup`. Use one command ID per input submission. Retry an unacknowledged command with the same ID. On validation failure, read the latest snapshot before submitting a corrected command.

Use the [synchronized clock and packet rules](ARCHITECTURE.md#realtime-contract). The example packs a claim, a prep sequence and a handoff within one second. Move inputs keep their order relative to station checks. The client renders from the ticket’s prepared steps while the [action bar](../artwork/review/career-network.png) awaits confirmation.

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

1. Preview `task.challengeKind`, `ownerRoleId`, `primary`, `phaseIndex`, `phaseCount`, `context.cleanup` and optional `handoff`. The table deadline `dueAt` already runs in the queue. Preview never starts a step timer or claims work.
2. A visual claim returns `{taskId, claimed, offRole, rolePenalty, phaseIndex, challenge}`. The claimed task also exposes the challenge in snapshots. A character can actively work one ticket and leave other pans cooking while the crew has enough burners. An attended pan uses both one active work slot and one shared burner. Claiming the same phase again keeps the original clock and target. If a perk reserved the ticket, the owner must still claim it visually before playing. A perk such as Drink Forgiveness can instead defer the step until food arrives.
3. Read `challenge` as `{kind, seed, variant, target, sequence, tolerance, timeLimitMs, assist}`. Seed ranges from 0 to 999999 and variant from 0 to 2. The ticket ID and step determine the target. A new worker changes the assistance. All three steps use the same game. Use the visible ticket’s prepared steps to draw the next challenge. The server checks each submitted phase.
4. Send the current zero-based `phase` and an array of whole numbers. The optional `action` must be one of the current phase’s actions. Omitting it chooses the first, controlled action. Choosing the second takes a risk. Neither changes the required inputs. The server checks ownership, elapsed time and the submitted inputs.
5. Replies include `success`, `score`, `outcome`, `softened`, `challengeModifier`, `pressure`, `completed`, `nextPhaseIndex` and score components. An accepted miss advances the phase. A stale phase, another worker’s claim, an impossible hold or malformed input does not. Read the next challenge from the current snapshot. A completed ticket disappears and the final reply includes `growth`. Table results also include `guestResult` with `dimension`, `delta`, `cents` and `served`.
6. Release or clock out to let someone else resume. A release retains earned step scores, phase, due time and visual mode. The next claimant retains the existing deadline. NPCs can complete unclaimed work during service. A paid order or rivalry challenge requires a visual claim in career play. Legacy controls remain available only for ordinary tickets that have never been claimed visually.

### Input and scoring

| Games | Inputs for one step | Result |
|---|---|---|
| live sear | Server timestamps for start and turn | See [live searing](#read-kitchen-timing). |
| pour, practice sear | One hold duration in ms from 0 to 5000 | Target 950–2100 ms. Outside the window, subtract 22 plus one per 16 ms past the edge, capped at 58. A hold longer than elapsed server time plus 250 ms is rejected. |
| tray, prep, dispatch | Three indices from 0 to 4 | Match the displayed sequence in order. |
| reset, scrub, spill | Four or five indices from 0 to 4 | Match in order. A correct but late scrub or spill cleanup scores −10 for the step modifier. |
| order, rack, inspect, seat, staff, invoice, budget, trash, maintenance | One index from 0 to 2 | Match the target. A wrong choice costs 40 before assistance. |

An accurate, on-time step earns +8. For an ordered miss, count incorrect positions, including repeated taps. The loss is `24 + round(30 × wrong / length)`. Targets contain distinct indices. `target` on sequence games is the first tap.

Use active rivalry rank R, from 0 to 3. The base order price in `task.context.orderCents` sets tier T. Below 800 cents is tier 0, 800–1799 is tier 1 and 1800 or more is tier 2.

- Hold tolerance in ms is `230 − 15 × T`. Subtract another `20 × R` on Precision challenges only. For Server pours add 40 ms per rank of **Steady Pour** to both sides of the target. A tier 0 pour with two ranks allows a 310 ms error in either direction. The base scrub and spill window is 5.6 seconds from the visual claim or last accepted step. **Deep Scrub** adds 0.4 seconds per rank to both on Dishwasher tickets.
- A rival challenge or a tier 1–2 order has a separate step limit of `max(3500, 11000 − 2000 × R − 750 × T)` ms. When `challenge.timeLimitMs` is positive, subtract `task.elapsedMs` to initialize the countdown on every snapshot. The server times each step from claim or the prior accepted input. Late input counts as a miss with a base loss of 40, even if accurate. A zero step limit leaves the ordinary ticket deadline in force.
- Each safety rank in the ticket’s duty grants a 1% chance of halving a miss penalty, rounded up. The server rolls that chance once per miss. Softening reduces the score loss. It leaves the missed step in the guest’s history.

The controlled base is 87 and the risky base is 42. Add the challenge modifier, [stat and gear bonus](CAREER.md#character-growth), furniture, accessory bonus and proficiency. Subtract lateness, coverage and kitchen pressure. Clamp to 5–100. Every full second past the table deadline costs 2 points, capped at 30. House tasks lose 3 per full five seconds, capped at 28. Apply the [learned starter effects](CAREER.md#what-the-starting-skills-do) for the first or final step and for a correct match. Only trained perks that specify lateness reduce late penalties. The rounded mean of three scores determines batch size. Risky nonfinal steps on route, precision or process jobs scoring 55 or less can cause a spill. Cleanup actions cannot create another spill.

A human completing a table ticket gets 20 XP in its primary skill. A house ticket, including cleanup, grants 10 XP. Every 100 XP grants one skill point in that primary. Spend it to raise its starting passive or buy a linked perk. The single starter point counts toward the three-rank cap on the chosen passive. A character who starts with Steady Pour can spend the points earned at 100 and 200 Drinks XP to reach ranks two and three. Practice via `POST /v1/character/practice` uses the same challenge generator and judge with no live ticket, payout or XP. Send `{roleId}` to list games, then `{roleId, kind}` for an example. Submit `{roleId, kind, example, started, inputs}` to check it.

## Paid orders and guest recovery

For the restaurant’s decision, see [Choose which order to save](CAREER.md#choose-which-order-to-save). The guest uses `guest.challenge` with `{challenge, intensity, dimension}` and an optional `targetTaskId` for their own untouched ticket. A standalone request creates a supplementary ticket. Payment creates work without changing satisfaction or review evidence. Keep the guest’s actual spend in `rivalry.costCents` separate from the base price in `context.orderCents`.

For example, an Expert tasting request costs the visitor $60. Its $25 base price gives tier 2. The defending chef has 3.5 seconds per inspection. The sale requires no misses, an average of at least 70, and less than one full second of lateness. A completed dish uses $20 of supplies even if service fails. A successful dish earns $25 when the visit finishes, giving the restaurant $5 before shared costs. Abandoned visits earn no sale. A separate defense bonus requires controlled actions and an average of 72, 76 or 80 at Light, Focused or Expert respectively.

At each table ticket completion, compare the score loss `max(0, 2 × ceil((70 − mean score) / 5))`, missed-step loss `3 × misses`, and lateness loss `2 × full seconds overdue`. Use only the largest. Multiply by 1, 1.5 or 2 for tiers 0, 1 or 2, round up and cap at 18. With no loss, an average of 80 earns one point of praise and 95 earns two, up to four per dimension per party. The server records these results in review evidence.

Use `party.recovery.eligible` to show a recoverable complaint to the on-duty manager. Read `options[].offset`, `costCents` and `affordable` before confirmation. A confirmed `manager.recover` takes `{partyId, choice}`, where `choice` is `apology`, `dish` or `comp`. Only the first accepted command can spend restaurant funds or change the table. Details and examples are in [Service recovery](design/SERVICE_RECOVERY.md).

## Activity directory

All 89 activity IDs use the role prefix, a hyphen and the suffix below. For example, `dishwasher-scrape-waste` uses the trash game. The 17 games share validation across roles. Both kitchen roles use prep.

| Role prefix | Game | Activity suffixes |
|---|---|---|
| manager | staff | lineup-deployment, operations-board, labor-breaks, guest-recovery, coaching-intervention |
| manager | dispatch | seating-throttle, comp-void-control, sanitation-walk, incident-command, incident-reconstruction, close-control |
| owner | budget | cash-runway, capital-portfolio, menu-engineering, brand-watch, community-hosting, site-expansion |
| owner | invoice | vendor-negotiation, purchase-authorization, policy-desk, maintenance-portfolio, insurance-lease |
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
| host-busser | reset | prebus-circuit, stack-balance, reset-sequence, spill-containment, restroom-entry-standard, closing-room |

## Cleanup and operating costs

A career shift persists one workload in SQLite. Rehearsals retain their fixed timer. All amounts are cents. A snapshot during closing can look like this.

```json
{
  "shift": {"state":"closing"},
  "cleanup": {
    "dishes":10, "trash":5, "spills":0, "maintenance":0,
    "workers":2, "perMinuteCents":400, "overtimeCents":600, "penalty":0
  }
}
```

| Source | Work created |
|---|---|
| Each arriving guest | Two dishes and one unit of trash. Every eighth cumulative cover adds one spill. Every sixteenth adds a maintenance job. |
| Heat control or plate inspection | One dish per completed ticket. |
| Knife prep or batch scaling | One dish and one unit of trash per completed ticket. |
| Equipment anomaly | One maintenance job. |
| Spill incident | A host gets the immediate containment ticket. Dish receives one spill for cleanup. |

Only tickets marked `context.cleanup` remove work. When a batch finishes, generate another ticket if its queue still has work. Filler jobs never reduce a queue. A worker may claim a cleanup ticket regardless of their duty slot.

| `context.cleanup` | Activity suffix | Units removed on completion |
|---|---|---|
| dishes | soil-treatment or rack-geometry | `2 + floor(mean score / 20)` pieces, capped at the remaining count |
| trash | scrape-waste | `1 + floor(mean score / 20)` units, capped at the remaining count |
| spills | breakage-containment | One spill |
| maintenance | preventative-maintenance | One job |

One dish ticket is available for every seven pieces or fraction thereof, up to three simultaneous loads. Other queues each allow one active ticket. The first 19 weighted units of work incur no penalty. For every cooking and chef step, including NPC work, subtract `clamp(floor((dishes + trash + 4 × spills + 3 × maintenance − 16) / 4), 0, 18)`. The snapshot exposes this deduction as `cleanup.penalty`. The individual step reports the applied value as `pressure`.

**Example of a kitchen bottleneck.** Ten covers produce 20 dishes, 10 trash and one spill. Weighted work reaches 34, so the kitchen loses 4 points per step. A server and dishwasher each clear six pieces with a mean of 80. The next kitchen step loses only 1 point. Clearing the spill reduces the deduction to zero.

### Last call

Scheduled close moves a staffed restaurant or a player venue with unfinished work to `closing`. New arrivals, guest challenges and filler tickets stop. Unfinished tables leave without a paid cover. In-progress cleanup retains its phase. Employees can join to help, finish, hand off or leave. If cleanup is complete, waiting for someone else to clock out still costs money.

- Charge the facility $2 per elapsed minute and $1 per elapsed minute for each clocked human employee, including the owner on duty. Guests and NPCs add no labor. Accumulate elapsed milliseconds and round each cost category once to the nearest cent. The current rate is zero outside closing.
- HTTP leave, logout and socket disconnect release claims and end that worker’s interval. Authenticated socket heartbeats, activity commands and snapshot requests maintain presence. An abandoned session expires after 90 seconds without a signal, with a closing cutoff no later than 90 seconds after the later of last call or its last signal. On restart, release stale claims using the last persisted contact.
- After the final exit, relief takes 36 seconds per remaining batch, capped at 180 seconds. Estimate batches as `ceil(dishes / 5) + ceil(trash / 4) + spills + maintenance`. Facility cost continues. When no work remains, final exit settles immediately. Late ticks use the calculated finish time.
- Settlement posts separate `closing-labor` and `closing-facility` rows for positive costs. Apply them to treasury once within the same transaction as the ordinary shift ledger. When cleanup crosses midnight, charge daily fixed upkeep once on each service date and book shift receipts and overtime on the actual closing date. Preserve the scheduled duration for ordinary operating costs.

**Example of the decision to stay.** Two employees spend one extra minute closing. One leaves while the other clears the final batch in 30 seconds. The total is $3 in facility costs plus $2.50 in labor. Leaving that batch to relief instead costs $3.20 in facility costs plus $2 in labor. The crew saves money by completing a single batch in under 24 seconds with one employee, or by clearing multiple loads in parallel.

## Verification

Build the server and run the focused tests from the repository root.

```sh
node node_modules/typescript/bin/tsc -p apps/server/tsconfig.json
node --no-warnings --test tests/visual-tasks.test.mjs tests/cleanup.test.mjs tests/career.test.mjs tests/service-recovery.test.mjs
```

[Visual tests](../tests/visual-tasks.test.mjs) cover all games, invalid inputs, phase replay, perks, assistance and NPC handoffs. [Cleanup tests](../tests/cleanup.test.mjs) cover parallel work, pressure, handoffs, logout, orphaned sessions, restart, overtime and a month boundary. [Career tests](../tests/career.test.mjs) cover daily receipts and deferred settlement.

With Godot staged and `GODOT` set to its executable, run `node tools/three/order-fixture.mjs --render` and `node tools/three/recovery-fixture.mjs --render`. They use isolated in-memory restaurants. Inspect `run/models/career-expensive.png`, `career-deadline.png` and `career-recovery.png` for the ticket preview, step countdown and manager confirmation.

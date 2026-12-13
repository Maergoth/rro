# Live activities and shift cleanup

## Play a table

Follow the table number through arrival, greeting, drinks, menu, order, cooking, inspection, delivery, check-in, dessert, payment and reset. The final reset posts the review. Only tickets on that chain carry `handoff` in the snapshot and final acknowledgment. For example, a server finishing an order sees **Cook next**. A chef finishing inspection sees **Server next**. A supplemental guest request, cleanup ticket or practice round has no handoff.

Select a ticket to preview its game. Press **Start activity** for your station, **Start cover** to help another station or **Resume** for a ticket you already hold. Finish all three steps or use **Return ticket** or Esc to hand off the remaining work. Your score uses your training for the task’s role and includes a coverage penalty when your assigned role differs. A server can stay at dish to clear a rush, but a trained dishwasher can usually clear a larger batch.

## Client and server contract

Join via `POST /v1/shifts/{id}/join`, then authenticate and subscribe on `/v1/realtime`. Read `snapshot.tasks[]` and `snapshot.cleanup`. Use one command ID per input submission. Retry an unacknowledged command with the same ID. On validation failure, read the latest snapshot before submitting a corrected command.

```json
{"type":"command","command":{"id":"job-41","type":"task.claim","shiftId":"shift_id","payload":{"taskId":"task_id","visual":true}}}
{"type":"command","command":{"id":"job-42","type":"task.action","shiftId":"shift_id","payload":{"taskId":"task_id","phase":0,"inputs":[2,0,4]}}}
{"type":"command","command":{"id":"job-43","type":"task.release","shiftId":"shift_id","payload":{"taskId":"task_id"}}}
```

1. Preview `task.challengeKind`, `ownerRoleId`, `primary`, `phaseIndex`, `phaseCount`, `context.cleanup` and optional `handoff`. Preview never starts a timer or claims work.
2. A visual claim returns `{taskId, claimed, offRole, rolePenalty, phaseIndex, challenge}`. The claimed task also exposes the challenge in snapshots. A character can run one visual ticket per shift at once. Claiming the same phase again keeps the original clock and target. If a perk reserved the ticket, the owner must still claim it visually before playing. A perk such as Drink Forgiveness can instead defer the step until food arrives.
3. Read `challenge` as `{kind, seed, variant, target, sequence, tolerance, assist}`. Seed ranges from 0 to 999999 and variant from 0 to 2. The ticket ID and step determine the target. A new worker changes the assistance. All three steps use the same game. The server chooses new values after each accepted step.
4. Send the current zero-based `phase` and an array of whole numbers. The optional `action` must be one of the current phase’s actions. Omitting it chooses the first, controlled action. Choosing the second takes a risk. Neither changes the required inputs. The server checks ownership, elapsed time and the submitted inputs.
5. Replies include `success`, `score`, `outcome`, `softened`, `challengeModifier`, `pressure`, `completed`, `nextPhaseIndex` and score components. An accepted miss advances the phase. A stale phase, another worker’s claim, an impossible hold or malformed input does not. Read the next challenge from the current snapshot. A completed ticket disappears and the final reply includes `growth`.
6. Release or clock out to let someone else resume. A release retains earned step scores, phase, due time and visual mode. The next claimant starts a fresh clock for the remaining step. NPCs can complete unclaimed work during service. Legacy controls remain available only for tickets that have never been claimed visually.

### Input and scoring

| Games | Inputs for one step | Result |
|---|---|---|
| pour, sear | One hold duration in ms from 0 to 5000 | Target 950–2100 ms. Outside the window, subtract 22 plus one per 16 ms past the edge, capped at 58. A hold longer than elapsed server time plus 250 ms is rejected. |
| tray, prep, dispatch | Three indices from 0 to 4 | Match the displayed sequence in order. |
| reset, scrub, spill | Four or five indices from 0 to 4 | Match in order. A correct but late scrub or spill cleanup scores −10 for the step modifier. |
| order, rack, inspect, seat, staff, invoice, budget, trash, maintenance | One index from 0 to 2 | Match the target. A wrong choice costs 40 before assistance. |

An accurate, on-time step earns +8. For an ordered miss, count incorrect positions, including repeated taps. The loss is `24 + round(30 × wrong / length)`. Targets contain distinct indices. `target` on sequence games is the first tap.

Use the activity role’s mastery M, from 0 to 16, and active rival intensity R, from 0 to 3. Hold tolerance in ms is `230 + round(7.5 × M) − 20 × R`. A scrub or spill allows `5600 + 150 × M − 200 × R` ms from the visual claim or last accepted step. Other games use `tolerance = max(0, M − 2 × R)` as a reduction in the miss penalty. Each role with any skill points invested grants a 1% chance of halving a miss penalty, rounded up. The server rolls that chance once per miss.

The controlled base is 88 and the risky base is 43. Add the challenge modifier, attribute and gear bonus, furniture, accessory bonus and proficiency. Subtract lateness, coverage, kitchen pressure and rivalry penalties. Clamp to 5–100. Lateness costs 3 for each full five seconds past due, capped at 28. Proficiency includes the role’s mastery adjustment, trained bonuses for the chosen action, and any resistance to lateness and misses. The rounded mean of three scores determines batch size. Risky nonfinal steps on route, precision or process jobs scoring 55 or less can cause a spill. Cleanup actions cannot create another spill.

A human completing a table ticket gets 20 XP in its primary skill. A house ticket, including cleanup, grants 10 XP. Every 100 XP grants one skill point in that primary. Spend it on linked specializations. Practice via `POST /v1/character/practice` uses the same challenge generator and judge with no live ticket, payout or XP. Send `{roleId}` to list games, then `{roleId, kind}` for an example. Submit `{roleId, kind, example, started, inputs}` to check it.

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
node --no-warnings --test tests/visual-tasks.test.mjs tests/cleanup.test.mjs tests/career.test.mjs
```

[Visual tests](../tests/visual-tasks.test.mjs) cover all games, invalid inputs, phase replay, perks, assistance and NPC handoffs. [Cleanup tests](../tests/cleanup.test.mjs) cover parallel work, pressure, handoffs, logout, orphaned sessions, restart, overtime and a month boundary. [Career tests](../tests/career.test.mjs) cover daily receipts and deferred settlement.

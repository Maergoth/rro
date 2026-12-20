# What changes when the floor changes?

**Design proposal, disabled.** [Tuning data](../planning/shift-tradeoffs.json) sits outside the packs. No game loader reads these coefficients. Keep this experiment off until the art and renderer checks pass and the team can measure movement, tasks and seat exposure on the server. The proposed effects are balance targets for a restaurant simulation.

A short-staffed café has $500 to refit the twelve cells in front of its hot line. Rubber costs $432 and saves a cook almost 17 fatigue points in an hour versus sealed concrete. Concrete costs $144 and gets the runner through the same strip faster. Quarry tile costs $264, holds up to heavy traffic and leaves enough money for a second priority. Let the owner see all three outcomes before confirming. Let the cook notice the result during service.

## Baseline when the proposal was written

The comparison below uses the equipment counts and timing assumptions of the original proposal. For the December 20 shift rules and equipment use the [activity guide](ACTIVITIES.md) and [career review](design/CAREER_AUDIT.md).

- [Construction](../packages/game-data/core/construction.json) sets costs and floor sanitation and ambience. [Layout service](../apps/server/src/layout-service.ts) charges each distinct painted cell or wall edge to the restaurant treasury. Wall stats, surface wear and the local effects below are new proposals.
- [Furniture effects](../apps/server/src/furniture-effects.ts) already aggregates comfort, appearance, cleanability, reliability, workload, risk, service support and role effects. [Live service](../apps/server/src/live-service.ts) uses that result for party happiness, review baselines and task support. Keep its existing diminishing returns and maintenance accounting.
- The comparison used two cells per second with sweeps every 0.2 cells or less and a four-hour booking. Compare real 60-minute periods separately from the world calendar.
- [Role equipment](../packages/game-data/core/role-equipment.json) supplied the original sample of 31 tools and 14 consumables. [Inventory service](../apps/server/src/inventory-service.ts) checks ownership, purchases, slots and uses. It records consumable effects. The proposed material-specific effects remain outside live scoring.

- The [live menu](CAREER.md#choose-which-order-to-save) controls workload. For floor tests hold prices, rating, regional demand and seats constant. Compare a burger and plain soda (one pour and one grill step) with the onion steak duo and Sunset cocktail (three pours, grilled tomato, then three steak heat steps). Record attempts and accepted parties separately. Premium adds $3 to the check and can turn away guests before they enter. The order weights depend on budget and available pairs.

## Material cards

Prices are current dollars per cell or edge. **Walk** changes employee speed. **Moving** and **Standing** change fatigue gained in that state. **Flow** changes guest route speed. All four columns use percentage points. Positive effort and positive noise are drawbacks. **Wet** is an extra speed penalty in percentage points while the cell is wet. **Wear** is points per real hour at reference traffic. S and A are sanitation and ambience ratings from the floor pack. Wall entries are proposed offsets. Compare tradeoffs at the positions where the staff and guests actually spend time.

### Twelve floor finishes

| Material | Spend | Walk | Moving | Standing | Noise | Flow | Wet | Wear | S | A | Where to use it |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `sealed-concrete` | $12 | +2 | +7 | +16 | +7 | 0 | 7 | 0.42 | 8 | 2 | Budget service corridor. Long shifts on the pass hurt. |
| `quarry-tile` | $22 | 0 | +4 | +11 | +5 | +1 | 2 | 0.34 | 10 | 3 | Wet prep routes. Hard on stationary cooks. |
| `white-hex` | $31 | +1 | +3 | +7 | +3 | +2 | 8 | 0.68 | 8 | 6 | Bright open service. Wet paths slow down. |
| `slate-tile` | $42 | 0 | +5 | +12 | +4 | +2 | 10 | 0.37 | 9 | 8 | Durable dining. Expensive wet detours. |
| `oak-plank` | $48 | +2 | -5 | -4 | -3 | +4 | 9 | 0.94 | 5 | 11 | Quiet front of house. Quick to wear on a busy route. |
| `walnut-plank` | $66 | +1 | -4 | -6 | -5 | +2 | 12 | 1.12 | 5 | 14 | Long tableside visits. Costly under spills and traffic. |
| `terrazzo` | $72 | +4 | +3 | +13 | +8 | +6 | 9 | 0.29 | 10 | 13 | Fast, showy central aisle. Noise carries to tables. |
| `pattern-cement` | $56 | -1 | +5 | +10 | +4 | +3 | 6 | 0.63 | 9 | 12 | Distinctive guest approach. Slower for repeated runs. |
| `commercial-vinyl` | $18 | +3 | -6 | -7 | -4 | +1 | 5 | 1.26 | 8 | 3 | Affordable mixed use. Frequent resurfacing. |
| `rubber-kitchen` | $36 | -3 | -8 | -20 | -6 | -4 | 1 | 0.78 | 12 | 1 | Strong for long prep shifts. Drag on guest and tray routes. |
| `entry-mat` | $29 | -6 | +6 | -10 | -5 | -6 | 1 | 1.48 | 7 | 2 | Contain tracked moisture at doors. Avoid full-room coverage. |
| `outdoor-paver` | $35 | -4 | +8 | +9 | -1 | -3 | 2 | 0.31 | 9 | 7 | Robust outdoor approach. Slower, more tiring service. |

### Six wall finishes

| Material | Spend | Walk | Moving | Standing | Noise | Flow | Wear | ΔS | ΔA | Where to use it |
|---|---|---|---|---|---|---|---|---|---|---|
| `painted-plaster` | $35 | 0 | 0 | 0 | +1 | +1 | 0.76 | 0 | 0 | Spend less on dry partitions. Little sound control. |
| `subway-tile` | $65 | 0 | 0 | +1 | +4 | 0 | 0.48 | +3 | +1 | Easy cleaning in the pit. Sound reflects toward guests. |
| `exposed-brick` | $82 | -1 | +1 | +2 | +2 | -1 | 0.34 | -3 | +5 | Durable character. Extra cleaning and slower turns. |
| `oak-panel` | $115 | 0 | -1 | -3 | -6 | -1 | 0.88 | -2 | +6 | Quiet booths. Costly beside the wet line. |
| `glass-partition` | $145 | +2 | -2 | +1 | +2 | +5 | 1.04 | -2 | +4 | Visible destinations improve flow. Frequent cleaning and repairs. |
| `stainless-kitchen` | $125 | +1 | 0 | +3 | +6 | -2 | 0.28 | +4 | -2 | Durable wash station. Reflections and noise tax the crew. |

## Proposed server rules

### 1. Attribute an effect to a place

A route uses the actual cells crossed. A stationary employee uses the walkable work cell at the station, never the hidden tile under an oven. A seated party uses its assigned approach cell. Record exposure by elapsed time, splitting movement at boundaries. Without a valid assignment the local adjustment is zero. Keep guests on the current system until seating and routes exist.

Canonicalize shared wall edges. Collect adjacent edges and edges one walkable cell away, excluding edges behind intervening solid walls. Use distance weights 1 and 0.5. Multiply by opening weight 1 for solid, 0.8 for window, 0.5 for either door and 0.25 for arch. For each stat use `W = sum(weight × adjusted offset) / max(1, sum(weight))`. Four panels cannot quadruple the effect. Windows and solid walls remain blocking. A glass wall provides visibility only.

For a new finish center S on 8 and A on 7. With wear fraction `u = wear / 100`, scale every benefit by `1 − 0.50u` and every drawback by `1 + 0.25u` before averaging. Treat negative noise and fatigue as benefits. Center floor ratings before scaling. The values in the next formulas assume this step is complete.

### 2. Walking, spills and rest

```text
wet = max(0, wetDrag − slipResistance) while wet, otherwise 0
staffPct = clamp(floorWalk + W.walk + movementSpeed − wet, −15, 8)
staffSpeed = 4.5 × (1 + staffPct / 100)
guestPct = clamp(floorFlow + W.flow − wetDragIfWet, −12, 10)
guestSpeed = baseGuestSpeed × (1 + guestPct / 100)
```

A wet entry mat immediately inside a real exterior doorway halves tracked wet drag for the next two route cells. The mat itself still slows the mover. Apply once per entry. Overlapping mats never extend the range. An actual spill overrides the mat benefit. Keep the same collision tests and travel distance for diagonal input. A last-second surface change affects only future travel.

For staff track fatigue F from 0 to 100. Each real minute of walking adds 1.05 points and each minute standing on duty adds 0.78. Split partial minutes and count each second once. The owner can rotate staff or close a section for a real break. Each minute on a scheduled, relieved break removes 4. Idle time on duty counts as standing. A socket drop cannot erase fatigue.

```text
effort = floorMoving + W.moving   or   floorStanding + W.standing
factor = clamp(1 + (effort − fatigueResistance − comfort) / 100
               − 0.003 × (stamina − 55), 0.65, 1.35)
Fnext = clamp(F + activeMinutes × rate × factor − 4 × breakMinutes, 0, 100)
fatiguePenalty = clamp(ceil((F − 45) / 10), 0, 5)
```

Use personal gear comfort here. Restaurant furniture comfort already affects guests. The `stamina` field belongs to this disabled experiment. Leave it at its fixture value of 55. The playable game uses Stamina, Intellect, Dexterity, Charisma and Luck to rate work across all seven duties. Enabling fatigue would require a separate balance pass.

### 3. Conversation, cleaning and reviews

Take at most one working acoustic light and one working divider within three walkable cells of the listener. Select the strongest local `noise` reduction in each family after condition scaling. For a divider, require that it interrupts the line between noise source and table. Bound the combined reduction at six points. Never credit unrelated rooms or count furniture ambience a second time.

```text
N = clamp(floorNoise + W.noise + localReduction, −12, 12)
A = clamp(centeredFloorAmbience + W.ambience, −8, 8)
S = clamp(centeredFloorSanitation + W.sanitation, −6, 6)
cleaningWork = normalSoilWork × (1 + clamp(−2 × S, −12, 12) / 100)
guestDelta = clamp(round(0.4 × A − 0.2 × N), −4, 4)
ambienceReviewDelta = clamp(0.015 × A − 0.01 × N, −0.2, 0.2)
```

Apply guestDelta once when seated, after the furniture happiness baseline, and cap satisfaction at 0–100. Apply the time-weighted ambience adjustment once to the ambience review, capped at 1–5. Faster routes can reduce time spent waiting. Do not grant another service bonus merely for crossing a fast tile. For dialogue and handoff tasks, noise pressure is `clamp(floor(max(N, 0) / 5), 0, 2)` points. Other tasks use zero.

Use cleaningWork for ordinary soil and resets. Budget 100 work units per normal reset. Each completed cleaning action supplies its approved work units. Carry any excess work into a shared closing checklist for the same station, with no extra cash or XP. At close, subtract `ceil(2 × remaining / required)` from sanitation, bounded to 0–2 points and final sanitation 0–100. No dirt means no penalty. Exclude spills and incidents already charged in live service. A dirty room never earns free sanitation from its choice of finish.

### 4. Wear, cost and repair

Measure contacts as successful cell entries plus one contact per 30 seconds of occupied station time. For a wall count contacts in its two adjacent cells once per visit. Aggregate across actors. For each real hour H, or fraction thereof, add `wearPerHour × H × clamp(contacts / (120 × H), 0, 2)`. Skip zero elapsed time. Accumulate at full precision until a fixed hourly checkpoint or close. Empty corridors avoid idle wear. Show a warning at 60, saturate at 100 and preserve pathing even at maximum wear.

Propose a repair quote of `round(costCents × 0.25 × wear / 100)` per affected piece, minimum one cent for positive wear. Repair returns that piece to zero. Repainting a replacement charges the full visible price. No duplicate edge fees, no automatic debit, no sale value for paint. Do not touch the separate furniture wear or resale formulas. Save quoted revision, command ID, layout, wear change and debit together.

## Equipment choices and role variety

Read an active item only from server-owned role slots. Use one matched positive modifier per task and apply relevant negative modifiers even when they come from a different slot. Here are nine concrete conflicts in the existing loadouts. Values are raw catalog points.

| Slot | Choice A | Choice B |
|---|---|---|
| `manager-operations` | Service Grid Clipboard ($18) · `manager-operations-board` · `taskPlanning` +4 | Single-Ear Floor Radio ($89) · `manager-incident-command` · `incidentResponse` +4 |
| `manager-reference` | Floor Plan Folio ($46) · `manager-seating-throttle` · `seatingForecast` +5 | Service Recovery Cards ($54) · `manager-guest-recovery` · `guestDeescalation` +4 |
| `owner-portfolio` | House Leather Ledger ($39) · `owner-cash-runway` · `cashflowVisibility` +5 | Pocket Notebook ($62) · `owner-menu-engineering` · `menuInsight` +5 |
| `server-order` | Balanced Service Pen ($9) · `server-seat-order` · `orderEntrySpeed` +4 | Waterproof Order Pad ($38) · `server-allergy-confirmation` · `orderAccuracy` +7 |
| `server-carry` | Double-Hinge Waiter's Corkscrew ($44) · `server-beverage-discovery` · `bottleService` +8 | High-Grip Cork Tray ($68) · `server-tray-route` · `carryControl` +6 |
| `dish-wash` | Focused Pre-Rinse Nozzle ($76) · `dishwasher-soil-treatment` · `soilRemoval` +8 | Silicone Rack Hook ($24) · `dishwasher-rack-geometry` · `rackRecovery` +6 |
| `chef-precision` | Fast-Read Folding Thermometer ($92) · `chef-line-check` · `temperatureAccuracy` +9 | Offset Plating Tweezers ($68) · `chef-plate-inspection` · `plateAppearance` +9 |
| `host-desk` | Tabbed Reservation Book ($26) · `host-busser-arrival-dialogue` · `guestNotes` +4 | Glare-Free Seating Tablet ($365) · `host-busser-seating-graph` · `tableForecast` +8 |
| `host-reset` | Brass Crumb Scraper ($31) · `host-busser-reset-sequence` · `resetSpeed` +6 | Balanced Bus-Tub Harness ($84) · `host-busser-stack-balance` · `carryCapacity` +9 |

### Seven optional ways to specialize existing gear

Offer the standard setting or a specialist setting. The latter increases one existing strength and deepens a drawback. Only one specialist setting may be active per person. Set it before task claim, lock through completion, and allow a change only between tasks with a 60-second cooldown. These are tuning variants of the same IDs. They require no extra shop item or purchase.

| Tool | Specialty task | Adjusted raw values | Downside context |
|---|---|---|---|
| Single-Ear Floor Radio | `manager-incident-command` | incidentResponse +4 → +7, focus -2 → -4 | A distracted review during close control · `manager-close-control` |
| Operations Tablet | `owner-capital-portfolio` | analysisSpeed +7 → +10, guestPresence -3 → -5 | Less attention for community hosting · `owner-community-hosting` |
| High-Grip Cork Tray | `server-tray-route` | carryControl +6 → +9, carryCapacity -3 → -5 | More runs on a full tray route · `server-tray-route` |
| Focused Pre-Rinse Nozzle | `dishwasher-soil-treatment` | soilRemoval +8 → +11, splashControl -3 → -5 | Additional splash-control burden on the wash pass · `dishwasher-soil-treatment` |
| Offset Plating Tweezers | `chef-plate-inspection` | plateAppearance +9 → +12, platingSpeed -3 → -5 | Slower pickup for a crowded pass · `chef-plate-inspection` |
| Four-Channel Station Timer | `cook-pickup-sync` | parallelTiming +8 → +11, focus -2 → -4 | More divided attention during parallel work · `cook-pickup-sync` |
| Glare-Free Seating Tablet | `host-busser-seating-graph` | tableForecast +8 → +11, guestWarmth -3 → -5 | Less warmth at the next greeting · `host-busser-arrival-dialogue` |

Use the specialty strength on the specified activity. Apply its corresponding drawback on the listed context. Where both match in the same activity, the positive applies on a controlled step and the drawback applies when the stressed condition occurs, such as a full tray, splash exposure, a waiting pickup or parallel work. Carry a cross-task drawback until the next matching action or shift end so switching back cannot erase it. Repeated triggers refresh the same pending drawback. Do not score the same modifier twice.

For a first pilot, support the explicit pairs and specialties above, movement and comfort fields, and the two consumables below. Keep unrelated equipment effects out of the calculation and label them as pending until a matching mechanic exists. Use the role slot conflicts to offer hard choices such as protective gauntlets versus nonslip shoes, or a prep glove versus compression footwear. Defer protective benefits until a relevant station state exists.

```text
gear = clamp(round(0.4 × (bestMatchedStrength + sumOfDistinctMatchedPenalties)), −4, 4)
newDelta = clamp(gear − fatiguePenalty − noisePressure, −6, 5)
score = clamp(existingRawPhaseScore + newDelta, 5, 100)
```

Use one final score clamp. `existingRawPhaseScore` is the current 87 controlled or 42 risky base, plus the existing attribute and furniture terms, less lateness, off-role and rivalry penalties. Furniture support remains capped at ±10. Round once per indicated step with the server’s `Math.round`. For an NPC use its existing base score, neutral equipment and measured local exposure. Without a known position omit local effects. Lock a phase snapshot on the server so retries do not reroll decisions.

**Consumable pilot.** A $6.50 morale candy tin reduces nearby crew fatigue by 2 once within a three-cell walkable radius. A $7.75 activity pack restores 12 waiting-party patience once, capped at 100. Keep the catalog’s morale and family-happiness fields dormant until those states exist. One use spends one item, applies to one selected context and has a 300-second cooldown per recipient across donors. For future timed effects cap duration at 120 seconds and allow only one active use effect per recipient. Validate every target before charging. Reject invalid uses and duplicate IDs before consumption.

## Decisions worth testing

1. **Standing all hour.** With the test fixture at its baseline and no gear or nearby wall, the 12-cell concrete strip costs $144 and gives `60 × 0.78 × 1.16 = 54.29` fatigue. Quarry costs $264 and gives 51.95. Rubber costs $432 and gives 37.44. Concrete and quarry each cost one late-hour score point at that mark. Rubber costs none. A five-minute relieved break instead of standing the final five minutes on concrete yields 29.76. Someone must cover the line.
2. **A wet delivery route.** Twenty terrazzo cells cost $1,440. With $35 economy shoes the wet speed modifier is `4 + 1 − (9 − 6) = +2%`. With $128 compression shoes it is `4 + 3 − 9 = −2%`. The same dry route flips to +5% and +7%. Compression also reduces effort by nine points while economy shoes add two. Compare $360 vinyl and $440 quarry on the same route. The owner and runner spend from different accounts.
3. **A quieter booth or a clearer aisle.** Four oak panels cost $460 versus $580 for glass or $140 for plaster. Beside fresh walnut, one adjacent oak wall gives noise −11, capped ambience +8, sanitation −5 and flow +1%. Glass gives noise −3, ambience +8, sanitation −5 and flow +7%. Oak earns the full +0.20 ambience review adjustment. Glass earns +0.15. Both require 110 work units per reset.
4. **A small dining room.** A $778 Essential Family Four-Top seats four with cleanability 10 and ambience 2. The $1,058 Reclaimed equivalent has four seats, cleanability 2 and ambience 10. The $1,566 Precision variant actually seats five with cleanability 6 and ambience 4. Use `stats.seats`, even when the product name says four. Existing per-shift upkeep is $3.36, $4.68 and $6.83 respectively. Put a $490 Essential divider between a noisy section and a table for up to four points of relief. It consumes two cells and may lengthen the runner’s route.
5. **Two routes to a better pass.** The $4,906 Endurance Restaurant Range supplies kitchen 10 and reliability 16 at $20.51 upkeep. Precision supplies kitchen 13 and reliability 9 at $6,351 and $27.44 upkeep. The difference buys a $941 Endurance Spill Cart and twelve rubber tiles for $432 with $72 left. Decide whether the bottleneck is production, resets or exhausted staff.

## Feedback and release tests

- Before purchasing, show exact treasury spend, covered cells, maintenance estimate and affected roles. Offer overlays for movement time, standing fatigue, conversation noise and reset effort. Label estimates with exposure assumptions. A small chart should compare the proposed route with the last observed service.
- On shift, show source, effect, cap and remaining duration beside a changed value. Explain a missed threshold with the actual point breakdown. Keep the owner’s floor choice separate from the employee’s personal spend and avoid mandatory upgrades.
- At close, compare route seconds, time standing, breaks, cleaning debt, condition, reliability, task scores, patience and review dimensions. Use the same server trace for player evidence and balancing. Provide text and shape cues at reduced motion.
- Test all 12 surfaces and 6 walls at wear 0, 60 and 100, each opening and every rotation. Validate the worked examples to ±0.01, integer cent quotes exactly, no diagonal boost, no corner clipping and equal results at 10 and 60 simulation updates per second.
- Test zero occupancy, stationary employees, repeated movement commands, reconnect, overlapping mats, duplicate walls, divider stacking, unreachable tables, concurrent repair and interrupted consumable use. Verify rollback and replay leave one debit, one condition change and one effect.
- First run shadow calculations without writes. Compare at least 30 paired one-hour shifts per layout under the same arrivals and decisions, then repeat at four hours. Require at least two viable material choices per zone and a measurable ≥5-point standing fatigue difference between hard and cushioned options. Flag any one finish that wins over 70% of comparable layouts or changes median earnings by more than 5%. Retune before enabling.
- Preserve the current game when disabled. Require an explicit content revision, migration, owner preview, balance review and rollback test before shipping effects. A copied planning JSON file must never activate gameplay.

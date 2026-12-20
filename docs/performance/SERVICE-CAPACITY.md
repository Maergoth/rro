# Where service slows down

December 17, 2026 opening and full-room samples · [December 19 dinner replays](#december-19-dinner-replay) · [December 20 mixed-room trial](DEC20-SOAK.md)

**Keep pacing enabled.** A normal Harbor Light opening had 40 guests after 22½ simulated minutes. A new bar order took a median 10 seconds to reach the rail and a glass spent another 59 seconds there before delivery. With all 256 seats filled immediately, the median time to make a drink rose to 537 seconds. The kitchen also had 63 heat tickets waiting. Increasing the arrival rate would make both queues worse.

## What the host and crew do

The host uses a rolling 15-minute seat budget from staffed pans, working burners and the current recipe mix. A stalled line can pause seating. The bar check also holds back **new NPC walk-ins** when overdue glasses across at least two parties reach four per bartender slot. That represents half of the eight pickup spots per well. Carried, served, canceled and departed orders are excluded. Collecting the drinks can reopen the door on the next check. Existing escorts keep moving, and a human host retains discretion. See the [seating tests](../../tests/npc-seating.test.mjs).

One bartender can batch identical glasses on the same ticket within a one-litre pitcher and the free rail space. The bartender measures each serving and reserves enough for in-progress pours at other wells. NPCs can carry up to four compatible glasses from the same pickup point to the same party. They still have to walk to the well and table. [Service tests](../../tests/bar-service.test.mjs) cover a bottle running short mid-trip, competing wells, two different drinks, a lost runner and partial cancellation.

## December 19 dinner replay

One authenticated server stayed on duty without taking any tickets. NPC coworkers had to cover service. A second account joined as a single guest 20 minutes into the rush, ordered in person, and could signal for help after 90 seconds. Both guests received all four items and left without signaling.

| Venue | Table and first drink | Entry to order | Order to mix | Mix to table | Time until departure |
| --- | --- | ---: | ---: | ---: | ---: |
| Chesapeake | T2, berry cooler | 47 s | 15 s | 19 s | 34 min 57 s |
| Harbor Light | T12, watermelon cooler | 35 s | 41 s | 58 s | 43 min 29 s |

The first Chesapeake replay exposed a route that kept the bartender at the well while a customer waited for service at the counter. The guest waited 2,672 seconds before ordering and nine well tickets were voided. After the [routing fix](../../tests/crew-paths.test.mjs), the same seed completed all 45 well tickets. The fixture also drains the broadcast after each simulated tick, so coworkers can actually walk between stations while the virtual clock advances.

| Venue | NPCs eligible for alcohol / NPCs admitted | Parties with someone under 21 / NPC parties | Well glasses served / ordered | Alcohol served | NPC seats with a repeat drink / with a drink | Refunded parties |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Chesapeake | 91 / 102 | 9 / 45 | 45 / 45 | 17 | 47 / 100 | 0 |
| Harbor Light | 105 / 108 | 3 / 42 | 46 / 50 | 11 | 53 / 100 | 0 |

The game assigns ages 18–66. Mixed parties here include ages 18–20. Both menus offered ginger spark, peach bellini, sparkling water and citrus sour. The fifth drink differed between venues. Half-minute stock samples caught no waiting glass blocked by missing ingredients. The four unfinished Harbor Light glasses were open at the 75-minute cutoff. Median order-to-mix and mix-to-delivery times were 12 and 56 seconds at Chesapeake, 15 and 58 seconds at Harbor Light. Repeat counts include the fountain and well. Each venue has one replay, so keep the existing second-round rate until more shifts establish a pattern.

After building the server, use the disposable [dinner probe](../../tools/three/dinner-drinks.mjs). The live measurements precede the forced close. Table decisions, selections and timing can change when code or menu data changes.

```powershell
node tools/three/npc-throughput.mjs chesapeake 75 42 --drinks --settle
node tools/three/npc-throughput.mjs harbor 75 42 --drinks --settle
```

## Measured service

Each row below samples a running shift. “Full rounds” counts current parties with a drink at every place. “Food” counts parties with any delivered food. Bar backlog counts glasses awaiting completion. Heat backlog counts open cooking tasks. The forced fill skips normal arrival pacing and the walk from the host stand. It keeps the actual staff, paths, recipes, dining clocks and inventory. Orders and party sizes vary from run to run.

| Venue and arrivals | Seconds | Diners | Full rounds | Food | Bar backlog | On rail | Active burners | Heat backlog | Dirty pieces |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Evergreen, paced | 120 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Evergreen, paced | 900 | 9 | 3 | 2 | 0 | 0 | 4 | 0 | 2 |
| Evergreen, paced | 1,350 | 15 | 5 | 2 | 0 | 0 | 1 | 0 | 2 |
| Harbor Light, paced | 120 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Harbor Light, paced | 900 | 28 | 7 | 3 | 0 | 1 | 10 | 3 | 2 |
| Harbor Light, paced | 1,350 | 40 | 14 | 6 | 0 | 1 | 13 | 0 | 6 |
| Harbor Light, forced fill | 120 | 256 | 1 | 0 | 33 | 4 | 0 | 0 | 0 |
| Harbor Light, forced fill | 900 | 256 | 15 | 3 | 115 | 2 | 19 | 32 | 5 |
| Harbor Light, forced fill | 1,350 | 256 | 21 | 8 | 88 | 1 | 17 | 63 | 42 |

During the forced fill the four pickup spots were full with drinks waiting to be made for 450 seconds. The bartender spent 200 seconds moving, 698 seconds assigned at a stop and 452 seconds stationary without an assignment. These categories can overlap rail congestion. At the last checkpoint 45 tables had at least one drink and 21 had the whole round. The oldest pending heat task was 881 seconds old.

| Run | Server tick p50 / p95, ms | Order to ready p50 / p95, s | Ready to served p50 / p95, s |
| --- | ---: | ---: | ---: |
| Evergreen, paced | 7.17 / 9.39 | No bar | No bar |
| Harbor Light, paced | 16.68 / 22.45 | 10 / 20 (16 glasses) | 59 / 86 (15 glasses) |
| Harbor Light, forced fill | 31.39 / 43.58 | 537 / 1,094 (84 glasses) | 54 / 121 (79 glasses) |

The latency samples include only glasses that reached the second milestone. Outstanding tickets can wait longer. These runs preceded the additional bar admission check. No refusals occurred within this 1,350-second window. The 30-minute refusal clock extends beyond it. A separate 1,900-second forced fill still had 70 bar tickets and 71 open heat tasks. Test several complete shifts and follow individual guests through settlement before changing the refund threshold or adding seats.

## One hour with paced walk-ins

A separate Harbor Light run with the new bar check admitted 103 guests in 48 parties. At one hour 14 parties had paid, 13 had departed and 70 diners were still present. There were no walkouts or recorded item refusals in that window. This measures a single opening hour. Most parties had yet to settle, so a final refund rate still needs a full shift.

For the 34 completed opening rounds tracked by seat, the median wait from order to last glass was 91 seconds, p95 was 298 seconds and the longest was 313 seconds. The sample excludes unfinished rounds and older shared orders. Across 57 completed bar drinks, the median time from order to ready was 10 seconds and the median wait for delivery was 60 seconds. The rail was full with pending work for 32 seconds. Check runner availability and travel time before adding bar capacity. Server tick time including the snapshot was 22.03 ms at the median, 28.35 ms at p95 and 41.08 ms at worst.

## Reproduce the comparison

From the repository root, use a built server and run one case at a time.

```powershell
node node_modules/typescript/bin/tsc -p apps/server/tsconfig.json
node tools/three/profile-flagship.mjs 1350 --staggered --house=rr-evergreen
node tools/three/profile-flagship.mjs 1350 --staggered
node tools/three/profile-flagship.mjs 1350
node tools/three/profile-flagship.mjs 3600 --staggered
```

The fixture advances the simulated clock by one second each tick and uses an in-memory database and one manager view. Tick time includes snapshot generation and encoding. Queue sampling runs outside the timed work. Client rendering, network latency and disk waits need separate tests. [Room capacity](ROOM-CAPACITY.md) covers multiple connections and file-backed runs.

## Repeated geometry reads

In a CPU sample of 410 full-room ticks, the largest single entry was checking whether the 3,128 cells and 380 walls had changed. The server now keeps temporary per-restaurant revision stamps and checks SQLite’s data version for commits from other connections. Builder reads still get editable rows. The cache holds at most twelve rooms per connection and writes no permanent data. [Regression tests](../../tests/room-plans.test.mjs) exercise edits inside savepoints, rollback, a second writer and reuse of wall IDs.

A separate check compared the old ordered JSON fingerprint against the current `serviceShell` lookup on the same unchanged Harbor Light layout. After 30 warm-ups, 500 alternating reads per path measured 0.693 ms median and 0.768 ms p95 for the fingerprint, versus 0.0025 ms median and 0.0040 ms p95 for the revision lookup. That saving applies to the geometry check alone.

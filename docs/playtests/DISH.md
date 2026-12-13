# Dishwasher playthrough

The best decision came at closing. With 56 dirty dishes and 13 pieces of waste left, the restaurant could pay $8.10 for relief or keep me on. I stayed for 46 seconds, cleared the pit and clocked out. The ledger charged $1.53 for the building and $0.77 for labor. That saved $5.80 in closing costs. Personal pay and XP are separate.

## How to repeat it

Run from the repository root. The solo script creates an in-memory restaurant shift, advances one second per tick and submits visual claims and actions against LiveService. It models pointer travel and sorting time. It cannot measure how the controls feel in a player's hand. A separate headless Godot check covers the client interaction. Individual parties, ticket order and rewards can vary.

```sh
npm run build:server
node tools/playtest/dish-solo.mjs
node tools/playtest/dish-solo.mjs --midday
node tools/playtest/dish-solo.mjs --cover
node tools/playtest/crew.mjs --rush --full
node tools/playtest/crew.mjs --rush --full --paced
node tools/playtest/crew.mjs --full --paced --visit
node --test tests/cleanup.test.mjs tests/reorders.test.mjs
node tools/three/closing-fixture.mjs --mixed --render
node tools/three/surface-art-fixture.mjs --render
```

Add `--trace` to either solo time to log all claims and actions. I joined the Bellwether as its sole human Dishwasher on January 7 at local noon or 5 pm. I walked to work, put three points into Stamina, two into Dexterity and one into Deep Scrub, then borrowed the house nozzle. Only employment was arranged in advance. NPCs ran the other stations. With only one restaurant open to the regional pool, this is a high demand stress test. The five-person crew runs use a player business with a prep window, supplies and a real clock-in for each role.

## What broke

In the original dinner run the first rack appeared at 0:08, the first spill at 0:18 and a scrub at 0:32. At 0:36 I tried to return a plate with one unwashed spot. The server rejected it, so I swept back and finished. That was a useful consequence. The clog at 2:17 already carried a 104-second-old T6 report. By the first trash sort at 10:12, the bin had waited 607 seconds. A deliberate wrong bin followed by two clean rounds gave 35, 77 and 77.

The old system never recovered. Despite a personal score of 99, 4,131 dishes and 1,817 waste items remained at closing. The Cook and Chef were at the maximum deduction for 3,560 of 3,600 seconds. A completed rack usually regenerated as another scrub. After 15 extra minutes, 3,809 dishes and 1,723 waste items still remained. Walking away added $6 in facility time whether I left five loads or hundreds. Slowing the NPC kitchen alone still left 2,867 dishes and 1,477 waste items.

## What changed and how it played

A successful three-round wash now represents a load. A second worker can take the rack and a third can scrub. Each active ticket keeps at least one dish. The rack returns when needed. Spill and drain events occur less frequently, and guest reports identify the table when known. The results show how much was cleared and how many points the kitchen recovered. The closing estimate includes every unfinished load. See [the formulas and worked examples](../ACTIVITIES.md#cleanup-and-operating-costs).

I finished the load in hand, handled a wet floor or reported clog, then prioritized a busy or aging queue. When there was no penalty I held small loads for up to 24 seconds. I checked for a table reset waiting eight seconds or prep waiting twelve. Near close I stopped taking outside work. This is a test strategy a player could choose. The game leaves the decision to them.

| Solo hour | Scrubs / racks / waste / spills / repairs | Seconds of kitchen pressure | Peak deduction | Time after close | Closing costs |
|---|---|---:|---:|---:|---:|
| Noon | 63 / 45 / 78 / 35 / 13 | 311 | 5 | 28 s | $1.40 |
| Dinner | 70 / 53 / 75 / 43 / 16 | 950 | 9 | 46 s | $2.30 |
| Dinner with deliberate cover | 73 / 49 / 76 / 42 / 15 | 1,064 | 10 | 39 s | $1.95 |

In the cover run I took prep at 0:14. A clean cut scored 86 and earned 20 Cook XP. At 0:55 I reset a table, earning 84 on all three rounds and 20 Host XP. I still finished the hour with 99 quality, cleared all four queues and received two purchase offers. Perfect paths are an optimistic benchmark.

In the five-person dinner run I took my first scrub at 5:53. I completed 126 jobs including three Host resets. We peaked at 31 dishes with no penalty and I left at 60:00. With seating limited to three tables, my first scrub came at 5:57. I finished 166 jobs and left on time. Only one rack appeared. Even with 282 guests, smaller waves seldom unlocked a second load. These are separate runs with different guests. Both traces show room to help teammates and too much repetition when the crew is keeping up.

The client check in [closing-fixture.mjs](../../tools/three/closing-fixture.mjs) also verified that a Server can opt in, find a physical spill and host complaint, finish two dishes and clock out without changing jobs. The focused tests cover parallel claims, handoffs, relief, disconnects, repeated settlement and month end.

## Follow-up playtest

**A quiet shift now has a rack decision.** The sink can be empty while tables still hold dishes. At the three-table lunch, 226 guests came through and the queue never exceeded 23 pieces. The old automatic rack required 25. The Dishwasher chose 18 quick racks, the first at 6:57, and scrubbed 63 mixed loads. Across the whole hour the kitchen lost zero points to the backlog. The player had 1,620 seconds without an assigned action. Breaks and optional cover remain part of the role.

The shared rehearsal booked an inspection to exercise sanitation. The Dishwasher cleared 29 actual surfaces at lunch. During a separate dinner with cover the Dishwasher cleared two while the rest of the crew helped. At that visit the inspector found no outstanding issues. With the crew instructed to skip wipes, the inspector found dirty chairs at two tables, the grill and the sink. These are separate simulated shifts. The solo script deliberately excludes elective wipes to isolate the dish queue.

| Solo Bellwether runs with cover | Guests | Scrubs | Racks (quick) | Pans scrubbed | Seconds with a kitchen deduction | Peak deduction | Overtime | Charged | Relief estimate |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Noon before this change | 736 | 63 | 43 (0) | untracked | 158 | 5 | 12 s | $0.60 | $5.40 |
| Noon after | 738 | 69 | 36 (4) | 316 | 236 | 4 | 36 s | $1.80 | $8.10 |
| Dinner after | 868 | 70 | 50 (6) | 403 | 847 | 8 | 10 s | $0.50 | $2.70 |

Both final solo runs ended at 99 quality with no open incidents. High-throughput kitchens kept producing pans, so the simulated worker usually chose to scrub. The new timing can leave more for last call. The noon shift ended with 19 dirty pieces, 17 waste items and a spill. Staying for 36 seconds saved $6.30. These runs exercise scoring and timing with mostly ideal inputs. They don't establish human workload or fun.

A previous dinner exposed a pricing mistake. The relief crew had 29 dishes including two pans and two waste items. It quoted a single rack and a waste load. The corrected quote is $8.10 for a 24-piece scrub, a rack for the last five pieces and a waste load. A focused test checks the difference between 24 and 29 dirty pieces with the same two pans.

**Hands-on checks for the next tester**

1. See the [mixed load](../../artwork/review/career-dish-choice.png) as a Server covering at close. Eight pieces fit the [quick rack](../../artwork/review/career-dish-rack.png). Confirm the three [cooked-on pans](../../artwork/review/career-dish-pan.png) still need a scrub and clock out after finishing them. Choose Scrub first on a second run and check that a good wash can clear all 11 pieces.
2. Claim a scrub, finish one round and return it. A teammate should resume the next round. If a rack clears an entire load before a teammate starts, the extra ticket should disappear.
3. During a quiet period, use the count of tableware still with diners to decide whether to cover a table reset or prep. Check whether the first sign of a new load is clear while doing another job.
4. Compare the [eight work areas](../../artwork/review/career-sanitation-areas.png). The fixture sends Godot's actual input receipts back to the server judge. The work area should be identifiable even without its label.

## Paid cleaning at close

The ordinary end-of-shift cleaning charge now removes 80% of the soil on each surface. An inspection changes the price. The amount cleaned stays the same. Doing the work during service still matters because a player can remove the whole buildup before guests or the inspector see it.

In the [settlement tests](../../tests/sanitation.test.mjs), the first prep counter had 112 uses at close. Paid cleaning left 22.4, below the 28-use threshold. The next crew saw no wipe ticket until its sixth prep job. Completing that wipe cleared every trace. A much dirtier counter went from 287 uses to 57.4 and still needed attention. A dish station with 350 uses retained 70 and stayed at its full six-point deduction.

The kitchen recovers only the sanitation points attached to thresholds that the cleaners cleared. Unrelated losses stand. The same test followed a 200-use counter through the calendar. Live settlement left 40. Posting the crew day and staying closed the next day kept it at 40. One open NPC day left eight. Reopening the ledger kept it at eight. Previews, reconnects and repeated settlement never grant an extra cleaning.

## Workflow references

Real dish crews return clean ware, clear waste, mop and sometimes help with prep. The [National Restaurant Association's job descriptions](https://restaurant.org/education-and-resources/learning-center/workforce-engagement/restaurant-industry-job-descriptions) support that mix. [Hobart's workflow guide, page 4](https://warewash.hobartcorp.com/hubfs/24-IFEG-0049_Hobart-K-12-Guidebook_DIGITAL.pdf?hsLang=en#page=4) separates incoming soil from outgoing clean ware. Its [operations case study](https://blog.hobartcorp.com/blog/improving-the-productivity-efficiency-of-your-kitchen) illustrates the cost of running partial loads. The [machine manual, page 29](https://www.hobartcorp.com/sites/default/files/webdam-assets/CLeN%20Dishwasher%20Instruction%20Man%20Eng%20Frn%20Spn%20F47607%20%2811-21%29.pdf#page=29) identifies work left after the final wash.

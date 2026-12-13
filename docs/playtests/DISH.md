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
node --test tests/cleanup.test.mjs tests/shift-loot.test.mjs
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

## What to try next

Real dish crews return clean ware, clear waste, mop and sometimes help with prep. The [National Restaurant Association's job descriptions](https://restaurant.org/education-and-resources/learning-center/workforce-engagement/restaurant-industry-job-descriptions) support that mix. [Hobart's workflow guide, page 4](https://warewash.hobartcorp.com/hubfs/24-IFEG-0049_Hobart-K-12-Guidebook_DIGITAL.pdf?hsLang=en#page=4) separates incoming soil from outgoing clean ware. Its [operations case study](https://blog.hobartcorp.com/blog/improving-the-productivity-efficiency-of-your-kitchen) illustrates the cost of running partial loads. The [machine manual, page 29](https://www.hobartcorp.com/sites/default/files/webdam-assets/CLeN%20Dishwasher%20Instruction%20Man%20Eng%20Frn%20Spn%20F47607%20%2811-21%29.pdf#page=29) identifies work left after the final wash.

1. Give the first worker a rack choice on an ordinary load. Let a quick rack handle lightly soiled pieces and leave stuck food for the scrubber. Keep one queue. Verify no dish earns credit twice.
2. When the pit is quiet, offer a nearby table reset or ingredient prep beside the rack. Show the incoming dirty count and let the player decline. Measure how often a helper returns before the kitchen loses a point.
3. Show the clean stack reaching the pass when the kitchen recovers. Test a final machine clean only when that machine ran. Keep the existing closing estimate and test whether the crew can identify the cheapest way home without opening a separate panel.

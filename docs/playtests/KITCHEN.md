# Cook and Chef playtest

**Test question.** Can a new Cook make meaningful choices about stock, simultaneous orders and covering the pass while other people work the floor?

## What to practice

[O*NET’s short-order cook profile](https://www.onetonline.org/link/details/35-2015.00) describes restocking and synchronizing plates for a table. Its [restaurant cook profile](https://www.onetonline.org/link/summary/35-2014.00) adds heat control, portioning and presentation. One operator’s [kitchen training manual, pp. 8–9](https://mobys.com/wp-content/uploads/Mobys-BOH-Training-Doc-2020.pdf#page=8) describes prioritizing prep and starting slower food first. [The expediter on p. 15](https://mobys.com/wp-content/uploads/Mobys-BOH-Training-Doc-2020.pdf#page=15) checks timing, changes and readiness across stations. The useful skill to test in [RRO’s kitchen](../CAREER.md#cook-several-orders-at-once) is getting a whole table ready together.

## Reproduce

```
npm run build:server
node --no-warnings --test tools/playtest/kitchen.mjs tools/playtest/kitchen-npc.mjs
node --no-warnings tools/playtest/crew.mjs --full --paced
node --no-warnings tools/playtest/crew.mjs --full --rush
node --no-warnings tools/playtest/crew.mjs --full --rush --paced
```

The [solo driver](../../tools/playtest/kitchen.mjs) uses temporary in-memory restaurants, timed service and actual employee commands. The clock advances once per simulated second. Scripted swipes and placements use the test input helper. Doneness, table assignment and timings can vary. These runs test handoffs and scheduling. Mouse difficulty, readability in motion and voice coordination still need human play.

## Opening and first pickup

At 18:00 local time, Morgan clocked in as Cook at the Bellwether with six burners and one starting kitchen skill. The owner bought a mixed $48.60 practice assortment of whole ingredients using the opening order. Each run offered one main.

| Elapsed | Observed in one burger run |
|---|---|
| 00:15–01:05 | Portioned three proteins and prepped tomatoes and basil. Each five-cut batch produced one −6%, one +6% and three standard pieces. Earned 51 personal XP across five batches. |
| 05:00–05:20 | T3 arrived, then greeting, drinks, order and a grill ticket. Prepared tomato saved a live cutting step. |
| 05:21–05:24 | Started a thinner medium-well burger, left it cooking and fired a thicker medium-rare burger for T2. |
| 05:34–05:35 | Switched between pans. A 91° and an 84° turn returned 96% and 98% match. Both reached 100 quality. |
| 05:37 | Covered Chef. Perfect placement still carried an 18-point role penalty. Inspection scored 85 and the finished plate scored 93. |

A separate steak run required a sear and seven seconds of basting. On the tasting order, basil was ready, so only onion and cheese needed live cuts. After searing, three butter sweeps and half a turn of the onions finished the hot dish.

**Best decision.** Two very different cuts needed pulling one second apart. Picking a thickness lets the Cook separate those finishes. **Weak moment.** After five batches, 235 seconds of prep remained. Show quantities promised and ready beside the drawer before encouraging further slicing. Extra prep risks spoilage. At the pass, identify the slow plate by table and current step without revealing a hidden finish time.

## Crew and NPC checks

The [Cook policy](../../tools/playtest/kitchen-plan.mjs) finishes claimed work, prioritizes double orders on free burners, then other heat, live prep and finally Chef cover. Ties follow the priority order in the Cook's view. Letting the NPC Chef work saves a role penalty but can leave a plate waiting. The crew driver works one ticket at a time. The solo driver tests simultaneous pans.

The first unrestricted rush exposed 574 retries on unavailable protein after 31:18 and three unfinished grill tickets. High-touch diners could request portions already promised to seated parties. After making those repeat orders respect reservations, both rush runs finished with zero stock errors and zero expired tickets. The opening order contained 120 ready cuts.

| One simulated hour | Parties served | Covers | Cook prep / heat / Chef cover | Mean review |
|---|---:|---:|---:|---:|
| Paced lunch | 88 | 267 | 101 / 108 / 72 | 4.39 |
| Unrestricted rush, retest | 105 | 271 | 61 / 114 / 15 | 4.32 |
| Paced rush, retest | 96 | 282 | 95 / 113 / 59 | 4.39 |

In the unrestricted rush, the last Cook action came at 40:32, leaving over 19 minutes idle. With a three-table cap and seating stopped two minutes before close, the Cook worked until 58:27. These runs preceded the dining pauses. The [next crew trials](CREW.md) tested an early stock warning that lets the owner slow seating or use whole cuts. One run per setting cannot establish optimal capacity.

Previously an NPC could finish a steak in a single tick. [Focused regressions](../../tools/playtest/kitchen-npc.mjs) now check recipe pacing, 15 seconds of first refusal when a Cook shares the job, at most two pans per NPC helper, one stock debit through sear and baste, continued ownership after restart and rejection of eight player attempts to control NPC pans. A broken range blocks new fires. NPCs still resolve non-grill work after an elapsed delay, so these tests cannot estimate physical walking time.

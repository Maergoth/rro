# Five players from prep to close

A new owner who lets every available table fill can use the entire opening order well before the last guest arrives. In our open dinner, the Cook finished at **41:22**. In the dinner where the owner slowed seating after a stock warning, the Cook finished at **59:30**. Both served 263 people. They came in different sized parties.

## How to try this with friends

1. Start a new house. Save your menu before you [fill the cart](../../artwork/review/career-stock-basket.png). Budget for extra patties or whole cuts if you expect a long rush. Only the first delivery is instant.
2. Pick Owner, Host / Busser, Server, Cook and Dishwasher. Leave Chef and Manager coverage to the house. Reserve an hour. Check the opening drawer and borrow tools before service starts.
3. Start with [Limit to 3](../../artwork/review/career-stock-pace.png). Have the Host seat a real party, the Server run the drinks and the Cook beat the first ticket to the pass. A free worker can preview cover. Nobody needs to leave their assigned duty.
4. Open seating when the team is comfortable. During a rush, ask the owner to watch the stock estimate and the pit. Keep an eye on who is losing time on the floor. Send a private message through [People](../../artwork/review/career-social-chat.png).
5. Pause arrivals for the last tables. A party can still ask for more. At closing, compare clocking out immediately with staying to clear the pit. Check the closing charges, review averages and hourly offers.

## Role research and playthroughs

Three agents researched their stations, tested solo shifts and authored decision functions for the shared game. Each linked report includes sources, traces, implementation details and further test questions.

- [Server and Host](SERVICE.md) tested the first drink, hot food, repeat requests, guest preferences and checks. The [floor policy](../../tools/playtest/service-plan.mjs) protects the pass and first round while allowing urgent older tickets through.
- [Cook and Chef](KITCHEN.md) tested prep, grill timing, shared burners, NPCs and the pass. The [kitchen policy](../../tools/playtest/kitchen-plan.mjs) prioritizes doubles and handles plating when the grill is clear.
- [Dishwasher](DISH.md) tested waste, scrubbing, sorting, spills, maintenance and overtime. The [pit policy](../../tools/playtest/dish-plan.mjs) waits for efficient loads and helps on the floor when pressure is low.
- [Owner and Host](../../tools/playtest/crew.mjs) use the actual restaurant budget, room capacity and incoming parties. [OpenTable’s availability guide](https://support.opentable.com/s/article/Advanced-availability-setup-in-GuestCenter?language=en_US) informed the decision to give the lead a pacing control. The particular three-party cap, timing and forecast are game balance choices.

## What changed after the first attempts

An empty first kitchen accepted guests. Eight groups entered the first short test and the crew served no meals. A live restaurant now reserves only stocked mains. The first cart proposes 120 ready portions, distributed by menu and demand. The owner or Chef can change the quantities or decline the purchase. A stocked replay finished seven parties during four minutes of service.

One full rush produced 574 rejected cooking attempts on three stalled tickets. High-touch diners could request a portion already held for another table. All order paths now check the same available cuts. The number measures repeated commands on stalled tickets. It does not count distinct diners. The harness fails if a live cook receives another out-of-stock rejection.

The first Host puzzle displayed unrelated party counts. [Seat assignments](../../artwork/review/career-host-seating.png) now match the actual table. NPC cooks occupy burners while food cooks. After delivery guests get time to eat. [Check-back, clearing and payment](../../artwork/review/career-table-service.png) use the current guests, their order and the check. Dish loads affect the kitchen and the final worker sees the cost of calling relief.

## Measurements after dining pauses and the stock forecast

These are individual observations. Party sizes, orders, traits, menu choices, skill checks and arrival timing vary. Each trial starts a new financed restaurant and spends $226.25 for the same opening stock. Cash change is the sum of the restaurant ledger entries in this trial, including stock, supplies, chargeable operations, cleaning and the loan payment. It excludes future month-end costs and personal tips.

| Local service and owner choices | Tables finished | Guests served | Mean review | Server handled checks | Last Cook action | Cash change |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Lunch, three tables | 84 | 226 | 4.40 | 78 | 58:44 | +$921.75 |
| Dinner, open | 104 | 263 | 4.33 | 36 | 41:22 | +$1,419.86 |
| Dinner, three tables | 85 | 250 | 4.40 | 83 | 59:31 | +$1,487.16 |
| Dinner, forecast | 87 | 263 | 4.39 | 79 | 59:30 | +$1,560.80 |
| Dinner, open plus owner cover | 105 | 272 | 4.29 | 51 | 37:03 | +$1,423.83 |
| Dinner, forecast plus owner cover | 96 | 285 | 4.37 | 88 | 59:21 | +$1,637.55 |

The three-table and forecast crews paused new seating at 58:00. Both forecast crews changed from open to three at 08:00 when they saw 104 free mains and an estimated 26 minutes of supply. A three-person party left unfinished during the forecast run without cover. One order ticket expired. All six runs reached settlement without a stock rejection. Earlier role notes document intermediate builds.

**Owner workload.** The opening budget was the only required owner ticket. The owner who covered during the forecast run finished 152 additional tickets, including 43 check-backs and 34 clearances. During the open run the owner covered 326 tasks and the kitchen ran out even earlier. Fast help alone cannot protect the supply. The idle station now offers [one optional preview](../../artwork/review/career-cover-offer.png) after giving the assigned station four seconds. Selecting it leaves the job unclaimed until the player starts it.

**Coordination.** With a covering owner there were 19 and 24 lost claim races, compared with one to four in the other trials. Each lost race left the winner in control. Inputs in the script often have identical timestamps, so its fixed submission order can favor the owner. Ask human groups whether the cover option helps them coordinate or takes work they wanted to do for themselves.

## Reproduce

```powershell
npm.cmd run build:server
node --no-warnings tools/playtest/crew.mjs --full --paced
node --no-warnings tools/playtest/crew.mjs --full --rush
node --no-warnings tools/playtest/crew.mjs --full --rush --paced
node --no-warnings tools/playtest/crew.mjs --full --rush --adaptive
node --no-warnings tools/playtest/crew.mjs --full --rush --cover
node --no-warnings tools/playtest/crew.mjs --full --rush --adaptive --cover
node --no-warnings --test tests/seating.test.mjs tests/input-batches.test.mjs tests/first-input.test.mjs
```

Run one process per trial. Omitting `--full` preserves five minutes of prep and clips service to four minutes. Each run writes the timeline and a summary under `run/playtest`. Repeating the same options overwrites that pair of files.

The test creates five characters in a private in-memory database. Each worker chooses from their own filtered snapshot. The driver waits for all decisions before advancing its test clock by one second, resolves the input batch with the live frame resolver, then ticks the game. Production time and player saves stay untouched. NPCs fill vacant duties. The driver uses scripted visual solutions with delays and real cook times. It does not measure mouse dexterity, travel over a network or a human group’s ability to communicate. Separate Godot runs exercised the actual controls.

## Next human test

Try a whole-cut reserve with a beginner Cook. Measure the reaction to the stock warning, how often the owner can help without stealing the Server’s tables and whether the dish pit gets enough variety at three parties. Compare two crews at neighboring sites before using these results to tune PvP. No trial here establishes an optimal capacity or proves a human crew can maintain the scripted pace.

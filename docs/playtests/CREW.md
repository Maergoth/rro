# From prep to close with five or six workers

## Paid cleaning and special guests

All four runs below used a fresh 1% friend chance. The server chose guests, seats and orders. The scripted crew shared a clock and resolved input once per second. Each hour included five minutes of prep, a forced inspection at minute 30 and a two-minute last call. In the first pass, using only a 4.7-star cutoff, none of the four crews earned a single increase. We repeated the runs with the [individual happiness rule](../CAREER.md#friends-and-food-critics).

| Crew | Diners who finished | Friend parties | Critic parties | Delighted diners | Friend chance at close | Chair complaints | Wipes | Sanitation at inspection / after bill | Bill |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Lunch, five, limit three | 255 | 0 | 2 | 8 | 1.8% | 9 | 30 | 100 / 100 | $34.45 |
| Dinner, five, owner covers | 257 | 2 | 1 | 10 | 2.0% | 1 | 38 | 98 / 100 | $34.45 |
| Dinner, six, two servers | 285 | 2 | 0 | 7 | 1.7% | 2 | 40 | 98 / 100 | $34.45 |
| Dinner, five, skip wipes | 257 | 1 | 4 | 9 | 1.9% | 28 | 0 | 68 / 96 | $68.90 |

The five-person dinner with wipes also had one walkout of two diners. All five friend parties tipped 30%. In the neglected restaurant the inspector found dirty chairs at T7, the dish station, the drink station and the grill. Paid cleaning improved sanitation to 96, but the 24-hour warning stayed in force. Check the [example panel](../../artwork/review/career-guest-report.png) for the in-game presentation. The Godot test seats a friend and an anonymous critic, supplies a favorable meal and triggers the final reset. Only then does the server send the critic review. A separate sample checks the maximum report layout.

These are separate, randomized hours with scripted visual inputs. Matching dinner cover counts do not establish a demand effect at a busy, capacity-limited restaurant. The [controlled tests](../../tests/inspection-appeal.test.mjs) isolate demand, competing venues, expiry and recovery. The [meal tests](../../tests/special-visits.test.mjs) compare a good and a poor meal, stock use, dirty dishes and spills. A clean, vacant room cannot cancel a prior warning or change the bill.

## Previous build before paid cleaning

In an earlier scripted dinner with owner cover, the team wiped 40 dirty areas. One table complained about a chair. A separate dinner using the same policy except for skipping wipes ended with 25 complaints. Both crews bussed tables and cleared the pit. No mandatory opening budget quiz remains.

### Earlier shared playtest results

Each run booked an hour, included five minutes of prep and used the same opening basket. The two-minute cutoff fired on the server. An inspection was forced at minute 30 for comparison. Orders, guests, seat checks and skill rolls varied between runs. These are individual simulations, without human mouse input or network travel time.

| Crew and policy | Guests | Tables | Wipes | Tables complaining about chairs | Sanitation at inspection / close | Cleaning charge | Mean review | House cash change |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Lunch, five, limit three | 215 | 79 | 24 | 6 | 96 / 100 | $34.45 | 4.39 | +$899.41 |
| Dinner, five, adapt and help | 276 | 99 | 40 | 1 | 100 / 100 | $34.45 | 4.38 | +$1,586.67 |
| Dinner, five, skip wipes | 267 | 94 | 0 | 25 | 68 / 32 | $68.90 | 4.36 | +$1,526.05 |
| Dinner, six, two Servers | 287 | 95 | 42 | 1 | 100 / 100 | $34.45 | 4.38 | +$1,770.33 |

**Which work mattered?** The lunch Dishwasher used quiet periods to wipe 24 areas. During the five-person dinner the working Owner handled 38 wipes and the Dishwasher did two. The crew that skipped them carried 14 dirty areas into its next booking. The inspector flagged the dish station, two tables' chairs, the grill and the prep counter. The room kept operating. A passed inspection cuts the house's existing $45.93 furniture cleaning charge by a quarter. Findings add half. Those earlier charges covered neither labor nor dirt removal. The current bill removes 80% of remaining dirt.

**How was the floor shared?** The [two-Server test](SERVICE.md) measured 67 conflicting Server claims before Host suggestions and 11 after adding them and adjusting the test players' handoff policy. In that six-worker run the two Servers lost eight claims between them and earned $715.64 and $922.23 from 44 and 51 tables respectively. The Owner lost two claims. The winning command follows the normal first-click rule. There were no failed visual steps in these scripted runs.

**What still needs human testing?** In the six-worker dinner, the lead saw no free mains for 306 seconds. A larger order or extra whole cuts might be worthwhile. One Server can still reach maximum loot odds early in a busy house. Test whether a working Owner wants to spend so many gaps wiping. Measure how often a new player sees a stain, who actually handles a complaint and whether two Servers find the suggestions useful in voice chat.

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
- [Owner](OWNER.md) and [Host](../../tools/playtest/crew.mjs) use the actual restaurant budget, room capacity and incoming parties. [OpenTable’s availability guide](https://support.opentable.com/s/article/Advanced-availability-setup-in-GuestCenter?language=en_US) informed the decision to give the lead a pacing control. The particular three-party cap, timing and forecast are game balance choices.

## What changed after the first attempts

An empty first kitchen accepted guests. Eight groups entered the first short test and the crew served no meals. A live restaurant now reserves only stocked mains. The first cart proposes 120 ready portions, distributed by menu and demand. The owner or Chef can change the quantities or decline the purchase. A stocked replay finished seven parties during four minutes of service.

One full rush produced 574 rejected cooking attempts on three stalled tickets. High-touch diners could request a portion already held for another table. All order paths now check the same available cuts. The number measures repeated commands on stalled tickets. It does not count distinct diners. The harness fails if a live cook receives another out-of-stock rejection.

The first Host puzzle displayed unrelated party counts. [Seat assignments](../../artwork/review/career-host-seating.png) now match the actual table. NPC cooks occupy burners while food cooks. After delivery guests get time to eat. [Check-back, clearing and payment](../../artwork/review/career-table-service.png) use the current guests, their order and the check. Dish loads affect the kitchen and the final worker sees the cost of calling relief.

## Earlier runs before the new Owner, service and sanitation rules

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

**Owner workload.** These older builds still required an opening budget ticket. The owner who covered during the forecast run finished 152 additional tickets, including 43 check-backs and 34 clearances. During the open run the owner covered 326 tasks and the kitchen ran out even earlier. Fast help alone cannot protect the supply. The idle station now offers [one optional preview](../../artwork/review/career-cover-offer.png) after giving the assigned station four seconds. Selecting it leaves the job unclaimed until the player starts it.

**Coordination.** With a covering owner there were 19 and 24 lost claim races, compared with one to four in the other trials. Each lost race left the winner in control. In these early runs identical timestamps could favor the owner. The current driver staggers the workers’ response times across ticks. Ask human groups whether the cover option helps them coordinate or takes work they wanted to do for themselves.

## Reproduce

```powershell
npm.cmd run build:server
node --no-warnings tools/playtest/crew.mjs --full --paced --visit
node --no-warnings tools/playtest/crew.mjs --full --rush --adaptive --cover --visit
node --no-warnings tools/playtest/crew.mjs --full --rush --adaptive --cover --visit --neglect
node --no-warnings tools/playtest/crew.mjs --full --rush --adaptive --cover --two-servers --visit
node --no-warnings --test tests/seating.test.mjs tests/input-batches.test.mjs tests/first-input.test.mjs tests/sanitation.test.mjs tests/guest-standards.test.mjs
node --no-warnings tools/three/sanitation-fixture.mjs --render
```

For the last command, set GODOT to your staged client’s Godot 4.4.1 executable. It uses an isolated profile and a real WebSocket connection. The client walks through the inspection report, wipes the prep counter and chairs, then verifies the report stayed unchanged.

Run one process per trial. Omitting `--full` preserves five minutes of prep and clips service to four minutes. Each run writes the timeline and a summary under `run/playtest`. Repeating the same options overwrites that pair of files.

The test creates five characters (six with `--two-servers`) in a private in-memory database. Each worker chooses from their own filtered snapshot. The driver waits for all decisions before advancing its test clock by one second, resolves the input batch with the live frame resolver, then ticks the game. Production time and player saves stay untouched. NPCs fill vacant duties. The driver uses scripted visual solutions with delays and real cook times. It does not measure mouse dexterity, travel over a network or a human group’s ability to communicate. Separate Godot runs exercised the actual controls.

## Next human test

Try a whole-cut reserve with a beginner Cook. Measure the reaction to the stock warning, how often the owner can help without stealing the Server’s tables and whether the dish pit gets enough variety at three parties. Compare two crews at neighboring sites before using these results to tune PvP. No trial here establishes an optimal capacity or proves a human crew can maintain the scripted pace.

# First Round · Server and Host playtest

## What a player should notice

The fun choice is whether to run hot food, keep a new table from waiting on drinks or finish the check that will free a seat. A rush should make another pair of hands valuable. A quiet room should let one server look after a table from greeting through payment.

Two venue guides informed this pass. [Tavern on the Point’s service outline](https://tavernonthepoint.com/wp-content/uploads/2020/06/Day-2-SOP-12-Steps-of-Service.pdf) connects beverage service, seat numbers, the food runner and the server’s first check after delivery. [RestaurantOwner’s service training handout](https://www.restaurantowner.com/webinar/data/2020/CompetentServiceCaringHospitality-StepsofService.pdf) suggests greeting within a minute of seating, bringing drinks back in two to four minutes, running prepared food immediately and checking back after the first bites. These are examples of house standards. Use the sequence and urgency in the game. Keep the existing guest patience and review systems instead of imposing a second set of real-time deadlines.

## Timed playthroughs

I ran the actual server in memory, using a new financed restaurant in the Mid-Atlantic, a one-hour booking, five minutes of prep and one-second simulation ticks. The solo samples covered the first 120 seconds at lunch and 165 seconds at dinner. The player clocked in as Server or Host. NPCs filled the other jobs. Scripted inputs specified the pointer choices and pour lengths. A separate Godot run replayed the new controls with mouse events against those same ticket descriptions. These timings measure game behavior, not human reaction speed or a network round trip.

| Test | Before | Result after the changes |
| --- | --- | --- |
| Seat a party | Two guests reserved T1. One arrival asked for parties of four, two and five at T3, T4 and T8. | T1 actually had two seats. One sweep placed two menus. The party of three at T2 received three. The Server greeting appeared after seating. |
| Burger and plain soda at lunch | Check-in, dessert and payment all asked for the main, side and drink again. Nine picks repeated the same order. | The first round was out at 7.8 s. The kitchen received the order at 11.8 s. I collected the finished burger at 34.4 s, checked the guest, cleared the plate and glass and issued a receipt. A $52.92 check yielded a $10.05 tip after reset. |
| Steak duo and Sunset cocktail at dinner | The NPC cook could finish a steak in one second. One- and two-course tables converged too quickly. | A deliberately long first pour showed “Rum · 20 ml over” and scored 43. The other two pours scored 100. The first course reached the pass at 53 s and grilled tomato at 77 s. A fork went to seat 2 and water to seat 3. The guest kept their drink. A single $104.38 check earned $16.70 at departure. |
| No opening stock | Eight tables ordered and no sear could start. All tips remained at zero. | In timed service an empty kitchen admitted no new parties during the sample. A first purchase of ready portions let service proceed. |

The first drink matters because pouring it promptly frees the order ticket. The overpour feedback works particularly well. I knew what went wrong and could make the next two pours count. The first run exposed a pacing problem. I could sprint straight through check-back and clearing without giving the guests a chance to eat.

The revised lunch replay delivered at 42.2 seconds, released check-back at 51 seconds and cleared for dessert at 68 seconds. Over dinner, the final course landed at 85.7 seconds and the two follow-ups appeared at 91 and 103 seconds. The gaps let a server greet another table or run a drink. The service timer begins when the task becomes available.

## What changed

* **Host.** Admission reserves a real table. The host taps or sweeps across distinct place settings. Any set of seats on that table works if the party fits. The host cannot displace a seated group or occupy a training table.
* **Eating.** Repeat the same order during a rush and off hours. Check for a two-minute pause after drinks and another after the main reaches the table. Clearing follows the party’s eating time from delivery. The first simulation tick after each pause opens the ticket with its full service window. The server persists waiting tasks in the dining state. Neither humans nor NPCs can claim them early. Genuine extra orders can still be placed and answered, and unfinished dining tasks expire at close. Practice and untimed fixtures have no wait.
* **Two-bite check.** Drag water, a napkin or a fork to the requesting seat. A larger party can have two simultaneous requests. High-touch groups with at least two diners always do.
* **Before dessert.** Drag the actual plate to the bus tub or takeaway box and clear or leave the drink. This prepares the table. There is no dessert sale in the current menu.
* **Payment.** Choose the number of checks, review the shares and issue the paper or digital receipt the guest requested. Spare cents are distributed across checks. The bill uses the same regional amount, price adjustment and successfully served extras as tips. A mistake affects service performance. It cannot change a guest’s spending, pay a second time or choose a tip. A digital receipt is an in-game interaction only.
* **Compatibility.** Practice and old tickets without seat or check data finish their previous steps. New boards contribute one scored step apiece. Returning a partly filled board discards the unfinished gesture. The next worker sees the same request.

## Group play

The [Server policy](../../tools/playtest/service-plan.mjs) checks the worker’s visible queue once per simulated second between tickets. It finishes claimed work, then protects any ticket with less than five seconds left. After that it favors visible calls for another order, plates on the pass, first drinks, greetings, food orders, check-backs, payments and dessert preparation. A Server with time to help looks for a Host ticket after five seconds if the Host is busy or absent, twelve if a Host is available, or immediately if urgent. An unseen call never participates.

In one early five-person run with a three-table cap, the Server handled 88 greetings, 88 drink tickets, 109 tray runs and 82 payments. In an uncapped dinner run the same policy handled 88 greetings, 100 drinks, 128 tray runs and only 34 payments. Other staff and NPCs picked up unfinished work. These runs used different demand and seating settings and preceded the shorter Host action. They show where the handoffs went, not which change caused them. Watch the share of checks that return to the original server before tuning tips or NPC takeover speed.

## Competing for tables and helping teammates

**Sections** on the office computer groups nearby tables and balances seats across the Servers on duty. Test a manual reassignment, a new arrival at that table and a greeting by someone outside the section. The assignment guides coverage. Anyone can greet the guests.

**Greet** ends after two different lines. Hover over the four lines or move through them with the arrows. Look for two smiles and two frowns. The first pick should stay checked and unavailable. The second should finish the greeting. Check both smiles, a mixed pair and both frowns. A delayed server reply should leave the guest visible without a claim banner. Try one greeting immediately after seating and another once the guests are ready for drinks.

**NPC coverage.** In a live shift, other NPCs wait until five minutes after the last table visit and at least 90 seconds after work becomes available. A return visit restarts the five-minute clock. If the greeter leaves the shift, regular coverage resumes. An NPC carrying a tray can complete the delivery. See [the paced shift test](../../tests/server-tips.test.mjs).

**Current tip assignment.** The employee who first greets the guests receives the tip. The greeter can hand off before the first drink order. Another employee can serve every remaining course and take payment without transferring the tip. An NPC greeting creates no later player payout. On departure **My scores** shows the recipient the tip, rate and check amount. Helpers see who earned the tip. A new party starts fresh at that table.

**Current table-contact test.** In [the focused replay](../../tests/table-checkin.test.mjs), a party started at 75 satisfaction. The first ordinary check cost 1. A second check and a manager observation by the same worker left it at 74. That worker could still choose **Manager check-in** for 79 because another employee greeted the party. Each distinct employee incurs that ordinary contact cost once. Hosting at the stand, pouring at the bar and loading at the pass are exempt. The check-in has its own single receipt for the entire party and adds 5 service evidence. An otherwise identical uncapped review gained 0.50 service stars and 0.10 stars overall. A second worker, a duplicate command and another seat at a joined table cannot repeat the bonus.

### Earlier handoff experiments

These runs predate the current greeting, tip and check-in rules. Keep their outcomes as historical comparisons. Re-run before using these numbers for balance.

The replay workers give the recommended Server one second to greet. When another Server leads a table, a free teammate can run food immediately if the lead is busy, or after two seconds if the lead is free. Other work waits four or seven seconds respectively. Urgent tickets and calls for more food bypass these courtesies. These are choices made by the test players. No game timer limits who can help.

| One-hour rush, six people, two Servers | Lost Server claims | Greeting conflicts | Served parties | Average review | Tables tipped to each Server |
| --- | ---: | ---: | ---: | ---: | --- |
| Visible tip lead alone | 67 | 42 | 102 | 4.38 | 57 and 45 |
| Host hints and revised handoffs | 11 | 3 | 102 | 4.38 | 59 and 43 |

Both runs used adaptive seating, voluntary cover and an inspection at the same time. Generated parties and orders varied. The second run paid $1,073.95 and $660.83 in tips. Both players reached the $100 loot score cap early. An earlier lunch with two Servers paid $891.30 and $607.29.

**Current Server loot** gives one point per full $1 in tips up to 100. Until the first hour finishes, the score uses total tips. After that, divide total tips by the exact hours on the clock, including fractions. At 90 minutes, $1.50 in total tips earns one point. Time away and the one-minute eligibility grace never enter the divisor. The calculation changes only the odds for new offers. Wallet cash and offers already rolled stay intact.

| Chance begins | Score | 1 hour | 90 minutes | 2 hours |
| --- | ---: | ---: | ---: | ---: |
| Purple | 86 | $86 | $129 | $172 |
| Orange | 96 | $96 | $144 | $192 |
| Maximum odds | 100 | $100 | $150 | $200 |

In two separate six-minute dinners with two Servers and NPC coworkers, Godot replayed the live queue and receipts. The two workers settled 27 and 28 tables. Each run had one contested claim and one tip went to someone other than the greeter. The replay checked every contested claim against its input time, verified one payment per table and reconciled private totals.

## What guests notice

At arrival, ordinary diners and food critics draw independent expectations. The party’s budget above the regional base meal contributes up to one fifth. The meal they ultimately choose cannot change the draw. A second private roll decides whether they notice crumbs when the Host seats them. Wiping the chairs before seating still works. Someone noticing after a previous party creates one cleanliness complaint for that table, even if three diners notice. The manager can respond under **Guest care**. Wiping afterward protects the next group. The complaint remains in this visit’s review.

For an average diner the three dirt levels give a 12%, 24% or 36% chance of noticing. One complaint costs 2, 4 or 6 cleanliness points respectively. After normal recovery, average expectations across the party scale unresolved losses by 0.70 to 1.30. Praise and clean service stay unchanged. Player visits retain performance-only reviews. Older parties without private draws receive neutral treatment.

## Critics and friends

Each arriving NPC party rolls once for the entire table. A new restaurant starts with a 2% chance of a food critic, 1% chance of friends and 97% chance of ordinary guests. These visits use the same seats and menu as other customers. Player visits and training are ineligible.

* **Anonymity.** The live party, tickets, queue, wardrobe and employee and observer views treat critics as ordinary diners. Payment and reconnect preserve that state. Only a departed party with a published review reveals its table in Room check. Test both good and bad meals in [special-visits.test.mjs](../../tests/special-visits.test.mjs).
* **Food critics** give food 60% of the review and each other dimension 10%. An excellent meal with five stars for food and three for everything else earns 4.2 overall, enough for a favorable review. The same performance earns 3.4 with ordinary guests. Two stars for food and five for everything else earns only 3.2 from the critic. A favorable critic adds 0.20 stars to the house’s reputation on top of any positive change, or 0.13 during dinner rush, up to five. An unhappy critic follows the usual reputation rules.
* **Friends** leave a 30% tip for the Server who earned it, skip cleanliness complaints and make no mess. Their overall review gains 0.8 stars with a minimum of 4.5 and a maximum of five. The individual dimensions still show the actual performance. The normal tip cap remains 20% on other visits.
* **Growing the friend chance** depends on each diner’s experience. Each extraordinarily happy ordinary diner or critic adds 0.1 percentage points to that location’s chance. If one of two diners qualifies, a new restaurant goes from 1% to 1.1%. If both qualify it goes to 1.2%. Friends cannot recruit more friends. The chance stops at 10%, leaving critic odds unchanged.

A starter restaurant earned 4.4 stars even with perfect scores on every task in a test meal. Relaxed guests can be delighted by that visit. At departure, take the table rating in hundredths and add one for every point the diner’s private standards fall below 35. A result of 470 or better qualifies. The adjustment applies once to friend growth and leaves the public review and tip unchanged. Tune the threshold with `EXTRAORDINARY` in [guest-standards.ts](../../apps/server/src/guest-standards.ts).

| Table review | Diners who qualify |
| --- | --- |
| 4.3 or lower | None |
| 4.4 | Standards of 5 or lower |
| 4.5 | Standards of 15 or lower |
| 4.6 | Standards of 25 or lower |
| 4.7 or higher | Everyone eligible |

## Reproduce

Run from the repository root. The first purchase is 16 portions. Use `--empty` to skip it and `--focus` to follow the first claimed table. Ticket IDs, guest requests and scores can vary between runs.

```powershell
npm.cmd run build:server
node --no-warnings tools/playtest/service.mjs --host
node --no-warnings tools/playtest/service.mjs --focus
node --no-warnings tools/playtest/service.mjs --focus --rush --mistake
node --no-warnings tools/playtest/service.mjs --empty
node --no-warnings tools/playtest/crew.mjs --paced
node --no-warnings tools/playtest/crew.mjs --full --rush --adaptive --cover --two-servers --visit
node --no-warnings tools/playtest/service-pair.mjs
node --no-warnings tools/playtest/service-pair.mjs --blind
node --no-warnings --test tests/guest-standards.test.mjs tests/guest-experience.test.mjs tests/service-recovery.test.mjs tests/server-tips.test.mjs tests/loot-table.test.mjs
node --no-warnings --test tests/menu.test.mjs tests/reorders.test.mjs tests/server-tips.test.mjs tests/visual-tasks.test.mjs
```

Point `GODOT` at the Godot 4.4 console executable. Add `--render` to the Host or focused Server command to exercise native pointer input. The review images land in `run/models/career-host-seating.png` and `run/models/career-table-service.png`. The service sheet shows three successive interactions stacked for comparison. The game presents each board separately.

The paired replay uses separate filtered views in one in-memory shift. Use `--lunch` to change the pace, `--blind` to hide both kinds of hints from test players or `--render` to open the queue and click **My scores** in an isolated Godot session. It saves the visit history under `run/playtest` and the rendered comparison at `run/models/career-service-leads.png`.

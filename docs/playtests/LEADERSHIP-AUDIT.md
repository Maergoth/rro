# Owner and Manager playtest

**The best decision in this run was putting an existing ingredient back on the menu.** At 08:00 the kitchen had about two minutes of burgers left. The fastest delivery would arrive after the one-hour shift. The Owner could keep selling a simple dish until it ran out, ask for prep, slow admissions or enable a harder dish the kitchen already had in stock. One decision changed what the cooks had to do and how many customers the house could serve.

## What belongs on the floor

The [US Bureau of Labor Statistics](https://www.bls.gov/ooh/management/food-service-managers.htm) describes managing cash, covering stations during surges and dealing with dissatisfied customers. [O*NET](https://www.onetonline.org/link/summary/11-9051.00) includes verifying deliveries, managing inventory and resolving complaints. Those responsibilities work well as choices about a specific shortage, ticket or table. Giving the lead another scheduled checklist would compete with watching the room.

Labor matters even between orders. Full-service respondents to the [National Restaurant Association’s survey](https://restaurant.org/research-and-media/research/restaurant-economic-insights/analysis-commentary/restaurant-labor-costs-are-well-above-historical-averages/) reported median 2024 labor costs including benefits of 36.5% of sales. That figure provides context for the cost of delaying close, without prescribing a game balance target. [Kimes and Thompson’s Cornell study](https://ecommons.cornell.edu/entities/publication/5c68bf3c-295b-4539-a1aa-836973e175c6) modeled how changing table sizes in one restaurant could serve more customers at the same waits. A future advanced layout decision could show which party sizes a particular floor turns away.

## Working owner

**The owner can work a floor job and keep the controls.** The property’s Choose duty screen and Group up use the same [crew suggestions](../../apps/server/src/crew.ts). An untrained floor worker starts with Server if it is open. A trained Cook gets Cook if the station is uncovered. A new five-person crew with no floor specialization saw Server, Cook, Host/Busser, Chef and Dishwasher. NPCs covered the remaining stations. Suggestions consume no seats. Ready reserves a job for ten minutes.

In the [Godot picker](../../apps/client-godot/scripts/team_room.gd), I selected Chef, received a different roster suggestion and visited the gear shop. Chef stayed selected. A held reservation took precedence on return. The optional business desk remains available. Existing saved crew choices are preserved, including older Owner defaults that look identical to manually chosen desks.

In a two-account shift, the proprietor picked Cook and the teammate took the desk. The Cook edited the menu, ordered two whole strip loins for $28, restricted seating, viewed the projection and declared monthly training. The teammate had none of those owner permissions. Before training, both portioned meat perfectly. The Cook earned 11 character XP including the duty bonus and the teammate earned 10. Manager-only Guest Care still requires Manager duty.

The settlement check used 20 finished premium tables as fixed receipts. Fifteen minutes on Server and 15 on Host/Busser earned the proprietor 10 Owner Fundamentals XP once, whether still working at close or already clocked out. A second settlement attempt paid nothing extra. Working one second under half the shift or serving an empty room paid zero. No milestone alone generated a purchase offer. The old server failed both profitable cases.

## Owner trials

Five isolated, unseeded dinner shifts ran against the live service with an accelerated clock, one-second ticks, a financed Mid-Atlantic house, five minutes of prep, 6 pm local start and NPC station staff. Cash change includes the opening basket, loan payment and close. The runs demonstrate possible outcomes. Random guests and service quality vary, so a single comparison cannot establish an optimal strategy.

| Last seating with 430 burger portions and plain soda | Tables paid | Guests paid | Guests who walked out | Change in cash |
| --- | ---: | ---: | ---: | ---: |
| Until close | 319 | 837 | 18 | +$2,648.17 |
| Two minutes early | 317 | 836 | 0 | +$2,631.72 |
| Five minutes early | 296 | 777 | 0 | +$2,415.07 |

In the two-minute run, 20 more guests paid after the doors closed to arrivals. All three profitable shifts gave the proprietor 10 Owner Fundamentals XP and zero loot offers. The Owner spent at least half the booking on Owner duty. Changing a setting earned nothing. The Owner and on-duty Manager can pause and reopen arrivals without ejecting current parties. Turning off an already triggered cutoff leaves arrivals paused until someone explicitly reopens.

For the other two runs I used the same dinner setup with a $325 basket of 36 burger portions and 80 steaks, burgers alone on the opening menu, no cutoff and no additional orders. At the first stock forecast I either left the menu alone or used the existing menu command to enable butter-basted steak alongside burgers.

| Response at 08:00 elapsed | Unreserved burgers | First observed sellout | Guests paid | Change in cash |
| --- | ---: | ---: | ---: | ---: |
| Keep the simple menu | 12 | 10:00 | 87 | −$165.81 |
| Enable steak | 11 | 25:20 | 246 | +$791.10 |

Both runs earned 10 Owner Fundamentals XP. The first run illustrates why **shift result** and **cash** differ. Service counts stock consumed, while cash includes the full purchase and loan payment. Steak ties up money even when it stays in the drawer.

**Shipped in this pass.** A low-stock forecast can now surface the largest usable supply for a disabled main. The Owner or on-duty Chef sees an Edit menu hint. A Manager without menu access can ask the Chef. The [stock calculation](../../apps/server/src/protein-stock.ts) shares the seating reservation logic. With two of three steaks already promised, the hint offered one. After the third commitment it disappeared. Ten unsliced packages and 20 incoming portions never appeared as ready stock. Enabling the dish stays a manual choice.

## Manager and Owner together

I joined two separate accounts in a player-owned restaurant, clocked in as Owner and Manager, stocked 25 burger portions and opened after 300 one-second ticks. Three parties were at the door. I used generated visual inputs for the lineup, real service commands for the handoffs and a controlled −12 food complaint for the compensation check.

| Action | Observed result | Consequence for play |
| --- | --- | --- |
| Answer all three Staff check-in radio questions | Each scored 97. The Manager gained 26 character XP and 10 Manager Fundamentals XP. Same two workers, three host tickets and seating cap of eight afterward. | The Lineup drill affects average task quality and progression. Use the separate live request to alert the team. |
| Use Call for help on a live host ticket | The Owner saw the request. Redirect, cancel and 20-second expiry worked. A voluntary claim cleared it. A second call on that claimed ticket returned 409. | The Manager can point out an urgent table while the recipient keeps control. Calls gave no XP or cash. |
| Pause arrivals, then reopen at three | The Owner immediately saw the Manager’s pause in the next view. The Manager saw the Owner’s new cap. | Either lead can take over. They should agree on who runs the door. |
| Offer a $30 partial comp | The Owner on Owner duty was denied. The Manager restored six food points, spent $30 of house cash and gained zero XP. | One committed recovery per table. An apology is free. Paying more cannot erase the whole mistake. |

**Fixed and replayed.** Before the fix a 750 ms old command spent $30 after the benefit fell from six to one, the same as a free apology. A second scenario still charged $30 after six fell to four. The [care panel](../../apps/client-godot/scripts/guest_care.gd) now sends the displayed complaint category, benefit and price. The [server](../../apps/server/src/service-recovery.ts) rejects changed previews before charging, and rejects offers matched by a cheaper response even on older clients. The panel clears the selection and shows the reason. A stale attempt leaves the table eligible. A confirmed retry reuses its receipt.

The original $30 payment moved the till but left the service result unchanged. The rebuilt server moved cash from $7,968.75 to $7,938.75 and the result from −$665.93 to −$695.93. Estimated closing cash fell by exactly $30. A separate headless Godot run confirmed the $12 offer spent house funds once and left the Manager’s wallet alone. The $12 offer now reads **House credit**. It applies an immediate credit to the review without creating a kitchen order.

## Three design decisions for the next pass

1. **Move Staff check-in to training once a real assist can teach the same lesson.** The quiz is easy to learn, but its illustrated emergencies compete with real work for attention. Keep the existing short-lived, optional call for live teamwork. Let the recipient see the real table and task. Credit the worker for finishing it. Never reward the number of calls, cancellations or redirects.
2. **Reward a successful service outcome and cap the credit.** Paying per complaint encourages creating complaints. Prototype a single Manager People award per staffed hour at settlement, with a qualifying run of paid tables and either a resolved guest issue or a clean run under the same standard. Use one durable receipt per shift, employee and hour. Count a free apology equally to a paid comp. Exclude training, walkouts, repeat requests and the manager’s own deliberately failed work. An hourly cap delays feedback, so show the benefit on the table immediately. [Blizzard’s friend endorsement rules](https://overwatch.blizzard.com/en-us/news/patch-notes/live/2024/2/) illustrate participation requirements and persistent cooldowns. [Riot’s discussion of comeback incentives](https://www.leagueoflegends.com/en-us/news/dev/quick-gameplay-thoughts-2-25-comeback-mechanics/) illustrates why the earn condition and its limits need to be visible. Both are design precedents. The proposed award remains unimplemented.
3. **Connect the skill tree to work players can actually do.** The [action mapping](../../apps/server/src/mastery.ts) ties Manager Flow and Owner Capital abilities to matching tickets. Normal service generated neither kind in these runs. Live seating, menu and purchasing commands do not create those tickets. Show an unavailable state until the ability has a real trigger. Then use completed covers after a voluntary handoff for Flow and profitable use of existing inventory for Capital. Avoid a purchase requirement that punishes carrying stock forward.

## Reproduction and limits

- Run `node --no-warnings --test tests/service-recovery.test.mjs tests/seating.test.mjs` after the server build. All 16 focused tests passed, including 1-, 2- and 24-hour cutoff checks. Both changed Godot scripts passed headless parse checks.
- Run `node --no-warnings --test tests/working-owner.test.mjs tests/duty-xp.test.mjs` for the nine working-owner and duty checks. The separate headless picker check used temporary crew responses to test UI refresh and shop returns.
- Replay the first three dinners with `node --no-warnings tools/playtest/owner.mjs 0`, then repeat with `2` and `5`. For the short-stock comparison, substitute the basket above and optionally enable `special` on the first `stockAlert`. The comparison and two-account handoff were temporary in-memory probes.
- The [practice generator](../../apps/server/src/practice.ts) grouped 11 Owner activities into budget and invoice drills, and 11 Manager activities into staff and dispatch drills. I completed all four at 100% through the practice API. The first exercise for each character granted 1,000 rested XP capacity, the second zero. Each held one real table until released. Neither changed cash, seating limits or immediate character XP. The drills test arithmetic, job recognition and priority sorting. They do not purchase seats, accept a delivery or deploy coworkers.
- All trials used disposable databases. Automated inputs establish consequences and handoffs. They cannot measure mouse feel or whether a first-time player will notice the hints in a crowded room.

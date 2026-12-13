# Rush & Revenue Online · Gameplay implementation guide

**Document version 5.2** · [The regional campaign](design/CAMPAIGN.md) · [Rules S01–S34](design/SERVICE.md) · [47 acceptance cases for 89 activities](design/DRILLS.md) · [Printable, linked edition](../output/pdf/RRO-Game-Design.pdf) · [Run the builds](OPERATIONS.md) · [Repeat orders and perception](ACTIVITIES.md#notice-a-table-and-take-a-repeat-order)

**Rush & Revenue is a team war game disguised as a restaurant simulator.** The restaurant is your camp. The district is contested ground. The crew fights over addresses, skilled labor and a finite crowd of customers. A competitor can hurt your prospects simply by serving that crowd better. A player who takes a guest seat at a rival can also force a specific decision under pressure.

The [seven-role audit](playtests/ROLE-AUDIT.md) links each station to its inputs, handoffs and unfinished decisions. Check [observed activity coverage](playtests/ACTIVITY-COVERAGE.md) before treating a catalog entry as a live event. The [delivery rules](ACTIVITIES.md#the-table-and-the-plate) govern plate quality, hidden guest tolerance, recipe targets and replacement stock.

Read [the four campaign briefs](design/CAMPAIGN.md) before implementing a new mechanic. The strategic loop is **choose ground → assemble a crew → run the camp → contest another crew → settle the result → adapt**. The MMO layer carries the contest between small, independently running encounters. House survival and profitable share of local demand are ongoing goals. No region-wide victory screen or automatic transfer of territory exists.

| Strategy decision | What the player does | What changes for the next decision |
| --- | --- | --- |
| Establish a base | The owner commits capital to one address and chooses opening days. | Other owners lose that purchase opportunity. The address sets the nearest undefeated NPC opponents. |
| Allocate a team | Friends bring individual builds to a shift. A human covers a station or entrusts it to NPCs. | Skills improve through performed work. Time spent covering another seat leaves a queue unattended. |
| Win the next group of customers | A crew clears tables, protects reviews and invests in its room. | Eligible houses compete for the same remaining diners. Improving our draw lowers rivals’ target shares. |
| Visit an opponent | A worker joins a live rival as a paying guest and risks personal money on a harder request. | The opposing crew can earn a defense bonus or lose time and review evidence. Travel time is a proposed cost in C04. |
| Hold ground or rebuild | The owner balances payroll, equipment and debt against traffic. | Insolvency can release a site to the market. Workers keep their earned skills and equipment when an owner fails. |

**Design test.** A minigame needs a decision outside its own score. For a split check, the defender can stay on the difficult ticket or help a waiting table. Trace the tradeoff through the party review, capacity and future allocation. Require a replayable example for both choices. Keep the restaurant vocabulary in the player interface.

Use [Career](CAREER.md) for current formulas, commands and worked cases. [Activities](ACTIVITIES.md) describes the 17 playable visual games. [Restaurant flow](design/RESTAURANT_FLOW.md) connects real service routines to cooperative decisions. **Build** identifies proposed mechanics, including the more detailed cases in the drills.

## 1. Define the simulation boundary first

| Scope | Authoritative key | Shared state | Writes |
| --- | --- | --- | --- |
| World | country, region | Market availability, address capacity and public placements | Enable a market or reconcile a seed |
| Region | region, five-minute wave | Unspent arrivals, restaurant draw, occupied cells | Reserve an address, spend covers or release a failed house |
| Restaurant | restaurant ID | Rating, plot, assets, treasury, debt, employment and distinct rival wins | Found, staff, build, equip, settle or close |
| Shift | shift ID | Role seats, party phases, incidents, timers and task claims | Reserve, claim, act, review and settle |
| Player | authenticated character | Appearance, stats, skills, gear, bag, vehicles, personal wallet and monthly receipts | Customize, train, equip, accept work or pay for a challenge |

A new world has **130 NPC restaurants across 650 addresses** at **20% initial occupancy** in six countries and 13 regions. Every shift has **10 working seats** across seven roles. Each shift also permits two visiting players. Opening another restaurant creates another independent service instance. Viewing the map consumes no seats. An address does not change when a shift closes.

**Current delivery.** Play.cmd starts one Career world. SQLite owns placements and individual shift streams carry live work. A crew code links up to ten friends on one server. Internet matchmaking, hosted instances and regional push subscriptions remain build work.

**Scout before committing.** From **World**, choose a region, then **Explore** or **District map**. Select a building to compare rating, sanitation, guest draw and arrivals against the district's remaining diners. A green light marks a serving venue. A teal flag marks a player property. The district refreshes every 15 seconds while browsing. Branch from a storefront into employment, a clock-in, property management or a visit. Compare the overlapping demand, costs, resources and competitor influence on the city’s 12 × 9 km street map. Select a listed home site for a quote. Listings rotate on Mondays at New York midnight. A preview spends no money and reserves no seat.

**Read the opposition.** Each building's **Staff** list shows names, jobs and player or NPC status. A player house lists the owner and active hires. An NPC house has stable generated employees based on its concept and floor area. Hiring a player fills a matching NPC job when possible. Quitting restores the original entry if the post is vacant. A Cook clocked in as a Server still appears as a Cook on the map. The shift controls live coverage. See [district tests](../tests/region-roster.test.mjs).

## 2. Make the decisions measurable

| Decision | Input and tradeoff | Observable outcome |
| --- | --- | --- |
| Train for a duty | Compare three ways to play the role. Pick a path for two highlighted stats and a suggested skill. Spend five stat points and choose one skill from any duty. | All seven duties use the same five stats with different weights. Each skill tree has a linked stat that improves matching live work once any of its perks is learned. The strongest investment names the class. All seats stay open to the player. |
| Spend personal cash | Compare the first car, gear, casual clothes and bag bonuses against the money needed for a property deposit. | A purchase changes cash and the monthly bill. Equipping an item, wearing a garment or packing an accessory changes which actions benefit. |
| Choose a district | Compare demand, expenses, listed sites, rival staff and the diners still available. | Select a building for its public record. A property quote previews nearby NPC opponents. Purchase binds one unique address. |
| Work or own | An employee invests in equipment. An owner commits personal money and can finance a property. | An employee keeps personal assets on job change. The owner controls the house treasury and debt. |
| Pick a seat | Reserve Host / Busser ×2, Server ×2, Cook ×2, Chef ×1, Dishwasher ×1, Manager ×1 or Owner ×1. | The server rejects excess reservations. Vacant duties get NPC support. |
| Choose a ticket | Preview a table, house or cleanup job tied to an arrival, request, service milestone, incident or fault. Leave an idle queue empty. Select Start activity or Start cover to take it. | Ignoring the offer leaves the worker free. NPCs can progress parties. Only human completions count toward the team's job quota. |
| Resolve a step | Choose Controlled or Risky, then use the station’s controls to prepare, deliver or clean. | The server checks the claim and input, scores the step and may create incident work. A miss still advances the ticket. |
| Hand off a job | Select Return ticket or press Esc. During a sear, Esc leaves the pan cooking under your name. | Committed steps stay scored and the deadline keeps running. The finisher earns the ticket's pay and XP. |
| Cover the wash station | Show cleanup, then choose dishes, trash, a spill or maintenance. Leave someone on the grill or move a worker to help. | Clearing a backlog can restore up to 18 points to Cook and Chef actions. Better cleanup scores clear larger dish and trash batches. |
| Close or stay | Read the running cost and remaining work. Finish a load or clock out. | The house pays $2 per minute plus $1 per employee minute after last call. Once everyone leaves, relief needs 36 seconds per remaining batch, up to three minutes. |
| Attack or defend | A visiting rival spends personal money to raise difficulty. The crew can prioritize the affected party. | The paid request can land or be defended. The visitor cannot write a rating. |
| Reinvest or recover | Spend on attraction, throughput or cheaper upkeep. Failure costs a shift and can weaken the business. | Settlement changes balances and reviews. Future guest allocation uses current performance and installed assets. |

### Train during a live shift

**Prep.** Reserve the first five minutes of each player restaurant’s booking for gear and practice. The crew can take guests for the other 55 minutes of a normal one-hour shift. NPC restaurants accept drop-ins immediately.

**Close for training.** During prep the on-duty titleholder or Manager may dedicate a one-hour booking to training. The restaurant gets one such hour per New York calendar month, counted at the booked start. No guests, live tickets, income or loot appear. Operating expenses continue. A crew can use this hour to teach new hires and carry rested XP into the next public shift. See the [shift contract](ACTIVITIES.md#prep-and-training-only-shifts).

Clock in and open **Training** to try any station or menu pairing. The first drill reserves an empty dining table. Each trainee keeps one table while practicing, so a busy house may need to wait. The shift clock keeps running. Drills are free and grant no immediate XP or pay. The first successful exercise per character per shift refills [rested XP](CAREER.md#rested-xp) to 1,000, a full level of bonus experience. Unused credit carries over. Match each base character XP from live tickets until the credit runs out. Keep commute bonuses, roles, skills and cash separate. Return the table when the trainee leaves Training, clocks out, disconnects or reaches closing. See [training requests](ACTIVITIES.md#train-during-open-service).

**Borrow a tool.** Open **Closet** to see available copies and current holders. The owner or on-duty Manager buys work supplies for the team. Borrow one copy at a time alongside personal gear. Apply it on the matching duty. Return it when swapping or clocking out. Spend consumables once. Pay each copy’s prorated upkeep at month-end from its owner’s budget.

| Team position | Decisions in play |
| --- | --- |
| Host / Busser | Fit a party at the smallest suitable table. Clear place settings in the displayed order. |
| Server | Take a drink request, pour one to three measured ingredients, record the meal and load the tray. |
| Cook | Slice garnishes, select a cut and flip on time. Baste steak and stir onions when ordered. Watch the other burners. |
| Chef | Place each main, side and garnish on the correct plate. Check every cooked plate in the course. |
| Dishwasher | Drag the sponge over all spots on plates or spills in any order. A quick wash can clear more dishes. Other jobs include matching dishes to racks, sorting trash and fixing the washer. |
| Manager | Send the right role to a call or rank the three most urgent stations. |
| Owner | Recalculate an invoice or maximize seats while protecting payroll. |

**Stock.** The owner, employed Chef or worker on Chef duty stocks an empty player kitchen. The first [shipment](ACTIVITIES.md#order-kitchen-stock) arrives immediately. Later orders take one to 24 real hours. Mix ready portions and whole packages. Each whole package saves 20% and requires an employee to [portion it](ACTIVITIES.md#portion-meat) during prep or service. Four swipes set the cooking times of five pieces and award 10 Mise en Place XP. After the first purchase, only ready, uncommitted portions support new orders. Doubles require two pieces. NPC venues receive a daily top-up.

**Grill.** Each live pan occupies a real burner and keeps cooking while the cook works elsewhere. Two cooks on a six-burner range share six positions. Switching between hot cuts preserves their angles and start times. Preview the standard time for the requested finish. Choose from the stocked thicknesses before heating. A thin cut clears a burner faster. A thick cut gives the cook more time to finish another job. Only a successful start spends the portion. The cook estimates the return time and judges the crust visually. Sensing can warn about a pan. The crew can also set one [shared egg timer](ACTIVITIES.md#shared-egg-timer) for the most urgent return trip. Starting a pan leaves the timer alone. A ringing timer leaves the food on the heat. [Training](ACTIVITIES.md#practice-on-several-burners) supports up to three separate practice pans without reducing live capacity.

**Visible results.** Guests use the real entrance, table and chair positions. Serve drinks at the start unless deferred. For the onion steak duo, serve grilled tomato within 8 minutes and steak within 15 minutes of delivering the starter. [Guest wait](design/SERVICE_RECOVERY.md#course-pacing) is free through 9:00 and 16:30 respectively. A full dining room passes NPC arrivals to the next eligible house. Open **My scores** for the latest match percentage and final score, with separate table, plate or job results. Completed work accounts for 70% of each affected review dimension before complaints, praise and recovery.

**Live control rule.** A shift opens with an empty selection. A queue update must never choose, claim or launch a ticket. Selecting an offer previews it. Only **Start activity** or **Start cover** takes new work into play. **Resume** reopens a held claim. Career has no Space shortcut. Score each step in the selected recipe. For [sponge cleaning](ACTIVITIES.md#clean-plates-and-spills), each round waits for full coverage. Finishing sooner can increase the wash batch. There is no timeout or late deduction. Show the table and next station on a party handoff. Return to the floor with no selected ticket on completion or release. See [the handoff test and game list](CAREER.md#play-or-return-a-ticket).

### Balance principle for Career

An equal loss hurts three times as much as a gain helps. Outside rush hours, the house rating moves 15% toward a lower review or 5% toward a higher one. [Dinner rush](CAREER.md#local-service-hours) scales both rates by two thirds. A visitor can choose how hard a request will be and how much to spend. The game alone calculates the review. Use [the recovery analysis](design/SERVICE_RECOVERY.md) to reproduce the timing and loss thresholds and [the ledger rules](CAREER.md#choose-which-order-to-save) to check financial impact.

The owner and on-duty Chef decide what new tables can order. Test a house-only menu against a tasting menu with doubles. In the first case, one ordinary plate can feed the pass. In the second, a double sends two parallel tasks to Cook. Inspect only after both finish. Each completed tasting plate costs $20. Each clean, on-time plate with quality 70 or more earns $25 if the table leaves normally. A double earns $10 net if both pass, loses $15 if one fails and loses $40 if both fail. These amounts cover the two add-ons before the regular check and operating expenses.

A Manager can act once before departure. Show the current loss, the predicted change and the restaurant debit together. Refuse a second offer. Even the strongest remedy cannot get back more than half the lost evidence in the affected dimension. It cannot restore the missed sale. Keep positive and negative cases in [guest experience](../tests/guest-experience.test.mjs), [recovery](../tests/service-recovery.test.mjs), [menu](../tests/menu.test.mjs) and [settlement tests](../tests/settlement.test.mjs).

### Choose a clientele

The owner or working Chef picks recipes and one pricing band. The menu controls the tasks a crew must perform. Keep a burger and soda to protect volume, or take them off and compare revenue potential against lost guests. Enabling doubles raises kitchen work only if the group has enough budget. Operators never price ingredients individually.

Use the same [budget calculation](../apps/server/src/menu-demand.ts) for the editor and live arrivals. Draw one spending percentile per group. Try eligible restaurants in regional order. If the cheapest meal exceeds the budget, pass that percentile to the next restaurant without occupying a seat. A better rating raises both willingness to spend and preference for complex food. The repeat-order menu and the price band stay fixed at seating.

| Choice | Effect per guest | Decision |
| --- | --- | --- |
| Value | $2 below the regional base, 15% more weight in the draw | Fill idle seats if extra sales cover the discount. |
| Standard | Regional base rate | Protect both traffic and the margin on simple orders. |
| Premium | $3 above base | Trade access to lower budgets for higher receipts. |

The editor compares the percentage of budgets that can afford a full pairing, average check, ingredients and remaining dollars before labor. Sample 100 budgets and weight only affordable options. Use the neighborhood supply cost at ordinary quality plus 80% of each upgrade. Live play posts the base per guest and extra ticket sales once per order. At close, subtract prepaid cuts from the corresponding ingredient expense so the kitchen only pays once. Unattended days use the same forecast and one order per three covers. Do not issue a second settlement for days the crew played.

### Choose a service window

Players choose **when** and **where** to play. Use the restaurant's real local time, including daylight saving changes. Show the clock, current pace and next transition on the region and crew screens. Keep accounting, opening dates and weekly listings on the existing New York calendar. A party's arrival locks its terms through service, handoffs and extra orders.

| Rule | Focused service | Dinner rush |
| --- | --- | --- |
| Local arrival | Before 17:00 or from 20:00 | 17:00 through 19:59 |
| Regional competition | Draw every 12 seconds | Draw every 6 seconds from a 35% larger five-minute pool |
| Time available | Normal guest patience | 85% of NPC table patience |
| Reward for execution | +2 on correct, on-time visual table actions, capped at 100 | +10% individual table ticket pay and +5% on base sales from dinner covers |
| Change toward a review | 5% up, 15% down | 3⅓% up, 10% down |

**Balance target.** A careful crew should fund operations in either window. Compare spendable cash and reputation separately. Benchmark a one-hour Mid-Atlantic starter at demand 86, cost index 79, supply pressure 29⅔, $45.93 cleaning, with no upgrades, overtime, extras or incidents. At quality 80, focused service covers operating costs at 38 guests and dinner at 35. Including a $250 principal payment raises those thresholds to 151 and 67. With quality 90, both can cover principal by 60 guests. Monthly upkeep remains separate. [The regression test](../tests/regional-time.test.mjs) pins the assumptions.

After a balance change, run the same menu and staffing across both windows. Check effective rating gain per hour, cash after debt, abandonment and time spent waiting for a station. An efficient crew should find value in both windows. Lower precision under pressure should still risk complaints, waste and overtime.

### Which routines become gameplay?

Use the [restaurant flow study](design/RESTAURANT_FLOW.md) for operating sources and handoff tests. For a new ticket, identify two reasonable choices, the teammate affected and the existing result that changes. If everyone would always choose the same answer, automate it. These are proposed experiments in playtest order.

| Order | Moment and decision | Existing result to watch | Leave in the background |
| --- | --- | --- | --- |
| 1 | A plate comes back wrong. Chef can request a correction while the Server handles another table, or call a free Cook to recover this order first. Use the same dish and seat throughout. | The next pickup, time left on each table and the two food reviews. Only one corrected plate can earn credit. | Transcribing order slips, moving duplicates and confirming every handoff. |
| 2 | Two tables want the same runner. Manager can flag the older tray or the newer paid rival request. A teammate decides whether to cover. | Which job goes late, whether the defense succeeds and what the review records. Only the original ticket grants XP. | Repeated alerts, individual confirmations and mandatory reassignment. |
| 3 | A delivery is short at opening. The worker on Owner duty can reserve the available stock for the first order or let Cook change prep order while the discrepancy is checked. | First pickup time, the invoice difference and the cost of a replacement if the owner authorizes one. | Signing matching invoices, scanning every carton and a separate supply meter. |
| 4 | A player has a personal car and an unclaimed delivery. Dispatch them now or protect an overloaded station and leave the trip for later. | Compare the driver's share of the quote against late work, reviews and the demand window. Use the existing car and station coverage. | A new driving skill and a travel prompt for every pickup. |
| 5 | The last Server can finish a spill while Dish washes, help with a second rack or leave immediately. The choices already work in Career. Test a receipt explaining the most expensive delay. | Compare actual facility time, employee time and the remaining relief charge. Show one reason for the difference. | A closing checklist, an attendance score and rewards for standing idle. |

Run the same opening twice with the same parties, equipment and deadlines. Change just the crew decision in the row. Keep the experiment if the better choice depends on the actual queue and a player can explain the outcome from the ticket and receipt. Retire the extra prompt if the winning move never changes.

### Shift rewards and the account economy

**Choose a job, then adapt.** The job you take at clock-in gives +10% character XP on its completed work. Carry fractional XP across shifts. Skill XP still goes to the action practiced. If a Server steps in at the sink, the scrubbing earns regular character XP and advances the dish skill. A [plate bonus](CAREER.md#regular-and-world-shops) applies to that scrub regardless of the worker’s class. Wear two distinct pieces from any of seven four-piece purple sets to unlock both effects once. Each of the seven orange items unlocks both on its own. Check each trigger independently and cap the combined quality bonus at eight.

**Run a room under pressure.** The [shift plan](playtests/OWNER.md) lets a lead give up late sales to finish current tables. [Clearing a table](playtests/DISH.md) sends dishes to the pit once. The [room check](CAREER.md#keep-the-room-clean) tracks dirt from work and foot traffic. Cleaning chairs takes seats out of service briefly. Skipping them risks a complaint from a critical guest. A failed inspection halves customer appeal for 24 hours or until the team passes with customers present. The closing bill clears 80% of remaining dirt. [Shared shift results](playtests/CREW.md) compare those choices across five and six workers.

**Earn repeat business.** [Friends and critics](CAREER.md#friends-and-food-critics) use real tables and the same order chain. Critics dine anonymously. Their table, appearance, tickets and priority match ordinary service. Reveal the visit when the review posts and reward strong cooking with a larger public rating gain. Each extraordinarily happy regular or critic adds 0.1 percentage points to the restaurant's friend chance, starting at 1% and capped at 10%. A friend pays a 30% tip, leaves a positive review and creates no mess. Show the result in Room check. Keep individual expectations private.

**Trade prep time for speed.** During prep or between orders, convert whole packs into portions. A $1 tomato pack beats five $0.25 portions if five get used. Four break even. Three cost more per plate. When a ticket reaches the kitchen, take the oldest usable portions and slice only what is missing. If all ingredients are ready, go straight to cooking. Repeat per course and reorder. [Shelf life and waste](ACTIVITIES.md#prep-ingredients) keep a slow house from profiting by cutting every pack at opening.

One scored step qualifies a worker for a [guaranteed shop discount](CAREER.md#shift-loot). Every completed hour grants a separate chance to buy an Epic or Legendary item. Every other hourly roll is a discounted Rare item. At 98 points, a crew member gets 13% Epic, 3% Legendary and 84% Rare. Two hours yield two independent rolls and a guaranteed discount. Reconnecting cannot reroll them.

Servers compete for completed tables. The server who handled the most service steps earns the tip, with quality and then earlier service breaking ties. The tip rate uses 75% service and 25% food stars. Each star above one pays five percentage points, rounded and capped at 20%. Each $9 in tips adds one reward point up to 100. After one hour, use the average per hour worked. Other duties use average step quality. A worker can buy a spare but pays its upkeep without a second stat bonus. The off-clock [world shop](CAREER.md#regular-and-world-shops) offers one limited edition per day. Five accounts racing for three units should produce exactly three receipts. The regular shop stays open off the clock.

## 3. Trace one session end to end

During service use the [one-second command protocol](ARCHITECTURE.md#realtime-contract). Walk and play locally. Show a [pending action](../artwork/review/career-network.png) until the tick resolves. If two cooks want the last burner, the earlier valid start wins even when the packets arrive in reverse order. Test this separately from equipment capacity.

1. **Create five characters.** Each player’s account starts with $10,000. Additional workers share that balance. Draft an individual look with basic casual clothes and any of 24 free hairstyles. The creator has no shop. Ask what work the player wants to do before showing stats.
2. **Draft a build.** Compare three playstyles for the selected role. Dotted green outlines suggest two stats and one skill. Start at 5 in every stat with all points unspent. On **Stats**, explain how Stamina, Intellect, Dexterity, Charisma and Luck help across duties. A Dishwasher who wants to cover Cook can invest in Dexterity for precise work. Use **+** and **−** to spend five points. On **Skills**, choose Deep Scrub for a wider sponge. Another choice moves the skill point. Each page has a single **Reset** that refunds only that page. Reopening the same path keeps both choices. Changing paths clears both. See [all 21 paths](CAREER.md#draft-a-starting-build) and [the implementation rules](CAREER.md#stat-weights-by-duty).
3. **Choose a commute and equipment.** Walk for free or consider six offers. Each Form or Function point adds 1% to personal XP for the first shift hour. Older cars leave more for gear or a plot deposit and cost more to maintain each month. Function determines which routes you can take and how quickly you return. The same delivery quote pays the same share in every eligible car. The shop opens on the strongest trained duty. Gear is optional. Confirm the character and all purchases together on Starting gear. See [car prices and equipment effects](CAREER.md#choose-a-car-and-gear).
4. **Group up and place.** The leader creates a crew and four players enter the code. The owner chooses a property in Mid-Atlantic. Base demand 86 yields 75 guests per five minutes before seasonal adjustments. The district starts with 14 NPC restaurants and 56 free addresses. A1 maps to 0, J7 to 69. Compare nearby NPCs by Manhattan distance and break ties by cell number.
5. **Open.** Put the restaurant’s titleholder on Cook and a friend on Owner duty. Check that only the titleholder can build or borrow. The crew picks three more roles. Book one hour and clock in all five players. Check that prep occupies the first five minutes. Buy patties and a strip loin through **Kitchen stock**. Verify instant delivery, then have the Host portion the loin. Five steaks should enter the drawer. On public opening, NPCs cover the remaining seats. Have the Cook preview a burger and wait for a refresh. No score or claim should appear. Start the grill ticket, choose an available thickness and flip the patty inside the target window.
6. **Test equipment on a ticket.** Shop gear adds +8, +10, +13 or +16 gear rating for one stat. Purple and orange limited editions grant +22 or +30. Try a Server with Intellect 6 and Stamina 9. A basic pen moves the combined stat and gear bonus from +3 to +4. Intellect stays at 6. An equipped tool applies on every matching action. A queued consumable applies to the next matching action. Worn clothing and accessories in the 4 × 3 bag add conditional score bonuses. Store the towel and confirm that house tasks lose its +3.
7. **Specialize.** Complete five drink orders for 100 Drinks XP. Spend the resulting Drinks skill point on one of the two first specializations. A deferred drink earns no XP. A completed Floater upgrade for three diners adds $12 at departure. [All seven ability pairs and exact formulas](CAREER.md#working-abilities) are live.
8. **Close.** Finish a reviewed party before last call. Unfinished tables leave without paying. Only cleanup stays available. Check the live overtime cost and clock out when finished. Compare the exit summary with [the closing test](CAREER.md#clear-the-kitchen-and-clock-out).
9. **Resolve.** Complete at least three human jobs, meet quality and finish a reviewed party. Win against three different opponents at 70, 75 and 80 to unlock paid challenges. Later targets require 85. Ordinary visits and competition for customers begin immediately.
10. **Return.** Closed dates cost fixed upkeep. Unstaffed open dates run an NPC hour. Catch up missed dates in order. At month-end, charge each player's wallet for the time they owned each item, including stored copies. Twelve consecutive month-ends with a nonpositive treasury release the plot. Each failed owner run adds one percentage point to loan APR. See [owner rules](CAREER.md#owner-calendar-and-scarce-plots).

## 4. Assign a feature by contract

| Assignment | Read | Change and verify |
| --- | --- | --- |
| Camp and rival visit | [C01–C04](design/CAMPAIGN.md), S02, S11–14, S33 | [Visit and ticket validation](../apps/server/src/live-service.ts), [challenge terms](../apps/server/src/rivalry.ts), [regional budget](../apps/server/src/market.ts). Replay the same visit twice with different defender choices. |
| World, regional draw and placements | S01, S03–04, S13–14, S19–20, S29, S32–34 | [World seed](../packages/game-data/core/world.json), [district gradients](../apps/server/src/market-sites.ts), [addresses and wins](../apps/server/src/opponents.ts), [market](../apps/server/src/market.ts), [staff](../apps/server/src/staff.ts), [placement tests](../tests/opponents.test.mjs) |
| Ready check, seats, attendance and NPC relief | S04–08 | [Rehearsal state](../apps/server/src/rehearsal.ts), [service](../apps/server/src/live-service.ts), [lobby tests](../tests/rehearsal.test.mjs) |
| Tickets, role controls, PvP and incidents | S09–12, S27–28, [live rules](ACTIVITIES.md) and [proposed cases](design/DRILLS.md) | Exercise the [round](../apps/client-godot/scripts/activity_round.gd), [practice](../apps/client-godot/scripts/practice.gd) and [server checks](../apps/server/src/visual-tasks.ts). Test misses, rejected inputs and handoffs. |
| Kitchen pressure and overtime | S10, S16, S28, [closing examples](CAREER.md#clear-the-kitchen-and-clock-out) | Exercise [cleanup](../apps/server/src/cleanup.ts) and [the settlement tests](../tests/cleanup.test.mjs) with parallel workers, a late departure, a restart and a month boundary. |
| Appearance and training | S17–18 | [Starting draft](../apps/client-godot/scripts/training.gd), [validation and perk effects](../apps/server/src/training.ts). Start with Steady Pour. Spend the points earned at 100 and 200 Drinks XP to reach ranks two and three. Verify that points from a different skill cannot pay for either rank. |
| Personal equipment | S10, S17–18, S23, S26 | [First car](../apps/server/src/starting-car.ts), [gear stats](../apps/server/src/gear-stats.ts), [clothing and bag](../apps/server/src/style-shop.ts). Swap a shirt, move a bag item and replay a queued use. Compare phase scores. |
| Failure, progression and pay | S15–18 | Keep [personal bills](../apps/server/src/personal-upkeep.ts) and house ledgers separate. Retry a close and verify a single payment. Change jobs and reload the character. |
| Property, equipment, placement and transport | S19–26 | [Layout service](../apps/server/src/layout-service.ts), [parking](../apps/server/src/parking.ts), [property tests](../tests/property-market.test.mjs) |
| Client flow or replacement renderer | S01, S03, S10, S29–31 | [Globe](../apps/client-godot/scripts/world_globe.gd), [district](../apps/client-godot/scripts/district_explorer.gd), [crew](../apps/client-godot/scripts/team_room.gd). Reproduce selection, rejection and recovery with the same server. |

## 5. Next playable work

Start with the [two-crew comparison in C04](design/CAMPAIGN.md#c04--build-the-next-campaign-decisions--build). Extend the district's current guest figures with a settlement comparison of target share, actual arrivals and time at capacity. Use the same recorded shift to compare time spent defending the camp with time spent away. A map trip with time in transit is a proposed experiment. Today a qualifying visitor joins a guest seat immediately.

The wash station already affects Cook and Chef scores. Follow [the flow study](design/RESTAURANT_FLOW.md) to carry one pictured order through the remaining stations and keep each ticket under player control.

1. **Manager dispatch, S08.** Select an idle NPC and an unclaimed ticket. Show the travel delay, lost coverage and cooldown before commit. Recheck the claim and the last Host seat at commit. Run M01 with a human attempting to claim the reserved job during travel.
2. **Party handoff and routing, S27–28.** Lock a party's order, prepare it and release the tray. Carry the same party and order through the chain. Keep each ticket's ID stable across its recipe steps. Block one route with a spill. Reject a second pickup. Include NPC takeover and a reviewed guest at the end.
3. **Recurring crew, S05–07.** Confirm an invitation for a specific seat and shift revision. Race two substitutes for one seat. Reconnect mid-ticket and verify one owner, one receipt and one payout.
4. **Shared map delivery, S29 and S34.** Publish address changes with a region version. Test a missing update and a contested purchase. Load-test many map observers and small independent shifts separately. Publish measured limits before opening remote play.

## 6. Verify a change

Run `npm ci` once with Node 24+, then `npm run verify` and `npm run smoke:server`. Set `GODOT` to Godot 4.4.1, import the client and run the relevant checks from the repository root.

```sh
node tools/three/stage.mjs
godot --headless --path apps/client-godot --import
node --test tests/*.test.mjs
node tools/three/career.mjs --test --render
```

Check the title, guided creator, thumbnail selection, reactions, locks, undo and review. Continue through role, path, stats, skills, first car, equipment and crew. Resume after every committed step and check the personal balance. Then exercise building selection, roster updates on hiring and quitting, property purchase, calendar and ready check. Compare a practice result with a live ticket. Verify only the live ticket pays. Confirm that one drill success refills rested XP, a second success leaves any spent balance unchanged and a returned ticket retains the first score. The server checks simulate a year away and connect five players using HTTP and WebSockets. Record the failing command, IDs, expected state and actual result for a regression.

Edit [CAMPAIGN.md](design/CAMPAIGN.md), [SERVICE.md](design/SERVICE.md) and [DRILLS.md](design/DRILLS.md) and run `npm run build:server` before regenerating the PDF with `python tools/design/book.py` (ReportLab and the Calibri and Georgia TrueType families, located using `RRO_BOOK_FONTS` or the Windows font directory). Use stable activity IDs. For a proposed activity specify the player's input, time or resource limit, state transition, failure outcome and a reproducible check. Keep tuning constants in one authoritative rule and test both sides of each threshold.

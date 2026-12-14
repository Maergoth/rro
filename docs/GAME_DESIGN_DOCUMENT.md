# Rush & Revenue Online · Gameplay implementation guide

**Document version 5.3** · [The regional campaign](design/CAMPAIGN.md) · [Original contracts S01–S34](design/SERVICE.md) · [Original 47 acceptance cases](design/DRILLS.md) · [Printable, linked edition](../output/pdf/RRO-Game-Design.pdf) · [Run the builds](OPERATIONS.md) · [Repeat orders and perception](ACTIVITIES.md#notice-a-table-and-take-a-repeat-order)

For current play, use this guide and the [activity rules](ACTIVITIES.md). The linked print edition updates the original scenarios and includes worked examples on pages 101–103.

**Rush & Revenue is a team war game disguised as a restaurant simulator.** The restaurant is your camp. The district is contested ground. The crew fights over addresses, skilled labor and a finite crowd of customers. A competitor can hurt your prospects simply by serving that crowd better. A player who takes a guest seat at a rival can also force a specific decision under pressure.

The [historical role audit](playtests/ROLE-AUDIT.md) links each station to its inputs, handoffs and unfinished decisions. Check [observed activity coverage](playtests/ACTIVITY-COVERAGE.md) before treating a catalog entry as a live event. The [delivery rules](ACTIVITIES.md#the-table-and-the-plate) govern plate quality, hidden guest tolerance, recipe targets and replacement stock.

Read [the four campaign briefs](design/CAMPAIGN.md) before implementing a new mechanic. The strategic loop is **choose ground → assemble a crew → run the camp → contest another crew → settle the result → adapt**. The MMO layer carries the contest between small, independently running encounters. House survival and profitable share of local demand are ongoing goals. No region-wide victory screen or automatic transfer of territory exists.

| Strategy decision | What the player does | What changes for the next decision |
| --- | --- | --- |
| Establish a base | The owner commits capital to one address and chooses opening days. | Other owners lose that purchase opportunity. The address sets the nearest undefeated NPC opponents. |
| Allocate a team | Friends bring individual builds to a shift. A human covers a station or entrusts it to NPCs. | Skills improve through performed work. Time spent covering another seat leaves a queue unattended. |
| Win the next group of customers | A crew clears tables, protects reviews and invests in its room. | Eligible houses compete for the same remaining diners. Improving our draw lowers rivals’ target shares. |
| Visit an opponent | A worker joins a live rival as a paying guest and risks personal money on a harder request. | The opposing crew can earn a defense bonus or lose time and review evidence. Travel time is a proposed cost in C04. |
| Hold ground or rebuild | The owner balances payroll, equipment and debt against traffic. | Insolvency can release a site to the market. Workers keep their earned skills and equipment when an owner fails. |

**Design test.** A minigame needs a decision outside its own score. For a split check, the defender can stay on the difficult ticket or help a waiting table. Trace the tradeoff through the party review, capacity and future allocation. Require a replayable example for both choices. Keep the restaurant vocabulary in the player interface.

Use [Career](CAREER.md) for current formulas, commands and worked cases. [Activities](ACTIVITIES.md) describes the 15 playable minigames across 78 activities. [Restaurant flow](design/RESTAURANT_FLOW.md) connects real service routines to cooperative decisions. **Build** identifies proposed mechanics, including the more detailed cases in the drills.

## 1. Define the simulation boundary first

| Scope | Authoritative key | Shared state | Writes |
| --- | --- | --- | --- |
| World | country, region | Market availability, address capacity and public placements | Enable a market or reconcile a seed |
| Region | region, five-minute wave | Unspent arrivals, restaurant draw, occupied cells | Reserve an address, spend covers or release a failed house |
| Restaurant | restaurant ID | Rating, plot, assets, treasury, debt, employment and distinct rival wins | Found, staff, build, equip, settle or close |
| Shift | shift ID | Role seats, party phases, incidents, timers and task claims | Reserve, claim, act, review and settle |
| Player | authenticated character | Appearance, stats, skills, gear, bag, vehicles, personal wallet and monthly receipts | Customize, train, equip, accept work or pay for a challenge |

A new world has **130 NPC restaurants across 650 addresses** at **20% initial occupancy** in six countries and 13 regions. Every shift has **nine working seats** across six jobs. Each shift also permits two visiting players. Opening another restaurant creates another independent service instance. Viewing the map consumes no seats. An address does not change when a shift closes.

**Current delivery.** Play.cmd starts one Career world. SQLite owns placements and individual shift streams carry live work. A crew code links up to nine players, including the leader, on one server. Internet matchmaking, hosted instances and regional push subscriptions remain build work.

**Scout before committing.** Open **World**, select a region and explore the district. Compare occupied addresses by reputation grade, average menu price, competition and property value. Property value includes the lot, restaurant and contents. A vacant listing shows its purchase price and lot score. Location influences the score alongside local variation. Consider nearby businesses before buying. A green light marks an open restaurant and a teal flag marks player ownership. Previewing spends nothing. Listings rotate on Mondays at New York midnight.

**Read the opposition.** Each building's **Staff** list shows names, jobs and player or NPC status. A player house lists the owner and active hires. An NPC house has stable generated employees based on its concept and floor area. Hiring a player fills a matching NPC job when possible. Quitting restores the original entry if the post is vacant. A Cook clocked in as a Server still appears as a Cook on the map. The shift controls live coverage. See [district tests](../tests/region-roster.test.mjs).

## 2. Make the decisions measurable

| Decision | Input and tradeoff | Observable outcome |
| --- | --- | --- |
| Train for a duty | Compare three ways to play the role. Pick a path for two highlighted stats and a suggested skill. Spend five stat points and choose one skill from any duty. | All six duties use the same five stats with different weights. Each skill tree has a linked stat that improves matching live work once any of its perks is learned. The strongest investment names the class. Player crews can switch duties. At an NPC employer, first earn 200 job XP there and average 80% on up to ten recent tickets in the hired job. |
| Spend personal cash | Compare the first car, gear, casual clothes and bag bonuses against the money needed for a property deposit. | A purchase changes cash and the monthly bill. Equipping an item, wearing a garment or packing an accessory changes which actions benefit. |
| Choose a district | Compare reputation grade, menu price, property value and competition. Vacant lots show a score and price. | Select a building for its public record. A property quote previews nearby NPC opponents. Purchase binds one unique address. |
| Work or own | An employee invests in equipment. An owner commits personal money and can finance a property. | An employee keeps personal assets on job change. Buying the address grants control of the treasury and debt. It preserves the buyer’s profession. |
| Pick a seat | Reserve Host / Busser ×2, Server ×2, Cook ×2, Chef ×1, Dishwasher ×1 or Manager ×1. | The owner takes one of these seats. The server rejects excess reservations. NPC shops always fill gaps. Player shops can turn that help off. |
| Choose work | Approach a table, station, spill or fault, then actively start the job. Press Tab for the ticket list. | Walking past a task leaves the worker free. NPCs can advance parties. Only human completions count toward the team’s job quota. |
| Resolve a step | Choose Controlled or Risky, then use the station’s controls to prepare, deliver or clean. | The server checks the claim and input, scores the step and may create incident work. A miss still advances the ticket. |
| Hand off a job | Select Return ticket or press Esc. During a sear, Esc leaves the pan cooking under your name. | Committed steps stay scored and the deadline keeps running. The finisher earns the ticket's pay and XP. |
| Cover the wash station | Show cleanup, then choose dishes, trash, a spill or maintenance. Leave someone on the grill or move a worker to help. | Clearing a backlog can restore up to 18 points to Cook and Chef actions. Better cleanup scores clear larger dish and trash batches. |
| Close or stay | Lock entry, finish seated tables, then close. Finish a load or clock out. | The house pays $2 per minute plus $1 per employee minute after last call. At final clock-out, relief costs $1.50 per unfinished batch and the ledger settles. |
| Attack or defend | A visiting rival spends personal money to raise difficulty. The crew can prioritize the affected party. | The paid request can land or be defended. The visitor cannot write a rating. |
| Reinvest or recover | Spend on attraction, throughput or cheaper upkeep. Failure costs a shift and can weaken the business. | Settlement changes balances and reviews. Future guest allocation uses current performance and installed assets. |

### Work from the floor

The [room](../artwork/review/career-first-person.png) opens with tickets hidden. A server can talk to a guest, stop at the bar and deliver a drink without leaving the room. A cook who walks away from a burner still risks burning the food.

| Input | Result |
| --- | --- |
| V, WASD | Toggle first person or isometric view. Move freely within the walkable area. |
| E or F | Interact with the nearby guest or station. Confirm the activity before playing. |
| Tab | Show or hide tickets and course targets. A guest’s unrecorded order remains private. |
| N | Write or sketch personal notes. The game never copies a ticket answer into the pad. |
| C | Show identity, cash, level, health, equipped items and bag. [Profession](../artwork/review/duty-profession.png) shows each role’s skill XP and points. Performance shows current receipts, reward progress and applicable promotion or closing information. C or Escape closes the sheet. |

The shift clock keeps running. At 240 Drinks XP a worker has earned two skill points in Drinks. Spending one on Drink Forgiveness leaves one point and 40 of 100 XP toward the next. Viewing another profession changes no assignment.

### Train during a live shift

**Prep.** A newly opened player or NPC shift reserves the first five minutes for gear and practice. Joining a running shift does not restart the clock. A regular service has an elapsed clock. Human crews can stay open past an hour. Each party still has a one-hour visit limit.

**Close for training.** During prep the on-duty titleholder or Manager may close for one hour of training. The restaurant gets one such hour per New York calendar month, counted at the shift start. No guests, live tickets, income or loot appear. Operating expenses continue. A crew can use this hour to teach new hires and carry rested XP into the next public shift. See the [shift contract](ACTIVITIES.md#prep-and-training-only-shifts).

Clock in and open **Training** to try any station or menu pairing. The first drill reserves an empty dining table. Each trainee keeps one table while practicing, so a busy house may need to wait. The shift clock keeps running. Drills are free and grant no immediate XP or pay. The first successful exercise per character per shift refills [rested XP](CAREER.md#rested-xp) to 1,000, a full level of bonus experience. Unused credit carries over. Match each base character XP from live tickets until the credit runs out. Keep commute bonuses, roles, skills and cash separate. Return the table when the trainee leaves Training, clocks out, disconnects or reaches closing. See [training requests](ACTIVITIES.md#train-during-open-service).

**Borrow a tool.** Open **Closet** to see available copies and current holders. The owner can pre-buy work supplies before opening. Thereafter the working proprietor or on-duty Manager orders from the restaurant computer. Allow for delivery time. Borrow one copy at a time alongside personal gear. Apply it on the matching duty. Return it when swapping or clocking out. Spend consumables once. Pay each copy’s prorated upkeep at month-end from its owner’s budget.

| Team position | Decisions in play |
| --- | --- |
| Host / Busser | Choose a suitable table or combine nearby tables for a large party. Clear the settings, reset the table and carry the tub to the dish pit. |
| Server | Listen once, record the order and measure the pours. Balance prepared plates around the center of the tray and remember each seat. |
| Cook | Slice each ingredient across 33 sampled positions. Choose a cut, start heating and return to turn and flip it. Coordinate other burners while the food cooks. |
| Chef | Place each main, side and garnish on the correct plate. Check every cooked plate in the course. |
| Dishwasher | Scrub pans and plates or clear a small load with Quick rack. Weigh the backlog against an actual spill, full bin or broken washer. |
| Manager | Throttle seating when the kitchen falls behind, manage the door and decide whether a paid remedy can save a visit. |

**Ownership.** Compare menu reach with payroll and remaining stock. Hire the crew and choose opening days. The titleholder works any of the six jobs and keeps control of the property and financing. Ownership has no seat, skill tree or XP award of its own. The [save upgrade](CAREER.md#choosing-a-floor-job-as-the-owner) preserves earlier progression.

**Stock.** The owner, employed Chef or worker on Chef duty stocks an empty player kitchen. The opening cart suggests 25 sealed portions across the current mains. A burger-only order costs $31.25. The first [shipment](ACTIVITIES.md#order-kitchen-stock) arrives immediately. Later orders take one to 24 real hours. Mix ready portions and whole packages. Each whole package saves 20% and requires an employee to [portion it](ACTIVITIES.md#portion-meat) during prep or service. Four swipes set the cooking times of five pieces and award 10 Mise en Place XP. After the first purchase, only ready, uncommitted portions support new orders. Two diners ordering the same protein require two pieces. NPC venues receive a daily top-up.

**Grill.** Each live pan occupies a real burner and keeps cooking while the cook works elsewhere. Two cooks on a six-burner range share six positions. Switching between hot cuts preserves their angles and start times. Preview the standard time for the requested finish. Choose from the stocked thicknesses before heating. A thin cut clears a burner faster. A thick cut gives the cook more time to finish another job. Only a successful start spends the portion. The cook estimates the return time and judges the crust visually. Sensing can warn about a pan. The crew can also set one [shared egg timer](ACTIVITIES.md#shared-egg-timer) for the most urgent return trip. Starting a pan leaves the timer alone. A ringing timer leaves the food on the heat. [Training](ACTIVITIES.md#practice-on-several-burners) supports up to three separate practice pans without reducing live capacity. Practice uses real stage times. At medium and standard thickness the burger takes 480 seconds, butter steak takes 480 plus 60 and onion steak takes 420 plus 60 plus 90. Start once and manage the other burners while each stage advances.

**Table service.** Guests walk in, sit at the actual chairs and expect a greeting within two minutes. Bring drinks first unless deferred. Accept the optional starter and aim for eight minutes. Take the main order after the starter arrives. Accepting the main order starts its 15-minute target. Allow 90 seconds for first bites during rush or 120 otherwise. Check back, offer refills and handle any dessert. Plan to clear after 15 minutes from serving the main in rush or 18 minutes otherwise, including the check-back. Reorders never restart the one-hour visit limit. Completed work accounts for 70% of each affected review dimension before complaints, praise and recovery.

**Carry the order.** Collect the glass at Drinks or balance prepared food at the pass. A worker can carry [one tray](../artwork/review/career-tray-carry.png) to its table. Serve each diner from memory. A dropped drink needs a remake. Replace spilled food from available stock. A shortage hurts the review. Charge each order once.

**Wash between jobs.** A reminder appears after dirty work or 20 minutes without washing. A worker can finish the dish backlog in one run, then take five seconds at the dish station or restroom sink before handling a meal. Dirty handling can cause a single illness complaint that lowers the food review. Washing has no XP or cash reward.

**Live control rule.** A shift opens with an empty selection. A queue update must never choose, claim or launch a ticket. Selecting an offer previews it. Only **Start activity** or **Start cover** takes new work into play. **Resume** reopens a held claim. Career has no Space shortcut. Score each step in the selected recipe. For [sponge cleaning](ACTIVITIES.md#clean-plates-and-spills), each round waits for full coverage. Finishing sooner can increase the wash batch. There is no timeout or late deduction. Show the table and next station on a party handoff. Return to the floor with no selected ticket on completion or release. See [the handoff test and game list](CAREER.md#play-or-return-a-ticket).

### Balance principle for Career

An equal loss hurts three times as much as a gain helps. Outside rush hours, the house rating moves 15% toward a lower review or 5% toward a higher one. Local rush periods scale both rates by two thirds. A visitor can choose how hard a request will be and how much to spend. The game alone calculates the review. Use [the recovery analysis](design/SERVICE_RECOVERY.md) to reproduce the timing and loss thresholds and [the ledger rules](CAREER.md#choose-which-order-to-save) to check financial impact.

The owner, on-duty Chef and Manager decide what new tables can order. Test a house-only menu against a tasting menu with paired plates for a group. In the first case, one ordinary plate can feed the pass. In the second, a paired order sends two parallel tasks to Cook. Inspect only after both finish. At default prices, each completed tasting plate costs $20. Each clean, on-time plate with quality 70 or more earns $25 if the table leaves normally. A pair earns $10 net if both pass, loses $15 if one fails and loses $40 if both fail. These amounts cover the two add-ons before the regular check and operating expenses.

A Manager can act once before departure. Show the current loss, the predicted change and the restaurant debit together. Refuse a second offer. Even the strongest remedy cannot get back more than half the lost evidence in the affected dimension. It cannot restore the missed sale. Keep positive and negative cases in [guest experience](../tests/guest-experience.test.mjs), [recovery](../tests/service-recovery.test.mjs), [menu](../tests/menu.test.mjs) and [settlement tests](../tests/settlement.test.mjs).

### Choose a clientele

The owner, working Chef or Manager chooses recipes and a pricing band. The [recipe directory](menu/index.html) includes 210 choices across 16 service slots. Choose which recipes to offer, set main supplements above the local base, and set drink, starter and dessert prices directly. Sides are included. Keep a burger and soda to protect volume, or compare the cost and appeal of a more elaborate menu. Each guest orders one item at a time. Two diners’ mains can travel together. Preserve the seats, sides and charges for each plate.

Use the same [budget calculation](../apps/server/src/menu-demand.ts) for the editor and live arrivals. Draw one spending percentile per group. Try eligible restaurants in regional order. If the cheapest meal exceeds the budget, pass that percentile to the next restaurant without occupying a seat. A better rating raises both willingness to spend and preference for complex food. The repeat-order menu and the price band stay fixed at seating.

| Choice | Effect per guest | Decision |
| --- | --- | --- |
| Value | $2 below the regional base, 15% more weight in the draw | Fill idle seats if extra sales cover the discount. |
| Standard | Regional base rate | Protect both traffic and the margin on simple orders. |
| Premium | $3 above base | Trade access to lower budgets for higher receipts. |

**Preview before saving.** Compare reach, average check and break-even guests per hour. Change expected guests from 1 to 80 to see sales, estimated ingredients, labor, overhead and profit. The estimate uses the recipe cost baseline. Changing what diners pay does not reprice ingredients. The first 44 guests share $232.50 in estimated labor and $77.50 overhead per staffed hour. Beyond that, each extra guest adds 55% of a standard check to labor.

**Worked example.** In the [recipe editor](../artwork/review/menu-prices.png), replace the burger with Double smash burger. Premium base $30.12 plus $3.25 gives a $33.37 plate. Set coffee to $2.39. At [52 guests](../artwork/review/menu-profit.png), sales of $2,065.96 less $955.76 estimated ingredients, $369.73 labor and $77.50 overhead leave $662.97. Cleaning, incidents, overtime and loan payments can reduce the final result. Prepaid cuts count once. Avoid double settlement on days the crew worked.

### Choose a service window

Players choose **when** and **where** to play. Use the restaurant's real local time, including daylight saving changes. Show the clock, current pace and next transition on the region and crew screens. Keep accounting, opening dates and weekly listings on the existing New York calendar. A party's arrival locks its terms through service, handoffs and extra orders.

| Rule | Focused service | Rush periods |
| --- | --- | --- |
| Local arrival | All other hours | 07:00–10:00, 11:00–14:00 and 17:00–20:00, ending at the stated hour |
| Regional competition | Draw every 12 seconds | Draw every 6 seconds from a 35% larger five-minute pool |
| Time available | Normal guest patience | 85% of NPC table patience |
| Reward for execution | +2 on correct, on-time visual table actions, capped at 100 | +10% individual table ticket pay and +5% on base sales from rush covers |
| Change toward a review | 5% up, 15% down | 3⅓% up, 10% down |

**Balance target.** A careful crew should fund operations in either window. Compare spendable cash and reputation separately. Benchmark a one-hour Mid-Atlantic starter at demand 86, cost index 79, supply pressure 29⅔, $45.93 cleaning, with no upgrades, overtime, extras or incidents. Start at $310 per staffed hour. At quality 80, focused service covers operating costs at 20 guests and rush at 19. Including a $250 principal payment raises those thresholds to 34 and 32. At quality 90, both can cover principal by 31 guests. Monthly upkeep remains separate. [The regression test](../tests/regional-time.test.mjs) pins the assumptions.

After a balance change, run the same menu and staffing across both windows. Check effective rating gain per hour, cash after debt, abandonment and time spent waiting for a station. An efficient crew should find value in both windows. Lower precision under pressure should still risk complaints, waste and overtime.

### Which routines become gameplay?

Use the [restaurant flow study](design/RESTAURANT_FLOW.md) for operating sources and handoff tests. For a new ticket, identify two reasonable choices, the teammate affected and the existing result that changes. If everyone would always choose the same answer, automate it. These are proposed experiments in playtest order.

| Order | Moment and decision | Existing result to watch | Leave in the background |
| --- | --- | --- | --- |
| 1 | A plate comes back wrong. Chef can request a correction while the Server handles another table, or call a free Cook to recover this order first. Use the same dish and seat throughout. | The next pickup, time left on each table and the two food reviews. Only one corrected plate can earn credit. | Transcribing order slips, moving duplicates and confirming every handoff. |
| 2 | Two tables want the same runner. Manager can flag the older tray or the newer paid rival request. A teammate decides whether to cover. | Which job goes late, whether the defense succeeds and what the review records. Only the original ticket grants XP. | Repeated alerts, individual confirmations and mandatory reassignment. |
| 3 | A delivery is short at opening. The owner and Chef can reserve the available stock for the first ticket or ask the Cook to change prep order while the discrepancy is checked. | First pickup time, the invoice difference and the cost of a replacement if the owner authorizes one. | Signing matching invoices, scanning every carton and a separate supply meter. |
| 4 | Choose a car or walk. Decide how much cash to reserve for personal gear. | Compare monthly upkeep and first-hour personal XP. After ten full months the $4,250 wagon at $281.50 monthly beats the $2,800 city car at $437.50 monthly by $110. | Driving chores, parking requirements and route bonuses. |
| 5 | The last Server can finish a spill while Dish washes, help with a second rack or leave immediately. The choices already work in Career. Test a receipt explaining the most expensive delay. | Compare actual facility time, employee time and the remaining relief charge. Show one reason for the difference. | A closing checklist, an attendance score and rewards for standing idle. |

Run the same opening twice with the same parties, equipment and deadlines. Change just the crew decision in the row. Keep the experiment if the better choice depends on the actual queue and a player can explain the outcome from the ticket and receipt. Retire the extra prompt if the winning move never changes.

### Shift rewards and the account economy

**Choose a job, then adapt.** The job you take at clock-in gives +10% character XP on its completed work. Carry fractional XP across shifts. Skill XP still goes to the action practiced. If a Server steps in at the sink, the scrubbing earns regular character XP and advances the dish skill. A [plate bonus](CAREER.md#regular-and-world-shops) applies to that scrub regardless of the worker’s class. Wear two distinct pieces from any of seven four-piece purple sets to unlock both effects once. Each of the seven orange items unlocks both on its own. Check each trigger independently and cap the combined quality bonus at eight.

**Run a room under pressure.** The owner or on-duty Manager can lock the [front door](../artwork/review/career-floor.png), send waiting groups home and finish occupied tables. Reopen when the kitchen catches up, or close for cleanup once the tables are clear. Any employee can operate the door at an NPC shop or when neither lead is working. Leaving the restaurant without any workers closes it and unpaid guests walk out. [Clearing a table](playtests/DISH.md) sends dishes to the pit once. The [room check](CAREER.md#keep-the-room-clean) tracks dirt from work and foot traffic. Cleaning chairs takes seats out of service briefly. Skipping them risks a complaint from a critical guest. A failed inspection halves customer appeal for 24 hours or until the team passes with customers present. The closing bill clears 80% of remaining dirt. [Shared shift results](playtests/CREW.md) compare those choices across five and six workers.

**Earn repeat business.** [Friends and critics](CAREER.md#friends-and-food-critics) use real tables and the same order chain. Critics dine anonymously. Their table, appearance, tickets and priority match ordinary service. Reveal the visit when the review posts and reward strong cooking with a larger public rating gain. Each extraordinarily happy regular or critic adds 0.1 percentage points to the restaurant's friend chance, starting at 1% and capped at 10%. A friend pays a 30% tip, leaves a positive review and creates no mess. Show the result in Room check. Keep individual expectations private.

**Trade prep time for speed.** During prep or between orders, convert whole packs into portions. A $1 tomato pack beats five $0.25 portions if five get used. Four break even. Three cost more per plate. When a ticket reaches the kitchen, take the oldest usable portions and slice only what is missing. If all ingredients are ready, go straight to cooking. Repeat per course and reorder. [Shelf life and waste](ACTIVITIES.md#prep-ingredients) keep a slow house from profiting by cutting every pack at opening.

One scored step qualifies a worker for a [guaranteed shop discount](CAREER.md#shift-loot). Every completed hour grants a separate chance to buy an Epic or Legendary item. Every other hourly roll is a discounted Rare item. At 98 points, a crew member gets 13% Epic, 3% Legendary and 84% Rare. Two hours yield two independent rolls and a guaranteed discount. Reconnecting cannot reroll them.

Servers compete for completed tables. The server who handled the most service steps earns the tip, with quality and then earlier service breaking ties. The tip rate uses 75% service and 25% food stars. Each star above one pays five percentage points, rounded and capped at 20%. If at least half the worker’s steps were on Server duty, each $1 in tips adds one reward point up to 100. After one hour use average tips per hour worked. Other duties use average step quality.

**Gear and auction.** Use one off-clock Gear shop. A spare costs upkeep without stacking a second stat bonus. The [daily auction](../artwork/review/career-gear-auction.png) sells ten copies of one Epic item globally. Start at ten times the normal price. Each account can submit one sealed whole-dollar bid and raise it. No cash is held. At New York midnight skip unfunded bids, rank the rest by highest amount then earliest submission and charge winners their own bids. Legendary pieces come from shift offers.

## 3. Trace one session end to end

During service use the [one-second command protocol](ARCHITECTURE.md#realtime-contract). Walk and play locally. Show a [pending action](../artwork/review/career-network.png) until the tick resolves. If two cooks want the last burner, the earlier valid start wins even when the packets arrive in reverse order. Test this separately from equipment capacity.

1. **Create five characters.** Each player’s account starts with $10,000. Additional workers share that balance. Draft an individual look with basic casual clothes and any of 24 free hairstyles. The creator has no shop. Ask what work the player wants to do before showing stats.
2. **Draft a build.** Compare three playstyles for the selected role. Dotted green outlines suggest two stats and one skill. Start at 5 in every stat with all points unspent. On **Stats**, explain how Stamina, Intellect, Dexterity, Charisma and Luck help across duties. A Dishwasher who wants to cover Cook can invest in Dexterity for precise work. Use **+** and **−** to spend five points. On **Skills**, choose Deep Scrub for a wider sponge. Another choice moves the skill point. Each page has a single **Reset** that refunds only that page. Reopening the same path keeps both choices. Changing paths clears both. See [all 18 paths](CAREER.md#draft-a-starting-build) and [the implementation rules](CAREER.md#stat-weights-by-duty).
3. **Choose a commute and equipment.** Walk for free or compare six offers by purchase price, monthly upkeep and first-hour personal XP bonus. The bonus works without a parking bay. Rejoining leaves the original hour intact. Save the character and any personal purchases together.
4. **Group up and place.** The leader creates a crew and four players enter the code. The owner chooses a property in Mid-Atlantic. Base demand 86 yields 75 guests per five minutes before seasonal adjustments. The district starts with 14 NPC restaurants and 56 free addresses. Compare nearby competition and the cost of two similarly sized plots before buying.
5. **Open.** Put the restaurant’s titleholder on Cook and a friend on Manager duty. Check that only the titleholder can build or borrow. Confirm that a Manager can resolve guest complaints and that ownership adds no XP. The crew picks three more roles. Clock in all five players. Check that prep occupies the first five minutes. Buy patties and a strip loin through **Kitchen stock**. Verify instant delivery, then have the Host portion the loin. Five steaks should enter the drawer. On public opening, NPCs cover the remaining seats if enabled. Have the Cook preview a burger and wait for a refresh. No score or claim should appear. Start the grill ticket, choose an available thickness and flip the patty inside the target window.
6. **Test equipment on a ticket.** Shop gear adds +8, +10, +13 or +16 gear rating for one stat. Purple and orange limited editions grant +22 or +30. Try a Server with Intellect 6 and Stamina 9. A basic pen moves the combined stat and gear bonus from +3 to +4. Intellect stays at 6. An equipped tool applies on every matching action. A queued consumable applies to the next matching action. Worn clothing and accessories in the 4 × 3 bag add conditional score bonuses. Store the towel and confirm that house tasks lose its +3.
7. **Specialize.** Complete five drink orders for 100 Drinks XP. Spend the resulting Drinks skill point on one of the two first specializations. A deferred drink earns no XP. A completed Floater upgrade for three diners adds $12 at departure. [All six ability pairs and exact formulas](CAREER.md#working-abilities) are live.
8. **Close.** Lock entry while a party is eating. Verify no new arrivals, finish service and close. Only cleanup stays available. Check the live overtime cost and clock out when finished. Compare the exit summary with [the closing test](CAREER.md#clear-the-kitchen-and-clock-out).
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

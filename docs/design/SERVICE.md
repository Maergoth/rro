# Gameplay contracts

Read [the campaign](CAMPAIGN.md) for the design and the [December 20 report](PLAYTEST-DEC20.md) for verified release behavior. Career is the persistent game. Use the [walkthrough](../CAREER.md) for live controls, the [activity guide](../ACTIVITIES.md) for exact inputs and [service recovery](SERVICE_RECOVERY.md) for tuning cases. A **Build** section describes a target. A **Check** describes a test to perform, even if the corresponding feature has shipped.

## S01 | Shared world, bounded services | Architecture

Choose a site, defend it in a small team and compete for customers across the region.

**World** One authoritative map contains country, region, address, restaurant ID and public status. A region owns its guest budget. A restaurant owns its plot, rating and rival wins. A shift owns its seats, parties and tickets. An account owns its wallet and equipment.

**Capacity** A regular player restaurant has nine base working seats plus one Bartender per working well. NPC restaurant rosters vary with venue size. The live limit remains two visiting players. They may [share a table](ALPHA-SERVICE.md#dining-visits) and keep separate orders and payment receipts. Each restaurant has its own service instance. Larger [simulated crowds](../performance/ROOM-CAPACITY.md) exercise the server independently of live admission limits.

**Check** Open A and B in the same region. A receives none of B's orders or movement. A party of four at B subtracts four from the remaining demand both read. Region C is unchanged.

## S02 | Win a shift against a rival | Career

Open service → lock the opponent → meet the house target → close once.

**Score** Complete at least three human tickets across the crew, average 70 quality against the first opponent and finish one reviewed party. Use S33 for later thresholds. Each completed job contributes its mean phase score once. Round the overall mean once.

**Result** NPCs can progress parties. They contribute no human completions. A visiting guest succeeds by landing paid pressure. The crew can defend it. The world retains cash, skills, addresses and wins between sessions.

**Check** Two workers finish two and one jobs at mean 70, one review. Pass. Change the review count to zero. Fail. The first rival remains the target.

## S03 | Select a market and address | Career

World → choose a region → Explore or District map → select a building or a listed address.

**Map** Six countries have 13 playable regions. Gray land has no selectable ID. Flags and land preview a country. Select a building for its rating, sanitation, guest draw, staff and service status. At a listed home address, Explore this site opens a quote.

**Address** Pin each site ID to its street location on a 12 × 9 km city map. At Monday midnight in New York, seed a new priority order for free addresses. Offer the first ceil(capacity / 5), promoting another when one sells. Check the listing again at purchase. Only operators expand capacity.

**Check** Race two funded buyers for the same address. One gets the restaurant. The other keeps every cent and receives no debt. Restart the server. The winning restaurant has the same address.

## S04 | Separate workers from owners | Career

Select a building → inspect Staff → accept a job or manage a property you own.

**Staff** Player properties list their owner and active hires. NPC properties generate stable employees based on concept and size. A player hire replaces a matching NPC when available. The public roster shows name, job and NPC or player. Covering another duty leaves this list unchanged.

**Ownership** Only the titleholder can build or borrow. The owner works a regular duty. Each account starts with $5,000 in one wallet shared by all its characters. Pay for personal gear, vehicles and monthly bills from that wallet. Charge construction, site upkeep and debt to the restaurant.

**Check** An invited teammate works as Manager while the owner cooks. Verify that they cannot paint the floor. Pay them for a ticket, buy gear and change employers. Their balance, purchases and monthly bill follow them.

## S05 | Book a recurring crew | Build

Captain submits restaurant, start instant, duration, cadence, roster and preferred roles.

**Reservation** Store UTC start and end, the recurrence time zone, booking revision and seat reservations. Default to 60 real minutes. Support 120 and 240. Invite returning members first. Ten minutes before opening, offer vacancies to substitutes. Attendance is per date.

**Contention** Enforce one confirmed player per seat and no overlapping confirmed bookings per account. An acceptance checks the current revision. A declined booking keeps the employment. A canceled shift releases reservations and sends one roster update.

**Check** Invite two cooks to the last seat. Accept simultaneously. One is confirmed, one remains on standby. Repeat across a clock change. Both clients agree on the instant and show local dates.

## S06 | Form a crew and open | Career

Pick a job at clock-in. Its tasks give 10% extra character XP. Carry fractions across shifts. Skill XP follows the action.

**Roster** Gather at a home with the crew leader accepting members. Join through **Group up**. A ready worker holds a duty for ten minutes. Reserve two Server, Cook and Host / Busser slots each and one Manager, Dishwasher and Chef. Available wells add Bartender slots. The titleholder owes the loan.

**Clock** Book 1–24 hours on open dates. Prep takes the first five minutes at player houses. Reuse active shifts. NPCs cover vacancies. A second seat waits 15 seconds for tickets or 105 for table calls. Once per month the owner or Manager can declare a one-hour training shift in prep. Guests stay out. Costs continue.

**Check** Reject a held seat. Five workers earn separate payouts after opening.

## S07 | Reconnect without duplication | Build

Connection lost → protect urgent work → restore a seat or offer a vacancy.

**Lease** On heartbeat timeout, mark the duty reconnecting for 30 seconds. Freeze its current revision. A substitute may finish a time-critical phase with a new claim token. Invalidate the former token before writing the replacement. Other players keep their own jobs.

**Rejoin** Return snapshot version, remaining window, current claimant, last accepted command and settled rewards. Reclaim only work that remains uncommitted. After expiry, show open positions. Never restart a timer or refund a settled payment on reconnect.

**Check** Drop the client once before acceptance and once after commit but before acknowledgement. Retry the same command ID. The final history has one phase advance and one reward.

## S08 | Move an NPC between stations | Build

Extend the live Manager priority game so a choice can move an idle NPC to an unclaimed ticket.

**Tradeoff** Show task time left, travel time and vacancies at the source. One outstanding dispatch per manager. Travel consumes four seconds, the source loses that NPC for 20 seconds and dispatch has a 45-second cooldown. Reject a move that leaves the only Host seat uncovered.

**Resolution** Reserve worker and ticket against their revisions in one transaction. Release the claim if travel fails. Keep the original deadline. Restore source coverage at t=20 even if the task ends early. An expired unfinished ticket reopens with its original lateness.

**Check** At t=0 send a spare Host to a 12-second delivery. At t=4 eight seconds remain. A competing claim fails. At t=20 the Host returns. The next legal dispatch is t=45.

## S09 | Advance a party | Career

Start ordinary guest tickets at 75 seconds. Use the same targets for each guest personality and meal period. Greet within two minutes of seating. Check for orders two minutes after drinks and check back two minutes after delivering the main.

**Transitions** Reserve a reachable table. The Host seats the party. The greeter keeps the tip. Send one order for the seats ready for that course. The drink station and well can work in parallel. Pull portions in expiry order, slice missing ingredients, grill and plate. Serve the starter within eight minutes. Taking the main order starts its own 15-minute target. Finish a split delivery within 60 seconds of the first saved handoff. A [pass recook](../ACTIVITIES.md#follow-an-order-to-the-pass) preserves the seat, order time and price. Finish check-back, dessert, payment and reset. Resolve extra requests before the review.

**Menu** Before opening, the owner sets [recipes and prices](../ACTIVITIES.md#set-the-menu). During service the working owner, Chef or Manager can update them. Keep the offered menu and prices with each seated party. The [first purchase](../ACTIVITIES.md#order-kitchen-stock) arrives instantly. After that, count only uncommitted ready portions. Guests can leave for a rival.

**Check** Buy one $14 strip loin. Before prep, steak is unavailable. Any employee can [portion it](../ACTIVITIES.md#portion-meat) in four swipes for five steaks and 10 Mise en Place XP. Seat a double and remove steak from the menu. Both tickets stay. After both cook, expect three steaks left, one inspection and one review at reset.

## S10 | Score a phase | Career

Start activity or Start cover → complete the steps on the ticket → see the handoff or correction. The shift recap includes the performance assessment.

**Input** Pour, slice or drag to plates and trays. Preview the finish and standard time. Choose a stocked thickness from −12% to +12% before heating. The first valid start takes one piece. Estimate the return, turn 90° and judge the crust. Wipe dishes and spills in any order without a deadline.

**Formula** Start at 87 for a normal step. Add the game result, skills, room, clothing, bag and stat bonus. Average 5 × (stat − 5) + gear rating / 5 using the ticket’s five weights. Round once, halves up. Account for cover, fatigue, proficiency and S28 kitchen pressure. Late party steps outside timed meal courses lose 2 per full second up to 30. Other house steps lose 3 per full five seconds up to 28. Apply training relief and clamp to 5–100.

**Check** Give a Server Intellect 6, Stamina 9, Dexterity 5, Steady Pour, a pen and an overshirt. Isolate one correct pour. Expect 87 + 8 + 4 + 1 = 100. Remove the shirt for 99, then the pen for 98. A repeated step cannot advance twice.

## S11 | Purchase a rival challenge | Career

A visiting worker modifies an untouched ticket for their party or requests extra work.

**Price** Allergy $5, special $8, split $12, pace $18, tasting $25. Light, Focused and Expert multiply by 1, 1.6 and 2.4. Round to the nearest $0.50. Show the price and debit the visitor's wallet. Only the base price affects house sales, costs and stakes.

**Limits** Same region, different employer. Special and tasting must be on that table's menu. Reject self-targeting, stacking, started tasks and insufficient funds. Limit two per visit, three per party and eight per shift. Wait 45 seconds between purchases. An enabled pair of new specials or tastings uses two slots in one purchase. Regular reorders use no slots. Apply S33 before charging.

**Check** Two simultaneous Focused split checks target one fresh task. At most one succeeds for $19. Timing pressure cuts 40 seconds to 24. Allow 6.25 seconds per step. Buying changes neither score nor patience directly.

## S12 | Resolve defense | Career

Compare execution against the purchased intensity. Resolve order revenue separately.

**Win** Require at least one action and a [rounded average](../../apps/server/src/rivalry.ts) of at least 72, 76 or 80 for Light, Focused or Expert. If defended, credit $1.50 and 10 XP, $3.25 and 22 XP, or $5.50 and 36 XP respectively. Paid pressure changes the game. Neither purchase nor defense modifies scores or reviews directly.

**Order** Budget 80% of the base price for supplies on each completed priced ticket. Deduct prepaid cuts before charging the balance. Earn its base price only after departure at 70+ with no missed steps or full seconds late. An unfinished challenge stays unresolved. A visitor's win alone cannot fail service.

**Check** Scores of 75, 76 and 77 beat Focused with an average of 76. Scores of 74, 75 and 76 fall short. A change to the legacy action label alone must leave the outcome unchanged. Settle the base order independently.

## S13 | Convert performance into demand | Career

NPCs start from the room. For visitors start all five dimensions at the mean completed ticket score divided by 20, bounded to 1–4.8.

**Evidence** For each completed dimension blend 70% of action quality on a 1–5 scale with 30% of its baseline. Then lose the largest of 2 per started five points below 70, 3 per failed step or 2 per full second late outside timed courses. Multiply by 1.5 at $8 or 2 at $18, round up and cap at 18. At delivery use the worse of that and the [meal wait](SERVICE_RECOVERY.md#course-pacing) deduction. With zero loss, 70–79 is neutral, 80–94 adds 1 and 95+ adds 2. Cap praise at 4 per dimension per party. Ten points equal one star.

**Guest care** Before departure the Manager can restore up to half the net loss in one dimension, rounded down, once per party. Apology restores 1 free, a dish 3 for $12 or a partial comp 6 for $30. Debit the treasury immediately.

**Check** Round the mean to tenths. Outside rush hours move 15% toward a worse review or 5% toward a better one. From 4.00 a 3.0 yields 3.85. Rush reduces both rates by a third.

## S14 | Allocate finite arrivals | Career

Check every 12 seconds, or every six in dinner rush. Assign a party from the regional pool.

**Budget** Each five-minute wave gets 24 + floor(0.6 × adjusted demand). Multiply by 1.35 and round during local dinner rush from 17:00 to 20:00. Count people at arrival. Opening can spend up to five from the same pool. Paid player visits consume zero. Departure, closing and reopening never refund arrivals.

**Selection** Blend 72% house and 28% room rating. Weight = blend² × (0.5 + sanitation / 200) × plot attraction × (1 + 0.025 × access bonus) × local draw × 1.15 for Value. Floor at 0.01. Normalize, rank by (used + 3) × share − covers. Require a free table and affordable meal.

**Check** Off peak, demand 86 yields 75. With 73 spent, a five-person draw admits two. Restart during that window and get zero. With equal surroundings, ratings 4 and 3 split the weights 16 to 9.

## S15 | Settle a real month | Career

At New York midnight on the first, settle yesterday and bill upkeep for the month just ended.

**Hardship** Bill stored and equipped items under S23. Count one week for every seven consecutive days the shared wallet stays at $0, including days away. Apply [weekly penalties](../ECONOMY.md#weeks-without-funds) to all workers on the account. Restaurant treasuries have no effect on this count.

**Credit** Capitalize round(debt cents × annual basis points / 120000) monthly. Bankruptcy leaves the loan rate unchanged. **Start from scratch** clears credit history, skills, gear and appearance after typed confirmation outside service.

**Check** Have one worker earn $0.01 on an empty account. Switch workers and verify the same balance. Check for zero penalties after seven days. Spend the cent with the second worker and advance 84 days with a funded treasury. Verify **Bankruptcy**, a week count of 12 and the same restrictions as week 11. Advance another week with an empty treasury. Verify the count stays at 12 and every worker keeps their job, gear, progress and any restaurant they own. Credit $0.01 to one worker and verify immediate recovery for everyone.

## S16 | Close each day once | Career

Resolve actual service, unattended service or a closed day for each property.

**Crew** Charge $77.50 per hour in overhead plus actual payroll, covers, incidents, cleaning, repair and S28 closing time. Quality changes sales and waste. Above 44 covers per hour charge 55% of the standard check per excess cover. Count S13 recovery once. Repay up to $250 of principal from positive funds.

**Service bonus** A settled check qualifies the restaurant for a daily pool of $100 per open hour, capped at $1,000 before the regional rating adjustment. Count overlapping intervals once. Split by eligible worker-hours and keep NPC portions unissued. See [payout examples](PLAYTEST-DEC20.md#daily-service-bonus).

**Away** A shift touching two dates suppresses NPC service on both. Otherwise open, built houses split one NPC hour of remaining district demand at quality 80. Cap at 90 guests per venue. Closed and unbuilt sites still owe passive costs. Settle owned items at month-end by time held.

**Check** Miss two days. Close only the first. See one upkeep-only date and one NPC date. Reopen the save and verify the same two receipts and balance.

## S17 | Create and equip a character | Career

Sign up without a character name → name and design a character in the creator → choose stats and a starter skill → save → visit Motor Row → choose housing → shop from home or an owned phone. Returning players with completed characters start at their roster.

**Draft** Compare starting paths for seven jobs. Dotted green outlines suggest two stats and one skill. Explain each stat’s benefit across roles. All duties use the same five stats. Start at 5 in every stat. Spend five points with + and −. Reset refunds the current page only. Pick a skill for its benefit. Another pick moves the point. Changing paths clears both allocations. Reopening the same path preserves them.

**Equipment** The first character is free. Additional characters cost $1,000 each. Treat vehicle, home and equipment purchases as separate transactions. Show personal slots for the most invested duty. Validate role, level, ownership and slot. Wear two distinct pieces of a four-piece Epic set or one Legendary to enable both effects. Check the work performed across jobs. Cap the quality bonus at eight.

**Check** Create the first character and leave the lot with the free bike. Verify the $5,000 starting balance before shopping. Check another character costs $1,000 once on the same account. Reload each setup step and check for duplicate purchases.

## S18 | Rank the work performed | Career

A completed ticket advances its own primary skill. Clock-out pays accumulated time on duty and confirmed tips. For staffing rates and NPC coverage, see [hourly wages](../ECONOMY.md#hourly-pay).

**Rewards** Base XP = max(8, round(quality / 4)). Apply rested, matching-duty, commute, [dining](PLAYTEST-DEC20.md#what-players-will-see) and defense bonuses where eligible. Table work grants 20 tree XP and house work grants 10. Each 100 tree XP earns a point in that tree. Each 1,000 personal XP earns a flexible point.

**Skills** Character level is the sum of learned ranks, including the starter once. All 208 skills can reach rank three on one character, giving level 624. The catalog determines the cap. Unspent points and XP alone do not raise character level. Role requirements for equipment remain separate. The most invested duty names the class. Ties give All-rounder. Learning any perk in a tree adds one point per linked stat above 5 on matching live steps. Apply it once, ignoring gear and rank count. Each permanent Luck point above 5 and each safety rank for the task’s duty adds 10 percentage points to the chance of halving a miss penalty in practice or service, up to 100%. Perks cap at rank three.

**Check** Five primary table orders in Drinks earn 100 tree XP. Spend the point from **C → Profession** and check the character gains one level. Replaying the same rank request must leave points and level unchanged. [Rank tests](../../tests/starter-ranks.test.mjs) also cover all seven jobs and reopening a migrated career twice.

## S19 | Generate property offers | Career

Select area, inspect three persistent offers, then choose a site on the regional board.

**Seed** Generate nine offers from character, area and index. City favors Form on smaller lots, Suburbs favor access, Rural favors inexpensive space with more clearing. Index selects vacant, shell or furnished. Reopening the screen cannot roll a cheaper set.

**Quote** Return dimensions, Form, Function, price, upkeep, starting shell, marked spaces and individually priced obstacles. Plot type controls the build area. The shared map address controls proximity to competitors. Store the purchased specification.

**Check** Two calls for one character produce identical offers. Buying a vacant parcel cannot supply furniture from the furnished offer. Paying to clear one tree frees only that footprint.

## S20 | Acquire a site atomically | Career

Confirm owner role, region, address, plot ID and financing. The server recalculates the amount due.

**Transaction** Check one active ownership, current listing, license capacity, funds and consent. Cash pays full price. Finance pays ceil(price in cents / 5) and records the balance as principal. Only after all checks commit the address, title, wallet debit, $8,000 treasury and plot.

**Failure** A stale plot or occupied address cancels all writes. Quoting another location or changing financing clears consent. Use S16 at close. Apply the owner's current rate under S15.

**Check** Financing $15,000 costs $3,000 now and leaves $12,000 debt. A 64-cell shell and a $195 tree leave $6,653 in operating cash. Construction leaves the account’s shared wallet unchanged.

## S21 | Expand the footprint | Career

Owner drags a mint edge in My restaurant → preview area and price → release to build.

**Rules** East and south extensions add 1–12 half-meter strips at $18 per new cell. Validate the starting dimensions, property limits, obstacles, marked bays and funds. Add a connecting door with clear approaches on both sides or reject the edit.

**Build** For free-form room modules, flood-fill traversable cells from the entrance through all new connectors. Require every service socket and paid seat to be reachable. Reject the entire edit on disconnection. Mark the first unreachable destination.

**Check** Add three columns to a 24 × 16 building for $864. Drag south across a marked bay. Reject the entire extension without charging. Remove the bay and try again.

## S22 | Reserve sockets and place objects | Career + build

Search Build & furnish. Drag furniture into place, or click a card and then a location.

**Placement** Use the −90° and +90° controls to turn a held piece. Esc cancels. Reject overlaps and blocked door approaches. Click a placed piece to move, turn, repair or sell it. A tabletop attachment follows the table. The owner can swap it at full price.

**Service** Reserve one reachable table with enough seats. Block its resale and movement during the visit. Route visible guests through the entrance to the actual seat anchors. Play chair slide, sitting, eating and exit locally. Build separate seat transfers later.

**Check** Two clients request the same tabletop socket. Return one successful purchase. Rotate the table four times and check that its centerpiece stays attached.

## S23 | Price Form, Function and Upkeep | Career + build

Select an item → compare benefits and monthly cost before buying.

**Interpretation** Form and Function range from 0 to 10. A site gains 6% arrival factor per Form point above 5. Each Function point above 5 adds 2.5% to the access factor and removes 7.5% from wear. Working Premium or Iconic ranges include the shared timer. The Closet version costs $59 plus $1.18 monthly.

**Personal gear** Basic, professional, specialist and premium tools grant 7.5, 10, 12.5 and 15 gear rating respectively. Purple and orange grant 22.5 and 30. Each 2.5 rating adds 0.1 to the matching stat. Use one queued consumable per matching action. Bill 2% monthly on garments, accessories and gear, except 1% on denim. Multiply each rate by time owned across all copies, divide by month length and round once per item ID. Use S26 rates for cars.

**Check** Compare sites at (5,5) and (7,8). The second multiplies weight by 1.12 × 1.075 = 1.204 and uses a 0.775 wear multiplier, other inputs fixed.

## S24 | Choose floors under a budget | Career + build

Drag a floor rectangle or a row of walls. Quote only changed cells or edges. Reject a stroke that seals a connecting door. Click an edge to place a single opening.

**Live cost** Twelve sealed concrete cells cost $144, quarry tile $264 and rubber $432. An allowance of $500 leaves $356, $236 or $68. Furniture costs and surface costs are separate. Report the affected cell count before confirming.

**Build experiment** Apply movement only while a path crosses the material. Compare a proposed 5% wet slowdown on tile against 15% on concrete. Test a 10% reduction in standing fatigue on rubber. Track time per cell and exposure separately.

**Check** An otherwise ten-second wet crossing takes 10.5 or 11.5 seconds using those duration multipliers. Leaving the surface resets the modifier. Repainting an unrelated room cannot alter the route.

## S25 | Allocate parking and frontage | Career

Click a bay for Standard ($48) or Accessible ($85). Replacing the marking costs full price.

**Conflict** Construction and parking compete for land. Keep occupied bays in place. Removing an empty one also clears old fittings without a refund. Block overlapping debris and outdoor furniture before charging.

**Effects** Signs and fixed display props can raise delivery quotes by up to 35%. Moving or switching cars leaves that bonus unchanged. Lock origin, driver, route and payout at dispatch.

**Check** Dispatch two orders with one car. Only one leaves. Its bay stays reserved while the car is away. Release the dispatch on return. Replaying the return yields no second payout.

## S26 | Choose a car and dispatch orders | Career

Once the character is saved, visit the lot for six starting offers or the free bike. Compare purchase price, financing and monthly upkeep.

**Offers** Neighborhood 1 / $27 / 120s, office 4 / $62 / 210s, wedding 7 / $145 / 360s, desserts 10 / $194 / 450s. Each Function point above 1 saves 5% of base time. Pay a personal driver 70% of the quote and the venue the rest. Fleet jobs pay the full quote to the venue. Prorate monthly maintenance by time owned.

**Decision** The [starter selection](../../apps/server/src/starting-car.ts) includes two budget, two midrange and two premium offers. The first two cash offers cost $400 and $500. Compare monthly maintenance, loan payments and collision wear separately. The first clock-in fixes the commute bonus for an hour. A bicycle costs 15 Physical Health once per shift and gives no vehicle XP bonus.

**Check** With no frontage bonus, send the same $27 lunch at Function 1 and 6. The first takes 120 seconds and the second takes 90. Both pay $18.90 to the driver and $8.10 to the house. Reject an office lunch at Function 1 before starting a timer.

## S27 | Transfer a physical order | Build

Player picks up an inspected plate, chooses a route and transfers it to a seat.

**State** Plate records party, seat, order revision, temperature budget, location and current carrier. One hand can reserve one tray. One tray holds three standard plates. Pickup requires reach and a free slot. Each second in transit spends one second of the plate's budget.

**Recovery** Passing between workers reserves the recipient's free slot before releasing the sender's claim. A disconnected carrier drops to the last valid surface. Stale revision returns to the pass. Wrong seat costs 10 service points and keeps the plate pending.

**Check** Send a tray transfer twice while the guest changes seats. Exactly one carrier owns each plate. An old seat cannot complete delivery. Resolve the current seat once.

## S28 | Clear the kitchen and clock out | Career + build

Clear dishes, trash, spills and maintenance while the kitchen works. Last call leaves cleanup only.

**Pressure** Cook and Chef lose up to 18 points as work piles up. Only a matching cleanup ticket removes work. Better scores clear more dishes or trash per batch. Build the next routing test by blocking one path with a spill and measuring the delay to S27.

**Closing** Lock the doors and finish seated tables before closing. Charge $2 per minute for the facility and the posted hourly rate for each worker until clock-out. Once everyone leaves, relief costs $1.50 per unfinished batch. Live walking shifts settle immediately. Timed simulations allow an additional 36 seconds per batch for up to three minutes.

**Check** With only 46 dirty dishes the penalty is one. At quality 60 a scrub removes 20 and ends the penalty. Two Hosts at $30/hour each staying 30 seconds past close cost $1.50 total, including the facility.

## S29 | Replicate a shared world | Build

Client subscribes to a region. Joining a shift creates a second, restricted subscription.

**Public events** Send restaurant ID, address, owner type, public rating, serving status and monotonically increasing region version. Fetch a snapshot on a version gap. Group deltas by region. Keep account balances, contracts, ticket inputs and inventory outside public records.

**Private events** Authenticate the account, verify membership, command ID, shift ID and expected revision. Persist the transition and its receipt together. Deliver movement and task updates only to occupants. The world process owns capacity regardless of which service process hosts a match.

**Check** A map-only client sees an address change, a rating change and no guest names. Drop one update and reconnect. Its map matches a fresh snapshot. Sending an old shift action changes nothing.

## S30 | Reduce interface load | Career + build

Sitting at an empty dining table reserves it until the employee stands, clocks out, disconnects or the shift closes. Press **T** while seated to train. Closing the drill keeps the seat. The first successful exercise per shift fills the rested XP reserve to 1,000.

**Market** Colored land means available. Gray means unavailable. A flag offers the same destination as a land hit. A regional board distinguishes player houses, active NPCs, remaining rivals and available addresses. Names and marker shapes provide a second cue beyond hue.

**Service** Preview leaves work open. Return keeps scores and deadlines. Esc leaves pans cooking. To set the optional shared timer, hold two seconds, drag vertically and release for 1–3,600 seconds. The setter, owner or Manager can clear it.

**Check** Preview a ticket through a refresh. Start it, finish one step and return it. A teammate starts on step two. After completion both queues wait for a selection. Neither player can score the first step again.

## S31 | Ship by observable outcomes | Build sequence

Test the world and the service independently. Keep the session protocol stable if the client engine changes.

**Next playable work** Use C04 to compare district draw with actual arrivals and test time away with two crews. For station work, try S08 with two competing claims, then S27 and S28 with one party. Add reconnect leases before scheduled groups.

**Exit gates** Measure role wait time, off-role help, failed claims, completed tables, opponent clears, receipts per close and elapsed time to requeue. Report by region, player count and duty. Reproduce complaints with command IDs and content revision.

**Check** Run a full shift, a zero-input loss, a replay, an occupied-address purchase and a rival challenge. Block a release on duplicate rewards, leaked private state, a stuck required phase or a negative guest pool.

## S32 | Select nearby NPC opponents | Career

A new house enters a district. Rank NPCs by distance from its address.

**World size** Seed 130 NPC restaurants in 650 addresses across 13 regions. Each starts with 7–14 NPCs. Measure straight-line distance in kilometres from the two street locations. Sort by distance, then cell number. Put beaten IDs after unbeaten ones. The first three form the nearby group.

**Simulation** The simulation keeps three baseline NPC employers per region and opens additional neighbors for a player shift. Existing shifts are reused. All share one finite pool. A closed license is visible but draws no guests.

**Check** Preview A1 in a fresh Mid-Atlantic. Expect B1, B3 and D2. Switch to J7. Expect I6, G7 and I4. In a tie between B1 and A2, choose B1 first. Beat B1 and put it after all unbeaten opponents.

## S33 | Beat rivals before open PvP | Career

Opening commits one target ID and quality requirement. Closing may award one distinct win for this house.

**Requirements** Beat the first rival at quality 70, second at 75, third at 80 and later rivals at 85. Require one reviewed party and three human tickets total. Quality 72 misses a target of 75.

**Protection** Until three distinct wins, a player-owned career venue cannot initiate or receive paid challenges. Ordinary visits and regional competition continue. NPC houses are eligible.

**Check** Lose to the same target twice and get no credit. Win three times against three different IDs. Only then allow paid pressure between eligible houses. A failed purchase spends zero.

## S34 | Scale the map independently | Build

Open a new region when placement pressure rises. Keep the same per-shift seat limits and server scoring.

**Sizing exercise** At 20% seeding, a 50-address board starts with ten NPCs and 40 free plots. Twenty active houses could host up to 200 working players in twenty independent instances. Validate throughput separately under load.

**Test plan** Simulate 1,000 map viewers, 20 concurrent shifts and 100 competing purchases of one address. Measure p95 time to publish a placement, per-shift tick duration and snapshot bytes. Initial targets are two seconds for maps and under 100 ms of processing per one-second service tick.

**Check** Exactly one contested sale commits. Adding spectators creates zero duty slots and zero NPC parties. Disconnect one service process. Other regions continue, and its already committed demand stays spent.

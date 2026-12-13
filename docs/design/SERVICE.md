# Gameplay contracts

Read [the campaign](CAMPAIGN.md) first. Career is the persistent game. Use [the walkthrough](../CAREER.md) for live controls, [the activity contract](../ACTIVITIES.md) for exact input rules and [service recovery](SERVICE_RECOVERY.md) for evidence and tuning cases. Build marks an unimplemented rule.

## S01 | Shared world, bounded services | Architecture

Choose a site, defend it in a small team and compete for customers across the region.

**World** One authoritative map contains country, region, address, restaurant ID and public status. A region owns its guest budget. A restaurant owns its plot, rating and rival wins. A shift owns its seats, parties and tickets. An account owns its wallet and equipment.

**Capacity** Each shift has ten working seats and two visiting seats. Rejoining an active visit keeps its party. Additional restaurants create additional instances. A regional spectator subscribes to map changes, never to private tickets. Hosted subscriptions and public matchmaking are build work.

**Check** Open A and B in the same region. A receives none of B's orders or movement. A party of four at B subtracts four from the remaining demand both read. Region C is unchanged.

## S02 | Win a shift against a rival | Career

Open service → lock the opponent → meet the house target → close once.

**Score** Complete at least three human tickets across the crew, average 70 quality against the first opponent and finish one reviewed party. Use S33 for later thresholds. Each completed job contributes its mean phase score once. Round the overall mean once.

**Result** NPCs can progress parties. They contribute no human completions. A visiting guest succeeds by landing paid pressure. The crew can defend it. The world retains cash, skills, addresses and wins between sessions.

**Check** Two workers finish two and one jobs at mean 70, one review. Pass. Change the review count to zero. Fail. The first rival remains the target.

## S03 | Select a market and address | Career

World → choose a region → Explore or District map → select a building or a vacant address.

**Map** Six countries have 13 playable regions. Gray land has no selectable ID. Flags and land preview a country. Select a building for its rating, sanitation, guest draw, staff and service status. At a vacant home address, Explore this site opens a quote.

**Address** A district has ten columns. Cell n maps to x = n mod 10 and y = floor(n / 10). Purchasing commits one free cell. A parcel's buildable area is separate from its address. Only an operator can add rows of ten sites.

**Check** Race two funded buyers for the same address. One gets the restaurant. The other keeps every cent and receives no debt. Restart the server. The winning restaurant has the same address.

## S04 | Separate workers from owners | Career

Select a building → inspect Staff → accept a job or manage a property you own.

**Staff** Player properties list their owner and active hires. NPC properties generate stable employees based on concept and size. A player hire replaces a matching NPC when available. The public roster shows name, job and NPC or player. Covering another duty leaves this list unchanged.

**Ownership** Only the owner can build or borrow. Invited staff can work Business without those rights. Each player starts with $10,000. Pay for personal gear, vehicles and monthly bills from the wallet. Charge construction, site upkeep and debt to the restaurant.

**Check** An invited teammate works Business but cannot paint the floor. Pay them for a ticket, buy gear and change employers. Their balance, purchases and monthly bill follow them.

## S05 | Book a recurring crew | Build

Captain submits restaurant, start instant, duration, cadence, roster and preferred roles.

**Reservation** Store UTC start and end, the recurrence time zone, booking revision and seat reservations. Default to 60 real minutes. Support 120 and 240. Invite returning members first. Ten minutes before opening, offer vacancies to substitutes. Attendance is per date.

**Contention** Enforce one confirmed player per seat and no overlapping confirmed bookings per account. An acceptance checks the current revision. A declined booking keeps the employment. A canceled shift releases reservations and sends one roster update.

**Check** Invite two cooks to the last seat. Accept simultaneously. One is confirmed, one remains on standby. Repeat across a clock change. Both clients agree on the instant and show local dates.

## S06 | Form a crew and open | Career

Finish equipment → start solo, create or join a crew → confirm a duty → owner opens → clock in.

**Roster** The leader shares a code for this world. A ready worker accepts employment and holds a seat for ten minutes. Staff two each of Server, Cook and Host, one each of Manager, Business, Dishwasher and Chef, plus two visiting seats. Only the titleholder owns the loan.

**Clock** Open for 1–24 real hours in one-hour steps. Check all dates against the owner's calendar. Reuse an open shift. NPCs handle vacant roles. In a partially filled pair, they wait 15 seconds for ordinary tickets and 105 seconds for unanswered table calls.

**Check** Five players join a single shift. Another player tries to claim a held seat. Reject without losing the original job. Verify five personal payouts and one treasury.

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

Give each guest ticket 75 seconds. Patient NPCs allow 90, time-sensitive 45 and high-touch 60. Menu-curious NPCs allow 55 for Server jobs only.

**Transitions** Host arrival → Server greeting, beverages, interview and seat order → Cook heat control → Chef inspection → Server delivery, checkback, dessert and payment → Host reset. Wait for extra requests before posting the review. They never replace a required step.

**Menu** Owner or working Chef picks mains. Lock choices on arrival. Draw by weight among House (70), special (22, +$8) and tasting (8, +$25). Visitors take one House plate if offered. On other draws, enabling doubles gives a 20% chance of a second identical Cook job for at least +$8.

**Check** Seat a double special. Remove special from the menu. Both tickets remain. Completing either first leaves one plate pending. The second opens one inspection. At reset verify one review.

## S10 | Score a phase | Career

Start activity or Start cover → play three steps of one game → receive a ticket score.

**Input** Of 17 games, pour and sear use holds. Tray, prep, reset, scrub, spill and dispatch need ordered taps. Seat, order, rack, inspect, staff, invoice, budget, trash and maintenance take one pick. A correct step adds 8. A slow scrub or mop costs 10. See docs/ACTIVITIES.md for misses.

**Formula** Start at 87 controlled or 42 risky. Add the game result, skills, room, clothing, bag and the ticket’s stat bonus. Average 5 × (stat − 5) + gear rating / 5 using the ticket’s five weights. Round once, halves up. Subtract cover and S28 kitchen pressure. Late party steps lose 2 per full second up to 30. House steps lose 3 per full five seconds up to 28. Apply training relief and clamp to 5–100.

**Check** Give a Server Memory 6, Stamina 9, Steady Pour, a basic pen and an overshirt. Isolate one correct controlled pour. Expect 87 + 8 + 4 + 1 = 100. Remove the shirt for 99, then the pen for 98. A repeated step cannot advance twice.

## S11 | Purchase a rival challenge | Career

A visiting worker modifies an untouched ticket for their party or requests extra work.

**Price** Allergy $5, special $8, split $12, pace $18, tasting $25. Light, Focused and Expert multiply by 1, 1.6 and 2.4. Round to the nearest $0.50. Show the price and debit the visitor's wallet. Only the base price affects house sales, costs and stakes.

**Limits** Same region, different employer. Special and tasting must be on that table's menu. Reject self-targeting, stacking, started tasks and insufficient funds. Limit two per visit, three per party and eight per shift. Wait 45 seconds between purchases. An enabled pair of new specials or tastings uses two slots in one purchase. Regular reorders use no slots. Apply S33 before charging.

**Check** Two simultaneous Focused split checks target one fresh task. At most one succeeds for $19. Timing pressure cuts 40 seconds to 24. Allow 6.25 seconds per step. Buying changes neither score nor patience directly.

## S12 | Resolve defense | Career

Compare execution against the purchased intensity. Resolve order revenue separately.

**Win** Require every action controlled and an average of at least 72, 76 or 80 for Light, Focused or Expert. If defended, credit $1.50 and 10 XP, $3.25 and 22 XP, or $5.50 and 36 XP respectively. Paid pressure changes the game. Neither purchase nor defense modifies scores or reviews directly.

**Order** Charge 80% of the base price for supplies on each completed priced ticket. Earn its base price only after departure at 70+ with no missed steps or full seconds late. An unfinished challenge stays unresolved. A visitor's win alone cannot fail service.

**Check** Three clean controlled scores of 75, 76 and 77 beat Focused. Change one to risky at the same mean. No defender bonus. Both earn $12 for the S11 split after departure and owe $9.60.

## S13 | Convert performance into demand | Career

NPCs start from the room. For visitors start all five dimensions at the mean completed ticket score divided by 20, bounded to 1–4.8.

**Evidence** Lose the largest of 2 per started five points below 70, 3 per failed step or 2 per full second late. Multiply by 1.5 at $8 or 2 at $18, round up and cap at 18. With zero loss, 70–79 is neutral, 80–94 adds 1 and 95+ adds 2. Cap praise at 4 per dimension per party. Ten points equal one star.

**Guest care** Before departure the Manager can restore up to half the net loss in one dimension, rounded down, once per party. Apology restores 1 free, a dish 3 for $12 or a partial comp 6 for $30. Debit the treasury immediately.

**Check** At reset round the five-dimension mean to tenths. Move 15% toward a lower review or 5% toward a higher one. Round to hundredths. From 4.00, a 3.0 yields 3.85 or a 5.0 yields 4.05.

## S14 | Allocate finite arrivals | Career

Every eight seconds, select a restaurant and assign a party from its regional pool.

**Budget** Every aligned five minutes, B = 24 + floor(0.6 × event-adjusted demand). Count people at arrival. Opening can spend up to five from the same pool. Paid player visits consume zero. Departure, closing and reopening never refund arrivals.

**Selection** Blend 72% house rating and 28% room rating. Weight = max(0.01, blend² × (0.5 + sanitation / 200) × plot attraction × (1 + 0.025 × access bonus)). Normalize across open houses. Among houses with fewer than eight parties, maximize (used + 3) × share fraction − covers. Clamp party size to remaining.

**Check** Demand 86 yields 75. With 73 spent, a five-person draw admits two. Restart during that window and get zero. With equal surroundings, ratings 4 and 3 split the weights 16 to 9.

## S15 | Settle a real month | Career

At New York midnight settle yesterday, then bill personal upkeep once for the month just ended.

**Failure** Bill stored and equipped items under S23. Cap payment at available personal cash. Count consecutive month-ends at zero or below in the owner's treasury or worker's wallet, including months away. A positive balance resets the count. At twelve, free the site. Preserve skills and gear. Refill only a sole worker’s wallet.

**Credit** Each failed owner run adds 1 percentage point of annual interest. Capitalize round(debt cents × annual basis points / 120000) monthly. Start over clears credit history, skills, gear and appearance after typed confirmation outside service.

**Check** Close all days at zero balance. At eleven closes the owner retains the address. At twelve a rival can buy it. The failed owner now borrows at 1% per year.

## S16 | Close each day once | Career

Resolve actual service, unattended service or a closed day for each property.

**Crew** Charge $620 per hour plus covers, incidents, cleaning, repair and S28 closing time. Quality changes sales and waste. Above 44 covers per hour charge 55% of the standard check per excess cover. Count S13 recovery once. Repay up to $250 of principal from positive funds.

**Away** A shift touching two dates suppresses NPC service on both. Otherwise open, built houses split one NPC hour of remaining district demand at quality 80. Cap at 90 guests per venue. Closed and unbuilt sites pay only the daily land, display and furniture upkeep all sites owe.

**Check** Miss two days. Close only the first. See one upkeep-only date and one NPC date. Reopen the save and verify the same two receipts and balance.

## S17 | Create and equip a character | Career

Appearance → role → preset → stats → skills → commute → gear → save → crew.

**Draft** Start each stat at 5. Every path names two primary stats and suggests +3 and +2. Move the five points freely up to 10 per stat. Rack Flow gives Stamina 8 and Organization 7, turning 80 into 87 on a Dishwasher step. Keep the matching skill or move one skill point by selecting another row. Each duty has four choices. Selecting Deep Scrub allows 6.0 seconds per plate.

**Equipment** Keep the draft local. Commit it and charge the shared wallet at checkout. Open four work slots for the most invested duty. Validate role, level, ownership and slot. Worn overshirt, denim, chinos and court shoes add 1 on controlled, risky, guest and house actions respectively. Pack accessories in a 4 × 3 bag to activate them.

**Check** Reject a towel purchase before training. Buy the $4,500 hatch and $30 towel. Expect $5,470 left. Packing the 2 × 2 towel adds 3 to house actions. Storing it removes the bonus. Both states incur upkeep.

## S18 | Rank the work performed | Career

A completed ticket pays the worker and advances its own primary skill.

**Rewards** XP = max(8, round(quality / 4)) plus defense XP. Pay 150 + 3 × quality cents plus defense bonuses less kit upkeep. Add 20 action XP at a table or 10 on house work. Each 100 XP grants one skill point to spend on that primary alone.

**Skills** The role with most skill points names the class. A tie gives All-rounder. Every duty is playable. Role levels unlock equipment. A safety rank gives a 1% chance to halve a miss on its duty. Spend earned points on the matching starter passive or linked perks. Both cap at rank three. Each active rank grants one use per shift.

**Check** Five table drink orders earn 100 Drinks XP. Spend the skill point on Floater. Upgrade three drinks and complete the visit for $12 extra. Retry the command and verify one receipt.

## S19 | Generate property offers | Career

Select area, inspect three persistent offers, then choose a site on the regional board.

**Seed** Generate nine offers from character, area and index. City favors Form on smaller lots, Suburbs favor access, Rural favors inexpensive space with more clearing. Index selects vacant, shell or furnished. Reopening the screen cannot roll a cheaper set.

**Quote** Return dimensions, Form, Function, price, upkeep, starting shell, marked spaces and individually priced obstacles. Plot type controls the build area. The shared map address controls proximity to competitors. Store the purchased specification.

**Check** Two calls for one character produce identical offers. Buying a vacant parcel cannot supply furniture from the furnished offer. Paying to clear one tree frees only that footprint.

## S20 | Acquire a site atomically | Career

Confirm owner role, region, address, plot ID and financing. The server recalculates the amount due.

**Transaction** Check one active ownership, free address, license capacity, funds and consent. Cash pays full price. Finance pays ceil(price in cents / 5) and records the balance as principal. Only after all checks commit the address, title, wallet debit, $8,000 treasury and plot.

**Failure** A stale plot or occupied address cancels all writes. Quoting another location or changing financing clears consent. Use S16 at close. Apply the owner's current rate under S15.

**Check** Financing $15,000 costs $3,000 now and leaves $12,000 debt. A 64-cell shell and a $195 tree leave $6,653 in operating cash. The driver's personal cash is unchanged by construction.

## S21 | Expand the footprint | Career

Owner drags a mint edge in My restaurant → preview area and price → release to build.

**Rules** East and south extensions add 1–12 half-meter strips at $18 per new cell. Validate the starting dimensions, property limits, obstacles, marked bays and funds. Add a connecting door with clear approaches on both sides or reject the edit.

**Build** For free-form room modules, flood-fill traversable cells from the entrance through all new connectors. Require every service socket and paid seat to be reachable. Reject the entire edit on disconnection. Mark the first unreachable destination.

**Check** Add three columns to a 24 × 16 building for $864. Drag south across a marked bay. Reject the entire extension without charging. Remove the bay and try again.

## S22 | Reserve sockets and place objects | Career + build

Search Build & furnish. Drag furniture into place, or click a card and then a location.

**Placement** R rotates the preview. Esc cancels. Reject overlaps and blocked door approaches. Click a placed piece to move, turn, repair or sell it. A tabletop attachment follows the table. The owner can swap it at full price.

**Build** Reserve chair, approach cell and seat independently. On sit, align the pelvis to the seat anchor and hands to the table. On exit release the claim after the character clears the chair. Swapping a reserved chair waits for departure.

**Check** Two clients request the same tabletop socket. Return one successful purchase. Rotate the table four times and check that its centerpiece stays attached.

## S23 | Price Form, Function and Upkeep | Career + build

Select an item → compare effects, charge unit and net gain before buying.

**Interpretation** Form and Function range from 0 to 10. A site gains 6% arrival factor per Form point above 5. Each Function point above 5 adds 2.5% to the access factor and removes 7.5% from wear. Vehicles and floors use their own mappings. Upkeep states its unit.

**Personal gear** Basic, professional, specialist and premium tools grant 8, 10, 13 and 16 gear rating respectively. Purple and orange grant 22 and 30. Use one queued consumable per matching action. Monthly upkeep is 2% per owned garment, accessory and work item and 1% per personal car at list price. Round per unit to cents. Task wear and trip costs apply separately.

**Check** Compare sites at (5,5) and (7,8). The second multiplies weight by 1.12 × 1.075 = 1.204 and uses a 0.775 wear multiplier, other inputs fixed.

## S24 | Choose floors under a budget | Career + build

Drag a floor rectangle or a row of walls. Quote only changed cells or edges. Reject a stroke that seals a connecting door. Click an edge to place a single opening.

**Live cost** Twelve sealed concrete cells cost $144, quarry tile $264 and rubber $432. An allowance of $500 leaves $356, $236 or $68. Furniture costs and surface costs are separate. Report the affected cell count before confirming.

**Build experiment** Apply movement only while a path crosses the material. Compare a proposed 5% wet slowdown on tile against 15% on concrete. Test a 10% reduction in standing fatigue on rubber. Track time per cell and exposure separately.

**Check** An otherwise ten-second wet crossing takes 10.5 or 11.5 seconds using those duration multipliers. Leaving the surface resets the modifier. Repainting an unrelated room cannot alter the route.

## S25 | Allocate parking and frontage | Career

Click a bay for Standard ($48) or Accessible ($85). Replacing the marking costs full price.

**Conflict** Construction and parking compete for land. Keep occupied bays in place. Removing an empty one also clears old fittings without a refund. Block overlapping debris and outdoor furniture before charging.

**Effects** A parked personal display contributes Form percentage points to other delivery offers. Dispatching that car removes its display availability. Lock origin, driver, route and payout terms when dispatch is accepted.

**Check** Dispatch two orders with one car. Only one leaves. Its bay stays reserved while the car is away. Restore its display on return. Replaying the return yields no second payout.

## S26 | Trade speed for capacity | Career

Walk or choose one of six offers after training. Dispatch requires sufficient Function.

**Offers** Neighborhood 1 / $27 / 120s, office 4 / $62 / 210s, wedding 7 / $145 / 360s, desserts 10 / $194 / 450s. These are fixed offers. Deduct per-trip upkeep from the correct owner. A future transport job should reserve actual prepared stock.

**Decision** Include two offers at $4,500 or less. A used car generally costs more each month. A Riviera ($5,500, Form 7, Function 1) can do neighborhood deliveries. A Highpass ($5,000, 3 / 6) can also do office lunches. Each point adds 1% personal XP for the first shift hour.

**Check** A Riviera lunch without a frontage bonus takes 120 seconds. The house gets $8.10. The driver keeps $11.40 after $7.50 trip upkeep. Reject an office lunch before changing either balance or starting a timer.

## S27 | Transfer a physical order | Build

Player picks up an inspected plate, chooses a route and transfers it to a seat.

**State** Plate records party, seat, order revision, temperature budget, location and current carrier. One hand can reserve one tray. One tray holds three standard plates. Pickup requires reach and a free slot. Each second in transit spends one second of the plate's budget.

**Recovery** Passing between workers reserves the recipient's free slot before releasing the sender's claim. A disconnected carrier drops to the last valid surface. Stale revision returns to the pass. Wrong seat costs 10 service points and keeps the plate pending.

**Check** Send a tray transfer twice while the guest changes seats. Exactly one carrier owns each plate. An old seat cannot complete delivery. Resolve the current seat once.

## S28 | Clear the kitchen and clock out | Career + build

Clear dishes, trash, spills and maintenance while the kitchen works. Last call leaves cleanup only.

**Pressure** Cook and Chef lose up to 18 points as work piles up. Only a matching cleanup ticket removes work. Better scores clear more dishes or trash per batch. Build the next routing test by blocking one path with a spill and measuring the delay to S27.

**Closing** Unfinished tables leave without paying. Charge the house $2 per minute plus $1 per minute per employee still on duty. Clock out after cleanup. Once everyone leaves, relief clears any remaining work in 36 seconds per batch up to three minutes. Prorate costs by time.

**Check** With only 20 dirty dishes the penalty is one. At quality 60 a dish load removes five and ends the penalty. Two workers staying 30 seconds past close with no work left cost $2 total.

## S29 | Replicate a shared world | Build

Client subscribes to a region. Joining a shift creates a second, restricted subscription.

**Public events** Send restaurant ID, address, owner type, public rating, serving status and monotonically increasing region version. Fetch a snapshot on a version gap. Group deltas by region. Keep personal cash, contracts, ticket inputs and inventory outside public records.

**Private events** Authenticate the account, verify membership, command ID, shift ID and expected revision. Persist the transition and its receipt together. Deliver movement and task updates only to occupants. The world process owns capacity regardless of which service process hosts a match.

**Check** A map-only client sees an address change, a rating change and no guest names. Drop one update and reconnect. Its map matches a fresh snapshot. Sending an old shift action changes nothing.

## S30 | Reduce interface load | Career + build

Skills → select a role → Practice tries a single step with current assistance. No XP, pay or shift effects.

**Market** Colored land means available. Gray means unavailable. A flag offers the same destination as a land hit. A regional board distinguishes player houses, active NPCs, remaining rivals and available addresses. Names and marker shapes provide a second cue beyond hue.

**Service** Never select or start a ticket automatically. Previewing leaves it open. Use Start activity or Start cover to claim it. Career has no Space shortcut. Return ticket or Esc releases the claim. Preserve completed steps, scores, the next target and the original deadline.

**Check** Preview a ticket through a refresh. Start it, finish one step and return it. A teammate starts on step two. After completion both queues wait for a selection. Neither player can score the first step again.

## S31 | Ship by observable outcomes | Build sequence

Test the world and the service independently. Keep the session protocol stable if the client engine changes.

**Next playable work** Use C04 to compare district draw with actual arrivals and test time away with two crews. For station work, try S08 with two competing claims, then S27 and S28 with one party. Add reconnect leases before scheduled groups.

**Exit gates** Measure role wait time, off-role help, failed claims, completed tables, opponent clears, receipts per close and elapsed time to requeue. Report by region, player count and duty. Reproduce complaints with command IDs and content revision.

**Check** Run a full shift, a zero-input loss, a replay, an occupied-address purchase and a rival challenge. Block a release on duplicate rewards, leaked private state, a stuck required phase or a negative guest pool.

## S32 | Select nearby NPC opponents | Career

A new house enters a district. Rank NPCs by street distance from its address.

**World size** Seed 130 NPC restaurants in 650 addresses across 13 regions. Each starts with 7–14 NPCs. Distance is absolute column difference plus absolute row difference. Sort by distance, then cell number. Put beaten IDs after unbeaten ones. The first three form the nearby group.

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

# Gameplay contracts

Alpha means the private Dinner Rush rehearsal. Career means the persistent game server. Build marks an unimplemented rule. Use the identifiers when writing issues, telemetry and tests. A command name identifies an operation and does not require a particular engine or transport.

## S01 | Shared world, bounded services | Architecture

Player intent → choose a location in a shared economy, then enter one small cooperative instance.

**World** One authoritative map contains country, region, address, restaurant ID and public status. A region owns its guest budget. A restaurant owns its plot, rating and rival wins. A shift owns its seats, parties and tickets. An account owns its wallet and equipment.

**Capacity** Each shift has ten working seats and two visiting seats. Rejoining an active visit keeps its party. Additional restaurants create additional instances. A regional spectator subscribes to map changes, never to private tickets. Hosted subscriptions and public matchmaking are build work.

**Check** Open A and B in the same region. A receives none of B's orders or movement. A party of four at B subtracts four from the remaining demand both read. Region C is unchanged.

## S02 | Clear a three-minute shift | Alpha

Captain starts → server freezes the crew and evaluates the result at close.

**Score** W is the number of working humans. Complete at least 3 × W human tickets in aggregate, average at least 70 quality and finish one reviewed table. Any mix of workers may deliver the count. Each job contributes its mean phase score once. Round the overall mean once.

**Result** NPC completions advance parties without padding the human total. A visiting guest wins by landing a paid challenge. With no workers the guest condition alone decides the round. Local balances and map changes persist across retries until the host exits.

**Check** Two workers finish five and one jobs at mean 70, one review. Pass. Change only the review count to zero. Fail. Raising the rating or buying another table cannot substitute for the review.

## S03 | Select a market and address | Alpha + career

Browse country → compare regions → inspect occupied lots → commit an address.

**Map** Six countries have 13 playable regions. Gray land has no selectable ID. Flags and land preview a country. In practice the captain can change regions or click a vacant site before the region's first shift. Either change resets readiness. Opening locks the site for retries.

**Address** The district is a schematic with ten columns. Cell n maps to x = n mod 10 and y = floor(n / 10). Active restaurants reserve one cell each. A disabled or stale choice returns a conflict. Construction dimensions belong to the parcel inside that address.

**Check** Race two funded buyers for the same address. One gets the restaurant. The other keeps every cent and receives no debt. Restart the server. The winning restaurant has the same address.

## S04 | Separate workers from owners | Career

Worker accepts employment or confirms a property purchase → server assigns the corresponding rights.

**Ownership** Only the owner can build or borrow against the new house. Employment permits working an available seat. The owner seat checks the actual titleholder. A manager's job does not confer authority to buy a building. Local rehearsal delegates a temporary owner for testing.

**State** A starter has $35,000 personal cash. Treasury, debt, upkeep and improvement receipts belong to the restaurant. Character equipment, role progression and earned cash stay personal. A player can work without ever owning a parcel.

**Check** Have a server try to paint a floor or occupy Owner. Reject both. Pay the server for a job, buy gear and change employers. The remaining personal balance and item follow the worker.

## S05 | Book a recurring crew | Build

Captain submits restaurant, start instant, duration, cadence, roster and preferred roles.

**Reservation** Store UTC start and end, the recurrence time zone, booking revision and seat reservations. Default to 60 real minutes. Support 120 and 240. Invite returning members first. Ten minutes before opening, offer vacancies to substitutes. Attendance is per date.

**Contention** Enforce one confirmed player per seat and no overlapping confirmed bookings per account. An acceptance checks the current revision. A declined booking keeps the employment. A canceled shift releases reservations and sends one roster update.

**Check** Invite two cooks to the last seat. Accept simultaneously. One is confirmed, one remains on standby. Repeat across a clock change. Both clients agree on the instant and show local dates.

## S06 | Lock roles and start service | Alpha + career

Select role → ready → captain starts → open → settle → return to lobby.

**Roster** One Manager, Owner, Dishwasher and Chef. Two Servers, Cooks and Hosts. Two more seats are for visiting players. NPCs cover vacancies. Switching roles removes that player's ready flag. A full seat rejects the change before the original assignment is released.

**Clock** The server sets the practice deadline to opening plus 180 seconds. Career now runs 240 real minutes at 4× game time. Scheduled bookings are a separate feature. End round scores work already completed. Starting needs the captain and every current player ready.

**Check** Start with one unready player. Reject. After ready, replay start twice. All crew see one shift ID, one deadline, one set of initial parties and one set of receipts.

## S07 | Reconnect without duplication | Build

Connection lost → protect urgent work → restore a seat or offer a vacancy.

**Lease** On heartbeat timeout, mark the duty reconnecting for 30 seconds. Freeze its current revision. A substitute may finish a time-critical phase with a new claim token. Invalidate the former token before writing the replacement. Other players keep their own jobs.

**Rejoin** Return snapshot version, remaining window, current claimant, last accepted command and settled rewards. Reclaim only work that remains uncommitted. After expiry, show open positions. Never restart a timer or refund a settled payment on reconnect.

**Check** Drop the client once before acceptance and once after commit but before acknowledgement. Retry the same command ID. The final history has one phase advance and one reward.

## S08 | Manager dispatch | Build

Manager selects an unclaimed ticket and an idle NPC from another occupied duty, then presses Assign.

**Tradeoff** Show task time left, travel time and vacancies at the source. One outstanding dispatch per manager. Travel consumes four seconds, the source loses that NPC for 20 seconds and dispatch has a 45-second cooldown. Reject a move that leaves the only Host seat uncovered.

**Resolution** Reserve worker and ticket against their revisions in one transaction. Release the claim if travel fails. Keep the original deadline. Restore source coverage at t=20 even if the task ends early. An expired unfinished ticket reopens with its original lateness.

**Check** At t=0 send a spare Host to a 12-second delivery. At t=4 eight seconds remain. A competing claim fails. At t=20 the Host returns. The next legal dispatch is t=45.

## S09 | Advance a party | Alpha + career

A numbered party spawns its first required activity. Completion unlocks the next role.

**Transitions** Host arrival → Server greeting, beverages, interview and seat order → Cook heat control → Chef inspection → Server delivery, checkback, dessert and payment → Host reset. Reset creates the review. Manager, Owner and Dishwasher queues can proceed independently.

**Invariant** Use party ID and expected service phase. A separately purchased challenge can add a ticket to this party without advancing its meal. A house job has no party. Never treat either as the missing required course.

**Check** Create an extra split request during arrival. Finish it first. Arrival stays open and no review exists. Finish the 12 required stages. Exactly one table review exists.

## S10 | Score a phase | Alpha

Claim a ticket → choose controlled or risky input for each of three ordered phases.

**Formula** Start at 88 controlled or 43 risky. Add attribute and room modifiers. Subtract 18 off-role, the challenge penalty and 3 per full five seconds late up to 28. Clamp to 5–100. A controlled rehearsal hit adds 8. A miss subtracts min(58, round(22 + 86 × distance outside the band)).

**Input** The server computes the triangle-wave marker. Periods are 2.4, 2.6 or 2.8 seconds by role. Half-width = 0.18 minus 0.025 × challenge rank. Risk skips the timing adjustment. Claim with Space, act with Space, switch tickets with Tab.

**Check** No other modifiers, on-time hit scores 96. Same hit off-role and ten seconds late scores 72. A repeated phase index cannot advance twice.

## S11 | Purchase a rival challenge | Alpha + career

Visiting player targets an untouched task or requests extra work before the party departs.

**Price** Allergy $5, preference $8, split $12, pace $18, tasting $25. Light, Focused and Expert multiply by 1, 1.6 and 2.4. Round to the nearest $0.50. Show the final charge before submission. Debit the visitor's wallet only.

**Limits** Same region, different employer. Reject self-targeting, stacked modifiers, started tasks and insufficient funds. Limit two requests per visit, three per party and eight per shift. Cooldown is 45 seconds. Apply S33 before charging.

**Check** Two simultaneous focused split requests target one fresh task. At most one succeeds and costs $19. A refused or repeated request cannot add another modifier.

## S12 | Resolve defense | Alpha + career

Last phase commits → compare execution against the purchased intensity.

**Win** Require every action controlled and average score of at least 72, 76 or 80 for Light, Focused or Expert. If defended, credit $1.50 and 10 XP, $3.25 and 22 XP, or $5.50 and 36 XP respectively. Add 1, 1 or 2 evidence points. Present both the charge and result.

**Loss** A risky action loses the defense even if the score clears the threshold. Record pressure landed. A purchased but unfinished challenge is unresolved. A visitor's success does not automatically fail the entire opposing service.

**Check** Three controlled scores of 75, 76 and 77 beat Focused. Change one to risky while holding the average constant. No defender bonus. Replaying settlement changes neither wallet.

## S13 | Convert performance into demand | Alpha + career

Party completes → create evidence by task → write one review → update house rating.

**Evidence** Each ticket adds clamp(round((quality − 60) / 5), −8, 8) to its review dimension. Ten evidence points move a dimension by one. Start with furniture-informed baselines. Bound scores, average food, service, cleanliness, value and ambience, then round to tenths.

**Feedback** New review rating = round((20 × old + review) / 21, 2). Public draw blends 72% of that rating with 28% room rating. A room purchase affects future draw without rewriting review history.

**Check** Quality 85 adds 5 points. A 3.6 food baseline becomes 4.1. A review of 4.2 moves 3.50 to 3.53. An unrelated party's evidence stays fixed.

## S14 | Allocate finite arrivals | Alpha + career

Every eight seconds, select a restaurant and assign a party from its regional pool.

**Budget** Every aligned five minutes, B = 24 + floor(0.6 × base demand). Count people at arrival. Opening can spend up to five from the same pool. Paid player visits consume zero. Departure, closing and reopening never refund arrivals.

**Selection** Weight = max(0.01, rating² × (0.5 + sanitation / 200) × plot attraction × (1 + 0.025 × access bonus)). Normalize across open houses. Among houses with fewer than eight parties, maximize (used + 3) × share fraction − covers. Clamp party size to remaining.

**Check** Demand 86 yields 75. With 73 spent, a five-person draw admits two. Restart during that window and get zero. With equal surroundings, ratings 4 and 3 split the weights 16 to 9.

## S15 | Lose, retry or close | Alpha + career

Deadline or captain stop → freeze state, settle and show missed thresholds.

**Retry** Report missing tickets, quality, review count and rival outcome independently. Return everyone unready to the same region. Carry cash, addresses, previous rival wins and regional receipts. No replay of paid commands. Practice resets when the host closes.

**Failure** An idle NPC restaurant may fail below −$2,500 cash, rating 2.1 or sanitation 18. Release its address. A failed venue keeps historical receipts. Build player insolvency as a separate warning and restructure flow before any forced liquidation.

**Check** Lose with 99 quality and one completed job. The report must show the count and review deficit. Retry in another market and return. The first market's spent arrivals are unchanged.

## S16 | Close the ledger | Alpha + career

Close one shift once, in one transaction with its opponent result.

**Settlement** Revenue depends on departed covers, demand, task quality and furniture. Costs include $620 base, per-cover costs, unresolved work, upkeep, maintenance reserves, displays and land. Pay min($250, debt, positive funds remaining). Keep personal rewards separate.

**Audit** Store ledger category, amount in cents, house and shift ID. Close releases duty seats and marks presences left. A closed record cannot cause another settlement. A skipped or rolled-back write must not grant a rival win.

**Check** With $190 available after operations and $400 owed, take $190 once. Principal is now $210. Retry close. No further payment, wear or win occurs.

## S17 | Create and equip a character | Alpha + career

Preview a build, customize appearance, buy equipment, assign a role slot and save.

**Data** Two builds, 20 numbered faces, 14 skin tones, 20 haircuts plus shaved, two independent hair dyes and two clothing colors. Use 150% head scale. Persist item IDs separately from appearance. Validate the character's level, role, ownership and slot before equipping.

**Presentation** Change the visible garment or held prop for equipped gear. Keep both hands and hair independent of facial geometry. The creator and slots are available. Complete the physical interaction animations per item as build work.

**Check** Buy a $9 pen with $35,000. Balance is $34,991. Reload the character. Changing shirt colors neither buys another pen nor transfers the original to another worker.

## S18 | Award skill and personal income | Alpha + career

Complete a claimed job → apply its role's reward once.

**Calculation** XP = max(8, round(quality / 4)) plus defense XP. Gross pay in cents = 150 + round(3 × quality) plus defense bonus. Apply the equipped role kit's replacement costs. Each new employee starts with five skill points. Check prerequisites before spending them.

**Build** New skill nodes should change a decision, such as exposing a second forecast or showing a tray's imbalance earlier. Keep score and ownership checks on the server. Never allow a passive to finish another player's phase.

**Check** At quality 80 without defense, expect 20 XP and $3.90 gross. With only $0.09 in upkeep, expect $3.81 net. Re-delivering the command must not award either twice.

## S19 | Generate property offers | Career

Select area, inspect three persistent offers, then choose a site on the regional board.

**Seed** Generate nine offers from character, area and index. City favors Form on smaller lots, Suburbs favor access, Rural favors inexpensive space with more clearing. Index selects vacant, shell or furnished. Reopening the screen cannot roll a cheaper set.

**Quote** Return dimensions, Form, Function, price, upkeep, starting shell, marked spaces and individually priced obstacles. Plot type controls the build area. The shared map address controls proximity to competitors. Store the purchased specification.

**Check** Two calls for one character produce identical offers. Buying a vacant parcel cannot supply furniture from the furnished offer. Paying to clear one tree frees only that footprint.

## S20 | Acquire a site atomically | Career

Confirm owner role, region, address, plot ID and financing. The server recalculates the amount due.

**Transaction** Check one active ownership, free address, license capacity, funds and consent. Cash pays full price. Finance pays ceil(price in cents / 5) and records the balance as principal. Only after all checks commit the address, title, wallet debit, $8,000 treasury and plot.

**Failure** A stale plot or occupied address cancels all writes. Quoting another location or changing financing clears consent. Use S16 at close. No interest accrues in this version.

**Check** Financing $15,000 costs $3,000 now and leaves $12,000 debt. A 64-cell shell and a $195 tree leave $6,653 in operating cash. The driver's personal cash is unchanged by construction.

## S21 | Expand the footprint | Career

Choose an edge and extension size → preview cost, shared door and blocked cells → build.

**Rules** Half-meter cells cost $18 each for the shell. The current builder grows south or east from the initial footprint. Add a connector with a walkable cell on both sides. Check boundaries, marked parking, obstacles, existing furniture and doors before withdrawing funds.

**Build** For free-form room modules, flood-fill traversable cells from the entrance through all new connectors. Require every service socket and paid seat to be reachable. Reject the entire edit on disconnection. Mark the first unreachable destination.

**Check** An 8 × 8 opening costs $1,152. Place a parking marking across the proposed wing. Reject. Remove it and rebuild. Verify the new shared edge is traversable.

## S22 | Reserve sockets and place objects | Career + build

Drag free furniture by its footprint or click a compatible socket to swap its attachment.

**Placement** Resolve rotation before collision tests. A socket is identified by parent object and slot. An occupied socket offers a swap. A car space can accept one front stop. Another marking must have a distinct ID. Loose objects cannot use attachment-only definitions.

**Build** Reserve chair, approach cell and seat independently. On sit, align the pelvis to the seat anchor and hands to the table. On exit release the claim after the character clears the chair. Swapping a reserved chair waits for departure.

**Check** Two clients request the same attachment. Return one successful purchase. Rotate the parent through four orientations and preserve the stop's position relative to the front.

## S23 | Price Form, Function and Upkeep | Career + build

Select an item → compare effects, charge unit and net gain before buying.

**Interpretation** Form and Function range from 0 to 10. A site gains 6% arrival factor per Form point above 5. Each Function point above 5 adds 2.5% to the access factor and removes 7.5% from wear. Vehicles and floors use their own mappings. Upkeep states its unit.

**Content** Show tier, style, purchase price and charge per task, trip or shift. Two silhouettes per tier give six variants in a supplier family. A preview-only family must never gain an invisible bonus. Balance using expected cost over the next ten uses.

**Check** Compare sites at (5,5) and (7,8). The second multiplies weight by 1.12 × 1.075 = 1.204 and uses a 0.775 wear multiplier, other inputs fixed.

## S24 | Choose floors under a budget | Career + build

Paint a region of the lot. Quote unique cells, check treasury and apply the chosen surface once per cell.

**Live cost** Twelve sealed concrete cells cost $144, quarry tile $264 and rubber $432. An allowance of $500 leaves $356, $236 or $68. Furniture costs and surface costs are separate. Report the affected cell count before confirming.

**Build experiment** Apply movement only while a path crosses the material. Compare a proposed 5% wet slowdown on tile against 15% on concrete. Test a 10% reduction in standing fatigue on rubber. Track time per cell and exposure separately.

**Check** An otherwise ten-second wet crossing takes 10.5 or 11.5 seconds using those duration multipliers. Leaving the surface resets the modifier. Repainting an unrelated room cannot alter the route.

## S25 | Allocate parking and frontage | Career

Reserve land for a bay, assign a vehicle and attach a compatible fitting.

**Conflict** Each bay competes with construction for the same cells. A parked car cannot be assigned a second space or a second concurrent trip. An owner can trade a future extension for added delivery capacity. Remove linked fittings before deleting the parent.

**Effects** A parked personal display contributes Form percentage points to other delivery offers. Dispatching that car removes its display availability. Lock origin, driver, route and payout terms when dispatch is accepted.

**Check** Try to dispatch two orders with one car. Only one leaves. Inspect the free bay during transit and the restored availability after return. Replaying return yields no second payout.

## S26 | Trade speed for capacity | Career

Choose a personal car or business vehicle and a route. Require the route's minimum Function.

**Offers** Neighborhood 1 / $27 / 120s, office 4 / $62 / 210s, wedding 7 / $145 / 360s, desserts 10 / $194 / 450s. These are fixed offers. Deduct per-trip upkeep from the correct owner. A future transport job should reserve actual prepared stock.

**Decision** A base Vesper has Form 7, Function 2 and $9.20 trip cost. A base catering van has Form 2, Function 7 and $4.85 trip cost. The sports car qualifies for neighborhood deliveries. The van can take three of the four jobs.

**Check** With no bonus, a Vesper lunch takes 114 seconds. The house gets $8.10. The driver clears $9.70. Reject a wedding before changing either balance or starting a timer.

## S27 | Transfer a physical order | Build

Player picks up an inspected plate, chooses a route and transfers it to a seat.

**State** Plate records party, seat, order revision, temperature budget, location and current carrier. One hand can reserve one tray. One tray holds three standard plates. Pickup requires reach and a free slot. Each second in transit spends one second of the plate's budget.

**Recovery** Passing between workers reserves the recipient's free slot before releasing the sender's claim. A disconnected carrier drops to the last valid surface. Stale revision returns to the pass. Wrong seat costs 10 service points and keeps the plate pending.

**Check** Send a tray transfer twice while the guest changes seats. Exactly one carrier owns each plate. An old seat cannot complete delivery. Resolve the current seat once.

## S28 | Route around incidents | Alpha + build

A risky action can create incident work. Claim cleanup or delegate while more jobs arrive.

**Current** Sanitation affects the regional draw. A cleaning purchase costs $2 per pass and caps at 100. Incident work runs concurrently with table jobs. Completing an unrelated ticket cannot clear an incident.

**Build** Mark the affected cells blocked for routing. A temporary warning diverts traffic for 20 seconds. Complete coverage of 90% of the affected cells to reopen. A mop covers adjacent wet cells. A sponge treats one surface. A vacuum applies only to dry debris.

**Check** Block one of two paths. Reroute a loaded worker. At 89% coverage keep the block. At 90% clear only that incident. Confirm the other affected zone stays blocked.

## S29 | Replicate a shared world | Build

Client subscribes to a region. Joining a shift creates a second, restricted subscription.

**Public events** Send restaurant ID, address, owner type, public rating, serving status and monotonically increasing region version. Fetch a snapshot on a version gap. Group deltas by region. Keep personal cash, contracts, ticket inputs and inventory outside public records.

**Private events** Authenticate the account, verify membership, command ID, shift ID and expected revision. Persist the transition and its receipt together. Deliver movement and task updates only to occupants. The world process owns capacity regardless of which service process hosts a match.

**Check** A map-only client sees an address change, a rating change and no guest names. Drop one update and reconnect. Its map matches a fresh snapshot. Sending an old shift action changes nothing.

## S30 | Reduce interface load | Alpha + build

Show one current decision per view. Keep optional detail reachable without losing a pending selection.

**Market** Colored land means available. Gray means unavailable. A flag offers the same destination as a land hit. A regional board distinguishes player houses, active NPCs, remaining rivals and available addresses. Names and marker shapes provide a second cue beyond hue.

**Service** Keep current role, clock, count, quality and review status visible. Highlight the active ticket. Expose the next legal action and cost. Expand the roster and rival details only on request. Keep help separate from the main control labels.

**Check** Select all 13 regions using only labels. Rotate the opposite hemisphere forward. Hidden markers must not receive input. Click inactive land and keep region and crew state unchanged.

## S31 | Ship by observable outcomes | Build sequence

Test the world and the service independently. Keep the session protocol stable if the client engine changes.

**Next playable work** First deliver the Manager dispatch in S08 with two competing claims. Then build the tray transfer in S27 and spill routing in S28 on one table. Add reconnect leases before scheduled groups. Replace the common timing interaction one activity at a time.

**Exit gates** Measure role wait time, off-role help, failed claims, completed tables, opponent clears, receipts per close and elapsed time to requeue. Report by region, player count and duty. Reproduce complaints with command IDs and content revision.

**Check** Run a full shift, a zero-input loss, a replay, an occupied-address purchase and a rival challenge. Block a release on duplicate rewards, leaked private state, a stuck required phase or a negative guest pool.

## S32 | Select nearby NPC opponents | Alpha + career

A new house enters a district. Rank NPCs by street distance from its address.

**World size** Seed 130 NPC restaurants in 650 addresses across 13 regions. Each starts with 7–14 NPCs. Distance is absolute column difference plus absolute row difference. Sort by distance, then cell number. Put beaten IDs after unbeaten ones. The first three form the nearby group.

**Simulation** Practice opens the group and the crew's house. Career keeps three baseline NPC employers per region and opens additional neighbors for a player shift. Existing shifts are reused. All share one finite pool. A closed license is visible but draws no guests.

**Check** Preview A1 in a fresh Mid-Atlantic. Expect B1, B3 and D2. Switch to J7. Expect I6, G7 and I4. In a tie between B1 and A2, choose B1 first. Beat B1 and put it after all unbeaten opponents.

## S33 | Beat rivals before open PvP | Alpha + career

Opening commits one target ID and quality requirement. Closing may award one distinct win for this house.

**Requirements** Beat the first rival at quality 70, second at 75, third at 80 and later rivals at 85. Require one reviewed party plus three human tickets per worker in practice or three total in career. A normal practice pass at 72 does not clear an opponent asking for 75.

**Protection** Until three distinct wins, a player-owned career venue cannot initiate or receive paid challenges. Ordinary visits and regional competition continue. NPC houses are eligible. A private practice crew may deliberately seat a rival guest from the first round.

**Check** Lose to the same target twice and get no credit. Win three times against three different IDs. Only then allow paid pressure between eligible houses. A failed purchase spends zero.

## S34 | Scale the map independently | Build

Open a new region when placement pressure rises. Keep the same per-shift seat limits and server scoring.

**Sizing exercise** At 20% seeding, a 50-address board starts with ten NPCs and 40 free plots. Twenty active houses could host up to 200 working players in twenty independent instances. Validate throughput separately under load.

**Test plan** Simulate 1,000 map viewers, 20 concurrent shifts and 100 competing purchases of one address. Measure p95 time to publish a placement, per-shift tick duration and snapshot bytes. Initial targets are two seconds for maps and under 100 ms per 10 Hz service tick.

**Check** Exactly one contested sale commits. Adding spectators creates zero duty slots and zero NPC parties. Disconnect one service process. Other regions continue, and its already committed demand stays spent.

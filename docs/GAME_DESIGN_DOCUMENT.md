# Rush & Revenue Online · Gameplay implementation guide

**Document version 5.1** · [The regional campaign](design/CAMPAIGN.md) · [Rules S01–S34](design/SERVICE.md) · [47 acceptance cases for 89 activities](design/DRILLS.md) · [Printable, linked edition](../output/pdf/RRO-Game-Design.pdf) · [Run the builds](OPERATIONS.md) · [Repeat orders and perception](ACTIVITIES.md#notice-a-table-and-take-a-repeat-order)

**Rush & Revenue is a team war game disguised as a restaurant simulator.** The restaurant is your camp. The district is contested ground. The crew fights over addresses, skilled labor and a finite crowd of customers. A competitor can hurt your prospects simply by serving that crowd better. A player who takes a guest seat at a rival can also force a specific decision under pressure.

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

**Scout before committing.** From **World**, choose a region, then **Explore** or **District map**. Select a building to compare rating, sanitation, guest draw and arrivals against the district's remaining diners. A green light marks a serving venue. A teal flag marks a player property. The district refreshes every 15 seconds while browsing. Branch from a storefront into employment, a clock-in, property management or a visit. Select a vacant home site to quote a property. A preview spends no money and reserves no seat.

**Read the opposition.** Each building's **Staff** list shows names, jobs and player or NPC status. A player house lists the owner and active hires. An NPC house has stable generated employees based on its concept and floor area. Hiring a player fills a matching NPC job when possible. Quitting restores the original entry if the post is vacant. A Cook clocked in as a Server still appears as a Cook on the map. The shift controls live coverage. See [district tests](../tests/region-roster.test.mjs).

## 2. Make the decisions measurable

| Decision | Input and tradeoff | Observable outcome |
| --- | --- | --- |
| Train for a duty | Start with one of three presets for that duty. Adjust the five stat points, then choose one skill from any duty. | Five weighted stats contribute to each step score. Learned perks give specific benefits. The strongest investment names the class. All seats stay open to the player. |
| Spend personal cash | Compare the first car, gear, casual clothes and bag bonuses against the money needed for a property deposit. | A purchase changes cash and the monthly bill. Equipping an item, wearing a garment or packing an accessory changes which actions benefit. |
| Choose a district | Compare demand, expenses, free sites, rival staff and the diners still available. | Select a building for its public record. A property quote previews nearby NPC opponents. Purchase binds one unique address. |
| Work or own | An employee invests in equipment. An owner commits personal money and can finance a property. | An employee keeps personal assets on job change. The owner controls the house treasury and debt. |
| Pick a seat | Reserve Host / Busser ×2, Server ×2, Cook ×2, Chef ×1, Dishwasher ×1, Manager ×1 or Owner ×1. | The server rejects excess reservations. Vacant duties get NPC support. |
| Choose a ticket | Preview a table, house or cleanup job. Select Start activity or Start cover to take it. | Ignoring the offer leaves the worker free. NPCs can progress parties. Only human completions count toward the team's job quota. |
| Resolve a step | Choose Controlled or Risky, then make a selection, follow an ordered sequence or release a hold on target. | The server checks the claim and input, scores the step and may create incident work. A miss still advances the ticket. |
| Hand off a job | Select Return ticket or press Esc. A coworker may have trained the specific skill needed. | Committed steps stay scored and the deadline keeps running. The finisher earns the ticket's pay and XP. |
| Cover the wash station | Show cleanup, then choose dishes, trash, a spill or maintenance. Leave someone on the grill or move a worker to help. | Clearing a backlog can restore up to 18 points to Cook and Chef actions. Better cleanup scores clear larger dish and trash batches. |
| Close or stay | Read the running cost and remaining work. Finish a load or clock out. | The house pays $2 per minute plus $1 per employee minute after last call. Once everyone leaves, relief needs 36 seconds per remaining batch, up to three minutes. |
| Attack or defend | A visiting rival spends personal money to raise difficulty. The crew can prioritize the affected party. | The paid request can land or be defended. The visitor cannot write a rating. |
| Reinvest or recover | Spend on attraction, throughput or cheaper upkeep. Failure costs a shift and can weaken the business. | Settlement changes balances and reviews. Future guest allocation uses current performance and installed assets. |

### Test a station before clocking in

From **Skills**, select a role and choose **Practice**. Pick one station to try a single step with the character's current assistance. **Try again** requests another sample. The result shows the step's score modifier. A trial consumes no shift seat, pays no wages and grants no XP or skill points. A player can try all 17 games by switching roles.

| Team position | Decisions in play |
| --- | --- |
| Host / Busser | Fit a party at the smallest suitable table. Clear place settings in the displayed order. |
| Server | Match a menu item to a request, load a tray in order or release a pour at the fill line. |
| Cook | Follow a recipe or stop a sear at the requested doneness. |
| Chef | Spot the one wrong plate among three or use the same recipe game as Cook. |
| Dishwasher | Scrub or mop in order against a clock, match the incoming dish to a rack, sort discarded items or select the missing washer part. |
| Manager | Send the right role to a call or rank the three most urgent stations. |
| Business | Recalculate an invoice or maximize seats while protecting payroll. |

**Live control rule.** A shift opens with an empty selection. A queue update must never choose, claim or launch a ticket. Selecting an offer previews it. Only **Start activity** or **Start cover** takes new work into play. **Resume** reopens a held claim. Career has no Space shortcut. Use three separately scored steps of the same game. Show the table and next station on a party handoff. Return to the floor with no selected ticket on completion or release. See [the handoff test and game list](CAREER.md#play-or-return-a-ticket).

### Balance principle for Career

An equal loss hurts three times as much as a gain helps. The house rating moves 15% of the gap to a lower review or 5% toward a higher one. A visitor can choose how hard a request will be and how much to spend. The game alone calculates the review. Use [the recovery analysis](design/SERVICE_RECOVERY.md) to reproduce the timing and loss thresholds and [the ledger rules](CAREER.md#choose-which-order-to-save) to check financial impact.

The owner and on-duty Chef decide what new tables can order. Test a house-only menu against a tasting menu with doubles. In the first case, one ordinary plate can feed the pass. In the second, a double sends two parallel tasks to Cook. Inspect only after both finish. Each completed tasting plate costs $20. Each clean, on-time plate with quality 70 or more earns $25 if the table leaves normally. A double earns $10 net if both pass, loses $15 if one fails and loses $40 if both fail. These amounts cover the two add-ons before the regular check and operating expenses.

A Manager can act once before departure. Show the current loss, the predicted change and the restaurant debit together. Refuse a second offer. Even the strongest remedy cannot get back more than half the lost evidence in the affected dimension. It cannot restore the missed sale. Keep positive and negative cases in [guest experience](../tests/guest-experience.test.mjs), [recovery](../tests/service-recovery.test.mjs), [menu](../tests/menu.test.mjs) and [settlement tests](../tests/settlement.test.mjs).

### Which routines become gameplay?

Use the [restaurant flow study](design/RESTAURANT_FLOW.md) for operating sources and handoff tests. For a new ticket, identify two reasonable choices, the teammate affected and the existing result that changes. If everyone would always choose the same answer, automate it. These are proposed experiments in playtest order.

| Order | Moment and decision | Existing result to watch | Leave in the background |
| --- | --- | --- | --- |
| 1 | A plate comes back wrong. Chef can request a correction while the Server handles another table, or call a free Cook to recover this order first. Use the same dish and seat throughout. | The next pickup, time left on each table and the two food reviews. Only one corrected plate can earn credit. | Transcribing order slips, moving duplicates and confirming every handoff. |
| 2 | Two tables want the same runner. Manager can flag the older tray or the newer paid rival request. A teammate decides whether to cover. | Which job goes late, whether the defense succeeds and what the review records. Only the original ticket grants XP. | Repeated alerts, individual confirmations and mandatory reassignment. |
| 3 | A delivery is short at opening. Business can reserve the available stock for the first order or let Cook change prep order while the discrepancy is checked. | First pickup time, the invoice difference and the cost of a replacement if the owner authorizes one. | Signing matching invoices, scanning every carton and a separate supply meter. |
| 4 | A player has a personal car and an unclaimed delivery. Dispatch them now or protect an overloaded station and leave the trip for later. | Trip proceeds minus upkeep versus late work, reviews and the demand window. Use the existing car and station coverage. | A new driving skill and a travel prompt for every pickup. |
| 5 | The last Server can finish a spill while Dish washes, help with a second rack or leave immediately. The choices already work in Career. Test a receipt explaining the most expensive delay. | Compare actual facility time, employee time and the remaining relief charge. Show one reason for the difference. | A closing checklist, an attendance score and rewards for standing idle. |

Run the same opening twice with the same parties, equipment and deadlines. Change just the crew decision in the row. Keep the experiment if the better choice depends on the actual queue and a player can explain the outcome from the ticket and receipt. Retire the extra prompt if the winning move never changes.

### Shift rewards and the account economy

One scored step qualifies a worker for a [guaranteed shop discount](CAREER.md#shift-loot). Every completed hour grants a separate chance to buy an Epic or Legendary item. Every other hourly roll is a discounted Rare item. At 98 points, a crew member gets 13% Epic, 3% Legendary and 84% Rare. Two hours yield two independent rolls and a guaranteed discount. Reconnecting cannot reroll them.

Servers compete for completed tables. The server who handled the most service steps earns the tip, with quality and then earlier service breaking ties. Every whole dollar of tips adds one point up to 100. Other duties use average step quality. A worker can buy a spare but pays its upkeep without a second stat bonus. The off-clock [world shop](CAREER.md#regular-and-world-shops) offers one limited edition per day. Five accounts racing for three units should produce exactly three receipts. The regular shop stays open off the clock.

## 3. Trace one session end to end

During service use the [one-second command protocol](ARCHITECTURE.md#realtime-contract). Walk and play locally. Show a [pending action](../artwork/review/career-network.png) until the tick resolves. If two cooks want the last burner, the earlier valid start wins even when the packets arrive in reverse order. Test this separately from equipment capacity.

1. **Create five characters.** Each player’s account starts with $10,000. Additional workers share that balance. Draft an individual look with basic casual clothes and any of 24 free hairstyles. The creator has no shop. Ask what work the player wants to do before showing stats.
2. **Draft a build.** Pick a duty, then review the two primary stats on each of its three presets. Every stat starts at 5. The preset puts three points into its first stat and two into the second. On **Stats**, move any of the five points. A Dishwasher with Stamina 8 and Organization 7 sees a score of 80 become 87 before gear. On **Skills**, the preset’s passive starts selected. Choose Deep Scrub to move the one point and extend scrubbing from 5.6 to 6.0 seconds. **Other roles** offers four choices per duty. Keep the draft local until checkout. See [all 21 presets](CAREER.md#draft-a-starting-build) and [duty weights](CAREER.md#stat-weights-by-duty).
3. **Choose a commute and equipment.** Walk for free or consider six offers. Each Form or Function point adds 1% to personal XP for the first shift hour. A Switchback costs $4,500 and leaves $5,500. A Riviera costs $5,500 and leaves $4,500. Compare the monthly bill and available routes. The shop opens on the strongest trained duty. Gear is optional. Confirm the character and all purchases together on Starting gear. A prospective owner needs cash for a deposit. See [car prices and equipment effects](CAREER.md#choose-a-car-and-gear).
4. **Group up and place.** The leader creates a crew and four players enter the code. The owner chooses a property in Mid-Atlantic. Base demand 86 yields 75 guests per five minutes before seasonal adjustments. The district starts with 14 NPC restaurants and 56 free addresses. A1 maps to 0, J7 to 69. Compare nearby NPCs by Manhattan distance and break ties by cell number.
5. **Open.** Test the owner on Cook and a friend on Business. The crew picks three more roles. Start one hour. All five players clock in. NPCs cover five seats. Have the Cook preview a grill ticket and wait for a refresh. No score or claim should appear. Start it and release the sear inside the target window. Repeat for the two new targets.
6. **Test equipment on a ticket.** Shop gear adds +8, +10, +13 or +16 gear rating for one stat. Purple and orange limited editions grant +22 or +30. Try a Server with Memory 6 and Stamina 9. A basic pen moves the step bonus from +3 to +4. Memory stays at 6. An equipped tool applies on every matching action. A queued consumable applies to the next matching action. Worn clothing and accessories in the 4 × 3 bag add conditional score bonuses. Store the towel and confirm that house tasks lose its +3.
7. **Specialize.** Complete five drink orders for 100 Drinks XP. Spend the resulting Drinks skill point on one of the two first specializations. A deferred drink earns no XP. A completed Floater upgrade for three diners adds $12 at departure. [All seven ability pairs and exact formulas](CAREER.md#working-abilities) are live.
8. **Close.** Finish a reviewed party before last call. Unfinished tables leave without paying. Only cleanup stays available. Check the live overtime cost and clock out when finished. Compare the exit summary with [the closing test](CAREER.md#clear-the-kitchen-and-clock-out).
9. **Resolve.** Complete at least three human jobs, meet quality and finish a reviewed party. Win against three different opponents at 70, 75 and 80 to unlock paid challenges. Later targets require 85. Ordinary visits and competition for customers begin immediately.
10. **Return.** Closed dates cost fixed upkeep. Unstaffed open dates run an NPC hour. Catch up missed dates in order. Settle each player's monthly upkeep from their wallet. Twelve consecutive month-ends with a nonpositive treasury release the plot. Each failed owner run adds one percentage point to loan APR. See [owner rules](CAREER.md#owner-calendar-and-scarce-plots).

## 4. Assign a feature by contract

| Assignment | Read | Change and verify |
| --- | --- | --- |
| Camp and rival visit | [C01–C04](design/CAMPAIGN.md), S02, S11–14, S33 | [Visit and ticket validation](../apps/server/src/live-service.ts), [challenge terms](../apps/server/src/rivalry.ts), [regional budget](../apps/server/src/market.ts). Replay the same visit twice with different defender choices. |
| World, regional draw and placements | S01, S03–04, S13–14, S19–20, S29, S32–34 | [World seed](../packages/game-data/core/world.json), [addresses and wins](../apps/server/src/opponents.ts), [market](../apps/server/src/market.ts), [staff](../apps/server/src/staff.ts), [placement tests](../tests/opponents.test.mjs) |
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
2. **Party handoff and routing, S27–28.** Lock a party's order, prepare it and release the tray. Carry the same party and order through the chain. Keep each ticket's ID stable across its three steps. Block one route with a spill. Reject a second pickup. Include NPC takeover and a reviewed guest at the end.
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

Check the title, guided creator, thumbnail selection, reactions, locks, undo and review. Continue through role, preset, stats, skills, first car, equipment and crew. Resume after every committed step and check the personal balance. Then exercise building selection, roster updates on hiring and quitting, property purchase, calendar and ready check. Compare a practice result with a live ticket. Verify that only the latter pays and that a returned ticket retains the first score. The server checks simulate a year away and connect five players using HTTP and WebSockets. Record the failing command, IDs, expected state and actual result for a regression.

Edit [CAMPAIGN.md](design/CAMPAIGN.md), [SERVICE.md](design/SERVICE.md) and [DRILLS.md](design/DRILLS.md) and run `npm run build:server` before regenerating the PDF with `python tools/design/book.py` (ReportLab and the Calibri and Georgia TrueType families, located using `RRO_BOOK_FONTS` or the Windows font directory). Use stable activity IDs. For a proposed activity specify the player's input, time or resource limit, state transition, failure outcome and a reproducible check. Keep tuning constants in one authoritative rule and test both sides of each threshold.

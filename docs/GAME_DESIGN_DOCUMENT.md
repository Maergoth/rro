# Rush & Revenue Online · Gameplay implementation guide

**Document version 4.0** · [The regional campaign](design/CAMPAIGN.md) · [Rules S01–S34](design/SERVICE.md) · [47 acceptance cases for 89 activities](design/DRILLS.md) · [Printable, linked edition](../output/pdf/RRO-Game-Design.pdf) · [Run the builds](OPERATIONS.md)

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

Use [Career](CAREER.md) for current formulas, commands and worked cases. **Build** identifies proposed rules. The input exercises in the drills specify planned minigames. The current client uses shared timing controls.

## 1. Define the simulation boundary first

| Scope | Authoritative key | Shared state | Writes |
| --- | --- | --- | --- |
| World | country, region | Market availability, address capacity and public placements | Enable a market or reconcile a seed |
| Region | region, five-minute wave | Unspent arrivals, restaurant draw, occupied cells | Reserve an address, spend covers or release a failed house |
| Restaurant | restaurant ID | Rating, plot, assets, treasury, debt, employment and distinct rival wins | Found, staff, build, equip, settle or close |
| Shift | shift ID | Role seats, party phases, incidents, timers and task claims | Reserve, claim, act, review and settle |
| Player | authenticated character | Appearance, equipment, skills, cash and job | Customize, accept work, play a duty or pay for a challenge |

A new world has **130 NPC restaurants across 650 addresses** at **20% initial occupancy** in six countries and 13 regions. Every shift has **10 working seats** across seven roles. Each shift also permits two visiting players. Opening another restaurant creates another independent service instance. Viewing the map consumes no seats. An address does not change when a shift closes.

**Current delivery.** Play.cmd starts one Career world. SQLite owns placements and individual shift streams carry live work. Visible district boards refresh every eight seconds. A crew code links up to ten friends on one server. Internet matchmaking, hosted instances and regional push subscriptions remain build work.

## 2. Make the decisions measurable

| Decision | Input and tradeoff | Observable outcome |
| --- | --- | --- |
| Choose a district | Compare demand, expenses, licenses and rivals. A high-demand market may have more mouths competing for the same crowd. | The map previews active sites and three nearby NPCs. Owner purchase binds a unique address. |
| Work or own | An employee invests in equipment. An owner commits personal money and can finance a property. | An employee keeps personal assets on job change. The owner controls the house treasury and debt. |
| Pick a seat | Reserve Host / Busser ×2, Server ×2, Cook ×2, Chef ×1, Dishwasher ×1, Manager ×1 or Owner ×1. | The server rejects excess reservations. Vacant duties get NPC support. |
| Choose a job | A party ticket advances a review. A maintenance ticket can reduce pressure. The clock runs during both. | NPCs can progress parties. Only human completions count toward the team's job quota. |
| Resolve a step | Claim and press the timed action, or take the listed risk action. | The server judges timing and phase order, records the score and may create incident work. |
| Attack or defend | A visiting rival spends personal money to raise difficulty. The crew can prioritize the affected party. | The paid request can land or be defended. The visitor cannot write a rating. |
| Reinvest or recover | Spend on attraction, throughput or cheaper upkeep. Failure costs a shift and can weaken the business. | Settlement changes balances and reviews. Future guest allocation uses current performance and installed assets. |

## 3. Trace one session end to end

1. **Create five characters.** Save individual looks and starter builds. One leader creates a crew. Four friends enter the code. Each starts with $35,000 and chooses two strengths and five skill points.
2. **Place.** The owner chooses a property in Mid-Atlantic. Base demand 86 yields 75 guests per five minutes before seasonal adjustments. The district starts with 14 NPC restaurants and 56 free addresses. A1 maps to 0, J7 to 69. Compare the nearest NPCs by Manhattan distance and break ties by cell number.
3. **Open.** Test the owner on Cook and a friend on Business. The crew picks three more roles. Start one hour. All five players clock in. Five seats use NPC coverage. Each person earns their own wages and trains through the tasks they perform.
4. **Specialize.** Complete five drink orders to earn 100 Drinks XP. Buy one of the two first specializations. A deferred drink cannot count as another completed order. A completed Floater upgrade for three diners adds $12 at departure. [All seven ability pairs and exact formulas](CAREER.md#working-abilities) are live.
5. **Resolve.** Complete at least three human jobs, meet quality and finish a reviewed party. Win against three different opponents at 70, 75 and 80 to unlock paid challenges. Later targets require 85. Ordinary visits and competition for customers begin immediately.
6. **Return.** Closed dates cost fixed upkeep. Unstaffed open dates run an NPC hour. Catch up missed dates in order. An uninterrupted twelve broke month-ends releases the plot. Each failed owner run adds one point to loan APR. See [owner rules](CAREER.md#owner-calendar-and-scarce-plots).

## 4. Assign a feature by contract

| Assignment | Read | Change and verify |
| --- | --- | --- |
| Camp and rival visit | [C01–C04](design/CAMPAIGN.md), S02, S11–14, S33 | [Visit and ticket validation](../apps/server/src/live-service.ts), [challenge terms](../apps/server/src/rivalry.ts), [regional budget](../apps/server/src/market.ts). Replay the same visit twice with different defender choices. |
| World, regional draw and placements | S01, S03, S13–14, S19–20, S29, S32–34 | [World seed](../packages/game-data/core/world.json), [addresses and wins](../apps/server/src/opponents.ts), [market](../apps/server/src/market.ts), [placement tests](../tests/opponents.test.mjs) |
| Ready check, seats, attendance and NPC relief | S04–08 | [Rehearsal state](../apps/server/src/rehearsal.ts), [service](../apps/server/src/live-service.ts), [lobby tests](../tests/rehearsal.test.mjs) |
| Tickets, role controls, PvP and incidents | S09–12, S27–28 and the matching [activity cases](design/DRILLS.md) | Send an action for a specific claim and phase. Check the score, downstream job, timeout, duplicate input and final review. |
| Failure, progression, pay and customization | S15–18 | Keep personal and house ledgers separate. Retry a close and verify a single payment. Change attire and job, then reload the character. |
| Property, equipment, placement and transport | S19–26 | [Layout service](../apps/server/src/layout-service.ts), [parking](../apps/server/src/parking.ts), [property tests](../tests/property-market.test.mjs) |
| Client flow or replacement renderer | S01, S03, S10, S29–31 | [Globe](../apps/client-godot/scripts/world_globe.gd), [district](../apps/client-godot/scripts/district.gd), [crew](../apps/client-godot/scripts/team_room.gd). Reproduce selection, rejection and recovery with the same server. |

## 5. Next playable work

Start with the [contested demand display and two-crew comparison in C04](design/CAMPAIGN.md#c04--build-the-next-campaign-decisions--build). Use the same recorded shift to compare time spent defending the camp with time spent away. A map trip with time in transit is a proposed experiment. Today a qualifying visitor joins a guest seat immediately.

Career shares one three-step timing mechanic across activities. For the station work, build the following slices in order and retain the timing control for activities awaiting their own inputs.

1. **Manager dispatch, S08.** Select an idle NPC and an unclaimed ticket. Show the travel delay, lost coverage and cooldown before commit. Recheck the claim and the last Host seat at commit. Run M01 with a human attempting to claim the reserved job during travel.
2. **Party handoff and routing, S27–28.** Lock a party's order, prepare it and release the tray. Carry the same party and ticket IDs through every step. Block one route with a spill. Reject a second pickup. Include NPC takeover and a reviewed guest at the end.
3. **Recurring crew, S05–07.** Confirm an invitation for a specific seat and shift revision. Race two substitutes for one seat. Reconnect mid-ticket and verify one owner, one receipt and one payout.
4. **Shared map delivery, S29 and S34.** Publish address changes with a region version. Test a missing update and a contested purchase. Load-test many map observers and small independent shifts separately. Publish measured limits before opening remote play.

## 6. Verify a change

Run `npm ci` once with Node 24+, then `npm run verify` and `npm run smoke:server`. Set `GODOT` to Godot 4.4.1, import the client and run the relevant checks from the repository root.

```sh
node tools/three/stage.mjs
godot --headless --path apps/client-godot --import
node --test tests/career.test.mjs tests/crew-mastery.test.mjs
node tools/three/career.mjs --test --render
```

The Godot check exercises the title, guided creator, thumbnail selection, reactions, locks, undo, shop, review, skill screen, crew, map, purchase, calendar, ready check, live ticket and payout. The server checks simulate a year away and connect five players using HTTP and WebSockets. Record the failing command, IDs, expected state and actual result for a regression.

Edit [CAMPAIGN.md](design/CAMPAIGN.md), [SERVICE.md](design/SERVICE.md) and [DRILLS.md](design/DRILLS.md) before regenerating the PDF with `python tools/design/book.py` (ReportLab and the Calibri and Georgia TrueType families, located using `RRO_BOOK_FONTS` or the Windows font directory). Use stable activity IDs. For a proposed activity specify the player's input, time or resource limit, state transition, failure outcome and a reproducible check. Keep tuning constants in one authoritative rule and test both sides of each threshold.

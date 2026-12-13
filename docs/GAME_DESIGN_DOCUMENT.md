# Rush & Revenue Online · Gameplay implementation guide

**Document version 3.0** · [Rules S01–S34](design/SERVICE.md) · [47 acceptance cases for 89 activities](design/DRILLS.md) · [Printable, linked edition](../output/pdf/RRO-Game-Design.pdf) · [Run the builds](OPERATIONS.md)

The game combines a persistent placement contest with small cooperative shifts. The MMO layer is the shared map. Each crew makes two linked decisions. Where should we compete for a limited supply of customers? Which task should each player commit to before a deadline? Both decisions must change the next shift's starting conditions.

Use this page to assign work. Use the linked contracts for formulas, edge cases and expected outputs. **Alpha** denotes the disposable local Dinner Rush game. **Career** denotes the persistent server. **Build** denotes a proposed rule. A target minigame next to a working activity ID is still a proposal until its controls and acceptance case pass. The rules below apply to any replacement client.

## 1. Define the simulation boundary first

| Scope | Authoritative key | Shared state | Writes |
| --- | --- | --- | --- |
| World | country, region | Market availability, address capacity and public placements | Enable a market or reconcile a seed |
| Region | region, five-minute wave | Unspent arrivals, restaurant draw, occupied cells | Reserve an address, spend covers or release a failed house |
| Restaurant | restaurant ID | Rating, plot, assets, treasury, debt, employment and distinct rival wins | Found, staff, build, equip, settle or close |
| Shift | shift ID | Role seats, party phases, incidents, timers and task claims | Reserve, claim, act, review and settle |
| Player | authenticated character | Appearance, equipment, skills, cash and job | Customize, accept work, play a duty or pay for a challenge |

A new world has **130 NPC restaurants across 650 addresses** at **20% initial occupancy** in six countries and 13 regions. Every shift has **10 working seats** across seven roles. Each shift also permits two visiting players. Opening another restaurant creates another independent service instance. Viewing the map consumes no seats. An address does not change when a shift closes.

**Current delivery.** The persistent server uses a single SQLite world, public map snapshots and individual shift streams. Visible career district boards refresh every eight seconds. Dinner Rush and Try ownership each use their own temporary database. They cannot place a restaurant on someone else's server. Internet matchmaking, private hosted instances and regional push subscriptions are build work under S29 and S34.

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

1. **Preview.** Choose the USA and Mid-Atlantic. Demand 86 yields `24 + floor(0.6 × 86) = 75` arrivals per five real minutes. A new district contains 14 NPCs and 56 free addresses. Gray land cannot change the selection.
2. **Place.** In practice the captain can click a vacant address until that region’s first shift. Changing it resets readiness. On a fresh board A1 is cell 0. The nearest three NPC addresses are B1, B3 and D2. Choosing J7 instead gives I6, G7 and I4. Use Manhattan distance, then numeric cell order. The first unbeaten NPC is the target. A plot controls the buildable land inside that address.
3. **Start.** Two workers ready up. Freeze the target and job requirement at opening. The rehearsal starts a 180-second timer and opens the three neighbors. The persistent game also keeps three NPC employers per region available. Reuse an open shift for an overlapping neighbor.
4. **Play.** The two workers finish six tickets at a mean quality of 72. At least one party receives a review. A team split of five and one is valid. One NPC-only job substituted for a human completion drops the count to five and fails the attempt.
5. **Resolve.** The round passes at 70. The crew earns its first win against the local NPC. Repeating at 72 passes the next round but misses the second NPC's 75 requirement. That target remains. A win is a permanent mark for this house in its world. Its opponent keeps the address.
6. **Unlock.** The third different win at 80 opens career paid challenges in both directions. Further targets require 85. Ordinary visits and competition for arrivals work from the first day. A private rehearsal can explicitly seat a rival from the start.
7. **Retry.** Settlement runs once. Changing role and trying again keeps the prior wave's arrivals spent. A fresh wave replenishes the guest pool. Closing the rehearsal host discards its world. A persistent career restart reloads the existing addresses and wins.

## 4. Assign a feature by contract

| Assignment | Read | Change and verify |
| --- | --- | --- |
| World, regional draw and placements | S01, S03, S13–14, S19–20, S29, S32–34 | [World seed](../packages/game-data/core/world.json), [addresses and wins](../apps/server/src/opponents.ts), [market](../apps/server/src/market.ts), [placement tests](../tests/opponents.test.mjs) |
| Ready check, seats, attendance and NPC relief | S04–08 | [Rehearsal state](../apps/server/src/rehearsal.ts), [service](../apps/server/src/live-service.ts), [lobby tests](../tests/rehearsal.test.mjs) |
| Tickets, role controls, PvP and incidents | S09–12, S27–28 and the matching [activity cases](design/DRILLS.md) | Send an action for a specific claim and phase. Check the score, downstream job, timeout, duplicate input and final review. |
| Failure, progression, pay and customization | S15–18 | Keep personal and house ledgers separate. Retry a close and verify a single payment. Change attire and job, then reload the character. |
| Property, equipment, placement and transport | S19–26 | [Layout service](../apps/server/src/layout-service.ts), [parking](../apps/server/src/parking.ts), [property tests](../tests/property-market.test.mjs) |
| Client flow or replacement renderer | S01, S03, S10, S29–31 | [Globe](../apps/client-godot/scripts/world_globe.gd), [district](../apps/client-godot/scripts/district.gd), [lobby](../tools/three/alpha.gd). Reproduce selection, rejection and recovery with the same server. |

## 5. Next playable work

The current alpha shares one three-step timing mechanic across activities. Build these slices in order and retain the timing control for activities awaiting their own inputs.

1. **Manager dispatch, S08.** Select an idle NPC and an unclaimed ticket. Show the travel delay, lost coverage and cooldown before commit. Recheck the claim and the last Host seat at commit. Run M01 with a human attempting to claim the reserved job during travel.
2. **Party handoff and routing, S27–28.** Lock a party's order, prepare it and release the tray. Carry the same party and ticket IDs through every step. Block one route with a spill. Reject a second pickup. Include NPC takeover and a reviewed guest at the end.
3. **Recurring crew, S05–07.** Confirm an invitation for a specific seat and shift revision. Race two substitutes for one seat. Reconnect mid-ticket and verify one owner, one receipt and one payout.
4. **Shared map delivery, S29 and S34.** Publish address changes with a region version. Test a missing update and a contested purchase. Load-test many map observers and small independent shifts separately. Publish measured limits before opening remote play.

## 6. Verify a change

Run `npm ci` once with Node 24+, then `npm run verify` and `npm run smoke:server`. Set `GODOT` to Godot 4.4.1, import the client and run the relevant checks from the repository root.

```sh
godot --headless --path apps/client-godot --import
node tools/three/alpha.mjs --test --render --atlas
node tools/three/try-restaurant.mjs --market --test --render
node tools/three/alpha.mjs --test --render
node tools/three/alpha.mjs --test --full
```

The map check clicks all markets and tests locked land. The property check selects an address, confirms ownership, clears land, builds and opens. The short shift check forces a loss and retry. The full check runs two local clients through the timer. Record the failing command, IDs, expected state and actual state for a regression.

Edit [SERVICE.md](design/SERVICE.md) and [DRILLS.md](design/DRILLS.md) before regenerating the PDF with `python tools/design/book.py` (ReportLab and the Calibri and Georgia TrueType families, located using `RRO_BOOK_FONTS` or the Windows font directory). Use stable activity IDs. For a proposed activity specify the player's input, time or resource limit, state transition, failure outcome and a reproducible check. Keep tuning constants in one authoritative rule and test both sides of each threshold.

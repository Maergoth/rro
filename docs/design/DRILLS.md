# Station mechanics and acceptance fixtures

These 47 cases describe design targets and proposed inputs. They preserve the earlier catalog, including Owner scenarios. The December 20 release uses seven working duties including [Bartender](BARTENDER.md), and owners work a regular duty. For the live controls and [88 working-duty IDs](../ACTIVITIES.md#activity-directory), follow the activity guide. Times below use the service clock. Scores are local points out of 100 before S10 modifiers.

## Manager

### M01 | Assign relief
- `manager-lineup-deployment` Drag an idle NPC from a staffed lane onto a waiting job. Preview four seconds of travel, a 20-second vacancy and a 45-second cooldown. Reject a move that abandons the door.
- `manager-operations-board` Rank three tickets by deadline minus travel time. Reserve the chosen job against its revision. A successful assignment removes it from other workers' claim lists.
**Check** Give one job 12 seconds and a second 18. Assign the first at t=0. The worker sees eight seconds left on arrival. Simultaneous manual claim fails. Source capacity returns at t=20.

### M02 | Trade queue time for coverage
- `manager-seating-throttle` Choose zero, one or two new parties for the next 30 seconds. Overflow stays in line and loses one patience per five seconds. Show projected rail occupancy before locking.
- `manager-labor-breaks` Slide a break token across a 60-second staffing grid. A scheduled substitute fills one lane. An uncovered critical lane invalidates the proposed interval.
**Check** Four of five rail slots are occupied. Admit one party, schedule the break and leave the second party waiting ten seconds. Peak load is five, the wait costs two patience and the break occurs once.

### M03 | Limit a refund
- `manager-guest-recovery` Match a recorded complaint to remake, refund or clarification. A remake spawns one replacement ticket. Refunding the same item closes the complaint without creating a duplicate dish.
- `manager-comp-void-control` Select one charge, a reason and the approver. Above the $15 shift limit request Owner approval. Key the refund by payment and charge ID.
**Check** Refund a duplicated $12 charge, resend it, then request $5 more. Post $12 once. Hold the second request with $3 of delegated authority remaining.

### M04 | Isolate a blocked lane
- `manager-sanitation-walk` Select two suspect cells from a heat map. Spend one scan charge per inspection. A confirmed source creates a tagged repair task. A false positive spends the scan.
- `manager-incident-command` Place a temporary perimeter and choose a detour. Block only tagged cells, then release them by incident ID after verification.
**Check** Two incidents share one cell. Clear the first and confirm the overlap remains blocked. The Host sees the detour with its additional travel cost.

### M05 | Attribute a lost modifier
- `manager-incident-reconstruction` Sort timestamped revisions into a timeline. Identify the first incorrect write. Correct identification assigns the training prompt to its author and preserves later correct decisions.
- `manager-coaching-intervention` Attach coaching to a specific phase. Require two successful repeats within the next three attempts to grant a practice token. Replaying one attempt cannot fill both slots.
**Check** Rev 1 contains the modifier. Pickup drops it in rev 2. Only the pickup station gets the drill. Success, miss, success grants exactly one token.

### M06 | Transfer exceptions
- `manager-close-control` Move unresolved cards into resolve now or hand over. Each carryover needs a receiver, amount and due shift. Unassigned cash exceptions disable close approval.
**Check** Carry a $9 discrepancy forward. Reopen the handoff twice. The next lead sees one $9 obligation, with the original transaction still linked.

## Owner

### O01 | Reserve the next opening
- `owner-cash-runway` Pin payroll and scheduled bills on a three-shift cash timeline. Show the minimum future balance. A negative minimum locks optional purchases until a reservation changes.
- `owner-capital-portfolio` Allocate remaining funds between an upgrade and repair. Recompute forecast after each selection. Confirm one versioned spending plan.
**Check** With $600 cash and $400 reserved, approve a $175 repair. A simultaneous $100 upgrade fails without touching the $400 reserve. Free cash is $25.

### O02 | Compare unit costs
- `owner-vendor-negotiation` Choose a supplier offer using usable units, spoilage and freight. Show cost per usable unit after the player locks the estimate. A revised offer invalidates the previous selection.
- `owner-purchase-authorization` Reserve cash and storage against the chosen offer revision. Reject a stale price or insufficient space without withdrawing funds.
**Check** Compare $40 for 20 usable units with $36 for 16. The first costs $2 each. Change it to 18 units before approval and reject the old quote.

### O03 | Set menu capacity
- `owner-menu-engineering` Place recipes on a limited station timeline. Each occupies a fixed number of ticks. Publish an order cap and prevent bookings that exceed the schedule.
- `owner-brand-watch` Choose one customer segment to promote. Spend a fixed campaign budget. Attribute incremental arrivals to the same regional pool and show lost throughput on the promoted station.
**Check** Ten free ticks support two four-tick dishes but no third. Promotion can change which restaurant wins a party. It cannot mint an extra party after the budget is spent.

### O04 | Set automatic limits
- `owner-policy-desk` Set maximum approval per incident and per shift. Compare both limits on every request. Audit the policy version used at commitment.
- `owner-maintenance-portfolio` Drag an offline period onto the station schedule. Reject overlap with a reserved pickup or obtain an accepted transfer to a working station.
**Check** A pickup moves from t=20 to t=35 after a t=30 repair was quoted. Reject the stale schedule and preserve the active station. Rebook at t=40.

### O05 | Price a special event
- `owner-community-hosting` Reserve seats, a menu and a service window for a deposit. Empty capacity is released at expiry. Committing the deposit creates exactly one future obligation.
- `owner-insurance-lease` Choose renewal, a smaller footprint or exit under a fixed payment deadline. Prevent earmarked deposits from also funding a lease payment.
**Check** An $80 deposit is restricted. With $50 unrestricted, reject a $90 renewal. Reducing the event releases $40. Accept one renewal and retain the revised event.

### O06 | Claim a contested address
- `owner-site-expansion` Preview buildable space, nearby opponents and license count. Submit the address with the quote. An occupied reply refreshes the board while preserving the selected concept.
**Check** Two owners target C2. Exactly one treasury opens. The loser selects D2 with the original funds. Each room's interior cell zero remains private to its restaurant.

## Server

### S01 | Read guest priorities
- `server-party-pre-read` Inspect two of four guest cues before the greeting timer ends. Revealed cues stay attached to the party during a reassignment. Skipping inspection saves time.
- `server-contextual-greeting` Choose a quick, guided or quiet greeting. Matching the top cue restores four patience. An unwanted pitch costs two. Display the reason after selection.
**Check** Transfer a party with a speed cue to a second server. The cue remains visible. A quick greeting adds four patience exactly once.

### S02 | Build a beverage round
- `server-beverage-discovery` Link each guest to a drink and size. A seat change moves the guest's token. Corrections increment the order revision before preparation begins.
- `server-pour-setup` Stop a moving fill gauge inside the selected band. Overshoot above 5% wastes a unit. An obsolete revision cannot attach its drink to another guest.
**Check** Swap two seat numbers after ordering. A correct 98% fill follows the guest ID. A 107% fill removes one unit and schedules a replacement.

### S03 | Propagate a revision
- `server-menu-interview` Spend two conversation turns revealing a preference and a restriction. Record each as an independent flag. An unknown restriction cannot be silently confirmed.
- `server-seat-order` Place item tokens at seats and commit a versioned order. A correction routes only modified seats back to the kitchen and preserves other pickup timers.
**Check** Modify seat 3 while seats 1 and 2 are cooking. Exactly one amendment reaches Cook. Replaying it creates no second amendment.

### S04 | Gate a release
- `server-allergy-confirmation` Match the restriction token to the current order revision and request Chef acknowledgement. Hold that seat until the identifiers agree.
- `server-course-conductor` Schedule other courses on the shared pass timeline. Each course consumes one pickup window. Releasing an unconfirmed item is blocked without spending that window.
**Check** Acknowledgement for rev 4 arrives after rev 5. Keep the changed seat on hold. Release an unaffected seat and accept only the rev 5 response.

### S05 | Carry and deliver
- `server-tray-route` Lay up to three plates on a tray and choose a route. Unbalanced loading reduces movement by 20%. Every second in transit spends one second of freshness.
- `server-delivery-seat-match` Select a seat, compare the order revision and release exactly one plate. A mismatch keeps custody with the carrier and records a ten-point service penalty.
**Check** Block the direct route and hand off the tray. Duplicate the transfer and select an old seat. No plate duplicates. Delivery succeeds once at the revised seat.

### S06 | Prioritize competing calls
- `server-two-bite-check` Select a checkback window after delivery. The first valid check reveals a hidden issue or confirms satisfaction. A premature check consumes time without resolving it.
- `server-attention-circuit` Connect two guest signals into a route. Display travel plus interaction cost against each deadline. A delegated call transfers its original due time.
**Check** Calls expire in 7 and 14 seconds. Take a four-second leg and delegate the second at t=4. The recipient sees ten seconds remaining, never a fresh 14.

### S07 | Salvage a review
- `server-recovery-conversation` Choose one replacement or approved credit against the reported failure. Store the accepted remedy and recheck deadline. An unrelated offer reduces patience.
- `server-dessert-check-read` Read the departure cue and choose dessert or payment. An accepted dessert generates a course. A declined suggestion cannot create a payable charge.
**Check** Guest accepts a side replacement and declines dessert. The check contains the original amount once, no dessert, one recovery record and one payment request.

### S08 | Settle parts of a bill
- `server-split-payment` Drag charges to payers. Split shared items in cents, assigning the rounding remainder in seat order. Disable confirmation until assigned plus unresolved equals the original total.
- `server-checkout-handoff` Hand over one unpaid share with the payment revision. Paid shares become read-only. The recipient cannot submit a second charge for an already settled share.
**Check** Divide $10 three ways. Collect $3.34, transfer the open bill, collect $3.33 twice. Exactly $10 settles even if one receipt is replayed.

## Dishwasher

### D01 | Recover reusable stock
- `dishwasher-intake-triage` Route incoming tokens into reusable, waste and inspection lanes. Sending a reusable unit to waste decrements stock until the return bin closes.
- `dishwasher-scrape-waste` Sort mixed cards under a moving time limit. Waste creates disposal cost. A misplaced utensil can be recovered before committing the bin.
**Check** Eight plates, two utensils and three waste cards arrive. Correct a misplaced utensil before lock. End with ten reusable units and three waste cards.

### D02 | Pack a rack
- `dishwasher-soil-treatment` Assign a treatment tag by soil class. A missing tag adds a second pass for that item only. The timer continues for the rest of the rack.
- `dishwasher-rack-geometry` Rotate footprints into a 4 × 4 rack. Adjacency exclusions block overlapping items. Empty cells reduce throughput but never generate missing items.
**Check** A 2 × 2 vessel and twelve single cells fill the rack. Reject a thirteenth. Return one untreated vessel to dirty inventory and release twelve clean items.

### D03 | Resume a cycle
- `dishwasher-machine-setup` Match load and cycle profile. A mismatched profile pauses progress and preserves the manifest. Only the assigned worker can commit the corrected selection.
- `dishwasher-cycle-cadence` Start and unload on a repeating meter. Missing the window holds the rack for the next interval. Reserve its output until the cycle actually finishes.
**Check** Stop a cycle at 60%, reconnect, correct the profile. Resume at 60%. Duplicate completion cannot create more clean units than were loaded.

### D04 | Allocate inspected output
- `dishwasher-clean-inspection` Inspect marked cells using two reveal charges. Mark suspect items for another pass. Quarantined units never count as clean.
- `dishwasher-pit-priority` Rank requests by time until stockout. Allocate released units to the most urgent destination or accept a visible delay there to protect a larger order.
**Check** Release five of six plates. Chef needs four and bar needs two. Allocate four and one. The bar remains one short. No negative inventory appears.

### D05 | Route a scarce vessel
- `dishwasher-clean-distribution` Build a delivery route from the clean rack to two stations. A handoff commits destination stock only on arrival. The cart has a capacity of six units.
- `dishwasher-specialty-ware` Choose a dedicated cycle for one bulky item or delay until a mixed cycle finishes. Display lost normal throughput against the waiting recipe.
**Check** Reserve the only pot for Cook. The next request sees zero available. A canceled transfer returns it to the source exactly once.

### D06 | Block a hazard
- `dishwasher-breakage-containment` Trace the affected cells after a breakage. Reject traffic through unverified cells. Remove the broken unit from usable stock once.
- `dishwasher-preventative-maintenance` Place a service window between loads. While disabled, the machine cannot accept a new rack. Existing manifests stay intact during the interruption.
**Check** Break one glass during maintenance. An alternate machine accepts the next rack. Reopening the first machine cannot restore the glass or clear the blocked route.

### D07 | Balance the pit
- `dishwasher-pit-close` Reconcile clean, dirty, in transit, broken and quarantined counts against the opening count plus deliveries. Missing units create one exception with an owner.
**Check** Start at 40. Report 17 clean, 12 dirty, 5 on carts, 3 broken and 2 quarantined. Flag one missing unit. Locate it and close with zero discrepancy.

## Chef

### E01 | Admit work to the rail
- `chef-line-check` Assign an availability marker to each station. A disabled station blocks only recipes requiring it. Publish one version shared by all order takers.
- `chef-ticket-rail` Place tickets into a four-slot schedule. Rank by deadline slack after station dependencies. Overlap is legal only for different available stations.
**Check** Two tickets need the same last slot. Commit the earlier deadline. The other stays visible with an updated estimate. A cold-only ticket remains legal during a grill outage.

### E02 | Synchronize pickup
- `chef-call-acknowledgment` Send calls to named stations. Require an acknowledgement token for each component. A repeated call updates the outstanding set without spawning more work.
- `chef-pickup-orchestration` Slide components into a common five-second window. Delay release or accept a freshness penalty on the early component. A cancellation invalidates its pickup token.
**Check** Component times are 20, 24 and 29. Move the first to 24. Two confirmed components cannot release a third missing one. All three fit at 24–29.

### E03 | Grade a plate
- `chef-plate-inspection` Compare the plate against three order attributes during a timed reveal. A failed attribute sends back the affected component and retains the others.
- `chef-taste-calibration` Adjust two flavor sliders against a hidden target after one sample. A second sample costs three seconds of the pickup window. Clamp corrections at the allowed limits.
**Check** A plate misses garnish and passes two other checks. After correction only the garnish needs inspection. A second sample spends three seconds once.

### E04 | Replace or withdraw
- `chef-refire-recovery` Choose a refire queue position, notify the affected server and preserve the original service deadline. A priority refire delays the next job visibly.
- `chef-availability-control` Mark an item unavailable and select a substitute. Stop new sales immediately. Existing orders require acceptance before repricing or producing the substitute.
**Check** Withdraw a dish after two orders. One accepts replacement and one cancels. Produce one new component. A third order cannot enter the disabled lane.

### E05 | Quarantine stock
- `chef-haccp-decision` Evaluate a simulated lot against its in-game log. Mark it usable, on hold or discarded. A hold immediately subtracts available portions without changing physical stock.
- `chef-yield-order-guide` Estimate yield from released inventory and batch size. Offer the smallest replenishment that satisfies forecast demand. Reserve only compatible storage.
**Check** Start with 12 portions and hold four. A forecast of 13 requires five more. With a three-unit pack, order two packs. Releasing the held lot does not duplicate it.

### E06 | Target a practice drill
- `chef-waste-review` Group waste entries by cause and station. Exclude duplicate incident IDs. Pick the category with the largest avoidable cost to unlock a focused drill.
- `chef-kitchen-coaching` Select a station, demonstrate one phase and require a successful repeat. The practice reward is once per distinct attempt and grants no sale revenue.
**Check** Two duplicate $6 entries and one $8 entry exist. The $8 category wins. A training plate produces zero guest covers and one practice record.

## Cook

### C01 | Reserve a prep chain
- `cook-product-rotation` Drag lots into a recipe in expiry order. Reserve exact quantities. Partial lots can combine. Reject quarantined or already reserved units.
- `cook-mise-plan` Build a dependency order for three prep steps. Independent steps overlap. A missing prerequisite keeps the dependent action locked.
**Check** A six-unit recipe draws four from lot A and two from B. Two workers race for A. Only one reservation succeeds and the second estimate recomputes.

### C02 | Control batch yield
- `cook-knife-prep` Match a moving pattern over a fixed number of inputs. Each miss moves one token to trim and reduces final usable yield by one.
- `cook-batch-scaling` Set a batch multiplier using usable units. Round required batches up and carry the remainder into shared stock. Never count trim as completed servings.
**Check** Ten tokens and two misses yield eight usable units. A three-unit recipe makes two full portions and leaves two units.

### C03 | Control simultaneous timers
- `cook-station-setup` Place equipment and ingredient cards into four setup slots. A free slot enables fast recovery. An incompatible card blocks activation before stock is spent.
- `cook-heat-control` Switch between two independent temperature meters. A pan continues advancing while unselected. Release inside its marked interval or accept a refire.
**Check** Pan A is ready at 10–12 seconds and B at 12–15. Release at 11 and 13. Idling on A through 16 must miss B.

### C04 | Apply an amendment
- `cook-doneness-read` Spend a sample token to reveal the current quality band. Acting without sampling preserves time but leaves the narrower estimate.
- `cook-allergy-lane` Route a revised order to its matching lane. Verify revision and tools in the simulated state. Stale acknowledgement cannot mark an amended order complete.
**Check** The seat changes during sampling. Keep the elapsed time, discard the old confirmation and request the new revision. A neighboring order remains untouched.

### C05 | Release a component
- `cook-pickup-sync` Select a release time against the Chef's pickup call. A five-second hold starts when the component is ready. Going past the limit adds a quality penalty per second.
- `cook-plating-assembly` Place component tokens in the expected template. Missing or extra components prevent transfer. Store plate ID and carrier when the pass accepts it.
**Check** Ready at t=10, pickup at t=17. Record two seconds over budget. Only one plate enters the pass after a duplicated acceptance.

### C06 | Recover a disabled station
- `cook-clean-as-you-go` Paint dirty work cells between tickets. Each sweep consumes a tick. Spending the entire idle window leaves no time to prep the next order.
- `cook-equipment-anomaly` When an equipment fault arrives, select reroute, hold or repair. Rerouting reserves the alternate station before releasing the original job.
**Check** Force a fault while a second station is occupied. Reject reroute without deleting the ticket. At release, move the job once and preserve the original deadline.

### C07 | Transfer timers
- `cook-station-handoff` Bundle active pans, remaining ingredients, due times and outstanding revisions into a station handoff. Require acknowledgement or keep responsibility with the outgoing worker.
**Check** Transfer at t=15 with a pan due at t=23. The recipient has eight seconds left. A delayed input from the first worker cannot resolve it.

## Host / Busser

### H01 | Quote the next table
- `host-busser-reservation-graph` Place reservation blocks on a timeline using party size, seat count and reset duration. Reject overlapping intervals for the same physical seats.
- `host-busser-wait-forecast` Predict wait from the earliest compatible release plus reset and walking time. A quote within five seconds grants full accuracy. An early promise reduces patience.
**Check** Release at t=40, reset takes 8 seconds and escort takes 4. At t=20 the correct wait is 32 seconds. An incompatible two-seat table cannot lower it.

### H02 | Choose a section
- `host-busser-arrival-dialogue` Select the guest's top priority after one query. Carry that preference into the seating choice. Spending another query consumes three seconds.
- `host-busser-seating-graph` Choose a compatible table with a clear path. Show server load, route length and expected wait. Reserving the table increments its revision and assigns the section.
**Check** Two hosts click the same four-top. One gains the reservation. The other sees the remaining table and revised wait. No party holds two reservations.

### H03 | Move a party safely
- `host-busser-escort-handoff` Plot a route from arrival to a reserved table. Transfer the guest summary when the Server acknowledges receipt. A blocked edge requires a new route.
- `host-busser-table-combine` Combine neighboring tables by merging seat IDs. Reject an edit crossing a reserved path or occupied seat. Restore the original IDs on split.
**Check** Combine two free tables and request an escort. A split that would remove the active destination fails. After release, both original tables return once.

### H04 | Read the room
- `host-busser-room-scan` Sweep a section with a limited reveal radius. Tag a finished plate, a waiting party and an active conversation. Events outside the scan stay unknown.
- `host-busser-prebus-circuit` Choose a pickup sequence and return route. Removing an active plate costs five satisfaction. A correct pickup reserves a tub slot until unloading.
**Check** One finished and one active plate share a table. Pick only the finished one. No satisfaction loss occurs and one dirty plate enters the return queue.

### H05 | Reset a table
- `host-busser-stack-balance` Balance carried mass on a two-sided tub. A difference above two units slows walking by 25%. Total carried mass cannot exceed eight.
- `host-busser-reset-sequence` Order clear, wipe and restock tokens. Reserve fresh settings before committing the final step. A partial reset keeps the table unavailable.
**Check** Four settings required, three available. Hold the table with no new booking. Deliver the fourth, complete reset and publish a single vacancy.

### H06 | Restore an entrance
- `host-busser-spill-containment` Mark the edge blocked, place a temporary warning and trace a detour. The path stays closed while the cleaning coverage test runs.
- `host-busser-restroom-entry-standard` Spend two inspection charges at the busiest entry or restroom nodes. A failed node creates one service ticket tied to its own zone.
**Check** Place a spill across the next escort. A restroom check finishes during rerouting. The escort uses the detour and the spill remains blocked until its own cleanup passes.

### H07 | Close the room
- `host-busser-closing-room` Reconcile physical seats, combined groups, reservations and unfinished resets. Assign unresolved cards to the next shift. Retain blocked seats until the owner of each exception resolves it.
**Check** Leave two tables combined and one reset incomplete. Reopen the board. One combined group and one blocked table remain. Neither can be booked twice.

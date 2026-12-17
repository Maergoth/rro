# The regional campaign

These are the design constraints for the shared world, individual shifts and rival visits. **Career** describes the current rules. **Build** describes proposed player decisions and tests. Each section names the systems that own the result.

## C01 | The restaurant is the camp | Design intent

Rush & Revenue is a team war game played through restaurant service. A crew establishes a base, competes for a finite supply of customers, sends players to rival bases and lives with the results between sessions. The strategic objective is to hold a valuable address and grow the share of demand the crew can serve profitably.

**The map sets the stakes** Each address supports one house. A region shares customers across its open houses. A valuable plot can bring more traffic than an understaffed crew can handle. Before buying, compare the open competition, cost of a bad month and the three nearest undefeated NPC rivals. Beating one records a victory. Its business keeps its address and competes for the next customer.

**The camp is a cooperative encounter** Five friends can cover five of ten work seats. The crew chooses which jobs to trust to NPCs. One player seats a party, another takes its order, and a third prepares it. A fourth checks the plate while the fifth keeps clean dishes moving. If one leaves to handle a crisis, somebody else must accept a delay, assist outside their specialty or rely on NPC coverage. Only human completions advance the house quota.

**A local win must matter tomorrow** Keep the ledgers separate. The worker takes wages and trained skills to the next job. The owner carries the loan and the house keeps its reviews, equipment and rival record. A third distinct NPC victory exposes a player house to paid challenges. [Bankruptcy](../ECONOMY.md#weeks-without-funds) begins after 12 weeks with the account’s shared wallet at $0. Every worker keeps their job and progress, and the owner keeps the restaurant. Earnings from any worker can end bankruptcy for the entire account.

**Check** Remove the restaurant nouns from a proposed feature. Identify the scarce resource, the player who commits it, the opposing response and the state that survives the shift. A cosmetic can stand alone. A new competitive mechanic needs all four.

## C02 | Winning a share of the crowd | Career

The score has three time scales. Finish a ticket before its deadline. Win the shift against the selected opponent. Keep the business solvent while taking a larger share of future arrivals. A crew can succeed at one and lose another.

**Place and defend a base** Use Mid-Atlantic outside a seasonal event. Of 70 addresses, 14 start occupied by NPCs. The nearest unbeaten rival is chosen by grid distance with cell number breaking ties. On the first shift, three human tickets scoring 67, 71 and 72 average 70. With one reviewed party the crew passes. Zero reviews fails. Repeat the same scores against the next target of 75 and the crew loses. Later thresholds are 80, then 85.

**Compete for one resource** Demand 86 supplies 24 + floor(0.6 × 86) = 75 NPC diners per five-minute window. Imagine four open houses at Standard with equal sanitation, attraction and access, each rated 3 after blending room and reviews. Each has weight 9 and a 25% target share. Raise only our blended rating to 4. Our share becomes 16 / (16 + 9 + 9 + 9) = 37.2%. Each rival falls to 20.9%. The budget stays at 75. A stronger room buys an opportunity to handle more work.

**Make capacity count** Suppose 40 diners have arrived and our improved house has served 12. Its allocation deficit is 43 × 16 / 43 minus 12, or 4. The other three have served 10, 9 and 9, giving deficits of -1, 0 and 0. Our house gets the next party if eligible. At eight active parties it must yield. A trainee’s table cannot seat guests. If every table is full or the group cannot afford the menu, try a rival. Only seated NPCs spend regional demand.

**Check** Allocate four diners. Remaining demand drops from 35 to 31. End their visit, close and reopen the house, then reload the world within the same window. Count the original four once. A human visitor consumes zero NPC demand. A different region remains unchanged.

## C03 | Leave home to challenge a rival | Career

A visitor is a player on the other side of the encounter. The visitor pays to create a harder decision. A skilled defending crew can turn the expense into a reward. The server resolves the result from play.

**Choose the destination** From the world map inspect a live house in your employed region and take one of its two guest seats. Current travel is an immediate join. Employment determines eligibility. The home marker and a parked car do not grant access. Paid pressure requires a different owner and employer. Each participating player house must have three distinct NPC wins. Ordinary visits and competition for NPCs start earlier.

**Commit a personal resource** A visitor with $50 buys a Focused split check with timing pressure for their party. The $12 base times 1.6 rounds to $19, leaving $31. An untouched ticket with 40 seconds now has 24. Each step allows 6.25 seconds. The request changes the work. A purchase alone leaves scores and patience intact. Allow two challenge tickets per visit, three per party and eight per shift. A pair uses both visit slots. Separate challenge purchases need 45 seconds between them. Regular repeat orders have no challenge cost or cooldown.

**Choose the counterplay** The Server can handle the check now or ask for cover. Three correct, on-time controlled scores of 75, 76 and 77 defend it. The worker earns $3.25 and 22 XP extra. The house books $12 after departure and owes $9.60 in supplies. A miss at the same mean costs five evidence points and forfeits the sale. The supply bill stands. A risky choice forfeits the defense bonus. Neither purchase nor defense grants review points.

**Check** With a visit mean of 76, start each review dimension at 3.8 regardless of décor. Apply the table's evidence under S13. The visitor cannot choose the rating. Replay the request and verify a single debit. Reject protected targets and started work before charging.

## C04 | Build the next campaign decisions | Build

Prototype these additions in order. Use the current regional budget, shift IDs, party reviews and player wallets. Each experiment must show a player what they gave up and what changed for the other crew.

**1  Show the contested resource** Before group-up, show the regional budget, remaining diners, reset time, open houses and our target share. At settlement compare our actual arrivals, time at capacity and review change with the previous window. Link an allocation to its eligibility check. Reproduce C02 with a full house. A crew should be able to explain why the next party went elsewhere and which station could have freed capacity.

**2  Make a visit cost time** Test a local trip from an off-duty state. Preview destination, remaining service time, visitor seats and travel time. Reserve one seat atomically, mark the traveler unavailable at home and recheck eligibility on arrival. Let the player return early. If the shift closes in transit, release the seat and return the player with no challenge charge. Start with a 30-second test trip. Keep cars out of access requirements. Run two travelers against one seat and reconnect the winner during transit.

**3  Connect the minigames** Prototype a single party with a destination table, order, preparation, pickup and delivery. A visitor's split check contests the server's time as another dish waits. Let the crew reassign a teammate or keep them at their station. Record the abandoned queue, late order, defense, review and subsequent draw. Keep both choices viable by tuning delays and assistance penalties. The first milestone is one traceable party crossing multiple roles.

**Check** Run the same opening twice with five friends. In one run the fifth stays to clear tables. In the other they visit a rival before clocking in. Record seat availability, diners accepted, personal cost, defended challenges, reviews and closing cash for both houses. If one choice always dominates, change the tradeoff before adding more destinations.

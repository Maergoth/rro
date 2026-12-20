# When a table goes wrong

**Design goal.** Make the crew choose between saving an unhappy table, helping the next one and protecting the treasury. Keep the existing five review dimensions, role stats and learned perks. A visitor can add pressure under [S11–12](SERVICE.md#s11--purchase-a-rival-challenge--career). Only the server writes reviews.

## What the evidence supports

[Reading Country Club’s server training](https://readingcountryclub.com/wp-content/uploads/sites/131/2025/09/Server-Training.pdf#page=18) sets two-minute targets for a greeting and a check-back after serving a course. The game adapts that interval to answering a new request. The 120-second grace period, skill checks and losses below are tuning decisions. Restaurants set their own response targets.

| Finding | Design implication |
| --- | --- |
| Readers found negative reviews more useful in a [study of 951,178 New York restaurant reviews](https://www.sbp-journal.com/index.php/sbp/article/view/10825). [Research on review selection](https://cowles.yale.edu/sites/default/files/2022-08/d2254-r2_0.pdf#page=1) also found that posting patterns vary by brand. [Anderson and Magruder](https://doi.org/10.1111/j.1468-0297.2012.02512.x) found displayed ratings affected restaurant sellouts. | Give a bad experience more influence on future demand through the existing rating. The evidence supplies no universal ratio for negative versus positive reviews. |
| Longer waits were associated with more walkaways and longer gaps between visits among [94,404 customers at one restaurant](https://pure.eur.nl/files/47914467/1-s2.0-S0272696318300214-main.pdf#page=2). [Cornell's meal pacing research](https://ecommons.cornell.edu/entities/publication/3bb4ea04-1bda-4587-8d7a-0c3cfd70768c) also found diners disliked feeling rushed. | Penalize unattended requests after their deadlines. Let the guests take their time eating. |
| A [Cornell survey of 802 travelers](https://ecommons.cornell.edu/entities/publication/94f9a1db-f482-4b78-8b6d-f9b6790b45c9) identified severe food and service complaints as opportunities to intervene. A [service recovery meta-analysis](https://doi.org/10.1177/1094670507303012) found satisfaction could rebound beyond an uneventful visit, with no consistent equivalent gain in repeat purchase intentions or word of mouth. | Offer a remedy while the party is present. Preserve part of the original loss so a crew cannot profit from deliberate mistakes. |
| Among [National Restaurant Association respondents](https://restaurant.org/research-and-media/research/restaurant-economic-insights/analysis-commentary/new-association-report-helps-operators-gauge-their-restaurant-performance/), median 2024 pretax income was 2.8% of sales for full-service restaurants and 4.0% for limited service. | Show the dollar cost before a manager commits. At a 2.8% margin, $1,000 in sales leaves $28 before tax. One $30 credit would exceed that amount. Actual game margins depend on the shift. |

## Course pacing

[Salty Señorita’s staff manual, page 146](https://eservices.scottsdaleaz.gov/bldgresources/EDM/Viewer?docId=11729263&docName=Staff+Training+Manual+%282808928-v1%29&fileExt=pdf#page=146) allows 8 minutes for appetizers and 15 for entrées from ordering. [Margaritaville’s operating guide, page 25](https://s3.amazonaws.com/busites_www/resourceville/1-brand/52-resourceville/220318_three_meal_f_b_operational_brand_guidelines_final_89__1678312315.pdf#page=25) sets a 7–12 minute appetizer window and 15 minutes for entrées. It calls for a manager visit if starters pass 12 minutes or mains will pass 18. These are house standards. The following curve is our game rule.

The [course clock](../../apps/server/src/meal-delivery.ts) starts when the kitchen receives the order. The grilled tomato starter has eight minutes and the main has fifteen. The main’s clock can start later when taken separately. On a paired order, use the actual fire time for the second course. A pan can burn and a plate can cool independently of this deadline.

**Wait loss**. Let T be the course target, G the greater of 60 seconds or 10% of T and D the elapsed time beyond T + G. Up to and including that boundary the wait costs nothing. On the current menu, divide D by T − G to get the fraction of the gradual rise completed. Square that fraction and multiply by 12. Beyond twice T add 14 points to 12 for each further 10% of T, continuously. Use the base menu price multiplier below. Round up once and cap at 40. The [implementation](../../apps/server/src/meal-delivery.ts) also preserves a gradual rise for short custom targets.

| Time from order for a standard burger | Wait deduction | What changed |
| --- | ---: | --- |
| 15:00 | 0 | Target reached |
| 16:30 | 0 | Last instant of grace |
| 17:00 | 1 | Slight delay |
| 22:30 | 3 | Half a target late |
| 30:00 | 12 | A full target late |
| 31:30 | 26 | Steep increase |
| 33:00 | 40 | Maximum loss |

Each delivery uses the greater of its wait deduction and its ordinary execution loss. A remake charges only the increase in the cumulative wait penalty. Preparation, searing, inspection and running the tray cannot each issue a complaint for the same delay. Pan technique, lamp exposure, paid challenges and the separate 120-second response clock for an extra order still matter. No course expires just because it missed its target.

**Partial service.** The first saved handoff starts a separate 60-second window for the rest of the round. The [split check](../../apps/server/src/service-pass.ts) follows the table across runners and stations. Exactly one minute is allowed. More than a minute costs four service points once. [Boundary tests](../../tests/floor-access.test.mjs) cover 59,999, 60,000 and 60,001 ms, including retries. At the pass, [Recook](../ACTIVITIES.md#follow-an-order-to-the-pass) replaces the affected seat’s plate without selling it again.

## Alpha tuning to test

The numbers below are the [alpha scoring rules](../../apps/server/src/guest-experience.ts). Tune them through playtests. Keep the [existing ticket controls](../ACTIVITIES.md).

1. **Score each step.** Ordinary tickets start at 75 seconds for all guest personalities and meal periods. Use [the separate step timers](../CAREER.md#choose-which-order-to-save) for expensive orders and paid challenges. Subtract 2 per full second late on a party task, capped at 30 before skill mitigation. House work keeps 3 per full five seconds, capped at 28. A handoff keeps the ticket deadline.
2. **Record one result at completion.** Let Q be the rounded mean step score. Compare three losses. Use 2 per started five points below 70, 3 per visual step marked `success: false` or 2 per full second overdue outside a timed meal course. Take the largest. Multiply by 1.5 at $8 or 2 at $18 using base order price. Round up and cap at 18. For meal delivery apply the course comparison above. Record it once in the affected dimension. Skill mitigation cannot erase the recorded miss or delay.
3. **Award praise only with zero loss.** Quality 70–79 earns zero, 80–94 earns +1 and 95–100 earns +2. Ordinary praise stops at +4 per dimension per party. A Manager's remedy remains separate. Ten evidence points equal one star in that dimension.
4. **Repair one problem.** A working Manager selects **Guest care** and a dissatisfied party before departure. Among dimensions with at least two net points lost, target the largest gross loss. Break ties by larger net loss, then alphabetically. Restore at most half the net loss rounded down. Preserve the original evidence. Confirm the displayed category, cost and benefit together. Reject a stale offer or one a cheaper choice matches. Debit an accepted payment from the treasury once and show the same cost in the shift result. Each party can receive one remedy.
5. **Post one review at reset.** At last call, settle a paid party still waiting only for a reset. Never credit an unfinished reset to an employee. NPCs start with the room's values. For a visiting player, start every dimension at the mean completed ticket score divided by 20, bounded to 1–4.8 and rounded to hundredths. For each dimension with completed work, blend 70% of its mean action score divided by 20 and bounded to 1–5 with 30% of that starting value. Apply evidence, bound each dimension to 1–5, average the five and round to tenths. In focused service move the house rating 15% toward a lower review or 5% toward a higher one. During local dinner rush multiply both rates by two thirds. Service and food stars determine the tip at 75% and 25% respectively. Round to hundredths.

| Remedy | Cost | Maximum restored | If the table lost 9 net points |
| --- | --- | --- | --- |
| Apology | Free | 1 | 8 lost |
| House credit | $12 | 3 | 6 lost |
| Partial comp | $30 | 6 | 5 lost |

## Acceptance cases

- **Late and incorrect.** Q = 64, two misses and four full seconds late give losses of 4, 6 and 8. Record −8 once on a regular order, −12 on an $8 special or −16 on a $25 tasting menu. At nine seconds all lose 18. A 95 on a regular order with one miss still loses 3.
- **A late answer.** A table calls at 18:10:00. A worker starts covering at 18:12:02.900. With an otherwise clean intake, record −4 in service at completion. A second worker picking up the order cannot reset this wait. A clean $25 tasting can still earn its sale.
- **A costly miss.** Enable only the onion steak duo and allow doubles. Buy two medallions for $11. On a double order both Cook tickets score 70 on time. One has a failed step. Wait for both before Chef inspection. After departure add $25 for the clean plate, lose six evidence points for the miss and charge $29 in remaining supplies. The two medallions bring total spend to $40. The extra dishes lost $15. An apology can restore one point. The $15 loss remains.
- **Praise cap and recovery.** Five ordinary service tickets at 85 earn +4 together. A later −12 leaves eight lost. A house credit offsets three points. A 3.6 service baseline falls to 2.8 and recovers to 3.1. Food, value, cleanliness and ambience stay unchanged.
- **One decision.** The Manager submits two offers for one party. Accept at most one. A replay cannot spend twice. Reject an expired party, insufficient treasury for a paid offer or an unauthorized worker without changing the ledger, satisfaction or evidence.
- **Fair competition.** Hold base price, performance, misses and lateness constant. Switch a $12 split from Light ($12) to Expert ($29). A single miss at Q = 76 still costs five points. Intensity changes the test. It leaves the review formula, $9.60 supplies and lost sale unchanged. Successful defense awards the worker cash and XP only.
- **Demand.** Starting at 4.00, a 3.0 review moves the rating to 3.85. From the same start a 5.0 moves it to 4.05. Only future allocation changes. Already allocated arrivals stay spent.

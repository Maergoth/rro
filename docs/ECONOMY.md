# Can five friends afford to stay open?

For your own restaurant on `develop`, open **Ledger → Shift reports** on the company computer. Compare up to seven completed shifts, including guest counts, staffing costs, waste and closing cash. Reports start with the first shift opened and closed after the update. The [staffing comparison](ALPHA_CAREER.md) explains how to read a loss even when serving more guests.

Open the [shift budget](economy.html) in a browser and choose **Five friends**. Move **Paid guests** from 24 to 25. That extra guest in each shift puts the example restaurant ahead for the month. Then raise the Dishwasher rate to $37 and see who benefits and what it costs. For the current cost of a home or a car by region and job, see [how long purchases take](design/PLAYTEST-DEC20.md#how-long-purchases-take).

## Hourly pay

An owner sets an hourly wage for each role while the restaurant has no active shift. Rates range from $10 to $75 per hour in whole cents. Staff see their rate before clock-in. The settings lock for the shift, including prep and closing. The owner chooses a regular job and earns its posted wage. Ownership carries the debt and control over the business.

| Role | Places | Default hourly pay | Cost of filling every place for an hour |
| --- | ---: | ---: | ---: |
| Server | 2 | $15 plus tips | $30 |
| Host / Busser | 2 | $30 | $60 |
| Cook | 2 | $34 | $68 |
| Dishwasher | 1 | $34 | $34 |
| Manager | 1 | $38 | $38 |
| Chef | 1 | $40 | $40 |
| **Base crew** | **9** | | **$270** |
| Bartender | 1 per working well | $32 plus bar commission | $32 per well before commission |

**Bar commission.** Before service the owner can set the bartender share in Payroll from 0% to 100%. It starts at 5%. A bartender who mixes $80 of eligible paid drinks earns $4 at that rate. Discounts and refunds reduce the eligible amount. Sales follow the worker who made each final glass. The restaurant pays this commission separately from tips. A worker who has already clocked out receives it directly when the party settles. See [bar service](design/BARTENDER.md).

**Time on duty.** Pay starts when an employee clocks in. Each interval uses the posted rate for the job the player clocked into. A Cook who runs a drink keeps Cook pay. Officially changing jobs starts a new interval. Twenty minutes as a Server and thirty minutes as a Cook earn $5 and $17 respectively. The worker collects $22 plus any tips at clock-out. The server carries fractions of a cent across role changes and rejoins. A second clock-out cannot pay twice.

**Performance.** Completing a task earns progress toward skills. A perfect sear, an idle minute and time spent carrying dishes all pay the same base wage for someone clocked in as Cook. Scores affect the restaurant’s sales and waste. A rush can improve sales and tip opportunities while leaving hourly rates unchanged. Workers remain on payroll while finishing cleanup. A closed training hour pays the participating players without NPC wages, sales or tips.

**Tips.** The person who first finishes greeting the party earns that party’s tip. Later handoffs keep the recipient fixed. An NPC greeting stays with the NPC, and the guest’s own account cannot collect. Service counts three times as much as food in the calculation. Most tables tip from 0% to 20%. Friends tip 30%. Confirmed tips arrive with wages at clock-out. A table that finishes later credits the shared wallet on the eligible worker’s account. Tip sharing is an optional calculator experiment.

**Cost of handoffs.** Each new employee who interacts with a party at its table costs 1 satisfaction and 1 point of service evidence. Repeat visits and work at the host stand, pass or bar have no such cost. After the opening order, a teammate other than the tip recipient can choose **Manager check-in** once for that party. It adds 5 satisfaction and 5 points of service evidence without an ordinary visit penalty. This can improve the review and tip. It pays no separate wage or fee.

**NPC coverage.** With relief enabled, NPCs cost the posted role rate for the time that place is uncovered during regular service. If a player arrives halfway through an hour, each side of that handoff costs half the role’s rate. An empty station costs no wages when relief is disabled. Reducing coverage can also cut the number of meals the crew can serve. The planner lets you change guest volume and task scores to test that tradeoff.

## Monthly advertising

Player-run restaurants start at $0. On the company computer, the owner or an on-duty Manager with **Purchasing** access can set $0 to $1,500 per month in $50 increments. Other Managers with computer access can review the plan. The restaurant treasury pays. An increase starts immediately and costs the difference between the two monthly rates prorated over the time left in the New York calendar month. The server rounds each prorated rate to cents before subtracting, with a one-cent minimum for an increase. Lowering the rate or choosing $0 changes the next renewal. The current paid benefit lasts through the month.

At the start of the month the server collects the saved rate once. If funds run short, the restaurant keeps its cash and the benefit pauses. Choose **Resume advertising** after replenishing the treasury or wait for the next monthly renewal. The ledger records actual payments under **Advertising**.

With a monthly rate of D dollars, the restaurant’s draw increases by `40 × D / (500 + D)` percent rounded to one decimal. A $500 campaign increases draw by 20% and a $1,500 campaign by 30%. This increases the restaurant’s weight in the same district pool and shortens the time between potential walk-ins. Admission limits, service readiness, menu prices and inspection penalties still apply. On days run by NPCs the simulation counts only the paid portion of the day. It never awards cash or changes a review directly.

## Daily service bonus

The server counts actual time the doors were open to guests. The restaurant needs at least one settled check that world day. Each open hour earns **$100 for the pool, up to $1,000 per day**. Partial hours count proportionally. Overlapping openings count once. Verified regional reviews adjust the pool from 75% to 100%. Staff receive credits after the day ends, separately from the shift receipt.

The [payout calculation](../apps/server/src/service-bonus.ts) divides your time on duty with the doors open by the total time worked by employees and NPCs alongside them. **Vacant stations contribute zero time.** The owner sets relief before opening. With relief enabled, an arriving player takes an NPC’s place. With relief disabled, a coworker joining adds their own time. The server counts each person once through duty changes and reconnects. NPC shares stay unissued. Each worker can earn up to $100 per hour worked. Living with parents costs 2% of your share.

For a six-hour day in first place, assume ten positions and a $600 pool.

| Staffing | Total worker-hours | Your bonus for working all six hours |
| --- | ---: | ---: |
| You with nine empty stations | 6 | $600 |
| You with one friend for the last two hours and no NPCs | 8 | $450 |
| You with nine NPC coworkers | 60 | $60 |

At two hours out of 20 eligible worker-hours, you receive 10% of the pool. That pays $60 on a six-hour day or $100 on a ten-hour day in first place. Closing the doors pauses the clock. A shutdown pauses it at exit. After a crash, the server uses the last recorded activity and excludes the offline gap. [Staffing tests](../tests/service-bonus-staff.test.mjs) cover these transitions and the upgrade of unsettled days. Earlier payouts stay final.

## New character budget

An account starts with $5,000. The first character is free. Each additional worker costs $1,000 from the shared balance when created. Canceling a draft costs nothing. After creation, choose a vehicle at Motor Row, find a home and shop for personal items in the world. These are sample first-character cash purchases at base prices.

| Choice | Cash required | Cash left from $5,000 | Full-month upkeep |
| --- | ---: | ---: | ---: |
| Used bike | $0 | $5,000 | $0 |
| Bike and starter outfit | $190 | $4,810 | $3.15 |
| Canto - Pip | $400 | $4,600 | $43.75 |
| Pip and starter outfit | $590 | $4,410 | $46.90 |
| Bracken - Jetty | $500 | $4,500 | $28.15 |

Cycling costs 15 Physical Health at clock-in and gives no XP bonus. Select **Additional character** to include the creation fee. Change **Shared balance** to check for a shortfall. The planner assumes you buy for cash and keep the items for the whole month. The game prorates upkeep. For loans see [vehicle terms](CAREER.md#shop-for-a-car) and [home financing](CAREER.md#find-and-furnish-a-home). Both charge a fixed 8% of the amount borrowed across 24 monthly payments. Cars require 10% down. Homes require 20%.

## Weeks without funds

**One wallet covers the whole account.** Every character can spend the full balance. Wages, tips and other earnings go straight into it. Purchases and monthly bills for every character come out of it. When you first load a save that kept money separately for each worker, those funds join the shared wallet once. Your total savings stay the same.

The streak starts when the shared wallet reaches $0. Every seven consecutive days at $0 on the New York calendar adds one week, including days offline. Restaurant treasuries are separate. A positive wallet balance immediately clears the streak and all penalties for everyone on the account.

For example, suppose your Cook earns $34 and your Server buys a $9 pen. Your account is up $25. Switch back to the Cook and you’ll see the same balance. The caps below are the base values before [Stamina and Intellect bonuses](CAREER.md#how-the-five-stats-help).

| Week | New effect |
| ---: | --- |
| 1 | Mental Health cap drops to 95 |
| 2 | Physical Health cap drops to 95 |
| 3 | Mental Health cap drops to 90 |
| 4 | Physical Health cap drops to 90 |
| 5 | Vehicle XP bonus pauses |
| 6 | Mental Health cap drops to 85 |
| 7 | Physical Health cap drops to 85 |
| 8 | Clothing and accessory bonuses pause |
| 9 | Mental Health cap drops to 80 |
| 10 | Personal work gear bonuses pause. Restaurant tools still work |
| 11 | Physical Health cap drops to 80 |
| 12 and beyond | **Bankruptcy**. The counter stays at 12. Both health caps stay at 80 and the same bonuses remain paused |

You can keep playing indefinitely during bankruptcy. You keep every character, job, restaurant, item and skill. Upkeep and loan interest continue monthly at the usual rates. A single paid shift can lift the penalties for the entire account. To give up a character’s progress and any restaurant they own, use [Settings → Start from scratch](CAREER.md#owner-calendar-and-scarce-plots) and confirm the reset yourself.

## Reference hour

Five friends clock in as two Servers, a Host / Busser, a Cook and a Dishwasher. The owner fills one of those jobs. NPCs cover the Manager, Chef, second Cook and second Host / Busser. Assume an ordinary hour with 24 paid guests, a crew score of 80, neutral menu prices, demand 80, cost index 75, supply pressure 35 and $34 cleaning.

| Restaurant | Amount |
| --- | ---: |
| Sales | $712.08 |
| Food, operating costs and cleaning | −$403.45 |
| Five players | −$128.00 |
| Four NPCs | −$142.00 |
| **Operating profit** | **$38.63** |
| **12 such shifts less $500 example monthly upkeep** | **−$36.44** |

The $77.50 hourly operating base is included in operating costs. **22 guests** cover one shift. **25 guests per shift** cover the monthly bills and leave $173.56. A loan can draw up to $250 per shift, prorated below one hour and capped by remaining principal and available cash. With at least $3,000 outstanding, this example needs 39 guests per shift to cover all 12 full installments and upkeep. The planner shows a funding gap when the business would carry some debt forward.

| Worker with the Pip | One-hour payout | Whole shifts to cover upkeep | After 12 shifts and upkeep |
| --- | ---: | ---: | ---: |
| Server handling half the checks at 4/5 | $61.44 including $46.44 tips | 1 | +$693.53 |
| Host / Busser | $30.00 | 2 | +$316.25 |
| Cook or Dishwasher | $34.00 | 2 | +$364.25 |
| Manager | $38.00 | 2 | +$412.25 |
| Chef | $40.00 | 2 | +$436.25 |

Switch one NPC place to a player to model that worker’s take-home pay. Filling every slot costs the same $270 at default rates. The difference in a live shift comes from how well the team serves guests. The forecast holds throughput constant when adjusting rates and crew.

## Next balance checks

1. **Support pay.** At $37 per hour a Dishwasher clears $400.25 after twelve shifts and Pip upkeep. The restaurant spends $36 more over the month. Compare a Host / Busser raise, which affects both places when NPCs fill the gap.
2. **Server risk.** At the example review score, compare a quiet two-table shift with a busy house. At $15 per hour without tips, three full shifts cover the Pip’s monthly upkeep. Test how table rotation and manager relief distribute the good and bad nights.
3. **Optional tip sharing.** At 20% sharing between five friends with equal server sections, each Server takes home about $55.87 and the Dishwasher takes home $37.72. Check whether this keeps support work attractive without erasing competition for tables. Live tips round per visit.
4. **Schedule and debt.** Run financed and paid-off venues through a full calendar month, including closed days, unattended open days, late cleanup, ingredient waste and a training session. Measure how many guests a real crew can serve before raising the default cost of a shift.

## Reproduce and maintain

The planner runs offline and models nine positions across six roles in a restaurant without a bar. Every worker stays in one role for the shift. Monthly totals repeat the chosen shift on separate dates, with other dates closed. Closed training models a single paid hour for the month. The planner excludes daily service bonuses, housing, family contributions, personal loans, discounts, damage, changing regional demand, special guests, incidents, interest, rival challenges and refunds. Use [payroll](../apps/server/src/payroll.ts), [settlement](../apps/server/src/settlement.ts), [tips](../apps/server/src/server-tips.ts), [service](../apps/server/src/live-service.ts) and [first-car offers](../apps/server/src/starting-car.ts) for the live rules.

```sh
npm run build:server
node tools/playtest/economy.mjs
node tools/playtest/economy.mjs --check
```

Run the build and the check alone to detect stale embedded rules. The checks compare 200 combinations of staffing, time, coverage and guest volume. They also exercise rate changes, rounding, creation costs, training, debt service and proposed tip splits.

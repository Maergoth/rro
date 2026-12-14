# Can five friends afford to stay open?

Open the [shift budget](economy.html) locally in a browser. Start with **Five friends**. Change **Paid guests** from 24 to 18, then switch off NPC coverage. The apparent saving is only real if the smaller team can still deliver the same number of meals. Try fewer guests and a lower score to represent slow or missed service.

## What the game pays today

| Event | Personal account | Restaurant |
| --- | --- | --- |
| Finish a paid task | The worker who completes it earns $1.50 plus $0.03 per point of average task score. At 80 this pays $3.90. A rush guest task pays $4.29. | Accrue the same amount once, including when the owner works or someone covers a different job. Post the total as crew wages at close. |
| Clear finished plates between courses | A successful clearing trip pays once. Empty or rejected attempts pay nothing. | Only real work creates an expense. |
| Finish a visit | The lead server gets a single tip. The server with the most eligible completed service steps leads, with scores and timing breaking ties. | Guest gratuities stay separate from sales and payroll. |
| Leave a station vacant | No player earns wages for that time. | With NPCs enabled, pay for uncovered position time. With them disabled, the crew must cover the gaps. |
| Train | Practice and rehearsal give no task wages. | Closed training has no NPC payroll. Open practice can still occupy a table and reduce sales. |
| Close and settle | The report shows personal wages and tips. | Sales less operating costs, player wages, NPC wages, cleanup and exceptional costs determine operating profit. Cash left after loan payments stays with the business. |

The owner selects a regular job. Ownership grants control over the business and carries the debt. An owner who works the floor earns the same pay for that work as anyone else. Selling another meal builds restaurant funds, while the crew keeps personal earnings and pays for its own clothing and transport.

**Tips.** A visit weighs service three times as heavily as food. The tip ranges from 0% to 20%, with a 30% exception for friends. Finishing someone else's check alone cannot take credit for their whole table. An eligible server must be working that job. The guest's own account cannot earn the tip. Tip sharing is a calculator experiment only.

**Time.** Manual shifts use elapsed time, including opening prep. Of the previous $310 hourly allowance, $77.50 remains the operating base and $232.50 represents a fully NPC-staffed hour. Four of nine slots for one hour cost $103.33. The nine positions cover two servers, two host/bussers, two cooks, a chef, a dishwasher and a manager. Closing labor is billed separately. Background days retain their staffing estimate. An outstanding loan can draw up to $250 per manual shift, prorated for less than an hour and capped by available cash and remaining debt.

## Reference hour

Five friends each complete six paid tasks averaging 80. Four NPCs fill the gaps. Assume an ordinary hour, 24 paying guests, neutral menu pricing, demand 80, cost index 75, supply pressure 35 and $34 cleaning. The owner is one of the five. This is a controlled example for tuning. Real shifts also depend on menu, stock, available seats, visit lengths, equipment, guest care and mistakes.

| Restaurant | Amount |
| --- | ---: |
| Sales | $712.08 |
| Food, operating costs and cleaning | −$403.45 |
| Five players | −$117.00 |
| Four NPCs | −$103.33 |
| **Operating profit** | **$88.30** |
| **12 such shifts less $500 example monthly upkeep** | **$559.60** |

Holding the workload constant, 19 guests cover this hour and 22 cover the monthly bills. With at least $3,000 in outstanding debt, it takes 36 guests per shift to fund all 12 full installments plus upkeep. At 24 guests the monthly cash shortfall would be $2,440.40 before any limit on collections. The planner shows the funding gap even when the live business would have to carry debt forward.

| Worker with first car and $190 outfit | Earnings per hour | Shifts to fund upkeep | After 12 shifts and upkeep |
| --- | ---: | ---: | ---: |
| Worker without tips | $23.40 | 19 | −$159.85 |
| Server handling half the checks at 4/5 | $69.84 | 7 | +$397.43 |

The $5,000 starting balance leaves $810 after that outfit and the $4,000 car. Their combined full-month upkeep is $440.65. The bike preserves cash but costs 15 Physical Health at clock-in and has no XP bonus. The calculator assumes full months of ownership and a fixed average check for tips. In play, upkeep is prorated and tips round per table.

## Next balance decisions

1. **Make support jobs viable.** Run the same dinner with the same five workers rotating jobs. Log active minutes, task completions, tips, and income after upkeep. A worker doing a full shift of essential dish or prep work should be able to maintain the entry car in 12 ordinary shifts. At this outfit cost that takes about $36.73 per shift. Measure actual work rates before raising pay.
2. **Preserve the value of good service.** Try 20% sharing in the calculator. With two equal sections and three support workers, each server would keep $40.87 in tips and each support worker would get $3.72. That alone leaves support pay short. Next compare a small guaranteed minimum for productive staffed time against different rewards for long tasks. Keep individual table performance for loot. Test a player who stays idle for the hour.
3. **Avoid paying for busywork.** Compare a team that keeps the room clean with one that repeatedly creates and cleans spills. Track earnings per active minute and the house cost of each event. Test handoffs, retries, rejected actions, disconnects and two simultaneous claimants. Separate credit for contributing to a long task from the single completion payment before adding any more bonuses.
4. **Test financing against actual throughput.** Compare a new financed café, a paid-off diner and an upgraded restaurant over a real calendar month. Include closed days, unattended open days, stock orders, spoilage and the cost of the final cleanup. If a viable café can never service its loan, trial a payment tied to operating surplus with unpaid principal carried forward. Keep missed months and insolvency visible.
5. **Give the owner one useful decision at a time.** During prep show the cost of filling vacancies and likely break-even guest count. At close compare the forecast with paid guests and highlight the largest difference. Leave detailed figures in the optional plan and report.

## Reproduce and maintain

The planner runs offline without a save or account. Its examples hold throughput constant when changing wages or staff. It does not simulate a whole region, extra calendar days, or changes in customer demand. Use [settlement](../apps/server/src/settlement.ts), [shift work](../apps/server/src/shift-loot.ts), [tips](../apps/server/src/server-tips.ts) and [service](../apps/server/src/live-service.ts) for the live rules. Rebuild the embedded rules after changing them.

```sh
npm run build:server
node tools/playtest/economy.mjs
node tools/playtest/economy.mjs --check
node --test tests/spilled-food.test.mjs tests/host-service.test.mjs tests/server-tips.test.mjs tests/settlement.test.mjs
```

Use the first command and the check alone to detect stale embedded rules. The checks compare 30 staffing and guest combinations, debt service and proposed tip splits. The shift tests verify that a worker changing roles retains earned pay and closing twice posts a single charge.

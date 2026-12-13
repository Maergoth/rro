# Owner playtest · When to stop seating

During a funded dinner, leaving the doors open earned the most cash but sent 21 guests home unfinished. Stopping two minutes early gave the crew enough time to finish every check in that run.

## Decisions on the floor

Choose a floor job in Group up or from My restaurant. A new crew sees suggestions for uncovered stations. The proprietor keeps the owner controls while earning the chosen job’s duty bonus. See the [working-owner playtest](LEADERSHIP-AUDIT.md#working-owner).

The [Bureau of Labor Statistics](https://www.bls.gov/ooh/management/food-service-managers.htm) describes managers coordinating the kitchen and dining room, managing cash and pitching in during a rush. [O*NET](https://www.onetonline.org/link/summary/11-9051.00) also links staffing decisions to financial oversight, deliveries and inventory. The game puts those decisions in the existing shift. The optional two- and five-minute windows are game tuning.

1. **During prep**, compare the saved menu with ready portions. Use stock carried over from an earlier shift, ask the Chef for help or order what the team needs. The old budget exercise paid for three answers and changed no purchases. Live service has retired it.
2. **Open Shift plan** for sales, costs and the cash estimate. A negative opening result includes the whole booking’s overhead. Paid guests arrive on the report as tables finish. Service costs include the value of ingredients used. The cash estimate accounts for the loan payment and ingredients that have already left the till. Future sales, inspection results and overtime can move the estimate.
3. **Set a pace.** Open accepts up to eight parties, Limit to 3 slows new arrivals, and Pause lets the crew finish seated tables while other restaurants compete for new guests. The Owner can lead while covering another job. A Manager on duty can run the same plan.
4. **Choose a cutoff if useful.** Off is the default. Two or five minutes before closing, the host stops admitting new NPCs and visiting players. Current guests keep their seats. Clearing a stop after it fires leaves seating paused. Choose Open or Limit to 3 to resume. Operating costs still run for the booked time.
5. **Cover a real job** when a colleague falls behind. The task uses its own skill, gear and XP. A proprietor on Owner duty who takes a scored action earns access to the Owner offer pool if that was their first manual score of the shift. Existing performance and worked-hour rules apply. Changing settings, watching the plan or purchasing supplies earns no offer.

At settlement the actual proprietor earns 10 Owner Fundamentals XP, 10 Owner role XP and 11 character XP once if they worked at least half the booked time in any staff job, served paying guests and finished with a positive service result before loan repayment. Multiple clock-ins add together across jobs. Training, a loss, an empty room and time spent in overtime cannot qualify on their own. A Chef buying the ingredients leaves the Owner eligible.

## Replay evidence

Each run used an isolated, newly financed Mid-Atlantic restaurant, one hour beginning at 6 pm local time, five minutes of prep, 430 burger portions, soda, standard prices and NPC station staff. The owner stayed on duty, made no scored inputs and clocked out at closing. The accelerated server accepted one-second ticks. Treasury change includes the opening purchase, loan payment and relief at close.

| Stop before close | Last seating took effect | Tables paid | Guests paid | Unfinished parties | Change in treasury |
| --- | --- | ---: | ---: | ---: | ---: |
| Off | Open until close | 314 | 803 | 6 | +$2,554.63 |
| 2 minutes | 58:00 | 306 | 788 | 0 | +$2,458.76 |
| 5 minutes | 55:00 | 295 | 754 | 0 | +$2,305.22 |

The two-minute cutoff came with seven active tables and 765 paid guests. Another 23 guests finished before closing. All three profitable shifts earned the owner milestone and zero purchase offers. The previous build offered two purchases after the opening quiz alone.

Party sizes, inspections, demand and NPC performance can differ between runs. These are examples under unusually generous opening stock. The NPC crew can handle many more tables than the [five-role crew](CREW.md). Use the team replay to judge pressure on people. The strongest next check is a short-stock crew with slow grill orders comparing relief costs and lost checks before deciding when to stop.

## Reproduce

```sh
npm run build:server
node --no-warnings tools/playtest/owner.mjs 0
node --no-warnings tools/playtest/owner.mjs 2
node --no-warnings tools/playtest/owner.mjs 5
node --no-warnings --test tests/seating.test.mjs tests/shift-prep.test.mjs tests/shift-loot.test.mjs
node --no-warnings tools/three/stock-fixture.mjs --render
```

The last command uses Godot from the GODOT environment variable or PATH. It runs in a disposable profile and saves the Shift plan view to `run/models/career-stock-shift-plan.png`.

The client sends `shift.seating` through the normal one-second input batch with either `limit` (8, 3, 0) or `lastSeatingMinutes` (0, 2, 5). The server derives admission from the saved booking deadline and checks the regional draw and direct guest arrivals. Leads receive `balance` on employee views. Estimates can lag by five seconds. Closing recomputes from live records inside the settlement transaction.

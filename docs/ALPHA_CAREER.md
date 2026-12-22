# Alpha 2 career and money checks

These tests use temporary SQLite worlds, disposable accounts and an accelerated clock. They exercise the career HTTP routes over loopback and the server's own shift, order, payroll and calendar code. The Godot checks use those responses with an isolated profile in headless mode. They check scene state and controls. They do not measure rendering or Internet latency.

## CHAR-01 and CHAR-02 · Starting and returning

Two new accounts complete character creation, visit the vehicle lot, rent a studio, enter the house, buy gear, locate a vacancy, park at the restaurant, apply and clock in. Each signs in again after a server restart before buying transport, then after paying for housing but before entering the front door. The first return resumes vehicle selection. The second returns to that character's address. A stale price or repeated purchase leaves the account balance unchanged. Attempting to start work before being hired fails.

| Added points | Physical | Mental | Walking speed | Pen quote and debit |
| --- | ---: | ---: | ---: | ---: |
| 2 Stamina, 2 Dexterity, 1 Luck | 110/110 | 100 | 1.06× | $9.00 |
| 2 Intellect, 3 Charisma | 100 | 110/110 | 1.00× | $8.46 |

The Godot check reads the HUD text, takes a movement step from each actual floor snapshot and presses the gear button in the shop. The second build saves 6%. [Attribute tests](../tests/attributes.test.mjs) cover the 126 legal allocations and reject invalid builds. [Household checks](../tests/household.test.mjs) exercise lifting, pouring, dispatch and order taking, along with the 1.30× movement and 20% discount caps. [Visual task tests](../tests/visual-tasks.test.mjs) confirm that a softened mistake still incurs a penalty.

## CHAR-03 · One skill web

A Server starts with Steady Pour and earns 940 job XP from 47 guest drink tickets. The worker spends two points on Drink Forgiveness and its extra use, then learns the four skills from Measured Pour to Steady hands in Bartender. This grants 1 Dexterity and 15 Mental Health. The last three job points open the path to Zen in Chef. The worker spends the point from 1,460 personal XP on Zen and closes the panel before the server replies. The saved character ends at level 11 with no banked points.

Run `node tools/three/duty-character.mjs` after compiling the server and setting `GODOT`. The [headless client check](../tools/three/check-duty-character.gd) checks all 694 skills, the endpoints and spacing of the 666 prerequisite lines, mouse and keyboard navigation and a double click that spends only one point. [Server tests](../tests/starter-ranks.test.mjs) cover reaching level 694 and reopening saved characters.

## CHAR-04 · Correcting a drink handoff

One server gives a drink to the wrong person at a two-top in practice, then repeats the error in service. Practice identifies the right seat and leaves customer mood, service XP and tips unchanged. In the live round the guest reacts, the handoff costs time, and satisfaction falls. The test settles the check, verifies the greeter’s tip against the actual service and food ratings, and reads the end-of-shift review. The guest says “Someone else got my drink.” The headless client checks the coaching text and verifies that live play hides the task score.

## PAY-02 · Earning a first upgrade

With family housing and a bike, each character starts the pay test at $0. All seven workers take jobs at one player-owned restaurant with an installed bar. NPC employers reserve Chef and Manager for promoted employees. At these rates the cheapest useful permanent purchase is a Balanced Service Pen. It costs $9, adds 7.5 Intellect in each tested loadout and carries $0.18 monthly upkeep. The test buys and equips it with base pay alone and checks its effect on the duty. Each time shown is the earliest whole minute after the 2% household contribution, rounded in cents per paycheck.

| Duty | Hourly | Minutes | Gross | Take-home | After purchase |
| --- | ---: | ---: | ---: | ---: | ---: |
| Chef | $40 | 14 | $9.33 | $9.14 | $0.14 |
| Manager | $38 | 15 | $9.50 | $9.31 | $0.31 |
| Cook | $34 | 17 | $9.63 | $9.44 | $0.44 |
| Dishwasher | $34 | 17 | $9.63 | $9.44 | $0.44 |
| Bartender | $32 | 18 | $9.60 | $9.41 | $0.41 |
| Host / Busser | $30 | 19 | $9.50 | $9.31 | $0.31 |
| Server | $15 | 37 | $9.25 | $9.06 | $0.06 |

A second comparison uses six shifts of 55 minutes in April after move-in and the car down payment. A starting server keeps **$80.82** of $82.50. An experienced chef at a posted $50/hour earns $274.98 and keeps **$114.58** after four $28 rent renewals, $28.15 car upkeep and a $20.25 loan payment. The owner sets the higher wage.

A zero balance in May ends the lease and leaves the missed installment outstanding. Returning to the home restores family housing. Two more shifts provide $89.82 after contributions. The next statement collects one $20.25 installment and $28.15 upkeep, leaving **$41.42**. Repeating month close never posts another payment.

## PAY-03 · Close the books

At a player-owned restaurant open **Ledger → Shift reports** on the company computer. Owners can compare the seven latest completed shifts. **Transactions** or Back returns to the ledger. The first report requires a shift opened and closed after the update so it can include a measured opening balance. The test also verifies that an outsider cannot read the reports, change wages or turn staffing on or off.

The same manager opens two copies of Briar Hill, each with a premium house main and soda, a $16 server rate, five minutes of prep and 48 minutes of service. The manager orders the same stock, wastes one portion preparing tomatoes and leaves both two-tops to the floor staff. Each room receives four customers. The first has no floor staff. The second can hire NPCs. Here is one run, with wages and expenses shown as positive costs.

| Item | NPCs off | NPCs on |
| --- | ---: | ---: |
| Opening cash | $8,000.00 | $8,000.00 |
| Supplies during the shift | $86.50 | $86.50 |
| Settled covers | 0 | 4 |
| Sales | $0.00 | $138.32 |
| Crew pay | $33.57 | $33.57 |
| NPC pay | $0.00 | $206.70 |
| Closing relief | $1.50 | $0.00 |
| Other costs | $102.91 | $162.43 |
| Loan payment | $220.83 | $220.83 |
| Closing cash | **$7,554.69** | **$7,428.29** |
| Prepaid food used | $0.00 | $3.50 |
| Prep waste | 1 portion, $0.20 | 1 portion, $0.20 |
| Shift result | −$137.98 | −$267.88 |

The staffed room served four more diners and earned $138.32 more. That fell short of the $205.20 in extra labor and $59.52 in other costs, leaving $126.40 less cash. The shift result counts prepaid food used and any guest care costs, and excludes loan payments. Waste shows the value of discarded stock. It was already paid for. Both rooms lost money under deliberately low demand. Orders and tip outcomes can vary between runs. The checks compare the actual reports with pay receipts, ledger entries, daily totals and the closing treasury, including a second close attempt.

## PAY-04 · Change employers across month end

Two NPC employers run on April 29 and 30. Each worker resumes mid-shift and the close request repeats. The struggling employer starts $2,000 in debt, with a 2.5 rating and no arrivals. The other starts with $12,000 and receives three pairs per shift. Both pay staff. This scenario checks solvency, closure and recovery with controlled demand. It does not predict long-term margins.

| Day | Struggling venue cash | Status | Solvent venue cash | Sales that day |
| --- | ---: | --- | ---: | ---: |
| April 29 | −$2,341.18 | Active | $11,426.18 | $70.91 |
| April 30 | −$2,682.45 | Closed | $10,994.42 | $193.18 |

The $2,500 debt threshold releases the server and records the reason. Two 50-minute shifts pay $24.50 after household contributions. Starting from $4,991 after buying the pen, the worker signs in again on May 1 after a database restart. The pen stays equipped, prorated upkeep costs $0.01 and the worker joins the solvent employer. A one-minute shift pays another $0.24 net. Closing cash is **$5,015.73**. The new job clears the closure message. Repeated calendar updates leave the second venue’s recorded sales and bartender dividend unchanged.

## Run these checks

The owner report was also inspected in an isolated 1600 × 900 OpenGL replay on a GeForce RTX 5090. Both the empty and staffed shift showed the loss, staffing, costs and closing cash without clipping. To save data for an explicitly requested visual review, set `RRO_REPORT_REPLAY` to a writable JSON path during the economy test. The Godot check reads that file through `RRO_CAREER_CAPTURE` and saves images next to it in rendered mode.

From the repository root in PowerShell, point `RRO_CAREER_GODOT` at a local Godot console executable to include the client checks. Omitting it skips those checks.

```powershell
npm.cmd run build:server
$env:RRO_CAREER_GODOT = "$PWD/run/godot/Godot_v4.4.1-stable_win64_console.exe"
node --test tests/alpha-career.test.mjs tests/alpha-economy.test.mjs
```

[Career checks](../tests/alpha-career.test.mjs) and [economy checks](../tests/alpha-economy.test.mjs) share a [temporary server](../tests/alpha-career-world.mjs) and a [headless Godot check](../tools/three/check-alpha-career.gd). Money in test diagnostics is in cents.

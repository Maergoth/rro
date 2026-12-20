# From opening checks to the last rack

**Design goal.** Let five friends follow one table through the restaurant. A player who finishes a ticket should see who can act next and what is still waiting. Keep the seven roles, [16 ticket challenge kinds](../ACTIVITIES.md#activity-directory) and [five weighted stats per role](../CAREER.md#draft-a-starting-build). **Career** marks implemented rules. **Build** marks recommendations.

## What happens in a restaurant

These are examples of full-service workflows. The sources describe operations. The game rules below are design choices.

| Stage | Observed handoff |
| --- | --- |
| Before opening | A receiver compares a delivery and its invoice with the order, records discrepancies and sends accepted goods to storage. The kitchen organizes prep around the menu and service period. [BCcampus, receiving and invoices](https://opentextbc.ca/basickitchenandfoodservicemanagement/chapter/basic-inventory-procedures/) and [Australian cook training, sections 1–2](https://training.gov.au/TrainingComponentFiles/SIT/SITHCCC043_R1.pdf#page=3). |
| Ready the room | Opening checks cover equipment, supplies and work areas. Supervisors judge workloads and delegate. [Food Standards Agency opening and closing checks](https://assets.publishing.service.gov.uk/media/69c5578b432177621536093a/sfbb-management-01-opening-closing-checks__1_.pdf#page=1) and [hospitality supervision, section 2](https://training.gov.au/TrainingComponentFiles/SIT/SITXMGT004_R1.pdf#page=3). |
| Seat and serve | Staff seat a party, verify its order, relay requests, collect and check prepared dishes, deliver them and check back. A table and seat reference keeps courses connected to diners. [Australian table service training, sections 2–4](https://training.gov.au/TrainingComponentFiles/SIT/SITHFAB034_R1.pdf#page=3) and [NSW Education, service sequence and order taking](https://education.nsw.gov.au/content/dam/main-education/teaching-and-learning/curriculum/vocational-education-and-training/sithfab206-serve-food-and-beverage-lw.pdf#page=32). |
| Clear and turn | Clearing happens between courses as well as at departure. Washing returns serviceware to use while other tables still need it. The account, payment and farewell finish the guest's visit. [NSW Education, sequence of service](https://education.nsw.gov.au/content/dam/main-education/teaching-and-learning/curriculum/vocational-education-and-training/sithfab206-serve-food-and-beverage-lw.pdf#page=32) and [BCcampus, dishwashing procedures](https://opentextbc.ca/foodsafety/chapter/workplace-sanitation/). |
| Close and hand over | Storage, waste, surfaces, floors and washing up remain after service. Managers reduce staffing as demand falls, check assigned work before staff leave and pass on unresolved issues. [Food Standards Agency closing checks](https://assets.publishing.service.gov.uk/media/69c5578b432177621536093a/sfbb-management-01-opening-closing-checks__1_.pdf#page=1), [Nebraska Extension manager checklist, p. 10](https://food.unl.edu/sites/unl.edu.ianr.extension.food/files/media/file/restaurant-editable-checklist.pdf#page=10) and [cook training, section 3](https://training.gov.au/TrainingComponentFiles/SIT/SITHCCC043_R1.pdf#page=3). |

## Priorities for play

### 1. Follow one order through the rush

**Career.** A [party](../../apps/server/src/live-service.ts) can generate separate tickets by course, seat and station. The [Bartender](BARTENDER.md) can mix drinks at the same time as a server pours at the fountain. Preserve progress through handoffs. A single guest review follows service, including any requests that outlast the meal.

**Build.** Keep the party ID as the key. A table label can recur. Carry one dish icon, seat reference and order detail through the existing ticket context. Use them to draw the next challenge. Preserve its server-generated correct answer when changing the illustration.

- **Host / Busser** plays **Find a table**. Show the actual party size. Finish with “T4 seated · Server next.”
- **Server** uses **Take the order** and **Pour drinks**. Use the request already on the docket for later prompts. A checkback can ask which pictured dish belongs to this guest. At payment, present three checks and reuse the single-choice input. Keep the same activity ID and XP branch.
- **Cook** plays **Work the grill** for the requested dish. **Chef** plays **Check the plates** against that order. **Server** sees the approved dish in **Load the tray**. Compare [each plate’s time under the lamp](../ACTIVITIES.md#the-table-and-the-plate) with the recipe’s delivery target. Show “T4 ready · Server pickup” while a separate rival request competes for attention.
- **Host / Busser** finishes **Clear the table**. Display “T4 reset · Review posted.” At the eight-party limit this also makes room to compete for the next arrival. The region can still send that party elsewhere.

**Test.** Run two parties with the same visible table label. Return the first tray after one step and finish a rival request for the other party. Neither action may advance the wrong meal. Resume the tray with the first score intact. Confirm one review per completed reset. Compare covering the tray against defending the rival request first using the same deadlines.

### 2. Show the cost of dirty dishes while the kitchen can still respond

**Career.** Delivered meals and kitchen work create dirty dishes throughout service. Affected Cook and Chef tickets show the [current kitchen deduction](../../apps/server/src/cleanup.ts). **Wash the dishes** and **Sort the rack** clear dishes. On plates and spills, drag the sponge over every spot in any order. There is no timeout. A faster wash can clear more dishes, reducing kitchen pressure and [overtime](../ACTIVITIES.md#cleanup-and-operating-costs). **Sort the trash**, **Mop a spill** and **Maintenance** address their own queues.

**Feedback.** Each completed load shows the amount cleared and any points restored to Cook and Chef. At closing, compare the estimate for hiring relief to the running clock.

**Test.** With only 46 dishes outstanding, the kitchen loses one point. A scrub at quality 60 clears 20. At 26 dishes the deduction is zero. Compare an identical Cook action before and after. Keep other modifiers fixed and avoid the score cap. The second scores one higher. Never add a separate supply bar or halt the kitchen.

### 3. Let a Manager point out the best use of a spare worker

**Career.** On Manager duty, choose an unclaimed ticket and select [Call for help](../../artwork/review/career-manager-call.png). A free worker who can see the ticket gets a 20-second suggestion. Selecting it previews the job. The worker decides whether to cover. Cancel, redirect or let the request expire. Claiming the job clears the request. The separate **Lineup drill** teaches who works where.

**Build.** Compare one visible call with relying on the crew to spot the queue alone. Measure how often an at-risk plate reaches the table before losing quality. Award no XP for sending calls.

**Test.** Two helpers select the same suggestion. One claims it, the other stays free. A suggestion cannot take a player off their station, extend a due time or consume a perk.

### 4. Play exceptions at opening and make the closing bill legible

**Career.** A titleholder can choose a floor job and keep the business controls. The desk is optional. The Chef can order ingredients and the Manager can stock the closet. Delivery and upgrade drills stay in practice. At last call, the crew sees outstanding cleanup and the cost per minute. Workers can finish a batch or clock out. The exit summary shows the cost. Relief handles leftover work after everyone leaves.

**Build.** Surface a delivery mismatch only when a supplier order needs attention. Point **Cook** or **Chef** to **Prep the order** when a prep job is waiting. Routine checks resolve in the background. Put the largest avoidable delay on the receipt as a hint for the next opening.

**Test.** Leave one spill at closing in a live walking shift. Leaving immediately costs $1.50 in relief. A Host staying at $30/hour costs $2.50 per minute including the facility. Finishing and clocking out in 20 seconds costs $0.84 after separate rounding. At 36 seconds the choices cost the same. Reopening the receipt changes neither balance.

## Keep the interface small

Use a table or house icon, one short action and one consequence on the existing ticket. Include a deadline only where time matters. Keep the next station visible in the result. Queue changes never open a game. **Return ticket** or **Esc** preserves committed work. Reuse the task role's existing scoring, assistance and XP rules. Show the owner the effect on arrivals, reviews and the closing bill. Keep intermediate calculations in tests and diagnostics.

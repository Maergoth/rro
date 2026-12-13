# From opening checks to the last rack

**Design goal.** Let five friends follow one table through the restaurant. A player who finishes a ticket should see who can act next and what is still waiting. Keep the seven roles, [17 games](../ACTIVITIES.md) and [five weighted stats per role](../CAREER.md#draft-a-starting-build). **Career** marks implemented rules. **Build** marks recommendations.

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

**Career.** The [live party sequence](../../apps/server/src/live-service.ts) has 12 stages and one final review. The crew can filter the queue, follow the table and see the next station. A party can carry a separate paid rival request. A ticket can change hands after a step.

**Build.** Keep the party ID as the key. A table label can recur. Carry one dish icon, seat reference and order detail through the existing ticket context. Use them to draw the next challenge. Preserve its server-generated correct answer when changing the illustration.

- **Host / Busser** plays **Find a table**. Show the actual party size. Finish with “T4 seated · Server next.”
- **Server** uses **Take the order** and **Pour drinks**. Use the request already on the docket for later prompts. A checkback can ask which pictured dish belongs to this guest. At payment, present three checks and reuse the single-choice input. Keep the same activity ID and XP branch.
- **Cook** plays **Work the grill** for the requested dish. **Chef** plays **Check the plates** against that order. **Server** sees the approved dish in **Load the tray**. Show “T4 ready · Server pickup” while a separate rival request competes for attention.
- **Host / Busser** finishes **Clear the table**. Display “T4 reset · Review posted.” At the eight-party limit this also makes room to compete for the next arrival. The region can still send that party elsewhere.

**Test.** Run two parties with the same visible table label. Return the first tray after one step and finish a rival request for the other party. Neither action may advance the wrong meal. Resume the tray with the first score intact. Confirm one review per completed reset. Compare covering the tray against defending the rival request first using the same deadlines.

### 2. Show the cost of dirty dishes while the kitchen can still respond

**Career.** Arrivals and preparation create work throughout service. Affected Cook and Chef tickets show the [current kitchen deduction](../../apps/server/src/cleanup.ts). **Wash the dishes** and **Sort the rack** clear dishes. On plates and spills, drag the sponge over every spot in any order. There is no timeout. A faster wash can clear more dishes, reducing kitchen pressure and [overtime](../ACTIVITIES.md#cleanup-and-operating-costs). **Sort the trash**, **Mop a spill** and **Fix the washer** address their own queues.

**Build.** Offer a single reason beside the corresponding **Dishwasher** job, such as “Wash dishes · Helps grill and pass.” When the deduction changes, show the result on the completed ticket, for example “Kitchen penalty cleared.”

**Test.** With only 20 dishes outstanding, the kitchen loses one point. A dish ticket at quality 60 clears five. At 15 dishes the deduction is zero. Compare an identical Cook action before and after. Keep other modifiers fixed and avoid the score cap. The second scores one higher. Never add a separate supply bar or halt the kitchen.

### 3. Let a Manager point out the best use of a spare worker

**Career.** The Manager ranks three urgent jobs in **Direct the rush** and matches a coworker to a request in **Call for help**. Both award a phase score. Players retain control of their tickets.

**Build.** Use snapshots of actual station deadlines when enough offers exist. Follow a correct call with one optional crew message naming the job. For example, “Server needed · T4 pickup · 12 s.” Selecting it previews that ticket. **Start cover** still shows the cost and requires the helper's decision. Drop the suggestion when claimed or completed. Keep NPC coverage and the normal queue available.

**Test.** Two helpers select the same suggestion. One claims it, the other stays free. A suggestion cannot take a player off their station, extend a due time or consume a perk.

### 4. Play exceptions at opening and make the closing bill legible

**Career.** The worker on **Owner** duty plays **Check the delivery** and **Plan an upgrade** for a score. Only the titleholder authorizes real purchases. At last call, the crew sees outstanding cleanup and the cost per minute. Workers can finish a batch or clock out. The exit summary shows the cost. Relief handles leftover work after everyone leaves.

**Build.** Surface a delivery mismatch only when a supplier order needs attention. Point **Cook** or **Chef** to **Prep the order** when a prep job is waiting. Routine checks resolve in the background. Put the largest avoidable delay on the receipt as a hint for the next opening.

**Test.** Leave one spill at last call. If everyone leaves, 36 seconds of relief at $2 per facility minute costs $1.20. If one worker stays, the extra $1 per worker minute brings the rate to $3 per minute. Finishing and clocking out within 20 seconds costs $1.00. At 24 seconds the costs match. Compare overtime alone, since only a human completion can earn personal pay and XP. Reopening the receipt changes neither balance.

## Keep the interface small

Use a table or house icon, one short action and one consequence on the existing ticket. Include a deadline only where time matters. Keep the next station visible in the result. Queue changes never open a game. **Return ticket** or **Esc** preserves committed work. Reuse the task role's existing scoring, assistance and XP rules. Show the owner the effect on arrivals, reviews and the closing bill. Keep intermediate calculations in tests and diagnostics.

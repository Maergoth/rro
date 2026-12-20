# What should the crew do next?

**The Server had 585 finishes in a dinner shift. The Chef had 101. The Manager had one assigned drill.** A Manager can respond to live complaints, limit admissions or ask someone to cover. The best next experiment is moving one *real* responsibility off a busy Server while keeping direct service simple for a new player.

[Original 89-ID replay](ACTIVITY-COVERAGE.md) · [Host and Server research](FRONT-OF-HOUSE-AUDIT.md) · [Kitchen and dish research](KITCHEN-AUDIT.md) · [Leadership research](LEADERSHIP-AUDIT.md)

These scripted runs used the earlier roster with an Owner duty. The December 20 build has [88 working activity IDs](../ACTIVITIES.md#activity-directory), including ten for [Bartender](../design/BARTENDER.md). A titleholder now fills an ordinary duty. The [latest service results](../performance/SERVICE-CAPACITY.md) use different scenarios. Keep the original table counts and timings with their original roster.

## First shift

[Find work](../../artwork/review/career-district-jobs.png) → accept a posted job → clock in → equip or [sit down to train](../ACTIVITIES.md#train-during-open-service) → [watch the line enter](../../artwork/review/career-npc-prep.png). An NPC employer usually has one or two entry jobs. A filled opening disappears. An alternate duty unlocks here after 200 job XP and an average of 80% on up to ten recent matching tickets. The employee can cover another station in the meantime. Player-owned houses choose their own duties and can turn NPC help off.

The first employee at an inactive venue gets the entire booking. At 4:59 the two waiting groups have zero tickets and occupy zero seats. At 5:00 the first two can enter. At 5:10 the next three can follow. A training-only hour clears the queue. An employee joining an active team gets the same clock as everyone else.

Idle rivals compete for the district’s finite demand. The closest three idle rivals of each active restaurant can draw customers. Overlapping shortlists count each rival once. An idle winner updates one counter instead of creating individual tables and staff work. Previously counted guests stay in the same five-minute pool when a restaurant changes status.

## Role decisions

The **first two decisions** are in the build. Owners can work the floor and retain the business controls. Each plate can lose quality, and a diner’s private standards and the Cook and Chef scores determine whether it comes back. A replacement uses available stock and keeps the original recipe target. A secondary order starts a new target. The meal is billed once.

| Role | Play this now | Next decision to test | What would justify keeping it |
| --- | --- | --- | --- |
| Server | Greet, pour, take the order, load actual plates, check back and collect the tip. | **Keep soda direct. Send only mixed drinks to a shared bar ticket?** The Server can make it solo or take a finished glass on their next trip. | A helper earns mixing credit. A pickup alone cannot take the lead or duplicate a drink. Track time to first drink and missed table calls. |
| Chef | Plate completed pans and read the oldest plate on the pass. | **Give the Chef a four-second visual head start?** Leave immediate cover possible and highlight a waiting pickup for helpers after four seconds. | Fewer contested claims without more quality loss. Keep cover visible immediately if no Chef is staffed. |
| Cook | Slice, select a cut, juggle heat and time a pair to finish together. | **Show reserved portions beside ready stock?** For example, “5 ready · 4 promised.” | Fewer stockouts without extra spoilage. Keep future arrivals uncertain. |
| Host / Busser | Seat a party, bus the remaining dishes and wipe places. A spotless table only needs a runner. | **Suggest a different table only when it protects scarce seating?** Two guests could take the last four-top while a two-top is free. | A larger party can get in. One suitable choice takes no extra click. |
| Dishwasher | Choose between a fast rack and scrubbing a load that includes pans. Compare the next delay with cleanup pay. | **Show how many pans would remain after each load?** | A new player can predict when to scrub or cover another job. No timer, filler task or new stat. |
| Manager | Give an apology, authorize a house credit, pause seating or request cover on a real ticket. | **Grant one capped leadership award for a good staffed hour?** Include clean hours without complaints and count free recovery equally. | Starting complaints, spending more money and repeatedly requesting help must never earn more XP. |
| Owner | Work a station, change the menu, set capacity or use spare stock when burgers run low. | **Keep the desk optional and show one avoidable loss at close?** Compare wasted stock, overtime and lost covers using the ledger. | The crew can name one purchasing or staffing change for tomorrow. Avoid required paperwork. |

## Real-time course pacing

A subsequent scripted one-hour dinner replay used `--all-roles --full --rush --adaptive --coordinated` with [8-minute starters and 15-minute mains](../design/SERVICE_RECOVERY.md#course-pacing). The crew delivered 112 courses, including 3 starters. The slowest delivery took 67.2 seconds. None crossed the wait threshold. In contrast, 26 lost quality on the pass. Automated inputs finish quickly. Check with a human crew whether keeping several plates hot provides enough pressure before tuning the wait rule.

The [paired-order test](../../tests/menu.test.mjs) takes a starter past 8 minutes, then uses nearly 15 minutes for the steaks. Neither incurred a wait loss. The [wait tests](../../tests/recook-flow.test.mjs) exercise the final millisecond of grace, the sharp rise and a late remake with only the difference charged.

## Four one-hour replays before the pacing change

Each replay used seven scripted workers in the same restaurant, one per base duty, and NPC replacements in unfilled seats. The workers chose from their own filtered views. The test submitted their actions together and advanced the real service by one simulated second. There were 300 seconds of prep and 3,300 seconds of service. Only the test controlled time. Lunch used paced arrivals. Dinner used a stock-sensitive seating policy. Each run scheduled an inspection at minute 30.

| Run | Paid reviews | Mean stars | Meals delivered | Past target | Lost quality | Contested claims |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Lunch | 55 | 4.40 | 67 | 0 | 3 | 60 |
| Lunch with coordination | 60 | 4.43 | 74 | 1 | 8 | 0 |
| Dinner | 91 | 4.36 | 107 | 18 | 16 | 48 |
| Dinner with coordination | 83 | 4.39 | 106 | 12 | 19 | 0 |

The coordinated Cook let a staffed Chef try plating first for four seconds. The Manager also used free apologies when useful. These were test strategies. The live game still resolves simultaneous claims by the earliest valid action. The two coordinated shifts had one walkout each. Attendance, guest mix and staff skill vary across runs. Treat the zero conflicts as a reason to test the cue with people, not a guarantee of higher sales.

**The first plate needed time to travel.** In a previous four-run sample, all 359 deliveries lost quality under a six-second allowance. With twelve seconds, 46 of 354 lost quality. Of those 354, 31 were past their table target and none were returned. These are different measurements and can overlap. A controlled 17-second hold with quality 85 or better triggered eight returns in 10,100 modeled budget and standards combinations at 3.5 stars and local demand 75. See the [curve and exceptional cases](KITCHEN-AUDIT.md). No real guest probabilities were measured.

**Coverage.** The four runs issued 4,535 tickets, including 4,332 scripted finishes, 196 other completions and seven expirations. Nineteen of 89 activity IDs occurred across 14 of 17 visual games. The separate drills, owner controls and compensation decisions do not generate normal service tickets. The remaining IDs need individual review before claiming full coverage. Scripted play verifies the rules and transitions. A person still needs to judge the gestures, clarity and pace.

## Replay from the repository root

```powershell
npm.cmd run build:server
node --no-warnings tools/playtest/crew.mjs --all-roles --full --paced --visit
node --no-warnings tools/playtest/crew.mjs --all-roles --full --paced --visit --coordinated
node --no-warnings tools/playtest/crew.mjs --all-roles --full --rush --adaptive --visit
node --no-warnings tools/playtest/crew.mjs --all-roles --full --rush --adaptive --visit --coordinated
node --no-warnings tools/playtest/role-report.mjs
```

Use `node --no-warnings --test` with the relevant paths below. These tests use disposable worlds.

- **Opening, work and promotions** — `tests/npc-shift.test.mjs`, `tests/npc-jobs.test.mjs`, `tests/npc-staff-settings.test.mjs`, `tests/working-owner.test.mjs`.
- **Market and visits** — `tests/market-estimates.test.mjs`, `tests/npc-walk-in.test.mjs`, `tests/shift-prep.test.mjs`.
- **Two diners, one remake** — `tests/plate-timing.test.mjs`, `tests/recipe-targets.test.mjs`, `tests/recook-flow.test.mjs`.
- **Cover, recovery and turnover** — `tests/manager-call.test.mjs`, `tests/service-recovery.test.mjs`, `tests/host-turnover.test.mjs`.

The [service reference](../ACTIVITIES.md) defines receipt fields. For admission, keep the public IDs stable from the line through the host ticket. Keep queue scheduling and the regional debit inside the server. For helpers, the station, level and current target are public. The simulation owns completion. No NPC should claim a player’s active ticket, reserve a table in prep or earn human promotion progress.

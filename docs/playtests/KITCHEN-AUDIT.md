# Kitchen playtest • 13 December 2026

The strongest decision was leaving one burger on the grill to start another. The weakest handoff came next. The Chef could see a partial order, but the crew had no way to tell which plate had waited longest.

## 1. Keep the grill hands-free and show what the pass needs

The house Cook started medium and medium-well patties at 5:19 and 5:22. The cuts were 6% thin and 6% thick. Pulls at 5:30 and 5:36 matched the targets by 99% and 98%. The first order reached pickup while the second needed plating. Covering Chef on the second gave 100% placement accuracy, an 18-point off-role deduction and 93% final quality. The tasting menu added separate baste and onion steps. These overlapping deadlines work well for experienced players and preserve a simple burger order. [O*NET describes cooks coordinating several dishes](https://www.onetonline.org/link/summary/35-2015.00). [Moby Dick’s expediter guide, p. 15](https://mobys.com/wp-content/uploads/Mobys-BOH-Training-Doc-2020.pdf#page=15) organizes pickup around timing and available hands.

**Implemented.** Cook, Chef and Server see actual plates waiting, oldest elapsed time and the next action. A partial double identifies the missing plate. Handoffs preserve the first cooked timestamp. Unfinished cook times remain hidden. Delivered drinks disappear from food ticket headings. See the [floor status](../../artwork/review/career-pass-queue.png) and [three orders on the pass](../../artwork/review/career-pass-progress.png).

**Two clocks now matter.** The guest’s target runs from order acceptance to table delivery. The [starter](../../artwork/review/career-recipe-target-training.png) gets 8 minutes and the [main](../../artwork/review/career-recipe-target-main.png) gets 15. Service starts losing points after 9:00 and 16:30 respectively. A new course or add-on starts a fresh promise. A remake retains the original clock and counts only the increase in wait loss. A late but freshly served order lost guest satisfaction with zero lamp loss in the replay.

Each plate starts its own clock when the final cooking stage ends. After 12s, it loses up to 30 quality points over twice its intended cooking duration, including cut thickness, requested finish and subsequent heat stages. Waiting to start the pan buys no extra grace. The pass shows the average loss on ready plates. Hover for individual losses. The Chef’s placement score stays separate.

**Good food usually stays on the table.** The same 17s wait reduced both burgers’ quality. Two guests with ordinary and high standards kept them. A second replay forced one diner to the maximum private standards value to exercise a rare return. With both diners equally demanding and the same 21s wait, only the badly cooked burger went back. The game uses the original Cook and Chef result when deciding tolerance so lamp loss counts once.

For a standard burger scoring 90 before its 17s wait, the 3.5-star, 75-demand sample fell from 938 returns to 8 per 10,100 possible draws. The 2.5-star, 65-demand sample gave 4, and the 5-star, 100-demand sample gave 15. These are the menu forecast’s 100 budget percentiles crossed with all 101 diner rolls, assuming a basic meal every budget can afford. A premium-only menu selects a different crowd.

For implementation, let `C` be the sum of the intended heat-stage durations in milliseconds, `S` the diner's private standards clamped to 0–100 and `Q` the rounded average of that plate’s cook and inspection scores before lamp loss. Missing scores use 90. The server checks the following once on delivery and keeps the threshold private.

```text
qualityFactor = 0.1 + 0.9 × clamp((Q − 45) / 40, 0, 1)
tolerance = min(1, (100 − S) / 4)²
returnAtMs = max(12000, C) + round(C × (7 − 4 × S / 100) × tolerance × qualityFactor)
sendBack = ageMs >= returnAtMs
```

For a standard 11.8s burger scoring at least 85, the threshold is 71s for a diner at 50, 51.176s at 92, 21.086s at 98, 14.242s at 99 and 12s at 100. Friends skip returns. The public quality loss still applies.

The remake reserved one patty and spent it once when heat started. The original $8 supplemental sale and single review held even when the replacement sat too long. Each plate gets at most one remake. Another party’s promised stock stayed protected. An extra burger could be returned on the same check.

## 2. Show demand before spending a whole cut

Three packages and two produce batches were ready at 1:05, leaving 235 seconds before doors opened. Each package produced five portions. Whole stock saved 20%, and the tasting ticket needed just two fresh cuts after advance prep. The board already shows ready stock and expiry. The missing information is how much is spoken for. [EPA’s waste guide](https://www.epa.gov/sites/default/files/2015-08/documents/reducing_wasted_food_pkg_tool.pdf#page=7) connects batch size and purchasing to waste.

**Next experiment.** Show “5 ready · 4 promised” only for real outstanding commitments. Count each unstarted plate once and release it on cancellation or fire. Keep future demand uncertain. Check whether cooks run out less often without more spoilage. Leave spare prep time free for equipment and team planning.

## 3. Keep the dishwasher’s choice tied to the next bottleneck

A quick rack cleared ten light pieces and left three pans for the next worker. The noon replay used five quick racks, cleared 323 pans, and ended with 22 dishes and 13 trash units. Staying 18 seconds cost $0.90 against $5.40 quoted for relief. Paid cleaning left 22.4 units of prep residue in a separate test. Six more uses opened one wipe, which restored the station. [O*NET’s dishwasher tasks](https://www.onetonline.org/link/summary/35-9021.00) similarly combine returning clean ware, kitchen support and surface care.

**Keep downtime available.** Check whether a new player can explain which load a rack leaves behind and when to cover prep. Add guidance only if that choice is unclear. A timed chore would compete with both.

## Evidence

The initial kitchen and sanitation pass ran 71 focused checks. `node tools/playtest/dish-solo.mjs --midday --cover` ran a separate hour. After tuning returns, `node --test tests/plate-timing.test.mjs tests/recook-flow.test.mjs` passed 13 checks, including seven service cases. `node tools/three/pass-fixture.mjs --render` verified four Godot role layouts, advancing clocks, average loss and the remake label. The server runs used isolated databases and scripted inputs. The rendered pass used staged orders. Neither measures human reaction time.

## Crew visibility

The [prep view](../../artwork/review/career-npc-prep.png) shows nine staffed NPC positions, a human manager and five guests waiting outside. The [service view](../../artwork/review/career-npc-service.png) shows the same coworkers after guests walk to their seats. Faces follow the district roster. Hover near a coworker’s head for name, role and level. Staff use open aisles and turn toward their work. Their movement is visual and never changes task timing.

`node tools/three/coworker-fixture.mjs --render` replayed server snapshots in an isolated Godot scene. The test staged a delivery assignment to check a tray-carrying server crossing the kitchen doorway, then replaced that slot with a human and turned off NPC staffing. It verified removal of the corresponding models and preservation of the human actor.

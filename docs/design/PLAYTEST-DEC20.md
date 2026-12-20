# December 20 playtest results

## Release and scope

[Windows playtest 50592022433-1](https://github.com/Maergoth/rro/releases/tag/playtest-50592022433-1) shipped both packages from [`b825853`](https://github.com/Maergoth/rro/commit/b8258538d66def92b3b265ed01026ce68c5f59a6). [Windows and Ubuntu CI](https://github.com/Maergoth/rro/actions/runs/50592022371) passed. The local suite passed 1,186 tests, with one optional voice-bank check skipped and tested separately. [GitHub built and smoke-tested both Windows archives](https://github.com/Maergoth/rro/actions/runs/50592022433). Both launchers and the update script responded to anonymous download requests. See the [checklist](../POLISH.md#december-20-status) for the two reopened issues, incomplete material checks and deferred Internet run.

| Area | What changed | How to check |
| --- | --- | --- |
| Client | The in-car controls, map and phone reflect the vehicle, passenger and current home access. The creator has clothing color channels, hex entry and a scrollable face picker. | [Shared ride and phone](../../tools/three/check-shared-ride.gd), [cabin](../../tools/three/check-car-cabin.gd), [roster](../../tools/three/check-characters.gd) |
| Client and server | Ordering groups ready seats. Rejected deliveries retain the drink. Partial service has a minute of grace. The pass can request a remake. Bartenders serve their own counter seats and the well holds eight glasses. | [Service replays](../performance/SERVICE-CAPACITY.md), [pickup](../../tests/drink-pickup.test.mjs), [recooks](../../tests/recook-flow.test.mjs), [bar](../../tests/bar-service.test.mjs) |
| Client and server | Carpool requests need consent. A passenger can open the map and phone. Friends can exchange messages and photos. Players can finance a house, build on a lot, pack items when moving and play for agreed stakes. | [Commute](../../tests/commute.test.mjs), [phone](../../tests/phone.test.mjs), [housing](../../tests/housing.test.mjs), [game rules](PARLOR.md) |
| Server | Character progression, bonuses and payments settle on the server. Movement can settle four times per second without accelerating the world clock. | [Rank tests](../../tests/starter-ranks.test.mjs), [payout tests](../../tests/service-bonus.test.mjs), [latency measurements](../performance/DEC20-SOAK.md) |

## What players will see

The character level counts ranks already learned. The first rank comes with creation. There are 196 passive and 12 active skills across seven jobs, with three ranks apiece. **One character can reach level 624.** The maximum follows the catalog. The separate equipment requirement still uses a role level. Earning XP and spending points are distinct actions.

* Earn one point for the corresponding tree every 100 tree XP. Each 1,000 personal XP adds a point usable in any tree. Matching duty, rested XP, travel and the best active dining bonus count toward personal XP.
* Starter and later purchases of the same skill share the three-rank limit. The upgrade recomputes the level, preserves learned skills and banked points, and credits personal XP milestones once. A draft reserves the starter level. Deleting a draft or starting over cannot recycle old earnings.
* A paid main at another restaurant grants 5% bonus XP for an hour. Pay at least $25 for 10% or $40 for 15%. Only a guest's own delivered, paid, unrefunded lines qualify. A smaller bonus cannot prolong a larger one. An account's own businesses and workplaces are excluded.

[Rank regressions](../../tests/starter-ranks.test.mjs) train every branch and spend every rank, migrate a veteran twice and roll back purchases. [Meal and payout tests](../../tests/service-bonus.test.mjs) exercise ledger matches, credits across midnight and interruption.

## Daily service bonus

The restaurant earns a base pool of **$100 per open hour**, prorated to the cent and capped at **$1,000 per world day**. Opening, locking and reopening use actual server times. Overlaps count once. A settled check is required that day. Prep, practice and an empty day produce no payouts. The day boundary uses the existing world calendar.

Verified reviews rank restaurants in the same region. First place gets the full pool, last gets 75% and intermediate places interpolate. Ties share a place. A restaurant without reviews places behind reviewed venues. If nobody has a review the full base applies.

The [server](../../apps/server/src/service-bonus.ts) records the number of duty slots when the doors open. While at least one human works, each interval contributes its duration times the greater of the configured slots or distinct workers. Each worker counts once in an overlap. The server divides that person's worked time by the total, rounds down to cents and caps their credit at $100 per hour worked. Unissued shares stay unissued. Family contributions apply on credit.

A six-hour day makes $600. Ten or more hours make $1,000. At first place, two hours of 20 eligible hours pay $60 and $100 respectively.

**Open finding.** Vacant positions still count when the owner disables NPC coverage. With one worker present for all six hours, the same $600 first-place pool paid $600 with one configured position, $60 with ten and $30 with twenty in a direct `dailyShares` check. Turning off relief alone does not raise the payout. Verify actual staffed time, including changes of coverage during the day, before relying on a smaller crew to increase pay.

## How long purchases take

Run `npm run build:server` and `node tools/three/affordability.mjs` to regenerate these tables from listings, pay rates and the payout function. Counts are one-hour shifts at 20 shifts per month, starting from zero savings unless specified. They measure time to save the quoted amount. The family example keeps the free bike and pays 2% of wages. The rental example includes an existing Pip's upkeep. The last two columns include a first-place bonus for equal staffing throughout the worked hours before the daily cap. All other columns use wages alone. Actual players can earn tips, commission and overtime, spend money on optional items or owe more for damage.

A $6,500 Vesper takes 103 server shifts or 39 chef shifts with the full $5,000 starting balance and family housing. A Mid-Atlantic studio requires $2,500 down and $450 a month for 24 months. At 20 shifts a month a server keeping the Pip is short $193.75 per month on wages alone **after** moving out of the rental. A cook has $186.25 left. A London server renting the studio with the Pip saves only $0.58 per month before tips. The extreme shift counts in that row flag a pay gap. A deposit alone does not establish affordability. This comparison leaves base wages unchanged.

### Living with family and riding a bike

| Duty | Wage | Take-home / shift | Meridian | Vesper | Zenith | Vesper with starting cash |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| host-busser | $30.00 | $29.40 | 118 | 222 | 368 | 52 |
| server | $15.00 | $14.70 | 235 | 443 | 735 | 103 |
| cook | $34.00 | $33.32 | 104 | 196 | 325 | 46 |
| dishwasher | $34.00 | $33.32 | 104 | 196 | 325 | 46 |
| manager | $38.00 | $37.24 | 93 | 175 | 291 | 41 |
| chef | $40.00 | $39.20 | 89 | 166 | 276 | 39 |
| bartender | $32.00 | $31.36 | 111 | 208 | 345 | 48 |

### Renting a studio and driving a Pip

**Central Highlands · country**

Studio $6200.00, cottage $13100.00, estate $36600.00. Rent $60.67 per month plus $43.75 upkeep. Studio loan $1240.00 down, then $223.20 a month.

| Duty | Saved / month | Studio | Deposit | Cottage | Estate | Vesper | Studio, 20 staff | Studio, 10 staff |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| host-busser | $495.58 | 251 | 51 | 529 | 1478 | 263 | 209 | 179 |
| server | $195.58 | 635 | 127 | 1340 | 3743 | 665 | 420 | 314 |
| cook | $575.58 | 216 | 44 | 456 | 1272 | 226 | 184 | 160 |
| dishwasher | $575.58 | 216 | 44 | 456 | 1272 | 226 | 184 | 160 |
| manager | $655.58 | 190 | 38 | 400 | 1117 | 199 | 165 | 145 |
| chef | $695.58 | 179 | 36 | 377 | 1053 | 187 | 156 | 139 |
| bartender | $535.58 | 232 | 47 | 490 | 1367 | 243 | 196 | 169 |

**Mid-Atlantic · suburb**

Studio $12500.00, cottage $26500.00, estate $74000.00. Rent $121.33 per month plus $43.75 upkeep. Studio loan $2500.00 down, then $450.00 a month.

| Duty | Saved / month | Studio | Deposit | Cottage | Estate | Vesper | Studio, 20 staff | Studio, 10 staff |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| host-busser | $434.92 | 575 | 115 | 1219 | 3403 | 299 | 468 | 394 |
| server | $134.92 | 1853 | 371 | 3929 | 10970 | 964 | 1065 | 747 |
| cook | $514.92 | 486 | 98 | 1030 | 2875 | 253 | 407 | 350 |
| dishwasher | $514.92 | 486 | 98 | 1030 | 2875 | 253 | 407 | 350 |
| manager | $594.92 | 421 | 85 | 891 | 2488 | 219 | 360 | 315 |
| chef | $634.92 | 394 | 79 | 835 | 2332 | 205 | 341 | 300 |
| bartender | $474.92 | 527 | 106 | 1116 | 3117 | 274 | 435 | 371 |

**Greater London · city**

Studio $26500.00, cottage $56200.00, estate $157000.00. Rent $255.67 per month plus $43.75 upkeep. Studio loan $5300.00 down, then $954.00 a month.

| Duty | Saved / month | Studio | Deposit | Cottage | Estate | Vesper | Studio, 20 staff | Studio, 10 staff |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| host-busser | $300.58 | 1764 | 353 | 3740 | 10447 | 433 | 1324 | 1059 |
| server | $0.58 | 913794 | 182759 | 1937932 | 5413794 | 224138 | 5270 | 2643 |
| cook | $380.58 | 1393 | 279 | 2954 | 8251 | 342 | 1103 | 913 |
| dishwasher | $380.58 | 1393 | 279 | 2954 | 8251 | 342 | 1103 | 913 |
| manager | $460.58 | 1151 | 231 | 2441 | 6818 | 283 | 946 | 803 |
| chef | $500.58 | 1059 | 212 | 2246 | 6273 | 260 | 883 | 757 |
| bartender | $340.58 | 1557 | 312 | 3301 | 9220 | 382 | 1203 | 981 |

## Shared-state review

| Case | Required outcome and changes | Repeatable checks in tests/ |
| --- | --- | --- |
| Duplicate shop requests and lost responses | An intentional repeat purchase may charge again. A retransmitted purchase carries the same operation ID and debits once. Failed transactions keep the ID reusable. Stale prices and stack counts have to refresh. Older clients without IDs cannot provide this retry guarantee. | inventory-v1, supplier-access, first-input |
| Two people claim one portion, glass, seat or check | The server selects the current owner and checks the remaining work. A rejected delivery keeps the glass. A replacement does not bill the guest again. Preserve the original time and individual payment during substitutions or refunds. | drink-pickup, recook-flow, dining-visit, dining-shift, bar-service, server-tips |
| Equipment, training and receipts | Character balances follow the account wallet. Training cannot create a cash sale. Reopening results, switching jobs and replaying successful tasks cannot mint extra tips, XP or a second active perk. | account-roster, duty-xp, rested-xp, practice, server-tips, starter-ranks |
| Trading, property and debts | Validate offers, balances, prior ownership and revision together. A sale nets outstanding debt. A failed move must keep the prior home and stored goods. Financing fixes the fee at 8% of principal for the 24 payments. | housing, family-housing, home-visits, commute, account-roster |
| Wagers and resets | Require two separate wallets with earned funds and matched consent. The world checks inputs and resolves one payout or refund. Holds block deletion and reset. A fresh career cannot use prior wagering history to transfer starter money. | parlor, career |
| Reconnect, midnight and access changes | Revalidate participant, seat and current permissions. Keep private messages, photos and financial details scoped to the recipient. One daily close or rolled-back transaction cannot pay twice. | service-bonus, phone, room-plans, commute, parlor |

Run `npm run verify` for the regression suite. The [server trials](../performance/DEC20-SOAK.md) exercise a delayed local client, lost payment acknowledgement, reconnects and a slow reader. [Drink replays](../performance/SERVICE-CAPACITY.md) and [multiplayer parlor rules](PARLOR.md) describe what to expect at the table. These scenarios cover specific failure modes. They do not prove that all economy defects are gone.

## Graphics and launch checks

* Captured the same view with ray-traced lighting and reflections varied independently. Matte wall and furniture materials exclude the unintended highlights. The bar's adjacent mats previously shared 17.5 mm of surface. Separating them by 12.5 mm removes that overlap.
* The pinned NVIDIA fork disables frame generation while replacing the swapchain, then enables it on a later upscale. One enable at startup and a disable during shutdown were observed in 150 rendered frames. Repeated toggling during steady play did not reproduce. The client now detects repeated resets, suspends only frame generation for the session and supports retry.
* At 1440 × 810 with a 60 FPS limit the walking and turning medians were 16.63–16.68 ms. Walking retained 100% of the stationary edge contrast at native resolution, 97.7% with DLAA and 97.2% with DLSS Quality. Turning measured 100%, 99.4% and 100.1%. This compares a selected image area. Some temporal softness remains. A separate movement check prevents stale acknowledgements from stepping the camera backward.
* The [4K street trial](../performance/MULTITHREADING.md#street-loading-on-december-20) measured visible street frames and total pipeline creation. First-use costs per outdoor material still need to be measured. The [server measurements](../performance/DEC20-SOAK.md) still show occasional stalls above 40 ms. The multi-hour Internet run is deferred.
* `node tools/three/career.mjs --test --roster --accounts` replays the older signup rejection. An additional headless run connected the same [client form](../../tools/three/check-characters.gd) to two isolated in-memory servers. [Revision a8113d0](https://github.com/Maergoth/rro/commit/a8113d0) returned HTTP 400 and the client requested an update. The current signup returned 201. Both logins returned 200, first into the unfinished creator and then the completed roster. The shared wallet, new-character fees, switching and discard checks passed.
* The Windows updater confirms startup before retiring inactive marked versions. It protects running packages, links, saved data and unknown top-level contents. **Open finding.** In an isolated server folder, [`Test-RetiredBuild`](../../tools/three/share-update.ps1) returned true before adding `logs/server.log` and false afterward. [Normal startup](../../apps/server/src/index.ts) creates this directory. The existing [retention test](../../tests/update-retention.test.mjs) omits it. Do not assume a previously launched server build was reclaimed.
* For these gameplay changes players reopen the client launcher and the host restarts through the server launcher. Both fetch the published update. Documentation edits alone require neither action.

# Front of house · From first drink to next seating

These replay times, handoffs and tips describe an earlier build. For current rules see the [front-of-house walkthrough](../design/FOH_AUDIT.md) and the [bar guide](../design/BARTENDER.md). The greeter now keeps the table tip. A different runner can deliver the order. The bar sales share is a separate payment.

**The best pressure came from choosing which table needed me.** During the dinner replay I could recover from overpouring one cocktail ingredient. The most frustrating task was clearing the same dishes twice. On all six Host visits the Server had already cleared the meal, yet turnover demanded three rounds of sorting generic items. That work is now tied to the actual table.

## What happened in play

| Scenario | Observed result | Consequence |
| --- | --- | --- |
| Lunch, burger and soda | Soda served at 7.8 seconds, order to kitchen at 11.8, burger delivered at 41.2. Check-back opened at 50, clearing at 67. A $52.92 check earned $10.05. | The dining pauses gave me room to cover another table. Keep the gaps. |
| Rush, two courses and a Sunset | I overpoured the rum by 20 ml and scored 43. The next two pours earned 100 each. Courses arrived at 62.3 and 86.7 seconds. Two guests requested help. A $104.38 check earned $17.74. | The mistake was legible and recoverable. The parties, menus and pace differed, so these tips cannot isolate the effect of one pour. |
| Two Servers, same room | 27 tips, three to a different worker than the greeter. Neither script lost a claim in this run. | A lead can change hands. Keep urgent work open to both people and count actual service when allocating credit. |
| Host at six tables | Each old reset asked for three sets of four or five items. Each replacement had one board and completed successfully. | A cleared two-top takes two sweeps. An extra delivery leaves a stack. A spotless table needs a runner. |
| Double order after initial clearing | Two new covers remained at payment. Skipping the tub or submitting a partial wipe left both untouched. A valid finish added exactly four items to the pit. A replay added none. | The dishwasher receives only the outstanding dishes, once. Chair cleaning remains a separate, optional decision. |
| Last call during turnover | Originally a completed payment became a walkout with no tip or review. The same timed visit now retains both. Closing before payment still produces a walkout. | A Host waiting to wipe a table cannot erase the Server's earned check at close. No automatic reset reward. |

These are scripted, in-memory shifts on a one-second simulation clock. The timing measures task availability under the replay's inputs. It cannot establish player reaction time, input latency or human enjoyment. A separate native Godot run sent real pointer events through the three turnover boards and judged the emitted samples on the server.

## Workflow checks and priorities

1. **Fixed in this pass — reset, handoff and closing.** [O*NET's dining room attendant duties](https://www.onetonline.org/link/summary/35-9011.00) connect clearing, carrying dishes, wiping and preparing places. The new [Host board](../../apps/client-godot/scripts/turnover.gd) draws crumbs only at occupied places. A missed tub drop can be retried. Fast strokes interpolate across frames. No new hard timer applies. The service ticket can still become late. [Server validation](../../apps/server/src/visual-tasks.ts) checks tub position and brush coverage. Older in-progress rounds and generic practice retain their original sequence. The closing fix is in [LiveService](../../apps/server/src/live-service.ts).
2. **Next — distinguish an actual concern from a routine check.** [O*NET's waiter duties](https://www.onetonline.org/link/summary/35-3031.00) include checking satisfaction and addressing problems. [Tavern on the Point's service sequence](https://tavernonthepoint.com/wp-content/uploads/2020/06/Day-2-SOP-12-Steps-of-Service.pdf) places drinks before food, then checking back and clearing after service. A bad plate can now trigger a return at delivery. At check-back, replace a routine request for water, a fork or a napkin with any unresolved problem. The clearing prompt now says “Clear or box the meal.”
3. **Preserve information boundaries.** A failed sensing roll still allowed a teammate to walk to the table, discover a request, and answer without automatically claiming preparation. The 120-second response window starts when the guest asks. It is a game rule. A critic remained indistinguishable from an ordinary guest in employee and spectator views, reconnect, payment and district listing until the review appeared. Apply normal guest cues to critics too. [The Michelin Guide describes anonymous dining](https://guide.michelin.com/us/en/article/features/the-michelin-guide-101). Public cleanliness inspections serve a different purpose.

## From the kitchen to the table

The [owner menu](../../artwork/review/career-recipe-target-menu.png) and [training cards](../../artwork/review/career-recipe-target-training.png) show one target per course. The clock starts when the kitchen receives the order and ends at the table. The grilled tomato starts the duo. Its target is 8 minutes. The steak gets 15 minutes after delivery of the tomato. All mains share this target. The extra allowance is 1 minute for starters and 90 seconds for mains. Two plates share a deadline. A remake keeps the original deadline.

The target is a promise to the diner. It covers preparation, grilling, plating and running the meal. The Cook and Chef can read the target without seeing the hidden order timestamp or a countdown to doneness. The Server can see time left or time over on the delivery ticket. Under the lamp, each finished plate loses quality independently. A demanding diner may send theirs back sooner. The [delivery receipt](../../artwork/review/career-recipe-target-receipt.png) separates quality lost under the lamp from lateness and reports whether a replacement is coming.

All three pictures are local Godot fixtures. The receipt simulates a correctly placed replacement with no further remake available. Its 95 reflects the delivery action. The plate lost 16 quality under the lamp. Delivery five seconds past the target was still inside the allowance. The worker does not learn the guest's private tolerance.

“Make a drink” now shows the drink alone on the Server's ticket. “Lineup drill” asks a trainee to choose a role. Only a real manager request uses “Call for help.”

## Decisions for the next build

| Choice | Recommendation | Check before expanding |
| --- | --- | --- |
| Require a dedicated bartender, or allow a shared bar ticket? | **Use a shared ticket for mixed drinks.** [Bartenders take Server orders and mix drinks](https://www.onetonline.org/link/summary/35-3011.00). The game already measures up to three pours and names the garnish, but finishing the last pour counts as delivery. Keep fountain soda direct. Let a teammate prepare a cocktail at the bar and let any Server carry it with their next trip. | One drink reaches one table. Mixing credits the helper, a simple pickup cannot steal the lead, and a solo player can finish both. |
| Force every arrival through a seating puzzle, or allow exceptions? | **Keep automatic seating and offer a swap only if it matters.** [Hosts consider suitable tables and workload](https://www.onetonline.org/link/summary/35-9031.00). If two people would occupy the last four-top while a pair of seats is open, suggest the smaller table. | Reserving the smaller table leaves capacity for a second party. Simultaneous seat changes must respect existing reservations. |
| Require a recovery conversation every visit, or replace the routine check when service goes wrong? | **Use the existing check.** Show an observable problem such as a badly overdone steak. Let the Server offer a remake with its stock and time cost or ask the manager for help. | Recovery uses an existing order, ingredient or comp. A successful plate adds no new task. A helper can act without learning hidden guest traits. |

## Replay

Use the current server build. The [service harness](../../tools/playtest/service.mjs) runs with NPC coworkers. [Godot input replay](../../tools/playtest/turnover.mjs) needs a Godot 4.4 executable on PATH or in the GODOT environment variable. It writes a contact sheet to `run/models/career-host-turnover.png`.

```sh
node --no-warnings tools/playtest/service.mjs --focus
node --no-warnings tools/playtest/service.mjs --focus --rush --mistake
node --no-warnings tools/playtest/service.mjs --host
node --no-warnings tools/playtest/service-pair.mjs
node --no-warnings tools/playtest/turnover.mjs
node --no-warnings tools/playtest/recipe-targets.mjs
node --no-warnings --test tests/recipe-targets.test.mjs tests/menu.test.mjs tests/plate-timing.test.mjs tests/practice.test.mjs tests/manager-call.test.mjs tests/bartender.test.mjs
node --no-warnings --test tests/host-turnover.test.mjs tests/special-visits.test.mjs tests/reorders.test.mjs tests/visual-tasks.test.mjs tests/cleanup.test.mjs tests/server-tips.test.mjs
```

All 80 focused turnover tests passed. The spill-guard test injects a simulated incident at a claimed table because the single turnover gesture has no intermediate failure. The [double-order and closing fixtures](../../tests/reorders.test.mjs) exercise live timed service with a visiting player. Another 34 focused tests passed in the timing pass. The native [menu and receipt harness](../../tools/playtest/recipe-targets.gd) also checked the second-course switch, a remake tooltip, private kitchen timing, the drink title and the late delivery notice.

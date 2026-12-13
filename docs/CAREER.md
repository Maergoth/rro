# Career implementation and test guide

Career is the only player flow. The shared world owns the addresses, competing restaurants and available guests. Each service is a separate live shift with ten working seats and two visiting seats. The game can run on one computer. A group on different computers needs one common server. An invite code only works in the world that issued it.

Use [the regional campaign](design/CAMPAIGN.md) to trace how a station task changes the next contested arrival. A visitor today joins an open restaurant in their region of employment. The travel timer in C04 is a design experiment.

## Play a five-person opening

1. Open **Play.cmd** and select **Play** on the title screen. A fresh profile opens at character creation. A returning profile resumes its career. Repeat on this PC for another local profile in this world. Each active window has its own profile. The next window takes the first available slot. Closing the last window stops the process. The world and profiles persist in `data/career.sqlite`.
2. **Appearance** shows build, skin tone, face, hairstyle, hair color, facial hair, uniform and uniform colors in order. Each change previews on the live model. **Lock** preserves a field across whole-look randomization. **Undo** restores the previous look. **Back** preserves choices. In **Review**, tap a row to edit it, visit the optional gear shop or proceed to stats. Each character starts with $35,000. Purchases are immediate and persist separately from appearance.
3. **Stats and skills** gives everyone two strengths at 75, six attributes at 50 and five starting points. A preset is editable. Clear the choices to mix trees. The save validates the budget and prerequisites together. Return to your look before committing if needed. A returning character resumes at the next incomplete step.
4. One person selects **Create crew**, picks a home region, then clicks the invite code to copy it. The other four choose **Join crew** and enter it. Pick the same home region for local work and regular visits. A solo starter can use **Group up** at home later. Crew membership alone takes no money and creates no debts.
5. The leader buys one property. Try a furnished suburban site first. A financed purchase takes a 20% deposit rounded up to a cent. The owner signs for the balance. Confirm the address, then check opening days. A vacant plot needs a room before service.
6. In **Group up**, review the restaurant and select a duty. **Ready** accepts a job for a teammate and holds one seat for ten minutes. The owner opens a whole-hour shift. Each ready friend presses **Clock in**. A missing person never blocks the start. A player may clock out and return on a different free duty. **Change duty** releases a reservation. Leaving a group and quitting a job are separate operations.
7. Try an owner cooking, a Server taking orders, a Host handling arrivals, a Chef inspecting plates and a Manager managing pressure. Any invited worker may take the Business seat. Title, borrowing, calendar and property permissions stay with the actual owner regardless of their station. Empty roles receive NPC help. In a two-seat role with one human, the NPC partner waits 15 seconds before taking an unclaimed task.
8. Use **Tab** to switch tickets. **Space** claims one and submits a controlled action. Time each step against its band. Start with numbered tables. They create reviews. Completing a ticket for another role trains that task's skill. A missed shift remains part of the regional economy.

The local kit uses a private loopback server. To play across computers, use the separate server described in [operations](OPERATIONS.md). Configure every client with the same server origin in a one-line `world.cfg` beside Play.cmd, for example `https://play.example.org`. The launcher uses regular accounts for that world. Removing the file restores the local profile launcher. Use an operator-provided origin with HTTPS and WebSocket support for remote use. No public service is provisioned by the kit.

## Character growth

| State | Rule |
| --- | --- |
| Primary action | [The action map](../apps/server/src/mastery.ts) assigns each of 89 activity IDs to exactly one of 28 primaries. Seven duties each have four primaries. The Skills screen lists the qualifying activities below the selected node. |
| Credit | Finish a human ticket at a table for 20 action XP. House work gives 10. Partial steps, NPC actions, duplicate requests and deferred tickets give zero. The completing player earns the rank. |
| Rank | Rank equals floor of total action XP divided by 100. Every rank gives one point on that primary alone. Surplus XP carries. Five completed table drink orders earn one Drinks point. Four drink orders plus two house pour setups also work. |
| Specialize | Select either path from the action. Spend one local point per specialization rank, to rank three. Learn at least one rank of the previous node on that path to go deeper. Starter choices count as learned ranks. The seven trees contain 196 passive nodes and 14 active examples. Starter points cannot purchase the active examples. |
| Class label | The role with most points invested wins. A tie for the lead gives All-rounder. Within the winning role a unique leading specialization supplies the subtitle. Fundamentals have no subtitle. Changing duty never changes the label by itself. |
| Practice | Each completed task also gives ordinary XP of at least 8, normally rounded quality divided by four, plus defense bonuses. The task's role levels every 500 XP to 50. Character levels every 1,000 XP to 100. Ordinary XP does not buy unrelated perks. |
| Personal pay | Gross cents equal 150 plus three times rounded quality plus any defense bonus. Replacement upkeep on equipped items is deducted from pay. The company treasury is separate. |

For investment S and role level L, mastery is `min(16, min(6,L-1) + min(6,S) + floor(S/6))`. The action takes mastery minus eight, then adds one per capstone rank. A controlled action gets an extra point per speed rank. A risky action gets two per capacity rank. Perception and stress offset one and two late points respectively. Safety and recovery each reduce a timing miss by two per rank. Never turn mitigation into a bonus. Assistance costs `max(0,18 - mastery - handoff ranks - 3 × cross-training ranks)`. The score also uses task-weighted attributes, furniture support, timing, lateness and guest pressure. Clamp to 5–100. [Training](../apps/server/src/training.ts) computes these values on the server.

## Working abilities

Choose an ability before the first input on a matching ticket. Each rank permits one use per person per shift. One ticket accepts one activation. The server rejects guest actions, another person's claim, mismatched activities, exhausted charges and challenged requests. Activating spends the charge. Finish the job to collect its effect, except for an intentional deferral. Leaving and rejoining never refills charges.

| Duty and primary | First path | Second path |
| --- | --- | --- |
| Server · Drinks | **Drink Forgiveness** moves an untouched drink order to the mains. Menu work can start now. The deferred task gives no false completion, XP or guest penalty. | **Floater** upgrades the table's drinks to alcohol. Finish the drinks and the visit for $4 extra per guest. |
| Host / Busser · Fundamentals | **Warm Welcome** adds 6 satisfaction on a completed arrival. | **Honest Wait** adds 25 patience, capped at 125. |
| Cook · Station Mastery | **Steady Heat** removes up to 22 points from each timing miss on this ticket. | **Hot Pass** gives the next plate inspection 20 extra seconds. |
| Chef · Cuisine | **Final Touch** adds 5 satisfaction for the table. | **Signature Plate** adds $3 per guest once the party leaves. |
| Dishwasher · Rack Flow | **Deep Rinse** restores 5 sanitation, capped at 100. | **Water Saver** cuts shift costs by $20. |
| Manager · Flow Control | **Rally** adds 15 seconds to unclaimed house work. | **Read the Room** adds 3 satisfaction at each occupied table. |
| Business · Capital | **Bulk Order** cuts shift costs by $45. | **Staff Fund** grants 10 character XP to each on-duty worker. It does not award action points. |

## Owner calendar and scarce plots

- Use the opening status button at home. Set weekly days and override individual dates through the next 365 days. The default is open daily. A date already covered by a shift must stay open. Week bit 0 is Monday. One server clock in America/New_York supplies civil dates, leap days and seasonal events. A month closes after its last actual day.
- A live shift lasts 1–24 real hours. Check every touched date before opening. Opening again returns the existing shift. Its operating base is $620 per hour plus cover costs, cleaning, repair reserve and unresolved incidents. Settle revenue and expenses at shift end. Fixed costs post once per covered date, even across midnight. Repay the lesser of $250, principal and remaining positive treasury funds per live close.
- On an open, built day without a shift, simulate one NPC hour. Use twelve five-minute budgets, subtract live NPC covers at player venues, then divide the remainder by rating squared, sanitation and plot attraction among eligible venues. Cap an unattended restaurant at 90 covers. Apply demand, furniture, per-guest costs, $620 staffing and a repair reserve. No phantom human skill gains, rivalry clears or personal pay.
- A closed day or unbuilt site collects no sales, customers, shift payroll or active wear. Only passive land, display and furniture upkeep posts. At local startup, the server settles all elapsed dates in order. Offline expenses and NPC earnings apply even if no one connects. The displayed calendar summarizes the latest day. The database keeps all dates.
- An owner's treasury or a worker's wallet at or below zero at a real month-end adds one strike. A positive month-end clears the count. At twelve, a failed restaurant releases its address and ends employment there. Historical receipts stay. Workers keep their own money. The failed character receives the starting wallet and retains their build and gear. Each business failure adds one percentage point of annual interest on future borrowing. Interest capitalizes monthly at `round(principal cents × basis points / 120000)`. Initial APR is zero.
- **Settings → Start from scratch** requires explicit confirmation and the current career generation. It clears personal progression, appearance, vehicle and equipment ownership and loan history, and releases an owned address. No reset during an active shift. The next run begins at appearance.
- Only an operator can add land. After a server build, `node tools/three/expand-region.mjs data/career.sqlite us-mid-atlantic 70 1` expects 70 plots and appends one row of ten. Substitute the real world database and current capacity. Repeating a stale request fails. Existing coordinates, assignments and rival wins survive.

## Extension and verification

| Operation | Contract |
| --- | --- |
| Start | `POST /v1/character/train` accepts two strengths, ordered skill IDs, starter flag and expected point balance. `GET /v1/bootstrap` returns character training, skill web, calendar, opening days and career state. |
| Group up | `GET /v1/crew` returns the private party. `POST /v1/crew` supports create, join, solo, ready, unready and leave. Only the leader sees the invite. Pass the house ID and duty to ready. |
| Earn and spend | The final `task.action` acknowledgement returns growth. `POST /v1/character/specialize` takes node, perk and expected current level. Stale, mismatched and underspecified purchases reject before spending. |
| Activate | Send `task.perk` with shift ID, unique command ID, task ID and perk ID. Check the returned use count. Replaying a command returns its original receipt. |
| Schedule | `PUT /v1/restaurants/:id/schedule` takes today, week and the complete date override map. Read the current day from the server. Only current and future dates are editable. |
| Extend | Add a mapping in `groups` and a paired entry in `abilities` in mastery.ts. Implement immediate checks in activate, completion in resolvePerk and financial changes in salesBonuses. Preserve identifiers and stored ranks. Update the UI hint and a test with both valid and rejected calls. |

Run `npm run build:server`, then `node --test tests/career.test.mjs tests/crew-mastery.test.mjs`. The latter connects five clients over HTTP and WebSockets and tests all seven perk pairs. Run `node tools/three/career.mjs --test --render` with a staged and imported Godot project. It uses an isolated database. Review appearance, skills, crew, schedule and ticket captures in `run/models`. The specialized minigames in [the drills](design/DRILLS.md), recurring invitations, automatic reconnection and large-scale hosting remain future work.

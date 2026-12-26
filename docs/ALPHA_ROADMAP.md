# Alpha 2 (0.2) roadmap

A player should be able to start with a bike and a room at home, learn a job, work a dinner rush with friends, get paid correctly and spend those earnings on a better life. An experienced employee can master every job without having to buy a business.

[Game overhaul roadmap](GAME_OVERHAUL_ROADMAP.md) · [Feature list](ALPHA_FEATURES.md) · [Acceptance checks](ALPHA_BACKLOG.md) · [Playtest fixes](POLISH.md) · [Original 240 decisions](design/ALPHA-SCOPE-REVIEW.md)

## Verification on develop

The [shared dinner](ALPHA_DINING.md) starts with two employees and a diner on separate connections. The [floor checks](ALPHA_FLOOR.md) follow the work through seating, ordering, drinks and cleanup. [Careers and money](ALPHA_CAREER.md) covers starting pay, coaching, character growth and closing the books. [Kitchen, homes and Windows](ALPHA_REHEARSAL.md) covers the remaining rehearsals, including the Windows package rollback and rendered HUD.

## What to verify after changes

1. **A shared shift survives mistakes and disconnects.** Start with two employees and a diner. Race for a single pickup, leave during an order and reconnect during payment. Preserve table ownership, honor an actual handoff, reconcile a single charge and keep each diner’s information private. NPCs cover open jobs according to the venue’s relief settings.
2. **Every job changes the same meal.** Run the service rehearsal below at a small café and a busy restaurant with a bar. Use a mix of humans and NPCs. Check each handoff in the recipient’s view. A mistake must affect the meal and leave a way to recover.
3. **The shift matters tomorrow.** Compare a first shift with a trained worker’s shift. Follow skill gains, wages, tips, the bartender’s cut and bonuses through a restart. Check take-home pay against rent, loan payments and upkeep. Verify a useful first purchase is within reach of every role.
4. **The character has a home between shifts.** Compare living with family, renting, buying and building. Furnish a home, invite a friend, revoke a key and confirm ownership and bonuses. Follow the parked vehicle from the front door to work and back.
5. **A small host can run it reliably.** Install and update both Windows apps, rehearse a save recovery and measure a mixed population and a crowded restaurant separately. Keep the Linux fallback working. The [local trials](performance/DEC20-SOAK.md) are test fixtures. They establish no advertised player cap.

## One dinner rush, seven jobs

Use different minigames for different decisions. The host fits parties to a floor plan. The server reads faces and remembers requests. The bartender measures a pour, the cook coordinates timers, the chef checks a plate, the dishwasher chooses a tool and the manager weighs a remedy against a guest’s complaint. Use the party, ticket, stock and equipment already in the room. A correct pour should create a glass another player can pick up. A poor one should leave the team a way to fix it.

| Duty | Decisions a player makes | What the next person should see |
|---|---|---|
| Host / Busser | Estimate a wait, fit a party, balance sections, distribute menus and reset tables | A seated party with the right seats, then a clean table available for the next party |
| Server | Read expressions, remember modifiers, enter a whole course, balance the tray and split the bill | Seat-specific drinks and dishes, correct handoffs, one check and the right tip owner |
| Bartender | Serve counter seats, mix a round, prepare hot drinks and stage glasses | One ticket per order, visible drinks ready to collect and an empty printer when caught up |
| Cook | Portion ingredients, manage heat across pans and time sides | Cooked dishes at the right doneness and stock reduced only for real portions |
| Chef | Prioritize the rail, inspect complete plates and send a bad one back | A ready course or a specific remake, with no unfinished plate at pickup |
| Dishwasher | Sort and scrub dirty ware, load the rack and maintain the machine | Clean reusable pieces at the stations that need them |
| Manager | Divert help, solve a complaint, authorize a remedy and close the shift | The diner sees the resolution and the crew can reconcile the receipt |

Have a player dine through the same rush. Test a late drink, a wrong dish and a remade plate. Ask for the check early, split it and retry the last payment after reconnecting. Check wages, skill gains, tips, inventory and the restaurant balance after clock-out. The owner can set the menu, wages, equipment and layout while working a regular duty.

## Boundaries

- Run a single authoritative world. Simulate occupied spaces, limit updates to relevant players and derive cosmetic effects on clients. Consider more infrastructure only when measured bottlenecks justify it.
- Keep friends, visits, shared work, privacy, moderation and everyday guest challenges. Competitive leagues, guild bureaucracy, spectator services and seasonal platforms have no Alpha 2 gate.
- Keep decisions about prices, staffing, inventory, progress and property. Leave out insurance negotiations, corporate succession, utility engineering, permit schedules and global commodity markets.
- Retain release checks, accessible controls, backups, exploit prevention and low-cost diagnostics. Paid councils, dedicated around-the-clock staffing, platform certification and a multi-hour Internet trial are outside this milestone. Existing capabilities remain available.

## How to update the list

Edit [the active records](../planning/alpha-backlog.json) and run `npm run generate:backlog`. Give each outcome an observable check and a failure case. Use **Partial** when only parts have evidence. Use **Verified** only after the whole stated check passes and the guide and tests are linked. Use **Open** for work with no evidence yet. Run `npm run check:alpha` for a strict completion check and `npm run verify` for the project suite. A green build alone cannot close untested work.

Keep the [release gate](V1_RELEASE_GATE.md) separate from the game version. The wire protocol and save family remain `rro.v1`. Work lands on `develop`, integrates on `test` and reaches players from `master`.

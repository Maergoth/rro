# Rush & Revenue Online overhaul roadmap

Start with the [Relay world art and performance plan](WORLD_VISUAL_PLAN.md) and the [working tree and test record](WORLD_PASS_HANDOFF.md). The reference route adds a physical fuel or charging stop between home and work. Use it to evaluate the quality of the systems surrounding the restaurant.

The first playtest route starts at home. Walk to the car, navigate to a restaurant, work a rush with another player, unwind at the pier and return to the same address. Repeat the route on a second connection. Use it to decide what to fix first.

## Current build

| Area | What to try | What to watch |
| --- | --- | --- |
| Streets and property | Walk through a doorway, edit a room and its yard in one session, then drive into the garage. | Watch the step, eye height, lighting and placement on both sides of the door. Check that a second visitor sees the saved result. |
| Driving and Maps | Open Maps on a phone and in a tablet-equipped car. Zoom with the wheel or the small buttons. Pull into utility parking and get out. | Check dashboard sightlines, label hover, navigation during movement, parked position after reconnect and the speed of street updates. |
| Service | Stock a four- or ten-line unit. Pour at the fountain and bar gun, stage a drink, use both tray sizes, restock ice and wash hands. | Two servers should be able to compete for the same spot without duplicating a drink. Check the mirror and lamp transitions across a busy room. |
| Phone and fishing | Rotate mid-post, attach photos, restrict the audience, then fish by a railing. | Check small text, rotation, who can retrieve each attachment and whether easing off a hard pull saves the line. |
| Performance and hosting | Compare the same walk on Ultra and Ultra RT with Advanced FPS. Restart the test host through the private dashboard. | Record frame times, wait estimates, startup logs, player warnings, reconnects and the installed build. Keep the game and admin addresses separate. |

## Salt Crypt

The Lamplighter, Bastion and Frostbinder face eight enemy types across 15 rooms per floor. Six combat layouts include solid cover and explosive kegs. Forges let players improve an item and springs offer healing or a skill. Extra rooms raise threat and add 12 percentage points to the score multiplier per room. The equipment view compares the current Lantern, Mantle or Prism with the proposed replacement. See [the game guide](CAREER.md) for controls and class abilities.

Proposed work, in playtest order:

1. **Teach movement in the first room.** Show one clear windup, an escape lane and the consequence of staying still. Measure first damage, first dodge, time to the first choice and health leaving the room. Compare stationary, evasive and first-time players on the same seeds. A player who reads the warning should be able to escape with starting equipment.
2. **Make route choice matter.** Preview the next room’s risk and reward before committing. Test a short route to the boss against a detour for loot on the same floor. Keep the stairs reachable on every seed. Check that revisiting cleared rooms never farms score.
3. **Compare classes on matched floors.** Measure damage taken, skill choices and clear time for each class. Check movement, power timing and readability in both phone orientations. Compare slate detail, shadows, warning marks and creature silhouettes under all three lighting schemes. Check GPU time during combat and confirm that the vault stops updating during pause and inventory inspection.
4. **Vary later floors.** Introduce one terrain hazard and one enemy pattern at a time. Reuse each pattern in a boss encounter only after a regular room has taught it. Check that warnings stay visible around the phone bezel, loot and inventory. Give every boss attack a safe route.
5. **Protect fair scores.** Keep deterministic client and server replays in step. Replay movement, casts, trades, declines, deaths and stair transitions across a fixed seed set. Reject impossible equipment, points and paths. Track late-floor survival separately from early learning.

## What to validate next

* **Continuity.** Profile one block in motion with two homes and a restaurant visible. Record the largest frame on approach, entry and exit. Keep distant decoration cheap and limit active simulation to the area in use. Test door closure, reconnects and a shift starting while a visitor walks in.
* **Lighting.** Compare floor shadows, wall shadows and moving silhouettes from identical viewpoints in a full restaurant and a multi-floor house. Check a dimmer change, a moved table and a crowded doorway. Record the 95th and 99th percentile GPU frame times on both presets before increasing live shadow resolution or count.
* **Service and economy.** Replay a mixed eight-seat order with two trays, a broken appliance and a worker who disconnects while pouring. Reconcile stock, staged drinks, actual deliveries, experience and guest checks. Preserve existing saves through equipment upgrades.
* **Host recovery.** On a spare world, exercise announcement, cancelled countdown, patch, restart, failed download, shutdown and startup. Verify the save on disk and client reconnection after each restart. Confirm that a different Tailscale user and a public game client cannot open the dashboard.

Use the [server guide](SERVER_README.md) for host setup and [diagnostics](performance/DIAGNOSTICS.md) for measurements. The later milestones are proposals for playtesting. Release decisions depend on measured results.

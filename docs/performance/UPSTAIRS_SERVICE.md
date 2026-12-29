# Two-storey restaurant service

The development client now starts an upstairs employee at the server's elevation, including on the first snapshot after reconnect. A diner or colleague already partway along a stair edge can receive a new target on the landing. The playback path previously skipped the first turn or passed a stop halfway along an edge. Keeping those turns and ending at the reported position prevents the actor from cutting through the floor or hovering at the foot of the flight.

## Reproduce

Run from the repository root with an extracted Windows client containing both engines.

```powershell
npm run build:server
node tools/three/check-upstairs-service.mjs run/world-pass/alpha3-validated/local-client
node tools/three/check-upstairs-service.mjs run/world-pass/alpha3-validated/local-client --group
```

For a fast check of a mid-flight reversal, landing turns and an isolated guest departure, run `tools/three/check-diner-stairs.gd` against `apps/client-godot` with the bundled Godot executable in headless mode. The related `check-diner-routes.gd` and `check-walk-playback.gd` checks cover ordinary routes.

With permission for a rendered review, append `--rendered` to the Node command. This uses two standard Vulkan engines at 1280 × 720, High, native scale, no rim lighting and no RT. Each process uses its own profile, an offscreen window with input and focus disabled, and dummy audio. It writes the captures under the printed `run/world-pass/rro-upstairs-*` directory. Compare the lobby's uphill view to the balcony's downhill view during escort, seating and delivery. Compare the upper meal to the first reconnect frame and check the returning busser and departing guests from both ends. These captures use the installed engine with development scripts and accelerated service time. They do not measure performance.

## What the paired run covers

* The test commits a two-floor layout through the builder, stacks two tables at the same coordinates and blocks the lower one. The host stand, kitchen, pass and service station are downstairs. A server walks upstairs using movement commands. The manager is placed at the stand. The fixture stocks the pantry, advances prep and stops admissions after a single quiet pair arrives. Both guests order soda.
* Two isolated Godot processes use the current room and realtime client over loopback against an in-memory career server. The test advances the service clock by one second per tick and plays ten 100 ms actor steps per snapshot. Time advances in batches of eight ticks, waiting for both clients before the next batch.
* The NPC host leads both guests upstairs. The test checks their seats, glasses, plated food, a loaded tray crossing the stairs, split payment, table reset, both departures and the closed shift. It checks table separation, visible stair and rail meshes, active lights on each level and actor elevation in both rooms.
* At meal service a fresh upstairs process subscribes before the previous one disconnects. Its first snapshot must restore the employee on the upper floor and both diners seated, without replaying their arrival. A resume request after closing must fail.
* The continuous observer tracks full traversals by actor ID from a landing through the middle to the opposite landing. Both directions are required for guests, the server and the host-busser role. All three processes check the horizontal gap between people sharing a flight and how far each foot strays from the centre line.
* The `--group` variant uses four-seat tables and expands the opening party to four before admission. The upstairs employee resumes twice. The first handoff occurs on the packet that places a loaded server between floors. The new observer must immediately see a supported server and tray. The second occurs during the seated meal. The lobby observer remains online through both changes. Both variants check the approach to each landing post as well as the sloped steps.

## Result and remaining review

On development scripts with the standard and NVIDIA engines, the full run passed in 1,880 simulated seconds. Before the fix a guest missed the upper landing by about 8.5 cm and a colleague missed the lower landing by 12.2 cm. The largest observed vertical error after the fix was below 0.001 mm at the sampled positions, against a 1 mm threshold.

### Stair traffic and first-frame follow-up

The first Vulkan capture showed two diners in the same place and a server's forearm through the rail. A separate headless run caught a diner within 3.6 cm of a busser. The navigation grid's outer columns left only 19.2 cm between the actor centre and the handrail centre. The client now insets those paths by 22 cm, gives a colleague on the middle path room to pass and lets diners yield on the two approaches and the flight. This keeps the server graph, timing, floor heights and chair positions intact.

An early corrected descent still showed a trailing shoe disappearing through the wood. The stair pose now plants alternating shoes on the 16 actual treads, each 18.75 cm deep and high. The leg lifts before swinging over the nosing on ascent and clears it before lowering on descent. The four-floor check sampled 3,072 heel and toe positions from the animated skeleton along this flight in both directions at each of three room orientations (0°, 37° and −90°). Across 9,216 samples it found no penetration. At least one sole point stayed within 4.81 mm of its support throughout.

Commercial flights occupy three by eight cells in local coordinates. The server stores their position and level. A rotated lot turns the entire room. Independently rotated or diagonal stair geometry is outside the current builder format. `check-walk-playback.gd` exercised a remote player walking diagonally across the width of two flights in both directions at 30, 120 and 240 Hz. The intermediate X and Y coordinates stayed within 1 mm of the expected crossing and ramp height. The checks for ordinary diner routes and walk playback from 30 to 240 Hz also passed.

A reconnect could show a newly created server in the source rig's raised-palm pose for a frame. Fresh staff now receive their initial pose before the snapshot can draw. The check inspects the right hand of every free-handed colleague before advancing animation. The first render after resubscription must also show the same diners seated upstairs with their food and glasses under the working lights.

Two simultaneous standard Vulkan clients and the replacement process completed a 1,792-second simulated shift using the 44.1 engines and development scripts. The closest sampled pair of diners had 62.3 cm between their centres. The closest server and busser had 56.0 cm, and a busser and departing guest had 72.5 cm. Maximum measured root error along the ramp was under 0.001 mm. Compare the overlapping silhouettes in `run/world-pass/rro-upstairs-XDZoSD/lobby/seating.png` to the local `run/world-pass/rro-upstairs-7vQZpL/` captures, especially `lobby/leaving.png`, `balcony/delivery.png`, `reconnected/busser.png` and `reconnected/rejoin.png`. These transient images are intentionally excluded from the release.

### Four diners and a second handoff

The larger group exposed a queue at a right-angle turn, a diner cutting the corner around a landing post and a returning busser walking through the last guest. In the closest observed crossing, their centres were under 4 mm apart. Diners now leave room for someone already moving out of a merge, and redirected paths retain the flat landing turn on the way out. Colleagues approaching the flight match the pace of a diner ahead, accounting for short waypoints a single frame could otherwise skip. Queued crew destinations are still played back in order. The client handles spacing without extra server messages.

The four-diner headless replay ran through 2,216 simulated seconds. Both reconnects passed. At the first handoff the loaded tray and both palms were already in place before animation advanced. At the second, the employee and four seated diners were upstairs with food and drinks. The minimum sampled gap was 55.4 cm from a guest to the busser, 56.0 cm between staff and 56.1 cm between diners. All four descended, the table was reset and the shift closed. A second two-diner run took 1,768 simulated seconds and passed the same landing and separation checks. See the local logs `run/world-pass/terrace-h12.log` and `run/world-pass/terrace-h13.log`.

In the four-diner Vulkan replay, `run/world-pass/rro-upstairs-fbbt3X/`, inspect `lobby/seating.png`, `lobby/landing.png`, `delivery/handoff.png` and `delivery/delivery.png`. The 1,944-second run completed both handoffs, payment and cleanup. The tray initially pointed across the rail for a tick as the new observer arrived. A later headless run also caught staff moving back to the centre while still alongside a landing post. Staff first seen on the stairs now face the landing on their destination floor. The passing lane continues over the last quarter metre, and a diner yields at a perpendicular crossing. A fresh 1,680-second headless run (`terrace-h15.log`) checked both hands, the tray's full radius inside the rails, the landing spacing and all four departures. Its closest pass was 55.2 cm.

The final four-diner Vulkan replay (`run/world-pass/rro-upstairs-o6RFCG/`) covered 1,736 simulated seconds. `delivery/handoff.png` now shows the server facing uphill, carrying four glasses between the rails on the first frame. `reconnected/rejoin.png` shows the same four diners seated for the meal. `reconnected/landing.png` and `lobby/landing.png` cover the turn at the top and the leading diner's feet reaching the bottom. The closest sampled gap was 51.36 cm between a departing guest and the busser. This measures actor centres on the stair and at its posts. The adjoining flat aisle still looked crowded during the turn, and the check does not measure individual limbs in that aisle.

During an earlier launch (`run/world-pass/terrace-vulkan6.log`), the 4.4.1 lobby process exited once with a native access violation (signal 11) before acknowledging its initial snapshot. Its trace had no symbols or Vulkan device-loss message. The harness now prints room readiness, receipt, population and animation checkpoints at startup. Two subsequent full Vulkan replays passed. The cause of that one exit remains unconfirmed.

The overlapping connection tests recovery while the session still exists. A full disconnect releases the station. A walk in two installed updated clients still needs review. The local captures use fixed observer positions and scripted snapshots. They do not cover multiple parties meeting on a single flight, every shoe mesh, human traffic, or a disconnected station being reclaimed.

## Crowding beyond the upper landing

The stair and post checks missed a collision a metre beyond the top of the flight. With the same four-guest service and both reconnects, two diners reached exactly the same position on the flat turn. A guest and the busser also passed within 27.3 cm (`run/world-pass/aisle-a1.log`).

The client now traces connected aisle cells out to five metres from each landing when the layout changes. Diners and staff approaching that turn leave a half-metre cell clear for the person closer to the crossing. Staff still follow the server's route between reports. A person moving along an adjacent row can pass. The ramp retains its wider spacing. Keeping the flat bend when the host redirects a guest also avoids cutting the corner around the rail.

The paired check now samples the upper aisle every tenth of a simulated second and fails at 49 cm or less between actor centres. Two headless replays with four diners completed in 1,872 and 1,800 simulated seconds (`aisle-a9.log` and `aisle-a10.log`). Both clients saw all four guests descend and the table reset. Across both runs the closest sampled distances were 50.0 cm between guests, 50.04 cm from a guest to the busser and 50.11 cm between staff. The four-storey check also passed the simultaneous turn, adjacent row and priority cases. The measurements cover centre spacing on this route. Verify arm and tray clearance in motion on the installed clients.

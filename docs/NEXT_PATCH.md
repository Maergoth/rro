# Street and restaurant playtest notes

The [46.1 Windows build](https://github.com/Maergoth/rro/actions/runs/52886699490) uses revision `a84d578d`. Local service tests use temporary profiles and an isolated server. See the final section for changes made after that revision.

## Parking and driving

* Automatic parking checks the full street face of every claimed business and every residential lot with a deed or lease, including a single occupied apartment. It leaves the opposite curb available. Property changes update the next allocation and invalidate an affected Auto destination. Existing player parking records and manual driving remain under the normal parking rules.
* Diners use marked restaurant spaces, then the public court, then available street bays. The server checks both sides before placing a new personal car, delivering a tow or responding to Bring car. It skips driveways, crossings and the inside of divided roads. The client draws bay outlines and a P marking.
* Mapped turns close enough to trap a driver share right of way. Tight two-arm bends also admit one direction at a time. Traffic joins outside the turn, with room for a queue before a marked crossing.
* A built-in navigation display offers Maps, Auto and manual takeover. The cabin uses the regional units and an integrated fuel or charge display. The motor and road mix follow the occupied car. Losing focus releases the pedals and lets the vehicle coast.
* See [server controls](SERVER_README.md#players-logs-and-saves) for Bring car and phone recovery. Map data credits are available from the main game menu.

## Other player paths

* The host stand offers visitors a job or a seat. Guests can review the check and leave during service. The receipt accounts for prepaid items and returns for undelivered orders.
* House and restaurant planning use the surrounding street, a player marker and a street bearing. Wall tops sit below the next finished floor. Home catalog variants are grouped by type within a room.
* A seated player can eat a cooked breakfast. Street homes support pool, pinball and darts with server validation. Standing up from furniture, including beds and baths, eases the local view and the pose seen by visitors.
* Salt Crypt keeps the live room and route map together. Available doors lead to the corresponding adjacent room. Loot has base types, varying attributes and a comparison with worn equipment. Score submission still replays the run on the server.
* The restaurant pass includes reflective ice in the well and scoop, glazed table details, bar light and the kitchen transition. See [sound production](../tools/audio/SHIFT_SOUND.md) for the eleven added effects and their sources.

## Local checks

| Path | Evidence |
| --- | --- |
| Tokyo traffic | The original apartment plus the surveyed entrances of 28 Wakaba Park Road and 7 Fujimori View Avenue were simulated for 90 seconds each. The longest continuous stops were 6.2, 8.8 and 10.0 seconds. A repeated 78.2 second blockage near Wakaba cleared. The exact screenshot intersection was unidentified. |
| Road network and Auto | `check-city-traffic.gd` inspected 801,946 directed lanes across 13 surveys. Six Japanese approaches checked a new occupant, a free opposite curb, departure and braking to a stop. Use `-- --tokyo` for the focused route. |
| Server | After `npm run build:server`, Node suites for city guest parking, city services, crew rides, city presence, remote admin, dining visits, dining shifts and local guests passed 93 tests. One optional private voice bank test was skipped. The parking tests cover occupied restaurants, apartments on both street axes, release, fleet reservations and overlapping bodies. |
| Cockpit and delivery | Car cabin, range and energy checks passed across 72 trims in 12 families. `node tools/three/check-shared-ride.mjs --tow` exercised Relay, home, quote cancellation, a rejected stale quote, billing and reconnect. |
| Street and home | Separate `check-city-client.mjs` runs covered the default visit and the `--studio`, `--apply`, `--host`, `--ride`, `--furnish` and `--games` paths. The games run reached all three tables and finished a seated breakfast. Parlor and household suites passed 25 tests. Home builder and floor checks covered camera picking, wall clearances and stairs. |
| Phone | `check-phone-arcade.gd` passed 7,459 checks over 110,458 local ticks. The 14 arcade server checks included replay of client traces. |
| Restaurant | Bar well, room ray geometry, 162 seats across 32 tables, kitchen lighting and all 58 sound effects passed. The doorway exposure measurement showed no step on the noon and midnight paths. |

## Rendered and audio checks for 46.1

* On a GeForce RTX 5090, the street captures revealed lamp posts and tree grates inside marked parking bays. The road paint, traffic planner and Auto now agree on a 5.4 m lateral offset. A repeat pass at 28 Wakaba Park Road and 7 Fujimori View Avenue included sidewalk, return, oblique and overhead views. The new bays stop short of crossings, with the grates and posts on the sidewalk. The focused Tokyo check covered 102,344 directed lanes. The three longest stops reproduced the timings above.
* The Tokyo walk covered day, night and rain, including the upper landing and both street approaches. At Pelican Wharf the host and checkout were visible at 800 × 450 and 3840 × 2160. An expired shift could be retried. Staying kept the visit open and leaving restored the street, room and pending route.
* Two isolated local clients ran the service check using the regular and NVIDIA Vulkan renderers. The same plate and drinks reached the expected seats. The receipt charged 1,200 and 350 cents once each. The noon and 21:30 views included the well and kitchen pass. The NVIDIA engine printed `OpTypeRayQueryKHR is not supported yet.` at startup. The run completed, but that warning and the separate mirror device loss still need review.
* A 48 kHz WASAPI capture at the game's default effects level, with music off, measured idle at −38.2 dBFS RMS and acceleration at −30.9. The bottle measured −38.2 and the soda valve −38.5, with distinct glug and spray sounds. The engine stopped on focus loss, resumed on focus return and stopped on exit. The shower stopped when released. No clipped or discarded samples were observed. The separate Tokyo ride included a driver, passenger, doors and parking. This measures the game mix before speaker or headphone output.

## Published 46.1 package

[Windows playtest 46.1](https://github.com/Maergoth/rro/releases/tag/playtest-52886699490-1) has nine uploaded files. The ZIPs matched their SHA-256 digests and both version stamps matched the tag. The client full scan verified all files, and the launcher self-test and installed version passed. Publication does not establish the running world version.

* `check-packaged-client.py --archive` resolved 506 imported paths per renderer and reported all 15 success markers on each, including 58 effects. After the last success Windows held the temporary RTX directory open and cleanup failed with sharing violation 32. The follow-up test runner retries only that error. A separate child held the directory for 230 ms and cleanup succeeded in 360 ms. Permanent locks and unrelated errors still surfaced. The complete package run predates the retry.
* Fresh profiles using the installed projects repeated the Tokyo ride, Wakaba and Fujimori views, Takada to Haruno walk in day, night and rain, and Provence views. The 48 kHz ride capture measured −38.1 dBFS RMS at idle, −32.3 with two occupants moving and silence once parked. The effects capture reproduced the bottle and soda levels. Neither capture dropped samples. The wet Great Lakes Relay turns ended within 0.55 m of target in both builds. The cabin light factor moved from 0.093 to 0.301 on entering the lit forecourt.
* Two local clients using the installed regular and NVIDIA projects repeated the bar sale, ID challenge and delivery. Both diners had their glasses and the intended guest had a plate. The installed host, checkout, restaurant editor, billiards, pinball, darts and seated breakfast were captured at 800 × 450 and 3840 × 2160. The editor saved and returned successfully, but a foreground building obscures the near parking spaces at Harbor Light Grill. The meal prompt below was reproduced on 46.1.

## After 46.1 on develop

* Placing a home-cooked meal clears the carry hint immediately. A rendered apartment visit played pool, pinball and darts, then plated and ate an herb omelet while seated. The test now checks the notice at the moment the plate lands.
* Salt Crypt places the map beneath the room on a tall phone and alongside it on a wide phone. Portrait and landscape captures at 800 × 450 and 3840 × 2160 covered the exits and gear comparison. The arcade drill passed 8,036 checks across 110,458 ticks including tapping the map, using a direction button, rotating during a walk and reopening the pack. The 13 server arcade tests and client script validation passed.

* Home and restaurant plan views use the actual street as a backdrop, leaving the draft and parking controls in front. Headless checks at 8 Coral Road and Harbor Light Grill covered all four rotations, pan, zoom, parking selection, storey undo, first person, saving and camera return. The largest projection discrepancy was under 0.001 pixel. The commercial layout and city access checks passed. The updated plan still needs a rendered check in the installed game.
* Guest and crew labels now account for trays in motion and their contents. The HUD fixture reproduced four failures before the fix and passed at 800 × 450 and 3840 × 2160 afterwards. Headless restroom and garage checks passed, including 20 garage cases covering dimensions, access and moving the garage. Pump appearance, the moving garage door and tray occlusion need an installed visual check.
* The next packaged world reads its build from its own release stamp and reports it on /health. Development or malformed stamps yield null. The 32 updater, sanitation and presence tests passed, including a loopback launch, failed update recovery, and restroom supplies and cleanliness across shifts and a restart. The public 46.1 health response predates this change.

The Game to-do tab of R&R Feedback tracks the remaining installed, two-PC and live-world checks.

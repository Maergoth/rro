# Street and restaurant playtest notes

The [46.1 Windows build](https://github.com/Maergoth/rro/actions/runs/52886699490) uses revision `a84d578d`. Local service tests use temporary profiles and an isolated server. See the final section for changes made after that revision.

## Parking and driving

* Automatic parking checks the full street face of every claimed business and every residential lot with a deed or lease, including a single occupied apartment. It leaves the opposite curb available. Property changes update the next allocation and invalidate an affected Auto destination. Existing player parking records and manual driving remain under the normal parking rules.
* Diners use marked restaurant spaces, then the public court, then available street bays. The server checks both sides before placing a new personal car, delivering a tow or responding to Bring car. It skips driveways, crossings and the inside of divided roads. The client draws bay outlines and a P marking.
* Mapped turns close enough to trap a driver share right of way. Tight two-arm bends also admit one direction at a time. Traffic joins outside the turn, with room for a queue before a marked crossing.
* A built-in navigation display offers Maps, Auto and manual takeover. The cabin uses the regional units and an integrated fuel or charge display. The motor and road mix follow the occupied car. Losing focus releases the pedals and lets the vehicle coast.
* See [server controls](SERVER_README.md#players-logs-and-saves) for Bring car and phone recovery. In the update after 46.1, open **Utilities → Support → Map credits** on the phone for the map sources.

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

## December 31 restart handoff

These changes are on the development line after 46.1. The checks below used isolated local profiles. The running world was left alone. The previous installed results above describe 46.1, so they do not establish that the new shaders or interactions work in a player package.

**Release boundary.** Verify the candidate commit against both the development and integration checks. A pass on `test` or a headless Windows rehearsal leaves the published pair and the running world unchanged. The [host guide](SERVER_README.md#health-and-diagnosis) explains how to check the world build after a separately authorized update. Keep the [recovery guide](WORLD_RECOVERY.md) with the host.

**Two checks require an installed client.** The [Alpha 2 tracker](ALPHA_BACKLOG.md) still verifies 35 of 35 scenarios. The strict `npm run check:alpha` also checks [two open reports](POLISH.md#alpha-2-follow-up) and exits with status 1. Check whether DLSS survives two launches on the affected PC and compare moving past a counter with turning to look at it in a live shift.

| Check | Evidence from the development tree |
| --- | --- |
| Server build and targeted tests | `npm run build:server` succeeded. All 80 tests passed across city presence, weather, sanitation, update retention, crew rides, guest parking, phone, city services and the release boundary. An accepted 9 m/s impact cost 7 Mental Health once. Replaying it and reopening the database preserved the single debit. |
| Street encounters | `node tools/three/check-street-life.mjs` exercised approach, blocked reach, walking away, both bumpers, misses, all six coats, settling and roof clearance. Of 9,000 sample local visit IDs, 249 selected animals. The six models had 104,044 tapered tufts in total. The check also verifies the street light layer on the coats, ears and hand, and camera recovery on interruption. The sampled purr and dog response stayed below clipping. Audibility and mix still need a listening check. |
| Street layout and traffic | The same check used the current Kanto survey. Its 49 sampled pages contained 20 signal heads, 246 stop signs, 84 hydrants and 114 cable spans. All 102,344 lane checks passed. Auto waited through a red light and resumed. See [vehicle checks](performance/CITY_VEHICLES.md) for local queues. |
| Foot routes and towers | `check-city-walkers.mjs` covered 13 regions, 65 routes, 68 visits, 87 crossings, 82 commutes, 24 carpools, 51 blocked walks and 876 sidewalk samples. `check-tokyo-frontage.mjs` covered 117 Kanto, 54 Kansai and 31 Gulf Coast towers. Both scripts are under `tools/three`. |
| Local play paths | `node tools/three/check-city-client.mjs` covered a moving crowd at 8 Coral Road, a wave, a fall and recovery, and the home plan. A 42 cm rise reproduced a 43.5 cm return error near the end of the fall. Blending back to the route height reduced it to under 3 cm with 50 ms left and under 1 mm at handoff on both uphill and downhill tests. Separate runs with `--studio` and `--ride` covered Harbor Light Grill and a driver and passenger. `node tools/validate-godot-project.mjs` passed after the phone help changes. |
| Lighting and materials | `check-street-sun.gd` passed daylight, weather, room rotation, shadow masks, streaming, indirect light and midnight checks. `check-normal-pages.gd` covered three shared texture arrays, 15 joints, seven quality combinations and unloading. A headless probe checked 45 street shader fields and the coat inputs for motion, stroke and hand position. GPU compilation and appearance still need a rendered check. |
| Terrain regression | `check-city-terrain.gd` passed on the 13 regional planning snapshots, covering 743,243 deeds, 733,051 walks, 29,674 drives, 650 venues and 8,371 sampled streets with crossings. These snapshots predate the current server map. |

**Tokyo animal walks.** Approach either end on the public sidewalk, look down and press **E** when prompted. These are household walks sampled on the isolated Kanto map. The animal may be elsewhere along the route, and timing and occupancy can change which visits appear.

| Animal | Start | Other end |
| --- | --- | --- |
| Shiba | 6 Takada Station Avenue | 16 Takada Station Avenue |
| Beagle | 16 Kibogaoka Way | 24 Kibogaoka Way |
| Sheepdog | 50 Torii Market Road | 41 Torii Market Road |
| Ginger tabby | 27 Ariake Canal Drive | 15 Ariake Canal Drive |
| Tuxedo cat | 48 Ariake Tower Way | 62 Ariake Tower Way |
| Siamese cat | 1 Shinden Hill Lane | 13 Ume Garden Avenue |

Two local observers checked 315 routes in six areas. They agreed on all six animals. Replaying the same stroke on the second observer let the original reaction finish without restarting it. Repeat this check on separate PCs after the update.

**Petting from close range.** At a 55 cm approach the old crouch put the camera about 5 cm inside the sheepdog’s head. The new reach follows the animal’s size, leaves space for its muzzle and releases if the player steps out of reach. In 8,778 headless pose samples (all six animals, 30–130 cm away, ground heights within 35 cm), the camera stayed at least 35 cm above the crown. Check the face, ears and hand at the closest point on the installed build. Separate checks cancelled six active coat jobs and exercised 24 returns at fixed and uneven frame intervals. No retired jobs remained, and petting one animal left an identical neighbour’s coat undisturbed.

**Delayed audio.** A 610 ms delay used to skip the purr or huff for the second observer. The street test now sends the actual **E** event to a second local view for every coat. After its next 20 ms step, the positional voice at the animal’s head was 300 ms into the clip. A duplicate report and a stroke received after 1.65 seconds added no voice. The 58 restaurant effects and separate kitchen timers passed with the same mixer. Listen for a clean onset on the second PC during the live check.

**First encounter cost.** Generating an animal's shape synchronously took 4.61–6.53 ms in a cold headless run. The street now builds the arrays on a worker and installs the finished parts in short steps. Two runs measured longest main-thread assembly steps of 0.36–0.62 ms across the six types and under 0.07 ms for the returning tabby. The interruption check removed the walker during preparation and left no animal attached. This excludes GPU uploads, shader compilation and rendered frame time.

**Phone and guides.** On the phone, open **Utilities → Support**. Try searching **emergency charge**, turn the phone and press **Back**. The result list should keep your place. Clear the search for **Map credits** or **Copy support details**. The isolated `check-shared-ride.mjs --tow` run covered those controls, four source links, a miss, returning to a scrolled list, rotating an article, rejecting a stale quote, towing and home charging. It did not open an external browser. The [player guide](GAME_README.md#find-help-while-playing) and [career guide](CAREER.md#use-your-phone) follow the same route.

**Family home and new lease.** After building the server, run `node tools/three/check-shared-ride.mjs --directory` without an image directory for the headless walkthrough. It passed on a temporary profile. It checks the walk through the bedroom doorway to the wardrobe, cooking and eating a herb omelet, changing channels from the sofa and switching off the TV. On the street it checks the rental charge, waits for the furnished floor, takes the common stairs and confirms that **My home · Unit 201** in Maps leads to the leased entrance. The sale sign is a separate destination. Check the transition and the door number visually on the installed update.

**Relay.** The cover pivots at the edge of the inlet and the EV contacts differ from the fuel throat. The handle, strain relief and cover share the existing batch. The headless `check-relay.gd` and `check-refuel-grip.gd` runs passed with a largest measured palm gap of 14.6 mm or less. Two local clients passed `check-shared-ride.mjs --services` for fuel and charging, including the observer seeing the cover open before docking. Check the cover, grip, reflections and hose at arm’s length on the installed builds.

**Documentation and regression checks.** Godot validation found zero analyzer errors or warnings across 487 scripts. Data validation passed. All 103 targeted Node tests passed across release boundaries, launcher handoff, CI selection, phone, sanitation, vehicle energy, city presence, services, housing and urban density. Local paths and section links were checked across all 100 tracked Markdown files. These checks cannot establish rendered quality, playback, external website availability or installed performance.

**Before release** run the integration and package checks on the intended revision. Check the Windows launcher, Vulkan startup and first approach to a pet in the packaged game. Inspect the coat against a bright sky and in shade, listen during a stroke, step away and approach again. At Takada and Haruno check first-turn crowd loading, signals, puddles drying, curb detail, cold passenger boarding and a rapid stair reversal.

**After an authorized restart** compare the world health build with the intended package, connect from two PCs and reconnect. Check a shared wave, impact and single Mental Health charge, a ride, towing and saved parking. Walk through the builders and a live restaurant from both sides of the counter. Inspect tray and label occlusion, ID portraits, drink levels, service audio and upper-floor routes. Confirm restroom stock survives the shift. Keep the outstanding installed and live items open until observed.

The Game to-do tab of R&R Feedback tracks the remaining installed, two-PC and live-world checks.

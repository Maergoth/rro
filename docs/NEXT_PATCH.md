# Street and restaurant playtest notes

These changes are on develop after the 45.1 playtest. Validation used an isolated local server and a headless Godot 4.4.1 client. The live world and installed game were left alone.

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

## Still to check

Use the installed clients for the Tokyo road paint and traffic, shared parking after an address change, dashboard legibility, actual sound balance, shadows and reflections, occlusion while building, movement into and out of furniture, and phone readability at both screen sizes. These checks require the packaged assets, GPU or audio output. Publication and the remaining playtests are tracked on the Game to-do tab of R&R Feedback.

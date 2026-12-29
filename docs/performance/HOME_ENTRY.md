# First entry and stair reversals

Run `node tools/three/check-home-entry.mjs` with the built server and staged client. It starts a fresh headless Godot process for each address, with an isolated profile. Use `--render` only for an explicitly approved Vulkan review with `GODOT_VULKAN` set. The script disables input and focus, checks the offscreen position and writes per-frame timings and rendered views to `run/world-pass/home-entry`. Use `--out` to keep separate runs.

The check starts with a driving shell, approaches on foot, checks the first finished room, leaves by 64 metres, returns, then changes one floor finish and removes one piece of furniture. At 17 Shiro Way it also turns around on a switchback mid-flight, walks back up and checks that the stair core and overlapping furnished flat survive. Each test isolates one property at its surveyed elevation. Traffic, remote players, the live restaurant and surrounding geometry are outside this measurement.

## Local development measurements

Godot 4.4.1 standard client, Vulkan Forward+, RTX 5090, High, native 1600 × 900, 4× MSAA, cap 240, VSync, frame generation, upscaling and rim lighting off. One before and one after trace per address. Each cell shows the earlier value followed by the revised build. These peaks measure individual visits and can vary with system load.

| Address and visit | Longest property stream call, ms | Pipeline count increase | Longest frame interval, ms |
| --- | ---: | ---: | ---: |
| 12 Coral Road, first | 61.35 → 68.16 | 111 → 114 | 954.70 → 1064.33 |
| Coral, return | 9.35 → 3.53 | 36 → 9 | 17.15 → 14.03 |
| Coral, edited | 8.60 → 6.65 | 33 → 6 | 16.43 → 14.37 |
| 17 Shiro Way, first | 120.95 → 62.36 | 112 → 91 | 1166.38 → 1141.04 |
| Shiro, stair reversal | 12.34 → 3.58 | 26 → 0 | 17.89 → 5.26 |
| Shiro, return | 10.46 → 3.06 | 54 → 6 | 17.68 → 13.24 |
| Shiro, edited | 10.77 → 4.14 | 57 → 9 | 46.27 → 14.54 |

The cold visit includes the first draw of the entire test viewport. Both first draws still take around a second. Coral's cold stream peak also increased. The revised peak lighting update was 2.60 ms and the longest city tick was 0.22 ms. Delayed whole-viewport GPU samples peaked at 0.95 ms. The counters combine reflection and other GPU work. Pipeline counts can arrive several frames after the request. A slice label identifies its first operation, so a label alone cannot attribute the full cost to a single furnishing or shader.

Headless cold property calls peaked at 17.39 → 5.55 ms for Coral and 18.50 → 4.52 ms for Shiro in the equivalent pair of traces. A later concurrent run measured 6.89 and 16.43 ms. Keep timing out of the deterministic assertions. The six before and after room PNGs matched byte for byte.

## What changed

Districts reuse immutable shader programs per relief level, keep a bounded set of raw furnishing models and prepare catalogue data alongside the shell. Each room still owns its mesh copies, surface parameters, footprints, contacts, door state and lighting. The test checks cancellation, a direct load racing the worker, all four relief levels, edited furniture and release on district teardown.

Long moves now keep incremental loading active. The near 32 m collision ring, a saved indoor pose and a newly requested nearby tour still resolve immediately. The 340-plot survey in `check-city-properties.gd` reverses a 1.78 km tow before the street has loaded. `node tools/three/check-city-lateral.mjs --uploads` covers the four street orientations, a restored 14th floor, an immediate tour from the pavement, rapid 20-storey reversals and worker handoff.

Further work needs to isolate first-use pipeline creation, room publication and reflection work during the installed game's loading and walking path. The 4.17 ms frame target remains open.

## Paired home interruptions

Run `node tools/three/check-home-pair.mjs` after staging. Two headless Godot processes run the current project with separate profiles and a shared server on loopback. A third process replaces the visitor after a forced disconnect. The server log records a deliberate WebSocket close with code 1006. Each address uses fresh accounts and an in-memory database.

At 151 Danneel Street the interrupted client had saved the correct position halfway up the private stairs but lost its path on reconnect. It now reconstructs the flight and facing from the saved feet, height and actual opening. The visitor resumed at the original height of −3.349949 m, reversed a step and finished the climb. The lateral check also covers 380 checkpoints over two private flights, through landings and both directions.

At 17 Shiro Way the host saw the visitor at the correct height on the public switchback. The visitor reversed, climbed to the next landing, returned to the flat and saw the host sitting at the desk chair. The guest disconnected inside, lost the key and rejoined on the apartment landing. The locked door blocked entry.

Both addresses previously dropped an occupied room during a furniture edit. Each client now keeps the old floor and collision until the replacement is complete. At Shiro the shared staircase and adjacent flat survive the change. A separate test interrupts a private stair edit with a newer save and checks that only the latest version takes over.

The paired checks exercise local development clients. The installed game still needs visual review with two players, a live shift and the production update path.

## Furnished homes and interrupted activities

Run `node tools/three/check-home-pair.mjs --fixtures` with the same local setup. For one case, use a command such as `node tools/three/check-home-pair.mjs --fixtures=studio jp-kanto`. Each case starts a new server and uses a real purchase, two player accounts and a key. The check sets starting positions near the fixtures, then uses the street camera and interaction key. The server stores the return position before the test cuts one client connection. The cases below passed headless.

| Address | Case | Observed behavior |
| --- | --- | --- |
| 17 Shiro Way | studio | A guest could not operate the fridge, burner or breakfast counter. The owner disconnected holding ingredients and found both portions on return. Cooking, plating and eating consumed one portion and awarded rested XP. |
| 17 Shiro Way | shower | The vanity obstructed the straight camera line. A slight angle now clears it. The guest and observer both received two privacy covers. The host could use the shower after the guest rejoined standing in the bathroom. |
| 151 Danneel Street | breakfast | A cooked omelet survived the owner's disconnect. Serving and eating it did not deduct a second portion. |
| 151 Danneel Street | lounge | A guest operated the lamp, tuned the TV and sat down. The host saw the occupied sofa and could sit there after the guest rejoined. The TV and light were local to the guest and switched off on reconnect. |
| 151 Danneel Street | laundry | The guest started and paused a wash upstairs, walked through the bedroom doorway and opened the dresser. The host's fixtures stayed idle. The guest rejoined upstairs with the drawer closed and the washer idle. |
| 151 Danneel Street | bath | After installing a Brook bath, the visitor filled it and soaked. The host saw the covers and an occupied prompt. A second tap could no longer start a fill under the visitor. The host filled and used the bath after reconnect. |

The studio previously had a refrigerator and burner without a serving surface. A one-metre counter now sits end-on beside the computer desk. `node tools/three/build-city-world.mjs --check` verified the generated catalog for 13 regions. The survey revision stayed `48be5cd719e91b2f`. Existing fitted studios receive the extra deed fixture on a server upgrade only when the saved layout exactly matches the old stock design and there is inventory space. The migration test in `tests/city-housing.test.mjs` checks unchanged storage, existing IDs, edits, a full inventory and repeated startup. A player with a custom layout can place a counter or table without changing the rest of the home.

Run `node tools/three/check-home-entry.mjs --rooms` for the camera checks. With explicit approval and `GODOT_VULKAN` set, add `--render` for the isolated room captures. The follow-up Vulkan review showed the counter clear of the entry at 17 Shiro Way and the shower visible past the vanity. At 151 Danneel Street the wood floor stayed continuous in the bedroom and the stair landing remained visible by day and at night. The upstairs reading lamps cast warm pools of light after dark. The edited bath and toilet fit closely together. The installed client, surrounding buildings, moving occupants and the observer's view of privacy coverage during a connection loss still need review.

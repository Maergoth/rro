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

## First furnished frame after a restaurant start

Add `--venue` to the entry check to build Harbor Light Grill or Asakusa Lantern and draw 12 frames before the first approach. This keeps the restaurant and the new home in one district. The camera moves from the restaurant to the isolated test property. The route omits traffic, diners, other players and the trip between sites. Use a new `--out` directory for each cold run. The trace separates the driving shell, approach, first visible room, lighting updates, viewport GPU samples and pipeline counts. Timings include work outside property streaming.

An earlier pair without the restaurant drew the first exterior frame in 996.40 and 1018.94 ms with fresh profiles. Repeating the same run with just the corresponding Godot user cache brought those peaks down to 72.60 and 63.34 ms. That large startup cost is separate from a second pause on first seeing a furnished room. In a diagnostic run showing furnishing groups separately, the ceiling lens alone took about 390 ms to appear.

The wall rocker and the warm ceiling lens now share a shader and vertex format. Switches still control each flat independently. A district shares immutable shader programs for restaurant and home finishes, while the individual rooms keep their own surface settings. A staged home matches the street's MSAA level from the start. When starting away from home, the existing one-shot preview also draws a real nightstand, diffuser, water and pane. The preview adds startup work, which the table includes. Setting up the private view, drafting the plan and preparing furniture can now run on separate frames. Interruptions before and after drafting release the room and its children.

In the first ceiling close-up the entire fixture clipped to white. The revised lens keeps a warm centre and a softer edge inside a dark bronze housing. The same mesh and shader handle both switch positions. The Vulkan room review at Danneel and Shiro showed the housing stayed visible when the lens lit up. Turning it off left the upstairs fixture on.

After shader sharing alone, the Coral approach still took 1,842 ms. Raising the priority of texture decodes in isolation merely moved the queue of about 410 frames to furniture geometry. Including geometry moved it again to the first range. The district now prioritizes the current walking approach as a whole. The street batch uploads first, then one floor runs up to two texture decodes, one geometry job and one fixture import concurrently. That fixture replaces the previous three concurrent imports. The restaurant retains its original three-job lookahead. Driving and background shells retain normal priority. A cancellation check forces cold imports and verifies that releasing the stage also clears the material pages, worker receivers and furniture nodes.

One fresh Vulkan run per address before these changes and one with all changes, under the same High settings above. All durations are milliseconds. The walk-up starts after the exterior frame and includes eight more samples inside. Its elapsed time spans many frames.

| Measurement | 12 Coral Road | 17 Shiro Way |
| --- | ---: | ---: |
| Initial restaurant through 12 frames | 2,426.01 → 2,840.92 | 1,807.58 → 1,924.99 |
| First exterior frame | 971.07 → 917.86 | 866.52 → 904.56 |
| Elapsed walk-up | 2,439.91 → 201.80 | 989.45 → 261.97 |
| Longest walk-up frame | 561.90 → 51.79 | 513.84 → 39.85 |
| First visible furnished frame | 561.90 → 5.73 | 513.84 → 7.33 |
| Longest property stream call on first visit | 11.86 → 7.23 | 14.27 → 8.33 |
| Longest frame after a 64 m return | 10.00 → 8.48 | 7.56 → 5.18 |
| Longest frame after a floor and furniture edit | 10.29 → 7.53 | 7.91 → 5.72 |

First visible room draw pipeline counts fell from 10 to 1 and 11 to 2. The Shiro stair reversal peaked at 5.08 ms, with no new pipelines. The slowest walk-up frames coincided with 2.63 ms and 1.23 ms of property streaming. The exact operation changed across runs, so attributing these pauses to a specific mesh would be premature. The isolated `--rooms` review skips the restaurant and preview entirely. Starting that way, the first furnished frame still took 701 ms at Danneel and 759 ms at Shiro. The 4.17 ms frame target remains open. Repeat the installed first visit both at home and during an active shift with other players.

On a separate headless run, `node tools/three/check-city-client.mjs --stream` brought in 134 frontages with a 2.38 ms peak, then furnished five rooms in 570 slices with a 5.74 ms peak. The 64 m return at Coral peaked at 3.42 ms. These are CPU streaming samples. The host check still showed active diners across the road. The headless dining route separately covers a partially loaded second restaurant, the full cast and a reversal.

## First plant and fittings

The trace now separates time in the stream call, draw and rest of the frame. It also reports texture upload, fixture generation, mesh upload, plan and prefetch costs for each slice. In a fresh `--venue` run at Coral, the plant frame took 36.90 ms. Fixture generation accounted for 32.87 ms while texture upload across the whole approach took 0.69 ms. Shiro used 0.95 ms on texture upload.

If the first restaurant already imports a home fixture, the district now retains the unpainted model. Only the five home fixture paths qualify. The restaurant releases the callback after setup, each home gets private meshes and material slots, and incremental restaurant loading keeps its worker queue. Repeating the test brought the peak fixture generation at Coral to 0.40 ms. All six room captures at Coral and Shiro matched byte for byte. The first exterior draw from this interior-only start still took over a second.

Use `--venue --frontage` to start with the restaurant's mapped exterior and interior together. The test uses the restaurant door and orientation on a level surface at the test home's elevation. This gives exterior shaders a first draw during startup. Two new profiles per address compared preparation of the primitive geometry during the first walk-up with preparation once at district construction. The first restaurant measurement starts **after** district construction. It excludes the one-time preparation cost. All durations below are milliseconds.

| Measurement | 12 Coral Road | 17 Shiro Way |
| --- | ---: | ---: |
| Restaurant through 12 frames | 2,948.48 → 3,193.94 | 2,499.58 → 2,809.84 |
| First exterior frame at home | 10.57 → 9.74 | 8.54 → 8.11 |
| First furnishing prefetch | 9.52 → 0.15 | 10.89 → 0.14 |
| Elapsed walk-up | 149.80 → 144.10 | 225.80 → 227.05 |
| Longest walk-up frame | 11.48 → 7.43 | 12.98 → 6.95 |
| First visible furnished frame | 4.14 → 4.13 | 7.10 → 6.84 |

All six room captures matched again. Both revised walk-up peaks were during wall assembly. Neither the startup cost nor the remaining frames above 4.17 ms are resolved. Test the installed build under actual shift load before drawing conclusions about play.

## Wall panels and floor finishes

The first two furnished floors at Shiro repeated the same wall joins. Each room copied the model from the GPU, read back its vertices again and rebuilt the edges. The district now retains the joined vertex data with the unpainted panel. Every room still creates its own mesh and materials. For tile floors, the texture mipmaps are ready before the room batches its first row.

The initial restaurant can supply exact matches for the starter home's construction files. The test found six of eight at Coral and five of eight at Shiro. Missing files share the single furniture import queue. Custom layouts exceeding the 12-model cache use the normal on-demand path. The headless check compares cached panel data with a fresh join, checks independent materials, and cancels a floor with a pending model import.

Two fresh `--venue --frontage --render` runs per address compared the old and new panel handling under the same High settings. Each construction sample counts the full property stream call once if it prepared a construction model, assembled wall pieces or started in the floor tile phase. Those calls can also do other work. The sum below excludes time waiting between frames. All times are milliseconds.

| Measurement | 12 Coral Road | 17 Shiro Way |
| --- | ---: | ---: |
| Initial restaurant through 12 frames | 3,073.72 → 2,941.95 | 2,848.95 → 2,870.92 |
| Peak wall assembly | 4.72 → 1.61 | 7.09 → 1.99 |
| Peak floor tile phase | 4.75 → 1.22 | 6.09 → 1.86 |
| Longest construction sample | 4.75 → 2.32 | 7.11 → 3.87 |
| Sum of construction samples | 34.26 → 13.22 | 64.88 → 26.00 |
| Elapsed walk-up | 145.50 → 140.17 | 333.61 → 236.51 |
| First visible furnished frame | 4.17 → 4.13 | 7.24 → 8.82 |

The six cold, return and edited room captures matched byte for byte. Shiro's first furnished frame got slower in this pair. Its longest walk-up frame fell from 52.70 to 18.08 ms. The latter included 16.11 ms after Godot's draw signal and 0.007 ms of property streaming. An intermediate run that prefetched construction models without reusing restaurant panels also recorded a 44.49 ms scene generation call at Coral. The figures do not establish a worst-case bound or identify the cause of the post-draw wait.

## What delayed the first interior at Shiro

The 18.08 ms frame was the fourth settled interior sample. Godot spent 1.90 ms between draw callbacks and reported no new pipelines. The 16.11 ms interval after drawing includes frame pacing, input, scheduling and possible device waits. GPU timings arrive late. The trace cannot isolate a driver wait by itself.

Run `node tools/three/check-home-entry.mjs --venue --frontage --pacing` to hold 17 Shiro Way and its camera fixed. Each phase settles for 18 frames, samples 360, then times 24 separate 2 ms sleeps outside the frame samples. The headless check passed the initial visit, cap changes, stair reversal, return, edit and teardown. Its dummy renderer does not measure draw waits. With approval, append `--render` to get `jp-kanto/slices.json` and `timers.json` with the Vulkan trace. Sampling now resumes on the frame following image capture. Previously, the first reversal sample could inherit the entire PNG readback time from a prior draw.

Three fresh Vulkan processes used the High settings above. The first two used ordinary Windows timing. In the third, a separate test harness asked Windows to ignore high-resolution timer requests for that process only. The cap went from 240 to uncapped to 240. The timer remained coarse throughout. The project makes no system or player timer policy changes.

| Timing | Median measured 2 ms sleep by phase, ms | 99th percentile after draw by phase, ms | Waits over 7 ms by phase |
| --- | --- | --- | --- |
| Ordinary A | 2.50 / 2.50 / 3.00 | 2.75 / 0.03 / 2.72 | 0 / 0 / 0 |
| Ordinary B | 3.00 / 3.00 / 3.00 | 2.74 / 0.03 / 2.77 | 0 / 0 / 0 |
| Coarse timer | 15.66 / 15.64 / 15.76 | 10.78 / 0.03 / 10.59 | 117 / 0 / 120 |

With coarse timing, no fixed-camera property stream call exceeded 0.031 ms, and the pipeline counts held steady. The stair reversal also showed 15.99 ms after drawing. The cold, return and edited images matched across all three runs. This reproduces a frame cap delay without any new artwork entering the scene. [Windows can reduce timer precision for hidden processes](https://learn.microsoft.com/en-us/windows/win32/api/timeapi/nf-timeapi-timebeginperiod), and [the test override is per process](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-setprocessinformation). The original run did not measure timer precision. Repeat the same walk in the foreground installed game at 240 before attributing that wait to timer precision or changing the player's cap.

## Paired home interruptions

Run `node tools/three/check-home-pair.mjs` after staging. Two headless Godot processes run the current project with separate profiles and a shared server on loopback. A third process replaces the visitor after a forced disconnect. The server log records a deliberate WebSocket close with code 1006. Each address uses fresh accounts and an in-memory database.

At 151 Danneel Street the interrupted client had saved the correct position halfway up the private stairs but lost its path on reconnect. It now reconstructs the flight and facing from the saved feet, height and actual opening. The visitor resumed at the original height of −3.349949 m, reversed a step and finished the climb. The lateral check also covers 380 checkpoints over two private flights, through landings and both directions.

At 17 Shiro Way the host saw the visitor at the correct height on the public switchback. The visitor reversed, climbed to the next landing, returned to the flat and saw the host sitting at the desk chair. The guest disconnected inside, lost the key and rejoined on the apartment landing. The locked door blocked entry.

Both addresses previously dropped an occupied room during a furniture edit. Each client now keeps the old floor and collision until the replacement is complete. At Shiro the shared staircase and adjacent flat survive the change. A separate test interrupts a private stair edit with a newer save and checks that only the latest version takes over.

The original occupied-room check missed someone on the public stairs. A second-floor edit at 17 Shiro Way removed the entire visible stair core and an unrelated flat under that player. The new `check-city-lateral.mjs` case reproduced the loss before the fix. It now keeps all 20 levels of stairs through a switchback reversal at 5.8 m/s, with 82 simulated 50 ms ticks and movement substeps at 120 Hz. A lease on floor 17 during that edit leaves the incoming room intact. A separate lease on a floor about to appear cancels that preview, retains its neighbour and publishes the locked door. The headless access and paired reconnect tests also passed.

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

Use `node tools/three/check-home-pair.mjs --fixtures --offline=guest` and repeat with `--offline=host` to keep one process offline until the other player has claimed the fixture. Each invocation checks the Danneel bath and Shiro shower. Append `us-gulf-coast` or `jp-kanto` for a single address.

In the first Shiro run the guest disappeared after six seconds without a position report. The owner saw an available shower and still got “That fixture is in use.” The city keeps a seat, shower or bath reserved for eight seconds. The local observer now waits for the same deadline on those activities. A fresh standing pose or a roster that removes that person supersedes the deadline. Ordinary walkers keep the shorter timeout. The indoor name label stays hidden when the temporary washing actor gives way to the dressed pedestrian.

Both roles passed on a loopback server using development scripts and the Godot 4.4.1 executable from 44.1. The observer pressed the interaction key again after 6.25 seconds of silence. The prompt stayed occupied and the tap could not run. Both privacy panels remained visible in the scene tree until the actor disappeared. The checks also confirmed that the actor, panels and water were gone before the observer took the fixture. Times below start at process termination, partway through the last heartbeat interval.

| Address | Player disconnected | Frames observed with both panels | Time until release |
| --- | --- | ---: | ---: |
| 151 Danneel Street | Owner | 449 | 7.534 s |
| 151 Danneel Street | Key holder | 446 | 7.531 s |
| 17 Shiro Way | Owner | 438 | 7.460 s |
| 17 Shiro Way | Key holder | 451 | 7.621 s |

In each case the server confirmed the second occupant while the first process was still offline. The returning player stood beside the occupied fixture, could not interrupt it, and saw the dressed character again on receipt of the standing report. The regional device and walker animation checks covered label restoration, ordinary pedestrian expiry, seated occupants and immediate removal by a fresh roster. These were headless checks. Confirm the camera view and coverage on two updated installations.

The studio previously had a refrigerator and burner without a serving surface. A one-metre counter now sits end-on beside the computer desk. `node tools/three/build-city-world.mjs --check` verified the generated catalog for 13 regions. The survey revision stayed `48be5cd719e91b2f`. Existing fitted studios receive the extra deed fixture on a server upgrade only when the saved layout exactly matches the old stock design and there is inventory space. The migration test in `tests/city-housing.test.mjs` checks unchanged storage, existing IDs, edits, a full inventory and repeated startup. A player with a custom layout can place a counter or table without changing the rest of the home.

Run `node tools/three/check-home-entry.mjs --rooms` for the camera checks. With explicit approval and `GODOT_VULKAN` set, add `--render` for the isolated room captures. The follow-up Vulkan review showed the counter clear of the entry at 17 Shiro Way and the shower visible past the vanity. At 151 Danneel Street the wood floor stayed continuous in the bedroom and the stair landing remained visible by day and at night. The upstairs reading lamps cast warm pools of light after dark. The edited bath and toilet fit closely together. The installed client, surrounding buildings, moving occupants and the observer's view of privacy coverage during a connection loss still need review.

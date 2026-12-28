# Finding a slow frame

Compare slow frames with the client action log and the server timing files. Logs rotate at about 1 MiB and keep the previous file with a `.1` suffix. They record timings, counts and rendering state. No packets, chat, commands, passwords or character identifiers are recorded in these logs.

| Component | File | When it writes |
| --- | --- | --- |
| Client | `user://logs/frame-hitches.jsonl` | Restaurant and street frames above the adaptive threshold, with a 12 ms floor. Street frames of at least 33 ms also qualify during startup. |
| Action replies | `user://logs/action-latency.jsonl` | Non-movement actions with a matching reply during play. Batches share the frame logger's worker, with up to 64 replies per batch. |
| Server | `run/logs/server-hitches.jsonl` for Play.cmd or `logs/server-hitches.jsonl` for a dedicated host | Work lasting 40 ms, a tick at least 75 ms late, 25 ms of NPC work, or 20 ms of layout plus packet serialization |
| Capacity | `server-capacity.jsonl` alongside the server hitch log | Every 30 seconds. See [room capacity](ROOM-CAPACITY.md) for thresholds, scenarios and limits. |

The default Windows client path is `%APPDATA%\Godot\app_userdata\Rush & Revenue Online\logs\frame-hitches.jsonl`. A launcher can override the profile directory. The client records up to eight events per half-second batch, with additional count and peak time when capped. The server writes at most once every five seconds and includes the suppressed count on the next line. A quiet log can reflect sampling or work below a threshold.

On the [Windows playtest host](../SERVER_README.md#players-logs-and-saves), **Open logs** opens the active build's logs. Use **Performance** for an overview and **Live logs** to read hitches. `%LOCALAPPDATA%\RushRevenue\Server\current.txt` identifies the running build after startup. Pair a player's local frame and action files with the host's hitch and capacity files from the same time period. The repository's `run/logs` may belong to a different local world.

Separate startup from gameplay by checking `scene.loading_phase`. The values `shaders`, `frame_generation` and `sync` mark frames under the loading screen. They describe when a hitch occurred. Use [the entry probe](CROWD-RESULTS.md#loading-before-control) to compare cold and repeated entries.

## Quick report on this PC

Run `npm run perf:hitches` in the repository after a local shift. It reads the retained files including their backups. Use `--since` and `--until` for an exact window. The bounds include client frame end times and server intervals that intersect the window. To examine a saved pair of files use `--client <file> --server <file>` after the double dash.

```powershell
npm run perf:hitches -- --since 2026-12-16T05:45:07Z --until 2026-12-16T05:54:49Z
```

The report ranks up to ten focused frame gaps and ten server events by severity. **Concurrent server** is a time overlap on the same PC. **Source event** checks the timestamp of the last snapshot applied in that frame, which can point to earlier work. A dash means no matching sample. These associations are clues. Compare repeated events and check for a missed simulation deadline before attributing a hitch to the server. Neither log provides continuous frame statistics.

**Event loop** counts capacity windows with at least one delay of 40 ms or more. The three worst windows show the largest independent job maxima, HTTP activity and up to five recent jobs if available. Time filters apply to the window end. A window can contain many delays. Supply `--capacity <file>` to override the default `server-capacity.jsonl` beside the server hitch log.

Play.cmd hosts the simulation in [career.mjs](../../tools/three/career.mjs). The standalone server uses [index.ts](../../apps/server/src/index.ts). Both must enable the same timing collector. A second local window reuses the first host. Check the logs from the machine running the simulation when using a remote world.

## Find a delayed interaction

`npm run perf:hitches` also reads `action-latency.jsonl` beside the client log. To use a different file, add `--actions <file>` after the double dash. The slowest action line describes one reply, so its components add up within millisecond rounding. Movement, abandoned commands and replies that cannot be matched to a pending input are excluded.

- **Client queue** measures the click to the scheduled send. A client negotiating `actionMs` normally waits up to 50 ms plus frame timing. Older connections can wait a full second. A longer delay can mean a pause or a pending sign-in.
- **Server** starts at the validated input queue and ends immediately before sending the receipt. This includes time waiting for the shared tick and earlier actions. Compare against `server-capacity.jsonl` to isolate busy ticks.
- **Transport and polling** is the rest of the time through client dispatch. Network transit, socket buffering and client stalls can all contribute. Older hosts omit their internal duration. The report leaves both parts blank in that case.

### Looking works but walking stops

Check the client log for `WS move status=409`. A conflict alone doesn't identify the cause. The next `Movement resync` entry classifies it as a sequence gap, training seat, dining seat or other batch failure. It records the number of pending steps and the last confirmed sequence without player identifiers or coordinates.

The client can predict up to 180 steps at 60 Hz. A rejected step invalidates the following steps. The client drops unsent movement for that shift, preserves queued interactions and resumes at the position and sequence in the next server snapshot that includes the player. A training seat request waits for outstanding inputs to finish. If the wait exceeds four seconds, the request is cancelled and the player can try again.

Run `node tools/three/order-fixture.mjs --network` with the built server and Godot available to reproduce a rejected step and verify the next step on the same shift. The fixture uses a local, in-memory world.

## Match the clocks

1. Find the client event with the long `frame_ms`. Its UTC interval runs from `utc_ms - frame_ms` to `utc_ms`. Compare against `baseline_ms`. An unfocused window can be throttled intentionally.
2. Look at `calls.snapshot_total`. If absent, the frame did not apply a snapshot. The `scene` block still describes the latest applied packet. Its `packet_age_ms` measures time from socket dequeue to this frame boundary.
3. For a frame that applied a snapshot, find the server interval around `scene.server_ms`, in UTC epoch milliseconds. Server work starts at `startMs` (also written as ISO UTC `at`) and lasts `durationMs`. The scheduled tick starts approximately `lateMs` earlier. On separate machines, prefer `scene.server_ms` for this lookup because it comes from the server clock.
4. Compare `scene.server_gap_ms` with `scene.receive_gap_ms` between consecutive snapshots. Similar long gaps suggest uneven server cadence. A longer receive gap followed by a short one can indicate queued packets, an intervening slow client frame, or transport delay. `snapshot_age_at_poll_ms` uses the handshake clock estimate. It includes time in server work, transport and queues and can be slightly negative. It cannot measure network latency alone.

## Locate the work

- Server `ms` values exclude nested stages. Check `npc`, `movement`, `paths`, `snapshot`, `layout`, `view`, `layoutJson`, `packetJson` and `send`. Compare `maxGuests`, `maxWorkers`, `maxTasks` and `maxPacketChars` before drawing conclusions about load.
- New server samples break command handling out of `inputs` into fixed groups `inputMove`, `inputClaim` (claim or release), `inputTask` (task action), `inputKitchen`, `inputBar`, `inputTable`, `inputFloor`, `inputDining` (guest actions) and `inputOther`. Remaining `inputs` includes session checks, ordering the batch and preparing replies. Compare `inputCount` with `maxInputMs`, the slowest command including nested work. That maximum is already included in its input batch or tick.
- If `isolated-stall` appears without a full hitch record, check `loopMaxMs` against `inputBatchMs`, `tick` and `publication`. A delayed loop sample can span several shorter jobs. Compare `worstInputStagesMs`, `publication.worstCaptureStagesMs` and `publication.worstAdmissionStagesMs` separately. For a crew reconnect, a high `paths` cost often coincides with NPCs taking over jobs. Even a clean server sample can accompany a client frame hitch.
- At 40 ms and above, `beforeLoopPeak` lists up to ten recently completed server jobs before the process observed its largest delay. Read the rows oldest to newest. Each has a job name, duration and how long before the observation it finished. A large gap or an empty list leaves the cause open. The monitor gives the duration of its slowest interval without the exact boundaries. Jobs can fall outside that interval, so adding their durations would be misleading.
- For a spike with a quiet simulation, compare `http.families` with any `http` entries in that history. Each known API family has a request count and maximum elapsed time for the window. Unknown paths share `other`. Parameters and IDs are discarded. HTTP elapsed time can include waiting for the client body, admission and other work. Several fast requests ending close together can be worth profiling even if none reached 40 ms individually.
- Client `stages_ms` values include nested work. Avoid adding `snapshot_total` to its children. It covers layout merge, shift controls, `floor_snapshot`, `hud_snapshot` and activity panels. The floor includes staging, interior updates, guests, kitchen props and staff. The HUD includes `hud_index`, `hud_targets` and `hud_picker`. `calls` shows how often each ran in this frame.
- For a slow `spawn_guest`, compare `guest_setup`, `guest_dress` and `guest_pose` against `guest_wardrobe`, which measures separate work preparing clothing ahead of an arrival. For `activity_panels`, look for `portion_panel`, `visit_note`, `task_panel`, `activity_window`, `bar_panel`, `care_panel` and `guest_orders`. Frames without snapshots can still run `open_station`, `input_replies` or `shift_closed`. These timers cover synchronous work up to the first coroutine suspension.
- `socket_poll` measures socket polling. Small packets include synchronous `packet_decode`. At 32 KiB or larger, the client queues one background JSON job and continues polling and sending input. `scene.decode_wait_ms` measures the wait to start, `decode_ms` measures parsing, and `dispatch_wait_ms` measures time until the frame consumes the result. When `off_thread` is true, parsing overlaps the game. The waiting time can include a normal frame boundary. `packet_backlog` and `input_backlog` are counts at dispatch. Full snapshots refresh geometry. A compact snapshot reuses that geometry while replacing the moving subset.
- If `frame_ms` is high with small script times, compare `draw_calls`, `primitives`, `nodes`, window focus and renderer. Rendering, presentation, scheduling and other uninstrumented work are possible contributors. These counters do not establish GPU time or VRAM usage.
- `scene.resolution` is the floor viewport. On Forward+ the latest completed viewport timings are `scene.render_cpu_ms` and `scene.render_gpu_ms`. GPU timestamps arrive asynchronously. They can lag the hitch, overlap CPU work, or be unavailable during startup. Compare trends across several entries. Do not sum the numbers to predict the frame time. Headless runs without a rendering device omit the timings.

## Leaving home and boarding a vehicle

Filter on `scene.zone == "street"` and compare `driving`, `choosing` and `speed_mps` to separate boarding from motion. The watch follows a retained street when the restaurant screen closes. Compare `block_build`, `block_culling`, `chunk_apply` and `pending_blocks` during motion. District chunk replies of at least 32 KiB decode on a worker. The last chunk round trip includes network time, decoding and waiting for the next frame to deliver the result. Only the main-thread application of that result contributes to `chunk_apply`.

The home and street checks distinguish building the parked scene, warming the graphics pipelines, opening the front door, boarding, and driving. Run these from the repository root on Windows after staging the client. For the saved-settings test, use a disposable profile containing only a copy of the player's `display.cfg` in the game's user directory. Keep game saves and credentials out of it. Set `APPDATA` and `LOCALAPPDATA` to that profile for the test process. Without `--settings`, the tests use their standard fixture settings.

```powershell
node tools/three/stage.mjs
node tools/three/rtx-stage.mjs
$engine = "run/rtx-test/engine/godot.windows.editor.x86_64.exe"
& $engine --rendering-driver vulkan --path run/rtx-test/client --script res://../../../tools/three/check-home-facade.gd --resolution 1440x810 --audio-driver Dummy -- --settings
& $engine --rendering-driver vulkan --path run/rtx-test/client --script res://../../../tools/three/check-commute-hitches.gd --resolution 1440x810 --audio-driver Dummy -- --settings
```

**December 17.** The RTX 5090 ran Vulkan and Streamline with the saved Ultra RT preset, DLAA, 100% scale and a 240 FPS limit. The 1440 × 810 test window and synthetic street isolate the transition. A fresh application profile can still use the GPU driver's cache.

| Stage | Observed result |
| --- | --- |
| Initial exit before warming window glass | Three new pipelines. The second draw interval took 77.22 ms. |
| Home arrival with glass in the hidden preview | 32 pipelines in 153 ms. The whole warmup spanned 463 ms with a 55.3 ms peak frame. |
| Door after the change | 10.65 ms in scripts followed by 9.95, 2.52 and 1.64 ms draw intervals. Zero new pipelines. |
| Ready car | 1.48 ms in input handling. |
| Early boarding | 0.004 ms in input handling. Assembly finished over 47.59 ms, with at most 3.54 ms of additional work in one frame. The previous interrupted trial took 28.86 ms in one step. |
| Driving over a chunk boundary | Median 4.17 ms, p95 4.42 ms, p99 4.79 ms and maximum 7.16 ms. No intervals over 33 ms. The first drive interval was 16.64 ms. |

Early boarding can be cancelled with Escape or on focus loss. The time to finish depends on the frame rate. At 45 FPS in OpenGL the interrupted case took 225 ms in total, with 3.77 ms peak added work. These are local scene timings. Measure a real district download separately.

For a full local trip, set `GODOT` to the Godot 4.4 console executable, build the server and run `node tools/three/check-commute-live.mjs --capture`. The fixture generates starter stock from the server, checks cash, loans and the free bike, and starts a disposable HTTP server. It exercises the directory, a real purchase, parking, work arrival, property editing and guest checkout. Screenshots go under `run/commute-live`.

## Chesapeake capture on 16 December 2026

The UTC window above covers a local RTX 5090 session on Forward+ at 3651 × 2054. Of 42 focused slow frames, seven applied a snapshot and seven exceeded 50 ms. Only two overlapped recorded server work, both near 05:51:08 and both below 28 ms. There were also 19 unfocused samples. Viewport GPU readings ranged from 1.655 to 2.977 ms across the focused samples. These readings cannot exclude a present stall or work outside the floor viewport.

| UTC frame end | Gap in ms | What the capture establishes |
| --- | ---: | --- |
| 05:48:12.459 | 253.955 | One guest creation used 244.380 of 248.916 ms applying a snapshot. Six guest actors, zero packet backlog, 3.181 ms of background decoding. The finer guest timers were added afterward. |
| 05:47:07.021 | 210.991 | No snapshot. The longest measured script stage took 0.354 ms. The cause remains unknown. |
| 05:46:58.314 | 119.199 | Activity panels took 97.799 of 100.235 ms applying a snapshot. The capture predates the individual panel timers. |
| 05:54:48.239 | 116.346 | No snapshot, about 0.9 seconds before the desktop logged a clean exit. |
| 05:51:12.822 and 05:48:23.439 | 78.193 and 52.358 | Neither applied a snapshot. No measured script stage exceeded 1 ms. |
| 05:48:24.243 | 51.698 | The interaction picker took 23.315 of 26.150 ms applying a snapshot. It explains part of the delay. |

The server recorded 19 slow ticks and reported 11 suppressed events. The largest tick began at **05:52:12.154 UTC**, 4 ms late, and lasted 558.9 ms. It spent 520.2 ms handling inputs, 17.9 ms building the player view and 8.5 ms on NPCs. The old row cannot identify which input was slow. No focused slow frame overlapped it. The other recorded ticks took at most 61.1 ms. Compare input categories on the next run before attributing a delay in responding to a click to simulation load.

### Retest the first arrivals

The client now starts preparing the guest wardrobe during pre-open, once a staff skeleton is available. A worker loads resources and the main thread builds one outfit template at a time. Guests still use their chosen outfits. In an isolated RTX 5090 run, creating three guests took 219.6 ms with a cold wardrobe and 2.1 ms with the templates ready. After pre-open preparation the first two guests took 1.6 ms together. The slowest preparation step still took 12.6 ms on the main thread. These are isolated timings. On the next live shift compare `guest_wardrobe`, `guest_dress` and frame gaps through opening, including a shift joined after opening.

### Check hardware lighting and reflections with fixture shadows

Use a staged Forward+ client and its matching executable for these checks. From the repository root set `$engine` to the executable path and `$project` to the staged project directory.

```powershell
& $engine --path $project --script (Resolve-Path tools/three/check-reflections.gd).Path
& $engine --path $project --script (Resolve-Path tools/three/check-mirrors.gd).Path
& $engine --headless --path $project --script (Resolve-Path tools/three/check-rt-scene.gd).Path
```

The first checks steel and moving actors in Screen Space and Room Grid modes. The second checks an off-screen marker and occlusion in a mirror. The third checks triangle positions for walls, openings, joined tables, sliding doors and the player's body. Headless runs skip pixel comparisons.

Run the following checks with the optional NVIDIA Godot build and a device reporting Vulkan ray queries. Keep the output directory separate from the live profile.

```powershell
$output = (New-Item -ItemType Directory -Force -Path run/diagnostics/rays).FullName
& $engine --path $project --script (Resolve-Path tools/three/check-graphics.gd).Path -- --controls-only --require-rt
& $engine --path $project --script (Resolve-Path tools/three/check-hardware-rt.gd).Path -- $output
& $engine --path $project --script (Resolve-Path tools/three/check-character-shading.gd).Path -- $output
& $engine --path $project --script (Resolve-Path tools/three/check-mirrors.gd).Path -- $output hardware-rt
```

The character check places a worker and a diner beside a counter. It switches between the three character settings and compares fixed crops with hardware lighting and reflections toggled together. Keep the counter close. The same faces at the center of an empty room can pass even with the old shader. In the 800 × 800 Vulkan fixture, the old pass changed 13,814 pixels on the worker's face and 16,196 on the diner's shirt. After fading the single bounce out on fully rough materials, both counts were zero. The shader still lights the actors from fixtures and includes them in reflections on other objects.

The kitchen check compares each hardware effect with the same raster view. Mask 1 enables indirect lighting, 4 enables reflections and 5 combines them. The old hardware shadow flag is retired. Both Ultra presets use the raster shadow atlas and contact shading. It also checks a moving person, removing the last person, switching MSAA, resizing and releasing resources. Near mirrors use a dedicated reflected camera. The hardware pass skips reflection on those pixels to prevent double images. A separate plaster comparison toggles the first-person proxy. Before separating the actor mask it changed 12,294 pixels at 640 × 400. The same comparison now changes zero. The renderer keeps its original cel-shaded primary view. The separate Room Grid mode uses a short software ray on steel. The hardware reflection path disables both Room Grid and screen-space reflections.

With Lighting at Medium or higher, [Ultra restaurant shadows](../../apps/client-godot/scripts/restaurant_shadows.gd) use one fixed lamp and up to seven additional maps in first person. Both Ultra presets favor nearby work surfaces and keep one map available farther down a visible aisle. Homes use up to twelve tiles, counting two for a bare bulb. Both reserve two additional tiles for fading between sources. The 2048 × 2048 depth atlas uses 16-bit, equal 512-pixel tiles. Run [check-restaurant-shadows.gd](../../tools/three/check-restaurant-shadows.gd) and [check-home-shadows.gd](../../tools/three/check-home-shadows.gd) headless for turns, competing lights, the street camera and shadow limits.

[Street shadows](../../apps/client-godot/scripts/street_shadows.gd) project nearby people and vehicles onto the existing pavement and headlight passes. Each material accepts at most eight projections. Only the two facing lamp posts within 16 metres and the current vehicle’s two beams participate. Run [check-street-shadows.gd](../../tools/three/check-street-shadows.gd) headless to measure client selection time, range, fades and limits. These are soft approximations of body footprints.

Look for `room_lighting` in hitch reports to measure fixture selection and exposure at the kitchen pass. The [headless kitchen check](../../tools/three/check-kitchen-lights.gd) shifts the camera at the pass, walks both ways and checks the dimmer and work lights. During eye adaptation the ray pass only needs its 192-byte camera header. It retains the previous lamp array until the actual lighting changes or a walk through a crowded room calls for a different selection. This check covers CPU sampling and buffer contents. Measure GPU time separately.

The [room controller](../../apps/client-godot/scripts/room_rt.gd) uploads up to 96 nearby lamps. Room triangles stay resident between changes. Doors and people are sampled every rendered frame, skipping unchanged buffers. Diffuse bounce rays trace the room and doors. Steel reflections also see people. People within four metres use posed parts when available. Other people within twelve metres have simpler silhouettes. Look for `rt_scene` in hitch reports for that CPU work. Compare viewport GPU time and frame gaps separately. If setup fails, the client lowers hardware settings for the session.

In [first-person homes](../../apps/client-godot/scripts/home_room.gd), the Shadows setting controls nearby lights independently of hardware lighting. Off, Low, High and Ultra allow 0, 2, 4 and 8 shadow map slots respectively. A ceiling light or window uses one slot and an omnidirectional lamp uses two. The selector measures distance to the lit surface and favors visible areas. Low, High and Ultra reach 7, 10 and 14 metres, fading over the last fifth of that distance. Switches and blinds update immediately. Low **Lighting** uses ambient fill for the ceiling. Choose Medium or higher to see direct ceiling shadows. The overhead builder view uses sunlight instead.

Hardware lighting traces the sun from each eligible room surface toward the exterior wall. A ray that would exit through the roof is rejected before tracing. The resident geometry includes the staircase, furniture, walls, open bays, moving restaurant doors and lowered home blinds. The pass uses the district time and weather and stops just outside the room. It does not load street actors or test distant buildings. Clouds and rain reduce the direct beam while retaining diffuse sky light. Window light also contributes to indoor bounce.

The opt-in [home sunlight comparison](../../tools/three/check-home-sun.gd) needs a staged Vulkan ray-query client and the townhouse from `node tools/three/home-fixtures.mjs`. Run only with permission for rendered tests. It backs away from the staircase at five distances, isolates the sun from the ambient and fixture lighting, lowers and raises three blinds and checks the raster fallback. Moving the camera and changing the weather must leave the acceleration structure intact.

To check a home, face a faucet under a ceiling light with Shadows set to High and hardware lighting off. Move across the house and back, then toggle the circuit. The faucet shadow should follow the light immediately. With hardware lighting enabled, matte walls retain soft room fill without projecting a detailed copy of nearby objects. The headless `check-home-builder.gd` and `check-home-interactions.gd` checks cover the quality levels, camera movement, switches, daylight and lamp shades.

For a fixed 2560 × 1440 replay with 256 guests and 27 NPC staff, first generate the disposable snapshot described in [the performance notes](README.md). Use the same camera, renderer, upscaling, and frame generation settings, and close other GPU workloads. The test holds scale at 100% for both presets. The user-facing presets normally choose 150% when upscaling is off.

```powershell
$capture = (Resolve-Path run/diagnostics/room.json).Path
$profile = (Resolve-Path tools/three/profile-dining-room.gd).Path
& $engine --path $project --script $profile -- $capture render $output 1440p ultra
& $engine --path $project --script $profile -- $capture render $output 1440p ultra-rt
& $engine --path $project --script $profile -- $capture render $output 1440p ultra-rt dlss
```

On 16 December the first RTX 5090 comparison gave median dining-room frame times of 7.08 ms for Ultra and 7.14 ms for Ultra RT. Those short runs preceded refinements to lamp highlights and steel. The subsequent native and DLSS Quality runs confirmed hardware dispatch and successful teardown, but overlapped another GPU workload. Repeat the comparison on an idle GPU before drawing performance conclusions.

**Historical comparison before the shadow revision.** The follow-up RTX 5090 replay used 256 seated guests and 27 staff, 2560 × 1440 at 100% scale, Ultra RT with DLSS off and all three hardware features enabled. Over 90 measured frames after 24 warmup frames, the dining camera recorded 7.291 ms median, 9.188 ms p95 and 13.503 ms maximum. The kitchen recorded 2.669 ms median and 3.045 ms p95. The dining view issued 4,326 draw calls. Separate full snapshot decoding took 12.783 ms median and applying the room snapshot took 3.927 ms median. This fixed replay excludes live server traffic and does not benchmark an open mirror. Check the paired replay and live frame logs for stalls.

**December 17 shadow revision.** The same 256 guests and 27 staff on the RTX 5090 at 1280 × 720 with DLSS Quality gave Ultra 7.391 ms median, 9.098 ms p95 and 10.121 ms maximum. Revised Ultra RT gave 8.147 ms median, 9.337 ms p95 and 11.426 ms maximum over 90 measured dining frames. Counters confirmed contact tier 2 and four shadow lights on the floor and in the kitchen. Repeat both presets at the intended output resolution before comparing frame rates.

## Monitor service separately from rendering

Set `$shiftId` to the active local shift ID from `service_shifts` in `data/career.sqlite`. [watch-service.mjs](../../tools/three/watch-service.mjs) opens a fresh read-only connection each sample, reads aggregate counts in a transaction and closes it immediately. With `--follow` it samples every 30 seconds while the shift is open and skips busy reads. Omit that flag for a single sample or pass `--db` for another SQLite file. Use a fresh output file for each run so later analysis can distinguish sessions.

```powershell
node --no-warnings tools/three/watch-service.mjs --shift $shiftId --follow > run/logs/service-watch.jsonl
node --no-warnings tools/three/npc-throughput.mjs chesapeake 105 42 --settle > run/logs/service-replay.jsonl
```

The local capture in `run/logs/chesapeake-watch.jsonl` began at 05:46:53 UTC. At 05:51:53, four greeting tasks were pending and the oldest was 364 seconds old. At the final open sample, 05:54:23, all 15 arrivals had been seated. Two heat tasks were pending, one fired, with no completed food trays, reviews or refusals. The 05:54:53 sample shows the shift closed and all 15 marked walked out. Keep that teardown separate from walkouts during service. The short visit provides no completed-meal wait distribution.

The [throughput replay](../../tools/three/npc-throughput.mjs) runs a separate in-memory restaurant with one idle player in a Server slot, simulated movement and one-second ticks. It needs the built server. It skips regular packet serialization and rendering. The seed-42 result in `run/logs/check-service-dec16.jsonl` at 105 minutes showed 147 arrivals, 143 seated, a rolling peak of 25 seats per 15 minutes, 86 departed and 61 still active. Across 104 successful food trays the 90th percentile was 930 seconds. There were 41 reviews averaging 3.89 stars and zero refused items. `--settle` then clocked out the final employee and recorded $3,635.43 revenue, $3,491.56 expenses and $143.87 net.

Compare `p90FoodSec` with open orders, refusal counts and paid covers. It measures successful food trays only, tracking original order times across recooks. In the live watcher, `oldestSec` measures the age of a task and `oldestOrderSec` the age of its underlying order when available. The [seating playtest](../playtests/NPC-SEATING.md) explains the pacing rule and comparisons across seeds.

## NPC animation

Visible staff and guests within six metres update their poses at up to 60 Hz or the selected FPS limit, whichever is lower. Uncapped rendering still targets 60 Hz. Camera movement, walking paths and meal clocks advance independently. From six to ten metres, active and resting poses target 36 and 18 Hz respectively. Beyond ten metres those rates drop to 24 and 12 Hz. Offscreen poses use 12 and 5 Hz. A lower frame limit applies to every tier.

The cadence test checks staggered actors and live FPS changes. The crowd replay also counts a seated speaker's gesture updates across 240 simulated frames. It measures CPU animation work separately from GPU frame time.

## Reproduce without a live save

With the server built and the Godot project staged, run from the repository root in PowerShell. The fixture uses an in-memory world. The loopback test opens a temporary local socket and only sends synthetic packets.

```powershell
New-Item -ItemType Directory -Force -Path run/diagnostics
node tools/three/profile-flagship.mjs 5 run/diagnostics/peak.json
$fixture = (Resolve-Path run/diagnostics/peak.json).Path
godot --headless --path apps/client-godot --script ../../tools/three/profile-live-packets.gd -- $fixture
godot --headless --path apps/client-godot --script ../../tools/three/check-realtime-packets.gd
godot --headless --path apps/client-godot --script ../../tools/three/check-frame-hitches.gd
godot --headless --path apps/client-godot --script ../../tools/three/check-guest-wardrobe.gd
godot --headless --path apps/client-godot --script ../../tools/three/check-character-turn.gd
godot --headless --path apps/client-godot --script ../../tools/three/check-pose-cadence.gd
godot --headless --path apps/client-godot --script ../../tools/three/profile-crowd.gd
```

Compare repeated runs using the same fixture and Godot build. The replay measures CPU work for JSON parsing, main-thread handoff including release of the previous packet, geometry reuse and HUD interaction indexing. It excludes time waiting for the worker and does not benchmark graphics or end-to-end input latency.

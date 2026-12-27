# Performance checkpoints

**Relay block on develop** · [In-engine comparisons, measurements, limits and rebuild steps](RELAY.md)

**World pass** · [Relay comparison route, five graphics presets and measurement criteria](../WORLD_VISUAL_PLAN.md#presets-and-performance) · [Working tree evidence and unresolved issues](../WORLD_PASS_HANDOFF.md)

**Develop** · [Open-world loading, frame times and visual comparisons](OPTIMIZATION-RESULTS.md)

**Build 38.1** · [Optimization checklist, asset measurements and shadow reuse experiment](OPTIMIZATION-CHECKLIST.md)

## December 20, 2026

| Question | Measurement and boundary |
| --- | --- |
| Did faster input help? | In the [mixed-room trials](DEC20-SOAK.md) with 158 local clients, movement receipt p99 fell from 1,068 to 345 ms. Click p99 finished at 252 ms. The fixture adds 45 ms each way. |
| Are stalls below 40 ms? | [Two 150-second mixed-room runs](DEC20-SOAK.md#repeatability-and-a-crowded-room) peaked at 33.65 and 31.93 ms. A separate crowded room peaked at 30.20 ms during service. See [diagnostics](DIAGNOSTICS.md). |
| Is simulation distributed? | [Worker benchmarks](DEC20-SOAK.md) measured encoding and independent work after room capture. Live simulation and writes still run on the host. |
| How does street loading behave? | One [4K rejoin comparison](MULTITHREADING.md#street-loading-on-december-20) on the RTX 5090 peaked at 73.89 ms before and 24.85 ms after. Cache state and other work can affect either capture. |
| Did staff keep up? | In [two 75-minute service replays](SERVICE-CAPACITY.md#december-19-dinner-replay), Chesapeake delivered 45 of 45 bar drinks and Harbor Light delivered 46 of 50. Four were still open at cutoff. Neither run refunded a party. |

The sustained Internet trial was deferred. The [300-connection exercise](ROOM-CAPACITY.md) used synthetic observers and bypassed live guest admission. Neither it nor the 158-client run establishes a safe public concurrency limit. The current shift limit remains two authenticated guests, with employee slots determined separately.

## Earlier Harbor Light measurements

**Multiplayer** · [Room capacity, employee coordination, simultaneous orders and hosting costs](ROOM-CAPACITY.md)

**December 17 update** · [Optimization results and live service measurements](CROWD-RESULTS.md) · [Original 27 FPS diagnosis](CROWD-PASS.md)

**December 15, 2026** · [Gameplay handoff](../design/SHIFT_HANDOFF.md) · [Server replay](SERVER.md) · [Reading hitch logs](DIAGNOSTICS.md)

The historical reference fixture uses a 256-seat Harbor Light Grill in Baltimore. The full dining view was expensive even with the server completely disconnected. In this sample the CPU spent considerably more time submitting the scene than the RTX 5090 spent rendering it. A separate source of stalls was concentrated work on the client as each server update arrived. Average FPS misses both bursts and late simulation ticks.

## Matched graphics comparison

Godot 4.4.1, Vulkan Forward+, RTX 5090, **2560 × 1440 floor viewport**, 256 seated guests, 27 NPC workers, one manager. A fixed camera looks down the central dining aisle. Both runs use the same employee snapshot, the same lighting, batched walls, cached source wardrobe templates and a server-free replay. The control draws the original character modules. The optimized run uses shared skinned panels, individual dyes and distance-based triangle counts. Each view warms up for 24 frames and records 90. No frame generation or upscaling is requested by this fixture.

| Dining view | Original outfits | Optimized outfits |
| --- | ---: | ---: |
| Median frame | 22.104 ms | 9.644 ms |
| 95th percentile frame | 23.825 ms | 10.003 ms |
| Maximum frame in sample | 25.384 ms | 10.716 ms |
| Median CPU time in the viewport renderer | 11.816 ms | 4.295 ms |
| Median GPU time in the viewport renderer | 3.431 ms | 1.646 ms |
| Draw calls on the last measured frame | 23,241 | 8,332 |
| Primitives on that frame | 27,702,000 | 10,092,020 |
| Mesh instances in the room | 7,396 | 6,116 |

Facing the kitchen on the same loaded floor took 3.23 ms before and 3.05 ms after. The local Godot 4.8 development build with Streamline also rendered the optimized 1440p dining view at 8.28 ms median and 9.04 ms p95. Keep that result separate from the 4.4 comparison. GPU and CPU work overlap. Neither viewport timing includes all frame costs. The cameras in this replay omit the live HUD, network, active server, player input and the randomness of real service. These measurements do not establish an in-game FPS guarantee or identify the exact cause of any previously observed freeze.

## Running the server and client on one PC

The [paired runner](../../tools/three/profile-pair.mjs) starts an in-memory career shift, fills all 50 tables, advances the specified number of simulated seconds and opens a real loopback WebSocket. [Godot](../../tools/three/profile-pair.gd) draws a moving first-person camera at 2560 × 1440, applies each snapshot to the room and refreshes the floor HUD. It warms for three seconds, then records 15 seconds while the same server ticks once a second. These runs include 29 staff slots. They omit human input, the full app navigation UI and audio output. The seat load is fixed but service decisions, outfits, and the computer's other work can vary.

| Sample | Frames | Median | p95 | p99 | Worst | Median frame with update | Median apply | Server tick median / maximum |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 120 seconds, initial | 1,535 | 9.37 | 12.93 | 16.85 | 24.78 | 15.60 | 5.71 | 21.17 / 25.70 |
| 120 seconds, revised menu poses and snapshot release | 2,074 | 7.24 | 8.45 | 10.79 | 13.26 | 10.85 | 3.42 | 20.73 / 28.55 |
| 900 seconds, active kitchen, revised dish racks | 1,623 | 9.04 | 12.20 | 13.90 | 23.42 | 16.36 | 6.83 | 41.28 / 60.91 |
| 1,350 seconds, revised cleanup scheduling | 2,084 | 7.17 | 8.68 | 12.25 | 19.48 | 14.66 | 6.81 | 51.72 / 87.68 |

All times are milliseconds. The 900-second run started with 47 tables with drinks, three with food, 16 occupied burners and 26 dirty pieces. The 1,350-second run started with drinks at all 50 tables, food at 15, 20 occupied burners, 35 dirty items and 76 stored. Its longest measured server tick used under 9% of its one-second budget. Its longest frame took 19.48 ms, outside a snapshot update. The worst snapshot frame took 17.63 ms. Snapshot frames were slower even with the server well inside its own budget. The two processes overlap. Adding their durations would misstate player wait time. This sample points to client work on update frames. It cannot identify an unlogged historical freeze, rule out network or persistence costs in real play, or establish the effect of a single change across different shifts.

An earlier meal run reached 14.72 ms in floor events alone. Two costs were repeatable. The pass rebuilt geometry when only its colour changed, and the dish pit rebuilt every piece as the load changed. Held dishes now use a [food mask](../../apps/client-godot/scripts/held_food.gdshader) and shared materials. [Dish racks](../../apps/client-godot/scripts/dish_racks.gd) reuse indexed parts and still submit one surface per load. In the [isolated 1–36 piece test](../../tools/three/check-rack-cost.gd), median dirty load construction fell from **9.30 to 0.82 ms** and p95 from 15.99 to 1.73. Median construction of the clean shelf fell from 1.99 to 0.18. This measures a CPU build on changing counts, excluding GPU upload and scene startup. The live runner reports dish racks and pass food inside floor events. Never sum a parent and its child.

### Reproduce the paired run

After the build and model staging steps below, set `GODOT` to the console executable. Give it a directory under `run` for each replay. Keep the simulated lunch clock so the identical staffing and rush rules apply. Compare relative timing inside this fixture. Its simulated dates are unsuitable for comparing wall-clock delays with a player's real session.

```powershell
New-Item -ItemType Directory -Force -Path run/diagnostics
node tools/three/profile-flagship.mjs 120 run/diagnostics/open.json --paired
node tools/three/profile-flagship.mjs 900 run/diagnostics/meal.json --paired
node tools/three/profile-flagship.mjs 1350 run/diagnostics/rush.json --paired
& $env:GODOT --headless --path apps/client-godot --script ../../tools/three/check-rack-cost.gd
```

The server also prints work-in-progress counts and the oldest waiting task per stage. Read these alongside the frame measurements. A fast simulation can still leave diners waiting because staff are queued for the wrong work. Keep service load comparable when judging render costs.

A separate check of the installed RTX client replayed the 1,350-second snapshot with all 256 guests seated, 28 NPC staff and one player. The dining view recorded 7.68 ms median, 8.33 ms p95, 8,356 draw calls and about 10.22 million primitives at 1440p. This fixed view excludes the network and live HUD. The fixed comparison clears temporary restroom trips to keep the same number of people visible. The paired stress benchmark leaves those trips active.

## What changed

- [Wardrobe templates](../../artwork/3d/look_render.gd) avoid parsing the same body and clothing assets per person. The initial CPU-only test built 256 diners in roughly 6.0 seconds before reuse and 0.63 seconds after reuse and garment batching. Total join time includes other work. The headless driver skips batched morph targets because it discards their buffers.
- [Offline simplification](../../tools/three/crowd-lods.mjs) runs at model staging. [Guest meshes](../../apps/client-godot/scripts/guest_meshes.gd) share one skinned surface per eligible garment. The original geometry remains the close-up level. A missing cache falls back to the normal wardrobe. The full outfit editor, portraits and players remain separate.
- The two framed paintings each use a flat, mipmapped print inside the wood frame. Harbor dropped from 136 triangles to two, Grove from 151 to two. The originals already submitted one art surface per frame. This fixes the edge-on effect and reduces overdraw, with no draw-call gain. Short runs of compatible walls also reduce static submissions while preserving door gaps, cutaways and lighting limits.
- Guests reuse the walkable layout graph and follower routes. The HUD indexes tasks by destination. On the 51-task fixture its median refresh fell from 11.40 ms to about 0.90 ms including the seven new inspections. Decoding large packets moved to an ordered background job. Compact and full packet handoff cost about 0.53 and 1.73 ms on the main thread. Parsing still takes time and queued dispatch may add a frame.
- The [isolated server test](SERVER.md) dropped from 22.37 to 15.06 ms median per simulated second, with p95 falling from 27.20 to 18.72 ms. This is server work per tick. Do not treat it as a draw-frame measurement.

## Repeat the measurement

Use a development checkout with locked npm dependencies installed and a Godot 4.4.1 console binary on PATH. Run the following from the repository root. The directory holds a disposable synthetic snapshot and screenshots. Reuse the **same** JSON for both camera passes. Generated identities, outfits and service work can differ between runs.

```powershell
npm run build:server
npm run stage:models
New-Item -ItemType Directory -Force -Path run/diagnostics
node tools/three/profile-flagship.mjs 16 run/diagnostics/room.json
$dir = (Resolve-Path run/diagnostics).Path
$scene = Join-Path $dir 'room.json'
godot --headless --path apps/client-godot --script ../../tools/three/profile-live-packets.gd -- $scene --check-fixtures
godot --headless --path apps/client-godot --script ../../tools/three/profile-dining-room.gd -- $scene
godot --path apps/client-godot --rendering-method forward_plus --rendering-driver vulkan --disable-vsync --resolution 1280x720 --audio-driver Dummy --script ../../tools/three/profile-dining-room.gd -- $scene render $dir 1440p original-outfits
Copy-Item -LiteralPath "$dir/crowd-floor.png" -Destination "$dir/control.png"
godot --path apps/client-godot --rendering-method forward_plus --rendering-driver vulkan --disable-vsync --resolution 1280x720 --audio-driver Dummy --script ../../tools/three/profile-dining-room.gd -- $scene render $dir 1440p
```

Check for 256 seated guests, correct skin and hair colors, readable menus, moving hands, chair contact, intact walls and both camera results. Run `check-prints.gd` and `check-wall-batches.gd` under the same project with a real renderer for graphics changes. Rerun the renderer comparison after changing the wardrobe exporter. Keep vertex order, material borders, UVs, bind pose and the Broad shape consistent with the baked index buffers.

## Earlier follow-up checklist

Use the [December 17 priority order](CROWD-PASS.md#next-pass) for crowd rendering. These checks still apply to live stalls.

Run `npm run perf:hitches` after using Play.cmd to compare the two local logs.

1. Record a full shift with the [paired logs](DIAGNOSTICS.md). Note UTC, renderer, display resolution, preset, upscaler and frame generation. Reproduce one arrival surge, one simultaneous course handoff and one large party leaving. Compare both 99th percentile frame gaps and spike counts over an equal interval. The logs include only slow samples, so use a continuous capture for percentiles.
2. If the spikes track `spawn_guest`, spread creation of large arriving parties over frames or prepare their wardrobe modules while the host is greeting. Preserve each seat and its service state on reconnect. Never delay order or movement simulation behind rendering.
3. If CPU rendering still dominates, profile seat props, menus, accessories and shadows by pass. Test occlusion through solid room dividers. Keep open doorways and private dining room sightlines correct. Measure calls and CPU time before trading away detail.
4. If the server is late, compare paths, NPC planning, snapshot assembly and encoded bytes. If receipts arrive in bursts, compare packet and input queue lengths. Check ordered replay, reconnects and late actions before changing tick rate or adding threads.
5. Repeat the matched comparison at the player's usual display settings and with a rotating camera. Profile a full food and drink service separately from the initial menu-reading scene. Preserve raw reports alongside each run.

# Crowded dining room optimization

**December 17, 2026** · [Earlier diagnosis](CROWD-PASS.md) · [Hitch logs](DIAGNOSTICS.md)

With Overwatch closed, a full dining room averaged **154–156 rendered FPS** after the pass. The clean pre-change comparison averaged **125 FPS**. The [original 27 FPS capture](CROWD-PASS.md) ran OpenGL at a different resolution with another game open. It cannot measure the gain from these changes.

## Matched replay

Both clients used the same 256 seated diners, 27 staff and central aisle camera in Harbor Light. Each run drew 60 startup frames, warmed the fixed camera for 3 seconds, measured it for 4 seconds, then warmed up for another second before a 60-second pan. The pan swept the room six times. Frame counts come from Godot render callbacks and exclude generated frames. The camera was offscreen. This test isolates the 3D room from the network and HUD.

The saved profile ran on the RTX 5090 with the game's Godot 4.8 development build, Vulkan Forward+ and Streamline. Window and room both measured 1440 × 810. The limit was 240 FPS with VSync off, native-resolution DLSS AA, frame generation on, hardware ray-traced lighting and reflections, and Ultra raster shadows. Temporal AA takes precedence over the saved 150% scale. The measured scale was 1.0. Hardware effect dispatches, frame generation and viewport size were checked in the results. The original display file was unchanged.

| Moving camera | Rendered FPS | Median ms | p95 ms | p99 ms | Max ms | >33 / >50 ms | Median draws | Near pose Hz |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Before, isolated | 125.16 | 7.92 | 9.59 | 12.28 | 36.36 | 2 / 0 | 7,809 | 59.91 |
| After, first run | 153.84 | 6.49 | 7.60 | 8.91 | 17.54 | 0 / 0 | 6,060 | 60.00 |
| After, repeat | 156.44 | 6.38 | 7.40 | 8.74 | 20.32 | 0 / 0 | 6,062 | 59.98 |
| After, native 2560 × 1440 control | 167.28 | 6.02 | 6.72 | 7.60 | 20.39 | 0 / 0 | 3,552 | 59.99 |

The native control changed the floor viewport, disabled temporal scaling and frame generation and removed the cap. The window remained 1440 × 810. This is a separate rendering path with different pass counts. It meets the 16.7 ms p95 and 25 ms p99 goals. Do not use the native row to estimate the isolated cost of any one option.

The two optimized sweeps averaged about **24% more rendered frames per second** than the isolated baseline with **22% fewer draws**. Median room script time fell from 2.28 ms to 2.07–2.09 ms and viewport render CPU from 2.79 ms to 2.23–2.28 ms. Viewport GPU timestamps went from 1.30 ms to about 1.20 ms. These counters overlap. They describe a viewport and cannot account for all driver, frame generation and presentation time.

The fixed view went from 122 to 153 FPS. Initial scene setup took 1.81 s before and 2.32 / 1.84 s after. Godot static memory at that point fell from 274.5 to 257.0 MiB. Cold starts remain variable. The first two exploratory baselines used a desktop-constrained window. A later baseline overlapped asset staging, and a 122 FPS run overlapped the next process starting in its last seconds. The isolated baseline above was repeated without those overlaps.

## What changed

* [Guest meshes](../../apps/client-godot/scripts/guest_meshes.gd) combine matching shirt panels and trouser panels. The renderer reuses the rigged cuts across guests while keeping individual dyes, shape changes and distance levels. Partial outfits and incompatible skins retain their separate parts. This removed 768 mesh nodes in the fixture.
* [Menu props](../../apps/client-godot/scripts/dining_paper.gd) share a single surface in settled poses past 10 metres. Detailed pages return within 9 metres. Pages still articulate while turning, and characters still use the original hand targets.
* [Pose scheduling](../../apps/client-godot/scripts/pose_cadence.gd) keeps visible NPCs within 6 metres at 60 Hz or the lower frame cap. The measurement counts actual pose changes on the nearest seated guest at 1.75 metres. Settled diners past 16 and 24 metres use 8 and 6 Hz respectively. Off-camera distant seated poses use 2 Hz. A turn back into view immediately refreshes a pose. Walking and service clocks keep advancing.
* [Wall occlusion](../../apps/client-godot/scripts/wall_tiles.gd) uses inset, contiguous solid spans in first-person rooms of at least 300 square metres. It leaves windows, glass, doors and short partitions clear. Overhead cutaways disable occlusion.
* [Ticket rows](../../apps/client-godot/scripts/task_panel.gd) retain unchanged controls, refresh countdowns and resolve clicks against the latest task. In a separate 20-update test changing one ticket among 154 visible rows, rebuilt rows fell from 154 to 1, median update time from 42.17 to 2.48 ms and p95 from 46.77 to 3.04 ms. These figures measure the workboard in isolation.
* [Realtime delivery](../../apps/server/src/realtime.ts) skips replaceable periodic views and cosmetic looks while 64 KiB or more remains queued. The next tick computes a fresh view against the last layout actually sent. Subscription, receipts, input arbitration, shift close and the 1 MiB hard limit are unchanged. This addressed a reproducible 4408 disconnect during startup at the 900-second service checkpoint.

## Live client and server

The [paired probe](../../tools/three/profile-pair.mjs) used a disposable manager, a local WebSocket, the real snapshot decoder, the floor and HUD refresh. Each checkpoint starts a separate in-memory simulation, fills all 50 tables at once and advances to the indicated second of service. The live portion runs for 15 seconds after the first 60 frames and 3 additional seconds of warmup. All three checkpoints had 256 guests and 29 duty slots. This is a stress test with a moving camera, without direct player inputs.

| Simulated service | Tasks | Rendered FPS | p95 / p99 frame ms | Worst frame ms | Median frame with update ms | Median snapshot apply ms | Server tick p95 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 min | 50 | 177.94 | 6.14 / 7.90 | 16.72 | 10.24 | 4.18 | 31.63 |
| 15 min | 114 | 165.36 | 6.97 / 11.06 | 17.80 | 13.40 | 7.27 | 55.90 |
| 22.5 min | 172 | 158.59 | 7.08 / 8.90 | 19.63 | 14.88 | 8.12 | 70.14 |

Each timed window received 15 updates with zero frames above 33 ms. The server tick includes socket work and runs once per second alongside the client. It does not block every client frame. On the busiest sample, median frame time without a snapshot was 6.19 ms. The extra cost on update frames is the next place to look for small stutters. Full-shift play, multiple remote players, network jitter and arbitrary player viewpoints remain unmeasured.

**Before the loading screen**, fresh disposable profiles took 11.3–11.8 seconds for the first 60 frames after the 2.8–3.0 second join, including a roughly 8-second stall around frame six. Reusing the isolated graphics cache for the 15-minute run reduced those first 60 frames to 1.18 seconds with a 427 ms peak, following a 2.59 second join.

A 10-second camera control using the saved profile with only frame generation disabled averaged 156.68 rendered FPS. This short test showed no sign of a halving in base frame rate. Generated frames, input latency and visible monitor refresh require separate measurement.

## Loading before control

The [loading screen](../../apps/client-godot/scripts/room_loading.gd) covers the actual restaurant viewport while it draws at the selected settings. An early quiet frame can precede expensive work. With a fresh profile, GPU compute cache writes coincided with startup and the longest frame occurred on frame six. The timing includes driver and frame generation setup. Pipeline counts alone cannot explain the stall.

The client draws at least 12 frames and looks for four consecutive stable frames with unchanged resolution and pipeline counters. It stops waiting after 60 draws. The client then subscribes to live updates and allows up to five seconds for a fresh snapshot. This keeps the first slow draws outside the socket authentication interval. The driver can still hold the loading screen on a single frame. Materials first seen later in the shift can still require new pipelines.

The [entry probe](../../tools/three/check-room-loading.gd) used the 120-second checkpoint, 256 guests, a temporary local server and an offscreen Windows client. It checks that the cover draws before room creation, interactions stay blocked during setup and the client gets fresh server data. It measures the first 240 rendered frames from unlock without skipping any. Warmup below excludes room construction and network synchronization.

| Profile | Room pixels | Warmup | Longest warmup frame | Playable p95 | Playable peak | Playable frames over 50 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Saved RTX, fresh cache | 1440 × 810 | 11.31 s | 7991 ms | 16.57 ms | 25.13 ms | 0 |
| Saved RTX, reused cache | 1440 × 810 | 0.71 s | 333 ms | 12.16 ms | 18.92 ms | 0 |
| Stock Vulkan, fresh profile | 846 × 475 | 0.40 s | 237 ms | 10.40 ms | 17.51 ms | 0 |
| Stock OpenGL, fresh profile | 846 × 475 | 1.41 s | 603 ms | 35.84 ms | 43.12 ms | 0 |

The stock checks use Godot 4.4.1 defaults at a different internal resolution. Their times only verify the transition on each renderer. The saved runs retained hardware ray tracing and frame generation. The RTX engine logs its DLSS-G activation as a warning.

## Repeating the tests on Windows

Use [the setup notes](README.md) to build the server and stage the room assets. Use the same fixed employee replay for both clients. The measured replay SHA-256 was `179654e1b298c0120b13132119a69c06bed332a14d6c55736721c3c2a0a6d0be`. Generating a new fixture changes guest identities and may change the load. Keep other GPU workloads closed. Run these commands in a disposable PowerShell session from the repository root. The source profile must be windowed for offscreen tests.

```powershell
$ErrorActionPreference = 'Stop'
if (Get-Process -Name '*Overwatch*' -ErrorAction SilentlyContinue) { throw 'Overwatch is open' }
$env:RRO_PROFILE_DISPLAY = (Resolve-Path "$env:APPDATA/Godot/app_userdata/Rush & Revenue Online/display.cfg").Path
$env:RRO_PROFILE_PROJECT = (Resolve-Path 'run/rtx-test/client').Path
$env:GODOT = (Resolve-Path 'run/rtx-test/engine/godot.windows.editor.x86_64.exe').Path
$env:RRO_RENDERERS = 'OpenGL,Vulkan,RTX'
$cache = (New-Item -ItemType Directory -Force 'run/diagnostics/crowd-pass').FullName
$env:APPDATA = $cache
$env:LOCALAPPDATA = $cache
$prefs = New-Item -ItemType Directory -Force "$cache/Godot/app_userdata/Rush & Revenue Online"
Copy-Item -LiteralPath $env:RRO_PROFILE_DISPLAY -Destination "$($prefs.FullName)/display.cfg" -Force
node tools/three/rtx-stage.mjs
& $env:GODOT --headless --path $env:RRO_PROFILE_PROJECT --import
$scene = (Resolve-Path 'run/floor-pass/flagship-replay.json').Path
$probe = (Resolve-Path 'tools/three/profile-dining-room.gd').Path
$out = (New-Item -ItemType Directory "$cache/run-$(Get-Date -Format yyyyMMdd-HHmmss)").FullName
& $env:GODOT --path $env:RRO_PROFILE_PROJECT --rendering-driver vulkan --resolution 1440x810 --position 20000,20000 --audio-driver Dummy --log-file "$out/engine.log" --script $probe -- $scene render $out saved background long
node tools/three/profile-flagship.mjs 120 "$out/entry-cold.json" --paired --check-loading
node tools/three/profile-flagship.mjs 120 "$out/entry-reuse.json" --paired --check-loading --warm-cache
foreach ($seconds in 120,900,1350) {
    node tools/three/profile-flagship.mjs $seconds "$out/room-$seconds.json" --paired --warm-cache *> "$out/paired-$seconds.log"
    if ($LASTEXITCODE) { throw "Paired run failed at $seconds" }
}
```

Append `native` after `long` for the native control or `no-fg` to disable only generation. Use a fresh output path for each comparison. Omit `--warm-cache` for a cold paired profile. Check the printed effective settings, room size, startup frames, rendered frame counts and dispatch counts. Local run records include `frames.csv`, `results.json`, `fixed.png` and `engine.log`. Keep the disposable client, profiles and full snapshots under the ignored `run` directory.

The entry check prints `Room warmup` and `Playable frames` and saves `entry.png` and `playable.png` in the printed paired directory. The shared disposable cache lives in `run/diagnostics/paired-render-cache`. Run twice with `--warm-cache` if that directory is new. For stock checks, set `GODOT` to the stable executable, set `RRO_PROFILE_PROJECT` to the source project, unset `RRO_PROFILE_DISPLAY` and optionally append `--gl` to the entry command.

# Why the full dining room slowed down

The [completed pass and results](CROWD-RESULTS.md) include the saved Vulkan graphics profile with Overwatch closed, a native 1440p control and live service tests.

**December 17, 2026** · [Earlier baselines](README.md) · [Hitch log guide](DIAGNOSTICS.md) · [Replay code](../../tools/three/profile-dining-room.gd)

The largest repeatable change tracked **other GPU work**. The largest controllable cost in the game was **drawing animated guests**, particularly distant ones. Preserve the 256-seat target and nearby animation quality.

## What the 27 FPS figure measured

The original replay used a saved Harbor Light scene with 256 seated guests, 27 staff and a fixed dining camera. Godot 4.4.1 ran OpenGL Compatibility at 1280 × 720 on an RTX 5090. The median of 90 frame intervals was 37.296 ms, equivalent to 26.8 FPS. The p95 was 60.053 ms. The original log did not save the mean, focus, cap, VSync or concurrent utilization. Overwatch had started before the capture. Its exact load then is unknown.

There was no server, socket or hardware ray tracing in this run. The script timed snapshot decoding and application after the camera samples. OpenGL provided no viewport CPU or GPU timers. The old log printed zeros for those missing measurements. The local launcher currently selects a different engine for the saved RTX setting. These measurements cannot predict FPS in that configuration.

## Matched OpenGL controls

Both probes used the same fixture (SHA-256 prefix `179654e1b298c012`), driver 617.42, 720p floor, 100% scale, 4× MSAA, VSync disabled, 45 FPS cap, fixed 1/120 s simulation step and the same offscreen position. Godot reported focus for both. Each pass measured 24 frames after warmup. FPS here is frame count divided by total measured time. Each draw span is the median wall time from Godot's pre-draw signal to post-draw, including possible driver waits. It does not isolate GPU execution.

| Camera or experiment | Higher load FPS | Lower load FPS | Higher load draw ms | Lower load draw ms | Median draws at higher load |
| --- | ---: | ---: | ---: | ---: | ---: |
| Full dining room | 13.92 | 44.95 | 66.71 | 12.03 | 5,422 |
| Hold all room updates | 44.95 | 44.99 | 11.82 | 7.26 | 5,423 |
| Hide guest models beyond 10 m | 23.11 | 45.09 | 40.91 | 6.61 | 3,048 |
| Hide all guest models | 45.01 | 45.04 | 6.37 | 4.38 | 2,150 |
| Hide just the paper props | 15.31 | 44.78 | 60.30 | 10.82 | 4,558 |
| Disable 110 overhead lights | 12.69 | 45.04 | 75.62 | 13.05 | 5,430 |
| Full dining room again | 13.86 | 45.02 | 65.79 | 11.94 | 5,430 |
| Kitchen | 44.98 | 45.04 | 2.69 | 1.77 | 362 |

Windows sampled Overwatch's 3D engine at roughly 71–74% around the first higher-load dining segment and 15% around the lower-load segment. That is a per-process engine counter, separate from the card-wide utilization figure. Samples were about one second apart. The higher-load counter trace ended before the final two passes. Background activity varied naturally. Other CPU load and driver scheduling could also change. No controlled Overwatch shutdown was performed. The 45 FPS limit hides additional headroom.

Each visibility control keeps all 256 diners in the replay. The full room scripts took 2.62 ms in the higher-load first pass against a 70.81 ms median frame. Visibility of guest models accounted for about 3,272 draws. Models beyond 10 m accounted for 2,374 of those, roughly 44% of all dining draws. Hiding menus saved 864 draws, with a smaller change in frame time. The lighting control supplied no evidence for removing fixtures. These diagnostics temporarily mask objects only inside the replay.

## Does movement matter when the meshes stay visible?

The historical step advances only 1/120 s per frame even when the cap is lower. For a separate 60 Hz workload the replay advanced 1/60 s per frame, used a 60 FPS cap, and measured 90 frames per segment after 24 warmups. All meshes stayed visible. Staff, diner clocks and the rest of the room continued to run. Only the seated pose scheduler changed, which also holds hand and menu motion for those diners.

| OpenGL control | Mean FPS | Median frame ms | p95 frame ms | Median room script ms | Median draw span ms | Draws |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Normal | 46.20 | 21.76 | 24.41 | 2.55 | 18.30 | 5,429 |
| Hold poses beyond 10 m | 56.01 | 17.01 | 25.50 | 2.05 | 14.12 | 5,419 |
| Hold all seated poses | 59.92 | 16.68 | 19.05 | 1.18 | 9.41 | 5,419 |
| Restore normal | 42.57 | 23.14 | 28.67 | 2.77 | 19.29 | 5,425 |

Overwatch rose from about 1% to 23% across these segments. The timings support investigating animation-driven mesh updates, skinning and submission stalls. They cannot separate these costs conclusively. Holding the distant poses improved typical times while the short p95 remained poor. Freezing guests is a diagnostic only.

An additional Vulkan Forward+ 720p probe at the 45 FPS cap provided viewport timings. The first dining segment measured 6.90 ms renderer CPU and 1.39 ms GPU. Hiding distant guest models reduced those medians to 2.38 and 0.63 ms. Hiding all guest models reduced them to 1.20 and 0.43 ms. The GPU timestamps are asynchronous. Background load and focus differed from the OpenGL run. Use the changes within that Vulkan run, and avoid ranking renderers from these captures.

## Next pass

1. **Set a clean baseline.** Repeat the same fixture in the foreground when other 3D workloads are idle. Use fixed 720p for diagnosis and 1440p for acceptance. Measure OpenGL, standard Vulkan and the staged Vulkan build with the saved RTX options separately. Record actual resolution, scale, AA, VSync, frame cap, renderer, focus and concurrent load. Start with frame generation off. Capture three alternating baseline and candidate runs plus an identical moving camera path. Separate cold joins and shader compilation from steady play.
2. **Reduce distant clothing draws.** Prototype [guest garment batching](../../apps/client-godot/scripts/guest_meshes.gd) behind a comparison switch. Combine shirt and matching front into one shared skinned mesh. Combine trousers, upper and belt into another. This turns five eligible surfaces into two. Reuse by cut, retain per-piece dyes, bind pose, blend shapes and LOD indices, and use the original path for incompatible combinations. Compare against the same wardrobe with equal triangle counts before lowering detail. Inspect close-ups, mirrored diners, printed clothing and transitions across 6 m and 10 m.
3. **Measure the cost of changing poses.** Count changed rigs, attached meshes and menu transforms per frame. Compare animation-only work with draw spans at fixed geometry. Test reusing distant pose data and avoiding redundant skeleton or paper writes. Keep walk and meal clocks, hand contact and nearby animation at 60 Hz or the lower player limit. If unexplained waits persist, capture the render thread and GPU queue around the same frame IDs before changing shader quality.
4. **Simplify distant props.** Try a single mesh with a printed cover for distant menus. Retain articulated pages near the camera. Check room-divider culling with open doorways, reflections and a turning camera. Defer changes to lights, wall patterns and flooring until an isolated comparison justifies them.
5. **Check live service and pacing.** Run the [paired loopback tests](README.md#running-the-server-and-client-on-one-pc) at 120, 900 and 1,350 simulated seconds. Compare arrival, tray handoff and departure frames with client snapshot stages, server tick lateness and queue depth. Verify seat assignments, order delivery, reconnects and camera turns. Treat frames above 50 ms as a separate investigation even when median FPS is high.

Proposed acceptance criteria for the idle RTX 5090 at native 1440p on the primary Vulkan path are a p95 below 16.7 ms with the cap disabled, a p99 below 25 ms, and no recurring 50 ms stalls after warmup. Collect at least 60 seconds of continuous motion per sample. Report counts above 33 and 50 ms, join time and memory alongside the frame percentiles. Target a 20% reduction in dining draws and reject changes that regress nearby motion, guest identity, responsiveness or frame pacing.

## Reproduce

Use the [existing setup](README.md) to stage the models and generate one disposable room JSON. Keep the same file across runs. The local captures used `run/floor-pass/flagship-replay.json`. Store each run in a separate empty directory. PowerShell example for the 60 Hz pose controls follows.

```powershell
$scene = (Resolve-Path 'run/floor-pass/flagship-replay.json').Path
$out = (New-Item -ItemType Directory -Force -Path "run/diagnostics/crowd-$(Get-Date -Format yyyyMMdd-HHmmss)").FullName
$godot = (Resolve-Path 'run/godot/Godot_v4.4.1-stable_win64_console.exe').Path
& $godot --path apps/client-godot --audio-driver Dummy --rendering-method gl_compatibility --disable-vsync --max-fps 60 --resolution 1280x720 --log-file "$out/engine.log" --script ../../tools/three/profile-dining-room.gd -- $scene render $out 720p poses step60
```

* For the short visibility comparison use `--max-fps 45` and replace `720p poses step60` with `720p breakdown quick`. For the offscreen configuration append `background` and pass `--position 20000,20000` before `--script`. Check reported focus for every pass.
* For a standard Vulkan control use `--rendering-method forward_plus --rendering-driver vulkan`. Select `1440p` to fix the floor viewport at 2560 × 1440. See the [hardware test steps](DIAGNOSTICS.md) for the staged build.
* Retain `engine.log` and `frames-<renderer>.csv`. Frame and draw intervals are microseconds, UTC timestamps are milliseconds, and blank renderer timings mean unavailable. Windows GPU Engine counters use the process ID and engine type. Align samples by time and record competing workloads with the results.

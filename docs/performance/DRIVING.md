# Relay driving benchmark

27 December 2026 · Windows · Ryzen 7 9800X3D · GeForce RTX 5090 · driver 621.47

**The update cost 19% of average FPS and 31% of the 1% low on Ultra.** All five updated presets hit their longest frame at 30–32 metres, as the Central Relay station entered the streamed area. The 40.63 ms Ultra RT frame exceeds the [world plan's 33.3 ms hitch target](../WORLD_VISUAL_PLAN.md). So do the first High and Ultra passes. This is a perceptible hitch risk even with several hundred frames per second between stalls.

## First drive after loading

One fresh game process and profile per cell. Both builds use the same test harness and local server. Each run includes 500 m of driving, about 29.37 seconds after a seven-second parked warm-up. The 1920 × 1080 window stays outside the desktop, with focus, input, rim lighting, VSync, upscalers, frame generation and FPS limits disabled. Presets retain their own rendering scales. These are elapsed engine frame rates. Display refresh, input latency and launcher start time are outside the measurement.

| Preset | Street pixels | Before avg / low | After avg / low | Change avg / low | Worst frame before → after | Frames over 4.17 ms after |
|---|---|---:|---:|---:|---:|---:|
| Performance | 1440 × 810 | 622.6 / 354.1 | 572.6 / 281.6 | −8.0% / −20.5% | 4.82 → 30.52 ms | 18 of 16,822 |
| Balanced | 1920 × 1080 | 613.6 / 351.8 | 531.8 / 263.3 | −13.3% / −25.2% | 4.73 → 33.26 ms | 18 of 15,615 |
| High | 1920 × 1080 | 617.3 / 349.6 | 489.3 / 235.4 | −20.7% / −32.7% | 5.12 → 34.23 ms | 32 of 14,372 |
| Ultra | 2880 × 1620 | 608.8 / 352.8 | 493.4 / 244.5 | −19.0% / −30.7% | 4.86 → 33.65 ms | 29 of 14,489 |
| Ultra RT | 2880 × 1620 | 619.3 / 345.6 | 477.1 / 228.4 | −23.0% / −33.9% | 5.49 → 40.63 ms | 35 of 14,010 |

Before is `72a9490`. After is `98f5fbb`. These compare the complete client revisions, including changes to parking and the cockpit. Each preset uses the same engine for both revisions. The first four use Godot 4.4.1 Vulkan Forward+. Ultra RT uses the project's 4.8 development RTX engine with both ray-query settings verified. A dry outdoor drive exercises the outdoor light and shadow paths. Indoor ray queries, wet reflections and performance in a packed, operating restaurant require separate tests. Small differences between presets are within plausible run variation, especially the High / Ultra ordering.

### Route and timing

- Mid-Atlantic, dry, 17:00, Vesper supercar with dashboard, rear and side mirrors, live map and automatic driving. Start at (1290, 1081.7), east along the street past Central Relay at (1500, 1090), then turn south at roughly 427 m. Finish near (1718.3, 1155.4) at 20 m/s. A fixed destination keeps steering reproducible. The vehicle obeys normal traffic logic.
- A disposable local career server handles bootstrap, commute start and scenery requests. All 10 primary runs retained 12 AI cars and 14 pedestrians on every sampled frame, traversed three district boundaries with HTTP responses, and kept the street, driver, signals, streaming and HUD running. Active counts include nearby entities outside the camera. No live players, wide-area latency, full remote shift load or physical audio device. The script drives the street scene directly with pointer capture blocked. It does not modify a player account.
- Average FPS divides frame count by elapsed wall time. The 1% low divides 1,000 by the mean milliseconds of the slowest 1% of frames, rounding the count up. No hitches were trimmed. Timings include all work between process frames. Readbacks, screenshot writing and output serialization happen after the measurement. Seeds help match the traffic load. Small differences in timing, visibility and actor positions remain.

## Where the time went

| Preset | 95th percentile frame ms before → after | Average street GPU ms before → after | Average street render CPU ms before → after |
|---|---:|---:|---:|
| Performance | 1.92 → 2.07 | 0.200 → 0.259 | 0.289 → 0.325 |
| Balanced | 1.91 → 2.20 | 0.329 → 0.472 | 0.294 → 0.398 |
| High | 1.93 → 2.42 | 0.418 → 0.670 | 0.287 → 0.499 |
| Ultra | 1.93 → 2.45 | 0.760 → 1.162 | 0.300 → 0.494 |
| Ultra RT | 1.91 → 2.54 | 0.863 → 1.309 | 0.303 → 0.495 |

CPU work overlaps GPU execution. GPU timestamps arrive later. These scopes cannot be added together to allocate a whole frame. Ultra's street script averaged 0.158 → 0.172 ms and the visible street draw count averaged 193 → 218. Visible primitives actually fell from about 508k to 399k. The extra rendering work, particularly shadows, deserves priority over reducing polygon counts.

1. **First use.** On the first Ultra run, the 33.65 ms frame at 30.63 m had six new graphics pipelines, 6.93 ms of street streaming and no chunk application. The 23.76 ms frame at 216.92 m had three new pipelines and no measured streaming or chunk application. The CPU/GPU counters identify a likely cause without directly timing the compiler. In an extra Ultra session with more GPU markers, the first drive added 26 pipelines and peaked at 32.33 ms. Reloading the same route in that process added zero and peaked at 6.98 ms. The first and second drives averaged 486 and 478 FPS. Preparing the relevant passes early should address severe hitches more than steady FPS.
2. **Streaming.** Of the 145 slowest Ultra frames, 90 spent at least 0.5 ms streaming or applying a chunk. Applying each server reply took 1.06–2.13 ms locally, similar to the old client. Most spikes align with the 40 m block ring, more frequently than the 160 m district replies. At 390.04 m, 3.72 ms of a 6.64 ms frame went into streaming. [Street streaming](../../apps/client-godot/scripts/commute_street.gd) retires old blocks and creates a new one in the same frame. [Relay assembly](../../apps/client-godot/scripts/relay_station.gd) and [the radiance page](../../apps/client-godot/scripts/street_radiance.gd) add work to that path.
3. **Next experiments.** During initial loading or boarding, exercise real materials and shadow and reflection variants on a small visible render target before first use. Prepare the next strip of blocks in the direction of travel, construct immutable buffers on workers and phase out retired nodes over multiple frames. Keep late direction changes safe by validating the requested block and content version before attachment. Compare first and repeat passes, including camera turns, against the same captures. Keep all lights, materials and visible geometry intact.

## Controlled Ultra comparisons

Extra 4.4.1 runs used GPU markers on the active views, including the mirrors and final window. The span from first viewport start to last viewport end excludes presentation and anything outside those markers. Each row below begins in a fresh process, except for the explicit repeat. Additional markers and traffic variation make the first row the appropriate control here.

| Change from Ultra | Avg / 1% low FPS | Max frame ms | Street render CPU ms | Street GPU ms | GPU span ms |
|---|---:|---:|---:|---:|---:|
| None | 485.8 / 253.1 | 32.33 | 0.510 | 1.173 | 1.423 |
| Same session, second drive | 478.1 / 263.5 | 6.98 | 0.509 | 1.165 | 1.421 |
| Shadows setting at zero | 570.2 / 279.1 | 29.13 | 0.331 | 0.842 | 1.068 |
| Reflections setting at zero | 486.8 / 247.1 | 28.70 | 0.508 | 1.162 | 1.413 |
| Render scale at 100% | 495.5 / 251.4 | 32.93 | 0.485 | 0.773 | 1.013 |

At 100% scale the GPU span fell by 29% while throughput improved by only 2%. On this PC, rendering more pixels has headroom. Shadows increased submission work as well as GPU work. Disabling them for diagnosis recovered 17% average FPS. Prioritize reusing static shadow work and reducing duplicate submissions, with moving traffic, pedestrians and the sun checked for correct shadows. No settings were changed in the release by these experiments. The reflection result applies only to this dry drive.

### NVIDIA launcher settings

The [Windows launcher](../../tools/three/share-update.ps1) normally chooses the custom RTX engine on supported NVIDIA systems if no renderer preference is saved. A fresh RTX profile selects DLSS Quality. On this street, the upscaler preference suppresses the 150% scale and the district viewport uses 1920 × 1080 with 4× MSAA. This is a different pixel load from the primary comparison. These tests select **Ultra** on that engine and retain the same uncapped timing, rim-off appearance and instrumented views.

| RTX engine, Ultra | Street pixels | Avg / 1% low FPS | Max frame ms | GPU span avg / p99 ms |
|---|---|---:|---:|---:|
| Before, fresh profile | 1920 × 1080 | 625.4 / 346.4 | 5.73 | 0.672 / 1.001 |
| After, fresh profile A | 1920 × 1080 | 495.0 / 203.8 | 74.98 | 1.104 / 1.520 |
| After, fresh profile B | 1920 × 1080 | 503.2 / 240.3 | 40.16 | 1.120 / 1.637 |
| After, B repeated in the same process | 1920 × 1080 | 507.6 / 268.0 | 6.84 | 1.117 / 1.628 |
| After, upscalers explicitly disabled | 2880 × 1620 | 494.5 / 233.3 | 38.42 | 1.474 / 2.130 |

The 74.98 ms event was at 110 m, with 10 new pipelines and 11.31 ms of streaming. It occurred once. Both fresh drives also hit the earlier 30 m stall. The repeat had no new pipelines. Test both renderer defaults and matched scales before changing launcher recommendations.

## What a desktop RTX 5060 might do

**Allow 4.17 ms for 240 FPS, 6.94 ms for 144 FPS, 8.33 ms for 120 FPS and 16.67 ms for 60 FPS.** Both the CPU and GPU must sustain the target. For a 240 Hz claim, check the 1% low and the worst recurring frames separately. A high average can hide a noticeable delay at the first station.

For a sensitivity check, ComputerBase's native 1440p raster tests on a [9800X3D](https://www.computerbase.de/artikel/grafikkarten/nvidia-geforce-rtx-5060-test.92811/) measured these **average FPS in other games**.

| Game | RTX 5090 | RTX 5070 | RTX 5060 | 5090 / 5060 |
|---|---:|---:|---:|---:|
| [F1 24](https://www.computerbase.de/artikel/grafikkarten/nvidia-geforce-rtx-5060-test.92811/seite-3) | 352.4 | 198.1 | 130.1 | 2.71× |
| [Outcast · A New Beginning](https://www.computerbase.de/artikel/grafikkarten/nvidia-geforce-rtx-5060-test.92811/seite-4) | 189.6 | 102.8 | 64.2 | 2.95× |
| [MechWarrior 5 · Clans](https://www.computerbase.de/artikel/grafikkarten/nvidia-geforce-rtx-5060-test.92811/seite-4) | 100.2 | 53.4 | 29.4 | 3.41× |

Apply those ratios only to the 1.423 ms average viewport GPU span on the instrumented Ultra run, holding the CPU fixed. That implies about 2.53–2.67 ms for a 5070 and 3.86–4.85 ms for a 5060, or roughly **205–260 FPS of GPU capacity** for the latter. At the observed 99th percentile span of 2.027 ms, the same 5060 scenarios take 5.49–6.91 ms. That already exceeds 4.17 ms before allowing for first-use and streaming spikes. These are sensitivity ranges, not measured RRO frame rates or 1% lows. Driver overhead, VRAM limits, the CPU and the different games' workloads can move results outside them. Confirm on a real 8 GB card. Use 120–144 FPS as a provisional 5060 Ultra target, with 240 as a stretch target.

The lighter 1920 × 1080 street on a fresh RTX profile averaged 1.10–1.12 ms of viewport GPU work. With the same assumptions this leaves room for a 240 FPS average. Its p99 GPU span of 1.52–1.64 ms scales to about 4.1–5.6 ms. Holding 240 through the drive is a much harder target. On the RTX engine with upscalers off and the full 2880 × 1620 street, the estimated GPU range works out to roughly 200–250 FPS. A driver using a laptop GPU or an older CPU needs separate tests.

## Repeating the measurement

1. Prepare two isolated project trees, each with that revision's staged models and a headless import. Build the same server once with `npm run build:server`. Always use a fresh output folder for each run.
2. Run `node tools/three/profile-driving.mjs <client-path> <godot-executable> <output-folder> "Ultra" --smoke` for a headless route check. It uses a fixed simulation rate and the reporter rejects its timings. With rendered testing approved, omit `--smoke` for the actual measurements. Reserve the GPU for one test client at a time.
3. For the primary comparison use `run/driving/old-Performance`, `run/driving/new-Performance` and the equivalent directories for Balanced, High, Ultra and UltraRT. Use the preset argument `"Ultra RT"` with the RTX-staged project and engine. The runner checks the requested preset, launches a disposable local server and writes logs, a finish image and frame samples. It never uses the production server.
4. Use `node tools/three/report-driving.mjs --json <output-folder> ...` to inspect sectors and peaks. Run `node tools/three/plot-driving.mjs` on the machine that made the captures to build the self-contained `run/driving/Relay-driving.html`. The chart uses maximum frame time per two metres so a single-frame stall stays visible.
5. Optional diagnostics use `--gpu-span`, `--repeat` (second pass saved under `warm`), `--no-shadows`, `--no-reflections`, or `--native` (100% scale). `--launcher-defaults` preserves the renderer's upscaler preference. Add `--allow-scaled` to the reporter only for those runs. Keep diagnostics outside the primary comparison.

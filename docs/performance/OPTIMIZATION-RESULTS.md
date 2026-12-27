# Open-world performance pass

Local develop compared with [build 38.1, 910443e](https://github.com/Maergoth/rro/commit/910443e9134505f40e3848d8d0e5c5134962422c). See the [starting checklist](OPTIMIZATION-CHECKLIST.md) for the audit and existing coverage.

## What changed for a player

**Driving.** When a street first opens, the client uses the covered loading interval to build nearby blocks and prepare the local car and pedestrian models. It also draws a nearby driver's actual cabin, mirrors and headlights once. The reserve gets up to 1.2 seconds of optional work, ending early when ready. A single running step can exceed the deadline. Taking a seat and stepping out let unfinished work use spare time without extending the animation. Traffic joins its regular simulation only at spawn. A home window keeps the smaller existing footprint.

**Walking up to a building.** Work starts within the existing approach range. The client decodes home surface maps in the background, prepares walls in plan order and spreads furnishing, collision, camera and shadow setup over multiple frames. At the door the builder makes progress even on a busy frame. A completed, still-current ground floor can be used directly. A changed plan, owner, catalog or version invalidates that shortcut. The server still decides who may open the door.

**Changing direction.** The client collects abandoned car, visitor, home and restaurant imports when their workers finish. It drains the queue during shutdown or excessive churn. Cancelling the initial district download is different. The loader stops between stages and waits for the current stage to finish before releasing the region tables. The cancellation tests include a partly assembled driver, unfinished file reads, rapid changes of destination and application exit.

## Measured costs

Two matched Vulkan city drives on an RTX 5090. Each had 600 steps, a chunk crossing, traffic and an isolated profile. Both runs used the same offline route, a 1280 × 720 window and a fixed 1600 × 900 content size. The first driving frame is separate from the subsequent 599 frames. Values are milliseconds.

| Measurement | Original runs | Updated runs |
| --- | ---: | ---: |
| Covered street setup | 260 / 248 | 1,061 / 1,134 |
| First drive interval | 112.90 / 38.75 | 5.46 / 5.79 |
| Median while moving | 1.56 / 1.54 | 1.62 / 1.63 |
| 95th percentile | 3.55 / 3.44 | 2.96 / 2.93 |
| 99th percentile | 4.84 / 4.76 | 3.73 / 3.79 |
| Worst while moving | 52.20 / 51.48 | 5.73 / 5.62 |
| Moving frames over 33 ms per run | 1 / 1 | 0 / 0 |

The hitch trace located two new pipeline builds during a long draw shortly after boarding. Warming the cabin alone eliminated that spike in two test runs. Preparing 49 blocks, 12 cars and 14 pedestrians under cover also cut the slower moving frames. In a separate deterministic comparison, actor positions, speeds and visibility matched after 120 steps. One OpenGL drive went from 17.62 to 9.22 ms worst, with a slightly slower median.

| Work | Original | Updated | Scope |
| --- | ---: | ---: | --- |
| Home handoff | 6.9–7.6 ms | 0.9–1.2 ms | Full refresh versus adoption, 1,000 pieces in a 20-floor fixture |
| Fixed shadows | 29.82 ms | 4.71 ms | Median single edit with 204 lights, cold indexed pass 23.78 ms |
| Ray-traced light selection | 438 µs | 295 µs | Median, 205 lamps and 80 matched camera positions |
| Peak guest preparation on the main thread | 18.33 ms | 1.27 ms | Median of six Vulkan peaks across three runs with 72 cuts each |
| First grill setup | 44.44 ms | 0.10 ms | Vulkan Ultra, new pipelines fell from 11 to 0 |
| Layout publication | 13.46 ms | 8.86 ms | Mean per tick across ten restaurants, local host |

Home setup still costs about 8 ms in the stress fixture. Individual shell, light and camera steps can take about 8 ms even with a 1–2 ms scheduling target. One cold Ultra RT kitchen warm-up grew from 10.18 to 11.29 seconds. First grill use on that path still compiled one pipeline.

The guest replay measures each foreground preparation step separately from arrival. Adding three guests with no preparation at all still cost 178–181 ms on Vulkan, versus 162–192 ms originally. After preparation it took 2.0–2.5 ms, versus 1.9–2.3 ms originally. The benefit comes from doing the work earlier in smaller steps. A party that arrives before its cuts are ready can still stall a frame.

The 256-diner, 27-staff replay used 90 frames per view at 1440p. The median of three Vulkan Ultra dining-room medians was essentially unchanged at 9.17 versus 9.18 ms. One Ultra RT run went from 10.60 to 9.92 ms.

OpenGL on the same floor measured 29.48 versus 30.24 ms across three short runs, with 33 versus 55 frames above 33.33 ms. A longer 600-frame repeat measured 29.34 versus 29.32 ms median, 31.57 versus 31.46 ms at the 95th percentile and 14 versus 12 frames above 33.33 ms. The worst frame went from 55.00 to 59.06 ms. Draw and primitive counts matched. These results show no consistent improvement in steady OpenGL crowd rendering.

## Implementation checklist

| Area | Implemented | Boundary |
| --- | --- | --- |
| [Frustum and occlusion culling](../../apps/client-godot/scripts/district_horizon.gd) | Reject out-of-range pages, omit fully covered proxies and use opaque building cores on dense streets. | No smaller draw radius. Openings, mirrors and indoor views retain their own visibility rules. |
| [Time slicing](../../apps/client-godot/scripts/frame_jobs.gd) | Charge visible street work first and share spare time across rooms, guests and windows. Allow one overdue unit for progress. | The budget controls admission. It cannot interrupt an engine call in progress. |
| [Background loading](../../apps/client-godot/scripts/room_imports.gd) | Parse up to three upcoming fittings, prefetch guest cuts, read and prepare texture pages off the scene thread. | Scene assembly, material uploads and interactions stay on the main thread. |
| [Object reuse](../../apps/client-godot/scripts/guest_meshes.gd) | Reuse garment nodes and local traffic. Keep unchanged ticket, rack, cup and grill visuals. | Never pool whole private lots across owners. |
| [First use](../../apps/client-godot/scripts/room_loading.gd) | Draw the actual grill, steam and food materials during initialization. | No training action or real order is created. |
| [Stationary lighting](../../apps/client-godot/scripts/fixture_shadow_cache.gd) | Reuse fixed floor-shadow projections and drawing data, refresh affected tiles and retain validated results for repeat visits. | Committed layouts are cached when viewed locally. The server does no baking. Private disk entries are owner-only. The store limits entries to 32 files of up to 2 MiB each. |
| [Batching](../../apps/client-godot/scripts/floor_tiles.gd) | Group compatible opaque surfaces. Keep light-sensitive splits in OpenGL. | Vulkan Ultra kitchen draws fell from 902 to 740, but submitted primitives increased from 1.23M to 1.34M. |
| [Lossless storage](../../tools/three/stage.mjs) | Rebuild matching mip chains from the base page. Compress guest detail indices. | Ground data fell from 22,369,616 to 16,777,216 bytes. Guest indices fell from 8,532,673 to 2,542,056 bytes. These figures measure storage only. |
| [Host](../../apps/server/src/layout-service.ts) | Cache stable layout work by revision, observe external database changes and isolate returned data. | Re-read dynamic fittings. No gameplay rule, message format or simulation radius changed. |
| [Frame diagnostics](../../apps/client-godot/scripts/frame_hitches.gd) | Record surrounding frames, draw intervals, pipeline changes, phase timings and snapshot queues. | CPU and GPU samples can lag. The engine does not expose an exact present wait or GPU sample age. |

The host comparison ran two 45-second repetitions per build with 158 synthetic clients, 392 diners and 45 ms latency each way. Layout preparation fell about 34%. Input delays did not show a comparable change.

## Visual quality

Compared 34 matched image pairs. Twelve were identical in RGB. The remaining differences were small in the inspected scenes, including changes in temporal rendering. The largest frame-wide mean absolute channel difference was 0.135 on a 0–255 scale. That average does not bound individual pixels. The direct and staged home comparisons kept the same shadow masks, entries and RT lighting and geometry inputs. All 66 edited shadow cases matched full recomputation. No light count, shadow coverage, crowd density, draw distance or texture resolution was lowered.

After the final import changes, a separate Vulkan check matched the parked baseline exactly. The cockpit differed by one green-channel level in one of 1,440,000 pixels. The kitchen and dining room matched their earlier optimized images exactly.

- **Billboards** changed 14 of 160 tested tree silhouettes even with 256 angles at 600 m and 4K. Keep the distant 3D crowns, weld exact duplicate vertices and remove degenerate faces.
- **Additional mesh quantization** changed positions on all 1,952 eligible surfaces and prevented the required position readback. Keep the original data.
- **BC7** changed all 22 tested texture pages. Keep the original GPU formats and the exact authored mip chain whenever regeneration differs.
- **Full diffuse light baking** would freeze lighting that responds to doors, time of day, fixtures and moving objects. Cache only the stationary contribution that passed equivalence checks.

## Repeat the checks

Build the server and stage the models. Generate housing fixtures in an isolated test folder with `node tools/three/home-fixtures.mjs` and use the same `RRO_HOUSING_TEST_ROOT` for Godot. Run the scripts below with `--headless --path apps/client-godot --script ../../tools/three/check-<name>.gd` on each supported runtime.

- Travel and cancellation — `commute-reserve`, `commute-hitches`, `travel-cancel`, `street-activity`, `street-chunks`, `street-sight`, `horizon`.
- Buildings — `home-staging`, `home-builder`, `home-doors`, `home-facade`, `frame-jobs`, `shadow-reuse`, `restaurant-shadows`, `home-shadows`.
- Assets and simulation — `guest-cuts`, `guest-wardrobe`, `mesh-packing`, `normal-pages`, `texture-packing`, `tree-impostors`, `floor-events`, `bar-well`, `world-grill`.
- Server — `node --test tests/layout-cache.test.mjs tests/server-timing.test.mjs tests/hitch-report.test.mjs`. Run `npm run perf:soak -- 45 45` for the local multiplayer workload.

The final headless pass covered 36 checks on 4.4.1 and 20 on 4.8. Both engines released all tracked jobs after 12 interrupted trips each. The longest measured street exit callback was 12.69 ms on 4.4.1 and 10.35 ms on 4.8. These times cover the small cancellation fixture only.

For the local server travel tests, set `GODOT` to the executable and run `node tools/three/check-commute-live.mjs` on its own, with `--walk-in`, and with `--profile-street --neighbors`. All three scenarios passed three consecutive runs each after the cancellation and material fixes.

Use rendered runs for wardrobe timing. Headless tests still read model files on workers, then create materials on the main thread. In Godot 4.4.1 the [dummy renderer](https://github.com/godotengine/godot/blob/4.4.1-stable/servers/rendering/dummy/storage/material_storage.h#L47-L56) uses the [default unsynchronized resource owners](https://github.com/godotengine/godot/blob/4.4.1-stable/core/templates/rid_owner.h#L494-L496). The [Vulkan](https://github.com/godotengine/godot/blob/4.4.1-stable/servers/rendering/renderer_rd/storage_rd/material_storage.h#L212-L238) and [OpenGL](https://github.com/godotengine/godot/blob/4.4.1-stable/drivers/gles3/storage/material_storage.h#L448-L451) backends enable synchronization for those owners.

Rendered comparisons require explicit approval. The local review used a separate inactive desktop. The saved comparison and frame CSV live in `run/perf-391/` and are excluded from player packages.

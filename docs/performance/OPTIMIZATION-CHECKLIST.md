# RRO optimization checklist

**Build 38.1** · [910443e](https://github.com/Maergoth/rro/commit/910443e9134505f40e3848d8d0e5c5134962422c) · Client, asset pipeline and server handoff

This is the starting audit of build 38.1. Code locations, measurements and the initial recommendations below refer to that build. The [implementation and validation report](OPTIMIZATION-RESULTS.md) records the changes on develop, the visual comparisons, and the remaining limits.

## What already works

| Technique | Coverage today | Best place to extend it |
| --- | --- | --- |
| Frustum culling | **Yes.** In addition to engine visibility, [crowd poses](../../apps/client-godot/scripts/pose_cadence.gd#L12) use the camera planes. Off-camera animation slows while locomotion and meal clocks continue. [TVs](../../apps/client-godot/scripts/home_tv.gd#L78) and [mirrors](../../apps/client-godot/scripts/vanity_mirrors.gd#L130) gate extra work. | Check oversized group bounds and hidden work in secondary views. A mirror can see what the main camera cannot. |
| Occlusion culling | **Selective.** First-person [playable rooms with wall panels ≥300 m²](../../apps/client-godot/scripts/iso_room.gd#L488) use [opaque wall spans](../../apps/client-godot/scripts/wall_tiles.gd#L11). A separate [sightline test](../../apps/client-godot/scripts/street_sight.gd#L59) hides restaurant scenery, lot and rain behind solid walls. | Test home exteriors and dense city blocks. Keep window views, doorways, mirrors, sun and shadow casters intact. |
| Texture compression | **Mixed.** The package contains compressed images and imported GPU formats. Several [custom texture arrays](../../artwork/3d/normal_pages.gd#L19) still upload as RGBA8. | Share duplicate decodes and mip preparation first. Measure actual GPU residency separately. |
| Time slicing | **Yes, uneven.** [Approaching restaurants](../../apps/client-godot/scripts/restaurant_threshold.gd#L199) get 1.5 ms slices. [Block streaming](../../apps/client-godot/scripts/commute_street.gd#L787) builds one block per call. [Window furniture](../../apps/client-godot/scripts/window_furniture.gd#L188) shares a two-design frame allowance. | Bound the combined cost. An individual task can overrun, and [entry](../../apps/client-godot/scripts/restaurant_threshold.gd#L327) can finish remaining work synchronously. |
| Background loading | **Yes, partial.** Workers [prepare streets, textures and cars](../../apps/client-godot/scripts/street_preparation.gd#L90), [parse outfits](../../apps/client-godot/scripts/guest_meshes.gd#L18) and [decode large packets](../../apps/client-godot/scripts/realtime_client.gd#L377). | Move more pure array work to staging or workers. Time scene creation, uploads, live-node attachment and update callbacks independently. |
| Object pooling | **Selective.** [Street traffic and walkers](../../apps/client-godot/scripts/commute_activity.gd#L482) recycle actors. [Floor events](../../apps/client-godot/scripts/floor_events.gd#L151) retain keyed objects. [Shared dish meshes](../../apps/client-godot/scripts/service_props.gd) save geometry allocations. | Count allocations on repeated party turnover, report bubbles and block crossings. Pool only high-churn nodes with a complete reset. |
| Shader warm-up | **Yes.** [Service loading](../../apps/client-godot/scripts/room_loading.gd#L42) draws the real room under cover for 12–60 frames, seeking four quiet frames. [Street and cabin warm-ups](../../apps/client-godot/scripts/commute_street.gd#L492) include glass, instruments, lights and mirrors. | Compare cold and repeat station, phone and weather changes. Warm only the variants that cause measured first-use spikes. |
| Mesh quantization | **Partial.** Source positions are full precision. Both runtime importers flag surfaces holding **76.1% of the sampled vertices** for packed attributes. | Assess the remaining rigid meshes by byte cost and visual error. Preserve rigging, morphs, trim and material tags. |
| Baked stationary lighting | **Partial.** [Per-lamp floor shadows](../../apps/client-godot/scripts/fixture_shadow_cache.gd#L52) are built locally and reused while the layout is unchanged. No saved whole-building lightmap. | Reuse unaffected tiles on edits, then cache per authorized building revision. Treat full baked illumination as a separate project. |
| Distant billboard impostors | **No general world system.** The [far skyline](../../apps/client-godot/scripts/district_horizon.gd#L103) already uses batched box buildings and simple tree meshes without distant simulation. | Try multi-angle trees first, only if cheaper than the current geometry at equal image quality. |
| Draw-call batching | **Yes.** [Floors](../../apps/client-godot/scripts/floor_tiles.gd#L35), [walls](../../apps/client-godot/scripts/wall_tiles.gd), [place settings](../../apps/client-godot/scripts/room_interiors.gd#L269), [scenery](../../apps/client-godot/scripts/scenery.gd#L181), [trees](../../apps/client-godot/scripts/street_grove.gd), [rain](../../apps/client-godot/scripts/room_weather.gd#L128) and [outfits](../../apps/client-godot/scripts/guest_meshes.gd#L242) already share draws or merge geometry. | Group repeated opaque props by material, local lights and small spatial cells. Measure total draws including mirrors and shadows. |

## What the measurements say

### Slow frames during play

I reviewed 560 retained slow-frame records from December 26, 2026. The focused sample spans 06:38:55–07:41:49 UTC and contains 316 room, 63 driving and 22 other street records at 4K Forward+. I excluded 159 unfocused records. These logs predate 38.1 and have no build IDs. They sample hitches only. Stage timings overlap, so adding rows would double-count work. No aligned local server events were available to establish a server cause.

| Timed work | Samples | At least 8 ms | Median | 95th percentile | Peak |
| --- | ---: | ---: | ---: | ---: | ---: |
| Guest wardrobe preparation | 23 | 19 | 10.74 ms | 17.99 ms | 22.50 ms |
| Applying a restaurant update | 114 | 45 | 7.33 ms | 15.48 ms | 18.00 ms |
| Kitchen props inside that update | 114 | 3 | 0.33 ms | 5.16 ms | 10.82 ms |
| RT scene preparation on the CPU | 316 | 0 | 0.72 ms | 1.14 ms | 1.83 ms |
| Street block construction | 6 | 1 | 1.51 ms | 8.31 ms | 8.31 ms |

A 60 FPS frame has **16.67 ms** for the entire frame. Wardrobe preparation can exceed that on its own. The RT row covers script work only. It says little about actual GPU ray-tracing cost.

**Unexplained stalls.** Four focused driving frames exceeded 33 ms (34.6, 176.7, 193.0 and 201.8 ms). Each recorded zero pending blocks and no timed block build. The longest room frame reached 1,619.5 ms. Two [station openings](../../apps/client-godot/scripts/main.gd#L1179) took 16.1 and 147.5 ms. The samples cannot distinguish compilation, UI setup, a driver or presentation wait, I/O or scheduling gaps. The [headless commute replay](../../tools/three/check-commute-hitches.gd) did not reproduce a >33 ms driving frame. Keep this investigation separate from changes to draw distance.

### What we can reproduce

* **Wardrobe.** In three fresh [opening-party replays](../../tools/three/check-guest-wardrobe.gd), adding three guests took **90.2–91.0 ms** with cold cuts and **2.5–3.1 ms** after preparing 88 cuts. Identities, styling, geometry signatures and positions matched. This compares two existing paths. The test advances the cache clock and excludes graphics-driver work. Preparation still costs time, and a real guest can arrive before it completes.
* **Walls.** The [batching check](../../tools/three/check-wall-batches.gd) grouped 129 wall surfaces into 54, or 58 with the crowded-light fallback. A [historical 256-diner comparison](README.md#matched-graphics-comparison) measured 23,241 → 8,332 draw calls with the combined outfit and LOD changes. Surface counts and actual draws are different measurements.
* **Streaming.** The [window test](../../tools/three/check-window-detail.gd) exercised 233 models and reached 12.33 ms on its slowest headless frame. In the commute sample, street preparation used 60.44 ms on a worker and 36.04 ms attaching results across steps, with a 15.85 ms peak step. An amount-of-work limit alone cannot guarantee a frame deadline.

## Can saved buildings remember their lighting?

**Yes. Start with the floor shadows already in the game.** [Ultra and Ultra RT](../../apps/client-godot/scripts/video_settings.gd#L14) both use the high shadow tier. The [current cache](../../apps/client-godot/scripts/fixture_shadow_cache.gd#L135) projects fixed object bounds onto a 96 × 96 single-channel floor tile for each contributing light and draws the result in one instanced layer. Its per-light weights follow light changes and fade out when the same source supplies a live shadow. Camera movement alone leaves the bake intact. The client releases its CPU image and blocker list after upload. A layout or seating revision can trigger a full rebuild. Nothing writes a reusable building bake when the player saves.

There are three different budgets. The [raster atlas](../../apps/client-godot/scripts/fixture_shadow_maps.gd#L1) holds 14 active tiles plus two for transitions, with an omnidirectional light costing two. [Restaurants](../../apps/client-godot/scripts/restaurant_shadows.gd#L1) reserve one steady anchor. The separate [hardware RT pass](../../apps/client-godot/scripts/rt_pass.gd#L5) accepts up to 96 lights and [reuses the current selection](../../apps/client-godot/scripts/room_rt.gd#L61). The fixed floor layer can cover more sources than either budget. None of these numbers alone describes how many lights illuminate a room.

### Experiment on a single table edit

I ran a [CPU-only comparison](../../tools/three/profile-shadow-reuse.gd) against the existing projection code. Each room went through 33 edits, alternating between moving a table half a metre, hiding it and restoring it. Each trial used the previous full mask as the starting point. The experiment copied that image, cleared and redrew the lights whose floor footprints touched the old or new bounds, and regenerated all mip levels.

| Kitchen grid in cells | Lamps | Blocker boxes | Recomputed per edit | Full median | Reuse median | Retained CPU image |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 44 × 18 | 45 | 96 | 6–8 | 3.66 ms | 1.60 ms | 0.57 MiB |
| 76 × 40 | 204 | 541 | 6–8 | 27.56 ms | 5.25 ms | 2.64 MiB |

**All 66 edits changed the image. All 66 incremental images matched the full rebuild byte for byte, including mipmaps.** Timings exclude three warm-up edits per room and alternate execution order. The larger case saved about 81% of the measured rebuild time. This affects edits and invalidations. A stationary camera in an unchanged room already reuses the layer.

The trial includes gathering scene geometry, copying the previous mask, selecting tiles, projection and mip generation. It excludes edit tracking, per-light draw metadata for reused tiles, disk I/O, GPU upload and rendering. The retained image is an extra memory cost, with a second temporary image during the trial. The prototype lives only in the test tool. The results establish equivalence for these layouts and edits, with no claim about FPS or final pixels in other scenes.

### Proposed save and load path

1. **Save immediately.** Keep the layout authoritative. Once a revision is accepted, queue local cache work for the current floor without blocking the save, door or server tick. Copy immutable inputs before background work. Drop superseded results on edit, unload or revoked access.
2. **Reuse known-good masks.** Store a bounded client cache keyed by authorized building, floor, layout content, bake schema and asset versions. Include actual lamp poses, range and cones, walls and openings, stair cutouts, furniture, seating and shadow-caster bounds. Keep stable tile identities and instance records. Rebuild by default on a missing, corrupt or incompatible entry. Discard private entries when access ends.
3. **Update only affected lights.** Use old and new bounds for moves, removals and rotations. Index blockers by local cell if profiling justifies it. Recalculate weights for brightness and switch changes. Rebuild fully when source ordering, floor geometry or coverage changes unless a safe remap is verified. Exercise lamp and wall edits, stairs, overlapping shadows, reloads, concurrent edits, cancellation and the 1,000-furnishing limit.
4. **Keep dynamic contributions live.** Preserve people, carried objects, movable doors, window daylight, weather, switches, reflections and highlights. Avoid counting a cached and live contribution twice. Validate the result from both sides of windows, in mirrors and at the nearby-shadow transition.

**Full illumination is a larger change.** Today's masks cannot shade walls, ceilings or furniture or replace dynamic light response. For immutable authored buildings, [Godot's LightmapGI workflow](https://docs.godotengine.org/en/4.4/tutorials/3d/global_illumination/using_lightmap_gi.html) requires suitable secondary UVs. The [standard 4.4 baker runs in the editor](https://docs.godotengine.org/en/4.4/tutorials/3d/global_illumination/introduction_to_global_illumination.html). For player-built properties, evaluate a client-side cache of the static diffuse contribution per surface, with live lighting layered only where needed. Compare switches, time of day, dynamic shadows and specular response first. A stored texture makes the GPU cheaper only if it actually replaces work.

## Asset formats and the horizon

### Meshes and textures measured from the package

The published 38.1 index matched all 1,291 locally staged runtime data files. The [headless format audit](../../tools/three/audit-runtime-formats.gd) returned the same results using Godot 4.4.1 and the pinned 4.8 development runtime. That package comparison is historical. The [current Windows launcher](../../tools/three/share-update.ps1) requires Vulkan and selects the regular or NVIDIA runtime. Check the launch arguments as well as project settings.

| Imported mesh surfaces | Surface references | Vertex references |
| --- | ---: | ---: |
| Packed attributes, no skin | 3,249 | 4,905,074 |
| Ordinary attributes, no skin | 1,952 | 678,978 |
| Ordinary attributes, skinned | 1,297 | 865,404 |

All 1,133 GLBs loaded. All 6,498 source position accessors referenced by primitives use float32 and zero files declare `KHR_mesh_quantization`. The importer still sets [Godot's packed-attribute flag](https://docs.godotengine.org/en/4.4/classes/class_mesh.html#class-mesh-constant-array-flag-compress-attributes) on half the surfaces, covering 76.1% of all counted vertices and 87.8% of the non-skinned vertices. The counts include repeated mesh references and precede game-specific merges. They cannot estimate unique VRAM bytes. The [crowd LOD pipeline](../../tools/three/crowd-lods.mjs) reduces triangle counts separately. No directly imported surface reported a second UV channel. [Merged clothes](../../apps/client-godot/scripts/guest_meshes.gd#L292) use that channel for dye and finish information.

The [staging pipeline](../../tools/three/stage.mjs#L19) ships 59 WebP relief files totaling about 16.66 MiB on disk. Each packaged renderer has 328 imported `.ctex` entries, including 16 named BPTC variants. Filenames alone cannot classify every texture's GPU format. The audit read the actual [outdoor layers](../../apps/client-godot/scripts/outdoor_surfaces.gd#L38) and three shared normal arrays after decoding.

| Shared RGBA8 input with mipmaps | Layers | Dimensions per layer | Upload input |
| --- | ---: | --- | ---: |
| Ground | 4 | 1,024 × 1,024 | 21.33 MiB |
| Character detail | 3 | 512 × 512 | 4.00 MiB |
| Trim | 7 | 384 × 384 | 5.25 MiB |
| Yard | 8 | 384 × 384 | 6.00 MiB |

These arrays total **36.58 MiB** if all loaded. This excludes individual maps, targets, driver overhead and duplicate lifetimes. The trim and yard arrays each contain woven fabric. Share the decode and mip chain when preparing both. Keep their independent unload behavior. Measure simultaneous standalone and array use of steel and timber before changing shader bindings.

A four-layer BC7 ground test at the same resolution would use approximately 5.33 MiB of block data, a potential 16 MiB saving. [GPU block compression is lossy](https://docs.godotengine.org/en/4.4/tutorials/assets_pipeline/importing_images.html). Put it behind a matched comparison, including grazing angles, outlines, gloss and both renderer families. [Some relief maps store height in blue](../../artwork/3d/surface_relief.gd#L1), so a two-channel normal format would discard information. Keep UI, masks, material identifiers and sensitive geometry exact.

### Would billboard impostors help?

**Try trees first.** The existing [district horizon](../../apps/client-godot/scripts/district_horizon.gd#L4) groups eight by eight 40 m blocks into 320 m pages. Its nominal range is 1,030 m. A [shader](../../apps/client-godot/scripts/district_horizon.gdshader#L21) collapses instances covered by detailed blocks or outside weather visibility. The vertex work still runs for submitted groups. The skyline already respects the nearby simulation boundary.

* Compare the current page size with smaller spatial batches and skip fully covered pages before submission. [Godot culls a MultiMesh as a group](https://docs.godotengine.org/en/4.4/tutorials/performance/using_multimesh.html). More groups can improve culling while increasing submissions.
* For genuinely tiny distant trees, compare the current seven-segment, four-ring meshes with [view-dependent impostors](https://docs.godotengine.org/en/4.4/tutorials/3d/visibility_ranges.html). Use original silhouettes, depth, normals and mipmapped cutouts that respond to sun, weather and fog. Switch by projected size with separate entry and exit thresholds. Keep nearby geometry and streaming unchanged.
* Test lateral driving, rooftop views, mirrors, night windows and rapid turns. Measure vertex work, overdraw, GPU time and new texture memory. The existing box buildings preserve parallax cheaply. Keep them where billboards cost more, pop or look flatter.

## Implementation checklist

Checked items have a working implementation at the scope described in the [results](OPTIMIZATION-RESULTS.md). The original proposals below explain what was investigated. Diagnostics and experiments with remaining limits are labeled separately.

### First pass — keep the same image

- **Partial timing coverage.** [Hitch diagnostics](DIAGNOSTICS.md) now capture surrounding frames, render signals, pipeline changes and snapshot timing. Exact presentation wait and the age of the GPU sample are unavailable. Leave unexplained time unassigned.
- [x] **Finish guest preparation before it interrupts play.** Split [the wardrobe timer](../../apps/client-godot/scripts/guest_meshes.gd#L135) into parse, scene generation and packing, temporary rig setup, array merge and mesh creation. Stage immutable merged arrays and LODs by cut and asset version where practical. Avoid building a throwaway actor in the live frame. Keep player dye, body shape, equipment, real-arrival priority and the existing fallback.
- [x] **Skip unchanged presentation on restaurant updates.** [Snapshot delivery](../../apps/client-godot/scripts/realtime_client.gd#L470) still invokes [room synchronization](../../apps/client-godot/scripts/iso_room.gd#L914) on the main thread. Split grill, ready cups, tickets, ice, guests and HUD timings. Extend the existing [grill signatures](../../apps/client-godot/scripts/world_grill.gd#L224) and [ice checks](../../apps/client-godot/scripts/ice_machine.gd#L184) to skip unchanged visual work earlier. Avoid rebuilding all [report bubbles](../../apps/client-godot/scripts/floor_events.gd#L157) when one unrelated prop changes. Apply authoritative state and interaction targets immediately, including removals, reconnects and training.
- [x] **Budget work across systems.** Give deferrable work a shared deadline based on the frame target, with priority for imminent arrivals and visible openings. Split [fittings, panels, floors and shadow work](../../apps/client-godot/scripts/iso_room.gd#L634) at safe boundaries. Measure individual overruns. Avoid forced drains by preparing earlier within the existing streaming area. Cancel work for discarded rooms. Keep collision, controls and door access immediate.
- [x] **Make local edits local.** Extend the shadow experiment to restore all layer metadata, then to [home furniture updates](../../apps/client-godot/scripts/home_room.gd#L403). Verify moved, removed and restored objects, all floor boundaries and stale results against the existing full path. Add bounded reuse across visits after measuring hits, eviction and reload latency.

### Second pass — measure before expanding

- [x] **Cull exterior work safely.** The [native home view](../../apps/client-godot/scripts/home_frontage.gd#L258) keeps the district visible in first person and [advances ambient activity](../../apps/client-godot/scripts/home_frontage.gd#L211). Test skipping only exterior presentation proven invisible to every relevant view. Never hide the shared house or its camera. Restore visibility before an opening comes into view. Try conservative solid cores for large buildings on dense streets. [Occlusion has a CPU cost](https://docs.godotengine.org/en/4.4/tutorials/3d/occlusion_culling.html), especially worth measuring in open areas.
- [x] **Batch and reuse by lifetime.** Inspect actual draw and allocation counts for table props, kitchen fittings, repeated furniture and [discarded street blocks](../../apps/client-godot/scripts/commute_street.gd#L798). [Forward+ already instances compatible objects](https://docs.godotengine.org/en/4.4/tutorials/performance/optimizing_3d_performance.html#use-automatic-instancing). Keep transparent glass, articulated parts and interactive targets independent. Reset IDs, materials, signals, tweens, transforms and visibility before reusing a node. Never retain private placements beyond their authorization.
- [x] **Check first-use stalls and repeated uploads.** Compare [pipeline counters](https://docs.godotengine.org/en/4.4/tutorials/performance/pipeline_compilations.html) and setup timers before extending warm-up. Inspect [synchronous art fallback](../../artwork/3d/library.gd#L100) and texture cache misses. Verify travel, re-entry, switches between quality settings and unload. Track cold launch time so the fix does not simply shift every hitch to startup.
- [x] **Verify the host separately.** [Public dining payloads are already shared](../../apps/server/src/realtime.ts#L503) and [some compression is synchronous](../../apps/server/src/realtime.ts#L136). Measure tick, serialization, compression, queue age and command latency under the same guest load. Use the [worker trials](MULTITHREADING.md) as context. Keep personal payloads separated and all cosmetic caches local.

### Separate visual experiments

- **Trials complete, live diffuse lighting retained.** Tree impostors, block texture formats and extra vertex packing changed the reference image or mesh data. Cache fixed occlusion masks while preserving the responsive lighting model. See the [results and rejection criteria](OPTIMIZATION-RESULTS.md#visual-quality).

### How to judge the pass

Repeat the same cold and warm routes on the same hardware, capture resolution and settings. Include a busy shift, first station use, entering and leaving a large home, moving furniture, a waterfront drive, a dense intersection and a turn with mirrors visible. Record median, p95, p99, worst frame and counts above 16.67 and 33.33 ms across **all** frames. Track CPU, GPU, draws, allocations, peak and steady memory, loading time, late simulation ticks and input latency separately. Check that caches plateau after repeat visits. Compare matched images on the standard Vulkan build, the NVIDIA build at the same preset and supported Ultra RT settings before accepting any visual change. Never extrapolate a frame rate from the headless tests.

## Reproducing the checks

Use an already staged checkout or run `npm run stage:models` with the source assets present. From the repository root, set `GODOT` to the appropriate console executable and run the following in PowerShell. The two audit tools require headless mode. Repeat the format audit with the second runtime for comparison.

```powershell
& $env:GODOT --headless --path apps/client-godot --script ../../tools/three/audit-runtime-formats.gd
& $env:GODOT --headless --path apps/client-godot --script ../../tools/three/profile-shadow-reuse.gd
& $env:GODOT --headless --path apps/client-godot --script ../../tools/three/check-guest-wardrobe.gd
npm run perf:hitches -- --since 2026-12-25T00:00:00Z
```

The hitch report uses locally retained logs, which rotate. The table above filters focused records and uses nearest-rank percentiles for each recorded stage. The initial audit used 14 headless checks and existing captures. Subsequent [validation](OPTIMIZATION-RESULTS.md) included matched renders, repeated drives, interrupted loads and local server simulations.

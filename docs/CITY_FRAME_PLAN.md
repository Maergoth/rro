# City frame pacing and art review

The target on Ryan’s RTX 5090 and Ryzen 7 9800X3D is a consistent 240 real frames per second in the city. At 120 FPS the average frame takes 8.33 ms. At 240 FPS it takes 4.17 ms. A fast average can hide a stall each time a block loads. Record the fraction over 4.17, 8.33 and 16.67 ms, the 1% low, the 99th percentile duration and the longest frame on every pass. Improving the average while adding long stalls is a regression.

## Tokyo after 44.1

Development work only. The playtest on December 28–29 uses the unchanged 44.1 release. Its street captures showed the same upper windows, dark ground floor and stair profile at consecutive addresses. Use 6 Takada Station Avenue, 18 Haruno Crossing Way and 17 Shiro Way for the next comparison.

### Street and roof

The Japanese apartment frontage now combines one of four structures (bronze fins, alternating balcony screens, deep frames or terraced sills) with one of four roof plans. Mechanical screens, air intakes, cap flashing and vent banks sit on the roof. A single extra box in each tower's existing distant batch carries the main roof silhouette. Both street and skyline use the surveyed stair offset, 2.65 m storeys and the same window occupancy function. The skyline skips unchanged frames, swaps only the affected entries on retirement, and admits one page per incremental update, including after a large jump.

The enclosed left bay displays local crafts behind glass. These are exhibits in residential buildings. The right-hand passage remains the real entrance. The [original artwork](../apps/client-godot/assets/objects/tokyo-displays.svg) contains a bookbindery, bonsai, ceramics and paper lanterns. Regenerate it with `node tools/art/tokyo-displays.mjs`. Cedar screens, a divided transom or textile panels frame the artwork. The street material uses the existing finish byte to select a panel, view-dependent depth and reflection. The pavement survey stores two additional coordinates in unused space for the evening pools of light. No additional local lights, cameras, server state or rim lighting.

| Driving exterior sample | Before, box instances | After, box instances |
| --- | ---: | ---: |
| 6 Takada Station Avenue, 5 floors | 367 | 324 |
| 18 Haruno Crossing Way, 19 floors | 759 | 593 |
| 17 Shiro Way, 20 floors | 863 | 502 |
| 117 towers within 185 m of Haruno | 58,110 | 45,285 |

The last row is a separate neighbourhood total. The same survey and street-only landing policy produced 22.1% fewer instances and retained 1,053 collision shapes. The driving exterior includes two stair flights. The walk-up keeps the entire stair and loads the adjacent flats as the player climbs. Instance counts measure assembly work, not draw calls or FPS.

### Streaming and tests

Large batches hand finished transforms, finishes and reflector data to a worker. The scene thread publishes the completed buffer with its matching collision and retires cancelled jobs. A district retains up to 12 unpainted construction templates. Rooms keep their own meshes and finishes while sharing immutable mipmapped textures.

In a headless 4.4.1 run at 17 Shiro Way, 24 samples per path gave the following main-thread times. They exclude worker time, graphics driver cost and GPU rendering. The worker was ready on the following tick. An independent concurrent test run had higher p95 values of 0.186 ms walking and 0.167 ms driving for the staged path.

| Player | Instances | Reflectors | Direct p95 | Staged p95 |
| --- | ---: | ---: | ---: | ---: |
| On foot | 1,850 | 169 | 1.044 ms | 0.062 ms |
| Driving | 502 | 174 | 0.522 ms | 0.069 ms |

Large groups of secondary buildings behind the street also use the worker. A relocation of 100 m or more during incremental loading cancels stale work and installs collision within 36 m immediately. The other groups continue in distance order. The skyline check exercises 1,016 instances on 35 footprints, including cancellation, ordinary completion, a synchronous flush and a jump directly onto the block.

Across two Tokyo stream checks, 152–153 new frontages had p95 1.201–1.315 ms, p99 1.799–1.832 ms and peaks of 3.047–3.461 ms. Four furnished rooms took 354–370 slices with p95 1.552–1.561 ms and peaks of 4.303–4.484 ms. Both walk-up peaks already exceed the whole 4.17 ms frame target. See [restaurant arrivals](performance/MULTITHREADING.md#current-city-route) for separate first-host, plate and return costs.

With server data built and `GODOT` set to the client executable, use the following headless checks.

- `node tools/three/check-tokyo-frontage.mjs` verified the artwork, 11 mip levels, passage clearance, display and entrance light positions on 117 Tokyo and 54 Kansai towers. The 31 Gulf Coast controls had no Japanese cases. The Tokyo sample included 15 of the 16 frontage and display combinations. A separate roof survey found no overhang outside the deeds on 16,831 Kanto and 5,627 Kansai towers.
- `node tools/three/check-city-streets.mjs jp-kanto` found 123 of 123 active properties with geometry at the Takada street camera.
- `godot --headless --path apps/client-godot --script ../../tools/three/check-city-skyline.gd` checked 64 roof envelopes, both orientations, stair offsets, one occupancy scan over 13 stationary frames, a one-slot handoff and incremental pages after a jump.
- `node tools/three/check-city-lateral.mjs --uploads` checks worker output, cancellation, edited apartment finishes, template eviction, doors, stair reversals and a 20-storey sprint. `node tools/three/check-city-client.mjs --stream jp-kanto` measures the street and walk-up.

Both the 4.4.1 stable and 4.8 development engines passed the frontage, skyline, lateral and dining checks headlessly. A separate Windows Desktop data export from an isolated copy passed the frontage and skyline checks via `--main-pack`. Repeat the artwork check with `node tools/three/check-tokyo-frontage.mjs --pack=path/to/client.pck`. The exporter regenerated missing local script UIDs from cache. The project verification suite passed 1,647 tests.

**Remaining visual check.** Walk the two Tokyo frontages in both directions at dusk and in rain, then turn onto the side street. Watch the same windows as the street replaces the skyline. Inspect sign contrast, reflected light, shadows, awning clearance, stair sightlines and the view from an upper flat. Repeat the abrupt turn, vehicle exit and restaurant return in a rendered client with traffic. The checks above cannot establish the final image, frame pacing or multiplayer visibility.

## Build 43.1 measured baseline

One 48-second sample per location and preset on the RTX 5090 and Ryzen 7 9800X3D. Both dimensions were checked at native 4K. Values are average FPS / 1% low FPS. The last column is the single longest Tokyo frame. The test used the packaged game and a local lunch service with a scripted camera, dummy audio and active traffic. The car used the first-person dashboard. At Danneel the player stood outside, looking at the door and then turning. This does not measure climbing or entering a building.

| Preset | 151 Danneel Street | Tokyo drive | Tokyo worst frame |
| --- | ---: | ---: | ---: |
| Performance | 154.4 / 113.8 | 114.1 / 67.1 | 26.88 ms |
| Balanced | 150.9 / 104.2 | 114.8 / 66.2 | 19.32 ms |
| High | 145.0 / 104.2 | 112.8 / 66.0 | 19.12 ms |
| Ultra | 135.2 / 94.9 | 111.5 / 64.6 | 20.62 ms |
| Ultra RT | 136.4 / 95.9 | 113.0 / 66.6 | 19.49 ms |

At High the median interval before rendering was 5.52 ms on foot and 7.14 ms driving. Both exceed the entire 4.17 ms budget. Average 3D viewport GPU time fell from 2.28 ms on Ultra to 0.92 ms on Performance in Tokyo, but the average frame interval fell by only 0.21 ms. The outdoor pass did not attach the interior ray tracing compositor. Small differences between adjacent presets, especially Ultra and Ultra RT, need repeats to separate them from incidental variation. None of the ten runs sustained 240 FPS.

The Tokyo High pass recorded 188 property surveys in 5,418 frames. Fifteen of the slowest 55 frames coincided with a survey. Pipeline compilation coincided with none of those 55. The return leg also slowed down, from 114.4 to 111.3 FPS. This warrants investigating repeated work during movement even after shaders are warm. At Danneel the player stayed in one place, so no 4 m surveys fired. There is a separate sustained cost there.

## Why the street was slow

A separate instrumented copy of the released client recorded per-frame CPU timers over shorter 9-second legs. At 151 Danneel, traffic took 4.55 ms out of 5.29 ms before drawing. In Tokyo, it took 5.88 ms out of 7.96 ms. Ground height under wheels accounted for 3.64 and 4.31 ms respectively. Checking space between vehicles accounted for another 0.71 and 1.27 ms. The wheel and gap costs are included in traffic. These timers add overhead and serve only to identify where work happens.

The local change reuses the most recent 4,096 exact terrain vertex heights, invalidates them when pads change, and keeps the wheel position and triangle interpolation exact. Nearby cars are indexed as they move, preserving order, right of way, movement frequency and car counts. The comparison test includes 6,336 spacing queries, crossing cell edges, 512 wheel poses, evictions and adding a new level pad. District work also starts surveying upcoming parcels before the next 4 m boundary. The candidate includes changes to camera effects, homes, lights and streaming. The run measures their combined effect.

## High retest on the local candidate

The first run measured Danneel and then Tokyo. The repeat measured Tokyo and then Danneel. Each pair used the same test setup as the baseline. The second pair included one further siding adjustment on furnished homes. Subsequent work on the interior collision and ceiling checks has not been timed. These are local measurements, not a released build or a guarantee for every location.

| Location | 43.1 average / 1% low | Local average / 1% low | Repeat average / 1% low | Frames within 4.17 ms, repeat | Worst frame, repeat |
| --- | ---: | ---: | ---: | ---: | ---: |
| 151 Danneel | 145.0 / 104.2 | 359.1 / 242.2 | 355.5 / 241.4 | 99.7% | 9.01 ms |
| Tokyo | 112.8 / 66.0 | 302.0 / 145.6 | 302.2 / 145.4 | 86.9% | 12.53 ms |

Both Tokyo retests reached 48 moving cars, 9 moving walkers, 13 guests and 9 crew. The Danneel retests reached 38 and 36 moving cars with 6 walkers, compared with 36 and 6 on the baseline. No active shift was within the visible area at Danneel.

**Remaining work in Tokyo.** In the repeat, queued property work was present for only 462 of 14,505 frames, yet coincided with 55 of the slowest 146. Those frames averaged 4.59 ms against 3.27 ms for the rest. Time the work within each frame, including mesh upload and visibility swaps, then split the largest jobs and repeat at the same vehicle speed. Keep stair geometry and the old visible frontage in place until the replacement is ready. Separately measure the cost of updating distant pedestrian skeletons. The initial Tokyo profile spent about 0.76 ms on walker animation. Test interpolated poses at a lower update rate for distant figures. Preserve full-rate movement and crossing decisions. Recheck the worst frame and budget misses, not only the average. At 151 Danneel, check stairs and the occupied room before extrapolating the street result to the interior.

**Visual observations.** The 4K exterior review at Danneel showed broken siding courses at the short strips below the windows. The revised occupied facade continues those courses, with a painted sash, window apron, cap, louver rails and ironwork. The Tokyo cockpit still looks toward repetitive flat upper floors. Start the wider street pass with varied shop depths and window reveals, then distinguish upper floors by region, with roofs, service details, window recesses and glass response checked from both directions. Avoid adding a unique draw per repeated detail.

## Reproduce the player’s view

- At 151 Danneel Street in New Orleans, stand 2.4 m forward of the surveyed frontage centre, face the home, hold for 24 seconds and turn through 360 degrees over another 24 seconds. This tests the actual address. The player’s exact head position and yaw at the stair are unknown. A second pass should walk past the neighbouring apartments at 147, 150 and 152, go up and down, turn around halfway up, cross a landing and go indoors.
- Drive in first person on the Tokyo route at 16 m/s from 10 to 394 m and return. Keep the cockpit, mirrors, walkers, vehicles, pedestrians crossing the street, restaurant guests, staff, weather and normal presence updates. Start each preset with a fresh profile and a separate local server running at 12:15 local time. Exclude startup, an eight-second settle and a two-second turn. Count every frame within each leg, including hard stalls. A fresh client is not an empty driver shader cache. Report first approach separately from return.
- Compare Performance, Balanced, High, Ultra and Ultra RT at **3840 × 2160 internal and output**, Vulkan Forward+, uncapped, VSync off, no DLSS, FSR, frame generation or rim light. Hold the ink setting constant. Native testing overrides the preset’s usual internal scale, retaining its antialiasing and feature levels. Test the player’s own DLSS Quality and VSync settings separately. Confirm the effective render target, sampling, lights, materials and active compositor before scoring. The city uses different lighting paths from a live shift.
- The driver keeps a fixed path to avoid traffic accidents invalidating comparisons. The server and client simulate normal time and traffic independently in each run. This checks rendering and local simulation. It does not measure public network latency or time from user input to the display. New Orleans has a staffed shift running, but only places near the camera should submit guests to the renderer. The Tokyo route must observe active guests and staff. Reject overlaps with another client, missing traffic, API errors, failed settings checks or short samples.
- For each leg and for both together, use total frames divided by total elapsed seconds. Compute the 1% low as the reciprocal of the mean duration of the slowest 1% of frames, rounding the count up. Capture the 3D viewport after timing. Repeat any apparent win with the order reversed and comparable traffic before making a performance claim.

## Work in order of measured cost

1. **Verify that presets reach the street.** A fixed temporal upscaler overrides scale and replaces MSAA. With DLSS Quality a 4K display draws 2560 × 1440 internally across tiers. Make the effective dimensions visible. Exercise changes with settings still open, after closing, while driving, on a second block and after restart. Inspect the materials already on screen as well as new ones. Count one contact and outline pass per camera. Confirm mirror cameras cannot repeat that pass. Exercise wet pavement and moving sun direction. Verify what Ultra RT actually renders outdoors before attributing a cost to rays.
2. **Separate sustained cost from spikes.** Compare the stationary view to the pan and a first approach to its return. Plot viewport GPU time, CPU processing, render submission, delayed frames, draw calls, pipeline compiles, traffic refreshes, server replies and property scans against the same timeline. Rendering can overlap logic and a GPU timestamp can be delayed. Never add these counters as if they run end to end. Use controlled single-change reruns to test associations.
3. **If standing still is expensive**, compare the same frame with the individual ink, lighting, shadow and mirror passes instrumented. Count visible surfaces and casters per block. Merge static facade trim and far-floor window geometry by compatible material and block while preserving normals, roughness, metal and occlusion. Keep signs legible and keep door, seat and collision state local to the correct building. Bound the area rendered by secondary cameras. Prefer reusable meshes and shared materials to new full-screen effects.
4. **If travel causes spikes**, prepare the upcoming address list before crossing the four-metre refresh threshold. Spread uploads, actor creation, furnishing, signs and removals over multiple frames. Keep near doors and collision immediate. Batch distant shell geometry, retain adjacent stair geometry on a quick reversal and furnish only visible interiors and adjacent floors. Measure how long a queue takes to drain as well as the largest frame. Check for missed jobs after a tow, fast turn, paused view and vehicle exit.
5. **Validate under load.** Repeat the same routes and add a populated street-to-shift round trip. Check people, chairs, parked cars and lights from both sides of the glass through clock-in, rejection, clock-out and return. Verify remote players see consistent outcomes. Confirm the packaged player build on the release path before calling anything live.

## Art work that must survive the performance pass

Use the [Relay reference pair](WORLD_VISUAL_PLAN.md) and [material brief](ART_DIRECTION.md). Work at eye height, from the opposite curb and from the car. Compare the same camera at noon, dusk, night and in rain. Freeze time for preset comparisons. Keep a high-contrast stylized image, consistent outlines and rim light off. Spend the frame budget where the player can see the result.

| Place | What to review | Acceptance |
| --- | --- | --- |
| Danneel Street | Painted shutters and siding, real sill depth, rail fixings, stair treads, planted edges, paving and curb joins | Paint, metal, wood and masonry read differently in shade. Posts touch landings, windows show inhabited depth, the sun casts a single consistent shadow. |
| Apartment | First landing, repeated climbs, bedroom floor, bath wall, kitchen, desk, interior door | One continuous floor finish under the rug. No slab bleeding through, missing stairs or overlapping seats. Occupants can reach the correct side of appliances and see the screen while seated. |
| Tokyo | Tight frontages, varied rooflines, shop lighting, podiums, upper storeys and distant silhouettes | Continuous dense streets, no lawn filler or identical stacked houses. Glazing, recesses and overhangs survive the distance transition. |
| Relay and restaurant | Enamel pump, rubber hose, glass, foliage, clothing, door and occupied dining room | Stable material response and silhouettes across levels of detail. No sudden exposure change or guest rebuild at the threshold. |

For new assets, run the shared art brief tool before production. Check changes in near meshes, batches, window previews and the installed build. Keep unreviewed regions and angles in the shared task list.

## Replay

Use an initialized extracted build in an isolated directory under `run/world-pass/playtest-…/client` and matching compiled server data. These are requested rendered tests. The scripts use a separate temporary local account, private in-memory server, isolated preferences and a noninteractive window. The monitor waits for other Godot clients to exit. No desktop image is read.

```powershell
$package = 'run/world-pass/playtest-52339722939-1/client'
$env:RRO_DRIVE_ADDRESS = '151 Danneel Street'
node tools/three/benchmark-drive.mjs $package us-gulf-coast run/world-pass/drives/danneel
Remove-Item Env:RRO_DRIVE_ADDRESS
node tools/three/benchmark-drive.mjs $package jp-kanto run/world-pass/drives/tokyo
node tools/three/report-drive.mjs run/world-pass/drives
```

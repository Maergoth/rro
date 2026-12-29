# Multithreading plan

## Restaurant arrivals

### Current city route

The city keeps one restaurant active when a player crosses the street. Within 68 m of its entrance the other door must be within 24 m to take priority. A player inside keeps that room, and a nearby owned work site has its own priority. Out to 100 m, the comparison favors the active venue by up to 24 m. The city client accepts public activity within 127 m and the server checks 160 m at the surveyed door. A missed packet gets up to 20 seconds of grace. The server reads the active shift without starting a second simulation.

The incoming room has a separate suspended world during furnishing. Reversing course cancels it. The visible room and its collision change together when the new floor is ready. A live edit to the occupied floor still updates collision immediately. The client reconciles each changed roster once, then fits at most one new person per frame. It reuses neutral clothing meshes, unpainted templates and the bounded cache of plated meals and glasses across venues. Guest identities and rigs remain local to each room.

The first host used to load textures before the first diner claimed the worker's prepared images. The first plate separately decoded its finish maps. Both now use the same background image preparation, with texture uploads charged to the scene thread's frame allowance. A diagnostic headless run before that change spent 29.81 ms installing the first host and 21.89 ms on the first plate. Afterward a run measured 2.56 ms and 2.91 ms respectively. These are individual CPU samples. Headless Godot still requires main-thread glTF decoding, now split by panel from merging and uploading. The Vulkan client already decodes and merges on workers.

With the server built and `GODOT` set to the staged console executable, run these checks from the repository root.

- `node tools/three/check-city-access.mjs --dining` uses the city controller with traffic, a surveyed floor, controlled public rosters and delayed handoffs. The same diner and host remained at 64 m near a competing restaurant. In two runs one replacement was cancelled and the next took 34–36 slices, reusing 87 wardrobe entries. The returning 32 diners and host took 43 ticks with 3.43–4.70 ms peak actor work. Initial population peaked at 10.82–12.11 ms and a complete turnover at 9.34–13.27 ms. The test also checks a superseded roster and a diner arriving with no crew.
- `node tools/three/check-city-client.mjs --host` uses a local server to check the opposite pavement, admission, service and checkout. A separate `check-service-arrivals.gd` replay streamed 16 actors over 182 headless frames with 1.24 ms initial snapshot work and a 10.79 ms peak slice. All five server cases in `node --test tests/street-dining-room.test.mjs` passed.

Repeating the same route alongside the project suite gave a 13.65 ms peak on return in 4.4.1, of which 13.20 ms was headless glTF decoding. The 4.8 development engine returned in 44 ticks and peaked at 6.44 ms. These checks cover actor visibility flags and CPU work. Verify sightlines, actual frame times, shader compilation and a long trip back to a full restaurant in a rendered client before closing the playtest item.

### Packaged check after 44.1

The Windows Desktop pack built from `ca57653` also passed the city door and lot, lateral stairs, Tokyo frontage and skyline checks. Using the same pack and public roster, both dining runs kept the room at 64 m, cancelled a partial venue change, reused 85 clothing entries on the completed change and restored 32 diners plus the host in 49 ticks.

| Headless 4.4.1 run | Room preparation slices | Peak actor work on return | Largest decode on return |
| --- | ---: | ---: | ---: |
| Alongside the project tests | 42 | 24.518 ms | 24.326 ms |
| Repeated on its own | 34 | 8.730 ms | 8.653 ms |

The foreground cost varied substantially. In this driver `ArtImport.parse` reads files on the worker and defers decoding to the scene thread. Vulkan can decode on the worker. Neither sample predicts a rendered frame time. Check worker latency and final uploads separately when repeating this route in game.

### December 29 street and restaurant handoff

With the server built and the model library staged, run `node tools/three/check-city-dining-route.mjs` with `GODOT` set for headless checks. For an authorized render set `GODOT_VULKAN` and add `--rendered`. Each invocation builds its own surveyed Gulf Coast scene in memory, with isolated user data. The rendered route writes frames, summaries, window comparisons and PNGs under `run/world-pass/dining-route`. It uses the production client movement, pedestrian, traffic, staging and guest code with controlled public rosters. It does not connect to an actual shift.

These samples used Godot 4.4.1 Forward+ Vulkan on the RTX 5090, High at 3840 × 2160, native scale, no VSync, rim lighting, upscaling or frame generation, capped at 240 FPS. We saw up to 41 cars and eight pedestrians on the outward walk. Frame intervals include drawing but exclude PNG reads, settling and the route controller's movement calculation. The first process recorded a 562.14 ms interval when the first guest appeared, despite 3.7 ms of actor work. The subsequent viewport sample showed 517 ms of CPU rendering and 12 new pipelines appeared around the event. A pipeline count alone cannot identify the shader or isolate driver cache effects.

The street now submits the real plate shader once at district startup. Crew fit their uniforms in stages, interrupted fits retire their hidden rigs and the next room can reuse the supply catalogue. Wall panels are installed in slices with complete door cuts. The pedestrian worker handles the restaurant's 330 m sidewalk graph alongside local errands. The live room still chooses the aisle to the host and attaches carpool trips on the main thread. The two post-change checks recorded 7.01 and 12.85 ms for the first diner. The first host still took 29.58 and 32.09 ms.

The same 32 diners and host stayed loaded at Pelican Wharf along a collision-tested walk to the opposite pavement, then 64 m from the entrance, then back. Hiding just the diners changed 1,564 central pixels across the road and 123 at 64 m in the first comparison. All 123 were in the windows. The repeat registered 1,665 and 104. At 64 m the diners occupy only part of a small window. The final walk from pavement to 64 m measured 9.86 ms p99 and 15.58 ms worst. The walk back to the pavement measured 9.39 ms p99 and 18.60 ms worst. The first walk from door to pavement peaked at 52.80 ms.

The stress test moves the player about 1.78 km directly between Pelican Wharf and Cypress Quay. It cancels the first preparation after four frames, then completes both changes with 104 diners at Cypress and 32 on return. Peak values below are milliseconds. Both runs include the restaurant changes. The second also includes progressive terrain and housing relocation.

| Forced move | Street work before | Street work after | Whole frame before | Whole frame after |
| --- | ---: | ---: | ---: | ---: |
| Cancel and reverse | 261.50 | 6.78 | 300.87 | 25.60 |
| To Cypress Quay | 165.10 | 4.95 | 212.10 | 154.13 |
| Return to Pelican Wharf | 313.35 | 9.51 | 359.02 | 64.59 |

The final return admitted the original 32 diners and a host over 38 ticks. Actor work peaked at 2.15 ms. The worst whole frames were at room publication, with 33 and 22 new pipelines and 4.23 and 2.67 ms of measured service work. Preparing the cold bar well still cost 46.43 ms, a floor stage cost 43.25 ms and one guest dressing sample cost 41.02 ms. Investigate these separately from street relocation. Recheck a normal approach and two players in an installed live shift before declaring the pauses resolved.

### Room replacement and first draw

Repeated the same 4K Vulkan route in fresh profiles. Floor pages now decode on the worker queue shared with home entry. The bar reuses identical millwork and prepares bottle and ice surfaces during the existing serving pass at startup. A suspended room inherits the street's sample count and immutable shader programs. At handoff, the old room disappears and stops processing immediately. The district frees its contents in small groups on following frames with a 680 µs soft budget. The next room has its own occupants, collision and host. The cancellation test checks that the current people remain visible and that a retired room is eventually released.

| Isolated run | Worst frame to Cypress | Return | New pipelines on the two handoff frames |
| --- | ---: | ---: | --- |
| Initial progressive removal of distant streets, `vulkan-BeLvwH` | 154.13 ms | 64.59 ms | 33 and 22 |
| Worker floors and bar preparation, `vulkan-VCUann` | 381 ms | 80.78 ms | |
| Shared programs, `vulkan-LzGzf4` | 250.54 ms | 77.49 ms | 11 and 0 |
| Serving warmup and incremental room retirement, `vulkan-v6bcTa` | 34.62 ms | 28.46 ms | 7 and 1 |
| Incremental wall mounts, `vulkan-KkItoE` | 26.56 ms | 26.00 ms | 7 and 0 |
| Tyre contact reuse and static service fittings, `vulkan-2Cxy8F` | 27.33 ms | 28.56 ms | 7 and 0 |
| Ice cabinet and cooler parts, `vulkan-eUB2hw` | 23.41 ms | 26.24 ms | 11 and 0 |
| Separate room setup, `vulkan-Tl6zWp` with concurrent route checks | 28.58 ms | 34.94 ms | 11 and 0 |
| Background counter geometry and staged racks, `vulkan-Ae7xGg` | 27.35 ms | 28.90 ms | 11 and 0 |
| Private wall plan and shared ice geometry, `vulkan-bN9UWJ` | 28.79 ms | 26.54 ms | 11 and 0 |

In `vulkan-v6bcTa` the Cypress publication frame spent 21.79 ms before the draw callback and 11.91 ms drawing. The previous run spent 30.04 and 220.28 ms respectively. Callback timings include CPU and driver work. Return publication took 17.69 ms. The bar well reached 9.09 ms. Moving pictures, shelves and sconces to a queue with a deadline reduced peak fitting work from 19.92 to 7.34 ms on the following run.

| Native 4K High walk | Out FPS / 1% low | Back FPS / 1% low | Pixels changed by hiding guests across the street / at 64 m |
| --- | ---: | ---: | ---: |
| `vulkan-v6bcTa` | 156 / 83 | 154 / 85 | 1,577 / 119 |
| `vulkan-KkItoE` | 159 / 88 | 165 / 104 | 1,494 / 110 |
| `vulkan-2Cxy8F` | 171 / 115 | 175 / 117 | 1,534 / 87 |
| `vulkan-eUB2hw` | 172 / 113 | 178 / 123 | 1,571 / 112 |
| `vulkan-Tl6zWp` with concurrent route checks | 155 / 93 | 156 / 98 | 1,433 / 109 |
| `vulkan-Ae7xGg` with other game checks paused | 166 / 115 | 165 / 109 | 1,511 / 103 |
| `vulkan-bN9UWJ` | 172 / 116 | 175 / 117 | 1,486 / 120 |

One run used up to 41 traffic cars and 10 walkers. Across 5,369 outbound and return walking frames, the average frame took 5.77 ms. The slowest 54 averaged 8.61 ms. The GPU readings were similar at 2.00 and 2.01 ms. Time before draw averaged 0.86 and 2.88 ms, including 0.65 and 1.08 ms for peers, walkers and traffic and 0.05 and 0.88 ms for streaming. The previous run measured 0.91 and 1.53 ms for peers, walkers and traffic. Captures and each forced restaurant move are separate from those walking frames.

The 4.17 ms target remains open. A cold initial crowd frame took 50.21 ms. The forced jumps still took 27–29 ms with fresh profiles. The preparation slice starting at a banquette cost 14.07 ms and the one starting at a register on return took 10.80 ms. A slice may contain several objects. Reusing the fixed POS enclosure, display and wall fittings preserves the room-specific paint, lights, clocks and handles. The cancellation and re-entry test checks the mesh identities and both finishes. These timings do not isolate the benefit of an individual change.

### December 29 two-player service

Use `GODOT` for the standard engine and `GODOT_RTX` for the NVIDIA engine with `node tools/three/check-bar-pair.mjs` after building the server and staging client assets. Both clients default to headless. With permission, `--rendered` captures both viewpoints below `run/world-pass/bar-pair` in fresh offscreen profiles. The clients share only a temporary loopback restaurant, an in-memory database and the normal realtime connection. The test controls prep time, seating, the completed greeting and each employee's position. Pours use elapsed time. Inputs are service commands and the camera follows scripted points.

The standard 4.4.1 High and NVIDIA 4.8.dev Ultra RT engines ran the development checkout at 1600 × 900 on the RTX 5090. In `vulkan-dYv0D2`, both showed a Berry cooler on the bartender's right hand, then only at stool two before and after ringing it in for 600 cents. A manager ordered peach tea for stool one. Both clients showed the receipt clear of the soda gun, then two different glasses at the correct places. The second sale added 350 cents. The first captures exposed the bartender's remote hands under the mat. The revised one-hand pose clears the well through the walking cycle. The rig has a fixed finger pose.

At noon and 21:30, the views through the kitchen pass kept ambient energy at 0.32 and the same tint across all 61 camera positions per crossing, with RT masks 0 and 5. Endpoints show the same dining room and fixtures from each side. Separate headless checks covered the floor HUD, names, restroom supply interactions, host map selection and block control at 800 × 450 and 3840 × 2160. ID portraits and labels follow the visited seat, including the second player at a shared table. Other checks covered bottle and fountain stream routing, ice, shaker, disposal, matching tableside deliveries, 16 joined seats and interrupted handoffs. The targeted server run passed 151 bar, bartender and host tests.

#### Workstation, guest reply and meal

`node tools/three/check-bar-pair.mjs --workstation` also drives the bartender's actual panel. The first short measure goes into the sink. The replacement takes a scoop of ice, measured rum, pineapple and grenadine, four shaker strokes and a cherry. The bartender drags the finished glass to the hand, refuses a mismatched ID and accepts the second card with the matching portrait. The server accepts the handoff to stool two before ringing it in once for $12. The other stool gets the manager's $3.50 peach tea.

In the approved `--rendered` run `vulkan-bvMaTR`, the late diner at stool two asked the manager where their food was. Replies are private to the employee checking the table. The fixture supplies the late kitchen task and finishes prep. The manager then takes a large tray, loads the order at the pass and serves the plate over the normal service connection. Both views showed the sandwich only at stool two with both drinks still present. The NVIDIA engine logged `OpTypeRayQueryKHR is not supported yet.` once. A requested RT mask and an attached effect alone cannot confirm ray query execution.

The final headless run `headless-eQEYEP` checked the bottle gauge and the sound triggered by right-click and stopped by release. `check-bar-printer.gd` independently checked the same inputs, live millilitre display and soda stream on two gun models. The bottle and soda use distinct 5.5-second effects. The old bottle was 6.9 dB louder. Reducing its gain from 0.35 to 0.16 brought the first five seconds to −34.73 and −34.87 dBFS RMS respectively, measured in `check-restaurant-sound.gd` using decoded samples at 100% effects with no ducking.

The headless host, crew HUD and garage checks passed at 800 × 450 and 3840 × 2160. Garage checks used a compact district fixture and covered owner access, visitor restrictions, vehicle movement, changed doors and saved parking. The server suites passed 140 bar, host, sanitation and crew tests plus 16 meal and check-in tests. After restart, paid cleaning and next-shift prep the restroom retained 5 paper, 4 towels and 4 soap uses with 66% cleanliness. Restroom and supply jobs went to the host-busser.

These paired runs used development client files, silent audio, scripted employee positions and an isolated loopback server. Repeat after an in-place update with two installed clients. Check the full walk, listen to both sounds and operate the tools by hand.

#### Moving reflections under Vulkan

Run `node tools/three/check-bar-pair.mjs --reflections` with both engine paths as above. With permission, add `--rendered`. This includes the workstation sale and meal. Both clients animate the seated pair and staff for 61 frames of camera travel through the open kitchen pass at noon and 21:30. They also look into the loose ice from both sides of the well and carry the confirmed drink and loaded tray through three positions each. Each process uses its own temporary profile.

The NVIDIA engine logs `OpTypeRayQueryKHR is not supported yet.` even when the hardware pass affects the image. To check the result, the test holds each pose, hides and restores the item to locate stable visible pixels in a 340 × 320 crop, then disables reflection rays alone on the render thread. A pixel counts when the summed RGB difference exceeds six 8-bit values. This is a visual regression check. Frame timings during capture include repeated readback.

In the separate `check-hardware-rt.gd` fixture, the lighting, reflection and combined modes changed 111,883, 181,934 and 187,318 pixels relative to the untraced frame. With 4× MSAA, turning off only reflection rays changed 170,116 pixels after resize. Captures are under `run/world-pass/check-hardware-rt-NY8fTn`. Moving the pass before transparency lost the entire reflection contribution on a held glass after MSAA resolve, even with successful dispatches. The test now checks the pixels. The pass stays after transparency.

The bar shader stores sRGB pigment and packs the finish separately in UV. The hardware path now reads both, keeps movable transparent shapes out of the static blockers and preserves the curved normals on very smooth glass. A bright line through the back row of ice in `vulkan-Aq0ARM` came from lighting the opaque rim behind the clear chips. A frosted insert now separates that surface from the polished lip. The chips remain translucent, with direct highlights that travel when viewed from the other side.

In `run/world-pass/bar-pair/vulkan-8IAlGg`, standard High and NVIDIA Ultra RT both kept ambient fill at 0.32 and its tint stable at every step. The view from the kitchen retained the people, furnishings and evening lights. Between successive poses at least 58,515 sampled glass pixels and 49,075 plate pixels changed in each mode, including direct lighting. At a fixed pose the reflection rays alone changed 52,144–59,622 pixels on the drink and 20,833–21,470 on the plate. The ice crop lost the false streak. Zero pixels there changed with reflection rays alone because the transparent chips do not supply the normal and depth buffers. This covered development data on both 44.1 engines. An installed-client repeat remains open.

#### Restaging the vanity mirrors

In a separate NVIDIA hardware test, `check-mirrors.gd` captured the single sink and occlusion checks, then reported Vulkan device loss (`VkResult -4`) while switching to a two-sink layout after hiding and showing the room. See `run/world-pass/check-mirrors-X9GZq4/app.log`. The failure occurred before the paired reflection image was saved. The log does not establish a cause.

Showing a room and replacing its geometry could queue two acceleration structure builds before a draw. `room_rt.gd` now submits the latest room, door and person geometry together immediately before drawing. An empty group clears its previous geometry. Stopping the effect cancels queued work. In `check-rt-scene.gd`, a recorder saw a single submission across three updates, with 2,782 final room triangles, 36 door triangles and no people. Stopping before the next draw sent nothing. The headless mirror lifecycle, kitchen lighting, bar well and two-client reflection route (`headless-YiPmDS`) also passed. The earlier GPU evidence predates this scheduling change. An isolated hardware repeat of the mirror transition and the paired bar route is still required.

#### Mirror replacement and resource lifetime

The earlier NVIDIA log ends with a failed fence wait, blit and UI breadcrumbs, and no usable device fault report. A second issue surfaced in a CPU recording of the same one-sink → two-sink → one-sink change. The recorder counted four releases of geometry still referenced by the previous scene acceleration structure. When a group's triangle count changes, `rt_pass.gd` now retires the old scene structure before releasing that group's geometry and vertex data. It creates the replacement after all groups are ready. A door pose with the same triangle count still reuses both structures.

Run `<client>/rtx-engine/godot.windows.editor.x86_64.exe --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-rt-lifetime.gd` using the extracted NVIDIA editor. The check requires an absent rendering device. It uses real restaurant meshes, instance descriptors and update logic with a recording device in place of GPU calls. Room and door counts went from 534 and 24 triangles to 742 and 72, then back. The run also added and removed a person, checked ten upload ranges and eight scene builds with four parent allocations, and finished with zero premature releases or live handles. This establishes resource order on the CPU. It does not establish the driver failure's cause or test GPU execution. Keep the hardware transition pending for an idle test machine.

#### Host service across shifts

`node tools/three/check-service-update.mjs <unpacked-Windows-client> <matching-built-server>` expects the release file index beside the extracted client folder. Run after building the development server and staging its client assets. With rendered testing authorized, append `--rendered` to capture each host map, face label and soap pump in Vulkan. Both resolutions use separate temporary standard-engine installations and Windows profiles. The host uses the same local account on each in sequence. The two profiles write distinct identity markers in their own Godot user data.

The 44.1 server saves a detached garage on a player deed, selects a wagon and opens a restaurant. The first shift closes after 16 restroom visits and an extra sink use. The test shuts down the API and reloads the same SQLite file with the development server. Each install runs the Windows file index comparison, ZIP range verification, in-place patch, pointer switch and confirmation against a local standard-engine candidate. The old engine and imported assets stay in place. Current client scripts and Tokyo assets come from the development tree. The second shift uses a new guest party. Both clients must enter and leave the saved bay, see the selected wagon through the garage API, block and reopen the same table, and identify a coworker by the duty roster. The updated clients must also identify the seated diner by their individual name.

The check uses scripted positions and a file-backed package source. The garage walk uses the server's persisted owner plan in the client district. It does not drive a car. This leaves the published launcher, download service and independent network connections for the next deployed test.

The headless check at 800 × 450 and 3840 × 2160 used the 44.1 client and server revision `58b7ea5`. Both profiles showed “Customer” on 44.1. In the second shift both showed “Sam Gómez” for the seated diner, matched “Bea Khan” to the crew roster and retained 8 paper, 7 towel and 7 soap uses of 24 at 66% cleanliness. The 4K host received confirmation of the new restocking task. Process logs are in `run/world-pass/service-update-y2L6PM`. Earlier four-script guest name comparison captures remain in `run/world-pass/service-update-zpnLYV`.

The first complete Vulkan run in `run/world-pass/service-update-2Oxirb` confirmed the upgrade and all four interactions at both sizes. Its crew captures also showed “Karim Rossi” through a stack of trays at the kitchen pass. The original sight check only tested individual meshes. The nested trays use a MultiMesh. The client now derives a round occluder from the three local tray positions and their mesh bounds when building the shelf. Aim checks use this shape without reading transforms back from the GPU. The name caption follows the HUD zoom and at default zoom uses 16 px on the small canvas and 32 px at 4K. The headless HUD check covers both sizes of tray, a blocked face, visible faces beside and above the stack, and caption sizing at both resolutions.

The final Vulkan run in `run/world-pass/service-update-qVTCxD` contains 16 captures and four logs. Each local installer applied 206 file changes from the same development candidate. Both updated clients identified Lea Silva beside the tray stack and Sam Gómez at the table, with the larger caption in the 4K capture. The host reopened T8 in each process. Both profiles retained the saved bay, selected wagon, supplies and 66% cleanliness across the server restart. The updated 4K host also received confirmation of the restock task. Windows client and server patch rollback checks passed with `node --test tests/update-patch.test.mjs`.

### Packaged DLSS restart

With permission to render and the profiling room staged in `run/models/profile-lamps/scene.json`, use `node tools/three/check-dlss-restart.mjs --rendered <unpacked-Windows-client>`. The script copies the shipped NVIDIA project into a new folder. Two separate processes use one isolated display profile. No game account or running installation is needed.

The Windows 44.1 package (`playtest-52363936005-1`) passed on the RTX 5090 with Vulkan and Streamline. The first process used the Display arrows to switch to Balanced, verified the saved value, set a 30 FPS cap and switched back to Quality. The second loaded the saved preferences on startup. In both processes the actual restaurant camera reported DLSS at two-thirds scale with MSAA off. The menu showed DLSS Quality, 1280 × 720 internal and 1920 × 1080 output, FSR and frame generation off, and the test cap intact. The captures are under `run/world-pass/dlss-restart-vd0W5y`. This checks settings persistence, separate from city frame timings.

### Earlier district route

In the earlier district client, one venue became eligible within 76 m of the nearest wall and stayed resident to 100 m. The street client reported the venue within 127 m of its pin and the server checked 128 m.

Outfit preparation can happen on workers. The scene tree and final rig installation stay on the main thread. The shared street budget admits at most one new person per frame, even when an entire party changes in one update. The live service floor also spreads new NPC arrivals across frames. Headless Godot must decode some meshes synchronously. Headless timings cannot establish rendered frame times or GPU savings.

The original `check-commute-live.mjs --walk-in` fixture waits for the old district controller and times out on the current city route. Use the two city checks above. The independent server check in `tests/street-dining-room.test.mjs` compares a joined table with four plates, drinks on seats one and three, and nearby parking from both sides of the glass. The street observer never receives a private party or character ID.

### Working tree observations

| Isolated headless check | Result | Limit |
| --- | --- | --- |
| `check-service-arrivals.gd` with `-- baseline` and `-- trace` | Installing 16 NPCs synchronously took about 344 ms. Deferring the missing people brought initial cast work down to about 1 ms. The later peak was 19 ms on one run. | This moves work into subsequent frames. An unprepared drink mesh or synchronous dummy-driver import can still be expensive. |
| `check-commute-live.mjs --walk-in` | Two groups of 32 arrived in 64 frames. The roster stayed intact out to 64 m. After a 117 m excursion released the floor, the street reported all 16 people again, at most one added per frame. | On the return, 220 uncapped headless frames included waiting on the local server. Those frames cannot be converted into gameplay seconds. |
| `check-property-walk.gd -- --profile` apartment block, 30 warm builds | At a 1,333 μs allowance the 95th percentile per call fell from 4.44 ms to 1.04 ms. Median total work rose from 4.19 to 4.43 ms per block, over a median 5.5 calls. | The split is for approaching blocks. Nearby collision and immediate entrances still take priority. The far silhouette stays until publication. |

For a rendered session, measure cold arrival, walking away and back within the band, and approaching after eviction as separate samples. Record the largest frame, 1% lows, frame-time distribution and GPU work on each preset. Keep traffic, room occupancy, route and camera constant. Verify both players' views and time captures separately from play on the same GPU.

### Prepared home entry

A household can prepare clothing assets while the authorized door opens. The client installs one template per frame and cancels work when the visitor leaves. An unchanged room retains collision and furniture on return. Temporary people and blockers are cleared. The home controls are styled before attaching them to the scene.

In headless commute samples, activation went from 39.3 ms to 20.5 ms in the townhouse and 95.5 ms to 17.7 ms in the family home. A separate full trip recorded 28.6 and 17.0 ms respectively. These are individual CPU samples. There is still more work at entry than fits in a frame at 240 FPS. The separate `check-home-staging.gd` test verifies interrupted visits, early admission, stale data, reuse, walls and shadow maps. A 1,000-piece fixture took 45 staging calls and 0.93 ms for the handoff itself. It excludes the rest of entry, including the HUD. Retest on the rendered route before judging smoothness.

## Earlier server measurements

Plan from December 18, 2026. Updated December 20 after the [server trials](DEC20-SOAK.md) and [street measurements](#street-loading-on-december-20).

**Shipped in the December 20 playtest.** Movement can settle four times a second between world ticks. The host reuses static movement geometry and frequently prepared SQL. The client can prepare a returning driver's outfit alongside the district job. The world, payments and NPC simulation still run under one authority. Peak loop delay reached 60.29 ms in the final mixed-room trial, above the 40 ms target.

**Benchmark only.** The [worker trial](DEC20-SOAK.md#worker-trial) compared synchronous encoding, asynchronous gzip, one to eight encoding workers and one to four workers with fixed room assignments. Each worker processed views already captured by the host. It did not run a full service or own a writable database. No worker pool is enabled for normal play.

## Goals and baseline

- Keep the dedicated host responsive below the 40 ms event loop stall target during normal service, reconnects and simultaneous activity in multiple restaurants. Retain the authoritative 1 Hz world clock, 50 ms action windows and 150 ms grace period.
- Use the laptop's eight fast cores and sixteen efficiency cores for independent work. A single restaurant must preserve ordering for contested resources, inventory, checks, tips and payments.
- Preserve the same server executable, database format and client protocol through the first stages. Use bounded queues and make the multithreaded mode switchable for comparisons and recovery.
- The [December 17 benchmark](ROOM-CAPACITY.md#final-comparison) reached 25–27 ms event loop p99 and a worst pause of 38.17 ms with 300 synthetic connections. The mixed test exercised ten restaurants, 391 simulated diners and 100 players in different activities. Independent human diners at every seat and sustained real Internet traffic remain untested.

## Server today

`index.ts` creates one SQLite connection, one `LiveService` and the HTTP/WebSocket gateway. `LiveService.advanceTick` processes all live shifts in one JavaScript event loop. Socket handlers and `resolveFrame` validate and commit commands on that same loop. Room publication now yields between snapshot preparation and groups of recipients, but that work still runs serially. `snapshotBytes` and `StaffPackets` encode and compress packets synchronously. NPCs, movement, admission, view preparation, calendar, stores and regional arrivals also run on the same host thread. See [live-service.ts](../../apps/server/src/live-service.ts), [realtime.ts](../../apps/server/src/realtime.ts), [staff-packets.ts](../../apps/server/src/staff-packets.ts) and [room-delivery.ts](../../apps/server/src/room-delivery.ts).

SQLite uses WAL and synchronous SQL operations. Independent connections can read alongside writes, but writes are serialized by the database. A five-second busy timeout is particularly dangerous if competing writes block a simulation or gateway thread. Multiple copies of `LiveService` pointed at one database would also independently run global arrivals, settlements and other scheduled work. See [SQLite WAL](https://www.sqlite.org/wal.html).

## Proposed architecture

```mermaid
flowchart TD
    C[Game clients] <--> G[HTTP and WebSocket gateway]
    G <--> Q[Command router]
    Q <--> S1[Simulation worker: shifts A and B]
    Q <--> S2[Simulation worker: shifts C and D]
    Q <--> S3[Simulation worker: busy shift E]
    Q <--> W[World coordinator: calendar and regional arrivals]
    S1 --> P[Snapshot encoding and compression pool]
    S2 --> P
    S3 --> P
    P --> G
    S1 <--> D[Authoritative transaction service]
    S2 <--> D
    S3 <--> D
    W <--> D
    D <--> DB[(Local SQLite WAL)]
```

Workers own complete shifts. A worker can handle several small restaurants while a busy flagship can receive its own worker. This keeps the work at a scale that respects the existing room simulation. A single gateway owns connections, authenticated session routing and per-socket packet order. A world coordinator owns the calendar, store changes, inactive venue logic and regional arrival allocation. Housing and travel can eventually follow the same region or property ownership model when profiling justifies the work.

The diagram is a long-term boundary. The current `LiveService` directly reaches into the shared database, so getting there requires first separating narrowly scoped room logic from global logic and transactional mutations. The first stages do not require a new database or splitting authoritative simulation state.

## Implementation order

| Stage | Approach | Expected benefit | Risk and acceptance condition |
| --- | --- | --- | --- |
| 1 | Move large packet compression off the event loop using async zlib. Compare a small persistent `worker_threads` pool for JSON encoding and compression together. | Improved event loop responsiveness, particularly in crowded rooms. | Copying objects can erase the gain. Preserve staff packet sharing, paired diner frames, action receipts and client backpressure. Keep the faster approach. |
| 2 | Extract pure, expensive computations such as path searches, sight-line selection, district generation and static layout derivation. Use room revisions and immutable inputs. | Makes expensive bursts independent of network processing and other rooms. | Revalidate revisions and occupancy before applying results. Measure serialization, queue and worker wait. Retain synchronous fast paths for tiny jobs. |
| 3 | Separate global simulation from live shift processing. Introduce a room router and a single authoritative owner for each active shift. Start with one worker and test parity. | Creates the boundary for running multiple restaurants simultaneously. | Keep a single global scheduler and preserve action order, retries, NPC decisions and existing migrations. |
| 4 | Run two to four persistent room workers with cost-based assignment and a central transaction boundary. | Multiple busy restaurants can use multiple CPU cores. | SQLite write contention and round-trip latency may dominate. Benchmark batching and short transactions. Avoid synchronous worker-to-writer round trips around individual SQL statements. |
| 5 | Scale to more room workers, then consider separate server processes or hosted nodes if there is measured demand. | Isolates failure and permits horizontal scaling. | Requires durable session routing, ownership handoff, payment recovery and a database architecture appropriate to multiple hosts. |

### First prototype: outbound packet work

Use the existing [crowded-room fixture](ROOM-CAPACITY.md#reproduce) and record each contribution from `staffJson`, `staffGzip`, `packetJson`, `compress`, `view`, `dinerView` and `send`. Existing staff packet prefix reuse is already valuable. Keep it when moving the encoding work across a thread boundary. Try async compression before adding a new worker pool. `node:worker_threads` is useful for CPU-bound JavaScript, including encoding and pure computation. See [Node.js worker threads](https://nodejs.org/api/worker_threads.html).

Give a worker an already-authorized immutable projection, its room generation, tick and recipient binding. Return compressed buffers with those identifiers. The gateway revalidates subscription and session before sending. Never transmit either half of a public/private diner update without its matching half. Only replace queued snapshots as a unit. Keep replies, settlements and closure notifications on a separate reliable path. Use a bounded queue, at most one active encoding generation per room when feasible, and an explicit fallback if a worker fails. Transferring a dedicated ArrayBuffer can avoid a copy where the sender no longer needs it. Compare both JSON cloning and buffer conversion time before optimizing further.

### Room ownership and persistence

- Assign one owner to each shift, with an epoch or generation. Route all commands, joins, leaves, NPC work and timer processing to that owner. Do not migrate an active shift opportunistically while actions are settling. Inactive spaces can be assigned on the next activation.
- The gateway timestamps and orders incoming input according to the existing fairness rules. The owner applies accepted commands in that order, revalidates task ownership, and returns the existing idempotent receipt. A worker crash invalidates the epoch. Restore the shift from durable state before accepting further commands. Reject or retry unsettled inputs through the existing command IDs.
- Separate wallet, tips, payments, stock, payroll and cross-venue transfers into coarse transaction operations. Commit each authoritative change with its durable receipt before acknowledging success. The transaction service keeps SQLite writes ordered and short. As a transitional alternative, workers can compute proposals from bounded reads and the existing owner can validate and apply them. Measure before deciding how much state to keep in each room worker.
- Keep static content immutable and cache it per worker. Keep live geometry, occupancy, work timers and paths owned by the room. Scope every task to a shift ID and revision. Avoid sharing mutable dictionaries or a SQLite connection between workers.
- Region demand, job mobility and world economy remain coordinated globally. Housing and outdoor spaces remain inactive when empty. The router must prevent a character occupying two spaces or transferring funds twice. Test the transition between restaurant, street and home with a disconnect at each handoff.

### Worker budget for laptops and servers

Start with two encoding or computation workers, then compare four and eight. For the room model, start with two to four room workers plus the gateway and transaction service, with limited background work. Windows can schedule across the performance and efficiency cores. CPU affinity is a benchmarkable tuning option after the portable implementation works. Avoid starting one worker per player or restaurant. Compare the 275HX laptop under sustained plugged-in cooling against the 9800X3D baseline. Measure event loop delay per owner and the gateway, each core's CPU load, queue age, database wait and transaction bytes. A flat multiplier from the number of cores would overstate what the existing simulation can sustain.

## Client multithreading audit

Godot and native graphics components already perform work across threads, and the game explicitly uses background tasks in several places. The game scripts themselves are only partially parallelized.

| Work | Current implementation | Candidate improvement |
| --- | --- | --- |
| Network decoding | `realtime_client.gd` sends compressed packets and packets of at least 32 KiB to one background decoder. It preserves TCP ordering and retires large dictionaries off-thread. | Measure decoder queue age. Handle priority receipts without violating snapshot generation order. Keep small uncompressed packets on the inexpensive path. |
| Character assets | `guest_meshes.gd` loads/parses guest and commuter clothing using `WorkerThreadPool`. Outfit template creation and scene attachment run on the main thread. | Warm predictable variants during loading and prep. Separate pure mesh preparation from GPU and scene attachment. Budget the remaining main-thread work across frames. |
| Street and dealer | `street_preparation.gd` partitions nearby lots, builds the road mask, selects vehicle trim, parses the glTF and samples paint in a worker. A second job prepares a returning driver’s outfit. Traffic and dealer cars load as needed. | Measure queue, worker, pickup and attachment costs separately. Keep viewport creation, GPU uploads, wardrobe installation and cockpit assembly on the scene thread. |
| NPC motion | `iso_room.gd` updates guest and staff animation, individual transforms and nearby effects in `_process`. | Benchmark batched animation pose calculations using immutable actor inputs and result arrays. Keep scene mutations and GPU uploads on the owning thread. Preserve nearby 60 Hz animation. |
| Rendering and reflections | Godot renders through its rendering server. `room_rt.gd` prepares scene data for hardware lighting and reflections. | Count draw calls, GPU time, driver stalls and scene preparation independently. Batch static geometry by spatial region and cache unchanged acceleration data. Test renderer threading only as an isolated experiment. |
| Diagnostics | `frame_hitches.gd` batches background log writes with a single outstanding job. | Retain it and include time spent waiting for worker results in future reports. |

The project does not explicitly enable the separate rendering-thread model or configure physics threading. Turning the rendering option on globally needs compatibility and performance testing, on both the standard and NVIDIA Vulkan builds. Godot 4.4 documents limitations on manipulating the active scene tree and shared resources from background workers. Keep workers focused on independent data and apply validated outputs at safe frame boundaries. See [Godot 4.4 thread safety](https://docs.godotengine.org/en/4.4/tutorials/performance/thread_safe_apis.html) and [WorkerThreadPool](https://docs.godotengine.org/en/4.4/classes/class_workerthreadpool.html).

The earlier wardrobe pass reduced spawning three guests from 219.6 ms cold to 2.1 ms with prepared templates. The cold path still has individual main-thread preparation steps of up to 12.6 ms. Large room snapshot decoding previously measured 12.78 ms median and application 3.93 ms median. The December 17 update already moves large decodes off-thread. Use these [client diagnostics](DIAGNOSTICS.md) as historical baselines, then compare the same workload on the current build. Draw calls and GPU shading can still limit frame rate even after better CPU parallelism.

### Street loading on December 20

Build the server and run `node tools/three/check-commute-live.mjs --profile-street` with `GODOT` set to the console binary. The headless test starts an isolated server, loads nine local chunks, measures a driver reconnect and a home arrival in fresh client processes, then interrupts two partial loads. Use `--neighbors` to add two furnished homes and a fixed 17:00 traffic sample. The worker owns a single street payload. Exiting joins the job and discards any unpublished district. Home previews render once and stop until the player walks outside.

Three fresh headless runs of the 17-address district used a 3840 × 2160 layout. The table gives medians in milliseconds. The staged loader spreads work over extra frames, trading a longer wait under the loading screen for a smaller worst frame. These CPU timings include scheduling and frame pacing. They cannot establish GPU throughput.

| Entry | Previous max frame | Staged max frame | Previous wall time | Staged wall time |
| --- | ---: | ---: | ---: | ---: |
| Rejoin in car | 67.04 | 9.07 | 59.22 | 101.75 |
| Home frontage | 21.18 | 7.89 | 18.70 | 29.72 |

In an authorized rendered check on the RTX 5090, the 19-address fixture ran at 3840 × 2160, Vulkan, Ultra RT, 2× MSAA, DLSS and a 240 fps cap. The first staged run reached 55.59 ms in driver setup and a 73.89 ms peak frame. The next build started the outfit alongside the street and read the vehicle’s paint from the private import arrays before GPU upload. Driver setup peaked at 5.55 ms and the longest rejoin frame took 24.85 ms. The 220-frame traffic sample after rejoining measured 5.99 ms at p99 and 16.32 ms maximum. Each build had one rendered run. GPU cache state and concurrent system activity can affect the difference.

The [street fixture](../../tools/three/check-street-loading.gd) measured the following stages separately. The hidden preview drew the parked street at 160 × 90 and returned to a 2 × 2 idle viewport inside a 4K window. From the front door onward the visible street used the full 3840 × 2160 viewport.

| Stage | First run peak frame, ms | Revised peak frame, ms | New pipelines in revised run |
| --- | ---: | ---: | ---: |
| Hidden home preview | 17.89 | 18.76 | 53 |
| Front door, 12 frames | 9.77 | 6.81 | 0 |
| Boarding, 16 frames | 7.96 | 7.30 | 29 |
| Traffic after boarding, 220 frames | 9.00 | 8.17 | 4 |
| Rejoin in car | 73.89 | 24.85 | 39 |
| Traffic after rejoining, 220 frames | 21.29 | 16.32 | 49 |

Those pipeline counts cover entire stages. A [separate material sweep](#first-use-of-outdoor-materials) follows below. The live Internet test and a separate laptop comparison remain outside this sample.

The [passenger timing test](../../tools/three/check-ride-timing.gd) replays the same drive at 60 fps. At the 105 ms update interval, buffering reduced average frame-to-frame speed variation from 0.106 to 0.070 m/s and the worst step under simulated loss from 0.397 to 0.275 m. An 80 ms interval reached 0.405 m in that loss fixture and raised combined JSON traffic from 4,964 to 6,468 bytes/s per car without loss. These estimates exclude HTTP and TLS. Keep the 105 ms interval and validate real network behavior before increasing traffic.

## First use of outdoor materials

The December 20 [rendered sweep](../../tools/three/check-street-materials.gd) used a temporary Mid-Atlantic neighborhood at 17:00 with 19 addresses, 49 loaded blocks, three home frontages, 12 passing cars and 14 walkers. One neighbor shared a furnished view and one kept it private. The RTX 5090 ran Vulkan at 3840 × 2160 with the Ultra RT profile, 2× MSAA, DLSS mode 1 and a 240 fps cap. No active player account or saved world took part.

The [timing rows](STREET-MATERIALS.csv) cover 950 geometry surfaces grouped into 195 combinations of scene area, material, named finish and mesh layout. The test paused street motion, kept the original geometry and skins, and submitted one representative per group to a dedicated camera layer. For a garment with several finishes, each pass applied just the selected finish across that garment. The test checked that each group produced draw calls above the empty scene. It measured four consecutive frame intervals in microseconds and flagged any interval of at least 16,667 µs.

An initial combined viewport and sky draw took 28.34 ms. In the separate control run, a clear-only 4K target peaked at 12.95 ms and adding the sky peaked at 4.72 ms. The slowest material was the doorstep newspaper at 5.16 ms. **No isolated group crossed 16.67 ms.** Shared pipelines can be ready by the time a second finish appears. Counts include asynchronous specializations and cannot assign compiler time to a particular shader. These measurements cover the materials in this occupied scene, including one cabin design. A fresh process can still reuse driver caches.

### Street entry after warmup

The client now draws the actual driver, dashboard, mirror panes and headlight pass once at 160 × 90 before boarding at home or completing a rejoin. The rear camera stays idle until boarding. At home the client also prepares one static exterior block while the player is inside. It reuses that block only if the saved layout and neighboring lots still match at departure. [Home checks](../../tools/three/check-home-facade.gd) cover reuse and an interrupted load with changed windows.

The front door scripts took 18.59 ms before caching and 11.26 ms afterward. Replacing the block fell from 7.64 to 0.41 ms. Restoring the 4K target still cost 7.81 ms. These wall-clock script times precede the first visible frame sample.

| Final normal-entry run | Frame p99, ms | Peak frame, ms | New pipelines |
| --- | ---: | ---: | ---: |
| Hidden home preparation | — | 22.68 | 72 |
| Front door, 12 frames | 5.07 | 6.26 | 0 |
| Boarding, 16 frames | 4.82 | 5.72 | 14 |
| Traffic after boarding, 220 frames | 4.18 | 7.31 | 4 |
| Rejoin setup | — | 18.69 | 64 |
| Traffic after rejoining, 220 frames | 5.45 | 7.36 | 24 |

Both setup samples still exceeded a 60 Hz frame budget. The active samples stayed below it. Comparing one run of each build cannot separate cache effects from implementation changes. Home and rejoin run in their own processes without the diagnostic camera layer.

To reproduce, build the server and run `node tools/three/check-commute-live.mjs --profile-street --neighbors` with `GODOT` set to the test executable. Add `--materials` for a separate inventory in `street-materials.json` under `RRO_COMMUTE_CAPTURE_DIR` (default `run/commute-live`). The default headless pass validates the scene only. For specifically authorized graphics checks, stage the Vulkan client, use its matching engine, place a copy of the display settings in the isolated profile, and add `--rendered --settings` to each command. Input is disabled and the HTTP fixture uses an in-memory database on loopback.

## How to validate progress

1. Reproduce the previous 300-connection run, 100-player mixed-room fixture and a paced 256-seat full service. Run each on both hosts, with the game client separate from the server. Establish a current baseline before changing code.
2. Test one, two, four and eight worker configurations. Add a workload with several busy flagships and a realistic mix of staff, diners, households and travel. Record p50, p95, p99 and worst stalls, effective tick timing, receipt latency, frame age, throughput, CPU per thread, memory, serialization and queue wait. Target 40 ms maximum server stalls across repeated runs while maintaining current responsiveness. Record isolated misses honestly.
3. Exercise a long service with overlapping payments, repeated commands, failed and slow readers, simultaneous reconnects, worker crashes, cancellation, and shift shutdown. Compare ledger contents, tips, stock and guest privacy between single-threaded and multithreaded runs. Verify no stale public/private frame pairs or duplicated charges.
4. Profile the client at stable graphics settings on the 5090 and laptop 5070 Ti, with a separate server. Compare 256 guests, a busy street, a cold entry and a crowded live shift. Keep nearby NPC pose cadence at 60 Hz or the selected cap. Automated game checks remain headless. Use approved rendered tests or existing captures for visual and GPU evaluation.
5. Keep the legacy execution mode until the multithreaded mode repeatedly improves tail latency and keeps state consistent. Proceed to host or database sharding only after the single-host worker model is measured.

## Continuous restaurant walk

Run `node tools/three/check-city-dining-route.mjs --walk-through` with the staged headless client. The ordinary check still stresses an immediate relocation. The optional route follows the city's pedestrian graph from Pelican Wharf to Cypress Quay and back. It uses a fixed 50 ms simulation step, six movement substeps, terrain collision, passing traffic, street walkers, the restaurant proximity check and staged preparation. The test supplies local front-room responses and controlled rosters. It records positions, active venue and work times in `frames.json`. These accelerated checks cannot establish gameplay FPS or network latency.

The entrances are 1,782 m apart. The connected sidewalk route measured 2,169 m across 439 points and 19 marked crossings. In `headless-domePB` the player reversed after ten preparation steps, walked back over ten metres and resumed after the pending room was freed. The interrupted approach covered 2,210 m and the return 2,184 m, including the links to the entrances.

| Approach | Room appeared, m | First host, m | First plate, m | Last diner and plate ready, m |
| --- | ---: | ---: | ---: | ---: |
| Cypress Quay, 104 diners | 165.1 | 125.8 | 125.7 | 112.1 |
| Pelican Wharf, 32 diners | 168.4 | 126.5 | 126.3 | 122.2 |

Distances are from the entrance. Both rooms were complete through the 64 m approach, with at most one person added per frame. Verify the same route in the installed client with a live shift and another player.

### What the furniture timings included

The first fixture in a slice was a misleading label. The per-object timers in `vulkan-eUB2hw` measured 1.14 ms for the banquette and 0.12 ms for the register. Installing the restroom within those slices took 11.96 and 10.21 ms. Reusing the vanity and dispenser geometry, keeping the material and quantities local and separating viewport creation from layout staging brought the restroom calls to 4.73 and 3.37 ms in `vulkan-Tl6zWp`. The cooler on return went from 7.22 to 0.17 ms. The cold pair of bar stools took 7.32 ms. Other CPU checks were running during the latter sample. Repeat without competing work before attributing a change in frame rate.

`node tools/three/check-city-access.mjs --dining` cancels the private viewport before and after staging, then completes the replacement. It checks distinct doors, dispensers, counters and bins, two POS finishes and geometry reuse. The commercial cooler test changes the door offset and visits a compact kitchen before returning to the larger one. The previous room stays visible until the swap.

On the isolated repeat `vulkan-Ae7xGg`, building the first bar pair took 0.30 ms on the main thread, down from 5.62 ms in `vulkan-eUB2hw`. Mounting the break area took 1.81 ms going out and 0.10 ms back, down from 5.07 and 7.22 ms. The restroom took 4.01 and 3.73 ms. The first crowd still had a 53.34 ms frame. The shorter individual calls did not translate into a faster overall walk.

The bar worker receives private copies of catalog entries and shape arrays. It prepares seats, counter shells and glassware while the room is loading. The main thread uploads each result and assigns the room finish. Cancellation retires the task without waiting on it. `check-bar-seating.gd` compares the synchronous and worker arrays across both finishes, including colour, normal and UV data, and checks interruption.

After this run, ice stock changes stopped fetching every chip back from the renderer. A single indexed pan supplies the visible subset for each scoop. A headless comparison against the previous full pan matched all 6,912 vertices, normals, colours and indices exactly. Building all 36 levels in sequence took 4.9 ms compared with 18.1 ms in that diagnostic. `check-bar-well.gd` tests all 36 portions and emptying and refilling the bin. These times exclude hardware rendering.

### Applying the next room plan

The worker reads a pending public room response and prepares its signature, the venue finishes, wall spans and doorway cuts. For a commercial plan, classifying the outside of a doorway still waits for the editable roof coverage. A live edit at the active venue remains synchronous. Reversing direction retires the job and its private data without changing the room in view.

In `vulkan-bN9UWJ` the bin took 0.22 ms. The outgoing and return plan stages measured 5.31 and 0.74 ms, down from 7.05 and 2.73 ms. Creating each room still took 6.48 and 6.38 ms. Both rosters completed, with 104 diners and 32 diners. The first crowd peaked at 52.46 ms with 46 pipeline compilations across that initial phase. The two forced relocations remain above the 4.17 ms budget. These are development measurements on the same Windows machine, with an isolated profile and locally supplied shifts.

The next headless trace, `headless-P9xxZD`, identified repeated work on the supply book and finish aliases. The replacement now inherits read-only supply tables and keeps new local finish bindings. The checkout model bounds remain private to each room. The public room cancellation test verifies these identities before and after staging. In the repeat `headless-BArFWT`, setup fell from 5.11 to 3.88 ms going out and 6.05 to 3.74 ms on return. These are individual CPU samples. The 4K results above predate this last change.

The library now takes one shallow copy of a street's registered model index instead of building a second stock index and merging the definitions. Both point-of-sale variants start from independent copies of the authored measurements. The read-only registry excludes those live entries. In `headless-1taLNT`, the outgoing and return setups took 2.79 and 2.79 ms. `check-city-access.mjs --dining` checked both terminal records, local aliases and supplies, cancellation after setup and after staging, and the final return with 32 diners. The route test loaded 104 diners in the second restaurant and 32 on return.

### Return with traffic and visible diners

The 4K High repeat `vulkan-eXGGRY` used the RTX 5090, a 240 FPS cap, native scale and no frame generation. The outgoing setup took 3.48 ms, the return 4.64 ms. Peak frame times during the two relocations were 23.85 and 24.32 ms. The 104-person room and the returning 32-person room finished in 122 and 37 roster steps. The same first guest and host survived the walk to 64 m. Hiding guests changed 1,569 pixels on the pavement and 103 at 64 m within the central 800 × 300 window sample.

The two walking legs averaged 166 and 171 FPS, with 1% lows of 108 and 113. The earlier run reached 172 and 175 with lows of 116 and 117. Across both directions, mean elapsed time between the engine's draw signals increased from 4.88 to 5.03 ms. The street viewport's GPU timer averaged 2.06 ms in the repeat. Its scope is smaller and the samples may be delayed. The faster setup did not restore sustained walking performance. This is a local trace with full simulated rosters and two forced relocations. It does not measure network latency or a live update.

### Wall visibility on the same frame

Run `node tools/three/check-city-dining-route.mjs --rendered --compare-culling` with the standard Vulkan client. The optional comparison holds the camera and roster still, skips the first 12 draws after each switch and measures 30 draws per pass. The sequence is off, on, on, off. The PNG readbacks and switches sit outside the walk.

In `vulkan-wL63Lt`, visibility pruning saved zero draw calls at the entrance (1,065), on the pavement (1,245), at 64 m (1,482) and on return (949). In the second restaurant it reduced calls from 2,074 to 2,049, while mean draw time increased from 5.56 to 5.78 ms. The game keeps its existing street visibility setting. This test covers the current walls and infrastructure. A new occluder layout would need fresh coverage, particularly through the glass.

At the change of venue, preparing the car park and front took 0.57 and 0.94 ms in the same frame as a 1.79 ms retirement and 2.23 ms world transfer. On return the retirement alone took 3.50 ms. These measurements precede the work to separate exterior construction from the handoff.

#### Isolated parking and frontage

The public observer now builds each exterior in its own slice. They remain hidden children of the district and neither joins the searchable block list until the door, terrain and dining room switch together. A cancelled trip drops both buildings and still leaves the original room visible. The test now reverses after the private viewport, after the floor plan and again immediately before publishing the finished exterior.

In `headless-3rN1WQ`, parking took 0.62 ms and the restaurant front took 0.76 ms, now on separate frames. On the return journey the two steps took 0.65 and 0.57 ms. The next roster reached 104 diners and the return roster reached 32. These are CPU checks.

In the native 4K High repeat `vulkan-dSi4v4`, the game prepared the outgoing lot and frontage in 0.39 and 0.96 ms on separate frames. The return took 0.52 and 0.52 ms. Handoff work measured 5.97 and 4.86 ms versus 6.93 and 5.56 ms in `vulkan-wL63Lt`. The two tests differ in visibility diagnostics and prior GPU activity, so these are individual observations. Neither resolves the remaining hitches. The longest frames in the two moves were 23.07 and 26.15 ms. The second of these had 23.31 ms before draw, of which only 1.05 ms was service preparation. The 64 m walk averaged 163 and 170 FPS with lows of 99 and 108. The same diner and host remained present and the 64 m window sample changed by 94 pixels. The next test should isolate end-of-frame destruction and traffic imports from engine waits.

## Street turnover on the two-restaurant route

Native 3840 × 2160 High, standard Windows Vulkan. In `vulkan-aFuxj8` the shared trim cache gave 169 / 171 FPS and 111 / 103 FPS in the slowest percent at the window. Handoffs took 4.47 / 5.07 ms. The longest frames during the two forced relocations still took 24.47 and 27.81 ms. This is a stress case that moves 1.78 km in one frame.

The first trace with individual street stages and scene counts (`vulkan-byR7TT`) showed a net loss of 572 nodes on the 28.27 ms outbound frame. Traffic took 9.82 ms there and 8.25 ms elapsed between the end of the measured callbacks and drawing. Returning lost 309 nodes during a 30.31 ms frame with 9.32 ms in property streaming. Net node counts include other scene activity. They do not measure deletion time directly. Another 22.14 ms frame during room decoration had one new graphics pipeline and a net loss of only 20 nodes. This repeated on different runs.

### Leaving a street without clearing the scene in one frame

When an object leaves play, it immediately loses visibility, processing and membership in its active set. The district frees old vehicles, pedestrian rigs, skyline pages, trees and houses over successive frames. Each frame stops after eight roots or once the elapsed time reaches 360 microseconds. One root can exceed that allowance. The callback disconnects once the queue is empty. The traffic check covers a fleet leaving together and an idle player after the move.

The local dining checks in `run/world-pass/review/dining-retire.log` exercised three interrupted replacements with the original room retained, then a complete switch and return. The second check followed a live simulated roster of 32, 104 and 32 diners. The packaged Tokyo walk still had 123 detailed buildings, 81 distant homes and 85 distant towers. These checks establish continuity under the tested conditions. The installed client still needs a playthrough with another player, especially during a quick turn or a delayed room update.

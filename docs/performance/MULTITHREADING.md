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

In the last run 1,577 pixels changed when hiding diners across the road and 119 at 64 m. The walk out averaged 156 FPS with an 83 FPS 1% low, and the walk back averaged 154 FPS with an 85 FPS 1% low. The forced move is a separate stress case. On the Cypress publication frame, the interval before the draw callback fell from 30.04 to 21.79 ms and the draw interval from 220.28 to 11.91 ms. Callback timings include CPU and driver work. The new peak on return was during initial preparation. Publication took 17.69 ms. The bar well still reached 9.09 ms. Room fittings reached 19.92 ms, so pictures, shelves and sconces subsequently moved to a queue with a deadline. Cold shader timings vary considerably. Repeat before inferring sustained improvements or comparing to the 4.17 ms goal.

### December 29 two-player service

Use `GODOT` for the standard engine and `GODOT_RTX` for the NVIDIA engine with `node tools/three/check-bar-pair.mjs` after building the server and staging client assets. Both clients default to headless. With permission, `--rendered` captures both viewpoints below `run/world-pass/bar-pair` in fresh offscreen profiles. The clients share only a temporary loopback restaurant, an in-memory database and the normal realtime connection. The test controls prep time, seating, the completed greeting and each employee's position. Pours use elapsed time. Inputs are service commands and the camera follows scripted points.

The standard 4.4.1 High and NVIDIA 4.8.dev Ultra RT engines ran the development checkout at 1600 × 900 on the RTX 5090. In `vulkan-dYv0D2`, both showed a Berry cooler on the bartender's right hand, then only at stool two before and after ringing it in for 600 cents. A manager ordered peach tea for stool one. Both clients showed the receipt clear of the soda gun, then two different glasses at the correct places. The second sale added 350 cents. The first captures exposed the bartender's remote hands under the mat. The revised one-hand pose clears the well through the walking cycle. The rig has a fixed finger pose.

At noon and 21:30, the views through the kitchen pass kept ambient energy at 0.32 and the same tint across all 61 camera positions per crossing, with RT masks 0 and 5. Endpoints show the same dining room and fixtures from each side. Separate headless checks covered the floor HUD, names, restroom supply interactions, host map selection and block control at 800 × 450 and 3840 × 2160. ID portraits and labels follow the visited seat, including the second player at a shared table. Other checks covered bottle and fountain stream routing, ice, shaker, disposal, matching tableside deliveries, 16 joined seats and interrupted handoffs. The targeted server run passed 151 bar, bartender and host tests.

Repeat in installed clients after updating. Check a full walk with moving plates and drinks, listen to the two pour sounds and repeat the server actions by hand. The paired run used silent audio, scripted positions and development assets.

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

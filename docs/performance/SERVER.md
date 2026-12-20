# Harbor Light server load test

This earlier single-room reference measures one manager view during a synthetic opening. For the December 20 build see the [mixed-room server trials](DEC20-SOAK.md), [bar replays and geometry changes](SERVICE-CAPACITY.md) and [current admission limits](ROOM-CAPACITY.md). The figures below describe the original fixture. Staff counts now vary with venue size and usable bar wells.

Run from the project root with Node 25 and an existing output directory for the optional replay file.

```powershell
npm run build:server
node tools/three/profile-flagship.mjs 120 run/harbor-light.json
```

The first argument is the number of simulated seconds. Omit the second argument to print just the report. The replay is the last complete manager view, with `layout`, `parties` and `tasks` at the root. A new run overwrites that file. The harness creates a disposable in-memory SQLite database, never opens a network socket and requires no game client or save.

For a CPU profile, run the same workload with the Node profiler.

```powershell
node --cpu-prof --cpu-prof-dir=run tools/three/profile-flagship.mjs 120
```

## Workload

The harness opens a career shift at Harbor Light Grill, joins one manager and advances through pre-service. It seats a full room at once by skipping the arrival wait and escort travel. It uses the server's admission, orders, seating and rotation code, and checks for 256 guests across 50 unique tables. One more admission must fail. The measured venue had 28 duty slots including the manager, and 22 working burners.

After seating, each simulated second runs a full service tick, including paced NPC work, crew paths, a real snapshot, manager permissions and the production compact packet encoder. The test counts UTF-8 bytes and calculates the equivalent full packet size outside the measured tick. All timing samples are in milliseconds of wall time. The report includes every tick, including the first full packet.

## Measurements

Windows x64, Ryzen 7 9800X3D, Node 25.7.0. Both runs finished all 120 ticks with 256 guests and 50 active tasks.

| Work | Before median | Before p95 | After median | After p95 |
|---|---:|---:|---:|---:|
| Whole tick including manager packet | 22.37 | 27.20 | 15.06 | 18.72 |
| Snapshot including layout and paths | 10.79 | 14.68 | 6.90 | 9.56 |
| NPC work | 5.80 | 8.51 | 2.97 | 4.78 |
| Layout | 6.63 | 8.24 | 3.03 | 3.34 |
| Crew paths | 1.15 | 2.45 | 1.18 | 3.37 |
| Remaining snapshot work | 2.87 | 3.31 | 2.61 | 3.30 |
| Manager view | 3.19 | 4.92 | 2.51 | 3.40 |
| Static layout encoding | 0.88 | 1.08 | 0.93 | 1.24 |
| Outgoing packet encoding | 0.28 | 0.33 | 0.28 | 0.39 |

The first two rows are inclusive. The remaining rows report time in each stage excluding nested stages. The slowest full tick fell from 44.88 to 34.67 ms. Table fill time, measured separately, fell from 436 to 272 ms.

| Packet measurement | Before | After |
|---|---:|---:|
| Frames with full geometry | 1 of 120 | 1 of 120 |
| Median compact bytes | 171,002 | 176,081 |
| Median full bytes | 510,335 | 515,414 |

The server optimizations preserve the packet format. Guest preferences, orders and IDs vary between runs, so byte counts and late-tick work can differ. This test covers a synchronized seating wave and early service with one observer. It excludes real network delays, rendering, player input bursts and disk I/O. These figures measure server time only. Longer runs explore later cooking and clearing stages as the number of guests changes.

## What changed

- Coworkers in the same role can read the same list of open tasks within a tick. A database write or a different manager assignment forces a fresh query. Individual availability, timing and stock checks still run per worker.
- Live rooms reuse immutable floors, walls and walk-in geometry. SQLite checks all relevant cell and wall fields on each read, so even edits at the same timestamp and rollbacks are visible. The cache holds at most 12 rooms per database. Builder reads always get fresh editable geometry.
- Repeated requests for reachable tables, work positions and paths can share a traversal until fixtures, slides or working status change. Check-spot assignments use a separate list so one observer cannot remove a table from the next observer's map.

For targeted checks after compiling the server, run the following from the project root.

```powershell
node --test --test-concurrency=1 tests/room-plans.test.mjs tests/floor-visits.test.mjs tests/floor-access.test.mjs tests/crew-paths.test.mjs tests/trash-cans.test.mjs
```

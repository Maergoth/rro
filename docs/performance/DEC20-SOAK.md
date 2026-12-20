# Server trials, December 20

**Local validation only.** The [last short retest](#alpha-2-follow-up) peaked below 40 ms. Earlier trials exceeded that target. The multi-hour Internet trial remains deferred. These measurements cannot predict a particular laptop’s player limit.

## Scope and reproduction

Run these commands from the repo root with the existing Node toolchain. Every world uses disposable accounts and a separate database. The paced tests accept no remote address. Their traffic stays on loopback. Each profile prints its own report path beneath `run/diagnostics`.

```powershell
npm.cmd run build:server
npm.cmd run perf:workers -- 50
npm.cmd run perf:soak -- 180 45
node tools/three/profile-crowded.mjs 20 --service --disk --visits --rejoin
node tools/three/profile-crowded.mjs 20 --disk --visits --rejoin
```

The two soak arguments select seconds of traffic and one-way application delay in milliseconds. A standalone host can repeat the same checks for longer with `npm.cmd run perf:soak -- 7200 45`. The runner rotates to a new private world after each five-minute service block and appends summary, timing and hitch files. Do not infer long-term database growth from these short-lived worlds. Testing a persistent production-sized save across a real Internet connection remains separate.

The comparison uses one local server, a separate traffic process, 60 employees in ten restaurants, 391 seated simulated customers, 20 people at home, 20 drivers and 58 extra dining observers. Each employee turns at 10 Hz, sends at most one movement packet per second and a manager uses each venue's light switch every five seconds. Four employees leave and return together every 7.5 seconds. The client process delays HTTP sends and received responses, delays gameplay sends and includes the return leg in its reported receipt times. Login, subscription and socket setup use real loopback latency.

A slow receiver stops reading for five seconds at a time. The test deliberately cuts off the first order receipt and retries the same charge on a replacement connection. It requires one ledger entry, one debit of the menu price, no missed receipts, matched shared and private frames, correct movement sequence numbers and no cross-player visit data. A paused reader may fit in the OS buffer, so a separate [delivery test](../../tests/room-traffic.test.mjs) forces actual backpressure.

## What changed

Clients advertising `quickActions` can settle movement at four points per second. Their packet rate, 50 ms action windows, 150 ms grace period and 1 Hz world clock stay the same. A pending action keeps its place before subsequent movement. Clients without this capability retain the old settlement clock. A per-service geometry cache reuses only static collision data, keyed by the live shell, a transactional furniture revision, dimensions and the current table slides. Tests cover changes during a savepoint, rollback and a departing party restoring a table.

## Paced mixed-room results


These timed runs used the same desktop and local disk. The loop monitor samples at 10 ms resolution. A window counts once if any sample reaches 40 ms. The following comparison uses the first twelve consecutive ten-second windows of each run. The movement column measures work remaining inside the 1 Hz world tick. Movement can now also settle between ticks.

| Version | Windows ≥40 ms | Peak loop, ms | Highest window p99, ms | Peak world tick, ms | Mean movement inside tick, ms | Event loop active |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Original | 12/12 | 54.98 | 41.03 | 39.19 | 10.60 | 18.3% |
| Quarter-second movement and geometry reuse | 7/12 | 47.78 | 37.22 | 30.31 | 2.07 | 19.1% |
| Also reuse frequently prepared SQL and fixture weights | 4/12 | 60.29 | 44.56 | 47.04 | 1.93 | 19.7% |

Receipt timing and rebuilds use the full runs. A rebuild means a concurrent write invalidated a partially prepared room. Scheduling differences matter, especially for the large restaurant. The middle profile had a 56.43 ms capture with 47.12 ms in view generation. The short trials support a faster movement acknowledgement and fewer windows with stalls. They do **not** establish a 40 ms ceiling or a stable rebuild rate.

| Version | Seconds | Movement receipts / p99, ms | Click receipts / p99, ms | Rebuilds / resumptions | Peak loop, ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original | 120 | 6,861 / 1,068.39 | 240 / 250.80 | 22 / 120 | 54.98 |
| Movement and geometry | 180 | 10,339 / 344.97 | 360 / 254.34 | 72 / 181 | 65.11 |
| All changes | 150 | 8,601 / 345.41 | 300 / 251.76 | 3 / 151 | 60.29 |

### What still stalls

Five full windows in the 150-second run crossed 40 ms. The last three columns below are separate per-window peaks. The largest capture, tick, HTTP request and input batch can occur at different times, so their durations must never be added to explain one pause.

| Seconds | Loop max, ms | Tick / NPC portion, ms | Input batch, ms | Capture / delivery slice, ms | Admission / HTTP, ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| 60–70 | 44.43 | 28.72 / 23.60 | 7.01 | 13.59 / 5.08 | 7.34 / 26.88 |
| 80–90 | 40.01 | 21.19 / 16.54 | 19.84 | 14.43 / 5.05 | 8.13 / 27.95 |
| 90–100 | 60.29 | 47.04 / 39.06 | 7.05 | 42.06 / 11.67 | 19.13 / 51.96 |
| 100–110 | 55.05 | 39.60 / 31.45 | 3.41 | 26.67 / 5.05 | 9.57 / 43.46 |
| 130–140 | 48.14 | 32.56 / 24.27 | 7.39 | 28.58 / 8.20 | 7.99 / 28.50 |

The preceding work log places a world tick within 1 ms of three of those peaks. During the worst window the longest HTTP call was a shift rejoin. A 30.48 ms capture and several smaller input batches preceded the loop peak. CPU profiling of ten consecutive rooms identified NPC side work, drawer and tip lookups and fixture effects as repeated queries. Those paths now reuse statements. Next, split read-only room projection work and profile the NPC stage by room before considering any additional concurrency for writes.

During another 180-second run the desktop also imported assets and ran graphics tests. Its peak loop delay reached 784.33 ms and one housing request took 487.20 ms. This was a shared-host stress case. Concurrent desktop work makes the cause ambiguous. The tables exclude that run.

### Traffic and correctness

The final run recorded 198,483,472 bytes outbound and 14,666,116 inbound at the application layer, roughly 1.32 MB/s out. This excludes Internet transport overhead. Server RSS peaked at 313 MiB, disk usage ended at 10,624,720 bytes and grew by 188,416 bytes. The client reported 15,680 HTTP calls at 124.55 ms p99, 80 reconnects at 234.44 ms p99 and 105 ms p99 snapshot age on normal sockets. The deliberately paused reader reached 4,267 ms p99. Socket buffers drained without skipping or superseding a snapshot. The 69.88 ms longest time to the final recipient includes scheduling gaps. The longest individual delivery slice was 11.67 ms. The test paired 8,758 dining updates, left no missing receipts and charged the interrupted $6.50 order exactly once.

For comparison with the [December 17 single-room test](ROOM-CAPACITY.md#final-comparison), two 20-second disk-backed runs with 300 connections before these changes reached 31.98 and 30.92 ms loop maxima, with 25.49 and 26.05 ms p99. They completed nine greetings and ten orders respectively, with ten rejoins apiece. That synthetic scene lacks the ten simultaneous NPC workloads of the mixed test. Neither scenario measures the laptop or establishes a player limit.

## Alpha 2 follow-up

The new live scheduler takes player inputs on a common boundary, then runs NPC work in short transactions per restaurant. Between slices it releases SQLite and rechecks which restaurants remain open. Rooms with four or more connected clients now spread outgoing work over multiple turns. [Service tests](../../tests/room-cycle.test.mjs) cover mode changes, closure and stopping the server. [Delivery tests](../../tests/room-traffic.test.mjs) cover four and sixteen connections, expired sessions and replacing obsolete work.

Run `npm.cmd run perf:soak -- 150 45` after a server build. The 158 clients included 60 workers, 58 guests, 20 homes and 20 drivers. The ten restaurants ranged from 32 to 256 seats. The server used an isolated disk database with 45 ms of synthetic delay in each direction.

| 150-second trial | Windows ≥40 ms | Peak event-loop delay | Peak tick | Peak room slice | Peak full room cycle |
|---|---:|---:|---:|---:|---:|
| Earlier baseline | 5/15 | 60.29 ms | 47.04 ms | Unmeasured | Unmeasured |
| Split restaurant work | 1/15 | 46.14 ms | 10.22 ms | 19.64 ms | 56.29 ms |
| Also pace smaller delivery queues | 0/15 | 35.06 ms | 8.47 ms | 15.21 ms | 53.26 ms |

The full cycle includes time yielded to other work. It can exceed 40 ms without blocking the event loop for that duration. In the final sample, the highest window p99 delay was 24.43 ms. Player click p99 was 250.18 ms (300), movement 323.42 ms (8,601), and reconnect 177.33 ms (80). The intentionally delayed reader still saw a p99 snapshot age of 4.98 seconds. The runner received 8,700 paired updates, reported no pending commands or failed clients and confirmed a single 650-cent debit. It recorded 43 rebuilds and 150 resumptions. Memory reached a reported 298.04 MiB RSS and database growth was 376,832 bytes. The measured traffic was 201,516,704 outgoing and 14,666,433 incoming bytes.

The 35.06 ms trial used the new transaction history. The number of rebuilds increased from the baseline.

### Repeatability and a crowded room

Two more runs against the same compiled server used 150 seconds and 45 ms one way. Each included 300 clicks, 8,601 movement receipts, 80 reconnects and an intentional slow reader. Both ended with no failed clients, zero pending inputs and exactly one 650-cent charge.

| Measurement | Repeat 1 | Repeat 2 |
|---|---:|---:|
| Peak event-loop delay | 33.65 ms | 31.93 ms |
| Ten-second windows ≥40 ms | 0 of 15 | 0 of 15 |
| Peak tick / room slice | 15.34 / 19.39 ms | 10.20 / 16.71 ms |
| Peak room cycle including yields | 63.12 ms | 49.95 ms |
| Peak fanout including yields | 33.41 ms | 82.03 ms |
| Click / movement / reconnect p99 | 256.60 / 355.46 / 141.39 ms | 226.67 / 328.33 / 146.18 ms |
| Snapshot age p99 / delayed reader p99 | 84 / 4,194 ms | 88 / 4,749 ms |
| Rebuilds / resumptions | 43 / 151 | 17 / 150 |
| Reported RSS | 338.01 MiB | 277.93 MiB |
| Sent / received bytes | 200,615,319 / 14,666,433 | 200,255,129 / 14,666,433 |

For a different load shape, `node tools/three/profile-crowded.mjs 20 --service --disk --visits --rejoin` connected 300 local sessions to one venue. There were 29 employees, 39 party leaders and other observing sessions. The fixture bypasses normal guest admission limits. Nine successful greetings, one contested claim and nine retries produced nine distinct log entries. All 29 employees witnessed the greetings. The main window peaked at 30.20 ms event-loop delay and the ten-employee rejoin at 31.62 ms. Service acknowledgements reached 199.43 ms at p99. The local simulation tick peaked at 4.90 ms.

These trials meet the local NET-04 check. The 40 ms threshold measures event-loop blocking. It does not promise a response to a click in 40 ms. Watch full fanout latency and the buildup of delayed views as the world grows. Repeat on actual hosting hardware before advertising a player limit.

## Worker trial

A single SQLite owner captures authorized views for 60 employees in ten rooms. This fixture measures one immutable generation repeatedly for 50 passes after two warm-ups. The room variant gives each worker a stable set of rooms and computes both sight lines and packet encoding. The encoding pool takes the next available room. Each worker handles one generation at a time and transfers an owned buffer. The test decodes and compares the results, including private fields, and checks room and generation bindings.

| Approach | Batch median / p95 / max, ms | Gateway median, ms | Dispatch / queue / return p95, ms |
| --- | ---: | ---: | ---: |
| Current shared encoding | 8.43 / 9.79 / 10.13 | 8.42 | — |
| Async gzip of full packets | 7.30 / 13.63 / 14.02 | 6.02 | — |
| 1 encoding worker | 13.65 / 15.45 / 18.04 | 2.14 | 0.41 / 0.76 / 0.06 |
| 2 encoding workers | 7.45 / 8.42 / 9.00 | 2.01 | 0.41 / 0.77 / 0.13 |
| 4 encoding workers | 4.91 / 5.58 / 12.68 | 2.06 | 0.45 / 0.78 / 0.24 |
| 8 encoding workers | 4.44 / 6.69 / 7.24 | 2.21 | 0.52 / 1.13 / 0.56 |
| 1 room worker | 14.36 / 15.63 / 15.98 | 2.10 | 0.45 / 0.77 / 0.05 |
| 2 room workers | 8.47 / 10.45 / 16.38 | 2.09 | 0.46 / 0.79 / 0.17 |
| 4 room workers | 5.15 / 6.56 / 6.78 | 1.89 | 0.42 / 0.77 / 0.15 |

The four-room-worker trial added approximately 31 MiB at startup. It produced 672,435 bytes per batch, the same as inline shared packets. Async full-packet gzip produced 650,939 bytes but its 95th percentile was worse. A warm capture and projection of all ten rooms still took 53.09 ms median over three sequential passes. Live publication yields between rooms. The worker trial measures only the independent CPU work after that capture, so its speedup cannot be applied to an entire service tick. SQLite and all mutations, contested inputs, receipts and settlements stay on the host. No background pool is enabled by default. A future production trial should start with two or four workers and revalidate the subscription immediately before sending.

## Play log review

The retained play logs checked with `npm.cmd run perf:hitches -- --since 2026-12-17T17:45:00Z` contain 41 capacity windows, 166 focused frames, 90 unfocused frames and no matching server hitch entry. The server samples end before the newer street captures. Four recorded actions had 196 ms p95. They are too few to support a latency guarantee. Use the synchronized windows above for measured server causes. The older 121.7 ms sample cannot be retroactively assigned to an HTTP route.

# Can one room support 300 players?

**Status on December 17, 2026.** One flagship shift supports 29 employee positions and two human visitor parties. Each party has one human orderer. A 256-seat floor can serve 256 diners with NPCs. A crowd of 300 authenticated sockets worked on loopback in a short test. Independent human orders and payments at every seat remain untested and require a different guest model.

## What is authoritative

- A clocked client can request `quickActions` and receive `actionMs=50` at sign-in. Actions and their preceding steps then use 50 ms windows with a 150 ms arrival allowance. The first valid greeting determines tip ownership. The server sorts individual commands by bounded click time, breaks ties by receipt order and returns the recorded result on a retry. Once a window has settled, late inputs cannot reopen a contest. Older peers retain one-second batching.
- Local movement prediction and remote interpolation hide the time between movement updates. They cannot eliminate the wait for a contested action. A snapshot age of 71 ms says how long a published update took to arrive. A click can still wait most of a second to enter that update.
- An employee sees a filtered view with their own checks, skills, equipment, messages, work and challenges. Reuse of queries and task locations lasts only for one synchronous publication. Consecutive moves can reuse static collision geometry. Moving bodies and worker capabilities stay live.
- A seated diner sees a shared public room followed immediately by a private update for the same shift and tick. Retain public rows separately before merging the player's choices, wallet and messages. First connections, changes to the layout and skipped frames re-establish baselines. Old clients can keep receiving full snapshots.
- Cosmetic gaze uses a 14-tile neighborhood. Each viewer tracks at most 16 people, with priority for eight staff. Seated guests skip other guests' gaze. The relay batches the most recent pose over 90 ms. Clients send moving gaze at most every 100 ms for staff and 500 ms for guests. Compact keys are local to a room and never reused during its lifetime. Character appearance is resent only on change. Movement includes the full current path or clears it. A receiver behind on data can miss a replaceable update. Receipts and final pay follow a separate delivery rule.

## Measurements

### Staff publications and event loop pauses

The December 17 disk test used the same 29 employees, 38 private parties and 233 observers for 21 ticks. Both columns use the same build and action windows. The control adds `--whole-packets` to repeat JSON encoding and gzip for each worker. The default column shares the identical part of filtered staff updates for one publication. Times below are in milliseconds.

| Measurement | Whole packets | Default |
| --- | ---: | ---: |
| Employee view preparation, mean per tick | 13.72 | 12.30 |
| Employee JSON encoding, mean per tick | 10.78 | 2.84 |
| Employee gzip, mean per tick | 13.73 | 4.62 |
| Diner view preparation, mean per tick | 9.14 | 9.06 |
| Tick p95 | 112 | 80 |
| Event loop pause p99 | 99.02 | 88.74 |
| Longest event loop pause | 151.52 | 96.80 |
| Employee snapshot age p95 | 49 | 31 |
| Guest snapshot age p95 | 83 | 56 |
| Service reply p95 | 235.17 | 193.23 |

Both runs delivered all 6,300 updates, including 5,691 matched dining pairs. All 580 movement commands and 28 service commands got receipts. All 29 employees witnessed the same claims and greetings. Ten employees disconnected and rejoined after each timed window. No queue skips occurred. The control and default used 7.07% and 6.18% of a CPU core, ended at 322 and 279 MiB RSS and sent 50.19 and 49.53 MB of application data respectively.

**The stall warning remains.** The default still exceeded the 40 ms p99 warning threshold. The slowest control tick included 30.4 ms of movement processing alone. These short runs included varying scheduling delays and randomized orders. The maximum pause is a single observation. The savings in staff JSON and compression are a better estimate of the change itself.

A follow-up with [cached room geometry and mixed drink orders](SERVICE-CAPACITY.md) reached 77 ms tick p95, 81.99 ms loop p99 and 92.73 ms maximum loop pause. Employee and guest update age p95 measured 29 and 52 ms. Service reply p95 measured 192.02 ms. All 6,300 updates, 580 moves and 28 service receipts arrived and ten employees rejoined. The server used 6.39% of one core, finished at 334.45 MiB RSS and sent 49.59 MB of application data. Recheck movement and personalized view preparation on longer runs before drawing conclusions about memory growth or player capacity.

Before optimization, the mean employee view took 19.49 ms per tick. SQLite statement compilation accounted for roughly a third of sampled employee view CPU work. The hot reads now reuse compiled statements per database and bind fresh parameters each time. An empty diner patch skips employee perception work and still looks up the current mailbox and visit. A separate bounded native thread-pool gzip experiment reduced time spent submitting compression to 1.36 ms per tick but delayed employee snapshots from 55 to 95 ms at p95. The server keeps delivery synchronous.

[Staff packets](../../apps/server/src/staff-packets.ts) use one ordinary gzip member. A complete DEFLATE block ends the shared portion and clears its history. The remaining fields compress independently for each employee, with a checksum over the complete UTF-8 payload. A single prefix is eligible for reuse only with the very same redacted party rows and shared floor objects in that publication. An employee with their own order or a private check-in gets separate rows. Each roster, message, task, check and receipt stays individual. There is no deferred send queue to survive a logout, staff change or new baseline. Full layouts and uncompressed clients keep their original paths.

The [check-in tests](../../tests/table-checkin.test.mjs) exercise both recipient orders and the next frame after resolution. The [traffic tests](../../tests/room-traffic.test.mjs) cover Unicode checksums, skipped frames, stale roster keys, policy differences and private recovery. The headless Godot client also decoded the standard gzip stream with multibyte text on both sides of the block boundary.

### Action timing checkpoint

`node tools/three/profile-crowded.mjs 20 --service --visits --disk --rejoin` runs the fast path. Append `--slow-inputs` for the older server cadence. In two short local runs, the 95th percentile of send-to-reply time for 28 staff actions fell from 752 to 209 ms. Both delivered 21 frames per socket, 580 movement receipts, nine unique greetings, one expected conflict and nine retries. Server CPU measured 7.88% and 7.15% of one core. Outbound traffic measured 48.29 and 48.39 MB. The event loop still stalled for up to 147 ms. These samples cannot establish sustained capacity.

Only rooms with queued actions need an extra timer on a running 1 Hz host. `inputBatchMs` tracks the work between ticks. `receiptMs.quickActions` measures arrival to receipt and `slow-actions` flags p95 above 250 ms or a maximum above 400 ms. In the separate six-action rendered diner replay, median click-to-reply was 229 ms, including client queuing and rendering.

These are local Windows measurements with a Ryzen 7 9800X3D and 64 GB of installed RAM. The client processes in the room test are Node WebSocket clients, so their numbers exclude a rendered crowd. Neither scenario measures a WAN, a sustained evening service or a rented CPU.

| Scenario | Earlier | After this pass |
| --- | ---: | ---: |
| Mixed population, tick including compression, mean | 207.79 ms | 105.51 ms |
| Mixed population, tick including compression, p95 | 222.19 ms | 118.17 ms |
| File-backed flagship, 29 employee views together, mean | 36.58 ms | 21.49 ms |
| File-backed flagship, tick p95 | 165 ms | 136 ms |
| File-backed flagship, application output | 5.03 MB/s | 2.10 MB/s |

**Mixed population.** A disposable in-memory world advances 45 measured seconds. There are 60 staff in ten restaurants, 20 residents syncing at 5 Hz and 20 drivers with four district chunk loads per second. Those venues contain 684 seats and 391 simulated diners. Each tick creates and compresses all 60 personalized views. The test calls HTTP handlers locally and measures the resulting data sizes. It excludes employee action bursts. Server resident memory peaked at 325 MiB. The application produced about 617 kB/s of compressed shift traffic plus 137 kB/s for housing and travel.

**One crowded room.** Four independent load clients establish 300 WebSockets. All 29 job slots use actual employee accounts. The other 271 accounts observe NPC parties at 50 tables, with 15 extra viewers sharing positions. The harness inserts these presences into a disposable world outside ordinary visitor admission. The test deliberately exercises more guest gaze updates than regular seated visits. The earlier file-backed sample covers 13 ticks and the follow-up covers 21. Different durations and machine load affect the comparison.

- Every staff member saw the same nine claims and nine greetings. Two servers competed at one table. The earlier click won despite arriving second. The other received the expected conflict. Nine retries left exactly nine recorded greetings.
- All 6,300 room updates arrived. There were 5,691 matched public/private frames, 580 movement receipts, 28 service receipts, no missing client replies and zero backlog skips.
- The 95th percentiles were 71 ms for snapshot age, 113 ms for nearby head turns, 777 ms for service receipts and 932 ms for movement receipts. Server resident memory was 304 MiB at the sample boundary. The event loop stalled for up to 152 ms. **The stall is still a red flag.** A low CPU average cannot rule out a synchronous pause.
- Use the [Godot integration fixtures](../../tools/three/dining-fixture.mjs) for menu choices, hand delivery, charges and checkout. Use [the social test](../../tools/three/social-fixture.mjs) with `--render` for first-person aim, direct messages, muting and the shared closet.

**Guest order burst.** A second file-backed fixture populated 50 private visits, 221 observers and 29 employees. Ten party leaders had waiters present, ordered drinks in the same window and retried. The clients matched 650 private updates to the right recipient. All 20 submissions received replies, with ten confirmed drink orders and ten command records. The harness bypasses the normal two-party admission limit to exercise this path. Its separate `--service --visits` variation keeps 12 tables free of player visits for the greeting race.

| 13 ticks including the order burst | Earlier | After sharing waiter positions and reading open turns together |
| --- | ---: | ---: |
| Server tick p95 | 240 ms | 139 ms |
| Longest event loop pause | 256 ms | 154 ms |
| Order receipt p95 | 878 ms | 779 ms |

The waiter positions expire on intervening commands and on errors. Orders still check each individual visit, revision, money and inventory. A repeat of the 21-tick staff race after this change recorded 135 ms tick p95, 65 ms snapshot age p95, 787 ms service receipt p95 and a 156 ms maximum pause. All 29 staff agreed on ownership.

**Click to reply.** The socket workloads send inputs directly. A separate rendered Godot dining run on loopback recorded six replies with a 506 ms median. The slowest took 985 ms. Of that, 814 ms elapsed before the next outgoing batch, 160 ms in the server input queue and resolution, and 11 ms in transport and polling. These six actions illustrate how to diagnose a delay. They cannot predict the distribution for a crowded shift. Run [the timing report](DIAGNOSTICS.md#find-a-delayed-interaction) after a real shift to see the breakdown.

**Ten workers reconnecting.** An optional phase after the 300-client sample closes ten employee sockets, waits for the positions to open, calls the real join handler for each employee in sequence, then reconnects and subscribes over loopback. It excludes HTTP transport and client rendering. All ten returned to their roles. The original run spent 613 ms on departure, 884 ms on join and 214 ms on subscriptions. It published 21 room updates along the way. Publishing arrivals and departures on the regular tick and scoring entry cells once per join reduced the same operations to 11, 149 and 156 ms. This shorter burst fit entirely between ticks. A repeat with 38 private visits and the greeting contest took 353 ms in total. Reconnecting still costs enough to stall a busy process.

- A new arrival gets an immediate personal view. An overlapping connection for the same worker keeps the duty slot when the old socket closes. Only the last active connection releases it.
- If a client loses a matching baseline, it asks for a fresh one once and drains obsolete updates. Action replies remain live. The refreshed subscription keeps the original input clock. Tests cover a missed private pair, a late frame from a previous room, an overlapping connection and a stale layout.

### Same room with 38 private parties and 29 staff

The file-backed test below ran for 21 ticks on December 17. The clients were 29 employees, 38 seeded party leaders and 233 observers. The floor held 218 NPCs alongside those 38 diners. The party leaders received private views. The separate order burst above measures guest input. Neither test establishes a 300-human admission limit.

| Measurement | Earlier run | Shared floor and station checks |
| --- | ---: | ---: |
| Tick p95 | 141 ms | 118 ms |
| Longest tick | 142.81 ms | 126.04 ms |
| Longest event loop pause | 144.97 ms | 142.08 ms |
| Snapshot age p95 | 73 ms | 73 ms |
| Employee service reply p95 | 765 ms | 752 ms |

All 29 employees saw the same nine claims and greetings. One conflicting claim lost, nine retries left nine actions in the ledger and all 6,300 updates arrived. The 580 movement receipts and 28 service replies had no missing responses. The p99 service reply was 790 ms. Ten staff left, rejoined and resubscribed in 317 ms after the sample. Resident memory was 283 MiB at the sample boundary.

Movement and work now share the same [floor geometry](../../apps/server/src/floor-shell.ts). It checks actual wall and floor values plus fixture placement, even across a rollback. Bodies, spills, sliding tables and character speed remain dynamic. Within a single input batch, adjacent reservations and initial greetings can reuse the station layout. Other actions and errors invalidate it. The server checks ownership, tools and reach on each click.

Movement and claiming work took 30.11 and 30.55 ms of the earlier worst tick. In the latest worst tick they took 20.98 and 15.13 ms. Employee views took 19.11 ms, compression 17.62 ms, packet encoding 12.33 ms and private diner views 11.60 ms. The short samples still trigger a stall warning. A shorter tick does little for the delay before an input reaches the next batch. Measure the queue and host separately before changing the clock or the fairness allowance.

The [slow reader test](../../tests/room-traffic.test.mjs) forces a high queued byte count for just one of two actual dining sockets. The affected guest still gets a command receipt. The other guest continues to receive incremental updates. The recovering guest gets a full private baseline before resuming incremental updates. This simulates a full socket buffer locally. Test real congestion and interrupted payments on a delayed connection before expanding admission.

## Reproduce

Run from the repository root with the project's Node installation. The crowded fixture binds only to loopback. Its optional disk database lives in a newly created scratch folder and is discarded on completion. The remaining files under `run/diagnostics/dec17` are measurement reports.

```powershell
node node_modules/typescript/bin/tsc -p apps/server/tsconfig.json
node --test tests/room-traffic.test.mjs tests/input-batches.test.mjs tests/room-plans.test.mjs
node --test tests/table-checkin.test.mjs tests/first-input.test.mjs tests/realtime-v1.test.mjs
node tools/three/profile-mixed.mjs 45
node tools/three/profile-crowded.mjs 20 --service --disk
node tools/three/profile-crowded.mjs 12 --service --disk --visits
node tools/three/profile-crowded.mjs 12 --visits --disk
node tools/three/profile-crowded.mjs 6 --rejoin --disk
node tools/three/profile-crowded.mjs 20 --service --visits --disk --rejoin
node tools/three/profile-crowded.mjs 20 --service --visits --disk --rejoin --whole-packets
node tools/three/dining-fixture.mjs
```

## Operating signals

See [diagnostics](DIAGNOSTICS.md) for client and server hitch logs. Every 30 seconds the embedded host writes `run/logs/server-capacity.jsonl`. A dedicated host writes alongside its server log. A file rotates at 1 MiB and retains one previous file. No session IDs, names, chat or order contents belong in these files.

- Compare maximum players in one room, total employees, simulated guests and active venues. Recent players is an activity estimate. It may include a disconnected player for a short period.
- Start with `tick.worstTickStagesMs` to identify the slowest complete tick in the sample, including ticks suppressed by the five-second hitch log throttle. Compare it with `tick.meanStagesMs`. Review p95, p99 and maximums for ticks, actions, movement and HTTP. `maxBufferedBeforeSnapshot` is the largest queued byte count seen on a socket before a regular publication.
- During regular publication, `view` covers employee filtering, `staffJson` covers employee encoding and `staffGzip` covers employee compression. `packetJson` and `compress` cover other traffic. The load clients split receipt age for room updates into `snapshots.staffAgeMs` and `snapshots.guestAgeMs`.
- Check `event-loop-stall` for a 100 ms tick or loop pause, 40 ms loop p99, or a tick 75 ms late. `tick-budget` means p95 took at least half the configured interval. `event-loop-busy` begins at 75% utilization. Stage timings exclude nested work.
- Look for `late-receipts` above 1,150 ms from server arrival, `slow-receivers` for skipped sends, HTTP errors and slow requests. Compare server receipt times with the client clock. A slow client rendering a full restaurant can fall behind while the server continues normally.
- `memory-pressure` means more than 256 MiB resident growth in one interval or a heap above 75% of its limit. `cpuCorePct` is CPU relative to one core. `outKBps` is application output in decimal kB/s. Measure actual interface traffic for billing.

## Hosting estimate

A useful first benchmark target is the [Lightsail Linux public IPv4 bundle](https://aws.amazon.com/lightsail/pricing/) at $84/month, with four vCPUs, 16 GB RAM, 320 GB SSD and 6 TB transfer in Northern Virginia. The $44 and $164 bundles are comparison points. Verify sustained performance before selecting one. A single Node process will still stall when one synchronous tick is expensive.

| Average concurrent users, 730 hours | Monthly base per concurrent player | Base per player-hour |
| ---: | ---: | ---: |
| 25 | $3.36 | $0.00460 |
| 50 | $1.68 | $0.00230 |
| 100 | $0.84 | $0.00115 |

For 1,000 distinct monthly players sharing the same $84 instance, the base is $0.084 per account. Actual bills include any backups, tax, extra infrastructure and transfer overages. A peak of 100 people gives no indication how many paid player-hours to divide by.

The mixed test projects to about 1.98 TB/month outbound if sustained continuously. The crowded file-backed sample projects to 5.76 TB/month both ways from 44,194,918 bytes out and 1,847,052 bytes in over 21 seconds. These are application bytes in decimal units before TCP, TLS, connection setup, reconnects and other traffic. [Lightsail transfer rules](https://aws.amazon.com/lightsail/faq/) count both directions toward the allowance and charge for excess outbound traffic, at $0.09/GB in this region. An additional 1,000 billable GB would cost $90. Track the transfer meter even if compute is the first bottleneck.

Including the 38 private visits above raised measured traffic to 48,292,435 bytes out and 1,847,657 in over 21 seconds. Sustaining that rate for 730 hours would use 6.27 TB before network overhead. That already exceeds the bundle. The 300-client run should be budgeted separately from the mixed 100-player scenario.

## Before raising the public cap

1. Replace party-level ownership with explicit seat membership, invitations, access checks, synchronized course choices, per-person payments and reconnect or departure handling. Preserve the current single-orderer flow when companions are NPCs.
2. Exercise hundreds of real seat-level commands, including repeated submissions, conflicting check splits, privacy between guests, connection loss during payment and a rush of simultaneous joins. Keep checking staff outcomes on every socket.
3. Run a full service against file-backed storage on the target machine with latency and slow clients. Trace the longest input, snapshot and serialization stages. Benchmark Godot separately with moving human avatars. Include CPU credits, disk writes, actual transfer and 99th-percentile delays over hours. The short load harness deliberately ends after at most 20 seconds of inputs. A sustained test needs agents that can progress through full orders and checkout.
4. If a single process cannot sustain several busy rooms, assign entire shifts to workers. Keep one writer per shift and transactional settlement for shared balances. More processes must never independently award the same tip or charge the same guest.

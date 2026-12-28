# Runtime architecture

**Package version** [`0.3.0-alpha.3`](ALPHA_3_CHANGES.md) · [December 20 Windows playtest](https://github.com/Maergoth/rro/releases/tag/playtest-50592022433-1) · [Verification and limits](design/PLAYTEST-DEC20.md)

**Career overrides** are defined in [the current implementation guide](CAREER.md). The desktop launcher starts the same game with a persistent local profile or connects to the configured shared world. See the guide for the crew, training, calendar and ability APIs.
**Wire contract:** `rro.v1`  
**Persistence schema:** clean V1, schema 1  
**Client engine:** Godot 4.4.1+  
**Server runtime:** Node.js 24 / strict TypeScript / SQLite

The [Alpha 2 roadmap](ALPHA_ROADMAP.md) targets a single persistent world. The [active checks](ALPHA_BACKLOG.md) cover gameplay and recovery. The save family and wire protocol remain `rro.v1`. Review [world recovery](WORLD_RECOVERY.md) before upgrading a server.

## Product and release boundaries

```mermaid
flowchart TB
  G["Godot desktop client"] -->|"Bearer HTTP"| S["Authoritative V1 server :8788"]
  G -->|"Authenticated WebSocket"| S
  S --> D[("SQLite V1 world")]
  S --> P["Core and seasonal packs"]
```

The [Windows playtest](WINDOWS_RELEASES.md) ships separate client and server launchers. The client resolves the world from the GitHub directory, with a mirror and cached address available. HTTPS and secure WebSocket traffic go to the host through Funnel. The server listens on loopback. The downloader verifies the published asset digests. The server has no Godot client. The Windows client has no world database.

The local [source and Linux launchers](LINUX.md) can start a private server or read a remote origin from `world.cfg`. The [version-tagged archives](WINDOWS_RELEASES.md#version-tagged-v1-distribution) use a separate export workflow.

V1 deliberately has no V0 database migration, route facade, browser client, or save compatibility. Stable V1 IDs begin a new contract.

## Authority model

The client sends intent and presents results. It owns:

- input, camera, local UI state, rendering, animation, and sound;
- local placement previews and pointer modes;
- the visual grammar for each minigame;
- local session-token storage and reconnect presentation.

The server owns:

- account authentication and session expiry;
- the clock, random outcomes, shift state, and snapshot version;
- character attributes, roles, skills, personal inventory/loadouts, money, wages, XP, and ledgers;
- restaurant ownership, applications, construction validation, furniture condition/repair, and resale;
- duty slots, NPC coverage, player presence, parties, tasks, and incidents;
- movement bounds, collision, task claims, phase order, scoring, and consequences;
- sanitation, patience, satisfaction, targeted rivalry rules, furniture effects, review evidence, reviews, and restaurant ecology.

There is no command that accepts a final player score. A work item is created by the server, claimed by a character, resolved through ordered phase actions, scored by the authority, and recorded under an idempotency key.

## Runtime lifecycle

1. The server loads `config/server.v1.json` and all enabled packs from `packages/game-data/manifest.json`.
2. The content compiler resolves role inheritance, validates the base-role workload, and calculates a SHA-256 content hash.
3. SQLite opens with foreign-key enforcement and WAL. A brand-new V1 world is seeded if absent.
4. Seed six countries, 13 regions and 130 NPC restaurants across 650 addresses (20%). A persistent restaurant owns a unique region and cell pair in `district_sites`. A shift references one venue, its staffing plan and at most one `rival_attempts` row. See [S01, S29 and S32–34](design/SERVICE.md) for the boundary between the shared map and private shifts.
5. The default [configuration](../config/server.v1.json) enables `estimateNpcRivals`. Inactive competitors can consume regional demand through estimates. Visiting an idle NPC venue can populate a room already in service. Opening a new work booking and joining an existing shift use different clocks.
6. The HTTP and WebSocket interfaces listen on loopback by default.
7. Active shifts resolve pending player actions, run one simulation tick and publish one periodic snapshot per second by default.
8. Graceful shutdown stops accepting commands, closes sockets, stops simulation timers, closes SQLite, and removes the per-run PID/control markers.

## HTTP surface

Public endpoints are intentionally small:

| Method | Route | Purpose |
|---|---|---|
| GET | `/health` | Protocol, schema, content hash, and uptime |
| POST | `/v1/auth/signup` | Create the account and first draft using username, email and password. The creator asks for a character name. |
| POST | `/v1/auth/login` | Create a bearer session |
| GET | `/v1/content/manifest` | Content compatibility metadata |

Authenticated endpoints cover bootstrap, logout, appearance, skill unlocks, persistent role-inventory catalog/state/purchase/equip/unequip/use, world/region browsing, applications, restaurant founding, layouts/repair, shifts, joining, leaving, and snapshots. Mutating routes validate ownership and domain rules server-side.

### Account roster and wallet

`GET /v1/characters` returns the account's `cashCents`, `selectedId` and character summaries. Post `{ "id": "…" }` to `/v1/characters/select` to switch that session. Both workers must be off shift. A new session defaults to the first character. Other sessions keep their selection. Logging out or changing workers invalidates the old socket.

With no completed character the client opens creation. Returning players see the roster. The [checkout transaction](../apps/server/src/character-checkout.ts) checks the draft revision, name, look and starter choices. Extra workers use `newCharacter: true`. With `enterWorld: true`, checkout records the setup fee and saves the move-in checkpoint. Vehicle selection, the housing map and later shopping are separate steps. A reconnect can resume after the vehicle purchase. Account creation funds the wallet once and waives the first worker’s fee. Each additional worker costs $1,000 on successful creation.

Each worker has separate learned skills, appearance, gear, vehicles and restaurant treasury. [Mastery](../apps/server/src/mastery.ts) sums activity XP by class before awarding a point every 100 XP. All groups in a class expose the same balance. The [shared inspector](../apps/client-godot/scripts/skill_web.gd) counts it once per class and adds personal points earned every 1,000 XP. The server defines 694 single-purchase nodes and their prerequisites. Each original skill counter supplies three linked nodes. The [70 shared passives](../apps/server/src/web-talents.ts) each supply one. A transaction checks the complete prerequisite path and current node state, debits one balance and increments the original counter. This preserves saved skills and their effects. Character level counts learned nodes, including the starter. Equipment uses role level. See [migration and full-tree coverage](../tests/starter-ranks.test.mjs).

The calendar tracks [weekly hardship and bankruptcy](ECONOMY.md#weeks-without-funds) once per account, independently of monthly expenses and restaurant treasuries. Increment the counter every seven consecutive days that the shared wallet stays at zero. Cap it at 12 weeks. A positive wallet balance immediately clears the counter and penalties for every character. Bankruptcy preserves characters, sessions, employment and plot ownership.

SQLite stores one balance per account in `account_wallets`. Guarded triggers keep each worker's `cash_cents` synchronized with it, including legacy debit and payout paths. Read the wallet once when reporting balances. For saves that previously split funds, add each character’s former reserve to the account balance exactly once. Exclude mirrored spendable totals from that sum. Reopening the world preserves the merged balance and roster references.

The [server panel](SERVER_README.md) uses `/v1/local-admin/` for account lookup, grants, moderation, announcements, countdowns and shutdown. All these routes check the loopback peer and the per-process `X-RRO-Control-Token` under `run/`. The token must stay on the host.

Authenticated `/v1/character/notepad` reads and saves private pages. The [phone service](../apps/server/src/phone.ts) checks phone ownership and friendship for messages and rechecks access when loading the feed. Posting a 320 × 180 RGB photo requires a nonce and allows one post every 30 seconds. The newest 12 photos per author persist. Live camera previews and phone games run on the client.

HTTP request bodies are bounded. Authentication tokens are random bearer secrets whose digests—not raw values—are stored in SQLite. Passwords are stored with per-account salted scrypt derivation.

## Realtime contract

After upgrading at `/v1/realtime`, send `{ "type": "auth", "token": "…", "clocked": true, "clientSentMs": 12345 }` within five seconds. Use the client's monotonic millisecond clock for `clientSentMs`. The `ready` reply echoes that value and supplies the server epoch in `serverTime`. Estimate the offset by subtracting the midpoint of the local send and receive times from `serverTime`. Adding that offset to each local input time gives a comparable timestamp across players, even if someone changes their desktop clock.

Send `{ "type": "subscribe", "shiftId": "…", "compact": true }` after authentication. The first snapshot includes the room and collision data. Compact clients keep this layout until the server sends a replacement.

For the baseline clocked protocol, send one `commands` packet at each whole second on the estimated server clock for work recorded strictly before that boundary. Keep inputs at or after the boundary for the next packet, even when a slow render frame spans both intervals. Supply `shiftId`, integer `sentAt` in server epoch milliseconds and an ordered `commands` array of up to 32 inputs. Each input contains a unique `id`, `shiftId`, `type`, `payload` and integer `issuedAt` captured when the player acted. Include `ageMs` in the range 0–1,000 for compatibility.

The host waits 150 ms after the boundary for packets in transit. It checks timestamps against receipt time, subscription time and prior input order, then sorts individual actions across the shift by their accepted time. The first valid action wins each contested ticket or burner. Exact ties keep arrival order and the sender's order within each packet. A late packet can enter the next tick but cannot undo a result. Clock estimates and client-supplied times have limited precision. Validate ownership, phase, availability, timing and scores on the host.

Clocked clients advertising `quickActions` can send an action ahead of the next whole second. [The gateway](../apps/server/src/realtime.ts) uses 50 ms action windows and the same 150 ms grace. Movement-only batches still travel once per second and can settle in one of four slots per second. Pending movement must respect any preceding action deadline. The authoritative world advances once per second. See the [mixed-room timing measurements](performance/DEC20-SOAK.md).

| Constraint | Behavior |
| --- | --- |
| Movement | Sample at 60 Hz. Run-length encode consecutive equal controls as `[dx,dy,frames]` in `payload.runs`. Send cumulative frame index `payload.seq`. Replace the prediction with the host position and replay only frames past `moveSeq`. The host accrues travel through each segment’s accepted end time, even when multiple packets arrive together, and caps stored credit at 75 frames. |
| Collision | The join and layout updates include `layout.collision`. Cells use bits 1, 2, 4 and 8 for solid north, east, south and west edges, and 16 for an unwalkable cell. [Movement](../apps/server/src/movement.ts) checks table shapes and chair clearances separately. Check both faces and move one axis at a time to slide along walls. |
| Activities | An employee receives prepared `steps` for visible tickets. Selecting a ticket previews it. Start queues the claim and opens the first step locally. Inputs advance to the next step while the batch is pending. A failed claim closes only its own activity. Sensing rolls and unattended pan clocks stay private. `kitchen.focus` switches between owned cuts atomically. Each task retains its original heat clock, burner, angle and owner. |
| Feedback | Show progress until the host replies. Allow follow-up steps across packets. On a lost ticket, close its activity, discard queued steps for that ticket and show one warning. Continue resolving unrelated inputs. Reserve performance ratings and review feedback for the shift summary. Keep unearned sensing cues private. |
| Responses | A `commands.ack` contains one result or error per `commandId`. Accept snapshots before or after receipts without rewinding local steps. Clocking out waits for pending inputs for up to four seconds. |

Typical commands include the following.

| Command | Intent |
|---|---|
| `move` | Replay ordered controls against the restaurant's current collision map |
| `task.claim` | Reserve a ticket and record any off-role penalty |
| `task.action` | Score one phase and propagate its effects |
| `guest.challenge` | While visiting a local rival, purchase a visible modifier for a chosen party task, dimension, and intensity |

The server still accepts single `command` messages with `command.ack` for legacy clients, using receipt time. Limit incoming frames to 64 KiB and the connection to 64 inputs per second. Heartbeat pings remove dead clients. Run `node tools/three/order-fixture.mjs --network` after staging Godot to verify collision prediction and reconciliation, three inspections during a delayed ticket claim, a paid order and a single warning when a ticket disappears.

[View the pending ticket bar during a live tasting order](../artwork/review/career-network.png). Recreate the capture with `node tools/three/order-fixture.mjs --network --render`.

## Simulation model

[Crew defaults](../apps/server/src/crew.ts) supply nine positions at player restaurants. [NPC venues](../apps/server/src/npc-venues.ts) can use larger crews. Each accessible bar well adds a bartender position. An employee takes over a slot without restarting service. The live limit is **two authenticated diners per shift**. A shared party still needs one authenticated seat per participant, with separate orders and payments. The [room tests](performance/ROOM-CAPACITY.md) use additional simulated connections to measure load.

Service integrates kitchen capacity, seating, task ownership, guest requests, equipment and incidents. Settlement records wages, XP, itemized expenses, revenue, wear and review evidence. The [daily restaurant bonus](design/PLAYTEST-DEC20.md#daily-service-bonus) counts distinct open time and eligible worker-hours separately from shift pay. NPC restaurants can close and new businesses can take vacant sites.

Room publication yields between groups of recipients. SQLite, settlement and the simulation still share one authority. The [worker comparisons](performance/DEC20-SOAK.md) replay independent CPU work after capture. They do not enable production room workers.

## Persistence

SQLite tables are grouped by domain:

| Domain | Records |
|---|---|
| Identity | accounts, sessions, characters, character attributes |
| Progression | role progress, skill unlocks, character inventory, role loadouts, inventory audit events |
| World | countries, regions, restaurants, applications |
| Construction | floor cells, wall edges, object instances |
| Live service | shifts, duty slots, presences, parties, tasks, incidents |
| Consequence | review evidence, restaurant reviews, ledger entries |
| Reliability | application metadata, idempotent command log |

Both the local game and shared playtest host use a single SQLite world. Keep one server process per world. In addition to the records above it holds private notes, contacts and photos, homes, storage, addresses, vehicle ownership and return points. [Host backups](SERVER_README.md#players-logs-and-saves) must include the complete persistent world. Distributed storage, repair and operational recovery drills remain future work.

## Content architecture

`packages/game-data/manifest.json` selects enabled content packs. The server compiles a single deterministic runtime registry and content hash. Enabled packs can contribute furniture, role equipment and seasonal events. The role resolver supports inheritance for subclasses. At `b825853`, [loadContent](../apps/server/src/content.ts) resolves seven working roles, 88 working-duty activities, 253 furniture entries and 85 equipment entries. [Mastery](../apps/server/src/mastery.ts) also includes active abilities when calculating the skill cap. See [the shift offer contract](CAREER.md#shift-loot) for eligibility, persistence, hourly odds, tip attribution and the shared daily stock transaction.

[Equipment scoring](../apps/server/src/gear-stats.ts) reads owned items in the duty outfit currently worn. The seven four-piece sets each activate once at two distinct pieces. Seven standalone orange items activate individually. The server evaluates both effects against activity tags and step conditions, including work covering another station. Profile skills and the item's theme never gate activation. Combined edition bonuses add at most eight quality per action. Base gear ratings are separate. [Regression tests](../tests/gear-editions.test.mjs) cover cross-station effects, saved outfits and duplicate copies.

Stable IDs are persistent references. Pack order must never be used as identity. A content removal that would orphan a saved reference is a schema/content migration and cannot be shipped as a silent deletion.

[Content checks](CONTENT_PACKS.md) enforce the catalog schema and dependencies, generate server and Godot bindings, and validate existing IDs. Add new content through the existing packs and ship it with the matching client and server.

## Private residences

The [housing service](../apps/server/src/housing.ts) reads the character from the authenticated session. `GET /v1/housing?regionId=…&area=suburb` returns local offers and the character’s actual home. The other areas are `city` and `country`. A preview such as `preview=studio` generates an empty tour without writing a lease or starting a room. Bootstrap includes a short housing summary and invite count.

`POST /v1/housing` accepts a region, the last read version and a housing action. A purchase or lease identifies the listing. A furniture sale identifies a stored item. A save supplies the complete plan. The [validator](../apps/server/src/home-layout.ts) rebuilds footprints, checks the shell and door paths, matches existing IDs against that character’s collection and replaces each `new-` ID with a permanent server ID. Omitted pieces go into storage. The server derives prices and compares them with the client’s quoted transaction amount. The wallet, ownership, layout, bonuses, version and receipt commit together. Stale versions cannot replay a charge.

Home offers include server-calculated [loan terms](../apps/server/src/home-loan.ts) with 20% down, an 8% fixed surcharge on the financed principal and 24 monthly payments. Financed purchases require `payment: "loan"`, the quoted `loanTotalCents` and the signed net wallet change in `expectedCents`. Replacing a home also requires `move: true`. Clearing the old loan, selling the previous property, releasing visits, reassignment and restoring compatible furniture positions share the purchase transaction. Items that do not fit stay in storage. The housing version protects a quoted payoff or move from a simultaneous renewal.

Calendar catch-up processes weekly leases and monthly loans together in due-date order using indexed `due_day` columns. Attribute reads use the saved bonus projection. Neither operation instantiates a room. The [career guide](CAREER.md#find-and-furnish-a-home) covers prices, billing, construction and bonus rules.

### Multiplayer visits

[Visit permissions](../apps/server/src/home-visits.ts) use `GET /v1/housing/visits` for the directory and POST for grants, declines, entry, sync, edits and departure. A friend code only identifies the recipient. The server checks the character, login session, visit ID, owner and current permission. An invite lasts 30 minutes and is consumed on entry. A key survives departure. The eight-guest limit leaves room for the resident. Revocation invalidates the current visit. Ending the lease or selling clears access.

An occupied home has [client-driven sync](../apps/client-godot/scripts/home_session.gd) every 200 ms with at most one pose request outstanding. Responses include the people present and permissions. The full plan is returned on entry, save or a newer version. Visitor snapshots exclude finances and storage. A visitor with move permission can reposition existing items. Server revision checks prevent overwriting someone else's saved layout. A dropped client expires after 20 seconds. Explicit exit frees the local scene and sends a leave request. An empty home has no simulation loop.

### Destinations, streets and landscaping

[Travel](../apps/client-godot/scripts/travel.gd) delays clock-in and dining until arrival. Automatic travel follows the street route and parks the vehicle. Manual travel allows walking and driving. Both modes leave visitors and owners on foot outside a house. Door interaction is required to enter and consume an invitation. A front-door exit releases the interior client and its subscriptions. The restaurant's usual server rules still apply to other players and timed shifts.

* [Addresses](../apps/server/src/district-lots.ts) map the market's coordinates to a 3,000 × 2,240 m district on 20 m lots. Reserving all business cells in order keeps locations stable through closures and openings. Residential sites use opaque IDs, a unique lot and an area. Unauthorized players can see a house from outside without receiving its owner ID or name.
* [Commute](../apps/server/src/commute.ts) serves `POST /v1/commute` for start, nearby chunks and parking. Background buildings are persisted on first exploration as lot, style and story count. Real buildings take precedence. The client receives a district snapshot plus at most nine 160 m chunks per request. It builds nearby blocks progressively and releases distant ones. Traffic, pedestrians, rendering and driving run locally. The server rechecks access on entry.
* **Properties.** Shopping requests add compact parcel, shape and listing records to the same chunks. Only nearby client signs and their hit tests exist in the scene. The quote and final housing transaction recheck dry land, eligibility, address, footprint and price. The server resolves concurrent purchases. A sold parcel disappears from subsequent offers.
* **Home thresholds.** The street and the current home's ground floor share one Godot World3D. The nearest accessible floor streams within 30 m on foot. Passing the door switches controls and cameras. Permissions, editing rights and visitors remain server-side. First-person windows can request nearby street actors through the existing home sync at most once per second. The server uses the home's saved lot as the center. Local traffic outside visible windows runs at up to 20 Hz.
* [Street presence](../apps/server/src/street-presence.ts) uses smaller 40 m blocks. It shares visible players in the current block and its eight neighbors. Entries expire after five seconds. Presence can also refresh access to homes. The saved return point is separate from temporary presence and the parked vehicle.
* [Shared rides](../apps/server/src/shared-ride.ts) validate the driver, passenger and vehicle. A nearby pedestrian can request a ride from a stopped driver. The driver alone sends motion. The passenger can operate their own door and glass, radio and climate controls. Clients interpolate motion and draw their own instruments.
* Curb parking and a resident's own garage are checked server-side and saved per character and selected vehicle. Free drive resumes saved parking in the region. A trip from a distant address brings the vehicle to a nearby curb. This feature does not change the commute XP calculation.
* [Exterior](../apps/server/src/exterior.ts) uses GET and POST on `/v1/exterior` with property kind and ID. Each design has a separate revision, roof and colors. Home lots contain one to four adjoining 14 × 14 squares and allow 24 ornaments per square. Restaurant yards allow 24 ornaments across a 12 × 5 grid. The address list carries only home finishes. Nearby street snapshots include compressed paving runs and decorations keyed to the garden revision. The server validates the owner or tenant, positions, uniqueness, entrances, driveway, colors and rotation. A rental conversion preserves the site. Exterior decoration and restaurant service patio equipment have independent limits.
* [Finish definitions](../apps/server/src/finishes.ts) feed construction and housing. Run `node tools/three/finish-catalog.mjs` to regenerate the Godot catalog after changes. The renderer reuses meshes per finish and batches tiles. [NPC dining palettes](../apps/client-godot/scripts/venue_finishes.gd) choose coordinated materials when building a scene. This keeps saved plans, floor functions, appraisals and player edits intact.

### Housing regression checks

Build the server, then run `node --test tests/housing.test.mjs tests/home-visits.test.mjs tests/commute.test.mjs tests/finishes.test.mjs`. Set `GODOT` to the Godot console binary. Each integration test runs against a temporary local HTTP server and in-memory database.

* `node tools/three/check-housing-live.mjs` exercises rent, purchase, landscaping, indoor finishes, furniture storage and a separate restaurant treasury.
* `node tools/three/check-house-route.mjs` starts at a for-sale sign, tours and buys a cottage, moves an exterior wall and garage door, backs a wagon into the garage and reconnects. It checks that the saved door still opens into the same room and that walking out preserves the street and parking.
* `node tools/three/check-home-visits.mjs` connects two clients to check entry, presence, furniture rights and revocation.
* `node tools/three/check-commute-live.mjs` exercises travel choices, parking, a restaurant exterior and a guest round trip from the street to an NPC restaurant and home. It checks that the old scene and subscription are released. Append `--capture` for Vulkan images.
* `node tools/three/check-shared-ride.mjs` exercises the crew ride path. Use `--directory` for a street request and the phone. With no capture directory both checks run headlessly.

For offline replays generate fixtures with `node tools/three/home-fixtures.mjs`. Run Godot with `--headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-home-builder.gd`. The same command accepts `check-housing-ui.gd`, `check-restaurant-placement.gd`, `check-back-navigation.gd`, `check-finishes.gd` and `check-commute-street.gd`.

## Modular builder

The restaurant is persisted as simulation primitives, not a background image:

- floor cells include surface and room tag;
- wall-edge records represent walls, doors, and arches;
- object instances reference stable furniture IDs, coordinates, footprint, condition/wear, and one of four rotations;
- the server validates plot bounds, overlap, affordability, ownership, resale and repair;
- a pure bounded aggregator turns the current mixed-condition inventory into rating, happiness, cleaning/reliability, role/service and operating-economy effects with duplicate tapering;
- add-ons increase the editable parcel within hard limits.

The Godot canvas provides explicit pointer, floor, wall/opening, object, drag, and rotation modes. The active scope covers placement, collision, prices, limits and persistence. Utility routing and permit simulation are outside this milestone.

## Repository boundaries

```text
apps/client-godot/     Native presentation and interaction client
apps/server/           Authoritative HTTP/WebSocket simulation service
packages/game-data/    Versioned core and seasonal definitions
config/                Runtime configuration
launchers/windows-v1/  Version-tagged HTA/VBS controls
tools/three/           Playtest launchers, staging and integration checks
tests/                 Content and server integration coverage
tools/                 Generators, analyzers, and release packaging
planning/              Assignable Alpha 2 backlog
docs/                  Design, runbooks, gates, and ADRs
legacy/                Audit-only V0 material; never packaged
```

Dependencies point inward from runtime adapters toward domain code and stable data. The client never reads SQLite. Content code does not call UI code. Layout mutations go through the server. Release tooling treats runtime artifacts as independent products.

## Verification and release

`npm run verify` regenerates data and backlog outputs, validates game data and artwork coverage, runs GDScript checks, builds the TypeScript server and executes the Node test suite. [CI](../.github/workflows/ci.yml) also checks generated files and imports Godot on Linux and Windows.

Promote verified changes from `develop` through `test` to `master`. Pushes of the same commit queue together. A promotion can reuse a successful CI push from these branches only when GitHub reports both platform jobs passed on that exact SHA. The run summary links to the original checks. Missing evidence, a failed run or a new SHA triggers fresh validation. Pull requests and feature branches run their own checks. To force a fresh matrix, select **Actions → CI → Run workflow** and choose a branch. The [Windows playtest workflow](../.github/workflows/playtest-windows.yml) still builds and smoke-tests both clients and the server on gameplay updates to `master`.

The local release script refuses to label client source as a runnable game. If a real Godot export is absent, it emits `RRO-Godot-Client-Source-…zip`; only a present export produces `RRO-Game-Client-…zip`.

## Alpha 2 evolution rule

Keep the shared simulation on one host until the measurements justify a split. Changes must preserve the following behavior.

- server authority and idempotency;
- evidence-backed money and reviews;
- stable content IDs and explicit migrations;
- one-hour increments, civil month boundaries and NPC operation on unstaffed open days
- NPC-to-player role handoff;
- role responsibility and recoverable failure;
- local-world support through an adapter rather than a second ruleset.

Use the [acceptance checks](ALPHA_BACKLOG.md) to test the resulting behavior in a shared world.

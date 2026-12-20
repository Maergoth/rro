# Runtime architecture

**Baseline:** `1.0.0-alpha.2`

**Career overrides** are defined in [the current implementation guide](CAREER.md). The desktop launcher starts the same game with a persistent local profile or connects to the configured shared world. See the guide for the crew, training, calendar and ability APIs.
**Wire contract:** `rro.v1`  
**Persistence schema:** clean V1, schema 1  
**Client engine:** Godot 4.4.1+  
**Server runtime:** Node.js 24 / strict TypeScript / SQLite

This document describes the source that exists now. The team-scale V2 service decomposition is planned in `V2_AAA_ROADMAP.md` and `planning/v2-backlog.json`.

## Product and release boundaries

```mermaid
flowchart TB
  G["Godot desktop client"] -->|"Bearer HTTP"| S["Authoritative V1 server :8788"]
  G -->|"Authenticated WebSocket"| S
  S --> D[("SQLite V1 world")]
  S --> P["Core and seasonal packs"]
```

The client, server, source repository, and production plan are separate artifacts. The standalone server contains no Godot project or client executable. The game-client package contains no server implementation or database. The source archive contains both development trees but excludes the audit-only `legacy/` tree.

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
4. Seed six countries, 13 regions and 130 NPC restaurants across 650 addresses (20%). A persistent restaurant owns a unique region and cell pair in `district_sites`. A shift references one house, ten working seats and at most one `rival_attempts` row. See [S01, S29 and S32–34](design/SERVICE.md) for the boundary between the shared map and private shifts.
5. With `autoOpenNpcShifts`, one public NPC-covered shift opens in each region.
6. The HTTP and WebSocket interfaces listen on loopback by default.
7. Active shifts resolve pending player actions, run one simulation tick and publish one periodic snapshot per second by default.
8. Graceful shutdown stops accepting commands, closes sockets, stops simulation timers, closes SQLite, and removes the per-run PID/control markers.

## HTTP surface

Public endpoints are intentionally small:

| Method | Route | Purpose |
|---|---|---|
| GET | `/health` | Protocol, schema, content hash, and uptime |
| POST | `/v1/auth/signup` | Create a local account and character awaiting appearance and starting choices |
| POST | `/v1/auth/login` | Create a bearer session |
| GET | `/v1/content/manifest` | Content compatibility metadata |

Authenticated endpoints cover bootstrap, logout, appearance, skill unlocks, persistent role-inventory catalog/state/purchase/equip/unequip/use, world/region browsing, applications, restaurant founding, layouts/repair, shifts, joining, leaving, and snapshots. Mutating routes validate ownership and domain rules server-side.

### Account roster and wallet

`GET /v1/characters` returns the account's `cashCents`, `selectedId` and character summaries. Post `{ "id": "…" }` to `/v1/characters/select` to switch that session. Both workers must be off shift. A new session defaults to the first character. Other sessions keep their selection. Logging out or changing workers invalidates the old socket.

Draft an extra character locally and submit `newCharacter: true` with the completed build at `/v1/character/checkout`. The server creates the worker, buys gear and selects that worker in one transaction. A late error rolls everything back. Account signup funds the wallet once and waives the first worker’s creation fee. Subsequent workers pay $1,000 at successful checkout. Skills, appearances, equipment, vehicles and restaurant treasuries remain separate. Every character has access to the whole account balance. Earnings credit the same wallet that pays for all workers’ purchases and bills.

The calendar tracks [weekly hardship and bankruptcy](ECONOMY.md#weeks-without-funds) once per account, independently of monthly expenses and restaurant treasuries. Increment the counter every seven consecutive days that the shared wallet stays at zero. Cap it at 12 weeks. A positive wallet balance immediately clears the counter and penalties for every character. Bankruptcy preserves characters, sessions, employment and plot ownership.

SQLite stores one balance per account in `account_wallets`. Guarded triggers keep each worker's `cash_cents` synchronized with it, including legacy debit and payout paths. Read the wallet once when reporting balances. For saves that previously split funds, add each character’s former reserve to the account balance exactly once. Exclude mirrored spendable totals from that sum. Reopening the world preserves the merged balance and roster references.

`POST /v1/local-admin/shutdown` is not a gameplay API. It accepts only loopback requests carrying the random `X-RRO-Control-Token` written for that process under `run/`.

HTTP request bodies are bounded. Authentication tokens are random bearer secrets whose digests—not raw values—are stored in SQLite. Passwords are stored with per-account salted scrypt derivation.

## Realtime contract

After upgrading at `/v1/realtime`, send `{ "type": "auth", "token": "…", "clocked": true, "clientSentMs": 12345 }` within five seconds. Use the client's monotonic millisecond clock for `clientSentMs`. The `ready` reply echoes that value and supplies the server epoch in `serverTime`. Estimate the offset by subtracting the midpoint of the local send and receive times from `serverTime`. Adding that offset to each local input time gives a comparable timestamp across players, even if someone changes their desktop clock.

Send `{ "type": "subscribe", "shiftId": "…", "compact": true }` after authentication. The first snapshot includes the room and collision data. Compact clients keep this layout until the server sends a replacement.

At each whole second on the estimated server clock, send one `commands` packet for work recorded strictly before that boundary. Keep inputs at or after the boundary for the next packet, even when a slow render frame spans both intervals. Supply `shiftId`, integer `sentAt` in server epoch milliseconds and an ordered `commands` array of up to 32 inputs. Each input contains a unique `id`, `shiftId`, `type`, `payload` and integer `issuedAt` captured when the player acted. Include `ageMs` in the range 0–1,000 for compatibility.

The host waits 150 ms after the boundary for packets in transit. It checks timestamps against receipt time, subscription time and prior input order, then sorts individual actions across the shift by their accepted time. The first valid action wins each contested ticket or burner. Exact ties keep arrival order and the sender's order within each packet. A late packet can enter the next tick but cannot undo a result. Clock estimates and client-supplied times have limited precision. Validate ownership, phase, availability, timing and scores on the host.

Clocked clients advertising `quickActions` can send an action ahead of the next whole second. [The gateway](../apps/server/src/realtime.ts) uses 50 ms action windows and the same 150 ms grace. Movement-only batches still travel once per second and can settle in one of four slots per second. Pending movement must respect any preceding action deadline. The authoritative world advances once per second. See the [mixed-room timing measurements](performance/DEC20-SOAK.md).

| Constraint | Behavior |
| --- | --- |
| Movement | Sample at 60 Hz. Run-length encode consecutive equal controls as `[dx,dy,frames]` in `payload.runs`. Send cumulative frame index `payload.seq`. Replace the prediction with the host position and replay only frames past `moveSeq`. The host accrues travel through each segment’s accepted end time, even when multiple packets arrive together, and caps stored credit at 75 frames. |
| Collision | The join and layout updates include `layout.collision`. Cells use bits 1, 2, 4 and 8 for solid north, east, south and west edges, and 16 for an unwalkable cell. Furniture supplies padded rectangles. Check both faces and move one axis at a time to slide along walls. |
| Activities | An employee receives prepared `steps` for visible tickets. Selecting a ticket previews it. Start queues the claim and opens the first step locally. Inputs advance to the next step while the batch is pending. A failed claim closes only its own activity. Sensing rolls and unattended pan clocks stay private. `kitchen.focus` switches between owned cuts atomically. Each task retains its original heat clock, burner, angle and owner. |
| Feedback | Show a small progress bar for non-movement actions until the host replies. Allow follow-up steps across packets. On a lost ticket, close its activity, discard queued steps for that ticket and show one warning. Continue resolving unrelated inputs. Private `assessment` receipts feed **My scores**. Reconstruct `scorecard` from finished actions on reconnect. Never include unearned sensing cues. |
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

An open restaurant is a shared crewed system:

- seven role duty slots remain covered by NPC simulation until claimed;
- an employee join transfers a selected slot without resetting the restaurant;
- guests become physical parties and can spend earnings on same-region, task-targeted, capped challenges with visible counterplay;
- each role receives work in `now`, `next`, `prevent`, and `admin` lanes;
- every activity has three phases and maps to one of 12 reusable minigame grammars;
- incidents create spatial or operational debt rather than a detached popup;
- placed furniture changes arrival satisfaction, role/task support, review baselines and effective public rating;
- shift settlement writes wages, XP, furniture-adjusted revenue, itemized upkeep/cleaning/repair reserve, wear transitions, reviews, and viability effects;
- unsuccessful NPC restaurants can close permanently, and underserved regions can spawn replacements.

The current tick is a production-oriented vertical-slice loop, not a horizontally scalable MMO shard. V2 adds isolated shift workers, regional routing, interest management, deltas, deterministic replay, and hosted datastores.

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

The database is a single-player/local-world storage choice. It is not the V2 hosted datastore. V1 production promotion still requires forward migrations, verified backups/restores, corruption repair, retention, and upgrade tests.

## Content architecture

`packages/game-data/manifest.json` selects enabled content packs. The server compiles a single deterministic runtime registry and content hash. Today, enabled packs can contribute furniture, role equipment and seasonal events. The role resolver supports inheritance for subclasses. Generated core data supplies 196 skill nodes, 89 activities, construction surfaces, avatar palettes, a 229-item furniture registry, 80 equipment entries spanning six personal shop items, 39 shared supplies and 35 limited editions. See [the shift offer contract](CAREER.md#shift-loot) for eligibility, persistence, hourly odds, tip attribution and the shared daily stock transaction.

[Equipment scoring](../apps/server/src/gear-stats.ts) reads owned items in the duty outfit currently worn. The seven four-piece sets each activate once at two distinct pieces. Seven standalone orange items activate individually. The server evaluates both effects against activity tags and step conditions, including work covering another station. Profile skills and the item's theme never gate activation. Combined edition bonuses add at most eight quality per action. Base gear ratings are separate. [Regression tests](../tests/gear-editions.test.mjs) cover cross-station effects, saved outfits and duplicate copies.

Stable IDs are persistent references. Pack order must never be used as identity. A content removal that would orphan a saved reference is a schema/content migration and cannot be shipped as a silent deletion.

The V2 content SDK/compiler must add JSON schemas, dependency declarations, generated Godot bindings, asset bundles, localization, entitlement rules, signature verification, activation/rollback, and compatibility windows.

## Private residences

The [housing service](../apps/server/src/housing.ts) reads the character from the authenticated session. `GET /v1/housing?regionId=…&area=suburb` returns local offers and the character’s actual home. The other areas are `city` and `country`. A preview such as `preview=studio` generates an empty tour without writing a lease or starting a room. Bootstrap includes a short housing summary and invite count.

`POST /v1/housing` accepts a region, the last read version and a housing action. A purchase or lease identifies the listing. A furniture sale identifies a stored item. A save supplies the complete plan. The [validator](../apps/server/src/home-layout.ts) rebuilds footprints, checks the shell and door paths, matches existing IDs against that character’s collection and replaces each `new-` ID with a permanent server ID. Omitted pieces go into storage. The server derives prices and compares them with the client’s quoted transaction amount. The wallet, ownership, layout, bonuses, version and receipt commit together. Stale versions cannot replay a charge.

Home offers include server-calculated [loan terms](../apps/server/src/home-loan.ts). Financed purchases require `payment: "loan"`, the quoted `loanTotalCents` and the signed net wallet change in `expectedCents`. Replacing a home also requires `move: true`. Clearing the old loan, selling the previous property, releasing visits, reassignment and restoring compatible furniture positions share the purchase transaction. The housing version protects a quoted payoff or move from a simultaneous renewal.

Calendar catch-up processes weekly leases and monthly loans together in due-date order using indexed `due_day` columns. Attribute reads use the saved bonus projection. Neither operation instantiates a room. The [career guide](CAREER.md#find-and-furnish-a-home) covers prices, billing, construction and bonus rules.

### Multiplayer visits

[Visit permissions](../apps/server/src/home-visits.ts) use `GET /v1/housing/visits` for the directory and POST for grants, declines, entry, sync, edits and departure. A friend code only identifies the recipient. The server checks the character, login session, visit ID, owner and current permission. An invite lasts 30 minutes and is consumed on entry. A key survives departure. The eight-guest limit leaves room for the resident. Revocation invalidates the current visit. Ending the lease or selling clears access.

An occupied home has [client-driven sync](../apps/client-godot/scripts/home_session.gd) every 200 ms with at most one pose request outstanding. Responses include the people present and permissions. The full plan is returned on entry, save or a newer version. Visitor snapshots exclude finances and storage. A visitor with move permission can reposition existing items. Server revision checks prevent overwriting someone else's saved layout. A dropped client expires after 20 seconds. Explicit exit frees the local scene and sends a leave request. An empty home has no simulation loop.

### Destinations, streets and landscaping

[Travel](../apps/client-godot/scripts/travel.gd) delays clock-in, dining and home entry until arrival. Skip invokes the destination directly. Automatic follows a street route, parks and waits for acknowledgement. Manual allows walking and driving. A front-door exit releases the interior client and its subscriptions. The restaurant's usual server rules still apply to other players and timed shifts.

* [Addresses](../apps/server/src/district-lots.ts) map the market's coordinates to a 3,000 × 2,240 m district on 20 m lots. Reserving all business cells in order keeps locations stable through closures and openings. Residential sites use opaque IDs, a unique lot and an area. Unauthorized players can see a house from outside without receiving its owner ID or name.
* [Commute](../apps/server/src/commute.ts) serves `POST /v1/commute` for start, nearby chunks and parking. Background buildings are persisted on first exploration as lot, style and story count. Real buildings take precedence. The client receives a district snapshot plus at most nine 160 m chunks per request. It builds nearby blocks progressively and releases distant ones. Street movement runs locally. Exterior lights, weather and business availability reflect the snapshot at trip start. Access and service are checked again on entry. There is no moving traffic, shared outdoor avatar simulation or road between regions.
* Curb parking and a resident's own garage are checked server-side and saved per character and selected vehicle. Free drive resumes saved parking in the region. A trip from a distant address brings the vehicle to a nearby curb. This feature does not change the commute XP calculation.
* [Exterior](../apps/server/src/exterior.ts) uses GET and POST on `/v1/exterior` with property kind and ID. Each design has a separate revision, a roof, colors, a 12 × 5 yard surface grid and up to 24 ornaments. The server validates the owner or tenant, positions, uniqueness, entrances, driveway, colors and rotation. A rental conversion preserves the site. Exterior decoration and restaurant service patio equipment have independent limits.
* [Finish definitions](../apps/server/src/finishes.ts) feed construction and housing. Run `node tools/three/finish-catalog.mjs` to regenerate the Godot catalog after changes. The renderer reuses meshes per finish and batches tiles. [NPC dining palettes](../apps/client-godot/scripts/venue_finishes.gd) choose coordinated materials when building a scene. This keeps saved plans, floor functions, appraisals and player edits intact.

### Housing regression checks

Build the server, then run `node --test tests/housing.test.mjs tests/home-visits.test.mjs tests/commute.test.mjs tests/finishes.test.mjs`. Set `GODOT` to the Godot console binary. Each integration test runs against a temporary local HTTP server and in-memory database.

* `node tools/three/check-housing-live.mjs` exercises rent, purchase, landscaping, indoor finishes, furniture storage and a separate restaurant treasury.
* `node tools/three/check-home-visits.mjs` connects two clients to check entry, presence, furniture rights and revocation.
* `node tools/three/check-commute-live.mjs` exercises travel choices, parking, a restaurant exterior and a guest round trip from the street to an NPC restaurant and home. It checks that the old scene and subscription are released. Append `--capture` for OpenGL images.

For offline replays generate fixtures with `node tools/three/home-fixtures.mjs`. Run Godot with `--headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-home-builder.gd`. The same command accepts `check-housing-ui.gd`, `check-restaurant-placement.gd`, `check-back-navigation.gd`, `check-finishes.gd` and `check-commute-street.gd`.

## Modular builder

The restaurant is persisted as simulation primitives, not a background image:

- floor cells include surface and room tag;
- wall-edge records represent walls, doors, and arches;
- object instances reference stable furniture IDs, coordinates, footprint, condition/wear, and one of four rotations;
- the server validates plot bounds, overlap, affordability, ownership, resale and repair;
- a pure bounded aggregator turns the current mixed-condition inventory into rating, happiness, cleaning/reliability, role/service and operating-economy effects with duplicate tapering;
- add-ons increase the editable parcel within hard limits.

The Godot canvas provides explicit pointer, floor, wall/opening, object, drag, and rotation modes. Utilities, egress/code compliance, flow heatmaps, undo/history, and multi-user blueprint editing remain V2 work.

## Repository boundaries

```text
apps/client-godot/     Native presentation and interaction client
apps/server/           Authoritative HTTP/WebSocket simulation service
packages/game-data/    Versioned core and seasonal definitions
config/                Runtime configuration
launchers/windows-v1/  Console-free player/server controls
tests/                 Content and server integration coverage
tools/                 Generators, analyzers, and release packaging
planning/              Assignable V2 backlog
docs/                  Design, runbooks, gates, and ADRs
legacy/                Audit-only V0 material; never packaged
```

Dependencies point inward from runtime adapters toward domain code and stable data. The client never reads SQLite. Content code does not call UI code. Layout mutations go through the server. Release tooling treats runtime artifacts as independent products.

## Verification and release

`npm run verify` regenerates deterministic data/backlog outputs, validates game data and explicit artwork coverage, runs full GDScript static analysis, strict-checks TypeScript, builds the server, and executes 29 integration tests. Godot 4.4.1 Linux headless import, main-scene launch, and Windows client export are recorded for alpha 2. CI repeats real editor imports on Linux/Windows; tagged release CI installs Windows export templates and exports the native client before packaging.

The local release script refuses to label client source as a runnable game. If a real Godot export is absent, it emits `RRO-Godot-Client-Source-…zip`; only a present export produces `RRO-Game-Client-…zip`.

## V2 evolution rule

V2 replaces deployment topology, not the core hospitality model. Every extracted service must preserve:

- server authority and idempotency;
- evidence-backed money and reviews;
- stable content IDs and explicit migrations;
- one-hour increments, civil month boundaries and NPC operation on unstaffed open days
- NPC-to-player role handoff;
- role responsibility and recoverable failure;
- local-world support through an adapter rather than a second ruleset.

Service-boundary, migration, networking, security, observability, and operations tasks are enumerated in `V2_TEAM_BACKLOG.md`.

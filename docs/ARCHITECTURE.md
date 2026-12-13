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

Draft an extra character locally and submit `newCharacter: true` with the completed build at `/v1/character/checkout`. The server creates the worker, buys gear and selects that worker in one transaction. A late error rolls everything back. Account signup funds the wallet once. Skills, appearances, equipment, vehicles and restaurant treasuries remain separate. Each month's expenses are charged per worker before the shared closing balance determines employee solvency. Resetting one worker in a roster preserves the wallet. A single-character career retains the original full restart.

SQLite stores one balance per account in `account_wallets`. Guarded triggers keep each worker's `cash_cents` synchronized with it, including legacy debit and payout paths. Read the wallet once when reporting balances. Never sum character mirrors. Opening an old world preserves its funds and roster references and checks foreign keys before committing the upgrade.

`POST /v1/local-admin/shutdown` is not a gameplay API. It accepts only loopback requests carrying the random `X-RRO-Control-Token` written for that process under `run/`.

HTTP request bodies are bounded. Authentication tokens are random bearer secrets whose digests—not raw values—are stored in SQLite. Passwords are stored with per-account salted scrypt derivation.

## Realtime contract

After upgrading at `/v1/realtime`, send `{ "type": "auth", "token": "…", "clocked": true, "clientSentMs": 12345 }` within five seconds. Use the client's monotonic millisecond clock for `clientSentMs`. The `ready` reply echoes that value and supplies the server epoch in `serverTime`. Estimate the offset by subtracting the midpoint of the local send and receive times from `serverTime`. Adding that offset to each local input time gives a comparable timestamp across players, even if someone changes their desktop clock.

Send `{ "type": "subscribe", "shiftId": "…", "compact": true }` after authentication. The first snapshot includes the room and collision data. Compact clients keep this layout until the server sends a replacement.

At each whole second on the estimated server clock, send one `commands` packet for work recorded strictly before that boundary. Keep inputs at or after the boundary for the next packet, even when a slow render frame spans both intervals. Supply `shiftId`, integer `sentAt` in server epoch milliseconds and an ordered `commands` array of up to 32 inputs. Each input contains a unique `id`, `shiftId`, `type`, `payload` and integer `issuedAt` captured when the player acted. Include `ageMs` in the range 0–1,000 for compatibility.

The host waits 150 ms after the boundary for packets in transit. It checks timestamps against receipt time, subscription time and prior input order, then sorts individual actions across the shift by their accepted time. The first valid action wins each contested ticket or burner. Exact ties keep arrival order and the sender's order within each packet. A late packet can enter the next tick but cannot undo a result. Clock estimates and client-supplied times have limited precision. Validate ownership, phase, availability, timing and scores on the host.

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

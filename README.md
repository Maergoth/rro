# Rush & Revenue Online

Rush & Revenue Online is a native restaurant MMORPG in development. Choose a region and a hospitality role, join a live shift, dine as a guest, or build and run a restaurant. This is the `rro.v1` source alpha, version `1.0.0-alpha.2`. The TypeScript server owns the simulation. The staged Godot client opens shifts in 3D. Choose **Overhead floor** to return to the grid.

## Restaurant operations

**[Browse the illustrated supply book](artwork/supplies.html)** from the checkout or extracted source. There are **252 new families, 18 departments and 1,512 variants**. Search by name, code or stat and choose one of the six designs. Filter **Active in game** for 31 purchasable families or **Staff animation preview** for seven cleaning interactions. The other 221 families have review models and proposed effects. See the [opening checklist](planning/OPENING_LIST.md) and [existing furniture and equipment](artwork/directory.html) together.

![Catering vans by price and style](artwork/review/van-tiers.png)

- [Open the 3D supplier viewer on Windows](artwork/3d/Restaurant%20supply.cmd). Select an item and a price, then **Inspect selection**. Rotate with Q or E or drag to orbit. Try O004 for vans, O177 for sponges, O184 for string mops and O190 for upright vacuums. The studio uses Godot 4.4.1.
- [Inspect the same meshes in Blender](artwork/3d/Inspect%20suppliers%20in%20Blender.cmd). Hover over the viewport. **Ctrl Shift F** finds a family. **Page Up** and **Page Down** change collections. Or open [RRO-Operations.blend](artwork/source/RRO-Operations.blend) and toggle collections in the Outliner. Save artist changes in a separate working file before regenerating the catalog.
- [Try the opening shift](docs/OPERATIONS.md). The game uses the player's wallet for role gear and the restaurant treasury for the fleet, display vehicles, signs and cleaning tools. The offline supplier viewer never spends live funds.

## Character creator

**[Open the Fine contour character creator on Windows](artwork/3d/Create%20character.cmd)** from a local checkout, or run `godot --path artwork/3d res://fitting.tscn` with Godot 4.4.1. [Edit the shared rig in Blender](artwork/source/RRO-Fine-Contour.blend). The same creator opens after signup and from the game’s home screen.

![Full character and portrait in the Fine contour creator](artwork/review/creator.png)

1. Choose **Faces** to compare faces 01 through 20, then choose a build, one of 14 skin tones and optional facial hair. **Hair** displays all twenty cuts and a shaved option. Set the two hair colors independently of the uniform. Head size stays at 150%.
2. **Clothes** changes shirts, aprons, trousers, shoes, accessories and the two uniform colors. In the game, **Shop** draws from the same $35,000 starting balance as the role inventory. Pick a role, check the required level, buy and equip. Purchases save immediately. The standalone studio has separate local practice funds and one saved appearance.
3. Inspect **Both sides** and **Torso**. Pause **Walk** near the widest stride and switch aprons. Try **Reach** from the side, then **Game angle** beside F048. Drag to orbit, scroll to zoom, right-drag vertically to pan, Q or E to turn and Space for the turntable.
4. The [61 parts](artwork/3d/wardrobe/index.json) share one skeleton per character. Follow [the wardrobe handoff](docs/MODEL_HANDOFF.md#fine-contour-wardrobe) for the UV paint, garment boundaries, verification and next client steps.

[Walk cycle with and without a tray](artwork/review/walk.mp4) · [All faces](artwork/review/faces.png) · [Hair](artwork/review/hairstyles.png) · [Profile](artwork/review/profile-detail.png) · [Two hair colors](artwork/review/hair-color.png) · [Shop](artwork/review/starting-shop.png) · [Mop grip](artwork/review/mopping.png)

### Compare furniture and test interactions

**[Open the Blender library](artwork/source/RRO-Model-Library.blend)** or **[launch the 3D model studio on Windows](artwork/3d/Play%20Model%20Studio.cmd)** from a local checkout. The studio uses Godot 4.4.1. You can also open [project.godot](artwork/3d/project.godot) and press F5. The [coding handoff](docs/MODEL_HANDOFF.md) covers the scene, tools, seating, equipment, tests and remaining multiplayer work.

![Paired furniture designs at a common scale](artwork/review/compare-tiers.png)

In **Blender**, press Space in scene 01 to see a guest bend, sit, move the chair and stand. Switch to scene 02 and press Home to see the library. In **Godot**, try F066 for a single chair, F003 for a booth and F215 for a desk. Click Replay, drag to orbit or press Q and E to inspect the four sides. Select I019 and change the uniform to see equipment follow the body.

Select **Compare tiers** or press C outside the search box. Compare A and B at one scale, show the original and event pieces with **Show all**, and try **Blind test** to judge visual progression before revealing prices. Left and right change families, Q and E rotate the group, B cycles the blind test and Escape returns. The [61 groups](artwork/3d/families.json) include 30 furniture families with six collections apiece.

Choose **Kitchen actions**, **Tongs** or a model under **Work stations**. Press A to cycle the selected station's actions. Try F133 for prep, plating and garnish, F027 for a pancake flip, F034 for washing, F024 for the till and F005 for the bell.

The [model catalog](artwork/3d/models/catalog.json) has **607 GLBs** covering 377 directory entries, 229 alternate furniture designs and one station prop, T001. The 377 entries include 229 furniture definitions, 47 construction pieces, 45 inventory items, 36 props and 20 rigged staff. The 40 activity and skill symbols and ten original 2D graphics stay in the image set. The creator has its own index.

### Prices, effects and 2D references

**[Browse the item directory](artwork/directory.html)** in a local checkout or extracted branch. Search by name, ID, role, stat, utility or activity. Select an item for artwork, prices, placement and effects. Try **F057** for both furniture designs, **I019** to equip a server, or **B010** for the proposed effects of kitchen rubber. Save favorites in your browser and compare up to three entries side by side.

The directory has 397 catalog entries across furniture, inventory, construction and props. It also includes 20 staff and outfit combinations and 10 original graphics. Shared items appear once. F and I numbers match the production list. B, P, C and V numbers are directory references only. Use the underlying IDs in game code.

**[Open the offline art preview](artwork/index.html)** from a full local checkout or an extracted source ZIP. On GitHub, download the branch ZIP first. Keep the folder structure intact. No server or account is required.

- **Crew** lets you swap equipment across seven roles, change staff, uniforms and colors, and inspect the result from the front or four isometric directions.
- **Room** compares six furniture collections in the same 10 × 8 layout. Try Essential on concrete, then Precision on patterned cement. Switch just the finish to see a second design at the same price. The room subtotal excludes walls.
- **Furniture** lets you search all 229 IDs, rotate the model, swap its design and view the current overhead image. **Construction** compares floors, openings and utilities. **Props** shows service, map and progression art.

![Isometric dining room in the offline art preview](artwork/review/dining-room.png)

[Compare price tiers](artwork/review/tiers.png) · [Dining and service](artwork/review/dining.png) · [Kitchen](artwork/review/kitchen.png) · [Utility and storage](artwork/review/utility.png)

[Wardrobe preview](artwork/review/wardrobe.png) · [Full production list](planning/SPRITE_LIST.md) · [Object and UI inventory](docs/ART_INVENTORY.md) · [Sprite specification](docs/SPRITE_SPEC.md) · [Detailed engineering plan](docs/IMPLEMENTATION_PLAN.md)

### What is delivered

This branch contains **3,668 validated game PNGs**. The count excludes reference materials, screenshots and the ten existing SVGs. The [August recovery audit](docs/PRODUCTION_AUDIT_AND_ROADMAP.md) describes the historical starting point. This pass keeps its 20 furniture sprites and supplies new work for the missing entries.

| Art set | PNGs | Coverage and manifest |
|---|---:|---|
| 229 overhead pieces and 45 inventory icons | 274 | [Client manifest](planning/sprite-manifest.json). Imported and resolved in Godot 4.4.1 with no fallback for known items. |
| 229 furniture IDs × two designs × four directions | 1,832 | [Isometric manifest](planning/isometric-manifest.json). Distinct rendered views and ground anchors. |
| 12 floors, 6 wall materials × 5 opening types × 4 directions, 5 utilities × 4 directions | 152 | [Construction manifest](planning/construction-manifest.json). Fixed 128 × 64 diamond grid. |
| 4 people × 5 uniforms × 6 palettes × 5 views | 600 | [Character manifest](planning/character-manifest.json). Standing bodies for the loadout and restaurant. |
| 31 equippable items | 734 | 3,100 person, uniform, item and view combinations. Shared images cover 2,616 visible combinations. The body fully hides the other 484. All 620 front combinations are visible. Each of the 14 consumables has an icon and a separate GLB. |
| Food, service, map, tasks and skills | 76 | [Prop manifest](planning/prop-manifest.json). Twelve symbols cover 89 activities and 28 group badges cover 196 skills. |

The overhead and inventory PNGs live in `apps/client-godot/assets/`. The isometric PNGs in `artwork/` remain useful for comparisons and thumbnails. Use the GLBs for the new restaurant view and the rigged wardrobe preview. Neither review tool connects to player accounts or saves.

## Coding agent handoff

Work from `agent/sprite-catalog` or a branch containing its assets. **Read [the 3D handoff](docs/MODEL_HANDOFF.md) first.** It supersedes the earlier instructions for building the room from PNGs. Check [the implementation plan](docs/IMPLEMENTATION_PLAN.md) for sequencing and [next-steps.json](planning/next-steps.json) for dependency IDs. Read the [operations handoff](docs/OPERATIONS.md) for the server contract, build order, technical limits and next playable features. The current character meshes can be replaced. Preserve the authored paint, colors, item IDs, measurements and worker contact tests.

1. **Reproduce the baseline.** Use Node 24+ and Godot 4.4.1. Run the following from the repository root. Use the absolute path of `tools/check-sprite-bindings.gd` if your launcher changes directories.

   ```sh
   npm ci
   npm run verify
   godot --headless --path artwork/3d --script res://validate.gd
   godot --headless --path artwork/3d --script res://validate_fit.gd
   godot --headless --path apps/client-godot --import
   godot --headless --path apps/client-godot --script ../../tools/check-sprite-bindings.gd
   godot --headless --path apps/client-godot --quit-after 10
   node tools/three/live-fixture.mjs
   godot --headless --path apps/client-godot --script ../../tools/three/check-live.gd
   godot --headless --path apps/client-godot --script ../../tools/three/check-supplier.gd
   node tools/three/owner-fixture.mjs
   ```

   Expect 37 project tests, 229 furniture textures, 45 equipment icons, 916 overhead grid hit tests, 1,536 3D projection samples, 576 wardrobe swaps and 420 face and hair pairings. Run the [Blender intersection test](docs/MODEL_HANDOFF.md#checking-the-fit) for geometry changes. Investigate a failed digest before regenerating any manifest.

2. **RRO-501/502 · Import and projection.** Run `npm run stage:models` after catalog changes. The normal build already does this. Join a shift. Check the sign and both parking spaces before and after dispatch. Try Q, E, middle-drag, scroll and Home. Verify the packaged resources on a machine without the checkout. Extend [iso_room.gd](apps/client-godot/scripts/iso_room.gd) for placement, ray picking and construction previews. Keep studio files outside the game.
3. **Test a room.** Start with F001, F065, F137, F229 and a door. Check the same placement in both designs through four turns, including corners and occlusion. Respect the server's 0.5 m cell and collision rules. Save a visual variant independently of the definition ID with the original design as the default for old layouts. Both designs must use the same prices and stats. Add thumbnails to `builder_palette.gd`.
4. **Test a person.** Start with [wardrobe.gd](artwork/3d/wardrobe.gd) and [appearance.gd](artwork/3d/appearance.gd). Use `outfit`, `equip`, `style` and `pose` in that order. Store ids and color choices. Keep the head, hair, clothes and accessories swappable. Retarget seating and station motions to the creator's proportions. The creator and restaurant floor use the active role gear. Extend the same preview to the separate role inventory panel. Try a tray and pad together, swap shoes, sit, change roles and relog. Verify appearance, claims and departures on a second client.
5. **Sign off visually.** Inspect 458 designs from four sides. Check seams, wall cutaways, chair clearance, feet, condition tints and wearable alignment. Test a crowded table and bench with an occupied aisle. Repeat resource tests in a real exported Windows client without loose files. Attach the revision, test logs, screenshots and export hash. Record missing proof in the handoff.
6. **Then advance the simulation.** Follow the [two-player and service milestones](docs/IMPLEMENTATION_PLAN.md#3-make-a-two-player-shift-reliable). The [shift tradeoffs](docs/SHIFT_TRADEOFFS.md) include numeric material, maintenance, equipment and staffing choices with worked tests. [Proposed tuning](planning/shift-tradeoffs.json) is disabled. Keep it outside active packs until the server tracks actual exposure and balance tests pass.

For example, a twelve-cell prep strip costs $144 in concrete and $432 in kitchen rubber. The proposal gives the same cook 54.29 or 37.44 fatigue points after an hour standing. Rubber slows traffic. An owner can also keep the concrete and pay for break coverage. The [design notes](docs/SHIFT_TRADEOFFS.md#decisions-worth-testing) detail those assumptions and other choices.

### Maintain the artwork

Run `node tools/three/supply-book.mjs` to produce `release/RRO-Supply-Book.html` with every new family embedded. The [operations guide](docs/OPERATIONS.md) covers regenerating the meshes and contact sheets.

Run `node tools/art/directory.mjs` after refreshing the gallery data. The local directory uses all 3,668 original PNGs and 10 SVGs. To make a self-contained copy, install the art tools with `npm ci --prefix tools/art`, then run `node tools/art/directory.mjs --pack`. Share `release/RRO-Item-Directory.html` on its own. It embeds compressed WebP previews up to 300 pixels on the longest side. Use the source artwork for production.

`npm run validate:art` checks paths, IDs, dimensions, pixel coverage, anchors, hashes, equipment visibility, prop mappings, balance fixtures and gallery data. `npm run generate:art` only rebuilds the [overhead status queue](planning/art-production.json). The [prompt record](planning/art-prompts.json) lists the built-in generation sheets and row-major assignments, including replacements for the value and iconic tiers.

The offline [model and render tools](tools/art/) have a separate dependency lock. Only install them to revise the source art. Run `npm ci --prefix tools/art`, then use `node tools/art/bake.mjs` for furniture, `node tools/art/construction.mjs` for the building set or `node tools/art/characters.mjs` for staff. Review new and superseded files by ID, including content-addressed gear overlays. Refresh the checklist with `node tools/art/plan.mjs` and offline index with `node tools/art/gallery.mjs`. Run verification again before publishing. The production PNGs, manifests and source models must travel together in the source archive.

The server, Windows controls, content packs, comprehensive design document and 240-item V2 backlog remain on the Alpha 2 line. A tagged native release still requires a real Godot Windows export.

## What is implemented

| Area | V1 source baseline |
|---|---|
| World | Native tactical globe; 6 countries, 13 regions, 115 licenses, 23 seeded NPC restaurants; exactly 20% initial occupancy |
| Persistence | New V1 SQLite schema; accounts, sessions, characters, attributes, role progress, personal inventory/loadouts/audits, restaurants, layouts, live shifts, tasks, incidents, reviews, and ledgers |
| Multiplayer | Authenticated WebSocket snapshots/commands, shared live shifts, public employee/guest entry, NPC vacancy coverage, duty handoff, recorded command IDs |
| Roles | Manager, Owner, Server, Dishwasher, Chef, Cook, Host/Busser; 28 skills each (196 total) and independent progression |
| Work | 89 role-authentic activities, four work lanes, three phases per task, controlled/risky choices, 12 animated minigame presentations, off-role penalties |
| Consequences | Late pressure, partial failure, spills, sanitation loss/recovery, party patience/satisfaction, evidence-based reviews, wages and XP |
| Guest competition | Five paid, legitimate requests; manual task target, timing/precision/memory/handoff/interruption dimension, three intensities, caps, telegraphing, and staff counterplay |
| Building | Persistent 24×16 floor, add-ons to 64×64, floor painting, room tags, snapped walls/doors/arches, drag/move, four-way art rotation, collision, resale, wear and repair |
| Furniture economy | 229 persistent items with price, upkeep, repair cost, comfort, appearance, cleanability, reliability, role/service effects, duplicate tapering, wear and breakage |
| Role inventory | 45 persistent purchasable tools/consumables, seven role catalogs, four-slot loadouts, shop/inventory screen, stable icon IDs and procedural icon fallback |
| Art | All 229 overhead furniture PNGs and 45 icons bound in the native client. See the source sets and gallery above for isometric work. |
| Extensibility | Versioned packs, stable IDs, content hash, role inheritance hooks, seasonal events/modifiers, generated typed server content |
| Operations | Hidden Windows server start, health polling, graceful tokenized stop, exact-PID fallback, separate server/client/source artifacts |
| Verification | Strict TypeScript, zero-error/zero-warning Godot analysis, Godot 4.4.1 headless import and texture checks, data invariants, and 34 server/integration tests |

## Runtime architecture

```mermaid
flowchart TB
    C["Godot desktop client"] -->|"Bearer HTTP"| S["TypeScript authority :8788"]
    C -->|"Authenticated WebSocket"| S
    S --> D["SQLite V1 world"]
    S --> P["Versioned content packs"]
```

The client sends intent: movement vectors, task claims, phase choices, layout mutations, and guest requests. The server owns time, collision, task state, outcome scores, money, progression, parties, NPC coverage, incidents, reviews, and persistence.

There is no browser gameplay runtime, compatibility facade, V0 database migration, or client-submitted final score in the V1 release line.

## Player installation on Windows

The game and server are intentionally separate distributions.

### Persistent local server

1. Extract `RRO-Standalone-Server-<version>-windows-x64.zip` to a normal writable folder.
2. Double-click **RRO Server Control.hta**.
3. Select **Start server**. The pinned runtime starts hidden; no command prompt remains open.
4. Use **Stop gracefully** before moving, replacing, or deleting the server folder.

World data lives in `data\rro-v1.sqlite`. Back up the whole `data` folder only while the server is stopped. The controller first uses the loopback-only graceful shutdown API; an exact-PID kill is only a fallback when that API is unreachable.

### Native client

1. Extract `RRO-Game-Client-<version>-windows-x64.zip` separately.
2. Keep the local server running.
3. Double-click **Rush and Revenue Launcher.hta**, then select **Play**.
4. Create an account or log in on the native client screen; it connects to `http://127.0.0.1:8788`.

If an archive is named `RRO-Godot-Client-Source-…`, it is intentionally a developer source package, not a disguised executable. Export it with Godot 4.4.1+ or download a tagged CI release containing the real game-client ZIP.

## Controls

| Context | Input |
|---|---|
| Restaurant movement | WASD or arrow keys |
| Zoom | Mouse wheel |
| Camera pan | Middle-button drag |
| Select/place/paint | Left click or left drag |
| Move furniture | Pointer tool, drag the placed object |
| Rotate | Right click or `R` |
| Task play | Claim owned work, then resolve each displayed phase action |
| Exit | **Leave shift** returns the duty to NPC coverage; **Quit** closes the client |

The native client does not expose a browser context menu and cannot drag the whole application page. Pan, paint, placement, drag, and rotation are scoped to the restaurant canvas.

## Developer quick start

Requirements:

- Node.js 24 or newer;
- npm;
- Godot 4.4.1 or newer for running/exporting the client;
- Windows export templates for a Windows game build.

```bash
npm ci
npm run verify
npm run dev:server
```

Open `apps/client-godot/project.godot` in Godot and run the main scene. The client defaults to `http://127.0.0.1:8788`.

Command-line startup is a developer workflow, not the player distribution. The standalone Windows server ZIP uses the control application; the exported game ZIP uses the native launcher.

Useful commands:

| Command | Purpose |
|---|---|
| `npm run generate:data` | Rebuild 196 skills, 89 activities, construction, appearance, and 210 production furniture definitions |
| `npm run generate:art` | Rebuild the 229-furniture/45-item artwork queue with stable output paths, prompt briefs and live coverage status |
| `npm run generate:backlog` | Rebuild the 240-task JSON/Markdown V2 backlog |
| `npm run validate:data` | Assert content references, timing, rotation, and exact 20% world seeding |
| `npm run validate:godot` | Parse/type-analyze every GDScript; enforce modular assets, core sprites, honest art coverage, and no baked backgrounds |
| `npm run typecheck` | Strict-check the TypeScript server |
| `npm test` | Build and run integration tests |
| `npm run verify` | Run every release gate available without a Godot runtime |
| `npm run smoke:server` | Start a temporary V1 world, verify health, request graceful shutdown, and prove marker cleanup |
| `npm run release` | Verify and emit separate server, source, planning, and native/source-client artifacts |

`npm run release` pins and verifies a Windows Node 24.14.0 runtime for the standalone server. It only emits `RRO-Game-Client-…` when `apps/client-godot/build/windows/Rush & Revenue Online.exe` is a real export. Otherwise it emits a clearly labeled client-source archive.

## Repository map

```text
apps/
  client-godot/       Native game client, modular SVG/PNG assets, export preset
  server/             Strict TypeScript API, simulation, persistence, realtime
artwork/              Isometric sprites, character layers, props and offline preview
packages/game-data/   Core and seasonal versioned content packs
config/               V1 server configuration
launchers/windows-v1/ Hidden start/stop, server controller, client launcher
tests/                 Content, builder, live-service, HTTP/WebSocket tests
tools/                 Data, backlog, validation, and release generators
planning/              Issue-tracker-ready V2 backlog and deterministic art queue
docs/                  GDD, architecture, runbooks, gates, roadmap, backlog
legacy/                Audit-only V0 recovery; excluded from every V1 artifact
```

Nothing under `legacy/` is imported, built, tested, packaged, or supported by V1. It exists only as an internal audit record in this workspace and is excluded from the GitHub source archive generated by the release tool.

## Adding content without hard-coding

Content begins at `packages/game-data/manifest.json`. Enabled packs can contribute furniture and seasonal events today. The role resolver also supports parent-role inheritance so subclass packs can add permissions, tags, attribute weights, skills, and activity ownership without editing a role switch.

For a new furniture pack:

1. create a pack directory and `pack.json`;
2. add `furniture.json` with stable IDs, footprints, price/upkeep/repair, tradeoff stats, role effects, asset IDs, utilities, and tags;
3. add the pack to the manifest;
4. run `npm run validate:data && npm test`.

For a subclass, define a role with `kind: "subclass"` and `parentRoleId`; contribute its skill/activity data through the same compiler path. Persistent records use stable content IDs, not array positions.

## Release truth and roadmap

- [Comprehensive game design document](docs/GAME_DESIGN_DOCUMENT.md)
- [V1 release gate](docs/V1_RELEASE_GATE.md)
- [V2 AAA MoSCoW roadmap](docs/V2_AAA_ROADMAP.md)
- [240-task team backlog](docs/V2_TEAM_BACKLOG.md)
- [Machine-readable backlog](planning/v2-backlog.json)
- [Furniture and role-item art queue](planning/art-production.json)
- [Architecture](docs/ARCHITECTURE.md)
- [Server operations](docs/SERVER_README.md)
- [Native client guide](docs/GAME_README.md)
- [Content packs](docs/CONTENT_PACKS.md)

The V1 gate separates “implemented in source,” “automatically verified,” “requires native runtime verification,” and “requires a staffed production organization.” That boundary is deliberate: a playable vertical slice can be built here; an AAA MMO also requires sustained art, design, security, platform, QA, moderation, SRE, support, and live-content teams.

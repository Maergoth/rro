# Rush & Revenue Online implementation plan

For current play, see [the player guide](GAME_README.md), [the world handoff](WORLD_PASS_HANDOFF.md) and [pending release checks](NEXT_PATCH.md#december-31-restart-handoff). The recovery plan below is retained for its task IDs.

**Alpha 2 (0.2)** includes the [focused feature list](ALPHA_FEATURES.md), [acceptance checks](ALPHA_BACKLOG.md), the [playtest checklist](POLISH.md) and [release checks](V1_RELEASE_GATE.md). [Published results](design/PLAYTEST-DEC20.md) cover the December 20 Windows packages. Follow the [operations handoff](OPERATIONS.md) when upgrading.

## December 12 recovery plan

This was the recovery work order for the `rro.v1` source line. Start with the [README](../README.md), [production list](../planning/SPRITE_LIST.md) and [art specification](SPRITE_SPEC.md). The [August recovery audit](PRODUCTION_AUDIT_AND_ROADMAP.md) records the starting point. The sprite-first priority brought RRO-501 and RRO-502 forward, ahead of RRO-202. Use [next-steps.json](../planning/next-steps.json) for the 27 original task IDs and [alpha-backlog.json](../planning/alpha-backlog.json) for all Alpha 2 work. Earlier three-digit IDs below refer to the [scope archive](design/ALPHA-SCOPE-REVIEW.md). Each row covers only its stated scope.

## 1. Verify the source artwork before changing the client

Use a clean checkout of the art delivery or extract its source archive into a fresh directory. Run from the repository root with Node 24 or newer. Keep an untouched copy of the delivery for comparison. The build regenerates data, artwork status and the two Alpha 2 summaries.

```sh
npm ci
node tools/three/check.mjs
godot --headless --path artwork/3d --script res://validate.gd
godot --headless --path artwork/3d --script res://validate_fit.gd
node tools/check-sprite-art.mjs
node tools/check-isometric.mjs
node tools/check-characters.mjs
node tools/check-props.mjs
node tools/art/gallery.mjs --check
node tools/art/plan.mjs
npm run generate:art
npm run verify
node tools/three/live-fixture.mjs
godot --headless --path apps/client-godot --script ../../tools/three/check-live.gd
node tools/check-sprite-art.mjs
git diff --exit-code
git status --short
```

The last two commands apply to a Git checkout. Investigate every unexpected change. A hash mismatch is a reason to inspect the specific image and its ID before updating any record. Never refresh expected hashes just to clear a failed check.

| Set | Overhead or UI | Isometric, both styles | Independent check |
| --- | ---: | ---: | --- |
| Core furniture | 16 | 128 | Every ID in `packages/game-data/core/furniture.json` |
| Production furniture | 210 | 1,680 | Every ID in `core/furniture-production.json` under the same data root |
| Summer Street Fair | 3 | 24 | `summer-patio-two`, `summer-lemonade`, `summer-canopy` |
| Role items | 45 | — | 31 equipment items and 14 consumables in `core/role-equipment.json` |

Reconcile 274 unique content IDs against the [art queue](../planning/art-production.json), the [overhead and inventory manifest](../planning/sprite-manifest.json) and the enabled packs in [manifest.json](../packages/game-data/manifest.json). Count each shared item once, even if seven roles can buy it. In the [isometric manifest](../planning/isometric-manifest.json) check each furniture entry's `views` and `alternate` arrays independently. Each requires four rotations, 0, 90, 180 and 270, with valid paths, anchors and digests. The server's content hash covers the gameplay definitions. Use the art manifests to detect changes to the image bytes. `generate:art` inventories files and regenerates the queue. It cannot produce missing PNGs.

Review the pictures by ID, including the older 20. Compare each family side by side at gameplay scale in price order. The Essential line's mismatched seats, tape and shims distinguish it from the Precision line's gilt, marble and jewel tones. A repair must preserve those design choices. Check details such as the ten places at the Precision Communal Table and seven at the Essential version against the actual seat stat. Look for wrong objects, adjacent fragments, clipped edges, halos, unreadable small tools and accidental repeats. Return any defect with the ID, rotation, expected path, actual picture and a short correction request. Preserve the modular SVG assets. Plan separate work for avatar animations, individual recipes beyond the supplied course icons and visual effects.

**Exit for source art** — Verify all 2,106 furniture and inventory PNGs. Separately reconcile the [152 construction images](../planning/construction-manifest.json) against [the construction catalog](../packages/game-data/core/construction.json), the paper doll against the [character manifest](../planning/character-manifest.json), and all [76 props and symbols](../planning/prop-manifest.json). Review representative scenes in the [offline gallery](../artwork/index.html). Record the source revision or archive hash, the reviewed sheets and the actual results per set. Resolve missing or mismatched IDs before integrating the renderer.

## 2. Integrate orthographic 3D and preserve the 2D fallback

Use [the model handoff](MODEL_HANDOFF.md) for rendering, interaction, packaging and acceptance. Section 2.1 protects the live overhead client. Sections 2.2 through 2.7 document the earlier raster plan for reference only. The active restaurant renderer uses real geometry, a 3D camera and skeletal attachments. Keep the 2D icons for menus and skills.

RRO-501 and RRO-502 cover this assignment. The earlier planning references were ART-001, ART-005, ART-009 and LIVE-002. The client scripts below live in [apps/client-godot/scripts](../apps/client-godot/scripts/). The server source lives in [apps/server/src](../apps/server/src/).

### 2.1 Verify existing bindings first

1. Import with the CI version of Godot, 4.4.1. Run the main scene and inspect import errors. Preserve valid `.png.import` sidecars according to repository practice. Keep the generated `.godot/` cache out of source control.

   ```sh
   godot --headless --path apps/client-godot --editor --quit
   godot --headless --path apps/client-godot --script ../../tools/check-sprite-bindings.gd
   godot --headless --path apps/client-godot --quit-after 10
   ```

2. The [binding check](../tools/check-sprite-bindings.gd) exercises `RestaurantFloor.texture_for`, `InventoryPanel.make_icon` and `object_at`. Expect exact texture paths and dimensions for 229 overhead sprites and 45 icons, plus 916 rotated footprint checks. These checks cover the current renderer's asset lookup and grid selection. The new camera, depth ordering, drawing and exported resources need separate tests.
3. Add a Godot test scene that feeds the real catalog into both projections. Use a disposable local world and `GET /v1/bootstrap` plus `GET /v1/character/inventory/catalog`, or a fixture derived from those payloads. For every view require a non-null `Texture2D` at the canonical imported path. Log the requested ID, rotation, resolved path and fallback count. Load via `ResourceLoader` under `res://` so export remapping gets tested.

| Input | Expected resolution |
| --- | --- |
| Layout object with `definitionId = table-two` | Look up the definition, then `res://assets/objects/generated/table-two.png` |
| `definitionId = premium-chair` | Definition's `assetId` gives `res://assets/objects/generated/furniture-premium-chair.png` |
| Same chair at 90° in the isometric view | `artwork/isometric/furniture-premium-chair/90.png` with that view's own `anchorPx` |
| Alternate chair at 90° | `artwork/isometric/furniture-premium-chair/alt-90.png` with its separate crop and anchor |
| `definitionId = summer-canopy` | `res://assets/objects/generated/summer-canopy.png` |
| Item `host-reservation-book` | Flatten periods and slashes in `iconId` to hyphens, yielding `res://assets/items/role-equipment-host-tabbed-reservation-book.png` |

Use `assetId` when present and the furniture definition's `id` otherwise. Persisted object instance IDs identify placements. An inventory item's `id` drives buying and equipping. Keep those identifiers separate from image paths. Retain the existing diagnostic fallbacks for missing or unknown content. Empty loadout slots may use the existing badge. Require zero fallbacks for the 274 known entries.

<details>
<summary>Earlier raster implementation plan for the fallback view, sections 2.2 to 2.7</summary>

### 2.2 Integrate the diamond grid in a separate change

1. **Stage the resources.** The source views live outside the current client at `artwork/isometric/<assetId>/`. Add a deterministic pre-import step that checks the isometric, construction and character manifests and copies their exact sets into a dedicated `res://assets/isometric/` tree with separate subdirectories for objects, construction and characters. Stage the props under `res://assets/ui/props/`. Emit a compact resource index with local paths and anchors. Use a Godot resource for the index or explicitly include it in the export preset if it is JSON. Extend `tools/validate-godot-project.mjs` to allow only this additional raster root and check it separately from the overhead counts. Keep the external originals in the source archive's allowlist and run staging before Godot import in CI and release jobs.
2. **Separate projection from simulation.** Add a draw-mode switch in `RestaurantFloor` and a projection helper used by `grid_to_screen`, `screen_to_grid`, `draw_wall`, floor-cell drawing, previews, incidents, parties and avatars. A ground cell becomes a polygon through its four projected corners. Apply the [128 × 64 diamond transform and inverse](SPRITE_SPEC.md#isometric-geometry-and-placement). Undo pan and uniform zoom before inverse projection. Keep HUD and UI panels in screen space. Anchor wheel zoom at the fractional grid point under the pointer. Compute wall-edge proximity in local grid coordinates.
3. **Select the authored view.** Key the cache by asset ID, style and clockwise rotation. Switch styles against the same layout in the test scene. Swap occupied dimensions for 90° and 270° and project the center of the occupied cells. At zoom 1, place the PNG's upper left at that point minus the selected view's `anchorPx`. Scale both the offset and image uniformly with camera zoom. Do not rotate a 2D isometric image or scale its crop into a footprint rectangle. Some hanging objects have anchors below the visible art. A fixed camera makes a useful first test.
4. **Handle overlap.** Draw floor and placement diamonds first. Order walls, furniture and moving entities together by their occupied ranges, using the nearer edges and a stable instance ID for ties. Fade foreground occluders when needed. Test a player passing behind a booth and in front of the same booth. Test a long counter crossing the screen midpoint. The selected cell and any drag anchor must stay in grid space during these transitions.
5. **Fail visibly in QA.** If an ID, direction or anchor is missing, report the exact entry and fail the check. Keep access to the working overhead view. Never silently substitute a flat image for one face or reinterpret an existing saved rotation.

### 2.3 Connect construction art to the same camera

Use [the binding map](ART_INVENTORY.md) and the construction definitions supplied by `GET /v1/bootstrap`. Place each of the 12 floor diamonds at its cell center, subtracting the (64, 32) anchor at unit zoom. Anchor wall segments at the exact midpoint of their north, east, south or west edge. Resolve `wall-<wallStyleId>-<openingType>` and `utility-<id>` through the manifest. Six wall styles × five openings × four views gives 120 wall images. Five utility types add 20 directional images. A row of walls should meet cleanly through a corner and after a camera turn. Test light and dark seams on a 3×3 patch, zoom far enough to see the full starter floor, then inspect individual joints up close.

Doors, service doors and arches admit movement. Solid walls and windows block it. Preserve the server's rule even when a foreground wall fades. Use a single 0.5 m world cell for alignment, independently of the PNG crop. Review the [shift tradeoffs](SHIFT_TRADEOFFS.md) and keep the [experimental coefficients](../planning/shift-tradeoffs.json) disabled during this visual pass.

### 2.4 Keep overhead and inventory behavior consistent

- **Floor and drag preview.** In `restaurant_floor.gd`, inspect `draw_object`, `object_at` and `_draw`. The current implementation stretches textures, draws a filled category box underneath and prints names over objects above 30 pixels per cell. Fit the source proportionally inside the unrotated footprint. Reserve backing boxes for missing art or explicit builder cues. Put names and wear details in selection, focus or hover UI. Retain distinct worn and broken cues that remain understandable without color. Use the same drawing path for previews with reduced opacity.
- **Overhead rotation.** Start with the definition's width and height. Swap the occupied width and height only for 90° and 270°. Compute the pivot from the placed top-left cell plus half the occupied size. In overhead mode, draw one centered texture at its original aspect ratio, rotate the canvas transform once about that pivot, then restore the transform. Apply condition tint at draw time.
- **Builder.** `main.gd::show_my_restaurant` passes content to both the floor and `builder_palette.gd`. Add a fixed-size, aspect-preserving thumbnail to the furniture rows in `BuilderPalette.rebuild`. Share the floor's resolver and cache, keep floor and wall buttons intact, and preserve each row's bound definition ID. Avoid reloading all 229 textures every redraw. Confirm the selected row, preview and placed object agree after `build_response`.
- **Shop and loadout.** Both `add_item_card` and `add_loadout_slot` already use `make_icon`. Verify the existing 66 × 66 aspect-centered control before editing it. Check that `main.gd::accept_inventory_catalog` and `accept_inventory_state` refresh ownership and role selection without changing the pictured item. Keep the complete name, ownership count, cost and actions readable.
- **Simulation boundary.** Preserve the layout authority in `layout-service.ts::dimensions`, `occupiedCells` and `assertClear`, and movement collision in `live-service.ts::collides`. Transparent corners remain part of the reserved footprint. Never infer occupancy from pixel alpha or resize a gameplay definition to fit the drawing.

### 2.5 Assemble the paper doll and equipment layers

The source models are in [character.mjs](../tools/art/character.mjs). Stage the manifest-listed files from `artwork/characters/` in the same deterministic way as the furniture assets. Keep these distinct from the 45 upright shop icons.

1. Resolve a body by person, outfit, palette and view. The design matrix has four people, five silhouettes, six palettes and five views, giving 600 body images. Use the straight-on portrait in the character editor and loadout. Use the four isometric views on the floor. Align the origin at the midpoint between the feet. Record the last nonzero facing so a stopped character does not snap back every tick.
2. Replace the geometric preview in `main.gd::draw_character_preview` with a reusable composite control. Connect changes of the selected outfit as well as both color pickers to its redraw. Reuse that control in `InventoryPanel.render_role`. Preserve arbitrary saved colors and hair details. The preset pictures cover only their listed combinations. Free-color rendering needs isolated garment and trim masks or a separately verified equivalent. Never tint skin, hair and equipment with the whole outfit.
3. Read `inventory_state.loadouts` filtered by active role. Resolve each occupied slot to its stable item ID using `role-equipment.json`. The 31 durable items get equipment layers. The 14 consumables have icons only. Use the layer's own foot-relative anchor and matching facing. Match `characters[].gear[].id`, then find the view by rotation, including the string `front` for the portrait. Skip `occluded: true` when the body obscures a layer. An unexpected missing entry is a defect. Draw the body, shoes, harness, bottle holster, gloves, pocket accessories and handhelds in that order. Keep the entire composite at the same world scale and depth as one player.
4. Verify actual slot conflicts. A Server may carry an order pad and tray together. The two shoes compete for one slot. A Dishwasher's gauntlets and a Cook's mesh glove replace the shoe choice in their respective roles. The flashlight and the Chef's spoon wallet compete for the same reference slot. Swap a single item and confirm that only its layer changes. Empty, unequip, role change and logout must clear stale attachments.
5. Audit `http-server.ts::updateAppearance` and `LiveService.snapshot` before drawing other players. Presence snapshots currently include outfit and two colors. The selected portrait and visible loadout also need stable public appearance keys before another client can reconstruct the same look. Send only approved cosmetic IDs for the active role. Keep quantities, prices, private inventory and cash off the presence feed. Test a local fixture first, then round-trip two accounts and reload the save. The supplied standing pose is the reference for future walk and interaction frames.

Validate the 3,100 attachment lookups independently of file count. Twenty person/outfit pairs each have 31 items × 5 poses. Colors share a silhouette. Identical renders can therefore share a PNG and some rear views hide the item entirely. Every straight-on portrait must show its equipped items. Resolve filenames from the supplied manifest so a change to a crop or digest cannot silently select another model.

### 2.6 Bind the 76 props and symbols

Use `planning/prop-manifest.json` as the lookup table. Map 89 activity IDs to 12 task symbols in `task_panel.gd` and 196 skill IDs to 28 group badges in `main.gd::show_skills`. Reuse each icon with its own localized label and state. Resolve the remaining 36 pictures by prop ID for the world map, restaurant service, incidents, resources and shifts. Start with the existing contexts in `world_globe.gd`, `RestaurantFloor.draw_incident` and `main.gd`. Keep props for future functionality in the gallery until the underlying server state exists. A course picture alone must never advance a ticket.

### 2.7 Acceptance run

| Test | Procedure | Pass condition |
| --- | --- | --- |
| Full catalog | Render paginated sheets in Godot with IDs outside the art. Iterate all 229 objects at 0°, 90°, 180° and 270° in both isometric styles and overhead. Render all 45 distinct icons. | 916 overhead rotations, 1,832 isometric images and 45 item bindings resolve correctly. No swapped axes, clipping, fallback or neighbor bleed. |
| Characters | Render every body combination. Cycle through valid items on all seven roles in the front view and four floor views, including shoes, a headset, a tray, gloves and the bus-tub harness. | No floating attachments, exposed base shoes, duplicate gloves or item visible through the back. No equipped item changes the character's ground position. |
| Isometric transform | At unit zoom and zero pan, place the 4×1 pass at (2, 3). Rotate to 90° holding the placement origin fixed. Pick the center of every occupied diamond, then reverse pan and zoom and repeat. | The projected ground center moves from (32, 240) to (−160, 240). Each center selects exactly the expected cell. A full rotation round trip restores the original facing and anchor. |
| Edge placement | Use `premium-chair` (1×1), `essential-expo-pass` (4×1), `precision-communal-table` (5×2) and `summer-canopy` (3×2). Place, rotate, pan, drag and reload at the far edges of a disposable layout. | The 4×1 pass occupies exactly 1×4 cells at 90°. Hit testing matches server placement, overlap fails without a charge, and four turns restore the original alignment. |
| Readability | Compare 18, 34 and 76 pixels per cell on light and dark surfaces. Test operational, worn, broken, selected and drag states at 1280×720 and 1600×900. | Silhouettes, selection and condition stay distinct. Text never hides controls. Camera changes leave the pivot fixed relative to the grid. |
| Inventory | Cycle through all seven roles, toggle Owned only, buy and equip Economy Nonslip Shoes, unequip and relog. Use a manager's Morale Candy Tin. | The shoes match across eligible roles and after reload. The consumable loses one unit, never fills an equipment slot and keeps its icon. Empty slots remain visibly empty. |
| Packaging | Export the native client with the matching templates. Run it from a separate directory with no source tree or loose PNGs. Repeat the binding check and a visual sample. | All assets work from the embedded PCK. The runtime and server remain separate. Record the binary hash and screenshots. |

Use the explicit filename expected by `tools/make-v1-release.mjs`. The preset's default filename can differ. Create the output directory first.

```sh
godot --headless --path apps/client-godot --export-release "Windows Desktop" "build/windows/Rush & Revenue Online.exe"
npm run smoke:server
npm run release
```

Inspect `release/release-manifest.json` for a runnable native client and verify `release/SHA256SUMS.txt`. A client-source ZIP is useful for handoff but leaves Windows acceptance open. Check that the planning ZIP contains the docs and planning directories. Use the full source ZIP for pictures and the interactive preview. Keep QA sheets outside the playable assets. Keep the read-only sprite check in CI and add the native Godot binding run, preserving generated-file checks on Linux and Windows.

**Exit for integration** — Attach the revision, tool versions, validation output, per-ID results, screenshots and exported-client result to the handoff. Record any unrun checks plainly. Resolve artwork and binding defects before starting the next section. Do not infer runtime acceptance from PNG counts.

</details>

## 3. Make a two-player shift reliable

Work in short, independently testable changes. Extend the [existing tests](../tests/) and run `npm run verify` after each change. Keep the local server on loopback. Keep the existing `rro.v1` protocol until a documented protocol change is necessary.

| Order and task | Implementation | Acceptance |
| --- | --- | --- |
| 1 · RRO-101 | Cache walkability, blocking wall edges and rotated object occupancy by restaurant layout revision. Invalidate after successful layout mutations. Keep the existing movement sweep and safe spawn search. | Add dense, seeded layouts to `layout-v1` and `live-service-v1`. Check fast diagonal movement, both sides of shared walls, doors, arches, zero input and furniture moves. Compare cached and uncached results. |
| 2 · RRO-103 | Give `LiveService.handleCommand` one transaction for each non-movement mutation, any dependent incidents, the result and the `command_log` record. Refactor inner transactions to avoid nested `BEGIN IMMEDIATE`. Publish snapshots only after commit. Compare character, shift, type and a canonical payload on retry. | Inject a failure after mutation and before logging. Retry yields a single reward or spend. Reusing an ID for different input fails. Movement stays transient. |
| 3 · RRO-102 | Replace immediate socket-close leave in `realtime.ts` with a bounded server lease. Stop movement at disconnect. Keep explicit leave immediate. In `realtime_client.gd` reauthenticate, resubscribe and await a full snapshot before enabling commands. Discard stale movement. | A reconnect inside grace retains position, slot and claim. A late close from an old socket cannot evict the new one. Expiry releases exactly once. Update `realtime-v1` to exercise explicit leave, recovery and expiry separately. |
| 4 · RRO-104 and RRO-105 | In `simulateNpc`, schedule by vacant duty slot. In `task_panel.gd`, update rows by task ID and reconfigure the stage only when the task or phase changes. Specify snapshot ordering and recovery from gaps. Movement currently updates positions independently of the shift version. | One human Server leaves a second Server slot working. No double completion at handoff. A moving coworker remains visible while task focus, scroll and in-progress interaction survive repeated snapshots. |
| 5 · RRO-106 | Run two HTTP/WebSocket clients against an isolated database, then two actual Godot processes. Hire different roles at one restaurant. Race to claim a task, disconnect its owner, reconnect, finish and retry the final command. | Both clients converge on one owner, one payment and one XP award. Repeat after lease expiry. Restart and verify balances, released duties and inventory. |

Related work includes NET-003, NET-005, NET-006, NPC-002, CLI-007 and QA-004. Before introducing any persistent schema change, implement the migration and restore safeguards in RRO-601 for that change. Test against a copy of the old save.

## 4. Follow one party from arrival to clean dishes

Start RRO-201 after RRO-106. Use the starter layout from `layout-service.ts::ensureLayout` and one two-person party. Replace the implicit `PARTY_CHAIN` advance for this scenario with explicit, persisted transitions. Carry the shift, party, table instance, ticket, dish, station instance, task and phase IDs through the relevant records. Draw positions from snapshots in `RestaurantFloor.draw_party`, which currently hashes the party ID into a display position.

| Handoff | Server-owned state and recovery |
| --- | --- |
| Owner and Manager → Host/Busser | Owner sets the available service capacity. Manager holds or admits the next party. Host reserves a reachable, clean table with enough seats. A second party cannot claim it. |
| Host/Busser → Server → Cook | Record seating, seat-specific order and ticket, then reserve ingredients and a usable station. An unavailable station leaves a visible hold with a recovery action. |
| Cook → Chef → Server | Preparation produces a dish. Inspection sends it to the pass or creates a refire linked to the same ticket. Only the accepted dish can reach its assigned seat. |
| Server → Host/Busser → Dishwasher | Check back, take one payment, clear the table and move dirty ware to the pit. Restore clean stock only after a successful cycle. Persist the review and evidence once. |

For RRO-202, start with a rack-packing interaction using the actual dirty ware. The client sends bounded item IDs, rack positions, orientations and a phase revision. The server checks ownership, proximity, capacity, fit, duplicates and timing. Reuse the same rules for pointer and keyboard input. Reject stale phases and client-computed scores. A failed cycle returns specific pieces for rewash. Extend `minigame_stage.gd`, `task_panel.gd`, `types.ts` and `actOnTask` together. Use seat matching as the second interaction once recovery and replay pass.

For RRO-203 and RRO-204, run the chain once successfully and once with a refire, interrupted handoff and restart. Prove a decision by each of the seven roles changes the same party's state. Inject a test clock for accelerated runs while preserving the production shift cap. Distinguish voluntary departure from final settlement in `main.gd`. Compare cash, XP, incidents, review and ledger changes to server records.

Related work includes SIM-001, SIM-003, HST-004, SRV-003, COK-004, CHF-003, DSH-002, MINI-004 and MINI-006. See [Continuous role gameplay](ROLE_GAMEPLAY_OPEN_SHIFTS.md) for the broader role design.

## 5. Expand only after the service loop is repeatable

| Work | Next deliverable | Proof before expanding |
| --- | --- | --- |
| RRO-301–303 · Progression and economy | Consolidate existing attribute and furniture bonuses with skill, tool, durability and timed consumable effects. Resolve and cap effects once on the server. Award threshold points and ledger entries atomically. | With a fixed scenario, compare unequipped, equipped, worn and expired cases. Replaying a threshold, purchase or shift close never doubles a grant or debit. Reconcile one-hour and four-hour sessions. |
| RRO-401–403 · Owner and builder | Reconcile immediate hiring in the HTTP route with the pending flow in `LiveService.apply`. Enforce role eligibility at join. Canonicalize shared edges, relocate perimeter openings during expansion, then add egress, preview, cancel and audited undo/redo. | Two clients contest the same duty. Expand a 24×16 floor, preserve exits, reject blocked paths and verify cash, history and layout after restart. |
| RRO-601–604 · Beta qualification | Complete ordered save migrations, compatibility checks, backups, diagnostic redaction, input remapping and reduced-motion support. Set measurable performance budgets before the 2-, 8- and 50-client runs. | Restore a backup, refuse an incompatible save before replacing metadata, finish the shift without color-only cues, and publish tick lag, memory, bandwidth and database growth against the agreed budgets. |
| RRO-701–703 · Hosted release | Sequence social permissions, rivalry consent, moderation, account recovery, operational drills and signed distribution after multiplayer and persistence qualification. | Exercise block/report, revocation, disaster recovery and install/update/rollback on the supported Windows matrix. Track unresolved requirements against the [V1 release gate](V1_RELEASE_GATE.md). |

For every handoff, record the work item, revision, changed paths, commands and results, reproducible failures, evidence location and next unblocked task. Keep source coverage, native runtime verification and release readiness separate in that record.

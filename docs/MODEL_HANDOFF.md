# Restaurant models and animation

**Fine contour is the character art direction.** Start in [the creator](../artwork/3d/Create%20character.cmd), then inspect the [shared Blender rig](../artwork/source/RRO-Fine-Contour.blend). Use [the studio](../artwork/3d/project.godot) for furniture, tool targets and station timing. The [item directory](../artwork/directory.html) records prices, stat effects, roles and icons. All three tools run offline.

![Character at the orthographic restaurant camera angle](../artwork/review/fitting-isometric.png)

## Fine contour wardrobe

From the repository root run `godot --path artwork/3d res://fitting.tscn`. Append `-- --walk` to start walking, or choose **Hair** to see every style side by side. Pick a cut and open **Profile**. Check the nose, mouth and chin at a quarter turn and then at the isometric game angle. Inspect the silhouette with outlines on and off. The head stays at 150%.

| Source | What to edit |
| --- | --- |
| [portraits.py](../tools/three/portraits.py) and [facepaint.py](../tools/three/facepaint.py) | Twenty head sculpts and twenty hairstyles. The nose, brow ridge, lips and jaw form a continuous skin surface. The eyelids, brow hairs, nostrils, lip edges and freckles use UV paint. Keep the silhouette clear at profile. |
| [wardrobe.py](../tools/three/wardrobe.py) and [index.json](../artwork/3d/wardrobe/index.json) | Generate the rig, separate garments, shared seam vertices, named shape keys and 118 hashed GLBs. The 69 original modules share one rig with 35 editions and 14 set cuffs. |
| [Rare gear source](../artwork/source/RRO-Rare-Gear.blend) and [edition_build.py](../tools/three/edition_build.py) | Seven collections and seven standalone shoe pairs. The gallery instances share their mesh data with the hidden fitted originals. |
| [appearance.gd](../artwork/3d/appearance.gd) | Swatches, two clothing colors, facial hair, field ranges and the default appearance. Both builds can wear every head and haircut. The skin swatch also drives the neckline, arms, ears and hands. |
| [wardrobe.gd](../artwork/3d/wardrobe.gd) | The equipment resolver, compatible skin checks, single skeleton, changeable build, head scale and pose application. |
| [fitting.gd](../artwork/3d/fitting.gd) and [atelier.gd](../artwork/3d/atelier.gd) | The camera, preview controls, per-instance palette and cel shader. The shader uses UV maps embedded inside the head GLBs. |

### How to compose a character

1. Copy `Look.DEFAULT` with `duplicate()`. Validate loaded fields with `Look.valid`. The local **Save** button replaces the single file `user://fine-contour-v1.json`. It holds selections and four RGB hex values. For network saves see [the appearance contract](OPERATIONS.md). Slot 10 is shaved. Slots 11–20 map to hair indices 10–19. Preserve the primary and secondary colors when a role changes.
2. Add a new `Wardrobe` node to the scene and call `setup` once with a loader accepting a GLB path and shader style index. Use `fitting.gd`'s `paint_part` as a reference. The actor retains the 15-bone skeleton in `person.glb`. Each incoming skin must have compatible names, hierarchy and bind matrices. The loader discards duplicate skeletons. Unused meshes detach from the live rig. Reuse immutable geometry across actors and keep mutable colors per actor.
3. Pass `Wardrobe.outfit(look)` to `actor.equip`. Apply `actor.style(look)` after a successful swap, then `actor.pose(action, phase)`. Pose numbers 0, 1 and 2 mean still, walk and reach. Phase runs from 0 to 2π. The tray drives the right arm pose. Apply the head scale again after a pose reset. The socket is authored at 116% so the effective bone scale is `Look.HEAD_SIZE / 1.16`. The Blender file opens at 150%.
4. A shirt supplies rolled sleeves and the torso around an open front. Equip its matching `_front` panel or `bib`. The bib uses `wrap` below the waist. A half apron uses `waist` with the shirt front in place. Without an apron, add the selected trouser's `_upper` and `_belt` parts. A towel requires an apron. Follow the same combinations in Blender using collection viewport and render visibility. Avoid stacking complete bodies underneath the garment shells.
5. When editing a garment, copy the boundary coordinates and vertex weights exactly. The neck has 64 shared positions and each cuff has 20. Each shirt and its front meet along 29 points. Each leg has a 64-point upper cut. The `Broad` key must match on neck, shirt, sleeves, front panel and bib. The lower apron, pocket and towel follow the passing thigh. Keep the contacts consistent across both builds.
6. Use the primary color on the apron and the secondary on the shirt. With no apron the shirt takes the primary and its trim takes the secondary. Apply coordinated shades to trousers, shoes and towel. Preserve metal, coffee and crockery colors. `facepaint.py` generates one packed 1024² RGB map per head. Its red channel selects the swatch in `portrait_colors`. Use lossless encoding, nearest sampling and the supplied shader. Recheck the swatch mapping when authoring new paint. Drawing a mark as a raised mesh can create visible spikes in profile.

### Checking the fit

Run from the repository root with Godot 4.4.1 and Blender 5.3.1. The following PowerShell sequence creates only test outputs in `run/models`. It uses Blender's bundled NumPy and BVH implementation.

```powershell
New-Item -ItemType Directory -Force run/models | Out-Null
godot --headless --path artwork/3d --script res://validate_fit.gd -- "--poses=$PWD/run/models/fit-poses.json"
blender --background --factory-startup --python-exit-code 1 --python tools/three/check-fit.py
godot --path artwork/3d res://fitting.tscn --resolution 1440x900 --disable-vsync -- "--fit=$PWD/run/models"
```

The reference run checked 576 equipment changes and 420 face and hair pairs. The geometry test sampled 98 idle, walk, blend and reach samples at 150%, with and without the tray, on both builds. It found zero crossings in 175,126 compatible part-pair checks. The test contracts triangles by 0.1% around their centers to allow edge contact. It excludes intentional head, hair, earring and palm connections, and does not check internal self-intersections, the floor, seats or other people. Treat these as sampled checks. Review new animation extremes, all four turns and the actual equipped look in motion.

To rebuild the creator, save manual edits separately. Run `blender --background --factory-startup --python-exit-code 1 --python tools/three/wardrobe.py` in a clean checkout. It replaces the GLBs and manifest and writes `release/RRO-Fine-Contour.blend`. Run the checks above and `node tools/three/check.mjs`. Reopen the saved file, verify packed textures and collections, and update the copy under `artwork/source` with the same revision as the GLBs.

### Character integration

The signup creator, standalone studio and 3D shift share the modular presenter. Creator choices stay local until completion. Persist completed slot choices and dyes through SQLite. Preserve the painted artwork and stable identifiers when revising the rig. Check [the gameplay handoff](OPERATIONS.md) before editing. Retest seating, equipment contacts, interruption, reconnect and late join.

### Limited edition workflow

Open [RRO-Rare-Gear.blend](../artwork/source/RRO-Rare-Gear.blend) to compare the seven sets above the seven Legendary pairs. The gallery uses linked meshes. Inspect the rigged collections at their original scale before exporting. Edit [edition_footwear.py](../tools/three/edition_footwear.py) for lasts, soles and ornaments, [edition_accessories.py](../tools/three/edition_accessories.py) for pens and emblems, [edition_shirts.py](../tools/three/edition_shirts.py) for the shirts, [edition_tools.py](../tools/three/edition_tools.py) for job tools and [edition_build.py](../tools/three/edition_build.py) for palettes, cuffs, anchors and arrangement. Keep the violet or orange stone and the shape of the emblem legible against both shirt colors.

To rebuild only rare gear, start at the repository root with an existing wardrobe. The Blender command writes the 49 modules and wardrobe index, then saves a new gallery under `release`. Keep manual edits separate. The Godot [review script](../tools/three/edition-review.gd) uses a graphics device to render each model to its own WebP. Stage once before the review so the renderer sees the new meshes, then stage again to include its icons.

```powershell
& 'D:/Blender/blender.exe' -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/three/wardrobe.py -- --rare-only
node tools/three/stage.mjs
New-Item -ItemType Directory -Force run/models | Out-Null
& 'run/godot/Godot_v4.4.1-stable_win64_console.exe' --path apps/client-godot --resolution 1800x1200 --script ../../tools/three/edition-review.gd
node tools/three/stage.mjs
node tools/art/directory.mjs
node tools/three/check.mjs
node tools/three/shop.mjs --check
```

Review `run/models/career-rare-catalog.png` for clipped icons and `run/models/career-rare-lineup.png` for legibility on a character. The model validator compares vertex positions across the 35 editions to catch recolored duplicates. It also checks that the directory names, renders and set assignments agree with the wardrobe. After review, update the checked-in Blender source from `release/RRO-Rare-Gear.blend`. Rebuild the portable directory with `node tools/art/directory.mjs --pack` when distributing the standalone HTML.

## First five minutes

1. Open [RRO-Model-Library.blend](../artwork/source/RRO-Model-Library.blend) in Blender 5.3.1. Scene 01 opens at frame 108. Scrub 0–168 or press Space. In scene 02 press Home to frame the library. Select a collection by code in the Outliner, or use Asset Browser → Current File to instance an asset. Save artist edits to a separate file before rebuilding.
2. Open [the studio project](../artwork/3d/project.godot) in Godot 4.4.1 and press F5, or run `godot --path artwork/3d` from the repository root. On Windows the adjacent [launcher](../artwork/3d/Play%20Model%20Studio.cmd) checks for a local copy under `run/godot` and then PATH. The source archive excludes engine binaries.
3. Click **Compare tiers**. Inspect both designs on one scale. Press B to shuffle and hide prices, B to reveal, and B to restore price order. Use **Show all** for original and event pieces. Press Escape to return. Select **Dining scene** to check walls and seating. Drag horizontally to orbit, scroll to zoom, Q or E for a quarter turn, Space to pause, R to replay and H to hide controls. Click the scene first if the search box has focus.
4. Search for F066 and replay the sit from the side. F003 demonstrates booth entry, F215 a desk, and F057 a larger table. Cycle seats and switch designs. Change the person, uniform, palette and floor. Try I019 to see the tray on a character and C007 to compare idle and walk.
5. Before editing, run the checks at the end. Keep test captures and the revision together. The interactive review project is separate from `apps/client-godot`.

## Coverage and ownership

[models/catalog.json](../artwork/3d/models/catalog.json) is the runtime index for this pass. Each entry names a self-contained binary glTF 2.0 file, SHA-256, triangle count and local bounds. All referenced materials and tile images travel with the files.

| Directory entries | GLBs | Use |
| --- | ---: | --- |
| F001–F229 | 458 | Standard and alternate designs for every placeable furniture and equipment definition. Both designs use the same definition, price, footprint and stats. |
| B001–B047 | 47 | Twelve floors, six wall finishes with solid, regular door, service door, window and arch versions, then five utilities. |
| I001–I045 | 45 | 31 mounts and 14 freestanding consumables. Six base items belong to the personal shop and 39 belong to the restaurant closet. |
| I046–I080 | 35 | Skinned wardrobe models for seven four-piece Epic sets and seven standalone Legendary shoes. The 14 cuff modules are visual rewards outside the inventory. |
| P001–P036 | 36 | World, service, course and event props. P015 represents a course. Individual recipes can reuse that model until they receive their own artwork. |
| C001–C020 | 20 | Four staff appearances in each of five uniform silhouettes. Six palettes are applied at runtime. |
| T001 | 1 | Kitchen tongs, a station prop excluded from purchasable inventory. |
| P037–P079 and V001–V010 | 0 | Activity symbols, skill badges, seasonal images and 2D graphics remain in the image library. |

The [465-entry directory](../artwork/directory.html) contains 377 base entries with dedicated 3D art, 35 skinned limited editions and 53 2D entries. The 377 base models, 229 alternate furniture designs and T001 make up the 607 studio GLBs. The [wardrobe index](../artwork/3d/wardrobe/index.json) lists the editions separately. The [supplier catalog](../artwork/3d/operations/index.json) has 264 families with six variants each. Run `node tools/three/families.mjs` after changes to base entries to regenerate [61 comparison groups](../artwork/3d/families.json), including 30 six-collection furniture families.

Use `id` to join the relevant gameplay table. Use `key` for model lookup, for example `F001` and `F001-alt` both resolve to `table-two`. A placed object's unique identifier is separate. Store a validated visual variant with the placement. Missing values on old saves mean `standard`. Derive the art lookup locally. The server should never accept a file path or a cost supplied by the client. Map construction through the surface, wall style and opening type, or utility ID. See [catalog.mjs](../tools/three/catalog.mjs) for the exact ordering.

## Game integration

### 1. Load assets and reproduce the studio camera

- `npm run stage:models` runs in the normal build. [stage.mjs](../tools/three/stage.mjs) verifies catalog hashes and copies 607 catalog GLBs, 118 wardrobe modules and 264 supplier GLBs as `.bin` files to the ignored `apps/client-godot/runtime3d/data` directory. It also stages `editions.json`, 35 `icon-<itemId>.bin` images and the shared presenter scripts. The export filter includes the data and index. Keep Blender sources, review shots and studio controls outside the PCK.
- [library.gd](../artwork/3d/library.gd) reads raw buffers using `GLTFDocument` and caches up to 22 templates. The studio keeps `models/.gdignore` to avoid a second import. Test the exported game on a machine without the checkout.
- Preserve linear vertex colors and the studio's Compatibility renderer conversion for painted materials. Keep floor textures and mipmaps, separate dye materials, metal roughness and emission. Check both light and dark palettes. Share immutable meshes. Apply staff colors through per-instance surface overrides. Load assets on demand, reuse floor meshes and measure frame times before selecting a cache size.
- Enter a shift with staged assets. [iso_room.gd](../apps/client-godot/scripts/iso_room.gd) reads presences, equipment, layout, walls and incidents from the shift snapshot. Turn with Q and E, middle-drag to pan, scroll to zoom and press Home to reset. Match 45° azimuth and 30° elevation for a 2:1 floor diamond. [site_editor.gd](../apps/client-godot/scripts/site_editor.gd) projects edits onto that same floor plane. Test with `node tools/three/try-restaurant.mjs --test --design --render`. Check that the east and south edges expand along the correct axes after rotating and that furniture and parking use the same occupied space as the server.

### 2. Use one coordinate conversion

One cell is **0.5 metres**. The GLBs already use metres. Keep their scale at one. Blender is Z-up. A point expressed in authoring cells `(x, y, z)` becomes Godot `Vector3(x, z, -y) * 0.5`. Catalog `min` and `max` are Blender-axis metres for the neutral pose. Convert all eight corners when computing rotated bounds. Seat offsets and footprint dimensions are in cells. Seat yaw is in radians.

For a top-left grid placement with a positive row axis toward Godot +Z, a rotated footprint of w × d cells and grid corner origin O, put the model center at `O + Vector3(col + w/2.0, 0, row + d/2.0) * 0.5`. Convert existing server facing values once at that boundary. Test a known door and a table in each direction. Intersect the camera ray with the floor plane for build picking, subtract O, divide by 0.5 and floor each coordinate. Use the same helper for ghosts, placement, selection and agent destinations. Keep subpixel camera zoom independent of grid snapping.

### 3. Reserve the seat and the route

There are **155 seats per design** across 40 dining definitions and eight desks. A desk interaction gives staff one working position without changing advertised dining capacity. Seating targets follow the convention `<key>_Seat01` and the zero-based array `seats[0]`. At full slide the pelvis belongs 0.085 m above the marker, over a 0.410 m seat. Use the catalog's `hipBackMetres` to compensate for the pelvis travel in the clip.

The [server reservation](../apps/server/src/live-service.ts) binds each party to one whole `object_instances.id` through `party_tables`. Use `party.tableObjectId` and `iso_room.placed` to find it. The label can be reused after departure. [Floor visits](../apps/server/src/floor-visits.ts) supply a marker over the footprint and an approach cell beside it. The [live diner presenter](../apps/client-godot/scripts/live_diners.gd) uses the published entrance, collision map and catalog seat offsets for individual NPC positions.

- Give the model and actor a common parent when calling `place_guest`. For other hierarchies convert through global space. `slide` runs from zero at entry to one when seated. The `tag` identifies a moving chair. `park` is the occupied offset, `pull` the extra pullback, and `access` the signed side-entry offset for a fixed bench. Apply these in the seat's rotated basis. Leave the table fixed and restore the chair's neutral transform after departure.
- Treat `footprint` as the existing snap and pricing contract. It can be smaller than the visible object or swept movement. Include the backrest, knees, booth ends and chair pullback in clearance checks. Reserve an accessible approach cell and test the sweep against walls, neighboring furniture and occupied seats. Reject blocked approaches before starting the clip. For booths, fill the deepest reachable positions first and leave a route out.
- The server admits a party to the smallest reachable, functioning free table with enough seats. A full room turns away visiting groups and leaves NPCs available to another restaurant. An occupied table cannot be sold or moved. Individual chair selection remains a client presentation detail. Reconstruct guest poses from party membership after reconnect.

The seven-second studio loop is a pose reference. In the live room, test the walk from the street through the entrance, position at the seat, show drinks and plates as service advances, and follow the returning route at departure. An older party without a table must wait for an assignment. Never draw a pin on empty floor.

| Frames at 24 fps | Action |
| --- | --- |
| 0–47 | Idle at the entry position |
| 48–79 | Sit with planted feet |
| 80–135 | Seated. A pulled chair slides in over 80–98 and out over 118–136. A booth uses a lateral move over 51–86 and 130–165. |
| 136–168 | Stand and return control to locomotion |

### 4. Share the rig between the room and equipment preview

The catalog rigs have 16 bones, including an apron joint, and five sampled actions named `Idle`, `Walk`, `Sit`, `Seated` and `Stand`. See [rig.py](../tools/three/rig.py) for their rest proportions. [motion.gd](../artwork/3d/motion.gd) binds equipment to hand targets and solves the arm links. [work.gd](../artwork/3d/work.gd) defines the station-local targets and timing. Try F133 and press A to cycle prep, plating and garnish. Test F027 for flipping, F034 for washing, F024 for entering an order and F005 for a bell. Check contacts at both extremes of the loop. The procedural station clips run in the studio.

Resolve the active outfit through `inventory-service.ts`. All duties can equip personal shirts, pens, shoes and emblems. Include the active house loan. Keep exact item IDs in shift appearance data. Resolve them in `editions` via [outfit_gear.gd](../artwork/3d/outfit_gear.gd). Shoes replace the foot meshes. The shirt replaces the torso garment and its pocket pen follows `Spine`. The emblem and holstered tool follow `Pelvis` on opposite sides. The cuffs follow `UpperArm_L` and `UpperArm_R`. Keep the [house closet](../apps/server/src/closet.ts) loan and ordinary rigid prop attachments separate.

Check the [edition map](ART_INVENTORY.md#limited-editions-i046i080) using the same character on two clients. A single piece shows its own silhouette. Equip two matching pieces for the left cuff, then all four for both cuffs. Replace one pair with a pair from a different set and expect two differently colored cuffs. Switch back to ordinary gear and verify both cuffs disappear. Repeat while walking, in an apron, and after reconnecting. Check for a second sole, a buried emblem, a floating tool or a stranded accessory after a swap.

## Verification and delivery

Run from the repository root with Node 24+ and Godot 4.4.1. Use a writable user data and log directory for headless tests. The normal client import and overhead checks remain in the [README](../README.md#coding-agent-handoff).

```sh
npm ci
npm run verify
godot --headless --path artwork/3d --script res://validate.gd
node tools/three/live-fixture.mjs
godot --headless --path apps/client-godot --script ../../tools/three/check-live.gd
godot --path artwork/3d
```

The [Node check](../tools/three/check.mjs) runs inside `validate:art`. It reconciles IDs, geometry buffers, hashes, embedded images, footprints, attachment names and actions. The [Godot test](../artwork/3d/validate.gd) loaded 607 models, 835 meshes, 20 rigs, 31 wearable items and T001. All 1,240 seated transforms passed. Maximum foot drift was 0.259 mm. The seven action types passed 106 station and action combinations at 49 samples each. The in-memory shift fixture checked 1,632 screen-to-floor projections, appearance changes, actor removal and the overhead switch. It does not test network replication.

Review all 458 furniture designs from all four sides after projection or scale changes. Inspect F003, F004, F054, F063, F066, F075 and F215 with several occupants. Try a blocked exit, simultaneous claims, an interrupted departure, opposite camera angles and a late join. Confirm wearables, condition tints and old saves. Run `node --test tests/floor-visits.test.mjs` after a server build to check reachable seating, turnover, collision and starter upgrades. Repeat visual tests on two clients and an exported Windows build away from the source tree. Record the commit, export hash, GPU, frame times, screenshots and remaining defects.

## Rebuild the source art

The checked-in [Blender file](../artwork/source/RRO-Model-Library.blend) is editable. The procedural build uses original solid definitions in [tools/art](../tools/art/) before projection, additional [props](../tools/three/props.mjs), [geometry](../tools/three/geometry.py), the rig, and the current directory. It does not read back manual Blender edits. Save those edits separately and incorporate them into the source or export them deliberately before rebuilding. Run in a clean checkout because a full build replaces the GLBs and catalog.

```sh
npm ci --prefix tools/art
node tools/three/catalog.mjs
node tools/three/families.mjs
blender --background --factory-startup --python-exit-code 1 --python tools/three/build.py -- scene render
node tools/three/check.mjs
godot --headless --path artwork/3d --script res://validate.gd
```

The build targets Blender 5.3.1 and uses its bundled glTF exporter. It writes the intermediate shapes, floor textures and rehearsal render under `run/models/` and a fresh library to `release/RRO-Rebuilt-Library.blend`. Inspect before replacing the checked-in source and review image. To record the three studio shots, create `run/models/reel` and `release`, then run the commands below. The capture path must be absolute. The encoder reads 504 frames at 24 fps.

```sh
godot --path artwork/3d --resolution 1280x800 --disable-vsync -- --reel=/absolute/path/to/run/models/reel
blender --background --factory-startup --python-exit-code 1 --python tools/three/reel.py
```

Keep the MP4 and transient frames outside the runtime package. The portable source contains the scene, models, tools and all inputs needed to repeat the capture.

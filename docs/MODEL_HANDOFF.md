# Restaurant models and animation

The next client change is an orthographic 3D restaurant. Keep the overhead client playable during the transition. Use [the studio](../artwork/3d/project.godot) as the working reference and preserve the [existing item directory](../artwork/directory.html) for prices, stat effects, roles and icon comparisons. No player data or network service is required to inspect the models.

![Service rehearsal rendered in Blender](../artwork/review/blender.png)

## First five minutes

1. Open [RRO-Model-Library.blend](../artwork/source/RRO-Model-Library.blend) in Blender 5.3.1. Scene 01 opens at frame 108. Scrub 0–168 or press Space. In scene 02 press Home to frame the library. Select a collection by code in the Outliner, or use Asset Browser → Current File to instance an asset. Save artist edits to a separate file before rebuilding.
2. Open [the studio project](../artwork/3d/project.godot) in Godot 4.4.1 and press F5, or run `godot --path artwork/3d` from the repository root. On Windows the adjacent [launcher](../artwork/3d/Play%20Model%20Studio.cmd) checks for a local copy under `run/godot` and then PATH. The source archive excludes engine binaries.
3. Click **Play the dining scene**. Drag horizontally to orbit, scroll to zoom, Q or E for a quarter turn, Space to pause, R to replay and H to hide the controls. Click the scene first if the search box has focus. Observe which walls disappear as they cross the camera.
4. Search for F066 and replay the sit from the side. F003 demonstrates booth entry, F215 a desk, and F057 a larger table. Cycle seats and switch designs. Change the person, uniform, palette and floor. Try I019 to see the tray on a character and C007 to compare idle and walk.
5. Before editing, run the checks at the end. Keep test captures and the revision together. The interactive review project is separate from `apps/client-godot`.

## Coverage and ownership

[models/catalog.json](../artwork/3d/models/catalog.json) is the runtime index for this pass. Each entry names a self-contained binary glTF 2.0 file, SHA-256, triangle count and local bounds. All referenced materials and tile images travel with the files.

| Directory entries | GLBs | Use |
| --- | ---: | --- |
| F001–F229 | 458 | Standard and alternate designs for every placeable furniture and equipment definition. Both designs use the same definition, price, footprint and stats. |
| B001–B047 | 47 | Twelve floors, six wall finishes with solid, regular door, service door, window and arch versions, then five utilities. |
| I001–I045 | 45 | 31 bone-mounted items and 14 freestanding consumables. Keep the inventory icons in the UI. |
| P001–P036 | 36 | World, service, course and event props. P015 represents a course. Individual recipes can reuse that model until they receive their own artwork. |
| C001–C020 | 20 | Four staff appearances in each of five uniform silhouettes. Six palettes are applied at runtime. |
| P037–P076 and V001–V010 | 0 | Activity symbols, skill badges and earlier 2D graphics remain in the image library. |

There are 377 modeled entries in the 427-entry directory, plus 229 alternate designs. This count covers the current catalog. Future recipes, staff actions and effects need their own production entries.

Use `id` to join the relevant gameplay table. Use `key` for model lookup, for example `F001` and `F001-alt` both resolve to `table-two`. A placed object's unique identifier is separate. Store a validated visual variant with the placement. Missing values on old saves mean `standard`. Derive the art lookup locally. The server should never accept a file path or a cost supplied by the client. Map construction through the surface, wall style and opening type, or utility ID. See [catalog.mjs](../tools/three/catalog.mjs) for the exact ordering.

## Integration order for RRO-501 and RRO-502

### 1. Load assets and reproduce the studio camera

- Stage only the models, index and runtime helpers in a client build step. Keep the Blender file, source tools, review shots and studio interface outside the PCK. Preserve the current icon and overhead manifests. Fail the build on a missing file or checksum mismatch.
- [library.gd](../artwork/3d/library.gd) reads raw GLBs with `GLTFDocument` and caches up to 22 templates. The studio keeps `models/.gdignore` to avoid a second import of every model. A normal PCK export can omit these raw resources. For the game, import staged GLBs as PackedScenes in a Godot-visible directory, explicitly package the JSON and update the loader. Alternatively, explicitly pack the exact raw bytes and test `FileAccess` and `GLTFDocument` in an exported build. Verify the loader with no checkout next to the executable.
- Preserve linear vertex colors and the studio's Compatibility renderer conversion for painted materials. Keep floor textures and mipmaps, separate dye materials, metal roughness and emission. Check both light and dark palettes. Share immutable meshes. Apply staff colors through per-instance surface overrides. Load assets on demand, reuse floor meshes and measure frame times before selecting a cache size.
- Add a view switch in `apps/client-godot/scripts/restaurant_floor.gd`. Start with a SubViewport, a Node3D root and a Camera3D using orthographic projection. Match [studio.gd](../artwork/3d/studio.gd) at 45° azimuth and 30° elevation for a 2:1 floor diamond. Keep the camera independent of object yaw. Rotate the camera by 90° per turn. Use depth testing and hide only walls between the viewer and the room.

### 2. Use one coordinate conversion

One cell is **0.5 metres**. The GLBs already use metres. Keep their scale at one. Blender is Z-up. A point expressed in authoring cells `(x, y, z)` becomes Godot `Vector3(x, z, -y) * 0.5`. Catalog `min` and `max` are Blender-axis metres for the neutral pose. Convert all eight corners when computing rotated bounds. Seat offsets and footprint dimensions are in cells. Seat yaw is in radians.

For a top-left grid placement with a positive row axis toward Godot +Z, a rotated footprint of w × d cells and grid corner origin O, put the model center at `O + Vector3(col + w/2.0, 0, row + d/2.0) * 0.5`. Convert existing server facing values once at that boundary. Test a known door and a table in each direction. Intersect the camera ray with the floor plane for build picking, subtract O, divide by 0.5 and floor each coordinate. Use the same helper for ghosts, placement, selection and agent destinations. Keep subpixel camera zoom independent of grid snapping.

### 3. Reserve the seat and the route

There are **155 seats per design** across 40 dining definitions and eight desks. A desk interaction gives staff one working position without changing advertised dining capacity. Seating targets follow the convention `<key>_Seat01` and the zero-based array `seats[0]`. At full slide the pelvis belongs 0.085 m above the marker, over a 0.410 m seat. Use the catalog's `hipBackMetres` to compensate for the pelvis travel in the clip.

- Give the model and actor a common parent when calling `place_guest`. For other hierarchies convert through global space. `slide` runs from zero at entry to one when seated. The `tag` identifies a moving chair. `park` is the occupied offset, `pull` the extra pullback, and `access` the signed side-entry offset for a fixed bench. Apply these in the seat's rotated basis. Leave the table fixed and restore the chair's neutral transform after departure.
- Treat `footprint` as the existing snap and pricing contract. It can be smaller than the visible object or swept movement. Include the backrest, knees, booth ends and chair pullback in clearance checks. Reserve an accessible approach cell and test the sweep against walls, neighboring furniture and occupied seats. Reject blocked approaches before starting the clip. For booths, fill the deepest reachable positions first and leave a route out.
- Make the server own a claim keyed by placement ID and seat index. Check reachability, access and competing claims atomically. Replicate the transition, start tick, occupant and final seat. On late join sample at elapsed server time. Handle interruption, reconnect, timeout, layout edits and release exactly once. Never free a seat just because a camera turns or a mesh unloads.

The seven-second studio loop is a pose reference. In gameplay, walk to entry, face the seat, then start the transition. Hold the seated state until departure is authorized. Sample server time for remote actors. Blend between actions and control walking speed from actual distance traveled.

| Frames at 24 fps | Action |
| --- | --- |
| 0–47 | Idle at the entry position |
| 48–79 | Sit with planted feet |
| 80–135 | Seated. A pulled chair slides in over 80–98 and out over 118–136. A booth uses a lateral move over 51–86 and 130–165. |
| 136–168 | Stand and return control to locomotion |

### 4. Share the rig between the room and equipment preview

Each rig has 16 bones, including an apron joint, and five sampled actions named `Idle`, `Walk`, `Sit`, `Seated` and `Stand`. Use [rig.py](../tools/three/rig.py) for rest proportions. These are stylized rigid weights. Test elbows, knees, apron folds and held gear at extreme poses. Eating, carrying a level tray, working a station and multi-person avoidance require follow-up animation or hand targets.

Use one presenter in `main.gd`, `inventory_panel.gd` and the restaurant. The inventory can render the same actor in a portrait SubViewport with a fixed camera and the existing 2D slots. Resolve the authoritative four-slot loadout for the active role. Call `tint` for the two uniform colors and `attach` for wearable entries. Each named part binds through a BoneAttachment3D and the inverse global rest transform. Shoes and gloves can span multiple bones. Track all links per slot and remove them before replacing an item. Consumables have no attachment. Test I003, I017 and I019 together, swap shoes, remove gear and reconnect a second player.

## Verification and delivery

Run from the repository root with Node 24+ and Godot 4.4.1. Use a writable user data and log directory for headless tests. The normal client import and overhead checks remain in the [README](../README.md#coding-agent-handoff).

```sh
npm ci
npm run verify
godot --headless --path artwork/3d --script res://validate.gd
godot --path artwork/3d
```

The [Node check](../tools/three/check.mjs) runs inside `validate:art`. It reconciles IDs, geometry buffers, hashes, embedded images, footprints, attachment names and actions. The [Godot test](../artwork/3d/validate.gd) imports the files, inspects meshes, samples every rig and palette, tries every wearable on C004, and checks the seat transform and facing of C004 at four quarter turns. The reference run loaded 606 models, 833 mesh instances, 20 rigs and 31 wearable items. All 1,240 seated transforms passed. Maximum measured foot drift during the sampled sit and stand clips was 0.259 mm.

**Before enabling the new view by default**, review all 458 furniture designs from all four sides. Inspect F003, F004, F054, F063, F066, F075 and F215 with several occupants. Try a blocked exit, simultaneous claims, an interrupted departure, opposite camera angles and a late join. Confirm wearables on every uniform and check old saves, upgrade prices, floor effects and condition tints. Repeat tests on two clients and an exported Windows build away from the source tree. Record the commit, export hash, GPU, frame times, screenshots and remaining defects. The transform test cannot detect mesh intersections or prove multiplayer behavior.

## Rebuild the source art

The checked-in [Blender file](../artwork/source/RRO-Model-Library.blend) is editable. The procedural build uses original solid definitions in [tools/art](../tools/art/) before projection, additional [props](../tools/three/props.mjs), [geometry](../tools/three/geometry.py), the rig, and the current directory. It does not read back manual Blender edits. Save those edits separately and incorporate them into the source or export them deliberately before rebuilding. Run in a clean checkout because a full build replaces the GLBs and catalog.

```sh
npm ci --prefix tools/art
node tools/three/catalog.mjs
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

# Rush & Revenue art direction

Use the same brief for models, surface textures, material maps and district art. Add the subject, dimensions, intended view, material and function after it. Keep the shared wording intact between variants. The two in-game reference captures travel with the source project.

## Shared prompt

Create original Rush & Revenue artwork with the confident shapes, carefully painted materials and readable color groupings of a polished stylized hero shooter. Aim for the visual fidelity and clarity of Overwatch while keeping this world a distinctive, welcoming place to live and work. Follow the supplied garden rock for deliberate changes of plane, warm upper edges, cool recesses and restrained mineral detail. Follow the supplied rally car for proportions, purposeful bevels, fitted seams and the separation of painted metal, rubber and glass. Establish a strong silhouette at street distance, then add construction details a player discovers at arm’s length. Give each object one dominant color family, one supporting neutral and a sparing accent. Group fine surface marks into quiet areas and focal areas. Keep wear local to exposed edges, foot traffic and points of contact. Match real material scale across neighboring objects. Let the game lights carry highlights and shadows. Keep stone, fabric and skin matte. Reserve crisp reflections for polished fittings, glass and water. Preserve visual continuity under warm interior lamps, daylight and blue evening light. Avoid heavy outlines within materials, photographic grain, repetitive noise, exaggerated gloss, brand logos and recognizable external designs.

## In-world finish

Design for the player who spots a place across the street, walks through its door, works a shift and returns after dark. Carry the same construction, scale and material identity through every view. Give parts a purpose and show where hands grip, controls travel and surfaces meet. Separate enamel, brushed alloy, rubber and glass by the shape and strength of their reflections, edge treatment and physical relief. Keep base color, normal, roughness, metallic and local occlusion information aligned where appropriate. Leave the sun, fixture light, contact shadows and reflected color to the scene. Aim for crafted, readable forms that remain convincing in motion and at arm’s length.

## Reference captures

- [Garden outcrop](../planning/art-references/outcrop.png) guides silhouette, planar changes and stone. The large forms matter more than the number of faces.
- [Rally hatchback](../planning/art-references/rally.png) guides finish separation, believable assembly and edge width. The vehicle is a reference for workmanship, even when the subject has no metal.
- [Relay forecourt](../planning/art-references/relay-target.png) is the approved concept target for the street at player height. It shows warm light against cool canopy shade, distinct coated metal, rubber and glass, a visible market interior, fittings attached to their supports, planted beds and a neighborhood with real depth. Compare against it at the same angle. The image is a design reference, separate from in-engine captures. Keep working equipment, driving clearance and local weather consistent with gameplay.

## Design through deployment

Use the [Relay reference pair, material specifications and preset plan](WORLD_VISUAL_PLAN.md) when working on streets, utilities, homes and the surrounding world.

Ryan’s Star Citizen reference describes the continuity and depth of a shared physical world. Rush & Revenue expresses that ambition through original stylized restaurants, neighborhoods and working equipment.

1. **Design the whole encounter.** Start from the approach, working position and departure. Measure clearances, sightlines, reach and movement. Decide what the player can operate, what moves, what another player sees and how the interaction ends or cancels.
2. **Build for real light.** Assign surfaces by substance and use. Scale UVs to the object, preserve tangent orientation and use linear data for normals, roughness, metal and occlusion. Keep soft rubber distinct from painted panels, glass, trim and lit screens even with the same pigment. Use appropriate maps or measured constants for uniform surfaces. Keep illumination out of albedo.
3. **Integrate in the street and room.** Check the moving sun, local light sources, indirect fill, occlusion at joins and contact with the ground. Verify material and shadow continuity through windows, thresholds and changes of detail. Preserve the scene when a player clocks in, leaves or returns.
4. **Check what ships.** Trace the material from source through import, compression, shader binding, batching and export. Exercise the interaction in both directions and after reconnect. Check client frame cost and shared state. Use existing captures and headless checks by default. With approval, compare matched views of the packaged result in daylight and at night, near and far. Record what was checked, what remains unseen and any fallback in use. Carry those findings through develop, test and master.

## Workflow

Run `node tools/art/brief.mjs texture "Honed slate, 50 cm square housing floor tile, shallow bevel"` to produce the prompt and both local reference paths. Choose `model`, `texture`, `maps` or `district`. Use the resulting prompt and supply both images as visual inputs to image generation. Pass the accepted base color as an additional input for derived relief. The references guide appearance only. Real road geometry, property IDs and gameplay measurements stay authoritative.

To reproduce the [housing slate brief](../planning/art-references/honed-slate.json), run `node tools/art/brief.mjs --recipe honed-slate`. It extracts the old B004 stone from the source model and puts it first, followed by the outcrop and car. The [accepted pigment](../artwork/3d/sources/honed-slate.png) is stored separately so `node tools/art/relief.mjs --slate` can rebuild its color and relief without another image generation. Use `node tools/three/stage.mjs` to refresh the game.

For generated meshes and procedural materials, inspect the same captures before authoring the generator. Use the measured size and direction of light, wear and surface markings to judge the result. Retain deterministic settings in the generator. Existing sprite prompts in `planning/art-prompts.json` record past work.

### Rebuilding surface detail

Run the relevant command from the project root. Keep the base color, normal and relief in register when editing an atlas.

| Material | Rebuild command |
| --- | --- |
| Lawn, pavement, asphalt and gravel with mip levels | `node tools/art/outdoor-surfaces.mjs` |
| Oak and walnut floors | `node tools/art/relief.mjs --boards` |
| Close-up material detail | `node tools/art/relief.mjs --close-ups` |
| Food and drink surfaces | `node tools/art/meal-relief.mjs` |

After staging, run `node tools/three/audit-assets.mjs` to refresh the measurements. The probe uses the headless Godot executable set in `GODOT` or the `godot` command on your path. Run `node tools/three/audit-assets.mjs --check` and `node tools/art/meal-relief.mjs --check` to verify the report and serving maps without replacing them.

### Food from stove to table

Use the same [ingredient profiles](../apps/client-godot/scripts/food_shapes.gd) for a cut on the range, on the serving plate and on a tray. The finish card uses the actual pan mesh at the requested heat. Keep skewers and grill marks attached to each piece. Set the edible mask separately from the material so bites and aging leave plates and glasses intact.

The serving baker produces two 512 × 512 maps. `relief-meal.bin` carries crumb, pores and droplets. `relief-cuts.bin` carries muscle fibers and seared flecks. Both encode slopes in red and green. The shared shader stretches the grain across fish and uses a finer repeat for meat. Run the headless `check-menu-meshes.gd`, `check-meal-finish.gd` and `check-world-grill.gd` checks under `tools/three` to compare shapes, surface settings and target poses. Each dish should use one rendering surface.

### Player and object scale

One Godot unit is one metre. The [shared scale](../apps/client-godot/scripts/world_scale.gd) puts a standing adult's crown at about 1.76 m and the eyes at 1.60 m. Standing first-person views use a 73° vertical field of view. Keep hairstyles separate from the measurement to the crown. Check the soles on the ground, the eyes against the lens and the head against each opening.

| Reference | Height from the floor |
| --- | --- |
| [Yardstick](../tools/three/yardstick.gd), including brass caps | 0.9144 m (36 in) |
| Dining cushion and seated eye line | 0.410 m and 1.227 m |
| Home seating | Eyes about 0.817 m above the actual cushion. Beds use the pillow position. |
| Dining surfaces | About 0.75 m |
| Preparation counters and stove supports | About 0.88 m |
| Ceiling | 2.65 m |

After `npm run build:server` and `npm run stage:models`, run `npm run audit:scale`. The headless check writes `index.html`, `measurements.json` and `yardstick.glb` to `run/repo-verify/scale/`. Open the report to compare any measured dimension with a player and a yardstick or import the stick into the model scene at unit scale. Its lower cap sits on the ground. The long ticks mark inches, the short ticks mark quarter inches and the back has full-width foot marks.

The check poses each head with and without hair, compares standing and seated eyes, measures both restaurant finishes and checks household bounds against saved footprints. It uses grill and pass sockets or broad level mesh faces to separate counter height from taps and shelves. [Raised fixtures](../apps/client-godot/scripts/worktop_base.gd) keep their controls attached to the original model. Mount lighting separately at ceiling height. Recheck the editor ghost after rotating and moving an item.

The report labels unassembled source parts. Street assemblies are representative samples. A vehicle's length runs along X. For actual doorway clearances, crew and seated guests on a populated shift, run `node tools/three/coworker-fixture.mjs --scale`. These checks measure geometry. Use existing captures for composition and sightlines unless a new render is approved.

### Supplier models

The [supplier catalog](../artwork/supplies.html) shows six variants of each product. Read across the columns for Patchwork, Service and Signature, with Line above Arc. Keep the same purpose and usable footprint across the family. Give each variant an identifiable profile at thumbnail size. Vary the stance, cabin, roof, storage, support structure or working face. For example, the wagon family includes a surf carrier, a spare-wheel tourer and a low panoramic roof. Give the bodywork a clear hue, contrast it with the inset panels and reserve smaller accents for trim and hardware.

Fleet vehicles use the same curved panels, wheel wells and automotive material as the garage. Commercial fixtures use fitted cases with moving leaves, shelves and hinge points. The kitchen, street and vehicle recipes are in [casework.py](../tools/three/casework.py), [operations.py](../tools/three/operations.py) and [fleet.py](../tools/three/fleet.py). Non-vehicle paint combinations live in [supplier_finishes.py](../tools/three/supplier_finishes.py).

[Body color](../artwork/3d/coach_finish.gd) comes from one shared 24-color palette. White, grey, black, silver and graphite appear more often. Each six-hour delivery and each first-car offer draws a color independently of rarity. The lot and garage show a swatch and color name. Purchases save the quoted color, and previously owned cars get one stable assignment on upgrade. Passengers, nearby players and parked views use that same color. Traffic draws locally. The supplier and parking lot derive fleet and display colors from the restaurant and vehicle IDs.

[Vehicle staging](../tools/three/car-bays.mjs) records the dominant painted pigment of each body. The vertex shader replaces that pigment while preserving the baked panel shading, contrast roofs, stripes, glass, trim and lamps. Keep the order of the 32 weighted color slots stable for existing saves.

The trim determines the factory finish. A model’s base price sets the finish range. Higher trims add a little polish within that range. Every Canto Pip stays satin. Commercial equipment costs, discounts, loans and wear leave the paint unchanged.

Only the Altair Vesper and Zenith use high gloss. Each has two collectible Signature editions in the existing six-hour dealer rotation. Epic Line gets **Matte** (3.2% per model per delivery). Legendary Arc gets **Rainbow Sheen** (0.8%). Existing owners get the finish associated with their trim. Matte panels use diffuse lighting and surface grain with no sky reflection, sun glint or rim shine. The rainbow hue follows the viewing angle. Glass, brightwork, tires and lamps retain their own response. Studio sheets show form and pigment. Compare clear coat with the [game shader](../artwork/3d/look_render.gd).

For the 50 rebuilt families, the [supplier tests](../tests/operations.test.mjs) check all 15 pairs per family against front, side and angled silhouette masks at a common scale. They flag pairs where less than 5% of the combined occupied area differs. Review the sheets in color and grayscale too. A difference in size alone can pass the mask test while leaving the designs visually repetitive.

### Surface normals

Use the [material map baker](../tools/art/material-normals.mjs) after editing material recipes or the source tailoring, accessory and meal pigments. Run `node tools/art/material-normals.mjs`, then `npm run stage:models`. Use `--check` on the baker to compare the decoded bytes without rewriting them.

- Linear red and green store signed tangent slopes around byte 128. Blue holds height on single-material pages. Paired actor and drink pages use blue and alpha for a second normal. Preserve the channel layout and mipmaps.
- Registration follows each material. The 15 patterned joint maps use the same physical pitch, stagger and orientation as the visible finish. Clothing uses rest-pose coordinates. Stock, terrain and furniture use local or world projections. Reserve flat treatment for graphic ink, lights, screens, glass and procedural effects where grain would obscure the image.
- Normal maps and Parallax enable the new slopes. Characters also need their highest detail setting. [Shared texture arrays](../artwork/3d/normal_pages.gd) keep multiple finishes in one draw. Street preparation decodes them on the client worker. Release them with the last active view.
- Run [the headless material test](../tools/three/check-normal-pages.gd) for shader inputs, quality switches and unloading. The [asset audit](ASSET_AUDIT.md) counts bound normal channels separately from color maps and records the remaining materials in `without_normals` for each sampled asset.

After rebuilding the operations source, run `blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/three/stock_review.py -- O007 O055` to review specific designs in background Blender. It writes six-view WebP sheets under `run/repo-verify/stock/sheets`. Inspect each tier before copying the approved sheets to `artwork/review/supplies`. Stage the models again to refresh the placement thumbnails. Use the headless supplier check to exercise grip alignment and hinge movement through pause and resume.

## Review

1. Check an isolated silhouette and the assembled scene. Compare a nearby object of the same material at the same distance. Keep characteristic materials recognizable at night.
2. Aim for at least 512 texels per metre on close surfaces, with aligned normals and height where appropriate. Keep tile joints continuous across cells. Check repeats, grazing angles, far mip levels and the low detail fallback.
3. Use the [asset audit](ASSET_AUDIT.md) to flag thin silhouettes and missing detail. The reference rock sets a review threshold for solids. Spend triangles on contours, bevels, insets, hinges and joins. Flat panels can stay simple.
4. Keep the current anchors until the new work has been reviewed and chosen for reuse. Update the reference files, fingerprints and brief version together so later runs can identify the exact inputs. Each recipe records the SHA-256 of its full prompt, including the subject and material instructions. The art check catches wording changes as well as swapped images.

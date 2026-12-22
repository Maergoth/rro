# Rush & Revenue art direction

Use the same brief for models, surface textures, material maps and district art. Add the subject, dimensions, intended view, material and function after it. Keep the shared wording intact between variants. The two in-game reference captures travel with the source project.

## Shared prompt

Create original Rush & Revenue artwork with the confident shapes, carefully painted materials and readable color groupings of a polished stylized hero shooter. Aim for the visual fidelity and clarity of Overwatch while keeping this world a distinctive, welcoming place to live and work. Follow the supplied garden rock for deliberate changes of plane, warm upper edges, cool recesses and restrained mineral detail. Follow the supplied rally car for proportions, purposeful bevels, fitted seams and the separation of painted metal, rubber and glass. Establish a strong silhouette at street distance, then add construction details a player discovers at arm’s length. Give each object one dominant color family, one supporting neutral and a sparing accent. Group fine surface marks into quiet areas and focal areas. Keep wear local to exposed edges, foot traffic and points of contact. Match real material scale across neighboring objects. Let the game lights carry highlights and shadows. Keep stone, fabric and skin matte. Reserve crisp reflections for polished fittings, glass and water. Preserve visual continuity under warm interior lamps, daylight and blue evening light. Avoid heavy outlines within materials, photographic grain, repetitive noise, exaggerated gloss, brand logos and recognizable external designs.

## Reference captures

- [Garden outcrop](../planning/art-references/outcrop.png) guides silhouette, planar changes and stone. The large forms matter more than the number of faces.
- [Rally hatchback](../planning/art-references/rally.png) guides finish separation, believable assembly and edge width. The vehicle is a reference for workmanship, even when the subject has no metal.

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

### Supplier models

The [supplier catalog](../artwork/supplies.html) shows six variants of each product. Read across the columns for Patchwork, Service and Signature, with Line above Arc. Keep the same purpose and usable footprint across the family. Give each variant an identifiable profile at thumbnail size. Vary the stance, cabin, roof, storage, support structure or working face. For example, the wagon family includes a surf carrier, a spare-wheel tourer and a low panoramic roof. Give the bodywork a clear hue, contrast it with the inset panels and reserve smaller accents for trim and hardware.

Fleet vehicles use the same curved panels, wheel wells and automotive material as the garage. Commercial fixtures use fitted cases with moving leaves, shelves and hinge points. The kitchen, street and vehicle recipes are in [casework.py](../tools/three/casework.py), [operations.py](../tools/three/operations.py) and [fleet.py](../tools/three/fleet.py). Non-vehicle paint combinations live in [supplier_finishes.py](../tools/three/supplier_finishes.py).

Vehicle paint in [look_render.gd](../artwork/3d/look_render.gd) takes its gloss from the trim’s list price. A $5,000 trim sits at the midpoint. Compare the sky band and sun glint across price levels in the same light. Glass, trim, tires and lamps keep their own response. The studio sheets show form and pigment. Use the game shader to evaluate clear coat.

Supplier materials use shared projected maps and vertex colors. At the Normal maps and Parallax settings the general supply shader uses packed slopes to accent the shading. The vehicle shader samples grain beneath the clear coat. Neither needs a separate baked normal map for each variant. The coverage count in the asset audit records bound maps, regardless of which channels the shader reads.

For the 50 rebuilt families, the [supplier tests](../tests/operations.test.mjs) check all 15 pairs per family against front, side and angled silhouette masks at a common scale. They flag pairs where less than 5% of the combined occupied area differs. Review the sheets in color and grayscale too. A difference in size alone can pass the mask test while leaving the designs visually repetitive.

After rebuilding the operations source, run `blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/three/stock_review.py -- O007 O055` to review specific designs in background Blender. It writes six-view WebP sheets under `run/repo-verify/stock/sheets`. Inspect each tier before copying the approved sheets to `artwork/review/supplies`. Stage the models again to refresh the placement thumbnails. Use the headless supplier check to exercise grip alignment and hinge movement through pause and resume.

## Review

1. Check an isolated silhouette and the assembled scene. Compare a nearby object of the same material at the same distance. Keep characteristic materials recognizable at night.
2. Aim for at least 512 texels per metre on close surfaces, with aligned normals and height where appropriate. Keep tile joints continuous across cells. Check repeats, grazing angles, far mip levels and the low detail fallback.
3. Use the [asset audit](ASSET_AUDIT.md) to flag thin silhouettes and missing detail. The reference rock sets a review threshold for solids. Spend triangles on contours, bevels, insets, hinges and joins. Flat panels can stay simple.
4. Keep the current anchors until the new work has been reviewed and chosen for reuse. Update the reference files, fingerprints and brief version together so later runs can identify the exact inputs. Each recipe records the SHA-256 of its full prompt, including the subject and material instructions. The art check catches wording changes as well as swapped images.

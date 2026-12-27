# Relay block on develop

[Drag between the original, the concept and the game](../../planning/art-references/relay-review.html) · [Art and performance plan](../WORLD_VISUAL_PLAN.md) · [Art direction](../ART_DIRECTION.md)

![Ultra afternoon sidewalk view from the running client](../../planning/art-references/relay-in-engine.png)

This is a 1920 × 1080 frame from the game. The repeatable test district uses the actual street, vehicle, pedestrian, market, station and weather systems. The layout, hour, outfit, car and walking pose are fixed for comparison. The comparison page fits the street views to the same aspect ratio and enlarges each pair of lettering views. The game captures in this study use **rim lighting off** across all presets. Settings on disk are untouched. Open the individual images to see their native framing. The concept and the original screenshot are for review only.

## What to carry into the next block

1. **Build the silhouette at player scale.** Match the road approach first, then the sidewalk, then the hand position. Give edges a radius, a return and a material boundary where light should catch. Keep raised lettering, canopy depth, the roof line and the shelter footprint at distance. Check all faces players can reach.
2. **Give materials different responses.** Test the same light across the rolled red enamel, brushed trim, rubber grips, display glass, warm letter faces, concrete aggregate and asphalt. Inspect a grazing angle as well as head on. Check that the finish identifier in vertex color alpha survives batching. A single noise layer on everything loses those distinctions.
3. **Separate shelter, sky and direct light.** Bake tight contact shading where parts meet. Let the moving sun cast the long shadow. Preserve reflected color, sky fill and local fixtures in shade. Inspect both the shadow under the roof and the light on the ground beyond it in morning, afternoon and night views.
4. **Give reflections a place to come from.** Check how the reflected street moves across the shop window. Look through it at the clerk and shelves, turn around inside, then walk away. In rain, inspect the change from wet open pavement to the protected pump lane. Check the same materials with expensive captures disabled.
5. **Keep the controls on the object.** Test the visible handle, the actual filler, the moving hose and the price and level on the dispenser. Use the same measurements on the server. Keep cosmetic work local and share the station meshes. Verify the packaged client before reusing the design.

## Construction and operation

The [station](../../apps/client-godot/scripts/relay_station.gd) uses three 1.51 × 6.19 m islands with centers 7.4 m apart. The two through lanes are centered 3.7 m to either side of the middle island. Gas serves both sides of the middle island. The outer units present their EV connectors to the lanes. The canopy spans 19.62 × 9.12 m with about 3.96 m of clearance. The two raised signs have 34 mm deep lettering. The market has a staffed counter, stocked shelves, glazing and an open path through the entrance.

Parking preserves the car's position and heading on valid ground. A legal stop and hose reach are separate checks. The player can get out, pick up the matching handle, connect it at the vehicle and hold to fill within 5.45 m. The server checks the car, price, payment and service result. A stop at the pump does not start the through-lane tow timer. A car overlapping a wall or island still fails placement.

The [geometry builder](../../tools/three/relay-model.gd) and [Blender bake](../../tools/three/relay_bake.py) produce a 7,563,136 byte RLY4 model. The bake uses nearby geometry for short-range occlusion out to 27 cm and supplies a mipmapped 512 × 512 RGBA8 atlas. Red and green hold the roadside sign's letter depth and contact. Blue and alpha hold the canopy lettering, which previously had no local contact map. The client [loads three shared meshes](../../apps/client-godot/scripts/relay_fittings.gd) once during preparation. The four placements below cover the baked assembly only. The shop, interactive parts, lighting and neighborhood add their own costs.

| Assembly | Near triangles | Distance behavior |
| --- | ---: | --- |
| Shell and lettering | 49,132 | A second index set uses 21,740 triangles at distance |
| Small fittings | 94,000 | Retire at 38 m with a 4 m margin |
| Two planted beds | 2 × 34,832 | Retire at 69 m with a 4 m margin |

## The neighboring block

The site list defines the pilot area. [Street zoning](../../apps/client-godot/scripts/district_roads.gd) marks the station and eight adjacent 40 m cells. Tree crowns continue one intersection farther, covering up to 21 cells. A change to the site list rebuilds the affected batches. The server still supplies the ordinary street, parcels and appearances. These changes add no player snapshots, persistence or simulation work.

- [Trees](../../apps/client-godot/scripts/street_arbor.gd) share two batches for branches and crowns. Curved leaves, branching bark, ground cover, planting and transmitted sunlight replace the solid clumps near the forecourt. Each clump uses 2,016, 792 or 216 triangles. Small sprays hang below forked branches to hide the inner crown at sidewalk height. The headroom check covered 128 sidewalk trees, with a 2.30 m minimum, and tested the branches over traffic on both sides of the forecourt for 4 m clearance. A branch uses 144, 96 or 36. The original species, sidewalk locations and collision sizes are retained.
- [Unoccupied houses](../../apps/client-godot/scripts/street_residences.gd) use profiled sashes, recessed glazing, stone, timber siding, planted entrances, standing seams and balcony rails. Their [material shader](../../apps/client-godot/scripts/street_residences.gdshaderinc) carries the joints into the distance. The panes approximate a reflected environment and room depth. The pilot leaves player-built homes and usable garage geometry alone.
- [Street pedestrians](../../apps/client-godot/scripts/relay_pedestrian.gd) use a shared 487,412 byte bundle for fitted details. Directional shading follows the sweep of the hair. Warm cheeks and cooler eye sockets, softer arm joints, cast shadows under the sleeves, fabric folds, corrected badge normals and shoe contacts follow the moving rig. A visible pedestrian retains the same outfit through a close crossing. Hidden or distant rigs switch back and release their sunlight registrations. The clerk and other players retain their original clothing and motion.
- Both planted beds use bent blades, gold seed heads, marigolds and mulch. Each saves 688 triangles at close range and uses the original batch. Direct sun can still clip small warm highlights.
- At the counter, an approximation of the ceiling strips and window facing lights the clerk. Warm pendant spill and short-range occlusion anchor the till, citrus cups, shelves and vertical battens. The customer-facing display and labels are part of the model. The existing clerk interaction still handles purchases.

## Light and reflections

**Cloud banks.** The [offline generator](../../tools/three/relay-clouds.mjs) combines soft billows into a continuous 2048 × 256 ring. The 2 MiB data page stores two components of the slope, light exposure and coverage. The mip chain adds about 0.67 MiB in memory. One page serves all Relay sites. The [sky shader](../../apps/client-godot/scripts/relay_clouds.gdshaderinc) lights two layers from the regional sun and uses the existing noise texture for wisps and higher cloud. The upper layer thickens with the forecast and becomes gray with rain. The camera, street glass and mirrors share sky direction. These are projected shapes and approximate shading. The low banks have no free-flight parallax or independent weather simulation.

The [street controller](../../apps/client-godot/scripts/street_sun.gd) blends four neighboring cell weights as the player moves. The effect is full through the adjacent block centers and reaches zero at the next centers. The test moves the camera one meter at a time in and back out over 140 m on the loaded street. It verifies the weight sent to the shader on each step. The Ultra p95 interval was 4.601 ms, with a 4.700 ms maximum. A separate check confirms that rotating the street for an interior preserves the sky and sun alignment.

**Raised lettering.** The light field cannot resolve a 34 mm return. The bake measures height directly from the letter mesh and integrates the obscured fraction of the sky in physical units. The shader darkens indirect light where the letters meet the enamel. Five steps across the height map occlude direct light along the regional sun direction. The close comparisons switch only the indirect letter term, leaving that cast shadow, bezel, all other occlusion and the camera fixed.

The [street sun](../../apps/client-godot/scripts/street_sun.gd) follows the region's day and weather. The [street shader](../../apps/client-godot/scripts/commute_surface.gdshader) applies directional shadow attenuation to direct sunlight only. The [district light field](../../apps/client-godot/scripts/street_radiance.gd) approximates sky occlusion and first diffuse bounce from the heights and colors of streamed roofs, walls and foliage. Its rotating grid holds 10 × 10 pages of 40 m each at 64 × 64 texels per page. That 0.625 m sampling interval suits large shapes. Baked contacts and animated shoe contacts handle smaller details.

| Preset | Directional shadow maps | Reflection treatment |
| --- | --- | --- |
| Performance | Field shelter only | Sky, material and station approximations |
| Balanced | Single map to 38 m | Same low-cost treatment |
| High | Two blended splits to 76 m | Same low-cost treatment |
| Ultra and Ultra RT | Two blended splits to 112 m | Also shared shop reflection and wet pavement capture with screen-space reflections |

[Fixture shading](../../apps/client-godot/scripts/forecourt_light.gdshaderinc) evaluates canopy strips, downlights, spill and local reflections analytically. [Shop windows](../../apps/client-godot/scripts/shop_windows.gd) share a clipped planar view. Rain above 0.04 permits a second view for the wet apron. A separate layer keeps the reflectors out of their own captures. Each capture needs a visible surface facing the camera, fades over 22–29 m, stops by 30 m and releases its resources beyond 46 m or when disabled. Drying releases the wet view. Refresh is limited to about 15 Hz at rest and about 60 Hz for small camera movements. Larger changes can refresh immediately.

These are bounded real-time approximations. Even Ultra RT uses this district light field and these projected reflections. No full path-traced street or hardware ray-traced bounce was measured.

## Before and after

[Compare the original build with the current block](../../planning/art-references/relay-review.html#baseline) · [Compare only the latest pass](../../planning/art-references/relay-review.html#atmosphere)

The first Relay captures counted geometry without recording GPU time. We subsequently recovered revision `72a9490` from Git and **remeasured** it alongside the previous block and the current client on one RTX 5090. The previous block already had the rebuilt station, directional shadows, street materials, detailed trees and the first pedestrian pass. Its preserved project export source had the 7,422,952 byte station and 465,572 byte tailoring bundle. The current client adds the new sky, foliage, planted beds and character shading.

**Elapsed frame time in ms, median / p95**. Lower is faster. The values below use VSync off and no frame limit.

| Preset | Before overhaul | Previous block | Current |
| --- | ---: | ---: | ---: |
| Performance | 0.519 / 0.608 | 0.586 / 0.704 | 0.585 / 0.683 |
| Balanced | 0.545 / 0.645 | 0.685 / 0.820 | 0.678 / 0.807 |
| High | 0.539 / 0.637 | 0.743 / 0.922 | 0.739 / 0.951 |
| Ultra | 0.615 / 0.870 | 1.245 / 1.778 | 1.259 / 1.786 |

**District GPU time in ms, median / p95**. This excludes auxiliary viewports. It overlaps other frame work and cannot be added to elapsed frame time.

| Preset | Before overhaul | Previous block | Current |
| --- | ---: | ---: | ---: |
| Performance | 0.162 / 0.164 | 0.281 / 0.285 | 0.276 / 0.280 |
| Balanced | 0.251 / 0.253 | 0.503 / 0.728 | 0.509 / 0.710 |
| High | 0.307 / 0.311 | 0.677 / 0.893 | 0.686 / 0.883 |
| Ultra | 0.579 / 0.832 | 1.206 / 1.748 | 1.224 / 1.758 |

On Ultra the full overhaul added 0.644 ms to the typical elapsed frame, roughly doubling its time. This pass accounts for 0.014 ms of that difference in this scene. The changes between the two recent passes are small enough that timing variation matters. The earlier paced runs clustered around 4.17 ms, masking most of the cost. Visible Ultra draws went from 175 to 229 to 229. Primitive counts went from 364,982 to 558,532 to 556,500. These comparisons measure whole revisions. They cannot assign a cost to an individual shader, reflection or shadow pass.

The [shared profile](../../tools/three/profile-relay.gd) uses Godot 4.4.1 Forward+, 1920 × 1080 output, each preset’s normal internal resolution, 73° field of view, fixed camera, regional hour 14.25, cloud 0.16, the same outfit request, car, clerk and street data, with rim lighting off. Each revision renders its own geometry, lighting and pose. After 1.5 seconds of warm-up, each of three consecutive windows discards 24 frames and measures 360. Each column reports the median of the three window medians and the median of their three 95th percentiles. This is a stationary view with traffic paused. It cannot predict multiplayer FPS, warm-up stutters, sustained driving or slower hardware.

To repeat with render approval, prepare independent project copies and stage each with its own `node tools/three/stage.mjs`. Run Godot's headless import first on a clean copy. Pass the absolute path to the **same current** profile script to each project and supply an isolated output directory, preset and `uncapped` after `--`. Use the hidden-window precautions below, disable VSync and allow 10,000 frames for the unpaced test. The test verifies the engine's frame limit and VSync state. The evidence on this workstation is in `run/relay-study/steady_<preset>_<old|block|new>/`. The median and p95 pairs below use a separate, paced route.

## Local measurements

One RTX 5090, 1920 × 1080 output, Godot 4.4.1 Forward+ except for the OpenGL Compatibility check and the project's custom 4.8 development engine for Ultra RT. The stage size is the actual district viewport reported by the game. Ultra uses 150% scaling. The custom engine reported a different viewport, so these rows cannot establish relative renderer speed.

All times are milliseconds. Prep measures shared station and cloud preparation once. GPU values cover the district viewport only and omit auxiliary reflection views. Wall values are elapsed frame intervals and include pacing. Each p95 is the 114th sorted sample of 120 after warm-up. The last column is the longest interval in the short approach.

| Preset | Stage | Prep | Street GPU p95 | Wet GPU p95 | Street wall p95 | Wet wall p95 | Drive wall p95 | Drive max |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Performance | 1440 × 810 | 15.880 | 0.276 | 0.242 | 4.373 | 4.421 | 4.432 | 4.689 |
| Balanced | 1920 × 1080 | 15.727 | 0.530 | 0.433 | 4.424 | 4.415 | 4.492 | 4.850 |
| High | 1920 × 1080 | 15.854 | 0.679 | 0.533 | 4.418 | 4.404 | 4.629 | 4.924 |
| Ultra | 2880 × 1620 | 15.631 | 1.448 | 1.553 | 4.653 | 4.674 | 4.669 | 4.876 |
| Ultra RT | 1920 × 1080 | 20.072 | 0.783 | 0.918 | 4.438 | 4.587 | 4.684 | 4.852 |
| OpenGL Balanced | 1920 × 1080 | 17.718 | 1.544 | 1.153 | 4.298 | 4.322 | 4.438 | 5.411 |
| Windows pack Ultra | 2880 × 1620 | 15.189 | 1.438 | 1.608 | 4.694 | 4.508 | 4.548 | 4.978 |

The Ultra street frame reported 229 visible draw calls and 556,500 primitives. The previous block recorded 229 and 558,532. The station-only checkpoint recorded 222 and 501,764. The new route waits for the market clerk before measuring. A first preparation on one earlier run took 217.655 ms. The initial repeat took 13.645 ms. Three further Ultra launches measured 13.165, 13.310 and 13.218 ms. The cause of the spike remains unknown. These runs reused the operating system cache. Preparation runs while loading the district, before driving.

A separate headless comparison of four two-story houses measured 0.564 ms for the ordinary profiles and 0.842 ms at Relay. Five-story apartments measured 0.934 ms and 1.285 ms. Both used five batches. Shared tree preparation took about 1.04 ms. Local pedestrian poses averaged 21.1 µs against 14.4 µs for the ordinary walk. The first local pose took 1.650 ms.

**Scope of timing.** The median frame intervals cluster near 4.16 ms, consistent with pacing. The drive uses the real cockpit and chassis for 120 steps of 1/60 s and coasts 9.46 m toward the island. It starts with the block loaded and traffic simulation suspended. This checks the cost of a short approach. It cannot establish live multiplayer frame rates, streaming hitches on a long drive, lower-end performance or gains against an older build.

To detect silently missing effects, the [capture test](../../tools/three/check-relay-view.gd) compares the same view with each effect suppressed. It samples every fourth pixel on both axes and counts a change over 0.04 in any RGB channel. On Ultra, 18.54% of street samples changed with directional shadows, 11.15% of shop samples with reflected glass and 8.03% of wet market samples with the wet film and screen reflections together. Ultra RT measured 18.18%, 11.02% and 7.84%. Switching off the new cloud treatment changed 15.90% of the Ultra sky study. Disabling only the pedestrian as a shadow caster changed 0.70% of the sidewalk view, including self-shadow. Switching off only letter occlusion changed 0.41% of the entire canopy view and 0.66% of the roadside view on Ultra. The effect registered at every preset, including Performance. These checks establish a visible signal. Judge the strength on the enlarged images.

## Verification and reproduction

All 17 targeted headless client checks passed. This visual pass changed no server code. The prior station pass ran 59 targeted server tests. The client checks include neighborhood bounds, the four atlas channels, regional tree placement, housing, six outfits, animation, unloading, traffic, controls, energy and parking. The material sweep examined 205 outdoor materials headlessly. The local services integration covered gas and EV use, receipts, snack persistence and clinic purchases. Validation found zero errors and warnings across 414 scripts.

A local Windows Desktop resource pack passed the station check. Of 26 Ultra images, 21 were byte-identical to development, including the street, sky in two weather states, sunset, trees, lettering and pedestrian. In the remaining images the sampling threshold found 0% changed at the wheel and shop, 0.0015% at the counter, 0.0085% in rain and 0.6181% in wet reflections. Stationary views hold the sunlight sample for a repeatable comparison. The clerk, reflections and weather effects still update. No installer or live release was published.

For routine headless validation, set `GODOT` to the Godot console executable and run from the repository root. The material helper is a library. Use its driver to avoid the SceneTree launch error.

```powershell
node tools/three/stage.mjs
npm.cmd run validate:godot
npm.cmd run build:server
node --test tests/commute.test.mjs tests/vehicle-energy.test.mjs tests/street-presence.test.mjs
foreach ($case in 'relay','relay-arbor','relay-walk','relay-view','street-houses','commute-reserve','street-activity') {
  & $env:GODOT --headless --path apps/client-godot --script "../../tools/three/check-$case.gd"
  if ($LASTEXITCODE -ne 0) { throw "Failed $case" }
}
node tools/three/check-commute-live.mjs --profile-street --materials
node tools/three/check-shared-ride.mjs --services
```

For a model change, follow the [art brief](../ART_DIRECTION.md) and compare both references. Set `BLENDER` to the Blender executable. The local bake used Blender 5.3.1 in its own background process with factory defaults. It leaves the artist's open scene alone.

```powershell
$study = (New-Item -ItemType Directory -Path run/relay-study -Force).FullName
& $env:GODOT --headless --path apps/client-godot --script ../../tools/three/relay-model.gd -- "$study/relay-source.bin"
if ($LASTEXITCODE -ne 0) { throw "Relay geometry failed" }
& $env:BLENDER --background --factory-startup --disable-autoexec --python-exit-code 1 --python tools/three/relay_bake.py
if ($LASTEXITCODE -ne 0) { throw "Relay bake failed" }
node tools/three/relay-tailoring.mjs
node tools/three/relay-clouds.mjs
node tools/three/stage.mjs
```

The [staging step](../../tools/three/stage.mjs) validates and copies `artwork/3d/models/relay.bin`, `relay-tailoring.bin` and `relay-clouds.bin` into the exportable runtime data. Check a local Windows Desktop export with the same route using `--main-pack` before shipping a model revision.

Only repeat rendered checks with approval. Use isolated app data, a hidden window positioned off the desktop, input disabled and a pre-existing absolute output directory. The capture script takes the output directory, preset name and `profile` after the argument separator. Use the project RTX staging path for Ultra RT. Stock Godot falls back to Ultra. The test locks the seed to 73921, uses a fixed comparison station named Southeast at (1460, 1010) and starts at the player's eye height, offset (−12.62, −6.74) from the station.

The [district fixture generator](../../tools/three/relay-district.mjs) can replace the comparison street with the normal server layout. Run `node tools/three/relay-district.mjs` after building the server. For an individual capture, point `RRO_RELAY_DISTRICT` at one generated JSON file. Central at (1500, 1090) uses `fuel-0.json` and Southeast at (2420, 1730) uses `fuel-4.json`. Both were captured from a fresh in-memory Mid-Atlantic world. The former shows five-story apartments, while the latter opens onto water. Neither requires a live account.

Results on this workstation live in `run/relay-study/atmos_<preset>/`, `run/relay-study/atmos_central/` and `run/relay-study/atmos_southeast/`. The block route includes the approach, sidewalk, portrait, houses, porch, canopy, sign, pumps, market, counter, reverse view, changing weather and drive. The daylight, morning, night, rainy afternoon and wet dusk hours are 14.25, 8.25, 21.5, 16.25 and 18.06. The 14.25 sky views compare forecast values 0.16 and 0.52 with the clock fixed. The additional sunset view is at 17.72. The comparison page bundles the street, portraits, trees, cloud cover and both letter studies in planning, outside the shipped client.

## Remaining review

Review high cloud edges in motion and highlights on the planted beds. The reference still has finer detail in the face and more variation across distant tree shapes. At the porch, inspect the thin dark edge along light trim in motion. Verify motion across the outer tree line and close pedestrian crossings. Before wider rollout, test slower hardware, a cold drive through several districts, two live players observing a fill and the full installed player route into the restaurant. Keep the [world plan](../WORLD_VISUAL_PLAN.md) as the checklist.

# From the sidewalk to the shift

**World art and performance plan · Relay implementation on develop · No release scheduled**

The goal is a single believable neighborhood where a player can leave home, drive to Relay, fill the car, buy a snack, work a shift and return after dark. The restaurant sets the standard for the supporting systems. Every object that invites an action should look usable and work where the player sees it. The same place, light and activity should persist when the camera moves or the player changes roles.

**First deliverable** — One working Relay block in its actual neighborhood, viewed from the sidewalk, the driver’s seat, the pump and inside the market. Prove the result in motion across presets before expanding the work to the rest of the city. Rebuild any asset or rendering path that prevents that result. Preserve saved addresses, ownership, route destinations, player builds, economy and accessibility.

The [Relay implementation and measured results](performance/RELAY.md) cover the current block. [Compare the actual sidewalk frame with the target](../planning/art-references/relay-review.html) or open the [game frame](../planning/art-references/relay-in-engine.png) directly. The [earlier handoff](WORLD_PASS_HANDOFF.md) preserves the original findings. Open boxes below include work awaiting wider validation.

For larger cities, terrain, housing density and country estates, see the [city expansion plan](CITY_WORLD_PLAN.md). It separates the proposed street dimensions from the existing regional map scale.

## The reference pair

| Ryan’s supplied gameplay screenshot | Selected art target |
| --- | --- |
| [![Relay in the supplied game screenshot](../planning/art-references/relay-before.png)](../planning/art-references/relay-before.png) | [![Relay daylight concept from the same sidewalk](../planning/art-references/relay-target.png)](../planning/art-references/relay-target.png) |
| Original camera and layout reference. Predates the local work. | Generated concept. It shows the intended finish. It is not a frame from the engine. |

Use the screenshot for composition and physical layout. Use the target for construction, hierarchy, material response and lighting. Match the front corner of the canopy, the right-hand pylon, the gap to the shop and the sidewalk horizon before judging differences. Keep the server’s actual fuel types, prices and branch name. The concept does not determine the number of handles or inventory items.

The visual style is polished, stylized 3D with restrained outlines. Keep broad shapes readable, give corners enough curvature to catch light, and reserve small detail for places the player can reach. The comparison to Star Citizen is about continuity, shared activity and tactile interaction. Use original Rush & Revenue designs throughout.

## What should change in this view

| In the supplied view | Target and proposed work | Evidence to collect |
| --- | --- | --- |
| Gray sky and little separation between shelter and street | Use the regional sun for sky, silhouettes and directional shadows. Add depth to clouds, cooler shaded fill, reflected warmth from concrete, softer overcast and convincing late light. | At matched hours, the sign, pedestrian, eaves and car agree on shadow direction. Clouds reduce contrast. Rain and night still look like local weather. |
| A nearly uniform dark canopy | Build folded fascia, curved corner returns, seams, a contrasting metal lip, a paneled soffit, recessed strip fixtures and bolted column collars. Let light spill onto the posts and pavement. | A readable underside in daylight, illuminated work areas after dark and no bright patch leaking through the roof. |
| Flat sign panels on bare posts | Use a rounded, double-sided sign case, shadowed return, restrained fasteners, readable raised lettering, divider, mounting flange and anchors. Number real service positions consistently. | The sign reads on approach and survives a close orbit. No duplicate text, floating faces, aliasing or false interactive controls. |
| Pump cases, hoses and screens share one mottled finish | Model the recesses and openings. Separate coated steel, brushed fittings, dark rubber, injection-moulded grips, glass and lit displays. Show real meters, hook, nozzle, cable strain relief and inlet. | The pickup area and return cradle coincide. The cable reaches the actual inlet. Gas and EV remain distinct in grayscale and at night. |
| Shop windows read as solid blue panels | Build slim mullions, sill, translucent or selectively reflective panes, visible shelf depth, stock, counter and the actual clerk. Keep reflections weaker under the canopy. | See through the shop from the pump, then walk to the same counter and look back. No replacement room, repeated clerk or exposure jump. |
| Flat gray apron and an empty green slab | Separate asphalt, aggregate concrete, metal drain, painted lines, curb returns, expansion joints and local tire wear. Use rounded striped bollards, mulch, grasses, broad leaves and small orange flower clusters. | Grounded wheels, feet and posts. No floating islands, tiling shimmer, trip hazards, new collision on decorative grass or obstruction of a door. |
| Background houses, trees and people appear disconnected | Improve house reveals, roof edges, glazing, porch depth, trunk transitions, grouped foliage and directional highlights. Ground feet and tires. Keep distant silhouettes stable. | The same details and colors survive the drive away. Avoid hard pop, oversized outlines, sliding shadows or NPC disappearance at a block boundary. |

## Work order

### 1. Establish a reproducible route and fix conflicting rules

- [x] Prepare a [repeatable Relay district](../tools/three/check-relay-view.gd) with both lane types, adjacent houses, a pedestrian and a vehicle. Record the seed, site, weather, clock, actor poses, cameras, renderer and presets.
- [ ] Add a nearby restaurant with live guests to the same fixture. Record the field of view and compare the approach under load.
- [ ] Record the currently deployed comparison build separately from the local branch under development. Use the original screenshot as qualitative evidence only. A performance comparison needs the same fixture on both builds.
- [x] Player parking uses the [rotated vehicle footprint and active driving lanes](../apps/server/src/parking-ground.ts). Marked spaces still guide navigation and allocate guest cars. See [parking regressions](../tests/commute.test.mjs).
- [x] Resolve the pump false-tow case and inconsistent reach checks documented in the [handoff](WORLD_PASS_HANDOFF.md#first-issues-to-resolve). Verify the physical gas and EV service loop against a local server.
- [ ] Verify forward, reverse, offset and perpendicular stops with a compact, a long vehicle and an EV at a busy station with two players and retries.
- [ ] Record camera and collision bounds before replacing models. Use measured dimensions for the eye, shoulder clearance, nozzles, hose travel, pump caps, parking, door swing and vehicles. Preserve clear paths between the sidewalk, pumps and market.

**Exit check** — The full route is repeatable with correct parking, billing and entry. A visual change can be evaluated independently of a broken stop or camera.

### 2. Prove outdoor light and material separation first

- [ ] Trace the actual sunlight from [regional weather](../apps/client-godot/scripts/room_weather.gd) through [street lighting](../apps/client-godot/scripts/street_sun.gd), [material bindings](../apps/client-godot/scripts/scenery.gd) and the [street shader](../apps/client-godot/scripts/commute_surface.gdshader). Compare the standard and NVIDIA Vulkan builds at matched settings. Record the upscaler and internal resolution. Confirm directional attenuation on the road, occupied buildings, canopy, people, vehicles and props. Check that the street light contributes only once when an interior shares the world.
- [x] Keep direct sunlight, sky, diffuse bounce, local fixtures and emission separate. Use the streamed height and color field for approximate ambient occlusion and a diffuse bounce. Add local contacts where the coarse field misses a join. Keep moving sun shadows out of base textures.
- [ ] Check bright roofs over open air, dark soffits, thin fences and tall buildings for false darkening across districts.
- [ ] Use stable shadow coverage, bias matched to detail, overlapping splits and distance blending. Compare moving shadow edges at each transition. Check the cost of casters separately from the cost of lit fragments. Buildings beyond the active region should retain daylight, silhouette and atmospheric depth.
- [x] Carry named Relay finishes through geometry and instance packing. The [station check](../tools/three/check-relay.gd) verifies concrete, enamel, alloy, rubber, displays, trim and separate glazing.
- [ ] Verify finish and colour independently on the installed approach and on the way back out. Check the packed shader response after each distance transition. Audit surfaces outside the station before assuming they share the same coverage.
- [ ] Build a small material test scene using actual Relay parts. Inspect the same painted panel, trim, hose, display and concrete under daylight, shade and warm task light. Rotate the view to catch false highlights and inverted normals.

**Exit check** — A player can distinguish metal, glass, painted steel, concrete and rubber from their response to light, including when two parts have the same color. A moving sun casts a single coherent shadow. Close contacts remain legible in diffuse weather.

### 3. Finish Relay as a working place

- [x] Replace the key box silhouettes in [Relay](../apps/client-godot/scripts/relay_station.gd) with shared bevelled profiles. Batch static trim and bolts by finish, reuse repeated pieces, retain coarse collision and separate moving mechanisms. Place the canopy, sign, posts and shop first. Add small fittings only after checking those proportions.
- [x] Build the planting beds, curb, pavement seams and lane paint as a coherent ground assembly. Keep beds out of traffic sightlines. Put large forms in every preset. Add close leaf clusters, metal edge catches and small surface marks with distance-aware detail.
- [x] The [forecourt shader](../apps/client-godot/scripts/forecourt_light.gdshaderinc) computes a bounded canopy and market light contribution separately from sunlight. See [Relay measurements](performance/RELAY.md).
- [ ] Inspect contact lighting on the moving hand, nozzle, bodywork and inlet under the canopy through dusk. Watch the task area as the driver passes between the shop, shade and direct sun.
- [x] Use shared, clipped reflections on the market panes and wet forecourt on Ultra and Ultra RT. Check the view of the clerk and shelves, the return view, the distant approach and release of the dry pavement capture.
- [ ] Test pane clipping and transparency sorting with moving hair and hoses, continuous nighttime transitions and glass on more distant properties.
- [x] Use the handle, vehicle port, hold, release and rehang sequence. The dispenser shows quantity and price. See [physical service](../tools/three/check-road-services.gd) and [vehicle energy](../tools/three/check-vehicle-energy.gd). The [moving cover](../apps/client-godot/scripts/dispenser_handle.gd) swings clear when the handle is lifted. Check the observer's view during the walk to the car as well as after docking.
- [ ] Check the driver's view of the fuel and battery gauges across trims during filling, cancellation and reconnect.
- [ ] Check interruptions during every step. Include loss of focus, walking away, an occupied pump, changed car, insufficient cash, full tank, disconnect, duplicate acknowledgement and unloading the block. The server owns fuel, money and saved parking. Reconstruct cosmetic motion locally from shared state. Let a second player verify that the result makes sense.

**Exit check** — Compare the sidewalk, close pump, driver and shop views to the reference pair. A player can distinguish gasoline from charging, use both correctly, see the market from the forecourt and recognize the same place after dark.

### 4. Extend proven work across supporting systems

The [rim-off block study](performance/RELAY.md#the-neighboring-block) and [interactive comparison](../planning/art-references/relay-review.html#atmosphere) capture Relay. Shared sky, trees, pedestrian shading, exterior finishes and interior materials now extend beyond it on develop. Review the [portrait](../planning/art-references/relay-review.html#portrait), [tree silhouettes](../planning/art-references/relay-review.html#trees) and [weather](../planning/art-references/relay-review.html#weather) against current builds in other districts. Check the canopy and roadside lettering with only local occlusion switched off and on. Retain reflections, cast shadows and the moving regional sun. Include a player-built home and an active restaurant on the same route.

| Order | Place | Reuse and acceptance |
| --- | --- | --- |
| 1 | Sidewalk, curb, residential row and public parking | Reuse paving, metal trim, planting, foliage, working daylight and curb dimensions. Place customer cars according to real visits. Respect neighboring lots and protect the driving path. Make the city street, map, parked vehicles and collision data agree. |
| 2 | Homes and garages | Share saved geometry, finishes, roof coverage, light switches and glazing from both sides of the threshold. Preserve private furniture visibility rules. Exercise bare land, an expanded house and a 20-floor test home with 1,000 pieces. Fit a car through a placeable garage door and leave it there across reconnect. |
| 3 | Restaurant exterior and shift | Keep the active room visible from the sidewalk before joining and after clock-out. A door is a barrier. The front of the host stand is the interaction point. Protect the existing kitchen, dining, mirrors and table service from lighting or performance regressions. |
| 4 | Clinic, dealer, utility buildings and pier | Reuse real shopfronts, signage, entry lighting, floor contacts and furniture. Check the approach, physical service, driveway, on-foot exit, bench, railing and waterfront at night. Make water edges and distant buildings agree with nearby geometry. |
| 5 | Driver, pedestrians and phone | Finish cabin materials and gauge readability across trims. Check the physical Maps screen and mounted phone in both lighting extremes, including zoom and route endpoints. Check natural pedestrian contact, continuous motion and street reflections. Avoid active phone or arcade rendering when the device is put away. |

For each location, keep a matched approach, close interaction, reverse view and departure. Retain one editable source of building dimensions and transform it consistently for the editor, street representation, live room, collision and map. Avoid duplicating a shift or running every distant interior.

### 5. Verify the delivered build

- [ ] Use the [art workflow](ART_DIRECTION.md) with the source, target and project references. Record dimensions, finish assignments, trim widths, texture density, generation settings and expected usage in source control. Keep reference PNGs in planning, outside the shipped client.
- [ ] Check actual import settings, texture channels, mip levels, compressed equivalents, mesh normals and tangents, collision, shadow masks, shader variants and low-detail replacements. Verify the exported package contains the runtime assets. Test an empty cache and an existing player installation.
- [x] Use targeted headless checks for the changed components. Reserve rendered comparisons for explicit approval. Use an isolated profile with disabled focus and input capture, an in-game camera and saved output only. Never inspect the user’s desktop or other windows. Keep untouched component suites out of routine CI.
- [ ] Compare source and installed builds at the same route positions. Record build IDs, hardware, renderer, settings, performance, visual differences, results, known fallbacks and any untested configurations. Use a restored copy of an older save to check vehicle, home and account compatibility.
- [ ] When a release is requested, stage coherent changes on develop, validate on test and promote the validated revision to master. Use the normal unique Windows release tag. Verify patch intake, correct client/server pairing and the installed assets. Keep an earlier compatible package and a save backup for recovery. No publication is part of this plan.

## Material specifications

Preserve the shared target of at least 512 texels per metre for surfaces within reach. Favor reusable tileable pages and trim strips. Choose a uniform finish where it describes the surface better than added noise. Store albedo as color and normal, roughness, metallic, occlusion and height as linear data. Register channels in the same coordinate frame. Use subtle relief and geometry for different scales of detail.

| Surface | Geometry and maps | Light response |
| --- | --- | --- |
| Enamel and painted trim | Folded edges, rolled corners, aligned panel seams and a quiet paint normal. Keep metal underneath the intact paint. | Broad colored panels with a tighter dielectric highlight along the edge. |
| Exposed steel and aluminum | Real thickness at rails and brackets. Directional brushed normal and roughness variation aligned to the part. | Reflect surrounding colors with controlled streaks. Keep paint and bare metal distinct. |
| Rubber, grip and moulded plastic | Cable curvature, strain relief, seams and shallow grip pattern. Restrict wear to the handle and socket. | Soft broad response on rubber, sharper edge on plastic. |
| Glass, LCD and lettering | Separate lens, bezel, inset digits, sign case and raised letters. Keep glyphs clean. | Angle-dependent reflection with legible numbers. Constrain emission to lit parts. |
| Asphalt, concrete, painted stripe and mulch | Independent aggregate scale, chip size, curb profiles and joint patterns. Marks stay fixed to the surface in motion. | Matte response, local contact and distinct wetness when weather calls for it. |
| Leaves, bark, walls and roofs | Layered leaf silhouettes, directional wood grain, measured masonry and fitted roof edges. | Warm exposed planes, cooler recesses, soft canopy occlusion and readable facades at distance. |

## Presets and performance

These settings come from [video settings](../apps/client-godot/scripts/video_settings.gd) and the local street lighting work. They are the starting point for measurement. Hardware capability and custom settings can change the effective values. All presets keep the composition, physical actions, signage, important silhouettes, material identities, day/night cycle, path clearance and accurate saved state.

| Preset | Existing scale / AA | Lighting / shadows / surfaces / reflections / characters | Proposed cost control |
| --- | --- | --- | --- |
| Performance | 75% / off | 0 / 0 / 0 / 0 / 0 | Respect disabled shadow maps. Use primary shapes, vertex colors, analytic sun and precomputed shelter and contact shading. Keep lettering and instruments legible. |
| Balanced | 100% / 2× | 1 / 1 / 1 / 0 / 1 | One near directional map, currently 38 m. Shared material pages, inexpensive sky reflection and nearby indirect fill. |
| High | 100% / 4× | 2 / 2 / 2 / 0 / 2 | Two blended splits, currently 76 m. Normal detail, contact shading, richer foliage and local bounce. |
| Ultra | 150% / 4× | 3 / 3 / 3 / 1 / 2 | Two blended splits, currently 112 m. Near surface relief, stronger reflection detail and cached stationary fixture occlusion. Profile pixel cost before adding passes. |
| Ultra RT | 150% / 4× | 4 / 3 / 3 / 3 / 2 | Preserve the Ultra base. Use supported ray effects only where measured and visible. Check feature detection and fallback. The current street bounce field is an approximation, including on this preset. |

**Measure before choosing cuts.** Use the [earlier results](performance/OPTIMIZATION-RESULTS.md) for methodology. Those measurements concern different work and hardware. See [the Relay measurements](performance/RELAY.md#local-measurements) for the local checkpoint. A matched deployed-build baseline remains open.

1. Repeat the same seeded drive, stop, turn, fill, market entry, exit and approach to a busy restaurant. Include a cold first visit and at least three warm passes per supported preset. Hold resolution, route, traffic, time, weather and camera constant within each pair. Record true internal resolution, upscaler, frame generation, VSync, renderer and hardware. Measure native rendering separately from generated frames.
2. Report median, 95th and 99th percentile and worst frame time separately for CPU, GPU and total elapsed frame. Record frames over 16.7 and 33.3 ms, draw calls, visible geometry, shadow submissions, memory, shader builds, texture uploads, block attachment time and unloading. Track network round trips, server work and payload bytes independently. A waiting client can hitch while the renderer is idle.
3. **Proposed review thresholds** — On hardware that already sustains 60 fps, aim for 16.7 ms at the 95th percentile and no new reproducible stalls above 33.3 ms while driving. Investigate any repeatable regression above 5% in the 95th percentile on any preset, including slower devices. Treat these as engineering targets pending baseline measurements. Never report a headless timing as GPU performance.
4. If CPU bound, share mesh templates, instance static fittings, cull complete groups, cache unchanged layouts and time-slice attachment. If GPU bound, measure overdraw, shadow submissions and texture bandwidth before changing quality. If server bound, cache stable parking and frontage work and send changes only for nearby gameplay. Keep weather shading, motion, cosmetics and instruments local. Avoid a new per-frame network dependency.
5. Use covered loading time and spare time during existing door and vehicle interactions for likely first-use work. Avoid artificially extending interactions. Warm the actual shader variants and keep CPU decoding off the main thread. Retain inexpensive distant blocks without expanding simulation range. For stationary light, cache geometry-dependent visibility and invalidate the edited area on a rebuild. Keep the sun, moving people, doors and cars dynamic.

## Review sheet

Use one row per view, build and supported configuration when measurement is authorized. Attach evidence to the eventual change. An unobserved result stays open.

| View | Required comparison | Current evidence |
| --- | --- | --- |
| Sidewalk at Relay | Match camera, roof silhouette, pylon, shadows, depth of shop and neighboring street | [Captured at all presets](performance/RELAY.md) with rim lighting off, two letter occlusion comparisons, OpenGL and a Windows pack |
| Sidewalk to porch and market | Check branching, leaves, shoe contacts, clothes, window returns and clerk lighting | Fixed camera study plus generated Central and Southeast streets. Check live crossings and low-end hardware before extending the pilot |
| Driver approaching and parked | Street and parking alignment, hood clearance, Maps zoom, visible fuel or battery | Timed approach and driver capture in the new fixture. Additional dashboard and navigation checks remain |
| At the handle and inlet | Material separation, pickup point, cable path, meter, release, payment and interruption | Pump view and automated reach, handle and payment checks. An observed multiplayer fill remains |
| Market to street | Glass, task light, clerk, shelf depth, shadows and two-way continuity | Captured from both sides, with glass contribution verified on Ultra and Ultra RT |
| Street to home, restaurant and back | No geometry change, lighting pop, duplicate actors, teleport or authority error | Partial headless checks in handoff |
| Sunset, midnight, overcast and rain | Regional sky, moving shadow direction, falloff, visibility and reflections | Matched afternoon views at 16% and 52% cloud, morning, sunset, 21:30, rain and wet dusk captured. Tested the sky transition in both directions. Midnight covered headlessly |
| Cold start, warmed drive and packaged update | Frame costs, cache reuse, version compatibility, exported maps and rollback | Warmed drive, staging and local Windows pack verified. Cold comparison and public update remain open |

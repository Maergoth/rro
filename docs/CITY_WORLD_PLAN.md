# Thirteen regions, from the front door to the water

Use the [shared construction tools](CITY_PROPERTY.md#shared-construction-tools) on both residential and restaurant lots. Extend the commercial footprint and exterior draft through those tools while keeping kitchen access, seating, stock and equipment checks specific to restaurants.

**Playable on develop.** Characters enter the full regional map on login and return to it after a shift. The phone provides directions. Each region has one street network and one property system. See [regional geography](CITY_GEOGRAPHY.md) for measured inputs and the limits of the reconstruction. The production map has not been updated.

## Shared regional route

Walk to an address or find it in Homes. On the street, look at the sale sign and press E. Explore a vacant home or take the public stairs to a specific landing before returning to the sign to buy or rent. On owned land, press B to build. Drag to build on the full deed. A workshop and a home can have separate walls and doors hundreds of metres apart. See [property details and checks](CITY_PROPERTY.md).

Use M to set a route and P to reopen the phone. Follow job directions to the restaurant. Enter through the front door and use the host stand. Live diners, parked cars and nearby players come from the server. The surrounding [traffic](CITY_TRAFFIC.md) and pedestrians follow local street routes. Their individual journeys are still independent of the shift simulation. See [the Portland trip](CITY_GEOGRAPHY.md#portland-trip) for a route from an apartment to the river and a hillside manor.

The [regional survey](CITY_GEOGRAPHY.md) has 742,424 ordinary addresses, 78 large estates and 688 outer plots. The three furnished manors and three vacant estates per region each occupy 500 × 500 m. Apartment buildings use one unit per floor above a shared ground landing, with up to 19 units in a 20-storey tower. The 130 initial restaurant approaches lead from public parking to the same doors that serve live shifts. Ownership and personal parking use the survey revision and region identity. Opening one region cannot claim a site in another.

### Rebuild the server map

Follow the [regional survey instructions](CITY_GEOGRAPHY.md#rebuild-and-check) and run `node tools/three/build-city-world.mjs --check` to compare the generated atlas with the server copy. The build includes street geometry, shorelines, parcel reservations and the furnishing catalog. A running game needs no map service.

Run `node --test tests/city-*.test.mjs` after building. The server tests cover matching addresses, stale revisions, contested purchases, public and private details, shared occupancy, parking and restaurant openings. The headless game checks below exercise complementary routes.

## What a player should experience

Walk down the shared stairs of a city apartment and through the lobby onto a busy street. Pass a working restaurant with diners visible through the glass. Pick up a car at the curb, drive past the public car park, then take a quieter road through increasingly broad front gardens. Past the last built neighborhood, see connected tracts of vacant land and occasional manor drives. Continue on public land to the water. Turn around and navigate home using doors, landmarks, street names and the same road connections shown in Maps.

The [Relay target](WORLD_VISUAL_PLAN.md) applies all the way out. Trees and roofs keep their silhouettes across distance changes. The same sun, shadow direction, reflections, sky, time and weather follow the player across every threshold. Preserve the local planting, materials, signs and building proportions that identify each region. Keep rim lighting off.

## One scale for a deed, a road and a footstep

The [district generator](../apps/server/src/district-lots.ts) still supplies source indices for road connections and service sites. The regional survey converts these into full-scale coordinates before placing homes or routes.

The surveyed regions use one playable metre per world unit. Keep the 0.5 m building grid. Store lengths in integer half-metres, elevations in centimetres, and derive deed area from the actual polygon. The market, map, building editor, parking solver and on-foot measurements must agree. Give streets, sidewalks, water and public paths their own space before subdividing buildable land.

| Street character | Examples in metres from the survey | Placement |
| --- | --- | --- |
| Dense frontage | 12–12.5 m across, often 14–16 m deep | Compact terraces, paved entries, walk-ups and towers up to 20 storeys including the lobby |
| Detached homes | 14–18 m and 22 m frontages | Houses, planted front walks and wider yards with space for a garage |
| Sparse frontage | 70 × 70 | Detached homes, larger yards and clearings |
| Outer belt | 100 × 150, 250 × 250, 400 × 400, 500 × 500 | Vacant plots facing public roads between inlets |

**Planning targets.** Ordinary survey lots currently extend up to 70 m per side. Match density to the walking network, job clusters and transit access. Leave contiguous fronts around active streets, with occasional purchasable gaps. Vary the widths and orientation inside each block. Use small shared squares and planted courtyards where a remnant would have no street or path access.

Reserve roughly three vacant and three prebuilt **500 × 500 m** estates per city in the first generation. These six plots need 1.5 km² of buildable land before roads and buffers. Spread them among the outer routes. Generate additional smaller vacant plots in a connected belt between ordinary development and the outer waterline. Protect existing harbors, lakes, rivers, piers, bridges and fishing access. At a tight coast, widen the belt inland. Keep a public shoreline path and periodic road access around private boundaries. For inland hubs use a river, reservoir or designed perimeter shore where appropriate. Mark invented land and water as authored game geography in the source manifest.

## Give each hub its own terrain and street rhythm

The [hub list](OPERATIONS.md) and [elevation study](CITY_ELEVATION_STUDY.md) supply the anchors and the measured spread of 500 m neighborhood medians. Relief values below are in metres. The design column proposes art and circulation choices. The coarse elevation data cannot determine an individual curb, property height or flood line.

| City | Region ID | Relief | Proposed route and built character |
| --- | --- | ---: | --- |
| Baltimore | us-mid-atlantic | 87.7 | Brick row houses step toward the harbor. Connect service alleys to a busy market quay and low wooded ridges. |
| Portland | us-pacific-northwest | 272.6 | A river grid gives way to long contour roads, planted terraces and timber houses among tall conifers. Keep distant ridges prominent. |
| New Orleans | us-gulf-coast | 5.9 | Keep the horizon low and the street almost level. Use shady galleries, raised thresholds with accessible approaches and a broad river walk. |
| Toronto | ca-great-lakes | 77.9 | Line a lakefront route with taller mixed-use corners, then transition to brick homes and tree-lined streets inland. |
| Vancouver | ca-british-columbia | 85.2 | Frame harbor views between apartment courts. Carry gently rising streets into evergreen garden neighborhoods. |
| Mexico City | mx-central | 19.2 | Preserve long, almost level avenues with planted medians, courtyard housing and a distant high basin. Keep absolute altitude out of local camera coordinates. |
| Cancún | mx-yucatan | 11.0 | Use pale masonry, shade trees, covered walks and a low lagoon edge with clearly marked public crossings. |
| London | gb-london | 41.2 | Connect terraces and garden squares by short mews, alternating high streets and embankment walks. |
| Manchester | gb-northwest | 65.8 | Turn brick mills into apartment courts beside canals. Give bridges long gentle approaches and connect towpaths beneath them. |
| Paris | fr-idf | 65.8 | Use continuous stone fronts, angled corners, planted boulevards and short streets down toward the quays. |
| Marseille | fr-provence | 115.8 | Wrap pale plaster and tile-roofed neighborhoods around the port. Route longer drives around hillside terraces. |
| Tokyo | jp-kanto | 31.4 | Join compact shop lanes to busier avenues and distributed small parking courts. Break up long views with shallow changes of grade. |
| Osaka | jp-kansai | 17.1 | Keep canal neighborhoods low. Use short bridges, market arcades and riverside service lanes between larger commercial fronts. |

### Flat plots, gentle travel

1. Establish water bodies and bridge clearances before solving land heights. Fit a smooth, low-frequency field to neighborhood medians in a local vertical frame. Remove elevated structures, water and isolated spikes from the control points. Retain broad valleys and ridge directions.
2. Solve junction elevations together. Aim for 0–3% running grade on ordinary streets and paths, with a provisional 5% ceiling. Ease changes of grade into each other before junctions, driveways and bridges. If a 3 m rise needs 60 m at 5%, reserve that distance or route around the slope. Preserve larger elevation differences over the skyline and across many blocks.
3. Assign **one constant elevation to every buildable polygon**, including its yard and garage. Set the road-facing height first. Fit differences into public verges, planted banks, retaining walls and longer approaches outside the deed. Never slope a saved house or cut a drive through a curb. Move an estate to a broad natural bench if its boundary needs a cliff.
4. Triangulate from shared boundary vertices. Each interior walkable mesh edge has two incident faces with consistent winding. Stitch roads, curb cuts, footpaths, parcel edges, docks, stairs and door sills to the same positions. Bridge decks have separate upper and lower spans. Render, collision, foot placement, navigation, road wheels and reflected surfaces read the same elevations.
5. Test every front door by walking in both directions. Include running, backing up, a visitor, an open door, editing a wall, saving and reconnecting. The building stays in street space while details stream. Evaluate permissions at the locked door, preserve player momentum and keep the shift visible through windows.

## Streets, parking and daily life

Give each district a connected route for walking, driving and service access. For the first two-way urban test street, allow 3.25 m per travel lane, 2.4 m for each parking strip and 2.5 m per sidewalk, or 16.3 m in all before planting and drainage. Keep a continuous clear walking line around poles, trees and queues. Narrower streets can drop a parking strip. Keep crossings, hydrants, active entrances and sightlines clear. Use the largest available vehicle to test turns, garage access, bridge approaches and emergency reroutes.

Put public lots at utility destinations and near clusters of restaurants. Count reachable shared spaces only once when sizing nearby private lots. Assign parking to arriving parties that drove, show their cars in actual spaces, have them walk to the entrance and release the space on departure. Other guests walk in from nearby homes, work or public routes. If the lot fills up, look for a safe alternative at the next block. A stopped player car stays where the driver got out. Apply the ten-minute tow rule to actual intrusion into a live driving lane. Legal street parking, private driveways and clear off-road ground remain available without snapping.

Give each occupied apartment or house a household, then generate trips from household schedules, actual restaurant demand, workplaces, shops and public spaces. Track households, reachable jobs, diners per shift, pedestrian flows, parking pressure and vacancies separately. Compare morning trips, the dinner rush, closing and a quiet night before setting population targets. Near the player, preserve the same person, car, route and destination across blocks. Outside active areas keep the next destination and arrival time. Restore travelers on a valid part of that path out of view.

## Housing and estate design

- **Apartment buildings.** Give the street address one connected lobby and a central shared stair. Lay out individually addressable unit doors around real landings. The unit number follows the building, entrance, floor and door through a change of tenant. Keep shared routes outside the private editor. Preserve the player’s motion and position on the stairs, with independent door permissions for each unit. Test simultaneous visits to different apartments and a neighbor on the stairs.
- **Houses.** The floor, walls, stairs, windows, garage door, garden and parked car share one coordinate system. The half-metre editor can extend a purchased house across the buildable deed. Keep the private stair opening and its landing clear through every level. Save a single house identity regardless of how many blocks it crosses.
- **Manors.** Author three approaches per city, such as a tree-lined drive into a turning court, a terraced garden walk beside a motor court, and a long meadow drive to a house with a separate workshop. Give each a public address, usable gate, walk from the street, visitor parking, drive-through test, service entrance, garage, rooms, lighting and furnished sightlines. Vary the house, planting and outbuildings with the city. A 500 m side measures the deed. Keep doors, furniture and the house itself at human scale.
- **Vacant land.** Keep the whole private surface buildable. Put slopes and public paths outside it. Leave the choice of house location, orientation, outbuildings and driveway to the player. Save the actual entrance for navigation. A bare lot routes to its public frontage.

## Storage and streaming

At 0.5 m resolution a 500 × 500 m plot has one million cells per level. Twenty levels would need twenty million cells before furnishings. Replace dense plan arrays for large parcels with a default ground surface, sparse painted runs, wall segments, explicit openings, object transforms and an index of touched pages. Test 32 × 32 m pages inside the existing 160 m streaming grid first. Index an object in every page it overlaps, but give it one owning ID. Validate changed edges and adjacent pages together. Flood-fill connected regions through page portals so a door near one boundary can reach stairs several pages away.

Publish a versioned city manifest with stable parcel and unit IDs, coordinate origins, road graph, elevation samples, water boundaries, shared edges, frontages and local visual seeds. The server owns occupancy, transactions, edit permissions, collision and shared outcomes. Send page revisions to nearby players. Build distant roofs, tree crowns, skylines and local lighting on clients. Look ahead along the route, batch static surfaces by material, cancel obsolete work and reuse meshes. Begin the next landing or driveway while the player is approaching. The full estate and all its occupants should never need to load together.

Start each new region from a clean layout. Addresses and buildings can change freely. Keep a coordinate revision on the new manifest so a client with an older map cannot buy the wrong property or submit a position on a retired road. Building the local survey uses an in-memory district and does not touch player data.

## Parcel and slope feasibility

The [survey](CITY_GEOGRAPHY.md#rebuild-and-check) derives streets, water and land use from vector tiles. The [site fitter](../tools/three/city-sites.py) reserves commercial buildings, service yards and driveways. It looks for dry openings for six large properties, then fills in ordinary homes alongside the roads.

Each region has three 500 × 500 m manors and three vacant estates. Two large sites fit within the surveyed windows. The other 76 use the outer strip because a square of that size rarely fits between streets. That 640 m strip is game land. Public access lanes branch from the ends of real roads along dry stretches, with gaps where rivers meet the edge. A separate spur reaches a public fishing pier. No existing street needs a detour around an estate.

| Region | Ordinary deeds | Operating venues | Outer plots | Road segments with approaches | Interior estates |
| --- | ---: | ---: | ---: | ---: | ---: |
| Vancouver | 48376 | 7 | 44 | 13256 | 0 |
| Toronto | 49949 | 8 | 30 | 11579 | 0 |
| Paris | 79004 | 12 | 59 | 31087 | 0 |
| Marseille | 35413 | 8 | 34 | 20392 | 0 |
| London | 73458 | 14 | 64 | 47355 | 0 |
| Manchester | 31732 | 7 | 62 | 38088 | 0 |
| Osaka | 70534 | 7 | 52 | 55236 | 0 |
| Tokyo | 84999 | 14 | 63 | 51172 | 0 |
| Mexico City | 48006 | 12 | 69 | 34897 | 1 |
| Cancún | 56628 | 8 | 49 | 29825 | 0 |
| New Orleans | 62202 | 9 | 48 | 22636 | 0 |
| Baltimore | 43412 | 14 | 52 | 18942 | 1 |
| Portland | 58711 | 10 | 62 | 26508 | 0 |

### Parking access at street scale

Each of the 650 commercial reservations has a six-space court and its own driveway to a mapped road. The public walk leads from the bay to the entrance. The longer south-facing frontage keeps the largest dining room clear of the cars. On-street parking follows the local road bearing. The server checks the car footprint against the driving lanes and water.

The [walk test](../tools/three/check-city-walk.gd) starts in the fifth bay with the other five occupied, checks the driveway and walks through the opening door to the customer side of the host stand. All 130 initial venues passed. The longest walk was 49.82 m.

## Run the local route

This is a reproducible local driving exercise with simulated guests. For purchases, shared keys and live hosts use the [connected checks](CITY_PROPERTY.md#construction-checks).

After generating the proposals above, set `GODOT` to the Godot 4.4 console executable and run `node tools/three/check-city-route.mjs` from the repository root. Append one or more hub IDs, for example `us-mid-atlantic gb-london`, to limit the driving portion. All checks use a separate profile and run headlessly. They require the normal staged game assets.

* [Ground](../apps/client-godot/scripts/city_terrain.gd) uses the measured elevation field, surveyed roads, inlet banks and a 640 m coastal belt. All private land is level, including the edges. The public approach absorbs the grade. The dedicated apartment, estates and outer plots have level pads. Walking and wheel heights use the same triangles as the ground mesh.
* [Buildings](../apps/client-godot/scripts/city_neighborhood.gd) share one camera world. Nearby dry parcels get homes and exterior walk-ups. The tour apartment and three estate designs have fully furnished floors. The [tour](../apps/client-godot/scripts/city_tour.gd) uses actual furniture collision, a hinged door, the shared entrance landing and reversible stairs. The [garden](../apps/client-godot/scripts/city_garden.gd) includes a turning court, a 9.6 m approach and garage access. The three layouts use an avenue, a fountain garden and an open meadow.
* [The itinerary](../tools/three/try-city.gd) constructs one active restaurant and one occupied public court per trip. Its patrons are local dining parties. It does not subscribe to a server shift. Other generated restaurant sites are checked separately by the parking test. House tours do not purchase anything.
* To play manually, launch `tools/three/try-city.gd` with the client project and supply a region ID after `--`. Baltimore is the default. Walk and steer with WASD. Look with arrows or a right drag. Shift runs, Space brakes and E interacts at the stand or by the car. Park clear of the through lanes to step out. Escape ends the visit. Automated runs always pass `--headless`, `--test` and `--journey` for the itinerary.
* The [round-trip check](../tools/three/try-city.gd) starts inside the furnished apartment. It takes the public stair to street level, walks past the occupied bays, checks that the host cannot be reached from outdoors or while facing away, reaches the actual stand and returns to the driver’s door. It steers out, parks on the estate court, walks inside, drives to the shore, checks the dry edge and water, returns to the same lot and climbs back to the original apartment. It uses steering and brakes along the route without moving the car directly between test points.
* Headless checks establish placement, collision and continuity. Check the appearance of the lighting, materials, stairs, moving cars and water in a rendered build before approving the route visually. Repeat the full trip with two rendered clients on a shared server before signing off on continuity.

## Delivery and checks

| Stage | Evidence required to advance |
| --- | --- |
| Generator and identity | For every hub, report parcel count and area by size, overlap, land and water use, apartment capacity, six estate reservations, access failures and reproducible addresses. Repeated builds from one seed produce matching IDs and geometry. |
| Shared route | Follow the tested local route with two connected clients. Check sightlines across the doors, landings and blocks as the actual restaurant fills, serves and closes. |
| Terrain extremes | Run the same route in Portland, New Orleans and Marseille. Measure road grades, door heights, wheel contact, mesh seams, boat and bridge clearance, shoreline access and route recovery. Fail on gaps, flooded lots, unreachable addresses or a non-flat buildable surface. |
| Sparse construction | Buy a vacant estate. Build across page and block borders. Add a garage and stairs. Move the entrance, change a wall during a visit, interrupt the save, reconnect and sell. Measure payload size, peak memory and collision update time against changed area. |
| Population and performance | Repeat identical routes with traffic, players, full lots and active shifts. Capture average FPS, 1% lows, CPU/GPU frame times, streaming spikes, memory, network bytes and server tick time across presets at recorded resolutions. Compare with the current city on the same hardware. Reject gains caused by disappearing activity, abrupt silhouettes or lost shadows. |
| Remaining hubs and deployment | Review a day, rain and night route in each city. Confirm the playable character, region lighting, streets, shore and skyline remain recognizable in packaged clients. Stage one version through develop and test, validate rollback, then promote a passing build to master. |

Keep generation, route and simulation checks headless. Schedule rendered comparisons and driving measurements separately with approval. Attach the exact build, seed, route, settings and hardware to every result.

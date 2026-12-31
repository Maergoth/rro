# Regional geography and building surfaces

[Compare all 13 regions at the same scale](regional-atlas.png). The maps show playable streets, water and game properties inside the central surveys. The extra countryside and its access roads extend beyond the frames.

The 13 playable regions share one address system. A row of apartments can face a wooded clearing across the same street. The survey measures the two sides independently. No radius from a downtown marker determines the kind of home, the width of the land or whether someone can walk there.

## Dense blocks and house numbers

The base survey below describes land parcels. [City blocks](../apps/server/src/city-urban.ts) use a second measure for the buildings on that land. Sample permanent restaurant demand at mapped entrances, nearby homes and street length, then interpolate between samples. Closing a restaurant or running a promotion cannot change a street. Protect owned houses and garages. In the strongest centres, replace small detached plans with three to seven storeys, raise selected walk-ups to the regional height range and pave the approaches. Both orientations support apartments. The same land becomes less intensely developed as concentration drops. Streets and shores retain their original positions.

[Tokyo's 2021 land survey](https://www.toshiseibi.metro.tokyo.lg.jp/documents/d/toshiseibi/pdf_seisaku_tochi_c_pdf_tochi_kekka_tochi_kekka_r3_1#page=25) reports building coverage near 80% on lots around Ginza and Yurakucho. That is a busy district reference. Do not apply it to every street. The game sample uses a different denominator. On the original Tokyo camera's 200 by 150 m block, 10,344 square metres are streets, sidewalks or water. Residential footprints occupy 6,114 square metres. Secondary buildings occupy 7,577. The combined coverage is 45.6% overall and 69.7% after excluding those public corridors and water. Measure this with `node tools/three/check-tokyo-density.mjs` after building the server. [Paris Centre](https://www.apur.org/sites/default/files/01_plu_diagnostic_territorial_paris_centre.pdf#page=37) measures total floor space per unit of land, which also depends on building height.

The client [fits secondary buildings](../apps/client-godot/scripts/city_infill.gd) inside gaps near clusters of at least three towers. These solid, non-enterable buildings have no listings or simulated households. Keep the narrow lanes between them and reserve every deed, walk, drive, road and water boundary. Public stairs in residential towers lead to real units. Approaching on foot brings in two lower apartment interiors. Climbing keeps up to three nearby. Driving retains the exterior and skips furnishing. A distant skyline batch hands each address to the normal building as it comes into range.

Run `node tools/three/build-city-addresses.mjs` after regenerating the atlas, then rebuild the server. Use `--check` for a comparison without writing. The [street directory](../tools/three/city-addresses.mjs) groups connected road segments, keeps usable labels and resolves absent and repeated names using regional names. Examples come from [AAA Northeast](https://magazine.northeast.aaa.com/daily/life/cars-trucks/most-common-street-names/), [Ordnance Survey](https://www.ordnancesurvey.co.uk/insights/retail-areas-britains-shopping-geography) and [INEGI](https://www.inegi.org.mx/contenidos/saladeprensa/boletines/2014/especiales/especiales2014_09_5.pdf). Each region has unique one or two word stems plus a street type. Odd and even numbers run along the road. An apartment has its own unit identifier. Property records retain stable IDs when the display label changes.

## Map inputs

- [OpenFreeMap](https://openfreemap.org/) snapshot `20261122_124456_pt` supplies 204 cached zoom-13 vector tiles. Map data © OpenStreetMap contributors, © OpenMapTiles. The [copyright and attribution terms](https://www.openstreetmap.org/copyright) apply. Derived coordinates and land use are available under [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
- [The street survey](CITY_STREETS.md) extracts connected street polylines and water polygons from the tiles. A 12,000 × 8,960 m window retains bends, shared junctions, bridges and island holes in regional coordinates. A 160 m interval remains for streaming, density and elevation samples. It has no role in where a street turns or a bank ends.
- [Copernicus WorldDEM-90](CITY_ELEVATION_STUDY.md) supplies surface elevations. The game uses medians in 500 m cells, relative to the central sample. Heights omit 20 m from each end of the north–south study area to fit 8,960 m. Data produced using Copernicus WorldDEM-90 © DLR e.V. 2010–2014 and © Airbus Defence and Space GmbH 2014–2018 provided under COPERNICUS by the European Union and ESA. All rights reserved.

## How development follows the map

[city-geography.py](../tools/three/city-geography.py) samples roof footprints, residential polygons, green land, nonresidential uses and street coverage at 2.5 m intervals. It crops 20 m at each end of the north–south frame to align the samples with the roads. For each candidate street frontage, the generator samples land use on the proposed lot’s side of the road in 160 × 80 m strips. It counts roofs by column so that a gap in a built street can stay empty. A survey with under 5% overall roof coverage gives streets and mapped residential use more weight. Missing building polygons alone would otherwise leave large parts of Cancún empty.

[The parcel generator](../tools/three/city-sites.py) fits game buildings to those streets. On a diagonal, the near corner of the lot clears the sidewalk and the rest of the façade steps back. A spatial index rejects any rectangle that intersects water, overlaps earlier reservations or comes within 10.2 m of a street centreline. It also checks the walk to the road. The 13 regions have one property system. Local samples of roofs and land use determine the mix of homes and open ground.

A second pass fits smaller lots into usable gaps and adds east- and west-facing homes on north–south streets. It reserves each walk and driveway out to the road, including the open triangles at bends. There are 346,420 homes with east- or west-facing doors. Their base plans are cottages and terraces. The density pass can also build apartments on these plots. A quarter turn places their doors and paths on the correct side of the parcel. Commercial streets and the most built-up streets get the first claims on free space. The remaining streets have a stable shuffled order so the last part of a survey stays represented. Tokyo reaches the limit of 84,999 ordinary addresses.

**Input survey before shaping.** Dense streets use 12 to 12.5 m fronts and 14 to 16 m depth, with a mix of cottages, two-storey houses and two- to four-storey walk-ups. Detached front doors sit about 3.5 m inside a compact yard. Walk-ups leave room for a common stair. Less dense blocks include fronts of 14 to 18 m and 22 m yards with garages. Regions also retain 8,048 large 70 m yards. A sparse stretch of fields or a park can remain open between occupied streets.

Each pad stays flat at its own elevation. Away from foundations the terrain interpolates between grade-limited elevation samples. The 3% rise limit between samples and 4.5% peak on one eased axis apply to the underlying field. The local blend at a foundation can be steeper. Feet and wheels follow the mesh triangles.

## Survey 48be5cd719e91b2f

The survey has 742,424 ordinary addresses. Of these, 611,728 are detached houses, 121,323 are walk-ups and 9,373 are open plots. These counts describe the input survey before the density pass. An existing occupied walk-up keeps its former four storeys and unit numbers. The survey retains the original 178,835 street entrances and address IDs. Each resized parcel fits within its previous boundary. The 766 estate and coastal parcels keep their original boundaries and numbers. Their order uses the original restaurant reference point so that a change of starting address cannot relocate a manor.

For comparison, counting the generated sites for survey `district-1-48be5cd719e91b2f` across all 13 regions gives 160,757 apartment buildings and 597,643 individual apartment addresses above their lobbies. This is capacity, independent of current occupancy. A lobby plus one residential floor above it and a lobby plus 19 upper floors each count as one building.

The table below describes the input survey. Read frontage along the street-facing edge. On a north–south street that edge runs along the world Z axis. For east–west roads it runs along X. Relief measures the range of the underlying elevation samples in metres. See [estates and street access](CITY_WORLD_PLAN.md#parcel-and-slope-feasibility) for land beyond these ordinary lots.

| Region | 12–12.5 m | 14–18 m | 22 m | 70 m | Vacant | House | Walk-up | Relief |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Vancouver | 37575 | 7781 | 2493 | 527 | 460 | 39268 | 8648 | 102.12 |
| Toronto | 33531 | 12994 | 2978 | 446 | 385 | 44468 | 5096 | 92.77 |
| Paris | 70812 | 6238 | 1528 | 426 | 342 | 62753 | 15909 | 87.40 |
| Marseille | 23959 | 9079 | 2016 | 359 | 170 | 29898 | 5345 | 152.65 |
| London | 52638 | 17171 | 3221 | 428 | 402 | 63071 | 9985 | 69.79 |
| Manchester | 10015 | 17946 | 2437 | 1334 | 869 | 29093 | 1770 | 84.50 |
| Osaka | 64602 | 4508 | 1155 | 269 | 707 | 53235 | 16592 | 26.09 |
| Tokyo | 82311 | 1625 | 824 | 239 | 497 | 64388 | 20114 | 40.79 |
| Mexico City | 39602 | 5978 | 1692 | 734 | 1419 | 37782 | 8805 | 34.59 |
| Cancún | 38036 | 16495 | 1569 | 528 | 483 | 48040 | 8105 | 13.77 |
| New Orleans | 44944 | 13241 | 3511 | 506 | 1149 | 52590 | 8463 | 13.11 |
| Baltimore | 28752 | 10507 | 3093 | 1060 | 1516 | 36200 | 5696 | 128.37 |
| Portland | 40914 | 13450 | 3155 | 1192 | 974 | 50942 | 6795 | 208.32 |

### Street spacing and the survey camera

The table compares survey `8266ca10939d42c4` with this one. Each occupied address contributes one building. Spacing measures the straight-line distance to the nearest entrance facing the same direction and lying more across the frontage than behind it. The median includes the entire region. Occupied frontage divides the sum of inhabited plot widths by twice the length of ordinary non-bridge roads. It includes junctions and unbuildable land in the denominator. It approximates roadside coverage on diagonal streets. The third comparison counts occupied street entrances within 100 metres of the starting apartment's street entrance, including that apartment.

| Region | Median spacing (m) | Occupied frontage | Buildings within 100 m |
| --- | ---: | ---: | ---: |
| Vancouver | 29.9 → 14.9 | 19% → 37% | 8 → 45 |
| Toronto | 39.5 → 15.6 | 14% → 41% | 4 → 32 |
| Paris | 28.6 → 17.0 | 12% → 31% | 6 → 45 |
| Marseille | 36.7 → 17.6 | 12% → 30% | 5 → 47 |
| London | 42.1 → 17.7 | 9% → 30% | 4 → 52 |
| Manchester | 72.7 → 19.8 | 5% → 18% | 3 → 50 |
| Osaka | 29.4 → 15.8 | 7% → 18% | 12 → 41 |
| Tokyo | 26.1 → 16.2 | 10% → 24% | 10 → 37 |
| Mexico City | 29.2 → 16.2 | 5% → 14% | 1 → 50 |
| Cancún | 51.5 → 17.0 | 4% → 21% | 3 → 46 |
| New Orleans | 37.3 → 17.7 | 10% → 26% | 3 → 40 |
| Baltimore | 37.6 → 17.2 | 10% → 25% | 1 → 45 |
| Portland | 43.4 → 15.0 | 11% → 30% | 7 → 52 |

The survey camera samples a furnished walk-up near working restaurants to keep captures repeatable. Players select a home by address. A new character starts at the selected home. A returning character resumes at the saved location when available.


## Street life

Crowds follow household visits and commutes. A mapped apartment tower of nine or more storeys can contribute a second household. Dense pages can schedule up to 16 errands. A deterministic draw replaces about one in 31 local visits with a cat or dog. Commuters keep their routes. A returning animal keeps its coat. Small flocks cross above nearby roofs at intervals.

Approach on foot and aim at a pedestrian or animal. Press **E** when the greeting or pet prompt appears. Look away or walk away to break off a stroke. The six coats are ginger tabby, tuxedo, Siamese, Shiba, beagle and sheepdog. Close up, the fur bends with motion, wind and touch. The game prepares its geometry in the background within 18 metres and stops simulating the coat beyond 10.5 metres.

Waves, strokes and pedestrian falls use brief events in the existing presence reports. A nearby client plays the reaction if the same walker is loaded close to the reported location. The reaching hand belongs to the local view. A moving vehicle can knock a pedestrian down with either bumper. The world checks the driver's movement and contact location, ignores duplicate reports and applies any Mental Health cost to the driver. Pedestrians get back up and resume their routes. The world does not simulate individual hairs, birds or limbs.

Look for utility cables, service boxes, pipes, grates and hydrants along the street. Local traffic and Auto share the junction rules. Recent rain leaves water in low spots on the road. The region samples up to 55 minutes of weather history in three-minute increments, so reconnecting after a shower keeps the same drying conditions.

## Phone Maps and driving directions

Open Maps with **M** on the street. Search for a business or an address, tap a marker or right-click a dry spot to drop a pin. The phone previews the route before it starts. Indoor Maps can save the same destination for when you step outside. While driving, the corner map turns with the car and the scroll wheel changes its scale. Open Maps again to end the route. Directions continue on foot when you get out. A listing takes you to its roadside sign for a tour or purchase. For map credits in the next update, open **Utilities → Support → Map credits** on your phone. The [source notices](../THIRD_PARTY_NOTICES.md) identify the data and the survey snapshot.

The [route graph](../apps/client-godot/scripts/city_route_graph.gd) connects the surveyed junctions and bends. Each trip temporarily adds the two projected positions to their respective road segments so a short trip can start and finish halfway along a block. A bridge connects to another road only at a shared node. The shortest path measures metres along a two-way graph. It does not account for traffic delays, one-way rules or turn restrictions. A private approach continues from the lot's assigned frontage, even if another road passes closer to the house.

[Map layers](../apps/client-godot/scripts/city_map_layers.gd) draw the actual street segments over regional land use and relief. Phone labels follow the local direction of named roads. The chart samples the same shoreline rings as the terrain at four metres per pixel, including islands and the outer inlets. A narrow channel can appear wider on the chart, particularly at high zoom.

## Portland trip

![The Portland route from Southeast Division Street across the river to a manor, with an elevation profile](portland-route.png)

In the Pacific Northwest region, follow Southeast Division Street west from the walk-up to the house. Continue to the vacant plot on Southeast Brooklyn Street, then ask for directions to the manor. The fourth marker records where the route crosses the Willamette River. You can stay on the road through the crossing. Deeds and addresses are generated for the game. Signs can change with ownership.

| Stop | X, Z in metres | Height | Route from previous stop |
| --- | --- | ---: | ---: |
| 43157 Southeast Division Street, 12.5 m walk-up frontage | 9606.6, 6184.3 | 42.85 m | Start |
| 8590 Southeast Division Street, 12.5 m house frontage | 8649.8, 6181.7 | 46.70 m | 975 m |
| 2778 Southeast Brooklyn Street, 70 m vacant frontage | 8392.0, 6569.0 | 54.48 m | 678 m |
| Bridge deck over the river | 7185.7, 6571.0 | 64.70 m | 1,636 m |
| 103 Parkland Drive, approach to 500 m manor grounds | 6273.2, 8992.0 | 81.83 m | 3,232 m |

[The map check](../tools/three/check-city-map.gd) selects existing frontages, samples ground heights at intervals of eight metres or less, and verifies that the bridge deck crosses mapped water. X increases east and Z increases south from the northwest corner of the central survey. Heights are relative to the region's centre. The 6.52 km line uses the phone's route. Reaching a marked crossing or finding parking can add distance.

## Rebuild and check

Use the Python generator environment from [districts.py](../tools/three/districts.py) with NumPy and Shapely 2 installed. In a fresh workspace, populate the two source caches with `python tools/three/districts.py --fetch` and `python tools/three/city-elevation.py`. From the repository root the local workflow is

```sh
npm run build:server
python tools/three/city-elevation.py --offline
python tools/three/city-geography.py
python tools/three/city-streets.py
python tools/three/city-streets.py --check
node tools/three/city-parcels.mjs
python tools/three/check-city-sites.py
python tools/three/city-comparison.py
node tools/three/build-city-world.mjs
node tools/three/build-city-world.mjs --check
npm run build:server
node --test tests/city-online.test.mjs tests/city-presence.test.mjs
node tools/three/check-city-route.mjs
```

The survey generators write local proposals and the server atlas. A running client requires no map service. The atlas revision changes when road, home, terrain or furnishing data changes.

To regenerate the route figure, set `RRO_ROUTE_PROFILE` to the absolute path of `run/city-elevation/portland-trip.json` before running the headless map check. Run `python tools/three/city-profile.py` from the project root with Pillow installed. The figure plots the street and shoreline geometry from that proposal, with the stops and terrain profile measured by the client.

Headless checks covered 742,424 ordinary properties, 733,051 front walks (346,420 facing east or west), 29,674 private drives and all estate drives. A sample of 2,088 ordinary lots checked building collisions and stair access in all four orientations. All 130 restaurant walks passed from parking bay to host, with the longest at 49.82 m. The traffic check inspected 801,946 directional lanes. The server checks covered dry signs, occupancy, parking, login and region ownership.

The original [neighbourhood tour](../tools/three/try-city.gd) takes the public sidewalk and marked crossings from the starting apartment to the restaurant forecourt. Walking directly along the two coordinate axes cut through buildings on the denser streets. The tour uses the same facade builder as online play, including the setbacks and rotations of side-street houses. All 13 regional journeys passed with this geometry. Each one started upstairs, reached the host stand, drove to the manor and shore, parked back at the restaurant and walked upstairs again. These are separate headless journeys using the generated proposals. The original [street study](WORLD_PASS_HANDOFF.md#street-references-and-review) separately sampled all 13 survey points. All 1,732 occupied addresses within 185 m of those points had visible geometry, including addresses outside the camera view.

On build ef6eae6, the London, Gulf Coast and Tokyo street study captured 11 views per region at all four presets. Each output PNG is 1280 by 720. The internal resolutions were 960 by 540 on Performance, 1280 by 720 on Balanced and High, and 1920 by 1080 on Ultra. These captures used Forward+ with DLSS off. Performance showed flatter lawns and more visible steps along railings. These historical captures predate the regional facades and denser blocks.

The Baltimore headless drive loaded 199 exteriors and spent 1.75 ms at the 95th percentile and 4.41 ms at peak in the district update. Walking in loaded five rooms across 111 updates with a peak of 8.85 ms. These measurements exclude rendering, full frame times, two-player network conditions and other parts of the client.

### Current density checks

On `cfb8e62`, the [street study](../tools/three/check-city-streets.mjs) found visible geometry at all 1,730 occupied addresses within 185 m of its 13 survey points. The 120 m circles around the urban cameras had paved approaches at 759 of 781 residential buildings. At Haruno Crossing Way in Tokyo all 51 had paving. The suburban and rural cameras now exclude tower clusters and measure the surrounding street. Those samples included 278 and 65 homes respectively. These comparisons measure selected streets, not a citywide share of lawns. Rerun with `node tools/three/check-city-streets.mjs --all` and inspect the `sites[].nearby` counts. The additional 5,235 secondary building footprints checked on 637 pages left lots, roads, water and walks clear.

The [pedestrian checks](../tools/three/check-city-walkers.mjs) exercised 65 routes, 67 crossings, 24 local visits and 82 commutes. The apartment tests covered stairs to unit 2001 and back and a sideways entrance to 601. The threaded indirect lighting check compared the colour and height buffers after delivery, cancellation and removal. The worst sampled district update in the Tokyo drive went from 26.8 to 4.0 ms. Furnishing a house still reached 19.9 ms on a Mid-Atlantic walk. These are headless CPU timings. Rendering and frame pacing need separate measurements.

## Limits

Parcel sizes, buildings and address numbers are game designs. Façades face a cardinal direction even on diagonal streets. East- and west-facing homes have no attached garages. Street names and door numbers are game addresses. The selected network omits disconnected components, including some streets on Vancouver’s north shore. Bridges have separate connections for routing but share the ground height at crossings. The 640 m outer strip and its offshore water are authored extensions. The same regional centres remain in use. Prices reflect the local distribution of housing.

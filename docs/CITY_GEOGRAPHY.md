# Regional geography and building surfaces

[Compare all 13 regions at the same scale](regional-atlas.png). The maps show playable streets, water and game properties inside the central surveys. The extra countryside and its access roads extend beyond the frames.

The 13 playable regions share one address system. A row of apartments can face a wooded clearing across the same street. The survey measures the two sides independently. No radius from a downtown marker determines the kind of home, the width of the land or whether someone can walk there.

## Map inputs

- [OpenFreeMap](https://openfreemap.org/) snapshot `20261122_124456_pt` supplies 204 cached zoom-13 vector tiles. Map data © OpenStreetMap contributors, © OpenMapTiles. The [copyright and attribution terms](https://www.openstreetmap.org/copyright) apply. Derived coordinates and land use are available under [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
- [The street survey](CITY_STREETS.md) extracts connected street polylines and water polygons from the tiles. A 12,000 × 8,960 m window retains bends, shared junctions, bridges and island holes in regional coordinates. A 160 m interval remains for streaming, density and elevation samples. It has no role in where a street turns or a bank ends.
- [Copernicus WorldDEM-90](CITY_ELEVATION_STUDY.md) supplies surface elevations. The game uses medians in 500 m cells, relative to the central sample. Heights omit 20 m from each end of the north–south study area to fit 8,960 m. Data produced using Copernicus WorldDEM-90 © DLR e.V. 2010–2014 and © Airbus Defence and Space GmbH 2014–2018 provided under COPERNICUS by the European Union and ESA. All rights reserved.

## How development follows the map

[city-geography.py](../tools/three/city-geography.py) samples roof footprints, residential polygons, green land, nonresidential uses and street coverage at 2.5 m intervals. It crops 20 m at each end of the north–south frame to align the samples with the roads. For each candidate street frontage, the generator samples land use on the proposed lot’s side of the road in 160 × 80 m strips. It counts roofs by column so that a gap in a built street can stay empty. A survey with under 5% overall roof coverage gives streets and mapped residential use more weight. Missing building polygons alone would otherwise leave large parts of Cancún empty.

[The parcel generator](../tools/three/city-sites.py) fits game buildings to those streets. On a diagonal, the near corner of the lot clears the sidewalk and the rest of the façade steps back. A spatial index rejects any rectangle that intersects water, overlaps earlier reservations or comes within 10.2 m of a street centreline. It also checks the walk to the road. The 13 regions have one property system. Local samples of roofs and land use determine the mix of homes and open ground.

Each pad stays flat at its own elevation. Away from foundations the terrain interpolates between grade-limited elevation samples. The 3% rise limit between samples and 4.5% peak on one eased axis apply to the underlying field. The local blend at a foundation can be steeper. Feet and wheels follow the mesh triangles.

## Survey 8266ca10939d42c4

Each row counts the ordinary properties by frontage and use. Relief measures the range of the underlying elevation samples in metres. See [estates and street access](CITY_WORLD_PLAN.md#parcel-and-slope-feasibility) for land beyond these ordinary lots.

| Region | 16 m | 20 m | 35 m | 70 m | Vacant | House | Walk-up | Relief |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Vancouver | 919 | 10893 | 2493 | 527 | 460 | 2573 | 11799 | 102.12 |
| Toronto | 1249 | 5346 | 2978 | 446 | 385 | 3065 | 6569 | 92.77 |
| Paris | 13797 | 5840 | 1528 | 426 | 342 | 1618 | 19631 | 87.40 |
| Marseille | 3828 | 2408 | 2016 | 359 | 170 | 2205 | 6236 | 152.65 |
| London | 4424 | 6300 | 3221 | 428 | 402 | 3293 | 10678 | 69.79 |
| Manchester | 509 | 1051 | 2437 | 1334 | 869 | 2910 | 1552 | 84.50 |
| Osaka | 12751 | 4274 | 1155 | 269 | 707 | 1033 | 16709 | 26.09 |
| Tokyo | 20993 | 3191 | 824 | 239 | 497 | 775 | 23975 | 40.79 |
| Mexico City | 7552 | 3460 | 1692 | 734 | 1418 | 1190 | 10830 | 34.59 |
| Cancún | 1039 | 3446 | 1569 | 528 | 483 | 1613 | 4486 | 13.77 |
| New Orleans | 4159 | 7983 | 3511 | 506 | 1149 | 3160 | 11850 | 13.11 |
| Baltimore | 3267 | 4251 | 3093 | 1060 | 1515 | 2794 | 7362 | 128.37 |
| Portland | 643 | 7542 | 3155 | 1192 | 974 | 3440 | 8118 | 208.32 |

## Phone Maps and driving directions

Open Maps with **M** on the street. Search for a business or an address, tap a marker or right-click a dry spot to drop a pin. The phone previews the route before it starts. Indoor Maps can save the same destination for when you step outside. While driving, the corner map turns with the car and the scroll wheel changes its scale. Open Maps again to end the route. Directions continue on foot when you get out. A listing takes you to its roadside sign for a tour or purchase.

The [route graph](../apps/client-godot/scripts/city_route_graph.gd) connects the surveyed junctions and bends. Each trip temporarily adds the two projected positions to their respective road segments so a short trip can start and finish halfway along a block. A bridge connects to another road only at a shared node. The shortest path measures metres along a two-way graph. It does not account for traffic delays, one-way rules or turn restrictions. A private approach continues from the lot's assigned frontage, even if another road passes closer to the house.

[Map layers](../apps/client-godot/scripts/city_map_layers.gd) draw the actual street segments over regional land use and relief. Phone labels follow the local direction of named roads. The chart samples the same shoreline rings as the terrain at four metres per pixel, including islands and the outer inlets. A narrow channel can appear wider on the chart, particularly at high zoom.

## Portland trip

![The Portland route from Southeast Division Street across the river to a manor, with an elevation profile](portland-route.png)

In the Pacific Northwest region, follow Southeast Division Street west from the walk-up to the house. Continue to the vacant plot on Southeast Brooklyn Street, then ask for directions to the manor. The fourth marker records where the route crosses the Willamette River. You can stay on the road through the crossing. Deeds and addresses are generated for the game. Signs can change with ownership.

| Stop | X, Z in metres | Height | Route from previous stop |
| --- | --- | ---: | ---: |
| 2233 Southeast Division Street, 20 m walk-up frontage | 9611.1, 6160.5 | 42.33 m | Start |
| 2470 Southeast Division Street, 35 m house frontage | 8305.9, 6155.2 | 49.59 m | 1,331 m |
| 2778 Southeast Brooklyn Street, 70 m vacant frontage | 8383.6, 6568.3 | 54.48 m | 503 m |
| Bridge deck over the river | 7185.7, 6571.0 | 64.70 m | 1,635 m |
| 103 Parkland Drive, approach to 500 m manor grounds | 6273.2, 8992.0 | 81.83 m | 3,232 m |

[The map check](../tools/three/check-city-map.gd) selects existing frontages, samples ground heights at intervals of eight metres or less, and verifies that the bridge deck crosses mapped water. X increases east and Z increases south from the northwest corner of the central survey. Heights are relative to the region's centre. The 6.70 km line uses the phone's route. Reaching a marked crossing or finding parking can add distance.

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

Headless checks covered 178,835 ordinary properties, 372 sampled frontages, all estate drives, 130 restaurant walks and 801,944 directed traffic lanes. The server checks covered dry signs, occupancy, parking, login and region ownership. Rendered landscapes, visible transitions and driving performance need separate review.

## Limits

Parcel sizes, buildings and address numbers are game designs. The current façades face north or south, so steeply north–south streets have fewer doors. A road without a matching label is shown as Local Road. The selected network omits disconnected components, including some streets on Vancouver’s north shore. Bridges have separate connections for routing but share the ground height at crossings. The 640 m outer strip and its offshore water are authored extensions. The same regional centres remain in use. Prices reflect the local distribution of housing.

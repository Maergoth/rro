# Surveyed streets and shores

Each region starts with a 12,000 × 8,960 metre window on the same centre as the phone's district map. Coordinates increase east and south. The original district map covers 12 × 9 km, so this window crops 20 m from its north and south sides. The window contains a mix of neighbourhoods, with no separate city boundary. Roads and shorelines follow the source geometry. Terrain sampling and rendering pages do not set their positions.

## Rebuilding the survey

Use Python 3.14 in an isolated environment at the repository root. Only the fetch step needs the network, and only for uncached tiles. The game and server do not require Python or a map service.

```text
python -m pip install -r tools/three/city-streets-requirements.txt
python tools/three/districts.py --fetch
python tools/three/city-streets.py
python tools/three/city-streets.py --check
```

The generator reads the zoom 13 vector tiles under `run/atlas/districts/20261122_124456_pt/` and emits one UTF-8 JSON file per region under `run/city-elevation/streets/`. It accepts region IDs for partial rebuilds. Run `python tools/three/city-streets.py us-pacific-northwest us-gulf-coast` to regenerate Portland and New Orleans. Use `--jobs 1` on a memory-constrained builder. Rebuild the downstream [city data](CITY_GEOGRAPHY.md) when the graph changes. Road indices are local to a particular survey.

## Geometry and limits

* `nodes` contains [x, z] pairs in metres. Each bend in the tile linework is a vertex. Roads use the major connected component inside the window. Islands or streets that connect only outside the survey are excluded, including part of the north bank in Vancouver.
* `edges` contains [first node, second node, rank, bridge flag, name index]. Rank 1 is minor, 2 tertiary, 3 secondary, 4 primary and 5 trunk or motorway. Ranks come from the tile's road class. Roads are two-way for the simulation. One-way restrictions, exact lane counts, service drives and tunnel interiors are outside this dataset. The graph treats overpasses on separate layers as separate paths. The bridge flag marks source bridges and any other road segments intersecting water.
* `names` contains the labels available at this tile zoom. Index zero means no matching label. A candidate label must lie close to the street on both sides of its midpoint.
* `water` is an array of polygons, each with an outer ring followed by any hole rings. Rings are closed arrays of [x, z] pairs. Joining overlapping tile buffers before clipping preserves shoreline detail and islands. Very small water fragments below one square metre are discarded.

Street lines are clipped to each tile's bounds before joining. Intersections are split within their source layer, endpoints are repaired within 1.8 m, and links below 2 m collapse toward the more connected endpoint. Bridge joins require aligned terminal segments. This matters at the Mississippi crossing in New Orleans, where independently simplified decks ended up to 0.8 m apart at a tile seam. Positions are stored to 0.1 m. The tile source itself is simplified, so this decimal precision does not imply cadastral accuracy.

## Checks

Generation checks that every node is reachable, each edge is unique and at least 2 m long, and every crossing of mapped water has a bridge flag. The 99th percentile of midpoint drift from the tile source must stay below 1.5 m. The length retained must exceed 96% of input road length, or 89% for Vancouver. The water area changed by rounding must remain below the equivalent of a 10 cm shift along the banks. The `--check` option also compares each result byte for byte with the generated file.

The 13-region conversion passed these checks with 310,518 nodes, 394,195 street segments, 8,529 bridge or water-crossing segments and 1,411 polygons containing 43,638 shoreline coordinates. These counts precede game-specific entrances and roads added to the surrounding land. See [traffic checks](CITY_TRAFFIC.md) for the driving and walking exercises.

[OpenStreetMap contributors](https://www.openstreetmap.org/copyright) supply the underlying data under ODbL 1.0. The tiles come from [OpenFreeMap](https://openfreemap.org/) and [OpenMapTiles](https://openmaptiles.org/). See the [third-party notices](../THIRD_PARTY_NOTICES.md).

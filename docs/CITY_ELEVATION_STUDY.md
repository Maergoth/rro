# District elevation study

**Use a different vertical range for each district.** The central 90% of neighborhood heights spans about 273 m in Portland, 116 m in Marseille and only 6 m in New Orleans. Mexico City sits more than 2,200 m above the reference level yet has only 19 m of neighborhood relief around its hub. A shared hill amplitude would flatten the steepest districts and exaggerate the flattest ones.

## What we measured

Each footprint extends 6 km east and west and 4.5 km north and south of its [globe hub](../apps/client-godot/scripts/world_globe.gd#L20). All heights and ranges below are in metres. **Relief** is the 95th percentile minus the 5th percentile of the native samples. **500 m relief** applies the same calculation to 432 neighborhood medians, one per 500 × 500 m square. This gives each neighborhood equal weight and reduces the influence of individual roofs and trees. Differences use unrounded values.

| Region | Samples | Min to max | P05 | Median | P95 | Relief | 500 m relief |
|---|---:|---:|---:|---:|---:|---:|---:|
| us-mid-atlantic | 16,199 | -1.2 to 138.6 | 0.0 | 28.0 | 86.7 | 86.7 | 87.7 |
| us-pacific-northwest | 17,945 | -0.9 to 397.2 | 1.0 | 60.1 | 282.4 | 281.4 | 272.6 |
| us-gulf-coast | 14,453 | -3.0 to 38.3 | -0.6 | 1.6 | 6.6 | 7.2 | 5.9 |
| ca-great-lakes | 17,363 | 64.2 to 175.6 | 73.5 | 84.8 | 151.4 | 77.9 | 77.9 |
| ca-british-columbia | 19,109 | -0.9 to 127.4 | 0.0 | 19.3 | 85.8 | 85.8 | 85.2 |
| mx-central | 13,289 | 2221.5 to 2288.8 | 2227.8 | 2232.7 | 2247.4 | 19.6 | 19.2 |
| mx-yucatan | 13,483 | 0.0 to 20.4 | 0.0 | 7.8 | 11.7 | 11.7 | 11.0 |
| gb-london | 13,483 | 0.5 to 85.5 | 3.6 | 17.7 | 47.1 | 43.5 | 41.2 |
| gb-northwest | 14,065 | 15.4 to 108.9 | 25.7 | 49.3 | 91.6 | 65.9 | 65.8 |
| fr-idf | 19,109 | 12.7 to 133.3 | 33.7 | 52.8 | 105.6 | 71.9 | 65.8 |
| fr-provence | 17,169 | 0.0 to 286.7 | 0.0 | 17.7 | 120.5 | 120.5 | 115.8 |
| jp-kanto | 15,423 | 1.3 to 71.3 | 15.3 | 37.8 | 48.5 | 33.3 | 31.4 |
| jp-kansai | 15,229 | -4.5 to 67.9 | 0.0 | 4.9 | 18.5 | 18.5 | 17.1 |

Use the last column to tune the overall shape of hills and valleys. Keep the local elevation offset separate from the relief. The [Copernicus product specification](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM) describes a surface model that includes structures and vegetation. These figures also include water and below-sea-level readings. The 90 m sampling and several metres of possible vertical error make individual street grades, lot foundations and flood levels unreliable. Use terrain and water masks plus local road constraints before generating driveable surfaces.

## Reproduction

Run [city-elevation.py](../tools/three/city-elevation.py) with Python and Pillow from the repository root.

```sh
python tools/three/city-elevation.py
python tools/three/city-elevation.py --offline
```

The first run caches 13 GeoTIFFs, a source checksum list and a full-precision CSV in the ignored `run/city-elevation/` directory. The second reuses the cache. Both runs produced identical results for 206,319 samples with Python 3.14.3 and Pillow 12.2.0. The script uses the WGS84 local metre scale at each hub, [point-aligned GeoTIFF coordinates](https://copernicus-dem-30m.s3.amazonaws.com/readme.html), EGM2008 heights and inclusive linear percentile interpolation. No raster files enter the client or server.

Source data accessed on 2026-12-27 from the [AWS Open Data Registry, Copernicus DEM GLO-90, 2021 release](https://registry.opendata.aws/copernicus-dem/). [Dataset DOI](https://doi.org/10.5270/ESA-c5d3d65).

> produced using Copernicus WorldDEM-90 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved

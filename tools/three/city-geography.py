"""Measure development in the same map frame as city-streets.py.

Run with the districts.py generator environment. Never calls a map service.
Derived data © OpenStreetMap contributors (ODbL 1.0), © OpenMapTiles via
OpenFreeMap. See docs/CITY_GEOGRAPHY.md for sources and coordinates.
"""

import base64
import concurrent.futures
import json
from pathlib import Path

import districts
import numpy as np
from PIL import Image, ImageDraw

W, H, S = 75, 56, 64  # 2.5 m per sample
OUTPUT = Path("run/city-elevation/geography.json")
GREEN = ("park", "garden", "protected_area", "nature_reserve", "farmland",
         "grass", "grassland", "wood", "forest", "heath", "scrub", "wetland",
         "sand", "pitch", "stadium", "sports_centre", "cemetery")
OTHER = ("industrial", "railway", "port", "hospital", "university", "school", "college")


def measure(region):
    areas, roads, digest = districts.features(region)
    # Keep square samples. Crop the 9 km north-south frame by 20 m at
    # each end, just like the street, water and elevation inputs.
    scale_factor = W*S / districts.SIZE[0]
    trim = (districts.SIZE[1]*scale_factor-H*S)/2

    def scale(line):
        return [(round(x*scale_factor), round(y*scale_factor-trim)) for x, y in line]

    def cover(*keys):
        raster = Image.new("L", (W*S, H*S))
        ink = ImageDraw.Draw(raster)
        for key in keys:
            for outside, *inside in areas[key]:
                ink.polygon(scale(outside), fill=1)
                for ring in inside:
                    ink.polygon(scale(ring), fill=0)
        return np.asarray(raster)

    # Rasterize corridors once, so shared tile edges, paired streets and
    # repeated source records cannot double-count the same ground.
    street = Image.new("L", (W*S, H*S))
    ink = ImageDraw.Draw(street)
    for key in ("service", "minor", "tertiary", "secondary", "primary", "trunk", "motorway"):
        for line, _ in roads[key]:
            ink.line(scale(line), fill=1, width=2 if key == "service" else 3)

    def rows(image):
        # These are land-use samples. There is no reserved road along the
        # border of a sample and no assumed direction of travel.
        return image.reshape(H, 2, S//2, W, S).transpose(0, 3, 1, 2, 4)

    def lots(*keys):
        return rows(cover(*keys)).mean(axis=(3, 4))

    roofs = rows(cover("building"))
    percent = np.stack([roofs.mean(axis=(3, 4)), rows(np.asarray(street)).mean(axis=(3, 4)),
                        lots("residential", "neighbourhood", "suburb"),
                        lots(*GREEN), lots(*OTHER)], axis=-1)
    # Per-column totals distinguish an undeveloped side lot from a row of
    # buildings, even when the two share the same block and street.
    columns = roofs.sum(axis=3).astype(np.uint8)
    return region, {"source": digest, "columns": base64.b64encode(columns.tobytes()).decode("ascii"),
                    "rows": np.rint(percent.reshape(-1, 5)*100).astype(int).tolist()}


if __name__ == "__main__":
    with concurrent.futures.ProcessPoolExecutor(3) as pool:
        regions = dict(pool.map(measure, sorted(districts.HUBS)))
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(regions, separators=(",", ":")), encoding="utf-8")
    print(f"{len(regions)} regions, {W*H*2} land-use samples per region from {districts.SNAPSHOT}")

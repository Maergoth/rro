"""Measure the game's 12 by 9 km footprints on the public Copernicus GLO-90 DSM.

Run python tools/three/city-elevation.py [--offline] with Pillow installed.
The parcel generator consumes terrain.json. See docs/CITY_GEOGRAPHY.md for
playable slopes and docs/CITY_ELEVATION_STUDY.md for sources and caveats.
"""

import argparse
import csv
import hashlib
import json
import math
import re
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from statistics import median, quantiles
from urllib.request import urlopen

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / "run/city-elevation"
BASE = "https://copernicus-dem-90m.s3.amazonaws.com"
WIDTH, HEIGHT, BLOCK = 12000, 9000, 500
NX, NY = WIDTH // BLOCK, HEIGHT // BLOCK


def hubs():
    text = (ROOT / "apps/client-godot/scripts/world_globe.gd").read_text(encoding="utf-8")
    section = text.split("const HUBS", 1)[1].split("}", 1)[0]
    rows = re.findall(r'"([\w-]+)"\s*:\s*\[\s*([-\d.]+),\s*([-\d.]+),', section)
    if len(rows) != 13 or len({row[0] for row in rows}) != 13:
        raise ValueError("Review hub definitions before comparing with the 13-region study")
    return [(key, float(x), float(y)) for key, x, y in rows]


def tile(x, y, offline):
    north = f"{'N' if y >= 0 else 'S'}{abs(y):02d}"
    east = f"{'E' if x >= 0 else 'W'}{abs(x):03d}"
    name = f"Copernicus_DSM_COG_30_{north}_00_{east}_00_DEM"
    path = CACHE / (name + ".tif")
    if not path.is_file():
        if offline:
            raise FileNotFoundError(path)
        with urlopen(f"{BASE}/{name}/{path.name}", timeout=35) as response:
            data = response.read()
        part = path.with_suffix(".part")
        part.write_bytes(data)
        with Image.open(part) as image:
            image.load()
        part.replace(path)
    return path


def measure(entry, offline):
    key, lon, lat = entry
    # WGS84 local tangent scale at the hub. Pixel sizes vary by latitude.
    a, e2 = 6378137., 0.00669437999014
    phi = math.radians(lat)
    scale = 1 - e2 * math.sin(phi) ** 2
    dx = math.radians(a * math.cos(phi) / math.sqrt(scale))
    dy = math.radians(a * (1 - e2) / scale ** 1.5)
    cells = [[] for _ in range(NX * NY)]
    sources = []
    for tx in range(math.floor(lon - WIDTH / 2 / dx), math.floor(lon + WIDTH / 2 / dx) + 1):
        for ty in range(math.floor(lat - HEIGHT / 2 / dy), math.floor(lat + HEIGHT / 2 / dy) + 1):
            path = tile(tx, ty, offline)
            sources.append(path.name)
            with Image.open(path) as image:
                sx, sy, _ = image.tag_v2[33550]
                i, j, _, left, top, _ = image.tag_v2[33922]
                if (i, j, left, top) != (0, 0, tx, ty + 1) or image.mode != "F" or image.height != 1200:
                    raise ValueError(f"Unexpected GLO-90 registration for {path}")
                # PixelIsPoint. The duplicated south and east borders are omitted.
                columns = [(u, math.floor(((left + u*sx - lon)*dx + WIDTH/2) / BLOCK))
                           for u in range(image.width)]
                columns = [(u, c) for u, c in columns if 0 <= c < NX]
                pixels = image.load()
                for v in range(image.height):
                    r = math.floor(((top - v*sy - lat)*dy + HEIGHT/2) / BLOCK)
                    if 0 <= r < NY:
                        for u, c in columns:
                            z = pixels[u, v]
                            if not -500 <= z <= 9000:
                                raise ValueError(f"Missing or invalid height in {path} at {(u, v)}")
                            cells[r*NX + c].append(z)
    if not all(cells):
        raise ValueError(f"Incomplete footprint for {key}")
    raw = [z for cell in cells for z in cell]
    coarse = [median(cell) for cell in cells]
    q = quantiles(raw, n=20, method="inclusive")
    smooth = quantiles(coarse, n=20, method="inclusive")
    return dict(region=key, lon=lon, lat=lat, samples=len(raw), minimum=min(raw), maximum=max(raw),
                p05=q[0], p50=q[9], p95=q[-1], relief=q[-1]-q[0], local_relief=smooth[-1]-smooth[0],
                tiles=" ".join(sources), south_to_north=[round(h*100) for h in coarse])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--offline", action="store_true", help="require all tiles in run/city-elevation/")
    args = parser.parse_args()
    CACHE.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(max_workers=3) as pool:
        rows = list(pool.map(lambda entry: measure(entry, args.offline), hubs()))
    # Godot and the street mask use a northwestern origin. Reorder whole
    # rows before any estate sites are scored against the existing shore.
    surfaces = {}
    for row in rows:
        cells = row.pop("south_to_north")
        surfaces[row["region"]] = [cells[j*NX:(j+1)*NX] for j in reversed(range(NY))]
    with (CACHE / "terrain.json").open("w", encoding="utf-8") as stream:
        json.dump(dict(cellM=BLOCK, northFirstCm=surfaces), stream)
    with (CACHE / "results.csv").open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0])
        writer.writeheader()
        writer.writerows(rows)
    with (CACHE / "sha256.txt").open("w", encoding="utf-8") as manifest:
        for source in sorted({name for row in rows for name in row["tiles"].split()}):
            digest = hashlib.sha256((CACHE / source).read_bytes()).hexdigest()
            print(digest, source, file=manifest)
    print("| Region | Samples | Min to max | P05 | Median | P95 | Relief | 500 m relief |")
    print("|---|---:|---:|---:|---:|---:|---:|---:|")
    for row in rows:
        print(("| {region} | {samples:,} | {minimum:.1f} to {maximum:.1f} | {p05:.1f} | "
               "{p50:.1f} | {p95:.1f} | {relief:.1f} | {local_relief:.1f} |").format(**row))


if __name__ == "__main__":
    main()

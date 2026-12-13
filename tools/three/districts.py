"""Bake offline game maps from OpenFreeMap vector tiles.

Map data © OpenStreetMap contributors (ODbL 1.0), © OpenMapTiles via OpenFreeMap.
See THIRD_PARTY_NOTICES.md for license links.
Install Pillow 12.2 and mapbox-vector-tile 2.2 in a generator-only environment.
From the repository root run python tools/three/districts.py --fetch then
python tools/three/districts.py. No network access is needed in the game.
"""
import concurrent.futures
import gzip
import hashlib
import json
import math
from collections import defaultdict
from pathlib import Path
import re
import struct
import sys
import time
import urllib.request

BASE = Path("apps/client-godot")
DEST = BASE / "assets/ui/districts"
SNAPSHOT = "20261122_124456_pt"
CACHE = Path("run/atlas/districts") / SNAPSHOT
SOURCE = "https://tiles.openfreemap.org/planet/" + SNAPSHOT
ZOOM = 13
N = 2 ** ZOOM
WIDTH, HEIGHT = 2048, 1536
KM = 12.0
OUTPUT = Path("apps/server/src/market-streets.ts")
HUBS = json.loads((BASE / "scripts/world_globe.gd").read_text(encoding="utf8")
                  .split("const HUBS = ", 1)[1].split("}", 1)[0] + "}")
assert len(HUBS) == 13 and all(re.fullmatch("[a-z-]+", name) for name in HUBS)


def frame(name):
    lon, lat = HUBS[name][:2]
    x = N * (lon + 180) / 360
    y = N * (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2
    scale = WIDTH / KM * 40075.016686 * math.cos(math.radians(lat)) / N
    return x - WIDTH / (2 * scale), y - HEIGHT / (2 * scale), scale


def tiles(name):
    x, y, scale = frame(name)
    for tx in range(math.floor(x), math.ceil(x + WIDTH/scale)):
        for ty in range(math.floor(y), math.ceil(y + HEIGHT/scale)):
            yield tx, ty


def cache_path(tx, ty):
    return CACHE / f"{ZOOM}-{tx}-{ty}.pbf"


def fetch(tile):
    tx, ty = tile
    path = cache_path(tx, ty)
    if path.is_file():
        return
    url = f"{SOURCE}/{ZOOM}/{tx}/{ty}.pbf"
    request = urllib.request.Request(url, headers={"User-Agent": "RRO-offline-district-builder/1.0 (github.com/Maergoth/rro)"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(request, timeout=25) as response:
                raw = response.read()
            if raw.startswith(b"\x1f\x8b"):
                raw = gzip.decompress(raw)
            if not raw.startswith(b"\x1a"):
                raise ValueError(f"Unexpected response for {url}")
            path.write_bytes(raw)
            return
        except OSError:
            if attempt == 2:
                raise
            time.sleep(2**attempt)


if __name__ == "__main__" and "--fetch" in sys.argv:
    CACHE.mkdir(parents=True, exist_ok=True)
    selected = [k for k in HUBS if k in sys.argv] or HUBS
    jobs = sorted({tile for name in selected for tile in tiles(name)})
    print(f"Building cache of {len(jobs)} vector tiles", flush=True)
    with concurrent.futures.ThreadPoolExecutor(5) as pool:
        for i, _ in enumerate(pool.map(fetch, jobs), 1):
            if i % 25 == 0 or i == len(jobs):
                print(i, flush=True)
    sys.exit()


def verify():
    """Offline smoke check for shipped maps and addresses. Standard library only."""
    text = OUTPUT.read_text(encoding="utf8")
    data = json.loads(re.sub(r",\s*([}\]])", r"\1", "{" + text.split("={", 1)[1].rstrip().rstrip(";")))
    assert set(data) == set(HUBS)
    for name, places in data.items():
        png = (DEST / (name+".png")).read_bytes()
        assert png.startswith(b"\x89PNG") and struct.unpack(">II", png[16:24]) == (WIDTH, HEIGHT)
        assert SNAPSHOT.encode() in png and b"OpenStreetMap" in png
        x0, y0, scale = frame(name)
        assert len(places) == 100
        for i, (x, y, lon, lat) in enumerate(places):
            assert 0.05 < x < 0.95 and 0.07 < y < 0.93
            tx = (lon+180)/360 * N
            ty = (1-math.asinh(math.tan(math.radians(lat)))/math.pi)/2 * N
            assert abs((tx-x0)*scale-x*WIDTH) < .01 and abs((ty-y0)*scale-y*HEIGHT) < .01
            for other in places[:i]:
                assert math.hypot((x-other[0])*WIDTH,(y-other[1])*HEIGHT) >= 66, (name,i)
    print(f"Verified {len(data)} maps and {sum(map(len,data.values()))} addresses")


if __name__ == "__main__" and "--check" in sys.argv:
    verify()
    sys.exit()


# Decode the local snapshot only. The gameplay build and server neither import
# these libraries nor carry any map-service credentials.
import mapbox_vector_tile
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, PngImagePlugin

SS = 2
SIZE = WIDTH * SS, HEIGHT * SS
ATTRIBUTION = "OpenFreeMap · © OpenMapTiles · © OpenStreetMap contributors"
COPYRIGHT = "https://www.openstreetmap.org/copyright"
LICENSE = "https://opendatacommons.org/licenses/odbl/1-0/"
LAND = "#d6e3cf"
FILL = {
    "residential": "#cedfcf", "neighbourhood": "#cedfcf", "suburb": "#cedfcf",
    "industrial": "#c3d6d2", "railway": "#c3d5d1", "port": "#c2d5cd",
    "retail": "#e9e1c6", "commercial": "#e5e3cb", "hospital": "#efd6c6",
    "university": "#e5dbc6", "school": "#ebddca", "college": "#e9e0c1",
    "park": "#99ce92", "garden": "#a0d297", "cemetery": "#b1cea7",
    "protected_area": "#abd49c", "nature_reserve": "#94c490", "farmland": "#c9dca7",
    "grass": "#a8d697", "grassland": "#acd996", "wood": "#83bf8b", "forest": "#83bf8b",
    "heath": "#a5cf8b", "scrub": "#95cc85", "wetland": "#8cc5ab", "sand": "#f4e2ae",
    "pitch": "#82c48e", "stadium": "#bad7ad", "sports_centre": "#a0d4a3",
}
STREETS = {
    # Stroke widths are in final pixels. A continuous casing across adjoining
    # segments avoids a chain of little caps along each road.
    "path": (.5, "#e4edd6"), "service": (1, "#eff2df"),
    "minor": (1.5, "#fffdf1"), "tertiary": (2, "#fffdef"),
    "secondary": (2.5, "#fffae6"), "primary": (3, "#fff3cc"),
    "trunk": (3.5, "#ffe6ab"), "motorway": (4, "#ffdc93"),
}


def features(name):
    x0, y0, scale = frame(name)
    areas, paths = defaultdict(list), defaultdict(list)
    digest = hashlib.sha256()
    for tx, ty in tiles(name):
        raw = cache_path(tx, ty).read_bytes()
        digest.update(hashlib.sha256(raw).digest())
        layers = mapbox_vector_tile.decode(raw, default_options={"y_coord_down": True})
        for key in ("landuse", "landcover", "park", "water", "waterway", "building", "transportation"):
            if key not in layers:
                continue
            layer = layers[key]
            unit = scale * SS / layer["extent"]
            dx, dy = (tx-x0)*scale*SS, (ty-y0)*scale*SS

            def points(coords):
                return [(round(dx+x*unit), round(dy+y*unit)) for x, y in coords]

            for f in layer["features"]:
                prop, geom = f["properties"], f["geometry"]
                kind, shape = geom["type"], geom["coordinates"]
                classname = prop.get("class", key)
                if key in ("water", "building"):
                    classname = key
                if key == "transportation" and prop.get("brunnel") == "tunnel":
                    continue
                if kind.endswith("Polygon"):
                    if classname not in FILL and classname not in ("water", "building"):
                        continue
                    for polygon in shape if kind == "MultiPolygon" else [shape]:
                        rings = [points(ring) for ring in polygon if len(ring) > 2]
                        if rings:
                            areas[classname].append(rings)
                elif kind.endswith("LineString"):
                    if key == "waterway":
                        classname = "river" if classname in ("river", "canal") else "stream"
                    if classname not in STREETS and classname not in ("river", "stream", "rail"):
                        continue
                    for line in shape if kind == "MultiLineString" else [shape]:
                        if len(line) > 1:
                            paths[classname].append((points(line), prop.get("brunnel") == "bridge" or prop.get("ramp")))
    return areas, paths, digest.hexdigest()


def sites(name, mask):
    # A 10 × 7 address grid is only a preference. Find actual street frontage
    # and preserve legible spacing around bays and rivers. Positions 70–99
    # provide expansion capacity without shifting any existing restaurant.
    top, left = np.nonzero(np.asarray(mask)[::6, ::6])
    xs, ys = left.astype(float)*6, top.astype(float)*6
    ok = (xs > 105) & (xs < WIDTH-105) & (ys > 112) & (ys < HEIGHT-112)
    xs, ys = xs[ok], ys[ok]
    assert len(xs) > 500, (name, len(xs))
    spacing = np.full(xs.shape, float(WIDTH**2))
    rng = np.random.default_rng(int(hashlib.sha256(name.encode()).hexdigest()[:8], 16))
    desired = []
    for i in range(70):
        x = WIDTH/2 + (i%10-4.5)*186 + rng.uniform(-26, 26)
        y = HEIGHT/2 + (i//10-3)*190 + rng.uniform(-26, 26)
        d2 = (xs-x)**2 + (ys-y)**2
        desired.append((float(d2.min()), i, x, y))
    points = [None]*100
    x0, y0, scale = frame(name)
    for _, i, x, y in sorted(desired) + [(0, n, 0, 0) for n in range(70,100)]:
        if i < 70:
            distance = (xs-x)**2 + (ys-y)**2
            usable = spacing >= min(148**2, .96*spacing.max())
            j = np.argmin(np.where(usable, distance, np.inf))
        else:
            j = np.argmax(spacing)
        px, py = float(xs[j]), float(ys[j])
        lon = (x0+px/scale) / N*360 - 180
        lat = math.degrees(math.atan(math.sinh(math.pi*(1-2*(y0+py/scale)/N))))
        points[i] = [round(v, 7) for v in (px/WIDTH, py/HEIGHT, lon, lat)]
        spacing = np.minimum(spacing, (xs-px)**2+(ys-py)**2)
    # Open alternating blocks first. Even the smallest initial market (35
    # licenses) has parcels on all seven streets and both sides of the hub.
    order = [i for parity in (0,1) for i in range(70) if (i+i//10)%2 == parity]
    return [points[i] for i in order] + points[70:]


def render(name):
    areas, paths, digest = features(name)
    image = Image.new("RGB", SIZE, LAND)
    draw = ImageDraw.Draw(image)
    for key, color in FILL.items():
        for exterior, *holes in areas[key]:
            draw.polygon(exterior, fill=color)
            for hole in holes:
                draw.polygon(hole, fill=LAND)
    for exterior, *holes in areas["building"]:
        draw.polygon(exterior, fill="#b9d0c1")
        for hole in holes:
            draw.polygon(hole, fill=LAND)
    # One mask for the actual shoreline, including islands, also keeps markers
    # off bridges and out of open water even where the map shows a road.
    water = Image.new("L", SIZE)
    ink = ImageDraw.Draw(water)
    for exterior, *holes in areas["water"]:
        ink.polygon(exterior, fill=255)
        for hole in holes:
            ink.polygon(hole, fill=0)
    for key, width in [("river", 3), ("stream", 1)]:
        for line, _ in paths[key]:
            ink.line(line, fill=255, width=SS*width, joint="curve")
    image.paste("#ade1e5", mask=water.filter(ImageFilter.GaussianBlur(SS*2)))
    image.paste("#97daea", mask=water)
    coast = water.filter(ImageFilter.GaussianBlur(SS*13))
    image.paste("#67c0dd", mask=Image.fromarray(
        np.minimum(np.asarray(water), np.maximum(0, np.asarray(coast, dtype=np.int16)*2-255)).astype("uint8")))
    image.paste("#56b1ce", mask=water.filter(ImageFilter.FIND_EDGES))
    draw = ImageDraw.Draw(image)
    for line, _ in paths["rail"]:
        draw.line(line, fill="#a3bdb7", width=SS)
    frontage = Image.new("L", SIZE)
    road = ImageDraw.Draw(frontage)
    for keys in [("path","service"), ("minor","tertiary","secondary"), ("primary","trunk","motorway")]:
        for casing in (True, False):
            for key in keys:
                width, color = STREETS[key]
                if casing and width < 2:
                    continue
                if casing:
                    width += 1
                    color = "#c7bfa0" if width >= 4 else "#bccfbb"
                for line, raised in paths[key]:
                    draw.line(line, fill=color, width=round(width*SS), joint="curve")
                    if not raised and not casing and key in ("minor","tertiary","secondary","primary"):
                        road.line(line, fill=255, width=SS*10, joint="curve")
    frontage.paste(0, mask=coast.point(lambda p: 255 if p > 8 else 0))
    frontage.paste(0, mask=water)
    positions = sites(name, Image.fromarray(np.asarray(frontage)[::SS, ::SS]))
    for x, y, _, _ in positions:
        spot = (round(x*SIZE[0]), round(y*SIZE[1]))
        assert water.getpixel(spot) == 0 and frontage.getpixel(spot), (name,spot)
    output = image.resize((WIDTH, HEIGHT), Image.Resampling.LANCZOS)
    output = output.quantize(colors=160, dither=Image.Dither.NONE)
    comments = PngImagePlugin.PngInfo()
    comments.add_itxt("Copyright", ATTRIBUTION+" · "+COPYRIGHT+" · "+LICENSE)
    comments.add_text("OpenFreeMap", SNAPSHOT+" "+digest)
    output.save(DEST / (name+".png"), pnginfo=comments)
    preview = output.convert("RGB").resize((768,576), Image.Resampling.LANCZOS)
    preview.save(CACHE / (name+".png"))
    marks = ImageDraw.Draw(preview)
    for i,(x,y,_,_) in enumerate(positions):
        xx, yy = round(x*768), round(y*576)
        marks.ellipse((xx-6,yy-6,xx+6,yy+6), fill="#006865" if i<70 else "#e47d34", outline="white")
    preview.save(CACHE / (name+"-sites.png"))
    print(name, len(paths["minor"]), "local roads", flush=True)
    return positions


if __name__ == "__main__":
    DEST.mkdir(parents=True, exist_ok=True)
    regions = [k for k in HUBS if k in sys.argv] or list(HUBS)
    with concurrent.futures.ProcessPoolExecutor(3) as pool:
        rows = dict(zip(regions, pool.map(render, regions)))
    if len(regions) == len(HUBS):
        lines = ["// Generated by tools/three/districts.py. x, y (normalized from top left), longitude, latitude.",
                 "// "+ATTRIBUTION+" · "+COPYRIGHT,
                 "// The derived coordinate data is available under ODbL 1.0 · "+LICENSE,
                 "export const MARKET_STREETS:Record<string,[number,number,number,number][]>={"]
        for name, entries in rows.items():
            lines.append(f'  "{name}":[')
            for start in range(0, len(entries), 5):
                lines.append("    "+json.dumps(entries[start:start+5], separators=(",", ":"))[1:-1]+",")
            lines.append("  ],")
        OUTPUT.write_text("\n".join(lines)+"\n};\n", encoding="utf8", newline="\n")
        verify()

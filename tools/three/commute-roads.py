"""Build the driveable atlas offline from the same OpenFreeMap snapshot as districts.py.

Use the districts.py generator environment and tile cache. Coordinates are in
old 40 m address intervals. Plan whole streets between geographic barriers.
Project surveyed corridors onto the deed grid and keep road bridges aligned
with river crossings. No in-game or per-player road generation.
"""
import base64
import concurrent.futures
from collections import defaultdict
import json
import math
from pathlib import Path
import subprocess
import zlib
import districts
import mapbox_vector_tile
import numpy as np

W, H, S = 75, 56, 12
OUTPUT = Path("apps/client-godot/scripts/district_grid.gd")
RANK = {"motorway": 5, "trunk": 5, "primary": 4, "secondary": 3, "tertiary": 2, "minor": 1}
GREEN = {"park", "garden", "grass", "wood", "forest", "nature_reserve", "protected_area", "grassland"}
USES = {"residential": 1, "commercial": 2, "retail": 2, "industrial": 3, "port": 3,
        "hospital": 4, "university": 4, "school": 4, "college": 4, "cemetery": 5}


def tiles(name):
    """Read z13 transport labels as well as the actual unlabelled streets."""
    x0, y0, scale = districts.frame(name)
    for tx, ty in districts.tiles(name):
        data = districts.cache_path(tx, ty).read_bytes()
        layers = mapbox_vector_tile.decode(data, default_options={"y_coord_down": True})
        for key in ("landcover", "landuse", "park", "water", "transportation", "transportation_name"):
            layer = layers.get(key)
            if not layer:
                continue
            unit = scale / layer["extent"]
            dx, dy = (tx-x0)*scale, (ty-y0)*scale

            def convert(points):
                return [((dx+x*unit)*W/districts.WIDTH, (dy+y*unit)*H/districts.HEIGHT) for x, y in points]

            for f in layer["features"]:
                props, geom = f["properties"], f["geometry"]
                kind, coords = geom["type"], geom["coordinates"]
                tag = props.get("class", key)
                if kind.endswith("Polygon") and (key == "water" or tag in GREEN or tag in USES):
                    for shape in coords if kind == "MultiPolygon" else [coords]:
                        yield "water" if key == "water" else "use" if tag in USES else "park", USES.get(tag, 0), [convert(ring) for ring in shape]
                if not kind.endswith("LineString") or tag not in RANK or props.get("brunnel") == "tunnel":
                    continue
                label = props.get("name:latin") or props.get("name_en") or props.get("name") or props.get("ref")
                if key == "transportation_name" and not label:
                    continue
                for line in coords if kind == "MultiLineString" else [coords]:
                    if len(line) >= 2:
                        names = label, props.get("name", label), props.get("ref", "")
                        road = "bridge" if props.get("brunnel") == "bridge" else "road"
                        yield (names if key == "transportation_name" else road), RANK[tag], convert(line)


def fill(field, rings, value=1):
    # Even-odd scan conversion of real polygons including islands. A sample
    # covers ~3.3 m of road space, ten times finer than a building block.
    scale = field.shape[1]//W
    spans = defaultdict(list)
    for ring in rings:
        if not ring:
            continue
        a, b = ring[-1]
        for c, d in ring:
            if d != b:
                for j in range(max(0, math.ceil(min(b, d)*scale-.5)), min(H*scale, math.ceil(max(b, d)*scale-.5))):
                    x = a+((j+.5)/scale-b)*(c-a)/(d-b)
                    spans[j].append(max(0, min(W*scale, math.ceil(x*scale-.5))))
            a, b = c, d
    for j, cuts in spans.items():
        cuts.sort()
        for x, stop in zip(cuts[::2], cuts[1::2]):
            field[j, x:stop] = value


def runs(mask):
    """All maximal runs, with an exclusive end. Both axes use this convention."""
    change = np.diff(np.pad(mask.astype(np.int8), ((0, 0), (1, 1))), axis=1)
    rows, starts = np.where(change == 1)
    _, stops = np.where(change == -1)
    return zip(rows.tolist(), starts.tolist(), stops.tolist())


def survey(samples, water, green, vertical):
    """Lay each axis out as rows. Measure support in blocks, not vertex counts."""
    x, y, dx, dy, rank, length, bridge = samples.T
    if vertical:
        x, y, dx, dy = y, x, dy, dx
        water, green = water.T, green.T
    h, w = water.shape[0]//S, water.shape[1]//S
    fields = np.zeros((3, h+1, w))
    # A source bridge must actually cross water. Ignore flyovers, ramps
    # over other streets and traffic on the road parallel to the bank.
    river = water[(y*S).astype(int), (x*S).astype(int)]
    span = bridge * river * length * (abs(dx) >= abs(dy))
    along = np.floor(x).astype(int)
    for shift in (-1, 0, 1):
        row = np.rint(y).astype(int) + shift
        inside = (row >= 0) & (row <= h)
        index = row[inside], along[inside]
        weight = length * dx**2 * np.maximum(0, 1-abs(y-row))
        np.add.at(fields[0], index, weight[inside])
        np.add.at(fields[1], index, (weight * np.maximum(0, rank-1))[inside])
        np.add.at(fields[2], index, (span * np.maximum(0, 1-abs(y-row)*.72))[inside])
    street, highway, crossing = fields

    # Both sidewalks share a street. Leave the middle of a park intact.
    def coverage(layer):
        return layer.reshape(h, S, w, S).mean((1, 3))
    dry = (coverage(water) < .26) & (coverage(green & ~water) < .45)
    frontage = np.pad(dry, ((1, 0), (0, 0))) | np.pad(dry, ((0, 1), (0, 0)))
    banks = np.arange(h+1)[:, None]*S + [-1, 0]
    wet = water.take(banks, mode="clip", axis=0).reshape(h+1, 2, w, S).mean((1, 3))
    # A snapped centreline can miss an oblique crossing by part of a block.
    # Rank complete bank-to-bank spans and merge parallel carriageways.
    channel = wet > .12
    bridges = np.zeros_like(channel)
    candidates = []
    for row, a, b in runs(channel):
        if not a or b == w:
            continue
        support = crossing[row, max(0, a-1):b+1].sum()
        if support >= .24*wet[row, a:b].sum():
            candidates.append((-support/(b-a), row, a, b))
    for _, row, a, b in sorted(candidates):
        if not bridges[max(0, row-1):row+2, a:b].any():
            bridges[row, a:b] = True
    possible = ((frontage | (highway > 1.2)) & ~channel) | bridges
    return possible, street, highway, bridges


def streets(possible, street, highway, bridges, vertical):
    # Doors face east-west streets. Select north-south cross streets as
    # continuous corridors, with room for longer blocks on quieter roads.
    # Prefer lines that already carry surveyed traffic over a long run.
    ranked = []
    for row, a, b in runs(possible):
        if b-a < 2:
            continue
        score = np.minimum(1.5, street[row, a:b]).sum() + np.minimum(3, highway[row, a:b]).sum()
        span = int(bridges[row, a:b].any() or row in (0, len(possible)-1))
        ranked.append((-span, -score, row, a, b))
    roads = np.zeros_like(possible)
    for bridge, _, row, a, b in sorted(ranked):
        if vertical and not bridge:
            gap = 2 if street[row, a:b].mean() >= 1.55 else 3
            near = roads[max(0, row-gap+1):row+gap, a:b].any(axis=0)
            if near.mean() > .4:
                continue
        roads[row, a:b] = True
    return roads


def label_corridors(roads, highway, bridges):
    """One road class from end to end, never a stripe on a single link."""
    main = np.zeros_like(roads)
    corridors = []
    for row, a, b in runs(roads):
        if b-a < 7:
            continue
        score = np.minimum(4, highway[row, a:b]).sum() + bridges[row, a:b].sum()*4
        if score >= .25*(b-a):
            corridors.append((-score, row, a, b))
    for _, row, a, b in sorted(corridors):
        near = main[max(0, row-4):row+5, a:b].any(axis=0)
        if near.mean() < .3:
            main[row, a:b] = True
    return main


def mainland(codes):
    # Offshore islands with no way to drive ashore do not get residential
    # streets. Keep the connected mainland and every bridged neighbourhood.
    roads = codes.ravel()
    neighbors = defaultdict(list)
    for a in np.flatnonzero(roads):
        for arm, step in enumerate((1, W+1, W+2, W)):
            if roads[a] & (1 << arm):
                neighbors[a].append(a+step)
                neighbors[a+step].append(a)
    connected = set()
    remaining = set(neighbors)
    while remaining:
        explore = [remaining.pop()]
        seen = set()
        while explore:
            i = explore.pop()
            seen.add(i)
            for j in neighbors[i]:
                if j in remaining:
                    remaining.remove(j)
                    explore.append(j)
        if len(seen) > len(connected):
            connected = seen
    assert len(connected) >= .98*len(neighbors), "A neighbourhood has lost its bridge"
    for i in neighbors.keys()-connected:
        roads[i] = 0


def street_graph(samples, water, parks, name):
    samples = np.asarray(samples)
    east = survey(samples, water, parks, False)
    south = survey(samples, water, parks, True)
    horizontal = streets(*east, False)
    vertical = streets(*south, True)
    # A short cross street along a waterfront can join the ends of two
    # longer streets. Only follow the bank as far as the next intersection.
    ends = np.diff(np.pad(horizontal.astype(int), ((0, 0), (1, 1))), axis=1).T != 0
    for col, a, b in runs(south[0]):
        banks = np.flatnonzero(ends[col, a:b+1])+a
        for left, right in zip(banks, banks[1:]):
            if right-left <= 3:
                vertical[col, left:right] = True
    # Trim streets back to their final crossing. Do not leave orphaned
    # driveways when the next cross street falls in a park or in water.
    while True:
        degree = np.zeros((H+1, W+1), np.int8)
        degree[:, :-1] += horizontal
        degree[:, 1:] += horizontal
        degree[:-1] += vertical.T
        degree[1:] += vertical.T
        if not np.any(degree == 1):
            break
        horizontal &= (degree[:, 1:] > 1) & (degree[:, :-1] > 1)
        vertical &= (degree[1:] > 1).T & (degree[:-1] > 1).T
    codes = np.zeros_like(degree, dtype=np.uint8)
    codes[:, :-1] = horizontal
    codes[:-1] |= vertical.T.astype(np.uint8) << 1
    codes[:, :-1] |= label_corridors(horizontal, east[2], east[3]).astype(np.uint8) << 4
    codes[:-1] |= label_corridors(vertical, south[2], south[3]).T.astype(np.uint8) << 5
    if name == "ca-british-columbia":
        # The Lions Gate crossing and its parkway have no frontages to
        # connect. Keep one straight, railed deck across the channel and
        # follow the two diagonal approaches through Stanley Park.
        codes[1, 29:38] |= 17
        codes[1:7, 29] |= 34
        for i in range(3):
            codes[7+i, 29-i] |= 136
        codes[10:12, 26] |= 34
        for i in range(4):
            codes[12+i, 26+i] |= 68
        codes[16:20, 30] |= 34
    mainland(codes)
    return codes.tobytes()

def compressed(raw):
    return base64.b64encode(zlib.compress(raw, 9)).decode("ascii")


def name_edges(roads, segments):
    # Assign the nearest parallel named street, not the cross street.
    # Positive one-based edge IDs run east. Negative IDs run south.
    choices = {}
    for tag, rank, x, y, dx, dy, length in segments:
        horizontal = abs(dx) >= abs(dy)
        steps = max(1, math.ceil(length*4))
        for k in range(steps):
            a, b = x+dx*(k+.5)/steps, y+dy*(k+.5)/steps
            i, j = (math.floor(a), round(b)) if horizontal else (round(a), math.floor(b))
            if not (0 <= i <= W and 0 <= j <= H):
                continue
            edge = i+j*(W+1)
            flag = 1 if horizontal else 2
            if not roads[edge] & flag:
                continue
            center = abs((a-i if horizontal else b-j)-.5)
            deviation = abs(b-j if horizontal else a-i)
            penalty = deviation+center*.52+.26*abs(dy if horizontal else dx)/length
            if penalty > .59:
                continue
            if rank >= 3 and roads[edge] & (flag << 4):
                penalty -= .11
            key = edge+1 if horizontal else -edge-1
            if key not in choices or penalty < choices[key][0]:
                choices[key] = penalty, tag
    result = defaultdict(list)
    for key, (_, tag) in sorted(choices.items()):
        result[tag].append(key)
    return result


def district(name):
    green = np.zeros((H*S, W*S), np.uint8)
    water = np.zeros_like(green)
    uses = np.zeros_like(green)
    coast = np.zeros((H*S*4, W*S*4), np.uint8)
    samples, labels, segments = [], {}, []
    for tag, rank, path in tiles(name):
        if tag == "use":
            fill(uses, path, rank)
            continue
        if tag in ("water", "park"):
            fill(water if tag == "water" else green, path)
            if tag == "water":
                fill(coast, path)
            continue
        for (x, y), (u, v) in zip(path, path[1:]):
            dx, dy = u-x, v-y
            length = math.hypot(dx, dy)
            if not length or min(x, u) >= W or min(y, v) >= H or max(x, u) < 0 or max(y, v) < 0:
                continue
            if tag not in ("road", "bridge"):
                segments.append((tag, rank, x, y, dx, dy, length))
                if labels.get(tag, (0,))[0] < length and 1 < x < W-1 and 1 < y < H-1:
                    labels[tag] = (length, rank, (x+u)*.5, (y+v)*.5, math.atan2(dy, dx))
                continue
            steps = max(1, math.ceil(length*8))
            for n in range(steps):
                a = x+dx*(n+.5)/steps
                b = y+dy*(n+.5)/steps
                if 0 <= a < W and 0 <= b < H:
                    samples.append((a, b, dx/length, dy/length, rank, length/steps, tag == "bridge"))
    roads = street_graph(samples, water, green, name)
    edges = name_edges(roads, segments)
    # Preserve source names and highway references, even in parts of the
    # map too crowded to draw every label at low zoom.
    names = []
    for tag, (length, rank, x, y, heading) in sorted(labels.items(), key=lambda p: -p[1][0]*p[1][1]):
        if 0 < x < W and 0 < y < H:
            names.append([round(x*40), round(y*40), round(heading, 2), rank, *tag, edges[tag]])
    banks = np.where(water, 255, np.where(green, 104, 0)).astype(np.uint8)
    # Lightweight land-use key. The GPS draws roads separately from live
    # edges, so the map cannot imply a second, conflicting set of roads.
    key = np.array([[32,65,79], [41,75,88], [62,85,94], [57,69,84],
                    [55,77,91], [38,82,75], [38,103,83], [19,105,143], [42,140,170]], np.uint8)
    uses[green != 0] = 6
    # Fourfold supersampling keeps winding banks smooth at street scale.
    # The shipped chart retains its original 900x672 size.
    coverage = coast.reshape(H*S,4,W*S,4).mean((1,3))
    pad = np.pad(coverage, 1, mode="edge")
    interior = np.minimum.reduce([pad[1:-1,:-2], pad[1:-1,2:], pad[:-2,1:-1], pad[2:,1:-1]])
    bank = (coverage-interior)[...,None]
    chart = np.rint(key[uses]*(1-coverage[...,None])+key[7]*interior[...,None]+key[8]*bank).astype(np.uint8)
    rows = []
    for y in range(H):
        row = ""
        for x in range(W):
            area = banks[y*S:y*S+S, x*S:x*S+S]
            wet = np.count_nonzero(area == 255)
            forest = np.count_nonzero(area == 104)
            row += "W" if wet >= S*S*.26 else "P" if forest >= S*S*.45 else "."
        rows.append(row)
    print(name, len(names), "labels,", sum((v & 15).bit_count() for v in roads), "streets,", "".join(rows).count("W"), "water", flush=True)
    return (rows, compressed(roads), compressed(banks.tobytes()),
            compressed(json.dumps(names, ensure_ascii=False, separators=(",", ":")).encode()), compressed(chart.tobytes()))


if __name__ == "__main__":
    lines = ["extends RefCounted", "# Generated by tools/three/commute-roads.py",
             "# "+districts.ATTRIBUTION+" · "+districts.COPYRIGHT,
             "# Derived coordinates available under ODbL 1.0 · "+districts.LICENSE, "const REGIONS:={"]
    with concurrent.futures.ProcessPoolExecutor(3) as pool:
        data = dict(zip(districts.HUBS, pool.map(district, districts.HUBS)))
    for name, (rows, *_) in data.items():
        lines.append('\t"'+name+'":[')
        lines.extend('\t\t"'+row+'",' for row in rows)
        lines.append('\t],')
    lines.append("}")
    lines.append("const SAMPLES:="+str(S))
    for key, idx in [("EDGES", 1), ("BANKS", 2), ("LABELS", 3), ("LAND_USE", 4)]:
        lines.append("const "+key+":={")
        for name, section in data.items():
            raw = json.dumps(section[idx], separators=(",", ":"), ensure_ascii=False)
            lines.append('\t"'+name+'":'+raw+',')
        lines.append("}")
    OUTPUT.write_text("\n".join(lines)+"\n", encoding="utf8", newline="\n")
    subprocess.run(["node", "tools/three/waterfront.mjs"], check=True)

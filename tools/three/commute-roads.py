"""Build the driveable atlas offline from the same OpenFreeMap snapshot as districts.py.

Use the districts.py generator environment and tile cache. Coordinates are in
old 40 m address intervals. Only the frontage endpoints have to stay on that
lattice. Roads between them are chosen by street direction and coverage.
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
                        yield (names if key == "transportation_name" else "road"), RANK[tag], convert(line)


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


def scores(samples):
    # Integrate directional support along each potential road, rather than
    # selecting a single winning heading for a whole block of unrelated streets.
    x, y, u, v, w = np.asarray(samples).T
    score = np.zeros((2, H+1, W+1, 4))
    for k, (a, b) in enumerate([(1, 0), (0, 1), (1, 1), (1, -1)]):
        i = np.floor(x + (a == 0)*.5).astype(int)
        j = np.floor(y + (b == 0)*.5).astype(int)
        dist = abs((x-i)*b-(y-j-int(b < 0))*a)/math.hypot(a, b)
        align = np.maximum(0, (abs(a*u+b*v)/math.hypot(a, b)-.64)/.36)
        mass = align * np.maximum(0, 1-dist*1.7) * w
        np.add.at(score[0, :, :, k], (j, i), mass)
        np.add.at(score[1, :, :, k], (j, i), mass * (w >= 2))
    return score


def street_graph(samples, water, parks):
    mass, main = scores(samples)
    stride = W+1
    # A weighted spanning forest favours continuous stretches of surveyed
    # street. Most junctions are tees. Close loops along the busiest streets.
    edges = []
    graph = [set() for _ in range(stride*(H+1))]
    parent = list(range(len(graph)))
    arterial = set()

    def root(n):
        while parent[n] != n:
            parent[n] = parent[parent[n]]
            n = parent[n]
        return n

    def add(a, b, major):
        graph[a].add(b)
        graph[b].add(a)
        if major:
            arterial.add((min(a, b), max(a, b)))

    def remove(a, b):
        graph[a].remove(b)
        graph[b].remove(a)
        arterial.discard((min(a, b), max(a, b)))

    def covered(field, x, y):
        return field[min(H*S-1, int(y*S)), min(W*S-1, int(x*S))]

    for y in range(H+1):
        for x in range(W+1):
            for k, (dx, dy) in enumerate(((1, 0), (0, 1))):
                if x+dx > W or y+dy > H:
                    continue
                a = x+y*stride
                b = a+dx+dy*stride
                support = mass[y, x, k]
                major = main[y, x, k] > 5.5
                wet = sum(int(covered(water, x+dx*t, y+dy*t)) for t in (.12, .36, .64, .88))
                forest = covered(parks, x+dx*.5, y+dy*.5)
                score = support - wet * (1 if major else 7) - (2 if forest else 0)
                # Proximity to continuation on either side resolves close ties.
                score += sum(min(4, mass[y+s*dy, x+s*dx, k])*.3 for s in (-1, 1)
                             if 0 <= x+s*dx <= W and 0 <= y+s*dy <= H)
                edges.append((-score, a, b, major, support))

    for cost, a, b, major, support in sorted(edges):
        if root(a) != root(b):
            parent[root(b)] = root(a)
        elif not (major or support >= 5) or cost > -3:
            continue
        add(a, b, major)

    # Remove isolated driveways into the sea and insignificant dead ends.
    # Existing addresses add back only the frontage they really use.
    stack = [n for n, links in enumerate(graph) if len(links) == 1]
    while stack:
        n = stack.pop()
        if len(graph[n]) != 1:
            continue
        other = next(iter(graph[n]))
        remove(n, other)
        if len(graph[other]) == 1:
            stack.append(other)

    # Follow angled boulevards where a quiet elbow can be rounded off.
    # Never lay an extra road over a junction, cross two shortcuts, or
    # create a fork below 90 degrees. Every cut replaces *two* old arms.
    bends = []
    for y in range(H):
        for x in range(W):
            for k in (2, 3):
                if mass[y, x, k] > 1.55:
                    bends.append((-mass[y, x, k], x, y, k))
    for _, x, y, k in sorted(bends):
        i = x+y*stride
        a, b, c, d = i, i+stride+1, i+1, i+stride
        if k == 3:
            a, b, c, d = c, d, a, b
        if len(graph[a]) > 3 or len(graph[b]) > 3:
            continue
        for corner, opposite in [(c, d), (d, c)]:
            if graph[corner] != {a, b} or opposite in graph[a] or opposite in graph[b]:
                continue
            # A run of matching angled segments is a single boulevard.
            # Reject only acute forks, including at a previous bend.
            def acute(end, next_node):
                dx, dy = next_node % stride - end % stride, next_node//stride-end//stride
                return any(dx*(n % stride-end % stride) + dy*(n//stride-end//stride) > 0
                           for n in graph[end] if n != corner)
            if acute(a, b) or acute(b, a):
                continue
            remove(a, corner)
            remove(corner, b)
            add(a, b, main[y, x, k] > 4)
            break

    # Bridge one-block gaps within a named main road. Paint uninterrupted
    # survey corridors and avoid gold stripes on single isolated stubs.
    corridors = set()
    for a, links in enumerate(graph):
        for b in links:
            if a >= b:
                continue
            d = b-a
            previous, following = (a-d, a) in arterial, (b, b+d) in arterial
            if (previous and following) or ((previous or following) and (a, b) in arterial):
                corridors.add((a, b))
    codes = bytearray(len(graph))
    for i, links in enumerate(graph):
        if not links:
            continue
        assert 1 < len(links) <= 4
        for j in links:
            if i < j:
                flag = {1: 1, stride: 2, stride+1: 4, stride-1: 8}[j-i]
                codes[i] |= flag
                if (i, j) in corridors:
                    codes[i] |= flag << 4
    return codes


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
            if tag != "road":
                segments.append((tag, rank, x, y, dx, dy, length))
                if labels.get(tag, (0,))[0] < length and 1 < x < W-1 and 1 < y < H-1:
                    labels[tag] = (length, rank, (x+u)*.5, (y+v)*.5, math.atan2(dy, dx))
                continue
            steps = max(1, math.ceil(length*8))
            for n in range(steps):
                a = x+dx*(n+.5)/steps
                b = y+dy*(n+.5)/steps
                if 0 <= a < W and 0 <= b < H:
                    samples.append((a, b, dx/length, dy/length, rank))
    roads = street_graph(samples, water, green)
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

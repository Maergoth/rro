"""Build regional route graphs from the same offline OpenFreeMap tiles as districts.py.

Street geometry and water © OpenStreetMap contributors (ODbL 1.0), © OpenMapTiles.
Use the generator environment described in docs/CITY_STREETS.md.
"""

import argparse
import concurrent.futures
import json
import math
from collections import Counter, defaultdict
from pathlib import Path

import mapbox_vector_tile
import numpy as np
import shapely as geo

import districts

OUTPUT = Path("run/city-elevation/streets")
WIDTH, HEIGHT = 12000, 8960
BOUNDS = geo.box(0, 0, WIDTH, HEIGHT)
RANK = {"minor": 1, "tertiary": 2, "secondary": 3, "primary": 4, "trunk": 5, "motorway": 5}


def polygons(g):
    if g.is_empty:
        return
    if g.geom_type == "Polygon":
        yield g
    elif g.geom_type in ("GeometryCollection", "MultiPolygon"):
        for part in g.geoms:
            yield from polygons(part)


def read_tiles(region):
    x0, z0, scale = districts.frame(region)
    meters = scale * WIDTH / districts.WIDTH
    streets, labels, water = defaultdict(list), [], []
    for tx, tz in districts.tiles(region):
        layers = mapbox_vector_tile.decode(districts.cache_path(tx, tz).read_bytes(),
                                           default_options={"y_coord_down": True})
        x, z = (tx-x0)*meters, (tz-z0)*meters - 20
        clip = BOUNDS.intersection(geo.box(x, z, x+meters, z+meters))
        for key in ("transportation", "transportation_name", "water"):
            if key not in layers:
                continue
            unit = meters / layers[key]["extent"]

            def points(path):
                return [(x+px*unit, z+pz*unit) for px, pz in path]

            for feature in layers[key]["features"]:
                f = feature["geometry"]
                props = feature["properties"]
                kind, coords = f["type"], f["coordinates"]
                if key == "water":
                    if kind.endswith("Polygon"):
                        for rings in coords if kind == "MultiPolygon" else [coords]:
                            p = geo.Polygon(points(rings[0]), [points(r) for r in rings[1:]])
                            if not p.is_valid:
                                p = geo.make_valid(p)
                            water.extend(polygons(p))
                    continue
                rank = RANK.get(props.get("class"))
                if not rank or not kind.endswith("LineString") or props.get("brunnel") == "tunnel":
                    continue
                bridge = int(props.get("brunnel") == "bridge")
                layer = int(props.get("layer", bridge))
                for path in coords if kind == "MultiLineString" else [coords]:
                    if len(path) < 2:
                        continue
                    if key == "transportation_name":
                        name = props.get("name:latin") or props.get("name_en") or props.get("name") or props.get("ref")
                        if name:
                            labels.append((geo.LineString(points(path)), str(name)))
                        continue
                    # Tile buffers overlap by design. Give every street one
                    # owner so a clipped copy can never create a parallel road.
                    g = geo.LineString(points(path)).intersection(clip)
                    if not g.is_empty and g.length > .1:
                        streets[layer].append((g, rank, bridge))
    banks = geo.union_all(water, grid_size=.05).intersection(BOUNDS)
    return streets, labels, banks


def weld(edges):
    # At z13 the vector tile simplifier can leave two versions of the
    # same junction about one metre apart. Preserve coordinates away from
    # these junctions, including bends and the centres of divided roads.
    keys = sorted(edges)
    degree = Counter(p for edge in keys for p in edge)
    tips = {p: (q, edges[edge][1]) for edge in keys
            for p, q in (edge, edge[::-1]) if degree[p] == 1}
    if tips:
        ends = list(tips)
        tree = geo.STRtree(geo.linestrings(keys))
        hits = tree.query(geo.points(ends), predicate="dwithin", distance=1.8)
        joins = {}
        for i, k in zip(*hits):
            p = ends[i]
            edge = keys[k]
            q, bridge = tips[p]
            if p in edge or q in edge:
                continue
            # A bridge may continue across a tile cut (notably the
            # Mississippi). Join aligned endpoints, never the road below.
            if bridge or edges[edge][1]:
                near, far = sorted(edge, key=lambda v: math.dist(p, v))
                if math.dist(near, p) > 1.8 or degree[near] != 1:
                    continue
                dot = (p[0]-q[0])*(far[0]-near[0]) + (p[1]-q[1])*(far[1]-near[1])
                if dot < .8*math.dist(q, p)*math.dist(near, far):
                    continue
            dist = geo.distance(geo.Point(p), tree.geometries[k])
            joins[p] = min(joins.get(p, (math.inf, None)), (dist, edge))
        splits = defaultdict(list)
        for p, (_, edge) in joins.items():
            splits[edge].append(p)
        for (a, b), pts in splits.items():
            props = edges.pop((a, b))
            for p in sorted(pts, key=lambda pt: math.dist(a, pt)) + [b]:
                key = tuple(sorted((a, p)))
                edges[key] = max(edges.get(key, (0, 0)), props)
                a = p

    # Collapse sub-2 m links towards the most connected endpoint. This
    # removes tiny spurs where a simplified T extended over the main line.
    while any(math.dist(a, b) < 2 for a, b in edges):
        edges = collapse(edges)
    return edges


def collapse(edges):
    leader = {}

    def anchor(p):
        while p in leader:
            p = leader[p]
        return p

    degree = Counter(p for edge in edges for p in edge)
    for a, b in sorted(edges):
        if math.dist(a, b) < 2:
            a, b = sorted((anchor(a), anchor(b)), key=lambda p: (-degree[p], p))
            if a != b:
                leader[b] = a
    output = {}
    for (a, b), props in edges.items():
        a, b = sorted((anchor(a), anchor(b)))
        if a != b:
            output[a, b] = max(output.get((a, b), (0, 0)), props)
    return output


def graph(streets):
    # Node the original linework within each layer. Overpasses can share
    # XY coordinates without introducing a turn onto the street below.
    edges = {}
    for layer in sorted(streets):
        records = streets[layer]
        lines = [rec[0] for rec in records]
        merged = geo.union_all(lines, grid_size=.1)
        xy, index = geo.get_coordinates(geo.get_parts(merged), return_index=True)
        seg = np.flatnonzero(index[1:] == index[:-1])
        valid = np.linalg.norm(xy[seg+1]-xy[seg], axis=1) > .09
        seg = seg[valid]
        nearest = geo.STRtree(lines).nearest(geo.points((xy[seg]+xy[seg+1])/2))
        pts = np.round(xy, 1).tolist()
        for i, j in zip(seg, nearest):
            a, b = sorted((tuple(pts[i]), tuple(pts[i+1])))
            pair = a, b
            edges[pair] = max(records[j][1:], edges.get(pair, (0, 0)))
    edges = weld(edges)
    links = defaultdict(set)
    for a, b in edges:
        links[a].add(b)
        links[b].add(a)
    best = set()
    for point in links:
        if not links[point]:
            continue
        seen = {point}
        queue = [point]
        for p in queue:
            for q in links[p]:
                if q not in seen:
                    seen.add(q)
                    queue.append(q)
            links[p].clear()
        if len(seen) > len(best):
            best = seen
    nodes = sorted(best)
    ids = {p: i for i, p in enumerate(nodes)}
    connected = [[ids[a], ids[b], *edges[a, b], 0] for a, b in sorted(edges) if a in best]
    assert connected and len(connected) >= len(nodes)-1
    return nodes, connected


def annotate(nodes, edges, labels, water):
    names = {"": 0}
    segs = np.array(nodes)[np.array(edges)[:, :2]]
    centers = segs.mean(axis=1)
    # Only trust road labels which coincide with the centreline along
    # several metres. This avoids borrowing the crossing street's name.
    if labels:
        tree = geo.STRtree([path for path, _ in labels])
        near = tree.nearest(geo.points(centers))
        dx = segs[:, 1] - segs[:, 0]
        offset = dx * np.minimum(.45, 12/np.linalg.norm(dx, axis=1))[:, None]
        dist = np.maximum(geo.distance(tree.geometries[near], geo.points(centers-offset)),
                          geo.distance(tree.geometries[near], geo.points(centers+offset)))
        for i in np.flatnonzero(dist <= 3):
            name = labels[near[i]][1]
            edges[i][4] = names.setdefault(name, len(names))
    geo.prepare(water)
    for i in np.flatnonzero(geo.intersects(water, geo.linestrings(segs))):
        edges[i][3] = 1
    return list(names)


def validate(region, streets, water, data):
    """Check connectivity and compare linework and shore rings to source geometry."""
    nodes = np.array(data["nodes"])
    edges = np.array(data["edges"])
    assert np.all((nodes >= 0) & (nodes <= (WIDTH, HEIGHT)))
    assert np.all((edges[:, 2] >= 1) & (edges[:, 2] <= 5))
    assert np.all((edges[:, 3] == 0) | (edges[:, 3] == 1))
    assert np.all((edges[:, 4] >= 0) & (edges[:, 4] < len(data["names"])))
    neighbors = [[] for _ in nodes]
    for a, b, *_ in data["edges"]:
        assert 0 <= a < b < len(nodes) and b not in neighbors[a]
        neighbors[a].append(b)
        neighbors[b].append(a)
    visited = {0}
    queue = [0]
    for a in queue:
        for b in neighbors[a]:
            if b not in visited:
                visited.add(b)
                queue.append(b)
    assert len(visited) == len(nodes), f"{region} has disconnected streets"

    original = [line for rows in streets.values() for line, _, _ in rows]
    segs = nodes[edges[:, :2]]
    lengths = np.linalg.norm(segs[:, 0]-segs[:, 1], axis=1)
    assert lengths.min() >= 2-1e-6
    coverage = lengths.sum()/geo.length(original).sum()
    # In Vancouver the northern shore's connecting road leaves the crop.
    # Elsewhere missing even one bridge can strand a large neighborhood.
    minimum = .89 if region == "ca-british-columbia" else .96
    assert minimum < coverage < 1.01, f"{region} street coverage {coverage:.2%}"
    midpoints = geo.points(segs.mean(axis=1))
    tree = geo.STRtree(original)
    errors = geo.distance(midpoints, tree.geometries[tree.nearest(midpoints)])
    assert np.quantile(errors, .99) < 1.5, f"{region} street drift"
    on_water = geo.intersects(water, geo.linestrings(segs))
    assert np.all(edges[on_water, 3] == 1), f"{region} missing bridge"
    shores = [geo.Polygon(p[0], p[1:]) for p in data["water"]]
    assert all(poly.is_valid for poly in shores)
    difference = geo.symmetric_difference(water, geo.union_all(shores)).area
    assert difference < .1*water.length, f"{region} changed shoreline"


def bake(region):
    streets, labels, water = read_tiles(region)
    nodes, edges = graph(streets)
    names = annotate(nodes, edges, labels, water)
    shores = []
    for poly in polygons(geo.set_precision(water, .1)):
        if poly.area < 1:
            continue
        rings = [np.round(geo.get_coordinates(ring), 1).tolist() for ring in geo.get_rings(poly)]
        shores.append(rings)
    data = {"nodes": nodes, "edges": edges, "names": names, "water": shores}
    validate(region, streets, water, data)
    return json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n"


def make(job):
    region, check = job
    path = OUTPUT / (region+".json")
    blob = bake(region)
    if check:
        assert path.read_bytes() == blob.encode("utf8"), f"Stale {path}"
    else:
        path.parent.mkdir(parents=True, exist_ok=True)
        temp = path.with_suffix(".tmp")
        temp.write_bytes(blob.encode("utf8"))
        temp.replace(path)
    data = json.loads(blob)
    length = sum(math.dist(data["nodes"][a], data["nodes"][b]) for a, b, *_ in data["edges"])
    return (region, "nodes", len(data["nodes"]), "edges", len(data["edges"]),
            "names", len(data["names"]), "km", round(length/1000), "water",
            len(data["water"]), sum(len(r) for poly in data["water"] for r in poly))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("regions", nargs="*")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--jobs", type=int, default=4)
    args = parser.parse_args()
    regions = args.regions or sorted(districts.HUBS)
    for region in regions:
        if region not in districts.HUBS:
            parser.error(f"Unknown region {region}")
    with concurrent.futures.ProcessPoolExecutor(args.jobs) as workers:
        for result in workers.map(make, [(r, args.check) for r in regions]):
            print(*result, flush=True)

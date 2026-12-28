"""Fit buildable parcels to surveyed streets without cutting a path through a deed.
Run via city-parcels.mjs after city-streets.py. All distances are metres.
"""
import json
import sys
from collections import defaultdict
from heapq import heappop, heappush
from math import dist, floor
from pathlib import Path

import numpy as np
import shapely as geo
from shapely.geometry import LineString, Polygon

W, H = 12000, 8960
source = json.load(sys.stdin)
region = source["region"]
directory = Path(sys.argv[1])
network = json.loads(Path("run/city-elevation/streets", region+".json").read_bytes())
nodes, edges, names = (network[key] for key in ("nodes", "edges", "names"))
lines = geo.linestrings(np.array(nodes)[np.array(edges)[:, :2]])
roads = geo.STRtree(lines)
polys = [Polygon(p[0], p[1:]) for p in network["water"]]
water = geo.STRtree(polys)
terrain = source["terrain"]
samples = terrain["junctionCm"]
rng = np.random.default_rng(479)
density = source["density"]


def height(x, z):
    x, z = min(W, max(0, x))/160, min(H, max(0, z))/160
    i, j = min(74, floor(x)), min(55, floor(z))
    k = i+76*j

    def mix(a, b, u):
        return a+(b-a)*u*u*(3-2*u)

    return round(mix(mix(samples[k], samples[k+1], x-i),
                     mix(samples[k+76], samples[k+77], x-i), z-j))


def clear(x, z, w, d):
    rects = geo.box(x, z, x+w, z+d)
    ok = (x >= 2) & (z >= 2) & (x+w <= W-2) & (z+d <= H-2)
    # Boundary edges and even tiny islands matter. A test at the centre of
    # a block alone would put the opposite corner of a house in the river.
    ix = np.flatnonzero(ok)
    ok[ix[roads.query(rects[ix], predicate="dwithin", distance=10.2)[0]]] = False
    ix = np.flatnonzero(ok)
    ok[ix[water.query(rects[ix], predicate="intersects")[0]]] = False
    return np.flatnonzero(ok)


occupied = defaultdict(list)


def reserve(x, z, w, d):
    bins = [(i, j) for i in range(floor((x-1)/64), floor((x+w+1)/64)+1)
            for j in range(floor((z-1)/64), floor((z+d+1)/64)+1)]
    for key in bins:
        for a, b, c, e in occupied[key]:
            if x < c+1 and a < x+w+1 and z < e+1 and b < z+d+1:
                return False
    for key in bins:
        occupied[key].append((x, z, x+w, z+d))
    return True


def link(a, b, name):
    if a != b:
        edges.append([a, b, 1, 0, name])


def vertex(p):
    nodes.append(p)
    return len(nodes)-1


def journey(start, end):
    graph = defaultdict(list)
    for a, b, *_ in edges:
        length = dist(nodes[a], nodes[b])
        graph[a].append((b, length))
        graph[b].append((a, length))
    best, parent, queue = {start: 0}, {}, [(0, start)]
    while queue:
        score, i = heappop(queue)
        if i == end:
            route = [nodes[i]]
            while i != start:
                i = parent[i]
                route.append(nodes[i])
            return route[::-1]
        if score > best[i]:
            continue
        for j, length in graph[i]:
            if score+length < best.get(j, float("inf")):
                best[j] = score+length
                parent[j] = i
                heappush(queue, (best[j], j))
    raise ValueError(f"{region} has a disconnected approach")


def frontage(kind, step, width=None, depth=None, north=False):
    # Dwellings have cardinal façades. For oblique streets, slide the house
    # back just enough for its nearest corner to clear the full sidewalk.
    e = np.array(edges)
    a, b = np.array(nodes)[e[:, 0]], np.array(nodes)[e[:, 1]]
    dx, dz = (b-a).T
    valid = (abs(dx) > .01) & (abs(dz) <= abs(dx)*(.28 if kind == "shop" else .98))
    valid &= (e[:, 2] < 5) & (e[:, 3] == 0)
    ix = np.flatnonzero(valid)
    count = np.ceil(abs(dx[ix])/step).astype(int)
    k = np.repeat(ix, count)
    t = (np.arange(len(k)) - np.repeat(np.cumsum(count)-count, count)+.5)/np.repeat(count, count)
    cx, street = (a[k]+(b[k]-a[k])*t[:, None]).T.round(2)
    slope = abs(dz[k]/dx[k])
    options = []
    model_counts = np.array([len(r["models"]) for r in density])
    for side in ([-1] if north else [-1, 1]):
        # Sample land inside the proposed lot, independently on each side.
        # A street can separate walk-ups from a park or low-density homes.
        sample = np.clip((street-side*(11.3*np.hypot(1, slope)+16))//80, 0, 111)
        row = (np.clip(cx//160, 0, 74)*2+(sample//2)*150+sample % 2).astype(int)
        if kind == "home":
            count = model_counts[row]
            width = np.select([count == 10, count == 7, count == 4], [16., 20., 35.], 70.)
            depth = np.select([count == 10, count == 7, count == 4], [26., 32., 42.], 70.)
        x = (cx-width/2).round(2)
        front = (street-side*(11.3*np.hypot(1, slope)+slope*width*.5)).round(2)
        z = front if side == -1 else (front-depth).round(2)
        ix = clear(x, z, width, depth)
        if len(polys) and len(ix):
            # Protect the walk as well as the foundation. In a river bend a
            # dry rectangle can otherwise face a street on the opposite bank.
            pairs = np.stack([np.column_stack([cx[ix], front[ix]]), np.column_stack([cx[ix], street[ix]])], axis=1)
            crosses = water.query(geo.linestrings(pairs), predicate="intersects")[0]
            ix = np.delete(ix, crosses)
        for i in ix:
            options.append((float(x[i]), float(z[i]), float(width[i] if kind == "home" else width),
                            float(depth[i] if kind == "home" else depth), side, float(cx[i]), float(street[i]),
                            int(k[i]), int(row[i])))
    rng.shuffle(options)
    return options


def plot(p):
    x, z, w, d, side, cx, street, k, row = p
    return dict(x=x, z=z, width=w, depth=d, padCm=height(cx, z+min(8, d/2) if side<0 else z+d-min(8, d/2)),
                entrance=[cx, street], facing=side, streetName=edges[k][4])


def connection(p):
    # A forecourt needs a real way out in front of the bay. Rectangles
    # stand back from a bend, so the projection need not be due north.
    point = geo.Point(p)
    k = int(roads.nearest(point))
    line = lines[k]
    q = line.interpolate(line.project(point))
    if edges[k][3] or edges[k][2] == 5 or q.distance(point) > 38:
        return None
    if len(water.query(LineString([point, q]), predicate="intersects")):
        return None
    return [round(q.x, 3), round(q.y, 3)]


def attach(p):
    k = int(roads.nearest(geo.Point(p)))
    a, b, *attributes = edges[k]
    for j in (a, b):
        if dist(nodes[j], p) < 2:
            return j
    j = vertex(p)
    edges[k] = [a, j, *attributes]
    edges.append([j, b, *attributes])
    return j


pads, facilities, venues, ordinary, estates = [], [], [], [], []
# Try real openings in the interior first. The drive occupies the last
# twelve metres to the nearest mapped road. Reject cliffs and wetlands.
for j, (cx, street) in enumerate(nodes):
    if len(estates) == 6:
        break
    if not (270 < cx < W-270) or j%3 or nodes[j][1] in (0, H):
        continue
    for facing in (-1, 1):
        x, z = cx-250, street-facing*262-250
        if not (10 < z < H-510):
            continue
        bounds = geo.box(x, z, x+500, z+500)
        if len(roads.query(bounds, predicate="dwithin", distance=10.2)) or len(water.query(bounds, predicate="intersects")):
            continue
        if len(water.query(geo.LineString([[cx, street], [cx, street-facing*12]]), predicate="intersects")):
            continue
        level = height(cx, street)
        if max(abs(height(x+u, z+v)-level) for u in (0, 250, 500) for v in (0, 250, 500)) > 300:
            continue
        if reserve(x, z, 500, 500):
            estates.append((dict(x=round(x, 2), z=round(z, 2), width=500, depth=500, padCm=level,
                                 entrance=[cx, street]), j))
            break
# Space for the physical room, its offsets from the door, six parking bays
# and the public path. Try generous reservations before compact ones.
for w, d in [(90, 46), (78, 40), (72, 36)]:
    for p in frontage("shop", 24, w, d):
        cell = len(venues)
        if cell == len(source["lots"]):
            break
        x, z, _, _, side, cx, street, k, _ = p
        front = z+2 if side == -1 else z+d-2
        # The entrance is near the left end when viewed from the street.
        # On south-facing sites the long wing extends toward the car park.
        # Keep even the 34-metre flagship clear of the court on that side.
        walk = 40 if side > 0 else 34
        path = [[round(cx-24, 2), round(front, 2)], [round(cx-24+walk, 2), round(front, 2)]]
        driveway = connection(path[0])
        if not driveway or (driveway[1]-front)*side < 10 or not reserve(*p[:4]):
            continue
        pad = plot(p)
        pads.append(pad)
        access = dict(entrance=pad["entrance"], driveway=driveway, path=path, doorNormal=[0, side],
                      parkingNormal=[0, side], front="main", walkM=walk, padCm=pad["padCm"])
        venue = dict(cell=cell, lot=source["lots"][cell], park="court-"+str(cell))
        venues.append(dict(venue=venue, access=access))
    if len(venues) == len(source["lots"]):
        break
assert len(venues) == len(source["lots"]), (region, "business capacity", len(venues))
walks = [dict(**venues[i]["venue"], access=venues[i]["access"]) for i in source["cells"]]

for p in frontage("shop", 18, 54, 36, north=True):
    if len(facilities) == sum(source["counts"]):
        break
    if connection([p[5], p[1]]) and reserve(*p[:4]):
        pad = plot(p)
        pads.append(pad)
        facilities.append(dict(x=p[5], z=round(p[1]+7, 2), level=pad["padCm"]/100, entrance=pad["entrance"]))
assert len(facilities) == sum(source["counts"]), (region, "service capacity")
for p in frontage("home", 10):
    if not reserve(*p[:4]):
        continue
    x, z, w, d, side, cx, street, k, row = p
    models = density[row]["models"]
    model = models[min(len(models)-1, int(cx % 160/160*len(models)))]
    road = round((z if side < 0 else z+d)+side*10, 2)
    ordinary.append(dict(**plot(p), id=f"{region}/home/{len(ordinary)}/{int(side>0)}",
                         model=model, road=road))
assert 50 < len(ordinary) < 85000, (region, len(ordinary))
# Pick a starter apartment near an operating restaurant, on the same side
# of its street when possible. Use an actual street vertex for the drive.
starter, arrival = min(((min((dist(p["entrance"], v["access"]["entrance"]), i)
                             for i, p in enumerate(ordinary) if p["width"] >= 16), v)
                        for v in walks), key=lambda pair: pair[0])
unit = ordinary[starter[1]]
unit["model"] = "studio"
start = attach(arrival["access"]["driveway"])
arrival["access"]["driveway"] = nodes[start]


# Beyond the survey, extend dry boundary roads into public lanes. Carry
# water openings out to sea and give each stretch its own real connection.
outlets, belt, tracts = [], [], []
boundary = len(nodes)
for side, length, limit in [("north", W, 0), ("south", W, H), ("west", H, 0), ("east", H, W)]:
    axis = int(side in ("north", "south"))
    sign = 1 if limit else -1

    def at(u, distance):
        p = [u, limit+distance*sign]
        return p if axis else p[::-1]

    border = LineString([at(0, 0), at(length, 0)])
    wet = geo.union_all([border.intersection(polys[i]) for i in water.query(border)])
    ranges = []
    for line in geo.get_parts(wet):
        lo, hi = line.bounds[1-axis], line.bounds[3-axis]
        if hi-lo > .01:
            ranges.append((lo, hi))
            outlets.append(dict(side=side, start=lo, end=hi))
    names.append(side.title()+" Ridge Road")
    name = len(names)-1
    lo = 0
    for hi, end in sorted(ranges)+[(length, length)]:
        a, b = lo+24, hi-24
        lo = max(lo, end)
        if b-a < 200:
            continue
        joins = [(p[1-axis], i) for i, p in enumerate(nodes[:boundary])
                 if p[axis] == limit and a <= p[1-axis] <= b]
        if not joins:
            continue
        # Spacing makes room for a junction taper and keeps the shore path public.
        count = int((b-a)//530)
        if count < 1:
            continue
        stops = [(a+(b-a-530*count)/2+265+i*530) for i in range(count)]
        chain = []
        for t, i in sorted(joins):
            if chain and t-chain[-1][0] < 30:
                continue
            if any(0 < abs(t-s) < 3 for s in stops):
                continue
            j = vertex(at(t, 32))
            link(i, j, name)
            chain.append((t, j))
        if not chain:
            continue
        connections = dict(chain)
        for t in stops:
            gate = at(t, 32)
            if t in connections:
                j = connections[t]
            else:
                j = vertex(gate)
                chain.append((t, j))
            x, z = at(t, 294)
            site = dict(x=x-250, z=z-250, width=500, depth=500, entrance=gate,
                        padCm=height(x, z), use="vacant")
            tracts.append((site, side, j, at(t, 600)))
        chain.sort()
        for (_, i), (_, j) in zip(chain, chain[1:]):
            link(i, j, name)

# Prefer dry land in the surveyed interior for estate lots. Never route
# through a neighbourhood to make one fit. Use fringe sites for the rest.
available = [t for t in tracts if t[1] in ("north", "south")]
assert len(available) >= 6, (region, len(available))
available.sort(key=lambda t: dist(nodes[start], nodes[t[2]]))
chosen = []
while len(chosen)+len(estates) < 6:
    chosen.append(max(available, key=lambda t: min(dist(nodes[t[2]], nodes[u[2]]) for u in chosen))
                  if chosen else available[0])
sites = estates + [(t[0], t[2]) for t in chosen]
sites.sort(key=lambda pair: dist(nodes[start], nodes[pair[1]]))
estate_node = sites[0][1]
pier = min((t for t in tracts if t not in chosen), key=lambda t: dist(nodes[estate_node], nodes[t[2]]))
estates = [dict(site, id=f"{region}/estate/{i}", variant=i%3, use="manor" if i < 3 else "vacant")
           for i, (site, _) in enumerate(sites)]
for site, side, j, beach in tracts:
    if j != pier[2] and all(j != u[2] for u in chosen):
        belt.append(dict(**site, id=f"{region}/belt/{len(belt)}", side=side))
names.append("Shore Walk")
end = vertex(pier[3])
link(pier[2], end, len(names)-1)
route = journey(start, estate_node) + journey(estate_node, end)[1:]
trip = dict(unit=unit, variant=0, estate=estates[0]["id"], shore=belt[0]["id"], route=route, venue=arrival)
project = dict(region=region, terrain=terrain, network=network, pads=pads, facilities=facilities,
               ordinary=ordinary, lots=estates, belt=dict(lots=belt, outlets=outlets, waterBeyondM=640),
               venues=venues, walks=walks, publicSites=[w["park"] for w in walks])
for suffix, data in [(".json", project), (".route", trip)]:
    (directory/(region+suffix)).write_text(json.dumps(data, separators=(",", ":"), ensure_ascii=False), encoding="utf8")
print(region, len(nodes), "vertices,", len(ordinary), "ordinary,", len(belt), "coastal,", len(venues), "commercial")

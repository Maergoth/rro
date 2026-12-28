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


def reserve(x, z, w, d, fixed=False):
    bins = [(i, j) for i in range(floor((x-1)/64), floor((x+w+1)/64)+1)
            for j in range(floor((z-1)/64), floor((z+d+1)/64)+1)]
    if not fixed:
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
            options.append((float(x[i]), float(z[i]), float(width if kind == "shop" else width[i]),
                            float(depth if kind == "shop" else depth[i]), side, float(cx[i]), float(street[i]),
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


# First recover the original issued numbers, including unsold plots. Resize
# only inside that deed, so the same address stays on its original street.
commercial = {key: boxes.copy() for key, boxes in occupied.items()}
variation = np.random.default_rng(712)
for p in frontage("home", 10):
    x, z, w, d, side, cx, street, k, row = p
    models = density[row]["models"]
    model = models[min(len(models)-1, int(cx % 160/160*len(models)))]
    if not reserve(*p[:4]):
        continue
    if w <= 20:
        w, d = (12, 15) if w == 16 else (12.5, 16)
    elif w == 35:
        w, d = 22, 24
    face = z if side < 0 else z+p[3]
    x, z = round(cx-w/2, 2), round(face if side < 0 else face-d, 2)
    lot = plot((x, z, w, d, side, cx, street, k, row))
    if model == "studio":
        if variation.random() < (.38 if w == 12 else .64):
            model = "house"
        else:
            lot["stories"] = int(variation.choice([2, 3, 4], p=[.22, .46, .32]))
    ordinary.append(dict(**lot, id=f"{region}/home/{len(ordinary)}/{int(side>0)}",
                         model=model, road=round(face+side*10, 2)))

# The original survey numbered rural parcels from the restaurant nearest
# a residential address. Keep that reference independent of where the
# player starts. Match attach's two-metre snap without adding a junction.
def estate_anchor():
    def separation(v):
        return min(dist(p["entrance"], v["access"]["entrance"]) for p in ordinary)

    origin = min(walks, key=separation)["access"]["driveway"]
    segment = edges[int(roads.nearest(geo.Point(origin)))]
    return next((nodes[i] for i in segment[:2] if dist(nodes[i], origin) < 2), origin)


reference = estate_anchor()

# Reserve established yards again at their final size. Protect the whole
# approach between each front edge and the public way. A deed that fits in
# the setback of a diagonal would otherwise cut off the next house's walk.
occupied = defaultdict(list, commercial)
for p in ordinary:
    edge = p["road"]-p["facing"]*10
    extent = abs(edge-p["entrance"][1])-5
    x, z, w, d = p["x"], p["z"], p["width"], p["depth"]
    reserve(x, z-(extent if p["facing"] < 0 else 0), w, d+extent, fixed=True)
drives = geo.STRtree(geo.linestrings([[v["access"]["path"][0], v["access"]["driveway"]] for v in venues]))


def infill():
    # Parameterize both orientations along the street. The transverse axis
    # (x on a north-south street) is the sign of the outward door normal.
    e = np.array(edges)
    a, b = np.array(nodes)[e[:, 0]], np.array(nodes)[e[:, 1]]
    dx, dz = (b-a).T
    length = np.maximum(abs(dx), abs(dz))
    valid = (length > .01) & (e[:, 2] < 5) & (e[:, 3] == 0)
    model_counts = np.array([len(r["models"]) for r in density])
    scores = np.array([r["score"] for r in density])
    # Include mixed-use rows with a large clearing at just one end.
    built = np.array([[m != "plot" for m in r["models"]]+[False]*(10-len(r["models"])) for r in density])
    options = []
    for lateral in [False, True]:
        ix = np.flatnonzero(valid & ((abs(dx) < abs(dz)) == lateral))
        count = np.ceil(length[ix]/2.5).astype(int)
        k = np.repeat(ix, count)
        t = (np.arange(len(k))-np.repeat(np.cumsum(count)-count, count)+.5)/np.repeat(count, count)
        ex, ez = (a[k]+(b[k]-a[k])*t[:, None]).T.round(2)
        u, street = (ez, ex) if lateral else (ex, ez)
        slope = abs((dx if lateral else dz)[k])/length[k]
        near = np.zeros(len(k), dtype=bool)
        for business in walks:
            x0, z0 = business["access"]["entrance"]
            near |= (ex-x0)**2+(ez-z0)**2 < 280**2
        for side in (-1, 1):
            v = street-side*(11*np.hypot(1, slope)+10)
            cx, cz = (v, u) if lateral else (u, v)
            sample = np.clip(cz//80, 0, 111)
            row = (np.clip(cx//160, 0, 74)*2+(sample//2)*150+sample % 2).astype(int)
            columns = model_counts[row]
            column = (cx % 160/160*columns).astype(int)
            active = built[row, column] & ((columns >= 4) | (near & (scores[row] > 15)))
            # Repeat the same size along a block, without forcing every
            # house on a single major road to have the same dimensions.
            variant = (k+row+side) % 3
            dense = (columns >= 7) | near
            w = np.where(dense, 12.+.25*variant, 14.+2*variant)
            d = np.where(dense, 14.+variant, 17.+2*variant)
            left = (u-w/2).round(2)
            front = (street-side*(10.65*np.hypot(1, slope)+slope*w*.5)).round(2)
            base = front if side == -1 else (front-d).round(2)
            x, z, width, depth = (base, left, d, w) if lateral else (left, base, w, d)
            ix = np.flatnonzero(active)
            ix = ix[clear(x[ix], z[ix], width[ix], depth[ix])]
            rects = geo.box(x[ix], z[ix], x[ix]+width[ix], z[ix]+depth[ix])
            ix = np.delete(ix, drives.query(rects, predicate="dwithin", distance=1.2)[0])
            if len(polys) and len(ix):
                gx, gz = (front, u) if lateral else (u, front)
                gates = geo.linestrings(np.stack([np.column_stack([gx[ix], gz[ix]]),
                                                  np.column_stack([ex[ix], ez[ix]])], axis=1))
                ix = np.delete(ix, water.query(gates, predicate="intersects")[0])
            for i in ix:
                options.append((not bool(near[i]), int(k[i]), side, float(u[i]), lateral,
                                float(x[i]), float(z[i]), float(width[i]), float(depth[i]),
                                float(ex[i]), float(ez[i]), float(front[i]), bool(dense[i])))
    # Cover commercial streets first, then sweep each remaining road in
    # one direction. Random midpoint packing wastes the ends of rows.
    # Randomize edge order so the regional ID ceiling never cuts off
    # one side of the survey. Dense and commercial rows retain priority.
    priorities = np.random.default_rng(467).permutation(len(edges))
    options.sort(key=lambda p: (p[0], not p[-1], priorities[p[1]], p[2], p[3]))
    for _, k, side, u, lateral, x, z, w, d, ex, ez, front, dense in options:
        if len(ordinary) >= 84999:
            break
        extent = abs(front-(ex if lateral else ez))-5
        extra_x, extra_z = (extent, 0) if lateral else (0, extent)
        if not reserve(x-(extra_x if side < 0 else 0), z-(extra_z if side < 0 else 0), w+extra_x, d+extra_z):
            continue
        level = height(front-side*6, u) if lateral else height(u, front-side*6)
        lot = dict(x=x, z=z, width=w, depth=d, padCm=level, entrance=[ex, ez],
                   facing=side, streetName=edges[k][4], id=f"{region}/home/{len(ordinary)}/{int(side>0)}",
                   model="house", road=round(front+side*10, 2))
        if lateral:
            lot["lateral"] = True
        elif dense and variation.random() < .32:
            lot["model"] = "studio"
            lot["stories"] = int(variation.choice([2, 3, 4], p=[.3, .45, .25]))
        ordinary.append(lot)


infill()
assert 50 < len(ordinary) < 85000, (region, len(ordinary))
# Start on an inhabited street near an operating restaurant. Count nearby
# homes, not the number of units in a single block of apartments.
homes = np.array([p["entrance"] for p in ordinary if p["model"] != "plot"])
starters = []
for v in walks:
    gate = v["access"]["entrance"]
    for i, p in enumerate(ordinary):
        if p["model"] != "studio" or dist(gate, p["entrance"]) > 180:
            continue
        local = ((homes-p["entrance"])**2).sum(axis=1)
        score = 3*np.sum(local < 100**2)+np.sum(local < 250**2)-.15*dist(gate, p["entrance"])
        starters.append((score, i, v))
_, first, arrival = max(starters, key=lambda item: item[0])
unit = ordinary[first]
unit["stories"] = 4
for lot in ordinary:
    if lot["model"] == "house":
        lot["hasGarage"] = not lot.get("lateral") and lot["width"] >= 21.1
        lot["homePlan"] = "terrace" if variation.random() < .36 else "cottage"
        lot["stories"] = 2 if lot["homePlan"] == "terrace" else 1
    lot["setback"] = (4.5 if lot["model"] == "studio" else 11 if lot["width"] == 70 else
                      5 if lot.get("hasGarage") else 2 if min(lot["width"], lot["depth"]) < 14 else 3.5)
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
available.sort(key=lambda t: dist(reference, nodes[t[2]]))
chosen = []
while len(chosen)+len(estates) < 6:
    chosen.append(max(available, key=lambda t: min(dist(nodes[t[2]], nodes[u[2]]) for u in chosen))
                  if chosen else available[0])
sites = estates + [(t[0], t[2]) for t in chosen]
sites.sort(key=lambda pair: dist(reference, nodes[pair[1]]))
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

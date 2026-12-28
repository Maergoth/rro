"""Check the whole atlas offline, including unsold land and future restaurants."""
from pathlib import Path
import json
import sys

import numpy as np
import shapely as geo
from shapely.geometry import Polygon


def check_density(homes, trip, points, links):
    occupied = [p for p in homes if p["model"] != "plot"]
    entrances = np.array([p["entrance"] for p in occupied])
    start = np.array(trip["unit"]["entrance"])
    nearby = np.sum(((entrances-start)**2).sum(axis=1) <= 100**2)
    assert nearby >= 24, (trip["unit"]["id"], "isolated arrival", nearby)
    # Look along each frontage, rather than measuring the distance to
    # the building opposite, whose driveway can share a street point.
    lateral = np.array([p.get("lateral", False) for p in occupied])
    side = np.array([p["facing"] for p in occupied])
    gates = geo.points(entrances)
    i, j = geo.STRtree(gates).query(gates, predicate="dwithin", distance=25)
    dx, dz = abs(entrances[i]-entrances[j]).T
    match = (i != j) & (lateral[i] == lateral[j]) & (side[i] == side[j])
    match &= np.where(lateral[i], dz >= dx, dx >= dz)
    nearest = np.full(len(occupied), np.inf)
    np.minimum.at(nearest, i[match], np.hypot(dx[match], dz[match]))
    # A sparse rural stretch is fine. Failure here means at least half
    # of an entire region's occupied entrances are over 25 m apart.
    median = np.median(nearest)
    assert np.isfinite(median), (trip["unit"]["id"], "sparse streets")
    segments = links[(links[:, 2] < 5) & (links[:, 3] == 0)]
    sides = 2*np.linalg.norm(points[segments[:, 0]]-points[segments[:, 1]], axis=1).sum()
    frontage = sum(p["depth"] if p.get("lateral") else p["width"] for p in occupied)
    print(f'{trip["unit"]["id"].split("/")[0]}: {nearby} within 100 m, '
          f'{median:.1f} m median spacing, {frontage/sides:.0%} occupied frontage')


directory = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("run/city-elevation/proposals")
files = sorted(directory.glob("*.route"))
assert len(files) == 13
total = 0
for file in files:
    project = json.loads(file.with_suffix(".json").read_bytes())
    net = project["network"]
    points = np.array(net["nodes"])
    links = np.array(net["edges"])
    streets = geo.STRtree(geo.linestrings(points[links[:, :2]]))
    water = geo.STRtree([Polygon(p[0], p[1:]) for p in net["water"]])
    lots = project["ordinary"] + project["lots"] + project["belt"]["lots"] + project["pads"]
    x, z, width, depth = np.array([[p["x"], p["z"], p["width"], p["depth"]] for p in lots]).T
    bounds = geo.box(x, z, x+width, z+depth)
    left, right = geo.STRtree(bounds).query(bounds, predicate="intersects")
    assert np.array_equal(left, right), (file, "overlapping lots", left[left != right][:4])
    assert not water.query(bounds, predicate="intersects").size, (file, "wet property")
    assert not streets.query(bounds, predicate="dwithin", distance=10).size, (file, "road through a deed")
    homes = project["ordinary"]
    assert {p["homePlan"] for p in homes if p["model"] == "house"} == {"cottage", "terrace"}
    assert {p["stories"] for p in homes if p["model"] == "studio"} == {2, 3, 4}
    assert all(p["width"] >= 21.1 for p in homes if p.get("hasGarage"))
    assert {p["facing"] for p in homes if p.get("lateral")} == {-1, 1}
    assert all(p["model"] == "house" and not p["hasGarage"] for p in homes if p.get("lateral"))
    assert all(p["setback"] >= 2 and min(p["width"], p["depth"]) >= 12 for p in homes)
    # Front paths may join a public walk. The whole sign and private
    # driveway throat must sit on the deed, clear of every nearby street
    # segment including the rounded ends of junctions and bends.
    front, approaches = [], []
    for p in homes:
        side = p["facing"]
        lateral = p.get("lateral", False)
        cx = -(p["z"]+p["depth"]*.5) if lateral else p["x"]+p["width"]*.5
        inward = 1 if cx % 40 < 20 else -1
        edge = p["road"]-side*10
        sx = cx - 4.2*(side if p["model"] == "studio" else inward)
        sz = edge - 1.3*side
        if lateral:
            front.append(geo.box(sz-.16, -sx-.87, sz+.16, -sx+.87))
        else:
            front.append(geo.box(sx-.87, sz-.16, sx+.87, sz+.16))
        radius = 10.05 if p.get("hasGarage") else 4.2
        street = p["entrance"][0 if lateral else 1]-side*5
        start, end = sorted([edge, street])
        approaches.append(geo.box(start, -cx-radius, end, -cx+radius) if lateral else
                          geo.box(cx-radius, start, cx+radius, end))
        if p.get("hasGarage"):
            dx = cx+inward*8
            assert p["x"] <= dx-2 and dx+2 <= p["x"]+p["width"]
    assert geo.covers(bounds[:len(homes)], front).all(), (file, "sign outside its property")
    assert not streets.query(front, predicate="dwithin", distance=10).size, (file, "sign over sidewalk")
    source, obstacle = geo.STRtree(bounds).query(approaches, predicate="intersects")
    assert np.array_equal(source, obstacle), (file, "blocked walks", source[source != obstacle][:10])
    gates = [p["entrance"] for p in lots] + [v["access"]["driveway"] for v in project["venues"]]
    ids, _ = streets.query(geo.points(gates), predicate="dwithin", distance=.02)
    assert len(np.unique(ids)) == len(gates), (file, "unconnected access")
    # Keep the entire bay-to-road drive off other reservations, including
    # house sites that have yet to be bought or furnished.
    drives = [v["access"] for v in project["venues"]]
    paths = geo.linestrings([[d["path"][0], d["driveway"]] for d in drives])
    assert not water.query(paths, predicate="intersects").size, (file, "wet driveway")
    left, right = geo.STRtree(bounds).query(paths, predicate="dwithin", distance=1.2)
    assert np.all(left + len(lots)-len(project["pads"]) == right), (file, "driveway obstruction")
    assert len(project["lots"]) == 6 and sum(s["use"] == "manor" for s in project["lots"]) == 3
    trip = json.loads(file.read_bytes())
    route = trip["route"]
    check_density(homes, trip, points, links)
    nodes = {tuple(p): i for i, p in enumerate(net["nodes"])}
    pairs = {(a, b) for a, b, *_ in net["edges"]}
    indices = [nodes[tuple(p)] for p in route]
    assert all((a, b) in pairs or (b, a) in pairs for a, b in zip(indices, indices[1:])), file
    total += len(lots)
print(f"Verified {total:,} residential, commercial and service sites across {len(files)} regions.")

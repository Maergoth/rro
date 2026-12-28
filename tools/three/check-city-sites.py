"""Check the whole atlas offline, including unsold land and future restaurants."""
from pathlib import Path
import json

import numpy as np
import shapely as geo
from shapely.geometry import Polygon

directory = Path("run/city-elevation/proposals")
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
    route = json.loads(file.read_bytes())["route"]
    nodes = {tuple(p): i for i, p in enumerate(net["nodes"])}
    pairs = {(a, b) for a, b, *_ in net["edges"]}
    indices = [nodes[tuple(p)] for p in route]
    assert all((a, b) in pairs or (b, a) in pairs for a, b in zip(indices, indices[1:])), file
    total += len(lots)
print(f"Verified {total:,} residential, commercial and service sites across {len(files)} regions.")

"""Plot the street graph, parcel mix and measured headless Portland route.

Run after check-city-map.gd with RRO_ROUTE_PROFILE pointing to the JSON below.
Uses Pillow and the game's bundled typeface. No game window or network access.
"""
import json
import math
from functools import lru_cache
from itertools import accumulate
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[2]
data = root / "run/city-elevation"
region = "us-pacific-northwest"
survey = json.loads((data / f"proposals/{region}.json").read_text())
sample = json.loads((data / "portland-trip.json").read_text())
path = sample["route"]
stops = [min(path, key=lambda p: abs(p[2] - at)) for at in accumulate([0] + sample["legs"])]
ink, paper, muted = "#122e38", "#faf7ee", "#50686c"
route = "#ffbd51"
palette = {"studio": "#cf8670", "house": "#e6c690", "plot": "#90b98c", "manor": "#9575a8"}
S = 2
canvas = Image.new("RGB", (1440*S, 1050*S), paper)
d = ImageDraw.Draw(canvas)


@lru_cache(maxsize=None)
def font(size, weight):
    f = ImageFont.truetype(str(root / "apps/client-godot/assets/atlas/DMSans.ttf"), size*S)
    f.set_variation_by_axes([min(40, size), weight])
    return f


def text(x, y, label, size=16, weight=600, color=ink, anchor="lm"):
    d.text((x*S, y*S), label, font=font(size, weight), fill=color, anchor=anchor)


def line(points, color, width=1):
    d.line([(round(x*S), round(y*S)) for x, y in points], fill=color, width=int(width*S), joint="curve")


def box(x, y, w, h, color, r=0):
    d.rounded_rectangle((x*S, y*S, (x+w)*S, (y+h)*S), radius=r*S, fill=color)


# Use one horizontal scale and one vertical scale in the same units.
# Include the whole manor lot with a little room beyond the approach.
network = survey["network"]
manor = next(p for p in survey["lots"] if p["id"] == sample["stops"][-1][0])
west = min(min(p[0] for p in path), manor["x"]) - 340
east = max(max(p[0] for p in path), manor["x"] + manor["width"]) + 340
north = min(min(p[1] for p in path), manor["z"]) - 340
south = max(max(p[1] for p in path), manor["z"] + manor["depth"]) + 220
scale = min(900/(east-west), 790/(south-north))


def project(x, z):
    return 490 + (x-(west+east)/2)*scale, 515 + (z-(north+south)/2)*scale


green, blue = "#426457", "#4494ad"
belt = survey["belt"]["waterBeyondM"]
box(0, 0, 1440, 1050, blue)
box(*project(-belt, -belt), (12000+2*belt)*scale, (8960+2*belt)*scale, green)
for shape in network["water"]:
    for index, ring in enumerate(shape):
        points = [tuple(round(v*S) for v in project(*p)) for p in ring]
        d.polygon(points, fill=blue if index == 0 else green)
for outlet in survey["belt"]["outlets"]:
    start, end = outlet["start"], outlet["end"]
    side = outlet["side"]
    if side in ("north", "south"):
        x, y = project(start, -belt if side == "north" else 8960)
        box(x, y, (end-start)*scale, belt*scale, blue)
    else:
        x, y = project(-belt if side == "west" else 12000, start)
        box(x, y, belt*scale, (end-start)*scale, blue)
for lot in survey["ordinary"]+survey["lots"]+survey["belt"]["lots"]:
    x, y = project(lot["x"], lot["z"])
    w, h = lot["width"]*scale, lot["depth"]*scale
    if x+w > 40 and x < 940 and y+h > 120 and y < 910:
        use = lot.get("model", "manor" if lot.get("use") == "manor" else "plot")
        box(x, y, w-.4, h-.4, palette[use])
for a, b, rank, bridge, _ in sorted(network["edges"], key=lambda e: (e[3], e[2])):
    points = [project(*network["nodes"][index]) for index in (a, b)]
    if bridge:
        line(points, ink, 4.5)
    line(points, "#e1e2ce" if rank >= 3 or bridge else "#1d4144", 2 if rank >= 3 or bridge else 1.5)
trace = [project(x, z) for x, z, _, _ in path]
line(trace, ink, 10)
line(trace, route, 5)
for index, (x, z, _, _) in enumerate(stops, 1):
    a, b = project(x, z)
    box(a-17, b-17, 34, 34, ink, 17)
    box(a-14, b-14, 28, 28, route, 14)
    text(a, b, str(index), 17, 850, ink, "mm")

box(0, 0, 1440, 120, paper)
box(0, 910, 1440, 140, paper)
box(0, 0, 40, 1050, paper)
box(940, 0, 500, 1050, paper)
text(40, 33, "PACIFIC NORTHWEST    /    PORTLAND, OREGON", 16, 780, muted)
text(38, 78, "From the neighbourhood to the manor", 38, 840)
text(1399, 77, f"{path[-1][2]/1000:.2f} km by road", 24, 760, muted, "rm")
bar = 500*scale
box(914-bar-166, 844, 166+bar, 46, ink, 8)
line([(768-bar, 862), (768-bar, 871), (768, 871), (768, 862)], paper, 2)
text(784, 867, "500 m     N ↑", 17, 740, paper)
text(984, 139, "Along the route", 26, 820)
addresses = {lot["id"]: (101+i, lot["width"]) for i, lot in enumerate(survey["ordinary"])}
types = {"studio": "Walk-up", "house": "House", "plot": "Vacant lot"}
for index, (info, point) in enumerate(zip(sample["stops"], stops)):
    y = 196+85*index
    number = index + 1
    if info[0] in addresses:
        street_number, width = addresses[info[0]]
        title = f"{street_number} {info[2]}"
        descriptor = f"{types[info[1]]} · {width:g} m frontage"
    elif info[0] == "bridge":
        title = info[1] or "Willamette River crossing"
        descriptor = "Bridge deck"
    else:
        title = f"{101 + 2*survey['lots'].index(manor)} Parkland Drive"
        descriptor = "Manor · 500 m frontage"
    box(984, y-14, 32, 32, ink, 16)
    text(1000, y+2, str(number), 16, 850, paper, "mm")
    text(1030, y, title, 19 if len(title) < 34 else 16, 750)
    previous = f"{sample['legs'][index-1]:,.0f} m" if index else "Start"
    text(1030, y+27, descriptor, 16, 580, muted)
    text(1399, y+27, previous, 16, 760, muted, "rm")
    line([(984, y+53), (1399, y+53)], "#d4ddd4")

text(984, 640, "Elevation along the route", 23, 800)
low, high = min(p[3] for p in path), max(p[3] for p in path)
step = 10 if high-low < 32 else 20 if high-low < 72 else 40
base = math.floor(low/step)*step
peak = math.ceil(high/step)*step
to_x = lambda s: 1047+s/path[-1][2]*343
to_y = lambda h: 854-(h-base)/(peak-base)*154
for h in range(base, peak+1, step):
    line([(1047, to_y(h)), (1390, to_y(h))], "#becdc5")
    text(1034, to_y(h), f"{h} m", 14, 640, muted, "rm")
for km in range(0, int(path[-1][2]/1000)+1, max(1, math.ceil(path[-1][2]/5000))):
    text(to_x(km*1000), 885, f"{km} km", 14, 600, muted, "mm")
line([(to_x(s), to_y(h)) for _, _, s, h in path], "#166b65", 3)
for index, (_, _, s, h) in enumerate(stops):
    x, y = to_x(s), to_y(h)
    box(x-5, y-5, 10, 10, ink, 5)
    text(x, y-19, str(index+1), 15, 860, ink, "mm")

for x, name, hue in zip((40, 198, 352, 512, 668, 805), ("Walk-ups", "Houses", "Vacant land", "Manors", "Water", "Route"), [*palette.values(), blue, route]):
    box(x, 936, 17, 17, hue, 3)
    text(x+26, 945, name, 16, 660)
text(40, 987, "Game survey   /   Generated addresses and simplified streets. Heights are relative to the regional datum. North is up.", 15, 600)
text(40, 1015, "Map data © OpenStreetMap contributors · openstreetmap.org/copyright · © OpenMapTiles via OpenFreeMap   /   Elevation derived from Copernicus WorldDEM-90", 14, 500, muted)
canvas.resize((1440, 1050), Image.Resampling.LANCZOS).save(root / "docs/portland-route.png")

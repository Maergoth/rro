"""Compare the playable central surveys at a consistent scale.

Run after city-parcels.mjs. Only the local proposal data and client font are
needed. Each map shows 12 km by 8.96 km before the added countryside.
"""
import json
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
PLANS = ROOT / "run/city-elevation/proposals"
NAMES = {
    "us-gulf-coast": "New Orleans",
    "us-mid-atlantic": "Baltimore", "us-pacific-northwest": "Portland", "ca-british-columbia": "Vancouver",
    "ca-great-lakes": "Toronto", "gb-london": "London", "gb-northwest": "Manchester",
    "fr-idf": "Paris", "fr-provence": "Marseille", "mx-central": "Mexico City",
    "mx-yucatan": "Cancún", "jp-kansai": "Osaka", "jp-kanto": "Tokyo",
}
PAPER, INK, MUTED = "#faf7ee", "#122e38", "#50686c"
LAND, WATER, ROAD, ARTERIAL = "#dce3d2", "#4494ad", "#355457", "#162f38"
COLOURS = {"studio": "#cf8064", "house": "#e7b75f", "plot": "#83b582", "manor": "#9575a8"}
S = 2
W, H = 600, 448
WIDTH, HEIGHT = 1944, 2664
sheet = Image.new("RGB", (WIDTH*S, HEIGHT*S), PAPER)
pen = ImageDraw.Draw(sheet)


@lru_cache(maxsize=None)
def font(size, weight):
    face = ImageFont.truetype(str(ROOT / "apps/client-godot/assets/atlas/DMSans.ttf"), size*S)
    face.set_variation_by_axes([min(40, size), weight])
    return face


def label(x, y, text, size=22, weight=600, colour=INK, anchor="lm"):
    pen.text((x*S, y*S), text, font=font(size, weight), fill=colour, anchor=anchor)


def survey(plan):
    # Render into a separate rectangle so any outlying drives are clipped.
    zoom = 4
    image = Image.new("RGB", (W*zoom, H*zoom), LAND)
    layer = ImageDraw.Draw(image)
    network = plan["network"]

    def point(x, z):
        return round(x*zoom/20), round(z*zoom/20)

    for polygon in network["water"]:
        for i, ring in enumerate(polygon):
            layer.polygon([point(*p) for p in ring], fill=LAND if i else WATER)
    for lot in plan["ordinary"] + plan["lots"]:
        x, z = lot["x"], lot["z"]
        u, v = point(x + lot["width"], z + lot["depth"])
        use = lot.get("model", "manor" if lot.get("use") == "manor" else "plot")
        layer.rectangle((point(x, z), (u-1, v-1)), fill=COLOURS[use])
    nodes = [point(*p) for p in network["nodes"]]
    for i, j, rank, bridge, _ in sorted(network["edges"], key=lambda e: (e[3], e[2])):
        line = (nodes[i], nodes[j])
        width = (0, 2, 3, 4, 5, 6)[rank]
        if bridge:
            layer.line(line, PAPER, width+4)
        layer.line(line, ROAD if rank <= 2 else ARTERIAL, width)
    return image.resize((W*S, H*S), Image.Resampling.LANCZOS)


def main():
    assert set(NAMES) == {file.stem for file in PLANS.glob("*.route")}
    for i, (region, name) in enumerate(NAMES.items()):
        plan = json.loads((PLANS / (region + ".json")).read_text(encoding="utf-8"))
        column, row = (2, 0) if i == 0 else ((i-1) % 3, 1+(i-1)//3)
        x, y = 48+column*624, 64+row*514
        sheet.paste(survey(plan), (x*S, y*S))
        label(x, y-27, name, 28, 800)
        label(x+W, y-25, f'{len(plan["ordinary"]):,} lots', 20, 600, MUTED, "rm")

    label(48, 48, "RUSH & REVENUE ONLINE    /    REGIONAL ATLAS", 22, 800, MUTED)
    label(44, 128, "Where the streets lead", 78, 800)
    label(48, 215, "Thirteen regions at the same scale, each 12 km wide. The roads and water", 29)
    label(48, 257, "follow the map. Local land use guides the size and mix of game properties.", 29)
    for i, (colour, caption) in enumerate([(ROAD, "Streets"), (WATER, "Water"), (LAND, "Other land"),
                                           (COLOURS["studio"], "Walk-ups"), (COLOURS["house"], "Houses"),
                                           (COLOURS["plot"], "Vacant lots"), (COLOURS["manor"], "Manors")]):
        x = 48 + 168*i
        pen.rounded_rectangle((x*S, 327*S, (x+24)*S, 351*S), 4*S, colour)
        label(x+34, 339, caption, 22)
    pen.line([(49*S, 425*S), (49*S, 436*S), (249*S, 436*S), (249*S, 425*S)], INK, 3*S)
    label(272, 430, "4 km", 22, 700)
    label(440, 430, "North is up. The outer 640 m of game land lies beyond each frame.", 22, 600, MUTED)
    label(48, 2616, "Map data © OpenStreetMap contributors · openstreetmap.org/copyright · © OpenMapTiles via OpenFreeMap", 20, 600, MUTED)
    label(WIDTH-48, 2616, "Counts exclude 500 m estates and business lots.", 20, 600, MUTED, "rm")
    result = sheet.resize((WIDTH, HEIGHT), Image.Resampling.LANCZOS)
    result.quantize(colors=256, dither=Image.Dither.NONE).save(ROOT / "docs/regional-atlas.png", optimize=True)


if __name__ == "__main__":
    main()

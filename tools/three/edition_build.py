"""Limited-edition models. Same metre space, modifiers and bind matrices as the base garments."""
import bpy,json
from pathlib import Path
from math import cos,sin,pi
from mathutils import Vector as V,Matrix
import studies as g
from edition_accessories import accessory
from edition_footwear import shoes
from edition_shirts import shirt
from edition_tools import tool

# Lacquer, secondary enamel, highlight, hardware. The stone is consistent across grades.
palettes={
 "rush_hour":"12264a f36127 fff4ce ffb236",
 "carbon_copy":"20223c 70c4ff d7f5ff a0b2cf",
 "the_regular":"aa154e ff7191 fff0cb ffa257",
 "nightcap":"29133f 975bdb a9ffee f9bd69",
 "aurora":"0d244e 2de2ac eef8ff d081f2",
 "high_tide":"044c8b 11daca dbffed 7cadf9",
 "tasting_flight":"6d102b d14139 ffe5b4 f5b245",
 "on_the_line":"20202c ef3320 fff0a6 f89c24",
 "gilt_welcome":"093d38 00b376 fff7b2 ffd04a",
 "clover":"044938 3adb67 f6ffd5 fcd141",
 "founder":"412132 9e3916 fff1ce ffba45",
 "orbit":"171a52 9065f9 b8faff fed651",
 "turbine":"0a325e 18caeb effbff c4e6ee",
 "penny":"5a1f19 be5126 f6dd9c f09338",
 "streak":"32182b f03312 fff762 ff9625",
 "cloud":"d6edff 5184e3 ffffff ffc553"}
legend=dict(zip(["manager","owner","server","dishwasher","chef","cook","host-busser","bartender"],
                ["clover","founder","orbit","turbine","penny","streak","cloud","aurora"]))
slots={"owner-tasting-notebook":"shirt","manager-morale-candy-tin":"charm",
       "compression-service-shoes":"shoes","economy-nonslip-shoes":"shoes"}

def get_palette(theme):
    keys=tuple("ed_"+theme+"_"+n for n in ["base","enamel","light","metal","stone"])
    g.paint.update(dict(zip(keys,palettes[theme].split()+["ff690b" if theme in legend.values() else "ac47ff"])))
    return keys

def build(part,sleeve_strip,chest,upper,role=None):
    rows=json.loads(Path("packages/game-data/core/role-equipment.json").read_text(encoding="utf-8"))["shiftRewards"]
    g.paint.update(ed_ink="191526",ed_white="fffaf3")
    editions={}
    titles={row["setId"]:row["setName"] for row in rows if row.get("setName")}
    for row in rows:
        if role and row["roleId"]!=role:continue
        key="ed_"+row["id"].replace("-","_")
        theme=row["setId"].replace("-","_") if row.get("setId") else legend[row["roleId"]]
        slot="tool" if row.get("restaurantOnly") else slots[row["artId"]]
        if slot=="shirt":key="ed_shirt_"+theme
        p=get_palette(theme)
        editions[row["id"]]={"model":key,"slot":slot,"theme":theme,"title":row["name"],"set":titles[row["setId"]] if row.get("setId") else ""}
        if slot=="shoes":
            for s in [-1,1]:
                g.begin(key)
                shoes(theme,s,p)
                part(key,"Foot_L" if s>0 else "Foot_R")
            continue
        if slot=="shirt":
            shirt(theme,p,part,(chest,upper,sleeve_strip),key)
        g.begin(key)
        # The pen is part of the shirt. The tool stays holstered across from
        # the enamel emblem, leaving both hands free to work on a station.
        center,turn,tilt,bone={
            "tool":((-.119,.151,.962),.53,.06,"Pelvis"),
            "shirt":((.069,.134,1.263),-.33,.14,"Spine"),
            "charm":((.111,.116,.997),-.62,0,"Pelvis")
        }[slot]
        rot=Matrix.Rotation(turn,3,'Z')@Matrix.Rotation(tilt,3,'Y')
        g.transform=lambda v:V(center)+rot@v
        if slot=="tool":
            tool(theme,p)
            g.box(0,-.036,.044,.029,.045,.032,p[0])
        elif slot=="shirt":
            accessory(theme,"pen",p)
        elif slot=="charm":
            accessory(theme,slot,p)
            g.box(0,-.016,.041,.032,.028,.040,p[0])
            g.box(0,-.015,.055,.037,.027,.008,p[3])
        g.transform=g.identity
        part(key,bone)
    # A club armband is a visual reward. Two different pairs can display two
    # different colors. Completing one entire set gives it a matching second cuff.
    for theme in palettes:
        if theme in legend.values():continue
        if role and not any(item["theme"]==theme for item in editions.values()):continue
        p=get_palette(theme)
        for s,side in [(1,"l"),(-1,"r")]:
            key="band_"+theme+"_"+side
            g.begin(key)
            sleeve_strip(s,[(.351,.067),(.36,.075),(.39,.078),(.59,.079),(.605,.071)],p[0])
            for t,c,h in [(.365,p[3],.018),(.407,p[1],.115),(.552,p[4],.016),(.569,p[3],.018)]:
                sleeve_strip(s,[(t,.0795),(t+h,.0795)],c)
            # Faceted enamel pin on the outer arm.
            axis=V((s*.099,.045 if s<0 else -.02,-.306))
            mid=V((s*.168,.002,1.395))+axis*.47
            up=-axis.normalized()
            face=V((s*.77,.64,0))
            face=(face-face.dot(up)*up).normalized()
            rot=Matrix((face.cross(up),face,up)).transposed()
            g.transform=lambda v:mid+rot@v
            for i,(r,c) in enumerate([(.037,p[0]),(.031,p[3]),(.022,p[4])]):
                g.orb(0,.079+.004*i,0,r,.007,r, c, 8, False)
            g.orb(-.005,.093,.009,.006,.002,.005,p[2],6)
            g.transform=g.identity
            part(key,"UpperArm_"+side.upper())
    assert len(editions)==(5 if role else 40)
    return editions

def arrange(editions,modules):
    # The gallery instances share mesh data with the rigged originals. The
    # original hidden collections can be toggled individually for fitting.
    display=bpy.data.collections.new("Display • one column per collection")
    g.scene.collection.children.link(display)
    for n,theme in enumerate(palettes):
        group=bpy.data.collections.new(theme.replace("_"," ").title())
        display.children.link(group)
        for item in editions.values():
            if item["theme"]!=theme:continue
            for source,bone in modules[item["model"]]:
                obj=bpy.data.objects.new(item["title"]+" • "+(bone if isinstance(bone,str) else "Torso"),source.data)
                group.objects.link(obj)
                obj["Module"]=item["model"]
                x=(n%8-3.5)*.56
                # Transform around the item centre without baking a second mesh.
                center=sum([V(p) for p in obj.bound_box],V())/8
                slot=item["slot"]
                dx,z,angle,scale={"shirt":(0,1.055,.15,.77),"tool":(-.09,.665,.53,1.40),
                        "charm":(.115,.656,-.62,1.74),"shoes":(0,.293,.40,1.12)}[slot]
                if slot=="shirt":center=V((0,0,1.278))
                if slot=="shoes":
                    center=V((0,0,.075))
                    if n>=8:z=-.21;scale=1.35
                obj.matrix_world=Matrix.Translation((x+dx,0,z))@Matrix.Rotation(angle,4,"Z")@Matrix.Scale(scale,4)@Matrix.Translation(-center)
    for collection in g.coll.children:collection.hide_viewport=collection.hide_render=True
    for area in [a for s in bpy.data.screens for a in s.areas if a.type=="VIEW_3D"]:
        view=area.spaces.active.region_3d
        view.view_rotation=V((0,8,-3.1)).to_track_quat("-Z","Y")
        view.view_location=(0,0,.45)
        view.view_distance=3.25
    g.scene.name="Limited editions"
    g.scene["Gallery"]="Eight coordinated sets above, eight standalone Legendary pairs below. The preview meshes share data with the rigged source."

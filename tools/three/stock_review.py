"""Render isolated, static contact sheets from the editable supplier source in background Blender.

blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/three/stock_review.py -- O003 O010
"""
import bpy, sys
from mathutils import Vector
from pathlib import Path

assert bpy.app.background and "--" in sys.argv
codes=sys.argv[sys.argv.index("--")+1:]
assert codes and all(len(c)==4 and c[0]=="O" and c[1:].isdigit() for c in codes)
out=Path("run/repo-verify/stock/sheets").resolve()
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=str(Path("artwork/source/RRO-Operations.blend").resolve()),load_ui=False,use_scripts=False)
scene=bpy.context.scene
groups={coll.name[:4]:coll for coll in scene.collection.children}
for coll in groups.values():
    coll.hide_render=True
    coll.hide_viewport=True
scene.render.engine="BLENDER_WORKBENCH"
scene.display.render_aa="8"
scene.render.resolution_x=1080
scene.render.resolution_y=600
scene.render.resolution_percentage=100
scene.view_settings.view_transform="Standard"
scene.world=bpy.data.worlds.new("Supply book")
scene.world.color=(.880,.847,.784)
shade=scene.display.shading
shade.light="STUDIO"
shade.studio_light="paint.sl"
shade.color_type="VERTEX"
shade.show_cavity=True
shade.cavity_type="WORLD"
shade.cavity_ridge_factor=1.05
shade.cavity_valley_factor=1.45
shade.show_object_outline=True
shade.object_outline_color=(.05,.066,.095)
shade.background_type="WORLD"
scene.render.image_settings.file_format="WEBP"
scene.render.image_settings.quality=95
cam=bpy.data.objects.new("Review",bpy.data.cameras.new("Review"))
scene.collection.objects.link(cam)
scene.camera=cam
cam.data.type="ORTHO"
cam.data.ortho_scale=4.5
for code in codes:
    coll=groups[code]
    coll.hide_render=coll.hide_viewport=False
    # Inspect the working side of the food truck. Keep the two cuts stacked
    # under their own tier, as in the in-game supplier catalogue.
    cam.location=(8,-14,6.5 if int(code[1:])<=10 else 8)
    cam.rotation_euler=(-cam.location).to_track_quat("-Z","Y").to_euler()
    rot=cam.rotation_euler.to_matrix()
    views=[[] for i in range(6)]
    for ob in coll.objects:
        idx=int(ob.name.split("_")[1][1:])
        views[idx].append(ob)
    # Original offsets are in world space. Remove them by framing the actual
    # projected vertices of each assembly, preserving all relative pivots.
    scale=1e5
    for view in views:
        points=[rot.transposed()@(v.co+ob.location) for ob in view for v in ob.data.vertices]
        lo=Vector(tuple(min(p[i] for p in points) for i in range(3)))
        hi=Vector(tuple(max(p[i] for p in points) for i in range(3)))
        center=(lo+hi)*.5
        span=hi-lo
        for ob in view:ob.location-=rot@center
        scale=min(scale,1.31/span.x,1.08/span.y)
    for i,view in enumerate(views):
        origin=rot@Vector(((i//2-1)*1.5,(.5-i%2)*1.25,0))
        for ob in view:
            ob.location=ob.location*scale+origin
            ob.scale*=scale
    scene.render.filepath=str(out/(code+".webp"))
    bpy.ops.render.render(write_still=True)
    coll.hide_render=coll.hide_viewport=True

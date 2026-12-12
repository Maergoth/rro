"""Build the Godot-ready library and the editable Blender file in a clean background process."""
import bpy, sys, json, time, math, hashlib, struct, os
from pathlib import Path
if not bpy.app.background or bpy.data.filepath:
    raise RuntimeError("Use --background --factory-startup without opening a project.")
sys.path.insert(0,str(Path(__file__).parent.resolve()))
from geometry import make_mesh,DATA
from rig import create_armature,animate,REACH,CLIPS
import numpy as np
from mathutils import Vector,Matrix
ROOT=Path("artwork/3d").resolve()
args=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
out=ROOT/"models"
out.mkdir(exist_ok=True,parents=True)
(out/".gdignore").touch()
data=json.loads((DATA/"shapes.json").read_text(encoding="utf8"))
models=data.pop("models")
data["hipBackMetres"]=REACH*.5
data["fps"]=24
bpy.ops.wm.read_factory_settings(use_empty=True)
stage=bpy.context.scene
stage.name="01   •   Service rehearsal"
stage.render.fps=24
stage.render.fps_base=1
stage.frame_start=0
stage.frame_end=168
library=bpy.data.scenes.new("02   •   Model library")
library.render.fps=24
library.frame_start=0
library.frame_end=48
folders={}
assets={}
start=time.perf_counter()
def empty(name,coll):
    ob=bpy.data.objects.new(name,None)
    ob.empty_display_size=.06
    coll.objects.link(ob)
    return ob
def inspect(path):
    raw=path.read_bytes()
    sz=struct.unpack_from("<I",raw,12)[0]
    return json.loads(raw[20:20+sz])
def build(m,export):
    code=m["key"]
    filename=out/m["file"]
    filename.parent.mkdir(exist_ok=True)
    parts=m.pop("parts")
    col=bpy.data.collections.new(code+"  "+m["name"])
    col["game_id"]=m["id"]
    stage.collection.children.link(col)
    actor=m["kind"]=="Crew"
    mount=m.get("wearable",False)
    root=create_armature(col) if actor else empty(code,col)
    root["definitionId"]=m["id"]
    root["catalogKey"]=code
    if actor:root.name=code+" Rig"
    groups={}
    points=[]
    for part in parts:
        name=part["component"]
        group=name if mount or name.startswith("Chair") else "Mesh"
        groups.setdefault(group,[]).append(part)
    if mount:m["mounts"]=[k for k in groups if k!="Tine"]
    pieces={}
    for name,items in groups.items():
        obj,verts=make_mesh(code+"_"+name,items,m,col)
        obj.parent=root
        pieces[name]=obj
        if actor:
            skin=obj.modifiers.new("Staff weights","ARMATURE")
            skin.object=root
        if mount:obj["socket"]=name
        points.append(verts)
    if "Tine" in pieces:
        pieces["Tine"].parent=pieces["Hand_R"]
    if actor:animate(root)
    for i,seat in enumerate(m.get("seats",[])):
        mark=empty(code+"_Seat%02d"%(i+1),col)
        mark.parent=root
        mark.location=(seat["x"]*.5,seat["y"]*.5,seat["surface"]*.5)
        mark.rotation_euler.z=seat["yaw"]
        mark.empty_display_type="ARROWS"
        mark["seatType"]=seat["type"]
    points=np.concatenate(points)
    m["min"]=points.min(axis=0).round(5).tolist()
    m["max"]=points.max(axis=0).round(5).tolist()
    if not np.isfinite(points).all():raise ValueError(code)
    if export:
        bpy.context.view_layer.update()
        res=bpy.ops.export_scene.gltf(filepath=str(filename),export_format="GLB",
            use_active_scene=True,export_animations=actor,export_skins=actor,
            export_extras=True,export_vertex_color="MATERIAL",export_rest_position_armature=True,
            export_animation_mode="ACTIONS",export_anim_single_armature=False,export_merge_animation="ACTION",
            export_force_sampling=True,export_optimize_animation_size=False)
        if "FINISHED" not in res:raise RuntimeError(str(res))
    gl=inspect(filename)
    if actor or "sample" in args:
        print(code,[a.get("name") for a in gl.get("animations",[])],
              [a.get("name") for a in gl.get("materials",[])],len(gl["meshes"]),flush=True)
    m["triangles"]=sum(gl["accessors"][pr["indices"]]["count"]//3 for mesh in gl["meshes"] for pr in mesh["primitives"])
    m["sha256"]=hashlib.sha256(filename.read_bytes()).hexdigest()
    stage.collection.children.unlink(col)
    col.asset_mark()
    col.asset_data.description=m["name"]+" | "+m["id"]
    for tag in (m["category"],m["kind"],m.get("variant")):
        if tag:col.asset_data.tags.new(tag)
    folder=m["kind"]+" / "+m["category"]
    if folder not in folders:
        f=bpy.data.collections.new(folder)
        library.collection.children.link(f)
        folders[folder]=f
    folders[folder].children.link(col)
    assets[code]=(col,root,m)

selected=models
if "sample" in args:
    selected=[m for m in models if m["key"] in ["C007","C009","F066","F057","B005","I019","I002","P015","F053"]]
for i,m in enumerate(selected):
    build(m, "reuse" not in args or m["key"] in args or not (out/m["file"]).exists())
    if i%25==0:print(i,m["key"],round(time.perf_counter()-start,2),flush=True)
print("Exported",len(selected),"models in",round(time.perf_counter()-start,2),"s",flush=True)
data["models"]=selected
if "sample" not in args:
    (out/"catalog.json").write_text(json.dumps(data,indent=2,ensure_ascii=False)+"\n",encoding="utf8")
if "scene" in args:
    from display import finish
    finish(assets,stage,library,folders,data)

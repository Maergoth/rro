"""Build the editable atlas reference. Run with Blender in background factory mode."""
import json
import math
from pathlib import Path
import re
import bpy
from mathutils import Vector

if not bpy.app.background:
    raise RuntimeError("This recipe builds a new scene in background mode only.")
root = Path(__file__).resolve().parents[2]
client = root / "apps/client-godot"
assets = client / "assets/ui/atlas"
out = root / "artwork/source/RRO-Atlas.blend"
script = (client/"scripts/world_globe.gd").read_text(encoding="utf8")
hubs = json.loads(re.search(r"const HUBS = (\{.*?\n\})", script, re.S).group(1))
catalog = json.loads((root/"packages/game-data/core/world.json").read_text(encoding="utf8"))
names = {r["id"]: r["name"] for c in catalog for r in c["regions"]}
assert set(hubs) == set(names)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.name = "Rush & Revenue • Restaurant atlas"
scene.world = bpy.data.worlds.new("Midnight")
scene.world.color = (.006, .013, .028)
if bpy.app.version < (5, 0, 0):
    scene.world.use_nodes = True
scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value = (.004,.012,.028,1)
scene.view_settings.view_transform = "Standard"
scene.render.engine = "CYCLES"
scene.cycles.samples = 6
scene.render.resolution_x = 900
scene.render.resolution_y = 900
scene.render.resolution_percentage = 100
scene.render.filepath = "//atlas-preview.png"
scene.render.image_settings.file_format = "PNG"

def group(name):
    part = bpy.data.collections.new(name)
    scene.collection.children.link(part)
    return part

def assign(obj, part):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    part.objects.link(obj)
    return obj

def vector(lon, lat):
    a, b = math.radians(lon), math.radians(lat)
    return Vector((math.sin(a)*math.cos(b), -math.cos(a)*math.cos(b), math.sin(b)))

surface = group("01  •  Planet")
pins = group("02  •  Market anchors")
stage = group("03  •  Studio")
bpy.ops.mesh.primitive_uv_sphere_add(segments=192, ring_count=97, radius=1)
world = assign(bpy.context.object, surface)
world.name = "Earth • rotate to inspect"
world.data.name = "Earth • metric UV sphere"
world["geography"] = "Natural Earth II • 1:50m. X east, Z north, zero longitude on -Y."
world["game"] = "Godot uses the same layers on SphereMesh. Edit market coordinates in scripts/world_globe.gd."
mesh = world.data
uv = mesh.uv_layers.active.data
for face in mesh.polygons:
    face.use_smooth = True
    # Use the center to unwrap the longitude only within this face.
    middle = math.atan2(face.center.x, -face.center.y)/math.tau+.5
    for i in face.loop_indices:
        p = mesh.vertices[mesh.loops[i].vertex_index].co.normalized()
        u = math.atan2(p.x,-p.y)/math.tau+.5 if abs(p.z)<.999999 else middle
        u += round(middle-u)
        uv[i].uv = (u, .5+math.asin(max(-1,min(p.z,1)))/math.pi)

mat = bpy.data.materials.new("Earth • NE2 relief + water + borders")
if bpy.app.version < (5, 0, 0):
    mat.use_nodes = True
mesh.materials.append(mat)
nodes, links = mat.node_tree.nodes, mat.node_tree.links
bsdf = nodes.get("Principled BSDF")
bsdf.location = (480, 300)
bsdf.inputs["Roughness"].default_value = .68
nodes.get("Material Output").location = (825,300)

def node(kind,title,x,y):
    block = nodes.new(kind)
    block.name = block.label = title
    block.location = x,y
    return block

def layer(file,title,y,numeric=False):
    tex = node("ShaderNodeTexImage",title,-1000,y)
    tex.image = bpy.data.images.load(str(assets/file))
    if numeric:
        tex.image.colorspace_settings.name = "Non-Color"
    tex.image.pack()
    return tex

relief = layer("relief.png","01  Geographic relief",450)
boundary = layer("boundaries.png","02  Land • borders • market ID",40,True)
split = node("ShaderNodeSeparateColor","Coverage / edge / ID",-650,-30)
links.new(boundary.outputs["Color"], split.inputs[0])
for i,(title,tint) in enumerate([("Deep water",(.06,.42,.7,1)),("Terrain",(.47,.90,.75,1))]):
    tone = node("ShaderNodeMixRGB",title,-585,820-i*300)
    tone.blend_type = "MULTIPLY"
    tone.inputs[0].default_value = 1
    links.new(relief.outputs["Color"],tone.inputs[1])
    tone.inputs[2].default_value = tint
combine = node("ShaderNodeMixRGB","Land and water",-260,490)
links.new(split.outputs[0],combine.inputs[0])
links.new(nodes["Deep water"].outputs[0],combine.inputs[1])
links.new(nodes["Terrain"].outputs[0],combine.inputs[2])
edges = node("ShaderNodeMixRGB","International borders",80,440)
edges.blend_type = "MULTIPLY"
links.new(split.outputs[1],edges.inputs[0])
links.new(combine.outputs[0],edges.inputs[1])
edges.inputs[2].default_value = (.35,.51,.55,1)
links.new(edges.outputs[0],bsdf.inputs["Base Color"])
links.new(edges.outputs[0],bsdf.inputs["Emission Color"])
bsdf.inputs["Emission Strength"].default_value = .18
nodes.active = relief

def enamel(name,color):
    finish = bpy.data.materials.new(name)
    finish.diffuse_color = color
    if bpy.app.version < (5, 0, 0):
        finish.use_nodes = True
    surface = finish.node_tree.nodes.get("Principled BSDF")
    surface.inputs["Base Color"].default_value = color
    surface.inputs["Emission Color"].default_value = color
    surface.inputs["Emission Strength"].default_value = .18
    surface.inputs["Roughness"].default_value = .62
    return finish

gold = enamel("Hub • brass",(1,.51,.09,1))
ink = enamel("Hub • midnight",(.008,.018,.035,1))
for key,(lon,lat,_,_) in hubs.items():
    normal = vector(lon,lat)
    r = .011 if key.startswith(("gb","jp")) else .015
    bpy.ops.mesh.primitive_cylinder_add(vertices=32,radius=r,depth=.009,location=normal*1.004)
    cap = assign(bpy.context.object,pins)
    cap.name = names[key]
    cap.rotation_euler = normal.to_track_quat("Z","Y").to_euler()
    cap.parent = world
    cap["region"] = key
    cap["longitude_E"] = lon
    cap["latitude_N"] = lat
    cap.data.materials.append(ink)
    cap.data.materials.append(gold)
    for face in cap.data.polygons:
        if face.normal.z > .99:face.material_index = 1
    bevel = cap.modifiers.new("Rounded brass rim","BEVEL")
    bevel.width = .0018
    bevel.segments = 3

def aim(obj,position):
    obj.location = position
    obj.rotation_euler = (-position).to_track_quat("-Z","Y").to_euler()
    return assign(obj,stage)

bpy.ops.object.camera_add()
scene.camera = aim(bpy.context.object,vector(-95,32)*5)
scene.camera.data.type = "ORTHO"
scene.camera.data.ortho_scale = 2.18
for lon,lat,power in [(-138,58,3.6),(-54,12,1.3)]:
    bpy.ops.object.light_add(type="SUN")
    sun = aim(bpy.context.object,vector(lon,lat)*6)
    sun.data.energy = power
    sun.data.angle = .2
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type != "VIEW_3D":continue
        view = area.spaces.active
        view.shading.type = "SOLID"
        view.shading.color_type = "TEXTURE"
        view.overlay.show_overlays = False
        view.region_3d.view_rotation = scene.camera.rotation_euler.to_quaternion()
        view.region_3d.view_distance = 3.55
        view.region_3d.view_perspective = "ORTHO"
bpy.ops.object.select_all(action="DESELECT")
world.select_set(True)
bpy.context.view_layer.objects.active = world
bpy.ops.wm.save_as_mainfile(filepath=str(out),compress=True)
print("Atlas saved with",len(mesh.polygons),"faces and",len(pins.objects),"hubs")

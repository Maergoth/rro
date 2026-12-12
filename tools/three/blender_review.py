"""Local review session. Launch with the supplier .blend, without saving over it."""
from pathlib import Path
import json
import bpy
import blf
from mathutils import Vector

path=Path(bpy.data.filepath)
assert path.name in ("RRO-Operations.blend","RRO-Garage.blend")
items=json.loads((path.parents[2]/"packages/game-data/operations.json").read_text())["items"]
groups={c.name[:4]:c for c in bpy.context.scene.collection.children}
items=[i for i in items if i["code"] in groups]
assert len(groups)==len(items) and all(x["code"] in groups for x in items)
choices=[(x["code"],x["code"]+"   "+x["name"],x["zone"]) for x in items]
keys=[]
index=0 if path.name=="RRO-Garage.blend" else 3

def focus():
    item=items[index]
    for code,group in groups.items():
        group.hide_viewport=group.hide_render=code!=item["code"]
    bpy.context.view_layer.update()
    for area in bpy.context.screen.areas:
        if area.type!="VIEW_3D":continue
        space=area.spaces.active
        space.overlay.show_overlays=False
        space.shading.type="SOLID"
        space.shading.color_type="VERTEX"
        space.shading.show_cavity=True
        space.shading.cavity_type="WORLD"
        space.shading.show_object_outline=True
        space.shading.object_outline_color=(.025,.037,.049)
        region=space.region_3d
        region.view_perspective="ORTHO"
        region.view_rotation=Vector((-.34,1.,-.78)).to_track_quat("-Z","Y")
        region.view_location=Vector((0,0,.25*item["metres"]))
        region.view_distance=item["metres"]*3.55
        area.tag_redraw()
    print("RRO review",item["code"],item["name"],len(groups[item["code"]].objects),"mesh objects",flush=True)

def overlay():
    item=items[index]
    for text,x,y,size in [(item["code"]+"   /   "+item["name"],25,89,22),
        ("Patchwork      /      Service      /      Signature        •        Line and Arc",25,59,15),
        ("Page Up and Page Down to browse      •      Ctrl Shift F to find a family      •      Middle mouse to orbit",25,31,14)]:
        blf.position(0,x,y,0)
        blf.size(0,size)
        blf.color(0,.97,.92,.76,1)
        blf.enable(0,blf.SHADOW)
        blf.shadow(0,3,.06,.08,.1,.94)
        blf.draw(0,text)

class RRO_OT_step(bpy.types.Operator):
    bl_idname="rro.step"
    bl_label="Browse supplier models"
    delta:bpy.props.IntProperty()
    def execute(self,context):
        global index
        index=(index+self.delta)%len(items)
        focus()
        return {"FINISHED"}

class RRO_OT_find(bpy.types.Operator):
    bl_idname="rro.find"
    bl_label="Find supplier model"
    bl_property="family"
    family:bpy.props.EnumProperty(items=choices)
    def invoke(self,context,event):
        context.window_manager.invoke_search_popup(self)
        return {"RUNNING_MODAL"}
    def execute(self,context):
        global index
        index=next(i for i,item in enumerate(items) if item["code"]==self.family)
        focus()
        return {"FINISHED"}

def start():
    bpy.utils.register_class(RRO_OT_find)
    bpy.utils.register_class(RRO_OT_step)
    config=bpy.context.window_manager.keyconfigs.addon
    if config:
        mapping=config.keymaps.new(name="3D View",space_type="VIEW_3D")
        for key,step in (("PAGE_UP",-1),("PAGE_DOWN",1)):
            bind=mapping.keymap_items.new("rro.step",key,"PRESS",head=True)
            bind.properties.delta=step
            keys.append(bind)
        keys.append(mapping.keymap_items.new("rro.find","F","PRESS",ctrl=True,shift=True,head=True))
    bpy.types.SpaceView3D.draw_handler_add(overlay,(),"WINDOW","POST_PIXEL")
    focus()

bpy.app.timers.register(start,first_interval=.4)

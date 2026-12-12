"""Editable Blender library and an animated, lit seating rehearsal."""
import bpy,sys,math,os
from mathutils import Vector,Matrix
from pathlib import Path
from math import sin,cos,pi
from rig import REACH, CLIPS
from geometry import linear

def finish(assets,stage,library,folders,data):
    stage.unit_settings.system="METRIC"
    bpy.context.preferences.filepaths.save_version=0
    def bank(label):
        col=bpy.data.collections.new(label)
        stage.collection.children.link(col)
        return col
    service=bank("01  Guests and server")
    dining=bank("02  Rehearsal table")
    room=bank("03  Restaurant")
    lighting=bank("04  Camera and lighting")

    def place(key,x,y,z=0,a=0):
        col,src,m=assets[key]
        ob=bpy.data.objects.new(key+"  "+m["name"],None)
        room.objects.link(ob)
        ob.instance_type="COLLECTION"
        ob.instance_collection=col
        ob.location=(x,y,z)
        ob.rotation_euler.z=a
        ob.empty_display_size=.025
        return ob
    def clone(key,dest):
        col,src,m=assets[key]
        root=src.copy()
        dest.objects.link(root)
        root.name="Demo "+key+" • "+m["name"]
        kids={}
        for child in src.children:
            copy=child.copy()
            dest.objects.link(copy)
            copy.parent=root
            copy.name="Demo "+child.name
            if copy.type=="MESH" and root.type=="ARMATURE":
                copy.modifiers[0].object=root
            kids[child.name[len(key)+1:]]=copy
        return root,kids
    def character(code,x,y,yaw,mode,kit):
        rig,skins=clone(code,service)
        colors={"C002":("274969","d69a49"),"C004":("993d4f","f8d0a4"),"C001":("254c65","9fd4dd")}
        for slot in skins["Mesh"].material_slots:
            if code in colors and slot.material.name.startswith("Dye_"):
                color_hex=colors[code][int(slot.material.name=="Dye_Trim")]
                slot.link="OBJECT"
                slot.material=color("Guest "+code+" "+color_hex,[v/255 for v in bytes.fromhex(color_hex)])
        rig.location=(x,y,0)
        rig.rotation_euler.z=yaw
        rig.animation_data_clear()
        anim=rig.animation_data_create()
        track=anim.nla_tracks.new()
        track.name="Service"
        orders={"guest":[("Idle",1),("Sit",1),("Seated",1),("Stand",1)],
                "seated":[("Seated",3)],"server":[("Idle",4)]}
        t=0
        for clip,repeat in orders[mode]:
            strip=track.strips.new(clip,t,CLIPS[clip])
            strip.repeat=repeat
            t=int(strip.frame_end)
        for item in kit:
            col,ref,m=assets[item]
            for obj in ref.children:
                bone=obj["socket"]
                part=obj.copy()
                part.name="Worn "+obj.name
                service.objects.link(part)
                part.parent=rig
                part.parent_type="BONE"
                part.parent_bone=bone
                joint=rig.data.bones[bone]
                part.matrix_parent_inverse=(joint.matrix_local@Matrix.Translation((0,joint.length,0))).inverted()
        return rig
    def camera(target,azimuth,elevation,scale):
        cam=bpy.data.cameras.new("Isometric 2 to 1")
        cam.type="ORTHO"
        cam.ortho_scale=scale
        obj=bpy.data.objects.new("Dining camera",cam)
        lighting.objects.link(obj)
        look=Vector(target)
        obj.location=look+Vector((sin(azimuth)*cos(elevation),-cos(azimuth)*cos(elevation),sin(elevation)))*12
        obj.rotation_euler=(look-obj.location).to_track_quat("-Z","Y").to_euler()
        stage.camera=obj

    def color(name,c):
        mat=bpy.data.materials.new(name)
        mat.use_nodes=True
        mat.diffuse_color=(*linear(c),1)
        mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value=mat.diffuse_color
        return mat
    def brick(name,p,w,mat):
        bpy.ops.mesh.primitive_cube_add(size=1,location=p)
        ob=bpy.context.object
        ob.name=name
        ob.dimensions=w
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        ob.data.materials.append(mat)
        be=ob.modifiers.new("Edge softness","BEVEL")
        be.width=.008
        be.segments=2
        stage.collection.objects.unlink(ob)
        room.objects.link(ob)
        return ob
    def light(name,loc,energy,rgb,size,target=(0,0,.55)):
        lamp=bpy.data.lights.new(name,"AREA")
        lamp.energy=energy
        lamp.color=rgb
        lamp.shape="DISK"
        lamp.size=size
        ob=bpy.data.objects.new(name,lamp)
        lighting.objects.link(ob)
        ob.location=loc
        ob.rotation_euler=(Vector(target)-ob.location).to_track_quat("-Z","Y").to_euler()
    def keyframe(item,frame,x,y):
        item.location.x=x
        item.location.y=y
        item.keyframe_insert("location",frame=frame)
    mat=color("Enamel • Spruce",(.068,.227,.195))
    border=color("Inlaid brass",(.82,.585,.236))
    cream=color("Linen",(.923,.85,.682))
    ground=color("Backdrop",(.21,.325,.32))
    brick("Plinth",(0,0,-.094),(5.12,4.12,.153),mat)
    brick("Inlay",(0,0,-.135),(5.13,4.13,.025),border)
    brick("Matte",(0,0,-.218),(100,100,.06),ground)
    for i in range(10):
        for j in range(8):
            place("B005" if j>0 else "B008",i*.5-2.25,j*.5-1.75)
    for i in range(10):
        place("B013" if i in (0,1,2,8,9) else "B016",i*.5-2.25,1.98)
    for j in range(8):
        place("B031" if j in (1,2,5,6) else "B028",-2.485,j*.5-1.75,0,pi/2)
    brick("Cornice",(0,1.97,2.125),(5.07,.131,.085),mat)
    brick("Valance",(0,1.904,2.106),(5.07,.013,.024),border)
    brick("Cornice",(-2.482,0,2.125),(.131,4.07,.085),mat)
    brick("Valance",(-2.416,0,2.106),(.013,4.07,.024),border)
    for j in range(5):
        brick("Frosted window",(-.75+j*.5,2.053,1.279),(.5,.026,.962),cream)
    place("F015",-1.94,1.34,0,.27)
    place("F014",1.49,1.614,.116)
    place("F007",1.537,1.37)
    place("F204",-1.903,-1.312)
    place("F204",2.101,-1.643)
    place("F005",-1.792,-.362,0,pi/2)
    place("F203",.124,1.546)
    table,kids=clone("F054",dining)
    meta=assets["F054"][2]
    for i,code,mode,kit in [(0,"C002","seated",[]),(2,"C004","seated",[]),(3,"C001","guest",["I002"])]:
        seat=meta["seats"][i]
        chair=kids[seat["tag"]]
        angle=seat["yaw"]
        u,v=-sin(angle),cos(angle)
        parked=seat["park"]*.5
        x,y=seat["x"]*.5-u*REACH*.5,seat["y"]*.5-v*REACH*.5
        actor=character(code,x,y,angle,mode,kit)
        chair.location=(u*parked,v*parked,0)
        if mode=="guest":
            for frame,delta in [(0,.355),(80,.355),(98,0),(118,0),(136,.355),(168,.355)]:
                keyframe(chair,frame,u*(parked+delta),v*(parked+delta))
                keyframe(actor,frame,x+u*delta,y+v*delta)
    character("C007",1.537,.329,-.78,"server",["I017","I019","I003"])
    # The staging collection remains at the origin. The assets appear in
    # aligned aisles in the second scene and have local origins on insertion.
    row=0
    for folder in folders.values():
        for i,col in enumerate(folder.children):
            root=next(o for o in col.objects if o.parent is None)
            root.location=((i%10)*3.6,(row+i//10)*3.24,0)
            col.instance_offset=root.location
        row+=math.ceil(len(folder.children)/10)+1
    camera((0,0,.75),pi/4,pi/6,5.1)
    light("Window",(-1.6,-2.6,4.94),410,(1,.832,.644),3.7)
    light("Sunset",(1.371,1.48,3.632),235,(1,.73,.417),2.23)
    light("Bounce",(3.76,-1.6,3.05),136,(.777,.897,1),4.24)
    stage.world=bpy.data.worlds.new("Soft studio")
    stage.world.use_nodes=True
    stage.world.node_tree.nodes["Background"].inputs[0].default_value=(.72,.84,1,1)
    stage.world.node_tree.nodes["Background"].inputs[1].default_value=.46
    stage.render.engine="CYCLES"
    stage.cycles.samples=18
    stage.cycles.use_denoising=True
    stage.render.resolution_x=1500
    stage.render.resolution_y=1100
    stage.render.resolution_percentage=100
    stage.render.image_settings.file_format="PNG"
    stage.view_settings.view_transform="AgX"
    stage.view_settings.look="AgX - Medium High Contrast"
    for name,frame in [("Standing",0),("Sit",48),("Slide in",80),("Seated",98),("Slide out",118),("Stand",136)]:
        stage.timeline_markers.new(name,frame=frame)
    stage.frame_set(108)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                v=area.spaces.active
                v.region_3d.view_distance=5
                v.region_3d.view_location=(0,0,.7)
                v.region_3d.view_perspective="CAMERA"
                v.region_3d.view_camera_zoom=6
                v.overlay.show_overlays=False
                v.shading.type="MATERIAL"
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active=None
    info=bpy.data.texts.new("READ ME")
    info.write("Service rehearsal   |   24 fps\nPlay frames 0 to 168 to watch the guest sit, slide in and stand again.\nSwitch to scene 02 for the full collection library. Home frames the aisles.\nEach collection is a marked asset. Drag from Current File into a new scene.\nAlt-Z changes X-ray. Shift-Alt-Z toggles overlays to see bones and markers.\n")
    path=Path("release/RRO-Rebuilt-Library.blend").resolve()
    path.parent.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(path),compress=True)
    if "render" in sys.argv:
        stage.render.filepath=str(Path("run/models/rehearsal.png").resolve())
        bpy.ops.render.render(write_still=True)

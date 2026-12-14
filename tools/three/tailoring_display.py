"""Stage the editable range in Blender and photograph the actual wearable mesh for the UI."""
import bpy
import studies as g
from mathutils import Vector as V, Matrix


def arrange(modules,stock):
    for child in g.coll.children:
        child.hide_render=child.hide_viewport=True
    gallery=bpy.data.collections.new('RRO • Spring wardrobe')
    g.scene.collection.children.link(gallery)
    for field,items in stock.catalog.items():
        for index,item in enumerate(items):
            display=bpy.data.collections.new('%02d • '%(index+1)+item['label'])
            gallery.children.link(display)
            cols=8
            x=(index%cols-3.5)*.64
            if field=='top':z=2.18-.545*(index//8)
            if field=='legs':z=.79
            if field=='shoes':z=.005
            center=dict(top=1.264,legs=.585,shoes=.08)[field]
            if field=='shoes':x=(index-2.5)*.64
            for key in stock.pieces[field+'-'+str(index+1)]:
                for source,_ in modules[key]:
                    copy=bpy.data.objects.new(item['label']+' • '+source.name,source.data)
                    display.objects.link(copy)
                    copy.matrix_world=Matrix.Translation((x,0,z))@Matrix.Rotation(.19 if field!='shoes' else .65,4,'Z')@Matrix.Translation((0,0,-center))
                    copy['Module']=key
    for area in [a for s in bpy.data.screens for a in s.areas if a.type=='VIEW_3D']:
        view=area.spaces.active.region_3d
        view.view_rotation=V((0,8,-.85)).to_track_quat('-Z','Y')
        view.view_location=(0,0,1.23)
        view.view_distance=3.25
    g.scene.name='RRO • Clothing Studio'
    g.scene['Display']='Gallery meshes share data with the individually rigged parts in the wardrobe.'


def icons(modules,stock,out):
    scene=bpy.data.scenes.new('Garment photography')
    scene.render.engine='CYCLES'
    scene.cycles.samples=10
    scene.cycles.max_bounces=3
    scene.cycles.use_denoising=True
    scene.render.film_transparent=True
    scene.render.resolution_x=scene.render.resolution_y=384
    scene.render.resolution_percentage=100
    scene.view_settings.view_transform='Standard'
    scene.render.image_settings.file_format='WEBP'
    scene.render.image_settings.color_mode='RGBA'
    scene.render.image_settings.quality=96
    scene.world=bpy.data.worlds.new('Changing room')
    scene.world.color=(.53,.59,.67)
    for x,y,z,power,size in [(-1.45,-2.1,2.4,78,2.2),(1.6,-1.6,.7,41,2.2),(1.6,1.4,1.5,110,1.7)]:
        light=bpy.data.lights.new('Softbox','AREA')
        light.energy=power
        light.shape='DISK'
        light.size=size
        source=bpy.data.objects.new('Softbox',light)
        scene.collection.objects.link(source)
        source.location=(x,y,z)
        source.rotation_euler=(-source.location).to_track_quat('-Z','Y').to_euler()
    lens=bpy.data.cameras.new('Icons')
    lens.type='ORTHO'
    cam=bpy.data.objects.new('Front',lens)
    scene.collection.objects.link(cam)
    scene.camera=cam
    for sku,names in stock.pieces.items():
        field=sku.split('-')[0]
        items=[]
        for key in names:
            for source,_ in modules[key]:
                ob=bpy.data.objects.new(source.name,source.data)
                scene.collection.objects.link(ob)
                ob.location.z=-dict(top=1.265,legs=.587,shoes=.081)[field]
                if field=='shoes':ob.location.y=.041
                items.append(ob)
        cam.location=dict(top=(.87,-3.,.72),legs=(.76,-3.,.41),shoes=(2.1,-2.2,1.73))[field]
        cam.rotation_euler=(-cam.location).to_track_quat('-Z','Y').to_euler()
        lens.ortho_scale=dict(top=.64,legs=1.055,shoes=.545)[field]
        scene.render.filepath=str(out/('style-'+sku+'.webp'))
        bpy.ops.render.render(scene=scene.name,write_still=True)
        for ob in items:bpy.data.objects.remove(ob,do_unlink=True)

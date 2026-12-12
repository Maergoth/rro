"""Blender mesh builder. Keep each authored solid as a connected, editable island."""
from functools import lru_cache
from math import pi, sin, cos
from pathlib import Path
import bpy
import numpy as np

DATA = Path("run/models").resolve()
CACHE = {}

def linear(c):
    return tuple((x/12.92 if x <= .04045 else ((x+.055)/1.055)**2.4) for x in c)

def surface(name):
    if name in CACHE:
        return CACHE[name]
    mat = bpy.data.materials.new(name)
    CACHE[name] = mat
    mat.use_nodes = True
    graph = mat.node_tree
    shader = graph.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = {"Alloy":.3,"Glaze":.46,"Paint":.68}.get(name,.75)
    shader.inputs["Metallic"].default_value = .51 if name == "Alloy" else 0
    if name.startswith("Tile_"):
        sample = graph.nodes.new("ShaderNodeTexImage")
        sample.image = bpy.data.images.load(str(DATA / ("tile"+name[5:]+".png")))
        # Internal data, independent of the workstation.
        sample.image.pack()
        sample.location=(-590,250)
        graph.links.new(sample.outputs[0], shader.inputs["Base Color"])
    elif name.startswith("Dye_"):
        c = {"Dye_Primary":(47,104,79),"Dye_Trim":(214,168,75)}[name]
        mat.diffuse_color = (*linear([x/255 for x in c]),1)
        shader.inputs["Base Color"].default_value = mat.diffuse_color
    else:
        paint = graph.nodes.new("ShaderNodeVertexColor")
        paint.layer_name = "Pigment"
        paint.location=(-590,250)
        graph.links.new(paint.outputs["Color"],shader.inputs["Base Color"])
        if name == "Glow":
            shader.inputs["Emission Color"].default_value = (1,.74,.32,1)
            shader.inputs["Emission Strength"].default_value = .45
    return mat

@lru_cache(None)
def boxgrid(rounded):
    # An oriented cubical cage projected to the rounded surface, shared at seams.
    size = 4 if rounded else 2
    inds, verts, quads = {}, [], []
    def corner(q):
        q=tuple(q)
        if q not in inds:
            inds[q]=len(verts)
            verts.append(q)
        return inds[q]
    for k in range(3):
        for side in (0,size-1):
            for a in range(size-1):
                for b in range(size-1):
                    f=[]
                    for dx,dy in [(0,0),(1,0),(1,1),(0,1)]:
                        c=[0,0,0]
                        c[k]=side
                        c[(k+1)%3]=a+dx
                        c[(k+2)%3]=b+dy
                        f.append(corner(c))
                    quads.append(f if side else f[::-1])
    q=np.array(verts)
    sign=np.where(q*2<size,-1,1)
    normal=sign*((q==0)|(q==size-1))
    normal=normal/np.linalg.norm(normal,axis=1)[:,None]
    return sign,normal,quads

@lru_cache(None)
def lathe(seg,rings):
    loops=[]
    for j in range(rings):
        loops.append([(j*seg+i) for i in range(seg)])
    return loops, [(cos(2*pi*i/seg),sin(2*pi*i/seg)) for i in range(seg)]

def connect(loops):
    faces=[]
    for a,b in zip(loops,loops[1:]):
        for i in range(max(len(a),len(b))):
            q=(a[i%len(a)],a[(i+1)%len(a)],b[(i+1)%len(b)],b[i%len(b)])
            faces.append(list(dict.fromkeys(q)))
    if len(loops[0])>1:faces.append(loops[0][::-1])
    if len(loops[-1])>1:faces.append(loops[-1])
    return faces

@lru_cache(None)
def sphere(count):
    rings=count//2
    v,loops=[(0.,0.,-1.)],[[0]]
    for j in range(1,rings):
        a=pi*j/rings
        loops.append(list(range(len(v),len(v)+count)))
        v.extend((x*sin(a),y*sin(a),-cos(a)) for x,y in lathe(count,1)[1])
    loops.append([len(v)])
    v.append((0.,0.,1.))
    return np.array(v),connect(loops)

def form(p):
    x,y,z=p["hx"],p["hy"],p["hz"]
    radius=p["bevel"]
    if p["type"]==0:
        sg,n,faces=boxgrid(radius>.002)
        return sg*(np.array([x,y,z])-radius)+n*radius,n,faces,radius>.002
    if p["type"]==1:
        length=max(x,y,z)
        seg=8 if length<.057 else 12 if length<.15 else 16 if length<.33 else 24
        dim=np.array((x,y,z))
        shape,faces=sphere(seg)
        return shape*dim,shape/dim,faces,True
    seg=8 if max(x,y)<.045 else 12 if max(x,y)<.15 else 16 if max(x,y)<.31 else 24 if max(x,y)<.76 else 32
    slope=(y-x)/(2*z)
    rings=[(x,-z,1,-slope),(y,z,1,-slope)]
    if radius>.004 and min(x,y)>.093:
        r=min(radius,x*.17,y*.17,z*.37)/max(1,abs(slope))
        rings=[(x-r,-z,0,-1),(x+slope*r,-z+r,1,-slope),
               (y-slope*r,z-r,1,-slope),(y-r,z,0,1)]
    v,n,loops=[],[],[]
    for r,h,nr,nz in rings:
        if r<1e-6:
            loops.append([len(v)])
            v.append((0,0,h))
            n.append((0,0,1 if h>0 else -1))
        else:
            loops.append(list(range(len(v),len(v)+seg)))
            for u,w in lathe(seg,1)[1]:
                v.append((r*u,r*w,h))
                n.append((nr*u,nr*w,nz))
    return np.array(v),np.array(n),connect(loops),True

def person_coords(v):
    # Longer articulated legs, fitted shoes and slightly smaller heads for
    # multi-seat pieces. Apply the identical warp to all gear before binding.
    v[:,0]*=.772
    v[:,1]*=.818
    v[:,2]=np.interp(v[:,2],[-.5,.2,.64,1.14,2.16,3.8],[-.5,.2,.83,1.51,2.4382,3.8486])
    return v

def make_mesh(name,parts,entry,collection):
    vs,ns,cols,faces,smooth,idx,materials,weights=[],[],[],[],[],[],[],{}
    avatar=entry["kind"]=="Crew" or (entry.get("wearable") and not entry.get("gripSpace"))
    offset=0
    for p in parts:
        pts,nrm,fs,shade=form(p)
        axes=np.array(p["axes"])
        pts=pts@axes+np.array([p["x"],p["y"],p["z"]])
        ns1=nrm@axes
        if avatar:
            ns1=ns1/np.array([.772,.818,1.33 if p["z"]<1.14 else .91])
            pts=person_coords(pts)
            weights.setdefault(p["component"],[]).extend(range(offset,offset+len(pts)))
        ns1/=np.linalg.norm(ns1,axis=1)[:,None]
        vs.append(pts*.5)
        ns.append(ns1)
        m=p["m"]
        key="Glow" if m["emit"] else "Alloy" if m["shine"]>.5 else "Glaze" if m["surface"] in (3,4,6) else "Paint"
        if "tile" in entry:key="Tile_"+str(entry["tile"])
        if p["finish"]=="#012301":key="Dye_Primary"
        if p["finish"]=="#012302":key="Dye_Trim"
        if key not in materials:materials.append(key)
        color=np.array([m["r"],m["g"],m["b"]],dtype=float)/255
        if key.startswith(("Dye_","Tile_")):color[:]=1
        colors=np.ones((len(pts),4))
        colors[:,:3]=color
        cols.append(colors)
        idx.extend([materials.index(key)]*len(fs))
        for j,f in enumerate(fs):
            faces.append([i+offset for i in f])
            smooth.append(bool(shade and (p["type"]!=2 or len(f)<=4)))
        offset+=len(pts)
    verts=np.concatenate(vs)
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(verts.tolist(),[],faces)
    for k in materials:mesh.materials.append(surface(k))
    mesh.polygons.foreach_set("material_index",np.asarray(idx,dtype=np.int32))
    mesh.polygons.foreach_set("use_smooth",np.asarray(smooth,dtype=bool))
    paint=mesh.color_attributes.new(name="Pigment",type="BYTE_COLOR",domain="POINT")
    paint.data.foreach_set("color_srgb",np.concatenate(cols).astype(np.float32).ravel())
    if "tile" in entry:
        uv=mesh.uv_layers.new(name="FloorUV")
        texcoords=np.array([(verts[loop.vertex_index,:2]*2+.5) for loop in mesh.loops])
        uv.data.foreach_set("uv",texcoords.astype(np.float32).ravel())
    mesh.update()
    if "tile" not in entry:
        mesh.normals_split_custom_set_from_vertices(np.concatenate(ns).tolist())
    obj=bpy.data.objects.new(name,mesh)
    collection.objects.link(obj)
    if entry["kind"]=="Crew":
        for bone,indices in weights.items():obj.vertex_groups.new(name=bone).add(indices,1,"REPLACE")
    return obj,verts

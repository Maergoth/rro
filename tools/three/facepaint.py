"""Rasterize the portrait artist's curves directly into a packed UV material.
No facial linework has a depth or casts a shadow. The glTF contains an ordinary
color map, with one unique red value per pigment for Godot palette swaps.
"""
import bpy
import numpy as np
import studies as g

N=1024
class Paint:
    def __init__(self,name,lip,width):
        self.mat="portrait_"+name
        g.paint[self.mat]="ffffff"
        # Beard zones differ by a few codes in Blender. In Godot these let
        # the player change facial hair without respawning the head.
        self.paint={k:bytes.fromhex(g.paint[k]) for k in ("skin","eye","iris","glint","ear","stroke","outline","brow","nose","lips","liplight","mouth","lowerlip")}
        self.paint.update({"lips":bytes.fromhex("9d3740"),"jaw":bytes.fromhex("c87f57"),"chin":bytes.fromhex("c77f57"),
            "moustache":bytes.fromhex("c67f57"),"grain":bytes.fromhex("c57f57")})
        assert len(set(v[0] for v in self.paint.values()))==len(self.paint)
        self.keys={k:v[0] for k,v in self.paint.items()}
        self.ids=np.full((N,N),self.keys["skin"],dtype=np.uint8)
        z,x=np.ogrid[0:N,0:N]
        x=np.abs((x+.5)*160/N-80)
        z=(z+.5)*160/N-100
        beard=(z<np.interp(x,[0,5,10,16,width,35,50,60,64,69],
                           [lip-10,lip-11,lip-17,lip-17,lip-10,lip+2,-35,-20,-4,3]))
        self.ids[beard]=self.keys["jaw"]
        self.ids[beard & (x<24-.19*(z-lip))]=self.keys["chin"]
        stache=(z<lip+11.4-.018*(x-7)**2) & (z>lip+4.4-.008*(x-10)**2) & (x<width+5)
        self.ids[stache]=self.keys["moustache"]
        # Non-periodic grain avoids stripes at the small isometric scale.
        stipple=np.mod(np.sin(x*23.07+z*17.23)*41327.519,1.)>.81
        self.ids[beard & (x>29) & stipple]=self.keys["grain"]

    def coord(self,p):
        return np.array([(p.x+80)*N/160-.5,(p.z+100)*N/160-.5])

    def stroke(self,pts,radii,key):
        a=self.coord(pts[0])
        for j,point in enumerate(pts[1:]):
            b=self.coord(point)
            ra,rb=np.array(radii[j:j+2])*N/160
            r=max(ra,rb)+1
            left,top=np.maximum(np.floor(np.minimum(a,b)-r),0).astype(int)
            right,bottom=np.minimum(np.ceil(np.maximum(a,b)+r),N).astype(int)
            y,x=np.ogrid[top:bottom,left:right]
            u,v=b-a
            t=np.clip(((x-a[0])*u+(y-a[1])*v)/max(.00001,u*u+v*v),0,1)
            inside=(x-a[0]-t*u)**2+(y-a[1]-t*v)**2<=(ra+t*(rb-ra))**2
            self.ids[top:bottom,left:right][inside]=self.keys[key]
            a=b
    def dot(self,p,r,key):
        self.stroke([p,p],[r,r],key)

    def ribbon(self,samples,color):
        # Paint an aperture bounded by two curves with a common X coordinate.
        pairs=sorted([((a.x+80)*N/160-.5,(a.z+100)*N/160-.5,(b.z+100)*N/160-.5) for a,b in samples])
        knots,low,high=np.array(pairs).T
        xx=np.arange(int(np.ceil(knots[0])),int(np.floor(knots[-1]))+1)
        lo=np.interp(xx,knots,low)
        hi=np.interp(xx,knots,high)
        for x,a,b in zip(xx,np.minimum(lo,hi),np.maximum(lo,hi)):
            self.ids[int(np.ceil(a)):int(np.floor(b))+1,x]=self.keys[color]

    def attach(self,ob,scale):
        # The front half of the skull uses planar coordinates in rest space.
        # Back faces and ears retain their normal skin and ear materials.
        uv=ob.data.uv_layers.new(name="PortraitUV")
        for loop in ob.data.loops:
            v=ob.data.vertices[loop.vertex_index].co
            uv.data[loop.index].uv=(max(.001,min(.999,.5+v.x/(.16*scale))),max(.001,min(.999,.625+(v.z-1.618)/(.16*scale))))
        lut=np.ones((256,4),dtype=np.float32)
        for rgb in self.paint.values():
            lut[rgb[0],:3]=np.frombuffer(rgb,dtype=np.uint8)/255.
        pixels=lut[self.ids]
        img=bpy.data.images.new(self.mat,width=N,height=N,alpha=False)
        img.colorspace_settings.name="sRGB"
        img.pixels.foreach_set(pixels.ravel())
        img.update()
        img.file_format="PNG"
        img.pack()
        mat=g.mat(self.mat)
        tree=mat.node_tree
        tex=tree.nodes.new("ShaderNodeTexImage")
        tex.image=img
        tex.location=(-550,350)
        tree.links.new(tex.outputs["Color"],tree.nodes["Principled BSDF"].inputs["Base Color"])

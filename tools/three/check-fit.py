"""Test the exported garment triangles with the poses sampled in validate_fit.gd.
Run in Blender background mode. This reads the GLBs, never a .blend scene.
"""
import json
from pathlib import Path
from mathutils.bvhtree import BVHTree
import numpy as np
import sys

directory=Path("artwork/3d/wardrobe")
poses=Path(sys.argv[sys.argv.index("--")+1] if "--" in sys.argv else "run/models/fit-poses.json")
suite=json.loads(poses.read_text())
index=json.loads((directory/"index.json").read_text())

class Part:
    def __init__(self,name):
        data=(directory/(name+".glb")).read_bytes()
        end=20+int.from_bytes(data[12:16],"little")
        doc=json.loads(data[20:end])
        def read(i):
            a=doc["accessors"][i]
            components={"SCALAR":1,"VEC3":3,"VEC4":4}[a["type"]]
            def array(source,n,width):
                view=doc["bufferViews"][source["bufferView"]]
                offset=end+8+view.get("byteOffset",0)+source.get("byteOffset",0)
                dtype={5126:"<f4",5125:"<u4",5123:"<u2",5121:"u1"}[source.get("componentType",a["componentType"])]
                assert "byteStride" not in view
                return np.frombuffer(data,dtype,n*width,offset).reshape((-1,width))
            result=array(a,a["count"],components) if "bufferView" in a else np.zeros((a["count"],components))
            if "sparse" in a:
                s=a["sparse"]
                result=result.copy()
                result[array(s["indices"],s["count"],1).ravel()]=array(s["values"],s["count"],components)
            return result
        self.bones=[doc["nodes"][i]["name"] for i in doc["skins"][0]["joints"]]
        vertices=[]; joints=[]; weights=[]; faces=[]; materials=[]; shifts=[]
        count=0
        for mesh in doc["meshes"]:
            for p in mesh["primitives"]:
                a=p["attributes"]
                assert "JOINTS_1" not in a
                v=read(a["POSITION"])
                f=read(p["indices"]).astype(int).reshape((-1,3))
                vertices.append(v)
                targets=mesh.get("extras",{}).get("targetNames",[])
                shifts.append(read(p["targets"][targets.index("Broad")]["POSITION"]) if "Broad" in targets else np.zeros_like(v))
                faces.append(f+count)
                joints.append(read(a["JOINTS_0"]))
                weights.append(read(a["WEIGHTS_0"]))
                materials.extend([doc["materials"][p["material"]]["name"]]*len(f))
                count+=len(v)
        self.v=np.column_stack((np.concatenate(vertices),np.ones(count)))
        self.delta=np.column_stack((np.concatenate(shifts),np.zeros(count)))
        self.faces=np.concatenate(faces)
        self.joints=np.concatenate(joints)
        self.weights=np.concatenate(weights)
        self.materials=materials
        assert np.allclose(np.sum(self.weights,axis=1),1)
        # Include exact weight signatures when matching a sewn edge.
        self.seam=set()
        for row,j,w in zip(self.v,self.joints,self.weights):
            self.seam.add((tuple(np.round(row[:3],6)),tuple(sorted((self.bones[i],round(float(a),5)) for i,a in zip(j,w) if a>0))))

    def skin(self,pose,broad):
        mats=np.array([pose[b] for b in self.bones]).reshape((-1,3,4))
        delta=np.einsum("ijkl,ij->ikl",mats[self.joints],self.weights)
        self.xyz=np.einsum("ijk,ik->ij",delta,self.v+self.delta if broad else self.v)
        self.low=self.xyz.min(axis=0)
        self.high=self.xyz.max(axis=0)
        self.tree=None

    def build(self):
        if self.tree is not None:return
        triangles=self.xyz[self.faces]
        # Shared edges and vertices are intentional. Pull each corner 0.1%
        # toward its face center so edge-only contact is not a penetration.
        triangles=.999*triangles+.001*triangles.mean(axis=1,keepdims=True)
        self.tree=BVHTree.FromPolygons(triangles.reshape((-1,3)).tolist(),
                    np.arange(triangles.size//3).reshape((-1,3)).tolist(),all_triangles=True)

parts={key:Part(key) for key in index["parts"]}
def seam(x,y,n):
    common=len(parts[x].seam & parts[y].seam)
    assert common>=n,(x,y,common,n)

for shirt in ["oxford","denim","chef"]:
    seam("person",shirt,104) # 64 neck points, 20 around each cuff
    seam(shirt,"bib",29)
    seam(shirt,shirt+"_front",29)
    for bottom in ["wrap","waist","slacks_belt","chinos_belt"]:
        seam(shirt,bottom,49)
        seam(shirt+"_front",bottom,17)
for trouser in ["slacks","chinos"]:
    seam(trouser,trouser+"_upper",128)
    seam(trouser+"_belt",trouser+"_upper",64)
seam("bib","wrap",17)

# Exclude intentional connections within the head, at the neck and at the
# tray hand. All garment surfaces are tested against the entire body.
allowed={"person tray"}
for head in index["heads"]+index["hair"]:
    for accessory in ["earrings","person"]+index["hair"]:
        allowed.add(" ".join(sorted([head,accessory])))
tested=0
errors={}
for number,sample in enumerate(suite["poses"]):
    for part in parts.values():part.skin(sample["bones"],False)
    for broad in (False,True):
        if broad:
            for name in ["person","oxford","denim","chef","bib","oxford_front","denim_front","chef_front"]:
                parts[name].skin(sample["bones"],True)
        for pair in suite["pairs"][int(sample["tray"])]:
            if pair in allowed:continue
            a,b=(parts[name] for name in pair.split())
            tested+=1
            if (a.low>b.high).any() or (a.high<b.low).any():continue
            a.build(); b.build()
            for i,j in a.tree.overlap(b.tree):
                key=(pair,a.materials[i],b.materials[j],broad)
                if key not in errors:
                    errors[key]=[0,set(),np.round(a.xyz[a.faces[i]].mean(axis=0),4).tolist()]
                errors[key][0]+=1
                errors[key][1].add(number)
for key,(count,frames,pos) in errors.items():
    print("Intersection",key,"triangles",count,"poses",sorted(frames)[:5],"first point",pos)
print("Checked",tested,"module pairs in",len(suite["poses"]),"poses.",len(errors),"intersecting material pairs.")
assert tested>0 and len(suite["poses"])==98 and not errors, "Review clothing contacts"

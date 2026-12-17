extends RefCounted
## A whole rigid component (dash, steering wheel or door) is a single draw.
## Rounded fascias are defined from the driver's side of the component.
const MATERIAL=preload("res://scripts/car_trim.gdshader")
var points:=PackedVector3Array()
var colors:=PackedColorArray()
var indices:=PackedInt32Array()
var frame:=Transform3D.IDENTITY

func place(at:Vector3,tilt:=0.,yaw:=0.,spin:=0.) -> void:
	frame=Transform3D(Basis.from_euler(Vector3(tilt,yaw,spin)),at)

func vertex(p:Vector3,paint:Color) -> void:
	points.append(frame*p)
	colors.append(paint)

func bridge(a:int,b:int,n:int) -> void:
	for i in n:
		var j:=(i+1)%n
		indices.append_array(PackedInt32Array([a+i,b+i,b+j,a+i,b+j,a+j]))

func face(first:int,n:int) -> void:
	for i in range(1,n-1):
		indices.append_array(PackedInt32Array([first,first+i,first+i+1]))

func panel(at:Vector3,span:Vector3,paint:Color,r:=.01,bevel:=.003,steps:=3) -> void:
	# 'at' lies on the front face. Depth runs toward the windshield.
	var h:=span*.5
	r=minf(r,minf(h.x,h.y)*.998)
	bevel=minf(bevel,minf(r*.98,h.z*1.5))
	var start:=points.size()
	var n:=(steps+1)*4
	for k in 3:
		var z:float=[-span.z,-bevel,0.][k]
		var radius:=r if k<2 else r-bevel
		for corner in 4:
			var x:float=(h.x-r)*(1. if corner==0 or corner==3 else -1.)
			var y:float=(h.y-r)*(1. if corner<2 else -1.)
			for i in steps+1:
				var a:=(corner+float(i)/steps)*PI*.5
				vertex(at+Vector3(x+cos(a)*radius,y+sin(a)*radius,z),paint)
		if k>0:bridge(start+(k-1)*n,start+k*n,n)
	face(start,n)
	face(start+2*n,n)

func plate(at:Vector3,w:float,h:float,d:float,c:Color,r:=.009) -> void:
	panel(at,Vector3(w,h,d),c,r,minf(.003,d*.45),2)

func tube(from:Vector3,to:Vector3,radius:float,paint:Color,sides:=8) -> void:
	var axis:=(to-from).normalized()
	var u:=axis.cross(Vector3.UP if absf(axis.y)<.95 else Vector3.RIGHT).normalized()*radius
	var v:=axis.cross(u)
	var start:=points.size()
	for p:Vector3 in [from,to]:
		for i in sides:
			var a:=i*TAU/sides
			vertex(p+u*cos(a)+v*sin(a),paint)
	bridge(start,start+sides,sides)
	face(start,sides)
	face(start+sides,sides)

func sweep(path:PackedVector3Array,profile:PackedVector2Array,paint:Color) -> void:
	# Profile X is radial to the path in the XY plane. Y is relief.
	var start:=points.size()
	var n:=profile.size()
	for i in path.size():
		var t:Vector3=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var normal:=Vector3(t.y,-t.x,0.)
		for q in profile:vertex(path[i]+normal*q.x+Vector3.BACK*q.y,paint)
		if i>0:bridge(start+(i-1)*n,start+i*n,n)
	face(start,n)
	face(start+(path.size()-1)*n,n)

func rim(radius:float,thickness:float,z:float,col:Color,a0:=-PI,a1:=PI,steps:=56,sides:=12) -> void:
	var path:=PackedVector3Array()
	for i in steps+1:
		var a:=lerpf(a0,a1,float(i)/steps)
		path.append(Vector3(sin(a)*radius,cos(a)*radius,z))
	var cut:=PackedVector2Array()
	for i in sides:cut.append(Vector2.from_angle(TAU*i/sides)*thickness)
	sweep(path,cut,col)

func build(parent:Node3D,material:ShaderMaterial,title:String) -> MeshInstance3D:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	var geometry:=ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node:=MeshInstance3D.new()
	node.name=title
	node.mesh=geometry
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override=material
	parent.add_child(node)
	return node

extends "res://scripts/service_props.gd"
## Studio gauge. The bottom cap sits on Y=0. Both tips are inside the
## measured length, so copies can be stacked without accumulating error.
const INCH:=.0254
const LENGTH:=36.*INCH
const INK:="18374d"
const RED:="a83e25"
const BRASS:="cb8340"
const Wardrobe=preload("res://runtime3d/wardrobe.gd")
const Face=preload("res://scripts/face_hint.gd")

# Upright digits cut directly into the coloured mesh, even in a GLB export.
const DIGITS:=[63,6,91,79,102,109,125,7,127,111]
func _digit(value:int,x:float,y:float,color:String) -> void:
	for bit in 7:
		if not (DIGITS[value] & (1<<bit)):continue
		var dx:float=[0,1,1,0,-1,-1,0][bit]*.00205
		var dy:float=[2,1,-1,-2,-1,1,0][bit]*.00235
		var half:=Vector3(.00248,.00049,.0001) if bit in [0,3,6] else Vector3(.00049,.00232,.0001)
		_part("box",Vector3(x+dx,y+dy,.00469),half,color)

func model() -> MeshInstance3D:
	var ruler:=MeshInstance3D.new()
	ruler.name="Yardstick"
	if not meshes.has("yard"):
		_start()
		_part("box",Vector3.UP*LENGTH*.5,Vector3(.021,LENGTH*.5-.004,.0045),"f4cd77")
		for level in [.002,LENGTH-.002]:
			_part("box",Vector3.UP*level,Vector3(.021,.002,.0048),BRASS)
			for x in [-.014,.014]:
				_part("button",Vector3(x,level,.00485),Vector3(.0012,.0002,.0012),INK,Vector3(PI*.5,0,0))
		for i in range(1,144):
			var height:=i*INCH*.25
			var length:=.014 if i%4==0 else .009 if i%2==0 else .005
			var color:=RED if i%12==0 else INK
			for side in [-1.,1.]:
				_part("box",Vector3(side*(.021-length*.5),height,.0046),Vector3(length*.5,.00063 if i%4==0 else .00031,.0001),color)
			if i%4==0:
				var num:=roundi(i*.25)
				if num>=10:_digit(floori(num*.1),-.0034,height,color)
				_digit(num%10,.0034 if num>=10 else 0.,height,color)
		# Foot marks on the reverse face span the full width.
		for i in range(1,36):
			var foot:=i%12==0
			_part("box",Vector3(0,i*INCH,-.0046),Vector3(.021 if foot else .008,.002 if foot else .0006,.0001),RED if foot else INK)
		_finish("yard")
	ruler.mesh=meshes.yard
	return ruler

# Use posed skin vertices. The source bounds miss the styled head scale.
static func body(actor:Node3D) -> Vector2:
	var low:=INF
	var high:=-INF
	for part:MeshInstance3D in actor.find_children("*","MeshInstance3D",true,false):
		if not part.skin or not part.is_visible_in_tree():continue
		var rig:Skeleton3D=part.get_node(part.skeleton)
		var bones:Array[Transform3D]=[]
		for i in part.skin.get_bind_count():
			var bone:=rig.find_bone(part.skin.get_bind_name(i))
			if bone<0:bone=part.skin.get_bind_bone(i)
			bones.append(rig.global_transform*rig.get_bone_global_pose(bone)*part.skin.get_bind_pose(i))
		for i in part.mesh.get_surface_count():
			var arrays:=part.mesh.surface_get_arrays(i)
			var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var joints:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
			var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
			var stride:=8 if part.mesh.surface_get_format(i)&Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
			for j in vertices.size():
				var y:=0.
				for k in stride:
					var b:=j*stride+k
					if weights[b]>0.:y+=weights[b]*(bones[joints[b]]*vertices[j]).y
				high=maxf(high,y-actor.global_position.y)
				low=minf(low,y-actor.global_position.y)
	return Vector2(low,high)

static func eye(actor:Node3D) -> float:
	# Centre between the irises in the portrait's authored rest space.
	var eyes:=Wardrobe.PORTRAIT_ORIGIN+Vector3(0,.003,.105)
	return (Face.head_pose(actor)*eyes).y-actor.global_position.y

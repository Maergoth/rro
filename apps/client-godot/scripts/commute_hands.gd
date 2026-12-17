extends RefCounted
## A closed grip fitted to the tube, skinned to the driver's existing bones.
## The restaurant rig's tray hand is open and has a different thumb socket.
## Build both arms once on entry. Steering only changes the skeleton pose.
const SEGMENTS:=12
var positions:=PackedVector3Array()
var normals:=PackedVector3Array()
var texcoords:=PackedVector2Array()
var bones:=PackedInt32Array()
var weights:=PackedFloat32Array()
var triangles:=PackedInt32Array()
var skin:=Skin.new()
var offset:=0

func ring(center:Vector3,width:Vector3,depth:Vector3,blend:float,start:=false) -> void:
	var base:=positions.size()
	for j in SEGMENTS:
		var a:=TAU*j/SEGMENTS
		var vertex:=center+width*cos(a)+depth*sin(a)
		positions.append(vertex)
		normals.append((width*cos(a)/width.length_squared()+depth*sin(a)/depth.length_squared()).normalized())
		texcoords.append(Vector2(vertex.x-.49*vertex.z,-vertex.y+.16*vertex.z)/.1856)
		bones.append_array(PackedInt32Array([offset,offset+1,0,0]))
		weights.append_array(PackedFloat32Array([1.-blend,blend,0.,0.]))
		if start:continue
		var u:=base+j
		var v:=base+(j+1)%SEGMENTS
		triangles.append_array(PackedInt32Array([u-SEGMENTS,v-SEGMENTS,u,u,v-SEGMENTS,v]))

# Sweep tapered sections through the joints, keeping the nail side aligned
# as each fingertip comes back beneath the handle.
func digit(frame:Transform3D,path:PackedVector3Array,radii:PackedFloat32Array) -> void:
	var lateral:=Vector3.BACK
	for i in path.size():
		var axis:=(path[mini(i+1,path.size()-1)]-path[maxi(0,i-1)]).normalized()
		lateral=lateral.slide(axis).normalized()
		var r:=radii[i]
		ring(frame*path[i],frame.basis*lateral*r,frame.basis*lateral.cross(axis)*r*.92,1.,i==0)

func lever_finger(frame:Transform3D,z:float,pressure:float) -> void:
	# The lever is hinged inboard. Its travel is greater at the middle
	# finger. Preserve finger length by lifting the knuckle during the pull.
	var travel:=(.084-absf(z))*tan(.06+.31*pressure)
	var x:=.133-travel
	var lift:=pressure*.012
	digit(frame,PackedVector3Array([
		Vector3(.05,-.003,z),Vector3(.067,-.004,z),Vector3(.083,-.006-lift*.58,z),
		Vector3(.098-travel*.3,-.004-lift,z),Vector3(x-.013,.003-lift*.4,z),
		Vector3(x,.011,z),Vector3(x+.011,.016,z),Vector3(x+.016,.026,z),
		Vector3(x+.014,.037,z),Vector3(x+.007,.045,z),Vector3(x,.046,z)]),
		PackedFloat32Array([.009,.010,.009,.010,.009,.009,.008,.008,.007,.006,.001]))

func arm(actor,side:String,s:float,axes:Basis,bike:bool,pressure:=0.) -> void:
	var fore:Transform3D=actor.rests["Forearm"+side]
	var hand:Transform3D=actor.rests["Hand"+side]
	offset=skin.get_bind_count()
	skin.add_bind(actor.bind["Forearm"+side][0],fore.affine_inverse())
	skin.add_bind(actor.bind["Hand"+side][0],hand.affine_inverse())
	var wrist:=hand.origin
	var bone:=wrist-fore.origin
	var radial:=Basis(Quaternion(axes.x,bone.normalized()))*axes
	# Keep the sleeve overlap. Blend across the wrist instead of pivoting
	# two separate rigid pieces against one another.
	for cut in [Vector3(-.08,.002,0),Vector3(-.055,.034,0),Vector3(.01,.048,0),
			Vector3(.14,.051,0),Vector3(.35,.045,0),Vector3(.64,.032,0),
			Vector3(.86,.026,0),Vector3(.96,.024,.17),Vector3(1.,.024,.5)]:
		ring(fore.origin+bone*cut.x,radial.z*cut.y,radial.y*cut.y*.91,cut.z,cut.x<-.07)
	var frame:=Transform3D(axes,wrist)
	# Local X runs from wrist to knuckles, Y closes the fingers, Z spans the grip.
	for cut in [Vector4(.012,-.001,.026,.021),Vector4(.029,-.002,.034,.020),
			Vector4(.049,-.005,.038,.017),Vector4(.064,-.004,.038,.014),
			Vector4(.075,-.002,.034,.009),Vector4(.079,.001,.028,.003)]:
		ring(frame*Vector3(cut.x,cut.y,0.),axes.z*cut.z,axes.y*cut.w,.83 if cut.x<.02 else 1.)
	for j in 4:
		var path:=PackedVector3Array()
		var z:float=(j-1.5)*.0186*s
		if bike and j<2:
			lever_finger(frame,z,pressure)
			continue
		var radius:=.028 if bike else .030
		var span:float=[3.23,3.46,3.28,2.83][j]
		var r:float=[.010,.0102,.0097,.0086][j]
		var size:=PackedFloat32Array()
		for k in 12:
			var arc:=lerpf(-.46,span,float(k)/11.)
			var y:=.029-cos(arc)*radius
			if not bike:y+=z*z/(2.*.189)
			path.append(Vector3(.067+sin(arc)*radius,y,z*(1.-.08*smoothstep(1.6,3.5,arc))))
			var taper:float=[.9,1.04,1.,.95,.9,.94,.88,.84,.86,.78,.61,.09][k]
			size.append(r*taper)
		digit(frame,path,size)
	# Thumb opposes the four fingers on the inboard side of each grip.
	digit(frame,PackedVector3Array([Vector3(.011,.003,-.013*s),Vector3(.019,.008,-.022*s),
		Vector3(.026,.013,-.031*s),Vector3(.032,.021,-.04*s),Vector3(.036,.032,-.045*s),
		Vector3(.043,.045,-.046*s),Vector3(.055,.055,-.043*s),Vector3(.066,.059,-.038*s),
		Vector3(.071,.059,-.036*s)]),PackedFloat32Array([.013,.016,.016,.014,.012,.012,.011,.008,.001]))

func fit(actor,left:Basis,right:Basis,bike:bool) -> MeshInstance3D:
	if actor.grips.size()!=2:return null
	arm(actor,"_L",1.,left,bike)
	arm(actor,"_R",-1.,right,bike)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=positions
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=texcoords
	arrays[Mesh.ARRAY_BONES]=bones
	arrays[Mesh.ARRAY_WEIGHTS]=weights
	arrays[Mesh.ARRAY_INDEX]=triangles
	var mesh:=ArrayMesh.new()
	var shapes:Array[Array]=[]
	if bike:
		var pressed:=new()
		pressed.arm(actor,"_L",1.,left,true,1.)
		pressed.arm(actor,"_R",-1.,right,true,1.)
		var shape:=[]
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX]=pressed.positions
		shape[Mesh.ARRAY_NORMAL]=pressed.normals
		mesh.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
		mesh.add_blend_shape("Brake")
		shapes.append(shape)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,shapes)
	var hands:=MeshInstance3D.new()
	hands.name="DrivingHands"
	hands.mesh=mesh
	hands.skin=skin
	hands.material_override=actor.grips[0][0].get_active_material(0)
	actor.rig.add_child(hands)
	for pair in actor.grips:pair[0].hide()
	return hands

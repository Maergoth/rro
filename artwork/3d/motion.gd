extends RefCounted
## Targets are in the neutral character's metres, facing +Z. Attachments are rigid
## children of the wrist. Solve the two arm links without moving the shoulders.
const PAPERS := ["I004","I006","I007","I010","I011","I013","I017","I040","I041"]
const FOOD_TOOLS := ["I028","I030","I034","T001"]
const INCLINE := {"I028":62.0,"I030":47.0,"I034":45.0,"T001":45.0,"I019":67.0}
const GRIP := Vector3(.202264,.783,.1015)

static func palm(sign_x: float) -> Vector3:
	return Vector3(GRIP.x*sign_x,GRIP.y,GRIP.z)

static func bind(actor: Node3D, key: String, socket: String, part: MeshInstance3D, rest: Transform3D) -> void:
	part.transform=rest.affine_inverse()
	if not socket.begins_with("Hand") or key in ["I025","I037"]:return
	var side:=1.0 if socket=="Hand_L" else -1.0
	var pivot:=palm(side)
	var target:=pivot
	var tilt:=float(INCLINE.get(key,0))
	var spin:=0.0
	if key in PAPERS:
		# Outer edge rests in the palm, clear of the chest.
		pivot=Vector3(side*.278,.746,.155)
		tilt=40
		spin=side*7
	elif key in ["I018","I022","I023","I029","I042"]:
		pivot=Vector3(side*.218,.75,.181)
		tilt=58 if key in ["I022","I023","I042"] else 24
	var basis:=Basis(Vector3.UP,deg_to_rad(spin))*Basis(Vector3.RIGHT,deg_to_rad(tilt))
	part.transform=rest.affine_inverse()*Transform3D(basis,target-basis*pivot)
	actor.set_meta(socket,key)

static func apply_delta(rig: Skeleton3D, idx: int, orientation: Basis) -> void:
	var p:=rig.get_bone_global_pose(idx)
	p.basis=orientation*rig.get_bone_global_rest(idx).basis
	rig.set_bone_global_pose(idx,p)

static func arm(rig: Skeleton3D, side: String, target: Vector3, hand_rotation: Basis) -> Vector3:
	var sign_x:=1.0 if side=="_L" else -1.0
	var a:=rig.find_bone("UpperArm"+side)
	var b:=rig.find_bone("Forearm"+side)
	var c:=rig.find_bone("Hand"+side)
	var shoulder:=rig.get_bone_global_pose(a).origin
	var upper:=rig.get_bone_global_rest(b).origin-rig.get_bone_global_rest(a).origin
	var lower:=rig.get_bone_global_rest(c).origin-rig.get_bone_global_rest(b).origin
	var offset:=hand_rotation*(palm(sign_x)-rig.get_bone_global_rest(c).origin)
	var reach:=target-offset-shoulder
	var axis:=reach.normalized()
	var dist:=clampf(reach.length(),absf(upper.length()-lower.length())+.001,upper.length()+lower.length()-.0001)
	var projected:=(upper.length_squared()-lower.length_squared()+dist*dist)/(2.0*dist)
	var altitude:=sqrt(maxf(0,upper.length_squared()-projected*projected))
	var pole:=Vector3(sign_x*.69,-.79,-.69).slide(axis).normalized()
	var elbow:=projected*axis+altitude*pole
	apply_delta(rig,a,Basis(Quaternion(upper.normalized(),elbow.normalized())))
	apply_delta(rig,b,Basis(Quaternion(lower.normalized(),(axis*dist-elbow).normalized())))
	apply_delta(rig,c,hand_rotation)
	return rig.get_bone_global_pose(c).origin+offset

static func orientation(pitch: float, yaw:=0.0, roll:=0.0) -> Basis:
	return Basis(Vector3.UP,deg_to_rad(yaw))*Basis(Vector3.RIGHT,deg_to_rad(pitch))*Basis(Vector3.BACK,deg_to_rad(roll))

static func carry(actor: Node3D, clip: String, t: float) -> void:
	if clip not in ["Walk","Idle"]:return
	if not actor.has_meta("Hand_R") and not actor.has_meta("Hand_L"):return
	var rig:=actor.find_child("Skeleton3D",true,false) as Skeleton3D
	for side in ["_L","_R"]:
		var key: String=actor.get_meta("Hand"+side,"")
		if key.is_empty():continue
		var x:=1.0 if side=="_L" else -1.0
		var swing:=sin(TAU*t)*x*(.026 if clip=="Walk" else .005)
		var aim:=Vector3(x*.261,.862+swing*.55,.176)
		var pose:=orientation(-27,x*9)
		if key in PAPERS:
			aim=Vector3(x*.227,.933+swing*.6,.291)
			pose=orientation(-61,x*8)
		elif key=="I019":
			aim=Vector3(.31,.96+swing*.38,.272)
			pose=orientation(-67)
		elif key=="I028":
			aim=Vector3(-.302,.82+swing*.41,.159+swing)
			pose=orientation(-13,-24)
		elif key in FOOD_TOOLS:
			aim=Vector3(x*.266,.92+swing*.55,.234+swing)
			pose=orientation(-43,x*12)
		elif key in ["I022","I023","I042"]:
			aim=Vector3(x*.28,.92+swing*.5,.24)
			pose=orientation(-49,x*12)
		arm(rig,side,aim,pose)
		if key=="T001":jaws(actor,.5)

static func jaws(actor: Node3D, open: float) -> void:
	var tip:=actor.find_child("T001_Tine",true,false) as Node3D
	if not tip:return
	var pivot:=palm(-1)+Vector3(0,0,-.0615)
	var rot:=Basis(Vector3.UP,lerpf(-.048,.20,clampf(open,0,1)))
	tip.transform=Transform3D(rot,pivot-rot*pivot)

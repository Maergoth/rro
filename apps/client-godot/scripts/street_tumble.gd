extends RefCounted
## A short, local Verlet ragdoll. The fitted skeleton keeps its outfit,
## proportions and animation owner. Only the impact needs to cross the wire.
const STEP:=1./90.
const RISE:=1.55
const END:=2.85
const LIMBS:=[["UpperArm","Forearm","Hand"],["Thigh","Shin","Foot"]]
var joints:=PackedVector3Array()
var previous:=PackedVector3Array()
var links:Array[Vector3]=[]
var bones:Array[String]=[]
var base:Vector3
var seconds:=0.
var ground
var floor_y:float
var last:=Vector2.ZERO

func link(a:int,b:int) -> void:
	links.append(Vector3(a,b,joints[a].distance_to(joints[b])))

func launch(g:Dictionary,heading:Vector2,speed:float,terrain) -> void:
	var actor=g.body
	var root:Node3D=g.node
	base=root.position
	ground=terrain
	floor_y=base.y
	last=Vector2(base.x,base.z)
	bones=["Pelvis","Head"]
	for side in ["_L","_R"]:
		for chain:Array in LIMBS:
			for bone:String in chain:bones.append(bone+side)
	var push:=Vector3(heading.x,0.,heading.y)
	var side_spin:=push.cross(Vector3.UP)*(1. if hash(g.id)%2 else -1.)
	var force:=clampf(speed/14.,.3,1.)
	for i in bones.size():
		var j:String=bones[i]
		var at:Vector3=actor.rig.get_bone_global_pose(actor.bind[j][0]).origin
		var point:Vector3=root.transform*(actor.transform*at)
		var kick:=push*(1.5+force*(5.2-3.8*at.y))+Vector3.UP*(1.5+force*3.2)
		kick+=side_spin*(.36+force*(at.y-.55)*1.55)
		if i in [4,10]:kick+=Vector3.UP*1.4+side_spin*(2. if i==4 else -2.)
		joints.append(point)
		previous.append(point-kick*STEP)
	link(0,1)
	for start in [2,5,8,11]:
		link(0,start)
		link(1,start)
		link(start,start+1)
		link(start+1,start+2)
	# Brace shoulders and hips. Arms and legs remain free to swing.
	for pair in [[2,8],[5,11],[2,5],[8,11],[2,11],[8,5]]:link(pair[0],pair[1])

func integrate() -> void:
	var p:=Vector2(joints[0].x,joints[0].z)
	if ground and p.distance_squared_to(last)>.04:
		floor_y=clampf(ground.height_at(p),base.y-.6,base.y+.6)
		last=p
	for i in joints.size():
		var v:=(joints[i]-previous[i])*.992
		previous[i]=joints[i]
		joints[i]+=v+Vector3.DOWN*(9.81*STEP*STEP)
	for repeat in 5:
		for bar:Vector3 in links:
			var a:=int(bar.x)
			var b:=int(bar.y)
			var d:=joints[b]-joints[a]
			var correction:=d*.5*(1.-bar.z/maxf(.00001,d.length()))
			joints[a]+=correction
			joints[b]-=correction
		for i in joints.size():
			var floor_height:=floor_y+(.154 if i<2 else .073)
			if joints[i].y<floor_height:
				var drift:=joints[i]-previous[i]
				joints[i].y=floor_height
				drift.y=-minf(0.,drift.y)*.27
				previous[i]=joints[i]-drift*.74

func show_pose(g:Dictionary,t:float) -> void:
	while seconds+STEP<=minf(t,RISE):
		integrate()
		seconds+=STEP
	var actor=g.body
	var root:Node3D=g.node
	var standing:=root.transform
	var rise:=smoothstep(RISE,END,t)
	var up:=joints[0].direction_to(joints[1])
	var right:=(joints[2]-joints[8]).slide(up).normalized()
	if right.length_squared()<.9:return
	var frame:=Basis(right,up,right.cross(up)).orthonormalized()
	var pivot:Vector3=actor.rests.Pelvis.origin*actor.scale
	var landed:=Transform3D(frame,joints[0]-frame*pivot)
	root.transform=landed.interpolate_with(standing,rise)
	# Lift the feet as the torso rolls upright, then settle into a crouch.
	var support:=sin(PI*rise)
	# The landing can be on a kerb or bank. Blend back to the path
	# height with the rest of the pose so we never drop on handoff.
	var support_y:=lerpf(floor_y+.015,standing.origin.y,rise)
	root.position.y=maxf(root.position.y,support_y-pivot.y*(1.-root.basis.y.y))
	actor.pose(0,0.)
	for start in [2,5,8,11]:
		for i in range(start,start+2):
			var bone:=bones[i]
			var neutral:Vector3=actor.rests[bones[i+1]].origin-actor.rests[bone].origin
			var axis:=frame.transposed()*joints[i].direction_to(joints[i+1])
			if axis.is_zero_approx():continue
			var aligned:=Basis(Quaternion(neutral.normalized(),axis))
			var bend:=Basis.IDENTITY
			if start in [5,11]:bend=Basis(Vector3.RIGHT,(-.74 if i==start else .77)*support)
			actor.orient(bone,aligned.slerp(bend,rise))
	actor.swing_joint("Spine",Basis(Vector3.RIGHT,.42*support))
	actor.swing_joint("Head",Basis(Vector3.RIGHT,-.17*support))

extends RefCounted
## One nearby driver's right hand. The dispenser owns the connector and
## the hose. Follow its actual rubber grip, even on a raised forecourt.
const Actor=preload("res://runtime3d/wardrobe.gd")
const Handle=preload("res://scripts/dispenser_handle.gd")
const CENTER:=Vector3(0.,-.106,.266)
const FINGERS:=Vector3(-.946,.259,.321)
const CURL:=Vector3(.25,.97,-.05)
const POLE:=Vector3(-.56,-.89,-.29)
static var wrist:=Actor.palm_frame(FINGERS,CURL).transposed()

var weight:=0.
var seated:=0.
var waiting:=0.
var insert:=0.
var rest:=false
var grip:=Transform3D.IDENTITY
var fingers_mesh:MeshInstance3D
var curl_index:=0
var idle_curl:=0.

func curl_fingers(actor:Actor,amount:float) -> void:
	if not fingers_mesh:
		for hand in actor.grips:
			# The authored right hand lies on the negative side in bind space.
			if hand[0].get_aabb().get_center().x<0.:
				fingers_mesh=hand[0]
				curl_index=hand[1]
				idle_curl=fingers_mesh.get_blend_shape_value(curl_index)
				break
	if fingers_mesh:fingers_mesh.set_blend_shape_value(curl_index,lerpf(idle_curl,.84,amount))

# Run after the ordinary walk pose. Blend joint rotations so neither link
# can stretch and the idle stride can take over after the connector seats.
func animate(actor:Actor,h:Handle,dt:float) -> bool:
	var rig:=actor.rig
	var docking:=is_instance_valid(h) and h.socket_open
	if not is_instance_valid(h):
		rest=true
	else:
		var goal:=rig.global_transform.affine_inverse()*h.global_transform*h.pose
		var center:=goal*CENTER
		goal.basis=goal.basis.orthonormalized()
		goal.origin=center
		if docking:
			# A socket update can arrive ahead of the interpolated walker.
			# Wait for the approach. Never reach backwards through a body.
			waiting+=dt
			if center.z<.05 or center.z>.68 or absf(center.x)>.26:
				if waiting>=1.4:rest=true
				if weight<=0.:return not rest
			else:
				insert=move_toward(insert,1.,dt/.16)
				grip=grip.interpolate_with(goal,insert) if weight>0. else goal
				if weight>=1. and insert>=1.:seated+=dt
				if seated>=.14:rest=true
		else:
			grip=goal
			insert=0.
			seated=0.
			waiting=0.
			rest=false
	weight=move_toward(weight,0. if rest else 1.,dt/.18)
	var w:=smoothstep(0.,1.,weight)
	curl_fingers(actor,w)
	if weight<=0.:return false
	if docking and insert>0.:
		var bend:=smoothstep(0.,1.,insert)*w
		var lean:=clampf(.53+(.93-grip.origin.y)*1.4,.35,.77)
		actor._add_rotation("Spine",Basis(Vector3.RIGHT,lean*bend))
		actor._add_rotation("Head",Basis(Vector3.RIGHT,.08*bend))
	var fingers:Vector3=-grip.basis.z
	var shaft:Vector3=(grip.basis*Vector3(0.,.193,-.045)).normalized()
	fingers=fingers.slide(shaft).normalized()
	var curl:=shaft.cross(fingers)
	var spin:=Basis(fingers,curl,shaft)*wrist
	var shoulder:=rig.get_bone_global_pose(actor.bind.UpperArm_R[0]).origin
	var upper:Vector3=actor.rests.Forearm_R.origin-actor.rests.UpperArm_R.origin
	var lower:Vector3=actor.rests.Hand_R.origin-actor.rests.Forearm_R.origin
	var reach:=grip.origin-fingers*.072-curl*.036-shoulder
	var axis:=reach.normalized()
	var distance:=clampf(reach.length(),absf(upper.length()-lower.length())+.001,upper.length()+lower.length()-.001)
	var along:=(upper.length_squared()-lower.length_squared()+distance*distance)/(2.*distance)
	var elbow:=axis*along+POLE.slide(axis).normalized()*sqrt(maxf(0.,upper.length_squared()-along*along))
	var a:=rig.get_bone_pose_rotation(actor.bind.UpperArm_R[0])
	var b:=rig.get_bone_pose_rotation(actor.bind.Forearm_R[0])
	var c:=rig.get_bone_pose_rotation(actor.bind.Hand_R[0])
	actor.orient("UpperArm_R",Basis(Quaternion(upper.normalized(),elbow.normalized())))
	actor.orient("Forearm_R",Basis(Quaternion((spin*lower).normalized(),(axis*distance-elbow).normalized()))*spin)
	actor.orient("Hand_R",spin)
	if w<1.:
		blend(rig,actor.bind.UpperArm_R[0],a,w)
		blend(rig,actor.bind.Forearm_R[0],b,w)
		blend(rig,actor.bind.Hand_R[0],c,w)
	return true

static func blend(rig:Skeleton3D,index:int,walking:Quaternion,w:float) -> void:
	rig.set_bone_pose_rotation(index,walking.slerp(rig.get_bone_pose_rotation(index),w))

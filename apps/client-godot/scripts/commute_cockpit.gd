extends Node3D
## A headless version of the selected character rides in the vehicle's
## coordinate system. The bike crank and steering controls drive the limbs.
const ACTOR_SCALE:float=preload("res://scripts/world_scale.gd").ACTOR
const Wardrobe=preload("res://runtime3d/wardrobe.gd")
const Appearance=preload("res://runtime3d/appearance.gd")
const Bike=preload("res://scripts/commute_bicycle.gd")
var cycle_model:Bike
var actor:=Wardrobe.new()
var passenger:Wardrobe
var from_right:=false
var breath:=0.
var controls:=Node3D.new()
var cabin_view
var pedals:Array[MeshInstance3D]=[]
var wheels:Array[Node3D]=[]
var levers:Array[Node3D]=[]
var hands:MeshInstance3D
var braking:=0.
var prior_speed:=0.
var bike:=false
var angle:=0.
var phase:=0.
var eye:=Vector3.ZERO
var seat_height:=0.
const ROAD_PITCH:=-.025
var previous_yaw:=0.


var style:Dictionary
var ids:PackedStringArray

static func visible_outfit(character:Dictionary,local:bool) -> Dictionary:
	var look:=Appearance.account(character)
	look.towel=false
	if local:
		look.earrings=false
		look.hair=10
		look.beard=0
	return look

static func parts_for(look:Dictionary,local:bool) -> PackedStringArray:
	var parts:=Wardrobe.outfit(look)
	if local:parts.remove_at(1) # Local face and hair would occlude the camera.
	return parts

func prepare(character:Dictionary,riding:=false) -> PackedStringArray:
	from_right=riding
	style=visible_outfit(character,not riding)
	ids=parts_for(style,not riding)
	add_child(actor)
	add_child(controls)
	return ids

func setup(renderer,cycle:bool,width:float,day:float,view) -> void:
	bike=cycle
	if not actor.rig:actor.setup(renderer.load_art)
	actor.equip(ids)
	actor.style(style)
	hands=preload("res://scripts/commute_hands.gd").new().fit(actor,left_hand.transposed(),right_hand.transposed(),bike)
	if not hands:actor.hold(1.)
	actor.scale=Vector3.ONE*ACTOR_SCALE
	actor.rotation.y=PI
	actor.position.z=.22 if bike else .30
	if bike:
		eye=Vector3(0,1.57,-.035)
		cycle_model=view.exterior_model
		controls.free()
		controls=cycle_model.controls
		pedals=cycle_model.pedals
		wheels=cycle_model.wheels
		levers=cycle_model.levers
		phase=.8
	else:
		position.x=-width*.18
		cabin_view=preload("res://scripts/car_cabin.gd").new()
		add_child(cabin_view)
		cabin_view.setup(view,day)
		# The trim sets the sill height. Suspension travel is relative to
		# that fitted height, including on low coupes and taller vehicles.
		seat_height=position.y
		eye=Vector3(0,minf(1.365,.961+cabin_view.pane_height-.135),.135)
		# The instrument trim sets the final wheel height when fitted.
		controls.position=Vector3(0,.96,-.325)
	pose(0.,0.,0.)

func seat_passenger(renderer,character:Dictionary,fitted:Wardrobe=null) -> void:
	empty_seat()
	passenger=fitted if fitted else Wardrobe.new()
	add_child(passenger)
	passenger.position=Vector3(-position.x*2.,0,.30)
	passenger.scale=Vector3.ONE*ACTOR_SCALE
	passenger.rotation.y=PI
	var look:=visible_outfit(character,from_right)
	var parts:=parts_for(look,from_right)
	if not passenger.rig:passenger.setup(renderer.load_art)
	passenger.equip(parts)
	passenger.style(look)
	pose_passenger()

func empty_seat() -> void:
	if passenger:
		passenger.hide()
		passenger.queue_free()
		passenger=null

func pose_passenger() -> void:
	var p:=passenger
	p.pose(0,0.)
	p.rig.set_bone_pose_position(p.bind.Pelvis[0],Vector3(0,.565/ACTOR_SCALE,0))
	p.orient("Spine",Basis(Vector3.RIGHT,.057+.012*sin(breath)))
	if from_right:p.rig.set_bone_pose_scale(p.bind.Head[0],Vector3.ONE*.001)
	else:
		# Turn toward the driver occasionally, then return to the road.
		var glance:=smoothstep(.49,.97,cos(.43*breath))
		p.orient("Head",Basis(Vector3.UP,.68*glance-.18+.15*sin(breath*.72))*Basis(Vector3.RIGHT,.05*sin(breath)))
	for side:String in ["_L","_R"]:
		var s:=1. if side=="_L" else -1.
		leg(side,Vector3(.13*s,.155,.49)/ACTOR_SCALE,p)
		var dir:=Vector3(-.36*s,-.09,.95)
		p.grip(side,Vector3(.119*s,.637,.292)/ACTOR_SCALE,dir)
		# Roll the forearm with the palm so the wrist does not pinch on
		# the transition from the original tray pose to the passenger's lap.
		var hand:="Hand"+side
		var fore:="Forearm"+side
		var spin:=hand_frame(dir,Vector3.DOWN)*(left_hand if s>0 else right_hand)
		var bone:Vector3=p.rests[hand].origin-p.rests[fore].origin
		var reach:Vector3=p.rig.get_bone_global_pose(p.bind[hand][0]).origin-p.rig.get_bone_global_pose(p.bind[fore][0]).origin
		p.orient(fore,Basis(Quaternion((spin*bone).normalized(),reach.normalized()))*spin)
		p.orient(hand,spin)

func leg(side:String,target:Vector3,person:Wardrobe) -> void:
	var thigh:="Thigh"+side
	var shin:="Shin"+side
	var foot:="Foot"+side
	var hip:Vector3=person.rig.get_bone_global_pose(person.bind[thigh][0]).origin
	var first:Vector3=person.rests[shin].origin-person.rests[thigh].origin
	var second:Vector3=person.rests[foot].origin-person.rests[shin].origin
	var axis:=(target-hip).normalized()
	var d:=clampf(hip.distance_to(target),.08,first.length()+second.length()-.0001)
	var along:=(first.length_squared()-second.length_squared()+d*d)/(2.*d)
	var pole:=Vector3(signf(target.x)*.053,0,1).slide(axis).normalized()
	var knee:=axis*along+pole*sqrt(maxf(0.,first.length_squared()-along*along))
	person.orient(thigh,Basis(Quaternion(first.normalized(),knee.normalized())))
	person.orient(shin,Basis(Quaternion(second.normalized(),(axis*d-knee).normalized())))
	person.orient(foot,Basis.IDENTITY)

func contact_point(sign_x:float) -> Vector3:
	if bike:return Vector3(-sign_x*.246,0.,0.)
	return Vector3(-sign_x*cos(.39),sin(.39),0.)*.189

# The bind pose carries a tray on the right and relaxes the left hand.
# These are the two independent finger and curl axes from wardrobe.py.
static func hand_frame(fingers:Vector3,curl:Vector3) -> Basis:
	var p:=fingers.normalized()
	var f:=curl.slide(p).normalized()
	return Basis(p,f,p.cross(f))

var left_hand:=hand_frame(Vector3(-.032,-.983,.182),Vector3.LEFT).transposed()
var right_hand:=hand_frame(Vector3(-.946,.259,.321),Vector3(.25,.97,-.05)).transposed()

func grip(side:String,s:float,mount:Transform3D) -> void:
	var upper:="UpperArm"+side
	var fore:="Forearm"+side
	var hand:="Hand"+side
	var a:Vector3=actor.rests[fore].origin-actor.rests[upper].origin
	var b:Vector3=actor.rests[hand].origin-actor.rests[fore].origin
	var shoulder:Vector3=actor.rig.get_bone_global_pose(actor.bind[upper][0]).origin
	var point:=contact_point(s)
	var center:=mount*point
	var outward:Vector3=(mount.basis*(Vector3.UP if bike else point)).normalized()
	var forward:Vector3=-mount.basis.z.normalized()
	var tangent:=outward.cross(forward)
	var pole:=Vector3(s*(.42 if bike else .16),-1.,-.28)
	var tilt:=0.
	var fingers:=forward
	var curl:Vector3=-outward
	var elbow:=Vector3.ZERO
	var lower:=Vector3.ZERO
	# Rotate around the tube toward the natural forearm angle, retaining
	# the same contact and an outward elbow through both steering locks.
	for pass_index in 3:
		fingers=forward.rotated(tangent,tilt)
		curl=tangent.cross(fingers)
		var reach:Vector3=center-fingers*.067-curl*.029-shoulder
		var axis:Vector3=reach.normalized()
		var dist:=clampf(reach.length(),absf(a.length()-b.length())+.001,a.length()+b.length()-.001)
		var along:=(a.length_squared()-b.length_squared()+dist*dist)/(2.*dist)
		elbow=axis*along+pole.slide(axis).normalized()*sqrt(maxf(0.,a.length_squared()-along*along))
		lower=axis*dist-elbow
		var natural:=atan2(-lower.dot(outward),lower.dot(forward))
		tilt=clampf(natural,-.045,.045) if bike else clampf(natural,-.95,-.22)
	var spin:=Basis(fingers,curl,tangent)*(left_hand if s>0 else right_hand)
	actor.orient(upper,Basis(Quaternion(a.normalized(),elbow.normalized())))
	actor.orient(fore,Basis(Quaternion((spin*b).normalized(),lower.normalized()))*spin)
	actor.orient(hand,spin)

func pose(dt:float,speed:float,steer:float) -> void:
	angle=move_toward(angle,clampf(steer,-1.,1.),dt*4.)
	if bike:
		phase=fposmod(phase+speed*dt*Bike.CHAIN_RATIO/Bike.RADIUS,TAU)
		# Coasting keeps two fingers resting on the levers. Only braking
		# produces enough deceleration to pull them toward the rubber grips.
		if dt>0.:
			var pressure:=smoothstep(2.8,8.,(prior_speed-absf(speed))/dt)
			braking=move_toward(braking,pressure,dt*8.)
		prior_speed=absf(speed)
		cycle_model.move(dt*speed,phase,-.19*angle,braking)
		if hands:hands.set_blend_shape_value(0,braking)
	else:
		controls.basis=Basis(Vector3.RIGHT,-.29)*Basis(Vector3.BACK,-angle*.72)
	actor.pose(0,0.)
	if from_right:actor.orient("Head",Basis(Vector3.UP,-.33*angle+.06*sin(breath))*Basis(Vector3.RIGHT,.026*sin(breath)))
	else:actor.rig.set_bone_pose_scale(actor.bind.Head[0],Vector3.ONE*.001)
	actor.rig.set_bone_pose_position(actor.bind.Pelvis[0],Vector3(0,.994 if bike else .565,0)/ACTOR_SCALE)
	actor.orient("Spine",Basis(Vector3.RIGHT,.418 if bike else .12))
	var mount:=actor.transform.affine_inverse()*controls.transform
	if bike:mount.origin+=cycle_model.position/ACTOR_SCALE
	for i in 2:
		var sign_x:=1. if i==0 else -1.
		var side:="_L" if i==0 else "_R"
		grip(side,sign_x,mount)
		var ankle:=Vector3(.137*sign_x,.152,.41)/ACTOR_SCALE
		if bike:
			var pedal:=cycle_model.position+pedals[i].position
			ankle=actor.transform.affine_inverse()*(pedal+Vector3(0,.113,.1))
		leg(side,ankle,actor)
	if passenger:
		breath=fposmod(breath+dt*1.8,1000.)
		pose_passenger()

func update(view,dt:float) -> void:
	var steer:float=view.steering
	if view.automatic and dt>.0001:
		steer=wrapf(previous_yaw-view.yaw,-PI,PI)/dt*.84
	previous_yaw=view.yaw
	pose(dt,view.speed,steer)
	if not bike:
		view.handling.suspension(view,dt)
		var chassis:Vector3=view.handling.chassis
		rotation=Vector3(chassis.x,0.,chassis.z)
		position.y=seat_height+chassis.y+position.x*sin(chassis.z)
	var lean:=smoothstep(.38,1.24,-view.pitch)
	view.lens.position=global_transform*(eye+Vector3.FORWARD*lean*(.045 if bike else .098))
	if from_right:view.lens.position+=global_basis.x*(-2.*position.x)
	view.lens.rotation=Vector3(view.pitch,view.car.rotation.y+view.orbit,0)
	if not bike:
		# The driver's neck absorbs some pitch and roll. Keep the head
		# turn relative to the moving cabin when looking out to the side.
		view.lens.basis=Basis(Vector3.UP,view.car.rotation.y)*Basis(Vector3.RIGHT,rotation.x*.46)*Basis(Vector3.BACK,rotation.z*.46)*Basis(Vector3.UP,view.orbit)*Basis(Vector3.RIGHT,view.pitch)
	if cabin_view:cabin_view.update(view,dt)

extends RefCounted
## A local first-person step through the hinge, followed by a turn back to
## the car. Parking and seat release do not wait for the camera. The first
## person model is exchanged for the street shell while looking outwards.
var lens:Camera3D
var cockpit:Node3D
var model:Node3D
var person:Node3D
var cab:Node3D
var start:Vector3
var facing:Vector3
var fov:float
var heading:float
var middle:Vector3
var door:int
var swing:float
var target:Vector3
var final:Vector3
var stride:Vector3
var borrowed:bool
var apron:bool
var across:Vector3
var outdoors:=false

func _init(view,passenger:=false) -> void:
	lens=view.lens
	cockpit=view.cockpit
	model=view.exterior_model
	person=view.cockpit.passenger if passenger else view.cockpit.actor
	cab=view.cockpit.cabin_view
	start=lens.position
	facing=lens.rotation
	fov=lens.fov
	heading=view.car.rotation.y
	middle=view.car.position
	door=1 if passenger else 0
	borrowed=passenger

func prepare(view) -> float:
	if view.blend:view.blend.kill()
	view.veil.hide()
	view.veil.modulate.a=0.
	return prepare_exit(Vector3(view.position_2d.x,view.Walking.EYE,view.position_2d.y),Vector3(view.pitch,view.yaw,0.))

func prepare_exit(eye:Vector3,look:Vector3) -> float:
	target=eye
	final=look
	var right:=Vector3.RIGHT.rotated(Vector3.UP,heading)
	var lateral:float=(target-middle).dot(right)
	apron=absf((target-middle).dot(Vector3.FORWARD.rotated(Vector3.UP,heading)))>2.
	if not apron and absf(lateral)>.2:door=int(lateral>0.)
	# Leave enough room to walk past the wing before turning onto an apron.
	stride=middle+right*(door*2.-1.)*(cab.half+.59)+Vector3.UP*(target.y-middle.y-.025)
	across=target-stride
	across=right*right.dot(across)
	if not apron:stride+=across*.57
	if not cab.open[door]:cab.audio.door(true)
	cab.open[door]=true
	swing=cab.swing[door]
	return 1.96 if apron else 1.15

func sample(t:float) -> void:
	if not is_instance_valid(lens):return
	var side:=door*2.-1.
	var turn:=smoothstep(0.,.32,t)
	var step:=smoothstep(.08,.62,t)
	var dip:=smoothstep(.02,.30,t)
	var rise:=smoothstep(.31,.67,t)
	var settle:=smoothstep(.53,1.,t)
	var release:=smoothstep(.42,.69,t)
	var glance:=heading-side*1.89
	var yaw:=lerp_angle(lerp_angle(facing.y,glance,turn),final.y,settle)
	var pitch:=lerpf(lerpf(facing.x,-.316,dip),final.x,rise)
	lens.fov=lerpf(fov,73.,rise)
	lens.position=start.lerp(stride,step).lerp(target,settle)
	if apron:
		# Round the front corner before crossing onto the garage apron.
		lens.position+=across*(smoothstep(.55,1.,settle)-settle)
	lens.position.y=lerpf(start.y-.12*dip,target.y,rise)+.022*sin(PI*rise)
	lens.rotation=Vector3(pitch,yaw,lerpf(facing.z,0.,turn)+side*.045*(dip-rise))
	if not outdoors and is_instance_valid(cockpit):
		if t>.19 and person:person.hide()
		cab.move_door(door,lerpf(swing,1.,turn)*(1.-release))
		if t>=.65:close()

func close() -> void:
	if outdoors or not is_instance_valid(cockpit):return
	outdoors=true
	cab.latch()
	cockpit.hide()
	if person:person.show()
	if borrowed:
		# A passenger's temporary cockpit is distinct from their own car.
		cockpit.get_parent().queue_free()
	elif is_instance_valid(model):model.show()

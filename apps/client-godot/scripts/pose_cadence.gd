extends RefCounted
## Throttle skeletal work, never locomotion, state transitions or the meal clock.
## One conservative sphere covers heads, hands and any carried tray.
const RADIUS:=1.22
var planes:Array[Plane]=[]
var eye:=Vector3.ZERO
var perspective:=false

func begin(lens:Camera3D) -> void:
	planes=lens.get_frustum()
	perspective=lens.projection==Camera3D.PROJECTION_PERSPECTIVE
	eye=lens.global_position

func due(person:Dictionary,delta:float,active:bool) -> bool:
	var center:Vector3=person.actor.global_position+Vector3.UP*.89
	var distance:=eye.distance_squared_to(center) if perspective else 0.
	var rate:=0 if active else 24
	if distance>100.:rate=24 if active else 12
	elif distance>36.:rate=36 if active else 18
	for plane in planes:
		if plane.distance_to(center)>RADIUS:
			# Keep projected shadows moving, even outside the camera.
			rate=12 if active else 5
			break
	# Refresh immediately on camera turns. Independent actor clocks keep the
	# remaining pose solves spread over frames instead of one expensive burst.
	if person.get("pose_rate",-1)!=rate:
		person.pose_rate=rate
		return true
	if rate==0:return true
	var clock:float=person.clock
	return floori(clock*rate)!=floori((clock-delta)*rate)

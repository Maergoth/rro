extends RefCounted
## Throttle skeletal work, never locomotion, state transitions or the meal clock.
## One conservative sphere covers heads, hands and any carried tray.
const RADIUS:=1.22
const NEAR_HZ:=60
var limit:=NEAR_HZ
var planes:Array[Plane]=[]
var eye:=Vector3.ZERO
var perspective:=false
var distance_squared:=0.

func begin(lens:Camera3D) -> void:
	# Zero means an uncapped renderer. Sample once per crowd each frame
	# so changing the frame limit also updates an ongoing shift.
	var cap:=Engine.max_fps
	limit=mini(NEAR_HZ,cap) if cap>0 else NEAR_HZ
	planes=lens.get_frustum()
	perspective=lens.projection==Camera3D.PROJECTION_PERSPECTIVE
	eye=lens.global_position

func due(person:Dictionary,delta:float,active:bool) -> bool:
	var center:Vector3=person.actor.global_position+Vector3.UP*.89
	distance_squared=eye.distance_squared_to(center) if perspective else 0.
	# Only a seated, settled diner is eligible for the two far tiers.
	# Walks, conversation with the player and the first six metres keep
	# the normal rates. Clocks and serving state advance on every frame.
	var resting:bool=not active and person.get("parked",false)
	var rate:=NEAR_HZ
	if resting and distance_squared>576.:rate=6
	elif resting and distance_squared>256.:rate=8
	elif distance_squared>100.:rate=24 if active else 12
	elif distance_squared>36.:rate=36 if active else 18
	for plane in planes:
		if plane.distance_to(center)>RADIUS:
			# Keep projected shadows moving, even outside the camera.
			rate=12 if active else (2 if resting and distance_squared>100. else 5)
			break
	rate=mini(rate,limit)
	# Refresh immediately on camera turns. Independent actor clocks keep the
	# remaining pose solves spread over frames instead of one expensive burst.
	if person.get("pose_rate",-1)!=rate:
		person.pose_rate=rate
		return true
	# A slow frame needs just one current pose, never a burst of catch-up work.
	if delta*rate>=1.-1e-7:return true
	var clock:float=person.clock
	return floori(clock*rate)!=floori((clock-delta)*rate)

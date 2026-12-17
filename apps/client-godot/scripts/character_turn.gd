extends RefCounted
## Render-only turn in wardrobe space (+Z forward). Keep the actual camera,
## collision and path independent of how quickly the head and feet can turn.
const STEP_ANGLE:=deg_to_rad(38.)
const MAX_TWIST:=deg_to_rad(57.)
const HEAD_SPEED:=deg_to_rad(470.)
const BODY_SPEED:=deg_to_rad(245.)

static func advance(entry:Dictionary,travel:float,delta:float,fixed_hips:=false) -> void:
	var actor:Node3D=entry.actor
	var body:=actor.rotation.y
	var target:Vector2=entry.get("look",Vector2(travel,0.))
	var gaze:float=entry.get("gaze",body)
	var dt:=minf(delta,.06)
	var follow:=1.-exp(-dt*19.)
	var lead:=angle_difference(gaze,target.x)
	gaze=wrapf(gaze+clampf(lead*follow,-dt*HEAD_SPEED,dt*HEAD_SPEED),-PI,PI)
	entry.pitch=lerpf(entry.get("pitch",0.),clampf(target.y,-.64,.51),follow)
	# Once the head crosses the comfortable range, finish that step. A small
	# glance doesn't drag the feet around and the chair always fixes the hips.
	if not fixed_hips:
		var moving:bool=entry.get("travelled",0.)>0.
		var stance:=gaze
		if moving and entry.has("look"):
			# Angle the hips into a sidestep without turning away from the
			# gaze or spinning around when walking backwards.
			stance+=.32*sin(travel-gaze)
		var gap:=angle_difference(body,stance)
		if absf(gap)>STEP_ANGLE or ((moving or not entry.has("look")) and absf(gap)>.001):
			entry.turning=true
		if entry.get("turning",false):
			body+=clampf(gap*(1.-exp(-dt*8.)),-dt*BODY_SPEED,dt*BODY_SPEED)
			actor.rotation.y=body
			if absf(gap)<.01:entry.turning=false
	entry.twist=clampf(angle_difference(body,gaze),-MAX_TWIST,MAX_TWIST)
	# Don't let a fast repeated spin build up a hidden full revolution and
	# suddenly swap which shoulder the visible head is looking over.
	entry.gaze=wrapf(body+entry.twist,-PI,PI)

static func shoulders(twist:float) -> float:
	# The first twenty degrees are all neck. The rib cage helps on wide turns.
	return signf(twist)*maxf(0.,absf(twist)-deg_to_rad(20.))*.28

static func pose(entry:Dictionary,allow_shoulders:=true) -> void:
	var yaw:float=entry.twist
	var pitch:float=entry.pitch
	if absf(yaw)+absf(pitch)<.001:return
	var chest:=shoulders(yaw) if allow_shoulders else 0.
	if chest:entry.actor._add_rotation("Spine",Basis(Vector3.UP,chest))
	var neck:=clampf(yaw-chest,-.83,.83)
	# Leave room for the authored nods and glances of talking staff
	# and guests. Players supply their own gaze, even when carrying a tray.
	if not allow_shoulders and not entry.has("look"):neck=clampf(neck,-.51,.51)
	entry.actor._add_rotation("Head",Basis(Vector3.UP,neck)*Basis(Vector3.RIGHT,-pitch))

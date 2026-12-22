extends "res://scripts/movement.gd"
## Local building views use the collision solver without a network input
## queue. Only the lens interpolates. Placement and visits keep using position.
# Street and room avatars use the same roughly 0.78 scale. Match the standing
# shift lens, including its vertical field of view and near clipping plane.
const EYE:=1.31
const LOOK:=.0026

static func standing_lens(lens:Camera3D) -> void:
	lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	lens.fov=73.
	lens.near=.035

var _phase:=0.
var _anchor:=Vector2.INF
var _eye:=Vector2.ZERO

func snap() -> void:
	_phase=0.
	frame_offset=Vector2.ZERO
	_anchor=position
	_eye=position

func camera_point() -> Vector2:
	# Entrances, stair landings and restored visits can teleport the solver.
	# Mouse look between frames must keep the last interpolated eye point.
	if position!=_anchor:snap()
	return _eye

func advance(direction:Vector2,dt:float) -> bool:
	var previous:=camera_point()
	var idle:=direction.is_zero_approx()
	if idle and frame_offset.is_zero_approx():
		_phase=0.
		return false
	# Accumulate fractions of a tick. Finish the last segment on release
	# even if there is no further input, without submitting another step.
	_phase+=clampf(dt,0.,.1)*HZ
	while _phase>=1.-1e-8:
		var start:Vector2=position
		if not idle:step(direction)
		frame_offset=position-start
		_phase=maxf(0.,_phase-1.)
	_anchor=position
	_eye=position-frame_offset*(1.-_phase)
	# The solver moves one axis at a time. At a very tight corner the
	# diagonal between two valid samples can still intersect a collider.
	if _eye!=position and not allowed(_eye):_eye=position
	return previous!=_eye

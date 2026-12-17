extends SceneTree
## Replay one second of actor time without loading a rig or timing the renderer.
var cadence:=preload("res://scripts/pose_cadence.gd").new()
var lens:=Camera3D.new()
var actor:=Node3D.new()
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func _check(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		failures+=1

func _sample(fps:int,active:bool,phase:float,parked:=false) -> Array[int]:
	var person:={"actor":actor,"clock":phase,"parked":parked}
	var delta:=1./fps
	var frames:Array[int]=[]
	cadence.due(person,delta,active) # Exclude the initial refresh.
	for frame in fps:
		person.clock+=delta
		if cadence.due(person,delta,active):frames.append(frame)
	return frames

func _tier(z:float,moving:int,idle:int,parked:=false) -> void:
	actor.position.z=z
	for cap in [3,30,60,144,0]:
		Engine.max_fps=cap
		cadence.begin(lens)
		for active in [true,false]:
			var rate:=moving if active else idle
			if cap>0:rate=mini(rate,cap)
			# Oversample even the low caps so the input frame rate cannot hide a missed limit.
			for phase in [.001,.012]:
				var count:=_sample(144,active,phase,parked).size()
				_check(count==rate,"z=%s active=%s cap=%d phase=%s: expected %d solves, got %d"%[
					z,active,cap,phase,rate,count])

func run() -> void:
	var saved_cap:=Engine.max_fps
	root.add_child(lens)
	root.add_child(actor)
	lens.position.y=.89 # Level with the center of the actor's bounding sphere.
	_tier(-6.,60,60)
	_tier(-6.1,36,18)
	_tier(-10.,36,18)
	_tier(-10.1,24,12)
	_tier(4.,12,5)
	_tier(-6.,60,60,true)
	_tier(-16.,24,12,true)
	_tier(-16.1,24,8,true)
	_tier(-24.1,24,6,true)
	_tier(-24.1,24,12)
	_tier(18.,12,2,true)

	actor.position.z=-4.
	for active in [true,false]:
		Engine.max_fps=0
		cadence.begin(lens)
		for fps in [30,60]:
			_check(_sample(fps,active,.001).size()==fps,"Skipped a nearby pose at %d FPS"%fps)
		_check(_sample(144,active,.001)!=_sample(144,active,.012),"Actor clocks lost their stagger")

		# No periodic deadline falls in these first few milliseconds.
		var person:={"actor":actor,"clock":.001}
		_check(cadence.due(person,.001,active),"Missing initial pose")
		Engine.max_fps=30
		cadence.begin(lens)
		person.clock+=.001
		_check(cadence.due(person,.001,active),"Live cap change did not refresh the pose")
		lens.rotation.y=PI
		cadence.begin(lens)
		person.clock+=.001
		cadence.due(person,.001,active)
		lens.rotation.y=0.
		cadence.begin(lens)
		person.clock+=.001
		_check(cadence.due(person,.001,active),"Missing first pose back in view")

	Engine.max_fps=saved_cap
	actor.free()
	lens.free()
	if failures==0:print("PASS NPC pose caps, distance tiers, staggered clocks, live changes and camera turns")
	quit(1 if failures else 0)

extends SceneTree
## Exercise the real perspective projection and an animated skull without
## loading a restaurant or connecting to a shift.
const Face=preload("res://scripts/face_hint.gd")

class Room:
	extends Control
	var floor_hud=self
	var iso=self
	var look_yaw:=0.
	var look_pitch:=-.2
	var lens:=Camera3D.new()
	var diners:={"guests":{}}
	var actors:={}
	var snapshot:={}
	var layout:={}
	var eye_calls:=0
	func _eye() -> void:
		eye_calls+=1
		lens.rotation=Vector3(look_pitch,look_yaw,0.)
	func project_to_floor(at:Vector3) -> Vector2:
		return lens.unproject_position(at)*size/Vector2(lens.get_viewport().size)

class Diner:
	extends Node3D
	var rig:=Skeleton3D.new()
	var bind:={"Head":[0]}
	var rests:={"Head":Transform3D.IDENTITY}
	func _ready() -> void:
		add_child(rig)
		rig.add_bone("Head")
		scale=Vector3.ONE*.77

func _initialize() -> void:
	create_timer(5.).timeout.connect(func():quit(1))
	run.call_deferred()

func run() -> void:
	var view:=SubViewport.new()
	view.size=Vector2i(1024,576)
	root.add_child(view)
	var floor_view:=Room.new()
	root.add_child(floor_view)
	floor_view.size=Vector2(1600,850)
	var lens:=floor_view.lens
	view.add_child(lens)
	lens.fov=73.
	lens.position=Vector3(.5,1.31,.5)
	floor_view._eye()
	var eye:=lens.global_position
	var speaker:=preload("res://scripts/order_speaker.gd").new()
	speaker.setup(floor_view,"group",5)
	assert(speaker.update(.1)==Vector2.INF)
	var diner:=Diner.new()
	view.add_child(diner)
	diner.position=Vector3(-.5,-.32,-1.2)
	var guest:={"actor":diner,"leaving":false,"sit":1.,"seat":0}
	floor_view.diners.guests["group/4"]=guest
	var initial:=speaker.update(.01)
	assert(initial.is_finite() and initial.x<700 and not speaker.framed)
	var listening:=floor_view.size*Vector2(.5,.445)
	var reading:=floor_view.size*Vector2(.5,.26)
	var projected:=speaker.update(.25)
	assert(speaker.framed and projected.distance_to(listening)<1.)
	var rotation:=lens.rotation
	for repeat in 8:
		assert(speaker.update(.05,.5).distance_to(listening.lerp(reading,.5))<1.)
		assert(speaker.update(.05,1.).distance_to(reading)<1.)
		assert(is_equal_approx(lens.rotation.y,rotation.y) and lens.rotation.x<rotation.x)
		var steady:=floor_view.eye_calls
		speaker.update(.05,1.)
		assert(floor_view.eye_calls==steady)
		assert(speaker.update(.05).distance_to(listening)<1.)
		assert(lens.rotation.is_equal_approx(rotation))
	var calls:=floor_view.eye_calls
	diner.rig.set_bone_pose_position(0,Vector3.UP*.04)
	var followed:=speaker.update(.05)
	assert(followed.y<projected.y and lens.rotation.is_equal_approx(rotation) and calls==floor_view.eye_calls)
	assert(followed.is_equal_approx(floor_view.project_to_floor(Face.head_pose(diner)*Face.SKULL)))
	speaker.update(.05,1.)
	assert(speaker.update(.05).is_equal_approx(followed))
	guest.trip={}
	assert(speaker.update(.1)==Vector2.INF and not speaker.framed)
	diner.position=Vector3(1.3,-.32,1.6)
	floor_view.actors["player"]={"seat":{"actor":diner}}
	floor_view.snapshot.parties=[{"id":"visit","guestCharacterId":"player"}]
	speaker.setup(floor_view,"visit",1)
	assert(speaker.update(.01)==Vector2.INF)
	speaker.update(.1,.4)
	assert(not speaker.framed)
	assert(speaker.update(.15,1.).distance_to(reading)<1.)
	assert(speaker.update(.05,0.).distance_to(listening)<1.)
	assert(lens.global_position==eye)
	floor_view.layout.walls=[{"openingType":"wall","edge":"west","x":2,"y":2}]
	speaker.setup(floor_view,"visit",1)
	assert(speaker.update(.3)==Vector2.INF and not speaker.framed)
	print("Verified guest and tablet gaze, mid-turn changes, joined seats, head tracking, visiting players and walls.")
	quit()

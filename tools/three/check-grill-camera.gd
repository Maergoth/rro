extends SceneTree
const GrillCamera=preload("res://scripts/grill_camera.gd")

class TestRoom extends Control:
	var iso

class Grill extends RefCounted:
	func center(stove:Node3D,burner:int) -> Vector3:
		if not burner:return stove.to_global(Vector3(0,.9,0))
		return stove.to_global(Vector3(.48*((burner-1)%3-1),.9,-.24 if burner<=3 else .24))

class TestView extends Control:
	var lens:=Camera3D.new()
	var viewport_3d:=SubViewport.new()
	var grill:=Grill.new()
	var placed:={}
	var library:={"index":{"stove":{"footprint":[3,2]}}}
	var walls:=[]
	var interiors:={"high":Node3D.new()}
	var commercial:={"high":Node3D.new()}
	var wall_occluder:=Node3D.new()
	var actors:={}
	var coworkers:={"crew":{}}
	var diners:={"guests":{}}
	var renderer
	var sunlight

	func project_to_floor(anchor:Vector3) -> Vector2:
		return lens.unproject_position(anchor)*size/Vector2(viewport_3d.size)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var room:=TestRoom.new()
	root.add_child(room)
	var view:=TestView.new()
	room.iso=view
	room.add_child(view)
	view.size=Vector2(1200,800)
	view.position=Vector2(30,54)
	view.add_child(view.viewport_3d)
	var world:=view.viewport_3d
	world.size=Vector2i(1800,1200)
	world.add_child(view.lens)
	world.add_child(view.interiors.high)
	world.add_child(view.commercial.high)
	world.add_child(view.wall_occluder)
	var stove:=Node3D.new()
	stove.set_meta("model_key","stove")
	view.placed.a=stove
	world.add_child(stove)
	var wall:=Node3D.new()
	world.add_child(wall)
	view.walls=[[wall]]
	var me:=Node3D.new()
	world.add_child(me)
	me.hide()
	view.actors.me={"actor":me}
	var lens:=view.lens
	lens.fov=73.
	lens.near=.035
	lens.position=Vector3(5,1.31,3)
	lens.rotation=Vector3(-.2,PI/2,0)
	var start:=lens.global_transform
	var camera:=GrillCamera.new()
	for angle in 4:
		stove.rotation.y=angle*PI*.5
		stove.position=Vector3(.75,0,.5)
		var frame:=Rect2(82,200,690,440)
		assert(camera.begin(room,"a",frame))
		camera.update(.18)
		assert(not camera.settled and not lens.global_transform.is_equal_approx(start))
		camera.update(.22)
		assert(camera.settled and not wall.visible and not view.interiors.high.visible)
		assert(not view.commercial.high.visible and not view.wall_occluder.visible)
		assert(camera.point(0).distance_to(frame.get_center())<.2)
		for burner in range(1,7):assert(frame.has_point(camera.point(burner)))
		assert(camera.point(1).x<camera.point(3).x and camera.point(1).y<camera.point(4).y)
		for x in [-.75,.75]:
			for z in [-.5,.5]:
				assert(frame.has_point(view.position+view.project_to_floor(stove.to_global(Vector3(x,.9,z)))))
		camera.finish()
		assert(lens.global_transform.is_equal_approx(start))
		assert(is_equal_approx(lens.fov,73.) and is_equal_approx(lens.near,.035))
		assert(wall.visible and view.interiors.high.visible and not me.visible)
		assert(view.commercial.high.visible and view.wall_occluder.visible)
	assert(not camera.begin(room,"gone",Rect2(0,0,400,300)))
	assert(camera.begin(room,"a",Rect2(0,0,400,300)))
	view.placed.clear()
	camera.update(.1)
	assert(not camera.active and lens.global_transform.is_equal_approx(start))
	room.free()
	print("Grill camera verified at four rotations, including off-center framing and safe teardown.")
	quit()

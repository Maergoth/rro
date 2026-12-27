extends SceneTree
## A live restaurant has one window facing north. Change the interior wall,
## the lens and the active level independently to catch stale sight lines.
const Room=preload("res://scripts/iso_room.gd")
var room:=Room.new()

func _initialize() -> void:
	create_timer(20.).timeout.connect(quit.bind(1))
	run.call_deferred()

func stage(opening:String,divider:="") -> void:
	var edges:=[]
	for i in 16:
		var pane:=opening if i>=6 and i<10 else "solid"
		edges.append({"x":i,"y":0,"edge":"north","wallStyleId":"painted-plaster","openingType":pane})
		edges.append({"x":i,"y":15,"edge":"south","wallStyleId":"painted-plaster","openingType":"solid"})
		edges.append({"x":0,"y":i,"edge":"west","wallStyleId":"painted-plaster","openingType":"solid"})
		edges.append({"x":15,"y":i,"edge":"east","wallStyleId":"painted-plaster","openingType":"solid"})
		if not divider.is_empty():
			var glass:=divider=="glass" and i in [7,8]
			edges.append({"x":i,"y":7,"edge":"south","wallStyleId":"glass-partition" if glass else "oak-panel",
				"openingType":"door" if divider=="door" and i==6 else "solid"})
	room.walls.clear()
	room.passages.clear()
	for child in room.dressing.get_children():child.free()
	room.place_walls(edges)

func check(expected:bool,reason:String) -> void:
	room._check_frontage()
	assert(room.scenery.visible==expected,reason)
	assert(room.lot.visible==expected,"Parked vehicles disagree with the street. "+reason)

func run() -> void:
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.map_size=Vector2(8.,8.)
	stage("window")
	room.set_frontage({},[],[],{"id":"city","width":16,"height":24,"area":"City"})
	room.eye_level(true)
	room.viewport_3d.size=Vector2i(640,640)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.fov=60.
	room.lens.position=Vector3(4.,1.31,6.)
	room.lens.rotation=Vector3.ZERO
	assert(room.scenery._walkers.is_empty() and room.scenery._traffic.is_empty())
	assert(not room.scenery.is_processing())
	check(true,"Window straight ahead")
	room.lens.rotation_degrees.y=36.
	check(true,"A sliver of window remains on screen")
	room.lens.fov=42.
	check(false,"A narrower lens excludes the window")
	room.lens.fov=60.
	room.lens.rotation=Vector3(-1.1,0.,0.)
	check(false,"Looking down at the floor")
	room.lens.rotation=Vector3(0.,PI,0.)
	check(false,"Looking away")
	room.set_meta("loading_phase","shaders")
	check(true,"Prewarm still draws the exterior")
	room.remove_meta("loading_phase")
	check(false,"Prewarm finished")
	room.lens.rotation=Vector3.ZERO
	stage("window","solid")
	check(false,"A full divider blocks the window")
	stage("window","door")
	check(true,"The doorway only reveals one edge")
	stage("door","glass")
	check(true,"Glass does not block a doorway")
	stage("solid","door")
	check(false,"An interior opening alone is not an exit")
	room.lens.position.z=-.1
	check(true,"Camera outside the building")
	room.lens.position.z=6.
	check(false,"Return inside")
	assert(room.street_sight.can_see(room.lens,Vector2(8.,4.),room.WALL_HEIGHT),"A smaller edited floor can move an unmoved camera outside")
	check(false,"Restored floor dimensions")
	var parent:=room.lens.get_parent() as Node3D
	var pose:=room.lens.global_transform
	parent.position+=Vector3(20.,0.,0.)
	room.lens.global_transform=pose
	check(true,"An unchanged camera can be outside after a room transform")
	parent.position-=Vector3(20.,0.,0.)
	room.lens.global_transform=pose
	check(false,"Restored room transform")
	room.eye_level(false)
	assert(room.lot.visible and room.scenery.visible)
	room.set_frontage({},[],[],{"id":"farm","width":16,"height":24,"area":"Rural"})
	assert(not room.scenery.is_processing() and room.scenery._cows.is_empty())
	print("Street sight verified for lens changes, prewarm, glass, doors, dividers, static streets and overhead.")
	room.free()
	quit()

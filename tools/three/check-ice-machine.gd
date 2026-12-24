extends SceneTree
## Uses the same staged library as a live shift. Checks plumbing, spatial
## targets and the physical stock at two independently serviced wells.
const Video=preload("res://scripts/video_settings.gd")
const Water=preload("res://scripts/home_water.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var failures:=0

func _initialize() -> void:
	create_timer(24.).timeout.connect(quit.bind(1))
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		failures+=1

func fixture(id:String,kind:String,x:int,y:int,angle:int=0) -> Dictionary:
	return {"id":id,"definitionId":kind,"x":x,"y":y,"rotation":angle}

func assembly(id:String) -> void:
	var machine=room.ice_machine
	check(machine.object_id==id and machine.unit.get_parent()==room.placed[id],"Unexpected ice host "+id)
	check(room.dressing.find_children("IceMachine","Node3D",true,false).size()==1,"Duplicate machine")
	check(machine.unit.find_children("*","MeshInstance3D",true,false).size()==2,"Unbatched machine")
	check(machine.bounds.end.y<room.WALL_HEIGHT,"Machine above ceiling on "+id)
	check(machine.bounds.has_point(machine.point) and machine.tap_bounds.has_point(machine.tap),"Off-center target "+id)
	check(not machine.bounds.intersects(machine.tap_bounds),"Overlapping tap and ice target "+id)
	machine.run_tap(25.)
	var stream:Node3D=machine.unit.get_node("Flow")
	check((stream.position+Water.TAP*stream.scale).is_equal_approx(machine.outlet),"Stream detached from spout "+id)
	machine.run_tap(25.)
	check(machine.unit.get_node("Flow")==stream,"Duplicate tap")
	machine.stop_tap()
	check(not is_instance_valid(stream),"Tap did not close")

func cubes(well:Node3D) -> int:
	var bin:MeshInstance3D=well.get_node("IceCubes")
	return bin.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() if bin.visible else 0

func wells() -> void:
	var left:Node3D=room.placed.west
	var other:Node3D=room.placed.east
	var state:={"remaining":36,"capacity":36,"crackedAt":0,"hotLeft":0,"loadsLeft":0}
	var snapshot:={"bar":{"ice":{"west":state,"east":{"remaining":17,"capacity":36}}}}
	var full:=cubes(left)
	check(full>0 and full==cubes(other),"New well stock missing")
	var indices:=0
	for count in 37:
		state.remaining=count
		room.bar_art.sync(room,snapshot)
		check(cubes(left)==0 if not count else cubes(left)>indices,"Ice quantity did not change")
		indices=cubes(left)
	check(indices==full and cubes(other)<full and cubes(other)>0,"Independent stock lost")
	var unchanged:=cubes(other)
	state.crackedAt=12345
	state.remaining=0
	state.loadsLeft=3
	for n in 4:
		state.hotLeft=3-n
		room.bar_art.sync(room,snapshot)
		check(left.get_node("GlassHazard").visible,"Missing hazard sign")
		check(left.get_node("GlassShards").visible==(n<3),"Shards should clear with last hot bucket")
		check(cubes(left)==full*(3-n)/3,"Ice did not melt with hot water")
	for n in [1,2,3]:
		state.loadsLeft=3-n
		state.remaining=n*12
		if n==3:state.crackedAt=0
		room.bar_art.sync(room,snapshot)
		check(left.get_node("GlassHazard").visible==(n<3),"Warning should stay up until full")
		check(not left.get_node("GlassShards").visible and cubes(left)==full*n/3,"Fresh ice should be clean")
	check(cubes(other)==unchanged and not other.has_node("GlassHazard"),"Cleanup affected another well")
	var cache=left.get_node("IceCubes").mesh
	for i in 200:room.bar_art.sync(room,snapshot)
	check(cache==left.get_node("IceCubes").mesh,"Unchanged stock rebuilt")

func run() -> void:
	Video.values={"fps":60,"vsync":false,"lighting":3,"shadows":3,"reflections":0}
	room.playable=true
	root.add_child(room)
	room.set_process(false)
	room.eye_level(true)
	var sink:=fixture("sink","three-comp-sink",2,2)
	var layout:={"width":28,"height":17,"walls":[],"cells":[],"floorTypes":{"quarry-tile":"kitchen"},
		"objects":[fixture("pit","dish-machine",8,2),fixture("hot","dish-machine-high-temp",13,2),
			fixture("prep","prep",19,2),fixture("taps","service-station",24,2,270),
			fixture("west","bar-well",2,10),fixture("east","bar-well",10,10,90).merged({"width":5,"rank":3}),sink]}
	for x in layout.width:
		for y in layout.height:layout.cells.append({"x":x,"y":y,"roomTag":"kitchen","surfaceId":"quarry-tile"})
	var machine=room.ice_machine
	for angle in [0,90,180,270]:
		sink.rotation=angle
		sink.variant="alternate" if angle==270 else "standard"
		room.stage(layout)
		assembly("sink")
		var nozzle:Vector3=room.placed.sink.transform*Vector3(0.,1. if angle==270 else .9,-.032)
		check(machine.tap.is_equal_approx(nozzle),"Rotated faucet detached")
	wells()
	sink.wear=100
	machine.place(room,layout)
	assembly("pit")
	layout.interactionPoints={"hot":[{"x":12,"y":3}]}
	machine.place(room,layout)
	assembly("hot")
	for id in ["prep","taps","west","east","sink"]:
		machine.sync(room,{"layout":layout,"bar":{"machineId":id}})
		assembly(id)
	machine.run_tap(.02)
	await create_timer(.08).timeout
	await process_frame
	check(not machine.unit.has_node("Flow"),"Timed fill did not end")
	machine.run_tap()
	machine.sync(room,{"layout":layout,"bar":{"machineId":""}})
	check(not is_instance_valid(machine.unit) and not machine.object_id,"Stale flow on host removal")
	room.free()
	await process_frame
	print("Ice machine plumbing, fallback hosts, targets, depletion and glass cleanup errors ",failures)
	quit(int(failures>0))

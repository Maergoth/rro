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

func assembly(site:Dictionary) -> void:
	var machine=room.ice_machine
	var id:String=site.id
	check(machine.object_id==id and machine.unit.get_parent()==room.dressing,"Ice cabinet is not freestanding")
	check(not room.placed.sink.get_node_or_null("IceMachine") and not room.placed.pit.get_node_or_null("IceMachine"),"Blocked sink")
	var center:=Vector3(site.x+site.width*.5,0.,site.y+site.height*.5)*.5
	check(machine.unit.position.is_equal_approx(center),"Wrong ice position")
	var area:=AABB(Vector3(site.x*.5,-.01,site.y*.5),Vector3(site.width*.5,room.WALL_HEIGHT,site.height*.5)).grow(.01)
	for mesh:MeshInstance3D in machine.unit.get_children():
		var extent:AABB=machine.unit.transform*mesh.transform*mesh.get_aabb()
		check(area.encloses(extent),"Ice cabinet exceeds its footprint "+str(extent))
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
		layout.iceMachine={"id":"kitchen-ice","x":17,"y":10,"rotation":angle,"width":1 if angle%180 else 2,"height":2 if angle%180 else 1}
		room.stage(layout)
		assembly(layout.iceMachine)
		var nozzle:Vector3=machine.unit.transform*Vector3(-.309,1.036,.062)
		check(machine.tap.is_equal_approx(nozzle),"Rotated faucet detached")
	wells()
	sink.wear=100
	machine.place(room,layout)
	assembly(layout.iceMachine)
	var original:Node3D=machine.unit
	machine.sync(room,{"layout":layout,"bar":{"machineId":"kitchen-ice"}})
	check(machine.unit==original,"Unchanged unit rebuilt")
	machine.run_tap(.02)
	await create_timer(.08).timeout
	await process_frame
	check(not machine.unit.has_node("Flow"),"Timed fill did not end")
	machine.run_tap()
	machine.sync(room,{"layout":layout,"bar":{"machineId":""}})
	check(not is_instance_valid(machine.unit) and not machine.object_id,"Stale flow on unit removal")
	layout.iceMachine=null
	room.stage(layout)
	check(not is_instance_valid(machine.unit),"No room for unit should leave other appliances clear")
	room.free()
	await process_frame
	print("Freestanding ice machine, plumbing, rotation, targets, depletion and glass cleanup errors ",failures)
	quit(int(failures>0))

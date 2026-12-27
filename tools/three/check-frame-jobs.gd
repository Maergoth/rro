extends SceneTree
## Exercise the frame allowance without a renderer, then interrupt an approach,
## resume a tiny slice at a time and compare it with a synchronous room build.
const Jobs=preload("res://scripts/frame_jobs.gd")
const Room=preload("res://scripts/iso_room.gd")
const Loading=preload("res://scripts/room_loading.gd")
var failed:=false

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,note:String) -> void:
	if not ok:
		failed=true
		push_error(note)

func budget() -> void:
	check(Jobs.budget(30)==3000 and Jobs.budget(240)==700,"Frame budget bounds")
	check(Jobs.budget(0)==Jobs.budget(120) and Jobs.budget(60)>Jobs.budget(120),"Uncapped frame fallback")
	Jobs._begin(1,120)
	Jobs.spent=Jobs.allowance-31
	Jobs._begin(1,30)
	check(Jobs.slice_us(250)==31 and Jobs._admit(&"wardrobe"),"One allowance per frame")
	for frame in range(1,Jobs.MAX_DEFER+3):
		Jobs._begin(frame,120)
		Jobs.spent=Jobs.allowance+1
		check(Jobs.slice_us(1500)==1,"Overrun forced a drain")
		var first:=Jobs._admit(&"wardrobe")
		var second:=Jobs._admit(&"room")
		check(first==(frame==Jobs.MAX_DEFER+1) and second==(frame==Jobs.MAX_DEFER+2),"Deferred work was starved or ran twice")
	Jobs._begin(100,60)
	check(Jobs.spent==0 and Jobs._admit(&"wardrobe") and Jobs._admit(&"room"),"New frame still blocked")

func layout() -> Dictionary:
	var plan:={"width":24,"height":14,"objects":[],"walls":[],"cells":[]}
	for x in plan.width:
		plan.walls.append({"x":x,"y":0,"edge":"north","wallStyleId":"painted-plaster","openingType":"window" if x==11 else "solid"})
		for y in plan.height:
			plan.cells.append({"x":x,"y":y,"roomTag":"kitchen","surfaceId":"quarry-tile"})
	for x in range(2,21,4):
		plan.objects.append({"id":"range"+str(x),"x":x,"y":0,"definitionId":"range","rotation":0})
		plan.objects.append({"id":"table"+str(x),"x":x,"y":8,"definitionId":"table-four","rotation":90})
	return plan

func capture(room:Room) -> Array:
	var parts:=[]
	for node in room.dressing.find_children("*","Node3D",true,false):
		if node is MeshInstance3D and node.mesh:
			parts.append([node.global_transform,node.mesh.get_aabb(),node.mesh.get_surface_count()])
		elif node is MultiMeshInstance3D and node.multimesh:
			var group:MultiMesh=node.multimesh
			for i in group.instance_count:
				parts.append([node.global_transform*group.get_instance_transform(i),group.mesh.get_aabb(),group.mesh.get_surface_count()])
	return parts

func build() -> Room:
	var room:=Room.new()
	room.playable=true
	root.add_child(room)
	room.set_process(false)
	room.eye_level(true)
	return room

func run() -> void:
	budget()
	var room:=build()
	var other:=build()
	var plan:=layout()
	var abandoned:=layout()
	abandoned.objects[0].id="cancelled"
	room.stage(abandoned,{},true)
	check(not room.furnish_slice(1),"Failed to interrupt construction")
	room.stage(plan,{},true)
	var prepared:=room.imports
	for i in 60:
		if prepared.pending.values().all(func(job):return WorkerThreadPool.is_task_completed(job.task)):break
		await process_frame
	var slices:=0
	while room.prepared_room and slices<2000:
		room.furnish_slice(1)
		slices+=1
	check(not room.prepared_room and slices>20 and not room.placed.has("cancelled"),"Room did not resume cleanly")
	check(prepared.hits>0 and not room.imports and not room.library.prepared_geometry.is_valid(),"Did not consume and release prepared geometry")
	other.stage(plan)
	var result:=capture(room)
	check(not result.is_empty() and result==capture(other),"Slicing changed pieces, transforms or order")
	check(room.placed.keys()==other.placed.keys() and room.overhead.size()==other.overhead.size(),"Missing fixtures")
	abandoned.objects[0].id="final"
	room.stage(abandoned,{},true)
	room.furnish_slice(1)
	check(room.furnish_slice(0) and room.placed.has("final"),"Immediate walk-in failed to drain")
	var loading:=Loading.new()
	root.add_child(loading)
	loading.prime_kitchen(room)
	check(loading.samples and loading.samples.get_child_count()==3 and not room.grill.live,"Priming created a live order or missed a material")
	var cached:=room.grill.first_service()
	check(cached==room.grill.first_service(),"The real order missed its prepared cache")
	loading.free()
	check(not room.lens.has_node("FirstService"),"Interrupted load left a mesh")
	room.free()
	other.free()
	await process_frame
	if not failed:print("PASS ",slices," slices, ",result.size()," matching parts, admission, cancellation, walk-in and shader resource lifecycle")
	quit(1 if failed else 0)

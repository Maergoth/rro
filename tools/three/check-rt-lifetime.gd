extends SceneTree
## CPU-only recording of the geometry, upload offsets and resource lifetimes
## on a one/two-sink room change. Never create a real rendering device.
const RayPass=preload("res://scripts/rt_pass.gd")
const Scene=preload("res://scripts/rt_scene.gd")
const Video=preload("res://scripts/video_settings.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var scene:=Scene.new()

# The NVIDIA build supplies the real geometry and instance classes even
# with its headless renderer. Empty dummy meshes only supply unique RIDs.
class Ledger:
	var resources:={}
	var references:={}
	var released_before_parent:=0
	var updates:=0
	var builds:=0
	var parents:=0
	func handle(size:int) -> RID:
		var id:=RenderingServer.mesh_create()
		resources[id]=size
		return id
	func storage_buffer_create(size:int) -> RID:
		return handle(size)
	func vertex_buffer_create(size:int,bytes:PackedByteArray,_flags:int) -> RID:
		assert(size==bytes.size() and size>0 and size%36==0)
		return handle(size)
	func buffer_get_device_address(id:RID) -> int:
		assert(resources.has(id))
		return 1
	func buffer_update(id:RID,offset:int,size:int,bytes:PackedByteArray) -> int:
		assert(offset>=0 and offset+size<=resources[id] and bytes.size()==size)
		updates+=1
		return OK
	func blas_create(sources:Array,_flags:int) -> RID:
		var surface=sources[0]
		assert(sources.size()==1 and surface.vertex_count*surface.vertex_stride==resources[surface.vertex_buffer])
		var id:=handle(int(surface.vertex_count/3.))
		references[id]=[surface.vertex_buffer]
		return id
	func blas_build(id:RID) -> int:
		assert(resources.has(references[id][0]))
		return OK
	func tlas_create(size:int,_flags:int) -> RID:
		parents+=1
		return handle(size)
	func tlas_build(id:RID,instances:Array) -> int:
		assert(instances.size()<=resources[id])
		references[id]=[]
		var offset:=0
		for item in instances:
			assert(item.id==offset and references.has(item.blas))
			references[id].append(item.blas)
			offset+=resources[item.blas]
		builds+=1
		return OK
	func free_rid(id:RID) -> void:
		assert(resources.has(id),"Freed a dead resource")
		for parent in references:
			if references[parent].has(id):released_before_parent+=1
		references.erase(id)
		resources.erase(id)
		RenderingServer.free_rid(id)

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or RenderingServer.get_rendering_device()!=null or not ClassDB.class_exists("RDAccelerationStructureGeometry"):
		push_error("Use the NVIDIA editor with --headless. No hardware test.")
		quit(1)
		return
	create_timer(10.).timeout.connect(quit.bind(1))
	run.call_deferred()

func run() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Video.disable_hardware_rt()
	Video.apply_quality(root)
	room.playable=true
	root.add_child(room)
	room.set_process(false)
	room.load_supplies()
	var layout:={"width":12,"height":4,"janitorDock":{"x":1,"y":5},"cells":[],"walls":[],"objects":[]}
	for x in 12:
		for y in 4:
			layout.cells.append({"x":x,"y":y,"roomTag":"restroom","surfaceId":"quarry-tile"})
			for edge in ["north","south","west","east"]:
				if (edge=="north" and y!=0) or (edge=="south" and y!=3):continue
				if (edge=="west" and x!=0) or (edge=="east" and x!=11):continue
				layout.walls.append({"x":x,"y":y,"edge":edge,"openingType":"solid","wallStyleId":"subway-tile"})
	var single:={"x":0,"y":0,"width":4,"height":4}
	var pair:={"x":0,"y":0,"width":12,"height":4,"sinks":[{"x":1},{"x":3}],"stalls":[{"x":5},{"x":7},{"x":9},{"x":11}]}
	var ledger:=Ledger.new()
	var effect:=RayPass.new()
	effect.rd=ledger
	effect.params=ledger.storage_buffer_create(effect.SITE_OFFSET+effect.site_capacity)
	for rest in [single,pair,single]:
		layout.restroom=rest
		room.stage(layout)
		assert(not room.hardware.effect)
		var batch:=scene.build(room)
		var count:=0
		for vertex:Vector3 in batch.vertices:assert(vertex.is_finite())
		for shade:Color in batch.colors:
			if shade.a==Scene.MIRROR:count+=1
		assert(count==2*room.mirrors.panes.size())
		effect.update_scene(batch,scene.doors(room),scene.actors(room))
		assert(not effect.failed and effect.builds==ledger.builds)
		print("Panes ",room.mirrors.panes.size()," triangles ",batch.colors.size()," doors ",effect.doors.triangles)
		var current:=effect.tlas
		var fixed:=effect.fixed.blas
		var doors:=effect.doors.blas
		effect.update_scene({},scene.doors(room),{})
		assert(effect.tlas==current and effect.fixed.blas==fixed and effect.doors.blas==doors,"Same-size pose dropped room resources")
		room.hide()
		room.show()
	assert(ledger.parents==3 and ledger.builds==6)
	var people:=Scene.Batch.new()
	people.plane(Vector3.ONE,Vector3.RIGHT,Vector3.UP,Color.WHITE)
	effect.update_scene({},{},people.data())
	var room_handle:=effect.fixed.blas
	effect.update_scene({},{},Scene.Batch.new().data())
	assert(ledger.parents==4 and effect.fixed.blas==room_handle and not effect.moving.blas.is_valid())
	# Empty fixed geometry is invalid. Suppress further dispatches and
	# leave the remaining live group intact until the effect shuts down.
	var saved_doors:=effect.doors.blas
	effect.update_scene(Scene.Batch.new().data(),{},{})
	assert(effect.failed and not effect.tlas.is_valid() and ledger.resources.has(saved_doors))
	effect.update_scene(scene.build(room),{},{})
	effect.release()
	effect.release()
	assert(ledger.resources.is_empty() and ledger.references.is_empty() and ledger.builds==8)
	print("Upload bounds checked ",ledger.updates," releases before linked parent ",ledger.released_before_parent)
	assert(not ledger.released_before_parent,"Released a referenced geometry or vertex buffer")
	room.free()
	quit()

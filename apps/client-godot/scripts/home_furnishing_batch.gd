extends RefCounted
## The street and the editor use the same meshes and material IDs. Build the
## expensive opaque furniture on private CPU buffers while the room assembles
## its shell. Only the main thread touches the material cache or places nodes.
const Furniture=preload("res://scripts/home_furniture.gd")
const Geometry=preload("res://scripts/window_furniture.gd").Geometry
const Retirement=preload("res://scripts/worker_retirement.gd")
const Imports=preload("res://scripts/room_imports.gd")
const Library=preload("res://runtime3d/library.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")
# These models use only the prepared shapes. Lamps need a second translucent
# surface and specialist collections can create their own live fittings.
const OPAQUE:=["dresser","wardrobe","bookcase","bed","sofa","armchair","shower","fridge","sink","coffee-table","tv","toilet","vanity"]

# Build primitive arrays once when the district is created. Both its live
# furniture and later CPU bakes can use these source arrays. Each session
# retains its own mutable mesh cache, shade batches and material bindings.
static func district_art() -> Furniture:
	Geometry.prepare_shapes()
	var art:=Furniture.new(Geometry.shapes)
	art.snapshot_only=false
	return art

# The first residential address can be reached before any restaurant
# has loaded the catalogue. Parse it concurrently with the street shell.
# A direct entry is allowed to win the race using Library's normal path.
class Catalogue:
	var task:=-1
	var data:Dictionary

	static func start(block:Node) -> Catalogue:
		if Library.catalogues.has(Library.ROOT):return null
		var job:=Catalogue.new()
		job.task=WorkerThreadPool.add_task(job.read,false,"Home catalogue")
		block.tree_exiting.connect(job.cancel,CONNECT_ONE_SHOT)
		return job

	func read() -> void:
		data=Library.read_catalogue()

	func cancel() -> void:
		if task>=0:Retirement.submit(self,task)
		task=-1

	func ready(block:Node) -> bool:
		if not WorkerThreadPool.is_task_completed(task):return false
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
		block.tree_exiting.disconnect(cancel)
		Library.catalogues.get_or_add(Library.ROOT,data)
		return true

# Keep a small district cache of unpainted wall, floor and furniture models. A
# changed plan still chooses its own openings, tile keys and transforms.
# Neither the renderer nor the editor may recolour the cached originals.
class Shells:
	const LIMIT:=12
	var templates:={}
	var programs:={}
	var fixtures:={}

	# Retain the unpainted donor when the initial restaurant already
	# imports a model used at home. A one-shot callback captures only
	# filenames. The later restaurant approach keeps its worker queue.
	func venue_loader(view) -> Callable:
		var allowed:={}
		for id:String in Furniture.PREFABS.values():
			var key:String=view.ids.get(id,"")
			if key:allowed[view.library.base_path+view.library.index[key].file]=true
		return _venue_model.bind(allowed)

	func _venue_model(path:String,allowed:Dictionary) -> Node3D:
		if not allowed.has(path):return null
		return take(path,Library.geometry)

	# Only imported home fixtures supply the worker callback. Keep the
	# five fixture donors separate from the frequently changing wall keys.
	func take(path:String,prepared:Callable=Callable()) -> Node3D:
		var fixture:=prepared.is_valid()
		if not fixture and not path.get_file().begins_with("B"):return null
		var cache:Dictionary=fixtures if fixture else templates
		var scene:Node3D
		if cache.has(path):
			scene=cache[path].instantiate()
		else:
			scene=prepared.call(path) if fixture else Library.geometry(path)
			if not scene:return null
			var packed:=PackedScene.new()
			if packed.pack(scene)!=OK:return scene
			var limit:int=Furniture.PREFABS.size() if fixture else LIMIT
			if cache.size()>=limit:cache.erase(cache.keys()[0])
			cache[path]=packed
		# The library joins wall seams and replaces surface materials.
		# Texture pixels can be shared but each room owns all mutable slots.
		for part:MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
			var mesh:Mesh=part.mesh.duplicate()
			for i in mesh.get_surface_count():
				var paint:=mesh.surface_get_material(i)
				if not paint:continue
				if paint.resource_name.begins_with("Tile_"):Library.prepare_tile(paint)
				mesh.surface_set_material(i,paint.duplicate())
			part.mesh=mesh
		return scene

class Bake:
	var geometry:Geometry
	var items:Array[Dictionary]=[]
	var task:=-1

	func run() -> void:
		for item in items:geometry.generate(item)

var bake:Bake
var models:=Imports.new()
var cache:Shells

func cached(meshes:Dictionary,id:String) -> bool:
	if not meshes.has(id):return false
	# Drawers and doors can reach the cache limit separately from the body.
	if id=="dresser":return meshes.has("dresser-moving0")
	if id=="wardrobe":return meshes.has("wardrobe-moving-1") and meshes.has("wardrobe-moving1")
	return true

func prepare(view,shells:Shells) -> void:
	cache=shells
	var seen:={}
	var prefabs:=[]
	for obj in view.draft.plan.objects:
		var id:String=obj.definitionId
		if seen.has(id):continue
		seen[id]=true
		var def:Dictionary=view.draft.catalog[id]
		if def.get("family",""):continue
		if id in Furniture.PREFABS:
			var prefab:String=Furniture.PREFABS[id]
			var path:String=view.library.base_path+view.library.index[view.ids[prefab]].file
			if not cache.fixtures.has(path):prefabs.append({"definitionId":prefab})
		elif id in OPAQUE and not cached(view.art.meshes,id):
			if not bake:bake=Bake.new()
			bake.items.append({"id":id,"width":def.width,"height":def.height,"family":""})
	if bake:
		Geometry.prepare_shapes()
		bake.geometry=Geometry.new(Geometry.shapes)
		# Retain UVs for the room finish shader, including the sliding drawer.
		bake.geometry.snapshot_only=false
		# One immutable geometry job per staged floor, concurrent with its
		# two page decoders. The window proxies never enter this path.
		bake.task=WorkerThreadPool.add_task(bake.run,view.live_address,"Home furnishing geometry")
	if prefabs:models.prepare(view,prefabs,view.live_address)

func install(view,until:int) -> bool:
	if not bake:return true
	if bake.task>=0:
		if not WorkerThreadPool.is_task_completed(bake.task):return false
		WorkerThreadPool.wait_for_task_completion(bake.task)
		bake.task=-1
	var art:Furniture=view.art
	if not art.paint:art.refresh_surfaces(view.library.relief)
	var buffers:=bake.geometry.buffers
	for key in buffers.keys():
		if not art.meshes.has(key):
			var started:=Time.get_ticks_usec()
			var mesh:=ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,buffers[key])
			mesh.surface_set_material(0,art.paint)
			if art.meshes.size()>=128:art.meshes.erase(art.meshes.keys()[0])
			art.meshes[key]=mesh
			Hitches.record(&"home_mesh_upload",started)
		buffers.erase(key)
		if Time.get_ticks_usec()>=until:return false
	bake=null
	return true

func place(view,obj:Dictionary,until:int) -> bool:
	var prefab:String=Furniture.PREFABS.get(obj.definitionId,"")
	if prefab:
		var key:String=view.ids[prefab]
		var path:String=view.library.base_path+view.library.index[key].file
		if not models.ready(path,until):return false
		var previous:Callable=view.library.prepared_geometry
		view.library.prepared_geometry=cache.take.bind(models.take)
		view.furnish(obj)
		view.library.prepared_geometry=previous
	else:view.furnish(obj)
	return true

func cancel() -> void:
	models.cancel()
	if bake and bake.task>=0:Retirement.submit(bake,bake.task)
	bake=null

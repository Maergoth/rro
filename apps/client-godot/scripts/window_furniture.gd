extends Node3D
## A room seen from the street has no live home session. Keep its authorised
## placements, share the actual room meshes, and release them at the edge of
## the nearby player ring. Nothing in a private home reaches this class.
const Furniture=preload("res://scripts/home_furniture.gd")
const Stairs=preload("res://scripts/home_stairs.gd")
const STOREY:=2.65
const Parlor=preload("res://scripts/parlor_art.gd")
const Library=preload("res://runtime3d/library.gd")
const FAMILIES:={
	"bed":"lounge","sofa":"lounge","armchair":"lounge","chair":"lounge",
	"counter":"kitchen","counter-sink":"kitchen","island":"kitchen","coffee-table":"kitchen","table-two":"kitchen","vanity":"kitchen",
	"carpet":"decor","floor-lamp":"decor","plants":"decor","bookcase":"decor",
	"range":"appliance","fridge":"appliance","sink":"appliance","washer":"appliance",
	"wardrobe":"interior","nightstand":"interior","dresser":"interior","desk":"interior","tv":"interior",
	"pool-table":"arcade","dart-board":"arcade","pinball":"arcade",
	"toilet":"bathroom","shower":"bathroom","bath":"tub"
}
const RANGE:=44.
# The block chooses whether a home can stream. Only the nearest three-by-three
# blocks ever own detail. A cabinet repeated in several houses bakes just once.
static var cache:Dictionary={}
static var jobs:Array=[]
static var budget_frame:=-1
static var remaining:=0
var definitions:Dictionary={}
var poses:Dictionary={}
var loaded:Dictionary={}
var pending:Array=[]
var near:=false
var ground_live:=false
var paint:ShaderMaterial
var floors:Array=[]

# PrimitiveMesh registers project-setting callbacks, even for detached nodes.
# Prepare those few shape arrays once on the main thread. Workers only transform
# triangles into CPU arrays. The room placement code mounts them on the main thread.
class Geometry extends Furniture:
	static var shapes:Dictionary={}
	var buffers:Dictionary={}

	static func prepare_shapes() -> void:
		if shapes:return
		var art:=Furniture.new()
		for shape in ["box","ring","rim","disk","bowl","button","cone","tumbler","ball","pearl","wedge"]:
			art._prepare_shape(shape)
		art._ceramic(Vector3.ZERO,true)
		COLLECTIONS.bathroom.prepare_collar(art)
		shapes=art.parts

	func _finish(key:String) -> ArrayMesh:
		surface.index()
		buffers[key]=surface.commit_to_arrays()
		surface=null
		return null

	func generate(def:Dictionary) -> void:
		var w:=float(def.width)*.5-.044
		var d:=float(def.height)*.5-.044
		if def.family:
			collection_mesh(def)
			if def.family=="interior":
				var interior=COLLECTIONS.interior
				if interior.WARDROBES.has(def.id):
					for side in [-1,1]:interior.panel_geometry(self,def.id,w,d,side)
				elif interior.DRESSERS.has(def.id):interior.panel_geometry(self,def.id,w,d,0)
		else:
			_basic_mesh(def,w,d)
			if def.id in ["dresser","wardrobe"]:
				for side in ([0] if def.id=="dresser" else [-1,1]):_moving_panel(def.id,w,d,side)

class Design:
	static var prefab_index:Dictionary={}
	var parts:Array=[]
	var ready:=false
	var task:=-1
	var library
	var geometry:Geometry
	const parlor_art=Parlor

	func place_furniture(parent:Node3D,id:String,point:Vector3,_entry:Dictionary) -> Node3D:
		if id in Parlor.SIZES:return Parlor.new().place(parent,point,id,null,true)
		if prefab_index.is_empty():
			for entry in JSON.parse_string(FileAccess.get_file_as_string(Library.ROOT+"catalog.json")).models:
				if entry.key==entry.code and entry.id in Furniture.PREFABS.values():prefab_index[entry.id]=entry
		var info:Dictionary=prefab_index[id]
		var model:=Library.geometry(Library.ROOT+str(info.file))
		model.name=info.key
		model.set_meta("model_key",info.key)
		library={"index":{info.key:info}}
		parent.add_child(model)
		return model

	func collect(root:Node3D,frame:Transform3D) -> void:
		var pose:=frame*root.transform
		if root is MeshInstance3D and root.mesh:
			parts.append([root.mesh,pose])
		for node in root.get_children():
			if node is Node3D:collect(node,pose)

	func bake(def:Dictionary) -> void:
		var art:=Furniture.new(Geometry.shapes)
		if geometry:
			for key in geometry.buffers:
				var mesh:=ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,geometry.buffers[key])
				art.meshes[key]=mesh
			geometry=null
		var parent:=Node3D.new()
		var model:=art.place(self,parent,def,true)
		collect(model,Transform3D.IDENTITY)
		parent.free()
		library=null

static func reap(tree:SceneTree) -> void:
	for i in range(jobs.size()-1,-1,-1):
		var design:Design=jobs[i]
		if not WorkerThreadPool.is_task_completed(design.task):continue
		WorkerThreadPool.wait_for_task_completion(design.task)
		design.ready=true
		jobs.remove_at(i)
	if jobs:tree.process_frame.connect(reap.bind(tree),CONNECT_ONE_SHOT)

static func drain() -> void:
	# The street can go away while a design finishes. Only wait synchronously
	# at application exit, before Godot tears down its rendering resources.
	for design:Design in jobs:
		WorkerThreadPool.wait_for_task_completion(design.task)
	jobs.clear()

func stage(frame:Transform3D,pieces:Array,steps:=Rect2i(),upper:=false,through:=false) -> void:
	# Keep the reflection in the parent transform so the renderer can
	# reverse winding once, including on lots facing the other sidewalk.
	if not floors:transform=frame
	floors.append([transform.affine_inverse()*frame,pieces,steps,upper,through])

func prepare(local:Transform3D,pieces:Array,steps:Rect2i,upper:bool) -> void:
	if steps.has_area():
		var landing:="$landing" if upper else "$spiral"
		definitions[landing]={"landing":upper}
		if not poses.has(landing):poses[landing]=[]
		poses[landing].append(local.translated_local(Vector3(steps.get_center().x,0,steps.get_center().y)*.5))
	for row in pieces:
		var id:String=row[0]
		if not definitions.has(id):
			var category:String=row[6] if row.size()>6 else ""
			definitions[id]={"id":id,"width":row[4],"height":row[5],"family":FAMILIES.get(category,""),
				"carpet":id in ["rug","runner","kilim"]}
			poses[id]=[]
		var placement:=Transform3D(Basis(Vector3.UP,-deg_to_rad(row[3])),Vector3(row[1]*.5,0,row[2]*.5))
		poses[id].append(local*placement)

func _ready() -> void:
	# A home freezes its district but still needs finite work through windows.
	process_mode=Node.PROCESS_MODE_ALWAYS
	if not get_tree().root.tree_exiting.is_connected(drain):
		get_tree().root.tree_exiting.connect(drain,CONNECT_ONE_SHOT)
	visibility_changed.connect(sync_processing)
	sync_processing()

func sync_processing() -> void:
	set_process(near and not pending.is_empty() and is_visible_in_tree())

func show_ground(live:bool) -> void:
	if ground_live==live:return
	ground_live=live
	if near:
		set_near(false)
		set_near(true)

func set_near(enabled:bool) -> void:
	if near==enabled:return
	near=enabled
	if enabled:
		for floor_plan in floors:
			if ground_live and not floor_plan[3]:continue
			# Share one instanced flight design all the way up the shaft.
			# Only the top landing ends the rail.
			prepare(floor_plan[0],floor_plan[1],floor_plan[2],floor_plan[3] and not floor_plan[4])
	else:
		for batch in get_children():batch.free()
		loaded.clear()
		poses.clear()
		definitions.clear()
	pending=definitions.keys()
	sync_processing()

func _process(_delta:float) -> void:
	var frame:=Engine.get_process_frames()
	if frame!=budget_frame:
		budget_frame=frame
		remaining=2
	if not remaining or not pending:return
	var started:=preload("res://scripts/frame_jobs.gd").start(&"window_install")
	if not started:return
	_install_next()
	preload("res://scripts/frame_jobs.gd").finish(&"window_install",started)

func _install_next() -> void:
	var id:String=pending.back()
	var design:=request_design(id)
	if not design or not design.ready:return
	remaining-=1
	pending.pop_back()
	install(id,design)
	if not pending:set_process(false)

func request_design(id:String) -> Design:
	var design:Design=loaded.get(id)
	if not design:
		if cache.has(id):design=cache[id].get_ref()
		if not design:
			# One district-wide generation queue, even on a block with many
			# furnished homes. Other houses can reuse the same pending job.
			if jobs:return null
			design=Design.new()
			cache[id]=weakref(design)
			# Native model import and font outlines belong on the main thread.
			if definitions[id].has("landing"):
				var spiral:=Stairs.new().spiral(definitions[id].landing,STOREY,false,true)
				design.parts.append([spiral,Transform3D.IDENTITY])
				design.ready=true
			elif id in Furniture.PREFABS or id in Parlor.SIZES or definitions[id].family=="arcade":
				design.bake(definitions[id])
				design.ready=true
				remaining=1
			else:
				get_tree().process_frame.connect(reap.bind(get_tree()),CONNECT_ONE_SHOT)
				Geometry.prepare_shapes()
				design.geometry=Geometry.new(Geometry.shapes)
				design.task=WorkerThreadPool.add_task(design.geometry.generate.bind(definitions[id].duplicate()),false,"Home window model")
				jobs.append(design)
		loaded[id]=design
	return design

func install(id:String,design:Design) -> void:
	if design.geometry:design.bake(definitions[id])
	for part in design.parts:
		var instances:=MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		instances.use_colors=true
		instances.mesh=part[0]
		instances.instance_count=poses[id].size()
		# GLBs have linear colour. The room's procedural meshes carry sRGB.
		var colour:=Color(1,1,1,.7 if id in Furniture.PREFABS else .6)
		for index in instances.instance_count:
			instances.set_instance_transform(index,poses[id][index]*part[1])
			instances.set_instance_color(index,colour)
		var draw:=MultiMeshInstance3D.new()
		draw.multimesh=instances
		draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		draw.material_override=paint
		draw.visibility_range_end=RANGE
		draw.set_meta("definition",id)
		add_child(draw)

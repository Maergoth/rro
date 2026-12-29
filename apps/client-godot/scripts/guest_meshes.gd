extends "res://scripts/guest_lods.gd"
## A single shared skinned mesh per guest cut, with a local dye table per wearer.
## The worker only reads authored data. Arrival, per-player style, live
## skeletons, material binding and mesh upload stay on the scene thread.
const Cut=preload("res://scripts/guest_cut.gd")
const Normals=preload("res://runtime3d/normal_pages.gd")
const Levels=preload("res://scripts/guest_lods.gd")
const FrameJobs=preload("res://scripts/frame_jobs.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")
var meshes:={}
var batch_outfits:=true
var groups:={}
var separates:={}
var initialized:=false

# Street actors also use this import step. A worker owns only the file and
# its glTF state. Installing a full swappable template needs the scene thread.
const ArtImport=preload("res://runtime3d/look_render.gd").ArtImport
class CutImport extends ArtImport:
	var renderer_script:Script
	var began_us:=0
	var finished_us:=0
	func decode() -> void:
		super.decode()
		if state:renderer_script.prepare_actor(state,path)

	func install(templates:Dictionary) -> void:
		if templates.has(path):return
		if not loader:
			var decoded:=Time.get_ticks_usec()
			decode()
			Hitches.record(&"wardrobe_decode",decoded)
		if not state:return
		var started:=Time.get_ticks_usec()
		var model:=loader.generate_scene(state)
		started=Hitches.record(&"wardrobe_scene",started)
		if model:
			preload("res://runtime3d/wardrobe.gd").prepare_panels(state,path)
			var template:=PackedScene.new()
			if template.pack(model)==OK:templates[path]=template
			model.free()
			Hitches.record(&"wardrobe_pack",started)

# A finite set of modules for one known outfit. Only parsing touches the
# worker. By default construct one template per frame. Local pedestrians
# can spend the rest of their own slice on cuts already decoded.
class ClothingBatch:
	var completed:Array[CutImport]=[]
	var mutex:=Mutex.new()
	var timed:=false

	func read(pieces:Array[CutImport]) -> void:
		for piece in pieces:
			if timed:piece.began_us=Time.get_ticks_usec()
			piece.parse()
			if timed:piece.finished_us=Time.get_ticks_usec()
			# Publish each finished document separately. Never let the
			# scene thread instantiate a document still being decoded.
			mutex.lock()
			completed.append(piece)
			mutex.unlock()

	func collect(target:Array[CutImport]) -> void:
		mutex.lock()
		if completed:
			target.append_array(completed)
			completed.clear()
		mutex.unlock()

class OutfitImport:
	const Actor=preload("res://runtime3d/wardrobe.gd")
	var task:=-1
	var cut:CutImport
	var modules:PackedStringArray
	var ready:Array[CutImport]=[]
	var batch:ClothingBatch
	var install_budget_us:=0
	# Optional street review trace. Only the main thread writes this
	# array, after the worker publishes the corresponding cut.
	var trace:Dictionary={}
	var queued_us:=0

	func _init(ids:PackedStringArray) -> void:
		modules=ids.duplicate()
		modules.append("person")

	func _notification(what:int) -> void:
		if what!=NOTIFICATION_PREDELETE or task<0:return
		# Jobs retain no scene or live character.
		if cut:Retirement.submit(cut,task)
		elif batch:Retirement.submit(batch,task)
		else:Retirement.submit(ready,task)

	# A restored driver is needed before the player takes control. Queue
	# the known cuts in one job while the first street blocks are built.
	# The worker owns only import documents, never the template cache.
	func prefetch(renderer,overlap:PackedStringArray=[],stream:=false) -> void:
		if task>=0:return
		var seen:Dictionary=renderer.wardrobe_templates.duplicate()
		# A preceding outfit can own some of these modules. Check its
		# results on admission. If it left the street early, advance()
		# still has the missing modules and will fetch them normally.
		var deferred:=PackedStringArray()
		var loading:={}
		for other in overlap:loading[Actor.PATH%Actor.SHIRT_SOURCES.get(other,other)]=true
		while modules:
			var id:=modules[modules.size()-1]
			modules.resize(modules.size()-1)
			var path:String=Actor.PATH%Actor.SHIRT_SOURCES.get(id,id)
			if seen.has(path):continue
			seen[path]=true
			if loading.has(path):
				deferred.append(id)
				continue
			var work:=CutImport.new()
			work.path=path
			work.renderer_script=renderer.get_script()
			ready.append(work)
		modules=deferred
		if ready and stream:
			batch=ClothingBatch.new()
			if trace:
				batch.timed=true
				queued_us=Time.get_ticks_usec()
			task=WorkerThreadPool.add_task(batch.read.bind(ready),overlap.is_empty(),"Pedestrian outfit")
			ready=[]
		elif ready:task=WorkerThreadPool.add_task(parse_all.bind(ready),false,"Commuter outfit")

	static func parse_all(pieces:Array[CutImport]) -> void:
		for piece in pieces:piece.parse()

	func advance(renderer) -> bool:
		var templates:Dictionary=renderer.wardrobe_templates
		if batch:
			var done:=WorkerThreadPool.is_task_completed(task)
			batch.collect(ready)
			if done:
				WorkerThreadPool.wait_for_task_completion(task)
				task=-1
				batch=null
			elif not ready:return false
		elif task>=0:
			if not WorkerThreadPool.is_task_completed(task):return false
			WorkerThreadPool.wait_for_task_completion(task)
			task=-1
			if cut:
				cut.install(templates)
				cut=null
				return false
		if ready:
			var until:int=Time.get_ticks_usec()+install_budget_us
			while ready:
				var piece:CutImport=ready.pop_front()
				var began:=Time.get_ticks_usec() if trace else 0
				piece.install(templates)
				if trace and piece.began_us:
					trace.cuts.append({"cut":piece.path.get_file(),"queued":queued_us-trace.origin,
						"started":piece.began_us-trace.origin,"worker":piece.finished_us-piece.began_us,
						"ready":began-piece.finished_us,"install":Time.get_ticks_usec()-began})
				if Time.get_ticks_usec()>=until:break
			return false
		while modules:
			var id:=modules[modules.size()-1]
			modules.resize(modules.size()-1)
			var path:String=Actor.PATH%Actor.SHIRT_SOURCES.get(id,id)
			if templates.has(path):continue
			cut=CutImport.new()
			cut.path=path
			cut.renderer_script=renderer.get_script()
			task=WorkerThreadPool.add_task(cut.parse,false,"Commuter clothing")
			return false
		return true

# The pre-opening list contains only the finite set of authored cuts. A queue
# belongs to one room and never holds a renderer, actor or scene node.
class WarmQueue:
	const Clothes=preload("res://runtime3d/wardrobe.gd")
	const Look=preload("res://runtime3d/look_render.gd")
	var todo:Array[PackedStringArray]=[]
	var ready:={}
	var lock:=Mutex.new()
	var cancelled:=false
	var headless:=false
	var read_normals:=false
	var maps:=PackedStringArray()
	var textures:={}
	var images_ready:=false

	# A direct join may be the first appearance of a person. The street
	# often already owns these layers. Never touch its cache on the worker.
	func prepare_images() -> void:
		var images:={}
		if read_normals:images.layers=Normals.read_pages(Normals.ACTOR)
		for id in maps:
			if _stopped():return
			var image:=Normals.decode(id)
			if image:
				image.generate_mipmaps()
				images[id]=image
		lock.lock()
		if not cancelled:textures=images
		images_ready=true
		lock.unlock()

	func take_images() -> Variant:
		lock.lock()
		if not images_ready:
			lock.unlock()
			return null
		var result:Dictionary=textures
		textures={}
		lock.unlock()
		return result

	func cancel(task:int) -> void:
		lock.lock()
		cancelled=true
		var unused:=[ready,textures]
		ready={}
		textures={}
		lock.unlock()
		Retirement.submit(self,task,unused)

	func _stopped() -> bool:
		lock.lock()
		var stop:bool=cancelled
		lock.unlock()
		return stop

	func has_result(id:String) -> bool:
		lock.lock()
		var finished:bool=ready.has(id)
		lock.unlock()
		return finished

	func take(ids:PackedStringArray,lods:Levels,incremental:=false) -> Dictionary:
		lock.lock()
		var item:Dictionary=ready.get(ids[0],{})
		if item and item.ids==ids:ready.erase(ids[0])
		else:item={}
		lock.unlock()
		if not incremental:
			while item.has("staged"):item=decode_step(item,lods)
		return item

	# The dummy renderer cannot safely create GLTF material owners on
	# workers. Decode only one panel at a time there. Rendered clients
	# receive completed cuts directly from run() and skip this path.
	func decode_step(item:Dictionary,lods:Levels) -> Dictionary:
		var start:=Time.get_ticks_usec()
		var index:int=item.get("index",0)
		if index<item.staged.size():
			var source:CutImport=item.staged[index]
			source.decode()
			if not source.state:return {}
			item.index=index+1
			item.decode_us=int(item.get("decode_us",0))+Hitches.record(&"guest_decode",start)-start
			return item
		var result:=merge(item.ids,lods,item.staged,start-int(item.decode_us))
		Hitches.record(&"guest_merge",start)
		return result

	func prioritize(names:Array) -> void:
		lock.lock()
		var first:Array[PackedStringArray]=[]
		for name in names:
			for i in todo.size():
				if todo[i][0]==name:
					first.append(todo[i])
					todo.remove_at(i)
					break
		first.append_array(todo)
		todo=first
		lock.unlock()

	func run() -> void:
		var lods:=Levels.new()
		lods.open_levels()
		if not lods.directory or _stopped():return
		prepare_images()
		while true:
			lock.lock()
			if cancelled or not todo:
				lock.unlock()
				return
			var ids:PackedStringArray=todo.pop_front()
			lock.unlock()
			var item:=prepare(ids,lods)
			lock.lock()
			if not cancelled:ready[ids[0]]=item
			lock.unlock()

	func prepare(ids:PackedStringArray,lods:Levels) -> Dictionary:
		var sources:Array[CutImport]=[]
		var started:=Time.get_ticks_usec()
		for id in ids:
			if _stopped():return {}
			var source:=CutImport.new()
			source.path=Clothes.PATH%id
			source.renderer_script=Look
			source.parse()
			if source.loader and not source.state:return {}
			sources.append(source)
		if not sources[0].loader:return {"ids":ids,"staged":sources}
		return merge(ids,lods,sources,started)

	func merge(ids:PackedStringArray,lods:Levels,sources:Array[CutImport],started:int) -> Dictionary:
		var parsed:=Time.get_ticks_usec()
		# The dummy driver drops morph buffers. Keep its existing unmerged
		# fallback and real individual templates so it still exercises styling.
		if headless and sources[0].state.meshes and sources[0].state.meshes[0].mesh.get_blend_shape_count():
			return {"ids":ids,"sources":sources}
		var cut:=Cut.new()
		for i in ids.size():
			if _stopped() or not cut.read(sources[i].state,ids[i]):return {}
		cut.levels=lods._group_levels(cut.spans,cut.triangles)
		return {"ids":ids,"cut":cut,"parse_us":parsed-started,"merge_us":Time.get_ticks_usec()-parsed}

const Retirement=preload("res://scripts/worker_retirement.gd")

var pending:Array=[]
var next_step:=0
var task:=-1
var preparation:WarmQueue
var service_pages:={}
var page_queue:={}
var awaiting_pages:=false
var installing:={}
var installed:=0
var parse_us:=0
var merge_us:=0
const REUSE_LIMIT:=40
var rack:Array[MeshInstance3D]=[]

func _notification(what:int) -> void:
	if what!=NOTIFICATION_PREDELETE:return
	if preparation:preparation.cancel(task)
	for piece in rack:piece.free()

func _open() -> void:
	initialized=true
	open_levels()
	pending=directory.keys()
	# Only group matching cuts that have a baked index for every panel.
	for id in directory:
		if directory.has(id+"_front"):
			groups[id]=PackedStringArray([id,id+"_front"])
		elif directory.has(id+"_upper") and directory.has(id+"_belt"):
			groups[id]=PackedStringArray([id,id+"_upper",id+"_belt"])
		if batch_outfits and groups.has(id):
			for panel in groups[id].slice(1):pending.erase(panel)
		# A neighbouring venue can inherit completed cuts. Its private job
		# only reads the rest of the finite authored wardrobe.
		if meshes.has(id):pending.erase(id)
	# The baked index starts with the most expensive pieces (faces).
	pending.reverse()

func _panels(id:String) -> PackedStringArray:
	if batch_outfits and groups.has(id):return groups[id]
	return PackedStringArray([id])

# Start before a staff skeleton exists. While the room is loading the
# worker can progress independently of the scene's frame clock.
func prefetch(service_room:=false) -> void:
	if not initialized:_open()
	if preparation or (not pending and not service_room):return
	preparation=WarmQueue.new()
	preparation.headless=DisplayServer.get_name()=="headless"
	var normals:=Normals.current(Normals.ACTOR)
	preparation.read_normals=_uses_normals() and not normals
	var pages:=["tailoring","accessory"]
	if service_room:
		if normals and _uses_normals():service_pages.layers=normals
		var video:Dictionary=Engine.get_meta("rro_video",{})
		pages.append_array(preload("res://scripts/meal_finish.gd").pages(int(video.get("surfaces",2))))
	for id in pages:
		var existing:WeakRef=WarmQueue.Look.material_maps.get(id)
		if not existing or not existing.get_ref():preparation.maps.append(id)
		elif service_room:service_pages[id]=existing.get_ref()
	awaiting_pages=service_room and (preparation.read_normals or not preparation.maps.is_empty())
	if not pending and not awaiting_pages:
		preparation=null
		return
	for i in range(pending.size()-1,-1,-1):
		preparation.todo.append(_panels(pending[i]))
	task=WorkerThreadPool.add_task(preparation.run,false,"Guest cuts and detail levels")

func _uses_normals() -> bool:
	var video:Dictionary=Engine.get_meta("rro_video",{})
	return int(video.get("surfaces",2))>=2 and int(video.get("characters",2))>=2

# The host often arrives before any diner. Stage the same worker-prepared
# pages for either one and keep references through a change of venue. The
# shared renderer cache alone is weak and can expire with the outgoing crew.
func prepare_pages(until:int) -> bool:
	if awaiting_pages and preparation:
		var ready=preparation.take_images()
		if ready==null:
			if task>=0 and not WorkerThreadPool.is_task_completed(task):return false
		else:page_queue=ready
		awaiting_pages=false
	while page_queue:
		var key:String=page_queue.keys().front()
		var start:=Time.get_ticks_usec()
		if key=="layers":
			if _uses_normals() and page_queue.layers:service_pages.layers=Normals.acquire(Normals.ACTOR,page_queue.layers)
		else:service_pages[key]=WarmQueue.Look.surface_map(key,page_queue[key])
		page_queue.erase(key)
		Hitches.record(&"service_page",start)
		if until and Time.get_ticks_usec()>=until:return false
	if not pending and preparation and task>=0 and WorkerThreadPool.is_task_completed(task):
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
		preparation=null
	return true

# Immediate walk-ins can still consume any images that are already ready.
func first_materials() -> Array:
	if awaiting_pages or page_queue or service_pages:
		prepare_pages(0)
		return []
	if not preparation:return []
	var images=preparation.take_images()
	if not images:return []
	var textures:=[]
	if images.has("layers") and images.layers and _uses_normals():
		textures.append(Normals.acquire(Normals.ACTOR,images.layers))
	images.erase("layers")
	for id in images:textures.append(WarmQueue.Look.surface_map(id,images[id]))
	return textures

func _upload(item:Dictionary,actor) -> void:
	var ids:PackedStringArray=item.ids
	var cache:=_store(ids)
	if cache.has(ids[0]):return
	var cut:Cut=item.cut
	var start_us:=Time.get_ticks_usec()
	var skin:=cut.bind_skin(actor.rig)
	if not skin:return
	cache[ids[0]]=cut.upload(skin)
	Hitches.record(&"guest_upload",start_us)
	installed+=1
	parse_us+=item.parse_us
	merge_us+=item.merge_us

# Poll only completed work. One speculative upload per frame shares the
# street/room budget. An actual visitor can claim its ready cut immediately.
func warm(view,actor,now:int) -> void:
	if not initialized:_open()
	if not pending or now<next_step:return
	var started:=FrameJobs.start(&"wardrobe")
	if not started:return
	_advance(view,actor)
	FrameJobs.finish(&"wardrobe",started)

# An observer has time to wait for a specific outfit. Let its worker
# finish instead of opening the same file synchronously on a cache miss.
func prepared_for(outfit:PackedStringArray) -> bool:
	if not preparation or task<0 or WorkerThreadPool.is_task_completed(task):return true
	for id in outfit:
		if id in pending and not meshes.has(id) and not preparation.has_result(id):return false
	return true

# Decoding on a worker does not install the cut on the scene thread.
# Prioritize this outfit over speculative styles while the viewer's rig
# can bind its shared skin. Finish any in-progress group before reordering.
func fit_slice(view,actor,outfit:PackedStringArray,until:int) -> bool:
	# A partially installed group has already left the worker queue.
	# Waiting for prepared_for() on that group waits for the entire job.
	if actor and installing:
		_advance(view,actor)
		return false
	if not prepared_for(outfit):return false
	if not actor or not preparation:return true
	for id in outfit:
		if meshes.has(id) or id not in pending:continue
		pending.erase(id)
		pending.append(id)
		_advance(view,actor)
		if Time.get_ticks_usec()>=until or (pending and pending.back()==id):return false
	return true

func _advance(view,actor) -> void:
	if not preparation:
		prefetch()
		return
	if task>=0 and WorkerThreadPool.is_task_completed(task):
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
	if task>=0 and pending.size()==1:return
	var ids:=_panels(pending.back())
	if not installing:installing=preparation.take(ids,self,true)
	if not installing and task>=0 and not _store(ids).has(ids[0]):return
	if installing.has("staged"):
		installing=preparation.decode_step(installing,self)
		if installing:return
	if installing.has("sources"):
		var source:CutImport=installing.sources.pop_front()
		source.install(view.renderer.wardrobe_templates)
		if installing.sources:return
		_unmerged(ids)
	elif installing:_upload(installing,actor)
	installing={}
	pending.pop_back()
	if not pending:preparation=null

func _unmerged(ids:PackedStringArray) -> void:
	# Mark the fallback for each separate panel as well as the group.
	for id in ids:_store(PackedStringArray([id]))[id]={}
	_store(ids)[ids[0]]={}

func _same_skin(a:Skin,b:Skin) -> bool:
	if not a or not b:return false
	if a==b:return true
	if a.get_bind_count()!=b.get_bind_count():return false
	for i in a.get_bind_count():
		if a.get_bind_name(i)!=b.get_bind_name(i) or a.get_bind_bone(i)!=b.get_bind_bone(i):return false
		if not a.get_bind_pose(i).is_equal_approx(b.get_bind_pose(i)):return false
	return true

# The main cache holds a complete cut under its base name. A partial
# outfit (e.g. an apron), a rejected batch or the A/B control may need
# just the base panel. Never substitute a complete garment in that case.
func _store(ids:PackedStringArray) -> Dictionary:
	return separates if ids.size()==1 and groups.has(ids[0]) else meshes

func _prepare(actor,ids:PackedStringArray,templates:Dictionary={}) -> Dictionary:
	var cache:=_store(ids)
	var id:=ids[0]
	if cache.has(id):return cache[id]
	if preparation:
		var item:=preparation.take(ids,self)
		if item.has("cut"):_upload(item,actor)
		if item.has("sources"):
			for source:CutImport in item.sources:source.install(templates)
			_unmerged(ids)
		if cache.has(id):return cache[id]
	# Do not wait on an importer or delay a guest to hide a cache miss.
	var started:=Time.get_ticks_usec()
	cache[id]=_cache(actor,ids)
	Hitches.record(&"guest_unprepared",started)
	return cache[id]

# The synchronous path also handles custom panels and incompatible rigs.
# Feed their actual material overrides through the same geometry builder.
func _cache(actor,ids:PackedStringArray) -> Dictionary:
	var parts:=[]
	var cut:=Cut.new()
	for id in ids:
		var started:=Time.get_ticks_usec()
		if not actor.cache_part(id):return {}
		started=Hitches.record(&"guest_cache_part",started)
		for part:MeshInstance3D in actor.loaded[id]:
			var src:ArrayMesh=part.mesh
			if not parts:
				cut.broad=src.get_blend_shape_count()>0
				cut.broad_mode=src.blend_shape_mode
			if not part.skin or (parts and not _same_skin(parts[0].skin,part.skin)):return {}
			if not part.transform.is_equal_approx(Transform3D.IDENTITY):return {}
			if cut.broad!=(src.get_blend_shape_count()>0):return {}
			if cut.broad and (src.get_blend_shape_count()!=1 or src.get_blend_shape_name(0)!=&"Broad" or src.blend_shape_mode!=cut.broad_mode):return {}
			if cut.broad and DisplayServer.get_name()=="headless":return {}
			for i in src.get_surface_count():
				if src.surface_get_primitive_type(i)!=Mesh.PRIMITIVE_TRIANGLES:return {}
				var paint:=part.get_surface_override_material(i) as ShaderMaterial
				if not paint or paint.get_shader_parameter("use_vertex"):return {}
				var shape:Array=src.surface_get_blend_shape_arrays(i) if cut.broad else []
				if cut.broad and shape.is_empty():return {}
				if not cut.append(id,src.surface_get_arrays(i),shape[0] if cut.broad else [],src.surface_get_material(i),
					paint.get_shader_parameter("finish"),paint.get_shader_parameter("flat_pigment"),false):return {}
			parts.append(part)
		Hitches.record(&"guest_merge",started)
	var upload:=Time.get_ticks_usec()
	cut.levels=_group_levels(cut.spans,cut.triangles)
	upload=Hitches.record(&"guest_levels",upload)
	var recipe:=cut.upload(parts[0].skin)
	Hitches.record(&"guest_upload",upload)
	for part in parts:part.free()
	for id in ids:actor.loaded.erase(id)
	return recipe

func _complete(ids:PackedStringArray,outfit:PackedStringArray) -> bool:
	for panel in ids:
		if panel not in outfit:return false
	return true

# Recycle only synthetic mesh instances from regular diners. Never retain an
# actor, guest identity, source panel, rig attachment, palette or accessory.
# Detached pieces die with the room even if a new party never arrives.
func retire(parts:Array) -> void:
	for panel in parts:
		if rack.size()>=REUSE_LIMIT:break
		if not is_instance_valid(panel):continue
		var piece:MeshInstance3D=panel
		if piece.is_queued_for_deletion() or not piece.get_parent():continue
		var paint:ShaderMaterial=piece.get_surface_override_material(0)
		# A live greeting tween can still own the portrait material on
		# disconnect. The face leaves with its actor, never the next party.
		if not paint or paint.get_shader_parameter("ink_map"):continue
		piece.get_parent().remove_child(piece)
		for key in ["accessory_map","dyes"]:paint.set_shader_parameter(key,null)
		piece.skin=null
		piece.transform=Transform3D.IDENTITY
		piece.visible=true
		piece.layers=1
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		rack.append(piece)
	parts.clear()

func dress(view,actor,style:Dictionary) -> Array:
	if not initialized:_open()
	var outfit:PackedStringArray=view.wardrobe.outfit(style)
	var regular:=PackedStringArray()
	var recipes:=[]
	var covered:=PackedStringArray()
	for id in outfit:
		if id in covered:continue
		if batch_outfits and groups.has(id) and _complete(groups[id],outfit):
			var batch:=_prepare(actor,groups[id],view.renderer.wardrobe_templates)
			if batch:
				recipes.append(batch)
				covered.append_array(groups[id])
				continue
		var single:=_prepare(actor,[id],view.renderer.wardrobe_templates) if directory.has(id) else {}
		if single:recipes.append(single)
		else:regular.append(id)
	actor.equip(regular)
	actor.style(style)
	var dyes:Dictionary=view.appearance.palette(style)
	var belt:String=style.get("belt","")
	var parts:=[]
	for recipe in recipes:
		var reuse:bool=not recipe.has("face") and not rack.is_empty()
		var piece:MeshInstance3D=rack.pop_back() if reuse else MeshInstance3D.new()
		var paint:ShaderMaterial=piece.get_surface_override_material(0) if reuse else ShaderMaterial.new()
		if not reuse or paint.shader!=view.renderer.fills:
			paint.shader=view.renderer.fills
			paint.set_shader_parameter("guest_fabric",true)
			Normals.bind(paint,Normals.ACTOR)
			paint.set_shader_parameter("tailor_map",preload("res://runtime3d/look_render.gd").surface_map("tailoring"))
		if recipe.get("has_gear",false):
			paint.set_shader_parameter("accessory_map",preload("res://runtime3d/look_render.gd").surface_map("accessory"))
		var colors:=PackedColorArray()
		colors.resize(32)
		for k in recipe.colors.size():
			var entry:Array=recipe.colors[k]
			colors[k]=view.appearance.garment_color(entry[0],entry[1],entry[2],dyes,belt)
		paint.set_shader_parameter("dyes",colors)
		if recipe.has("face"):
			paint.set_shader_parameter("ink_map",recipe.face)
			paint.set_shader_parameter("ink_palette",actor.ink_palette)
		piece.mesh=recipe.mesh
		piece.skin=recipe.skin
		piece.skeleton=NodePath("..")
		piece.set_surface_override_material(0,paint)
		if piece.mesh.get_blend_shape_count():piece.set_blend_shape_value(0,1. if style.broad else 0.)
		actor.rig.add_child(piece)
		parts.append(piece)
	return parts

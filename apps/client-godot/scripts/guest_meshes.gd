extends RefCounted
## Guests don't swap clothes in the dining room. Share skinned geometry across
## wearers of a cut and keep a small local dye table for each one. Source rigs,
## the wardrobe editor, portraits and employees remain fully interchangeable.
const SOURCE:="res://runtime3d/data/crowd-lods.bin"
const ERRORS:=[.0035,.009,.021]
var directory:={}
var indices:FileAccess
var start:=0
var meshes:={}
var batch_outfits:=true
var groups:={}
var separates:={}
var initialized:=false

# The server reveals walk-ins only when they arrive. Use pre-opening time
# to prepare the finite set of shared cuts on a staff skeleton. Only the
# file and its own glTF state go to a worker. Never touch a live rig there.
class CutImport:
	var path:String
	var renderer_script:Script
	var document:GLTFDocument
	var state:GLTFState
	func parse() -> void:
		document=GLTFDocument.new()
		state=GLTFState.new()
		if document.append_from_buffer(FileAccess.get_file_as_bytes(path),path.get_base_dir(),state)!=OK:
			state=null
		else:
			renderer_script.prepare_actor(state,path)

	func install(templates:Dictionary) -> void:
		if not state or templates.has(path):return
		var model:=document.generate_scene(state)
		if model:
			var template:=PackedScene.new()
			if template.pack(model)==OK:templates[path]=template
			model.free()

# A finite set of modules for one known outfit. Only parsing touches the
# worker. Construct at most one template on the render thread per frame.
class OutfitImport:
	const Actor=preload("res://runtime3d/wardrobe.gd")
	var task:=-1
	var cut:CutImport
	var modules:PackedStringArray
	var ready:Array[CutImport]=[]

	func _init(ids:PackedStringArray) -> void:
		modules=ids.duplicate()
		modules.append("person")

	func _notification(what:int) -> void:
		if what==NOTIFICATION_PREDELETE and task>=0:WorkerThreadPool.wait_for_task_completion(task)

	# A restored driver is needed before the player takes control. Queue
	# the known cuts in one job while the first street blocks are built.
	# The worker owns only import documents, never the template cache.
	func prefetch(renderer) -> void:
		if task>=0:return
		var seen:Dictionary=renderer.wardrobe_templates.duplicate()
		while modules:
			var id:=modules[modules.size()-1]
			modules.resize(modules.size()-1)
			var path:String=Actor.PATH%Actor.SHIRT_SOURCES.get(id,id)
			if seen.has(path):continue
			seen[path]=true
			var work:=CutImport.new()
			work.path=path
			work.renderer_script=renderer.get_script()
			ready.append(work)
		if ready:task=WorkerThreadPool.add_task(parse_all.bind(ready),false,"Commuter outfit")

	static func parse_all(pieces:Array[CutImport]) -> void:
		for piece in pieces:piece.parse()

	func advance(renderer) -> bool:
		var templates:Dictionary=renderer.wardrobe_templates
		if task>=0:
			if not WorkerThreadPool.is_task_completed(task):return false
			WorkerThreadPool.wait_for_task_completion(task)
			task=-1
			if cut:
				cut.install(templates)
				cut=null
				return false
		if ready:
			ready.pop_front().install(templates)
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

var pending:Array=[]
var next_step:=0
var loading:CutImport
var task:=-1

func _notification(what:int) -> void:
	if what==NOTIFICATION_PREDELETE and task>=0:
		WorkerThreadPool.wait_for_task_completion(task)

func _open() -> void:
	initialized=true
	if not FileAccess.file_exists(SOURCE):return
	indices=FileAccess.open(SOURCE,FileAccess.READ)
	var size:=indices.get_32()
	directory=JSON.parse_string(indices.get_buffer(size).get_string_from_utf8())
	start=indices.get_position()
	pending=directory.keys()
	# Only group matching cuts that have a baked index for every panel.
	# Keep a single pending entry per group. Each import still gets its
	# own worker and scene-generation step before the shared mesh is built.
	for id in directory:
		if directory.has(id+"_front"):
			groups[id]=PackedStringArray([id,id+"_front"])
		elif directory.has(id+"_upper") and directory.has(id+"_belt"):
			groups[id]=PackedStringArray([id,id+"_upper",id+"_belt"])
		if batch_outfits and groups.has(id):
			for panel in groups[id].slice(1):pending.erase(panel)
	# The baked index starts with the most expensive pieces (faces).
	pending.reverse()
	next_step=Time.get_ticks_msec()+1000

# Advance one cut at a time. Keep scene generation and mesh merging on
# separate frames. A real arrival always takes precedence over prediction.
func warm(view,actor,now:int) -> void:
	if not initialized:_open()
	if not pending or now<next_step:return
	var templates:Dictionary=view.renderer.wardrobe_templates
	if task>=0:
		if not WorkerThreadPool.is_task_completed(task):return
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
		loading.install(templates)
		if not templates.has(loading.path):pending.pop_back()
		loading=null
		next_step=now+150
		return
	while pending:
		var id:String=pending.back()
		var ids:=PackedStringArray([id])
		if batch_outfits and groups.has(id) and meshes.get(id,true):
			ids=groups[id]
		if _store(ids).has(id):
			pending.pop_back()
			continue
		for panel in ids:
			var path:String=view.wardrobe.PATH%panel
			if templates.has(path):continue
			loading=CutImport.new()
			loading.path=path
			loading.renderer_script=view.renderer.get_script()
			task=WorkerThreadPool.add_task(loading.parse,false,"Guest wardrobe")
			return
		pending.pop_back()
		# Use only the actor's bind pose. Never borrow a live garment or
		# bake an employee's colors into the guest templates.
		var target=view.wardrobe.new()
		target.rig=actor.rig
		target.load_part=actor.load_part
		var before:int=view.renderer.contours.size()
		_prepare(target,ids)
		for pieces in target.loaded.values():
			for piece in pieces:piece.free()
		target.free()
		view.renderer.contours.resize(before)
		next_step=now+150
		return

func _levels(id:String,total:int) -> Dictionary:
	var levels:={}
	var last:=total
	for i in ERRORS.size():
		var block:Array=directory[id][i]
		if block[1]>=last*4:continue
		indices.seek(start+int(block[0]))
		var ix:=indices.get_buffer(int(block[1])).to_int32_array()
		levels[ERRORS[i]]=ix
		last=ix.size()
	return levels

# A panel may skip a level when simplification did not remove any
# triangles. Carry its last indices forward while its neighbors simplify.
func _group_levels(spans:Array,triangles:PackedInt32Array) -> Dictionary:
	if spans.size()==1:return _levels(spans[0].id,triangles.size())
	for i in spans.size():
		var span:Dictionary=spans[i]
		var end:int=spans[i+1].first if i+1<spans.size() else triangles.size()
		span.current=triangles.slice(span.first,end)
		span.levels=_levels(span.id,end-span.first)
	var result:={}
	for error in ERRORS:
		var changed:=false
		for span in spans:
			if not span.levels.has(error):continue
			var ix:PackedInt32Array=span.levels[error]
			if span.offset:
				for j in ix.size():ix[j]+=span.offset
			span.current=ix
			changed=true
		if changed:
			var combined:=PackedInt32Array()
			for span in spans:combined.append_array(span.current)
			result[error]=combined
	return result

func _same_skin(a:Skin,b:Skin) -> bool:
	if not a or not b:return false
	if a==b:return true
	if a.get_bind_count()!=b.get_bind_count():return false
	for i in a.get_bind_count():
		if a.get_bind_name(i)!=b.get_bind_name(i) or a.get_bind_bone(i)!=b.get_bind_bone(i):return false
		if not a.get_bind_pose(i).is_equal_approx(b.get_bind_pose(i)):return false
	return true

func _build(parts:Array,owners:PackedStringArray) -> ArrayMesh:
	var pos:=PackedVector3Array()
	var norm:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var dye:=PackedVector2Array()
	var bones:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	var triangles:=PackedInt32Array()
	var broad_pos:=PackedVector3Array()
	var broad_norm:=PackedVector3Array()
	var broad:bool=parts[0].mesh.get_blend_shape_count()>0
	var swatch:=0
	var spans:=[]
	for p in parts.size():
		var part:MeshInstance3D=parts[p]
		var src:ArrayMesh=part.mesh
		if not p or owners[p]!=owners[p-1]:
			spans.append({"id":owners[p],"first":triangles.size(),"offset":pos.size()})
		if not _same_skin(parts[0].skin,part.skin):return null
		if not part.transform.is_equal_approx(Transform3D.IDENTITY):return null
		if broad!=(src.get_blend_shape_count()>0):return null
		if broad and (src.get_blend_shape_count()!=1 or src.get_blend_shape_name(0)!=&"Broad"):return null
		if broad and src.blend_shape_mode!=parts[0].mesh.blend_shape_mode:return null
		# The dummy graphics driver discards blend shape buffers.
		if broad and DisplayServer.get_name()=="headless":return null
		for i in src.get_surface_count():
			if src.surface_get_primitive_type(i)!=Mesh.PRIMITIVE_TRIANGLES:return null
			var paint:=part.get_surface_override_material(i) as ShaderMaterial
			if not paint or swatch>=32 or paint.get_shader_parameter("use_vertex"):return null
			var finish:float=paint.get_shader_parameter("finish")
			if paint.get_shader_parameter("portrait"):
				# One ink map per draw. Never share it across different panels.
				if owners[0]!=owners[-1]:return null
				finish=-1.
			# Keep flat ink independent of texture (e.g. a pale lock of hair).
			var selector:=swatch+32 if paint.get_shader_parameter("flat_pigment") else swatch
			var arrays:=src.surface_get_arrays(i)
			if not arrays[Mesh.ARRAY_INDEX] or not arrays[Mesh.ARRAY_NORMAL]:return null
			if not arrays[Mesh.ARRAY_BONES] or not arrays[Mesh.ARRAY_WEIGHTS]:return null
			if arrays[Mesh.ARRAY_BONES].size()!=4*arrays[Mesh.ARRAY_VERTEX].size():return null
			var offset:=pos.size()
			var local:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			if offset:
				for j in local.size():local[j]+=offset
			triangles.append_array(local)
			pos.append_array(arrays[Mesh.ARRAY_VERTEX])
			norm.append_array(arrays[Mesh.ARRAY_NORMAL])
			if arrays[Mesh.ARRAY_TEX_UV]:uv.append_array(arrays[Mesh.ARRAY_TEX_UV])
			else:uv.resize(pos.size())
			var tags:=PackedVector2Array()
			tags.resize(pos.size()-offset)
			tags.fill(Vector2(selector,finish))
			dye.append_array(tags)
			swatch+=1
			bones.append_array(arrays[Mesh.ARRAY_BONES])
			weights.append_array(arrays[Mesh.ARRAY_WEIGHTS])
			if broad:
				var blends:=src.surface_get_blend_shape_arrays(i)
				if blends.is_empty():return null
				broad_pos.append_array(blends[0][Mesh.ARRAY_VERTEX])
				broad_norm.append_array(blends[0][Mesh.ARRAY_NORMAL])
	var merged:=ArrayMesh.new()
	var result:=[]
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX]=pos
	result[Mesh.ARRAY_NORMAL]=norm
	result[Mesh.ARRAY_TEX_UV]=uv
	result[Mesh.ARRAY_TEX_UV2]=dye
	result[Mesh.ARRAY_BONES]=bones
	result[Mesh.ARRAY_WEIGHTS]=weights
	result[Mesh.ARRAY_INDEX]=triangles
	var shapes:Array[Array]=[]
	if broad:
		merged.add_blend_shape(&"Broad")
		merged.blend_shape_mode=parts[0].mesh.blend_shape_mode
		var shape:=[]
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX]=broad_pos
		shape[Mesh.ARRAY_NORMAL]=broad_norm
		shapes.append(shape)
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,result,shapes,_group_levels(spans,triangles))
	return merged

# The main cache holds a complete cut under its base name. A partial
# outfit (e.g. an apron), a rejected batch or the A/B control may need
# just the base panel. Never substitute a complete garment in that case.
func _store(ids:PackedStringArray) -> Dictionary:
	return separates if ids.size()==1 and groups.has(ids[0]) else meshes

func _prepare(actor,ids:PackedStringArray) -> Dictionary:
	var cache:=_store(ids)
	var id:=ids[0]
	if not cache.has(id):
		cache[id]=_cache(actor,ids)
		if ids.size()>1 and not cache[id]:
			# Warm incompatible panels separately on later frames.
			pending.append_array(Array(ids))
	return cache[id]

# Keep only the bind pose and material recipes. Every later diner wearing
# this cut can skip the glTF nodes, validation and individual paint objects.
func _cache(actor,ids:PackedStringArray) -> Dictionary:
	var parts:=[]
	var owners:=PackedStringArray()
	for id in ids:
		if not actor.cache_part(id):return {}
		for part in actor.loaded[id]:
			parts.append(part)
			owners.append(id)
	var mesh:=_build(parts,owners)
	if not mesh:return {}
	var recipe:={"mesh":mesh,"skin":parts[0].skin,"colors":[]}
	for p in parts.size():
		var part:MeshInstance3D=parts[p]
		for i in part.mesh.get_surface_count():
			var material:StandardMaterial3D=part.mesh.surface_get_material(i)
			var shader:=part.get_surface_override_material(i) as ShaderMaterial
			if shader.get_shader_parameter("accessory_map"):recipe.has_gear=true
			recipe.colors.append([owners[p],material.resource_name,material.albedo_color])
			if material.resource_name.begins_with("portrait_"):recipe.face=material.albedo_texture
		part.free()
	for id in ids:actor.loaded.erase(id)
	return recipe

func _complete(ids:PackedStringArray,outfit:PackedStringArray) -> bool:
	for panel in ids:
		if panel not in outfit:return false
	return true

func dress(view,actor,style:Dictionary) -> void:
	if not initialized:_open()
	var outfit:PackedStringArray=view.wardrobe.outfit(style)
	var regular:=PackedStringArray()
	var recipes:=[]
	var covered:=PackedStringArray()
	for id in outfit:
		if id in covered:continue
		if batch_outfits and groups.has(id) and _complete(groups[id],outfit):
			var batch:=_prepare(actor,groups[id])
			if batch:
				recipes.append(batch)
				covered.append_array(groups[id])
				continue
		var single:=_prepare(actor,[id]) if directory.has(id) else {}
		if single:recipes.append(single)
		else:regular.append(id)
	actor.equip(regular)
	actor.style(style)
	var dyes:Dictionary=view.appearance.palette(style)
	var belt:String=style.get("belt","")
	for recipe in recipes:
		var paint:=ShaderMaterial.new()
		paint.shader=view.renderer.fills
		paint.set_shader_parameter("guest_fabric",true)
		const Normals=preload("res://runtime3d/normal_pages.gd")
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
		var piece:=MeshInstance3D.new()
		piece.mesh=recipe.mesh
		piece.skin=recipe.skin
		piece.skeleton=NodePath("..")
		piece.set_surface_override_material(0,paint)
		if style.broad and piece.mesh.get_blend_shape_count():piece.set_blend_shape_value(0,1.)
		actor.rig.add_child(piece)

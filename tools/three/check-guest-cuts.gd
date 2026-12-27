extends "check-guest-wardrobe.gd"
## Headless equivalence for both the data-only builder and the live room queue.
const Guest=preload("res://scripts/guest_meshes.gd")
const Cut=preload("res://scripts/guest_cut.gd")

# The dummy driver discards blend shapes. Read those independently from
# the GLB and round-trip their attributes as an ordinary array surface.
func check_morph(cut:Cut,ids:PackedStringArray,actor) -> bool:
	var offset:=0
	var base_cut:=Cut.new()
	for id in ids:
		assert(actor.cache_part(id))
		for part in actor.loaded[id]:
			assert(part.mesh.get_blend_shape_count()==1 and part.mesh.blend_shape_mode==cut.broad_mode)
			for i in part.mesh.get_surface_count():
				var paint:ShaderMaterial=part.get_surface_override_material(i)
				assert(base_cut.append(id,part.mesh.surface_get_arrays(i),[],part.mesh.surface_get_material(i),
					paint.get_shader_parameter("finish"),paint.get_shader_parameter("flat_pigment"),false))
		var source:=Guest.CutImport.new()
		source.path=wardrobe.PATH%id
		source.renderer_script=Renderer
		source.parse()
		for model in source.state.meshes:
			var mesh:ImporterMesh=model.mesh
			assert(mesh.get_blend_shape_count()==1 and mesh.get_blend_shape_name(0)=="Broad")
			assert(cut.broad_mode==mesh.get_blend_shape_mode())
			for i in mesh.get_surface_count():
				var shape:=mesh.get_surface_blend_shape_arrays(i,0)
				var end:int=offset+shape[Mesh.ARRAY_VERTEX].size()
				var base:=mesh.get_surface_arrays(i)
				for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL]:base[slot]=shape[slot]
				var temp:=ArrayMesh.new()
				temp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,base)
				var reference:=temp.surface_get_arrays(0)
				assert(reference[Mesh.ARRAY_VERTEX]==cut.broad_pos.slice(offset,end),id)
				assert(reference[Mesh.ARRAY_NORMAL]==cut.broad_norm.slice(offset,end),id)
				offset=end
	assert(offset>0 and offset==cut.pos.size())
	for field in ["pos","norm","uv","dye","bones","weights","triangles","recipe"]:
		assert(base_cut[field]==cut[field],ids[0]+" base "+field)
	return true

func check_indices() -> bool:
	var lods:=Guest.Levels.new()
	lods.open_levels()
	var total:=0
	for blocks in lods.directory.values():
		for block in blocks:
			var actual:=lods._read_indices(block)
			assert(actual.size()*4==int(block[1]))
			total+=actual.size()
	assert(total>0)
	print(total," staged detail indices in ",lods.indices.get_length()," bytes")
	var path:="user://test-guest-indices-%d-%d.bin"%[OS.get_process_id(),Time.get_ticks_usec()]
	var sample:=PackedInt32Array([15,7,0,1,3,128,679,514,4097])
	var raw:=sample.to_byte_array()
	var compressed:=raw.compress(FileAccess.COMPRESSION_ZSTD)
	var legacy:=[0,raw.size()]
	var packed:=[raw.size(),raw.size(),compressed.size()]
	var invalid:=[raw.size()+compressed.size(),12]
	var header:=JSON.stringify({"valid":[legacy,packed,legacy],"truncated":[legacy,invalid,packed]}).to_utf8_buffer()
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_32(header.size())
	file.store_buffer(header)
	file.store_buffer(raw)
	file.store_buffer(compressed)
	file.close()
	lods.open_levels(path)
	assert(lods.directory.size()==1 and lods.directory.has("valid"))
	assert(lods._read_indices(legacy)==sample and lods._read_indices(packed)==sample)
	lods.indices.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return true

func check_data() -> bool:
	var actor:=wardrobe.new()
	room.add_child(actor)
	actor.setup(renderer.load_art)
	var cache:=Guest.new()
	cache._open()
	var queue:=Guest.WarmQueue.new()
	var samples:=0
	var morphs:=0
	for id in cache.pending:
		var ids:=cache._panels(id)
		var item:=queue.prepare(ids,cache)
		assert(item.has("cut"),id)
		var cut:Cut=item.cut
		var skin:=cut.bind_skin(actor.rig)
		assert(skin and cut.levels and cut.levels==cache._group_levels(cut.spans,cut.triangles),id)
		if cut.broad:
			if not check_morph(cut,ids,actor):return false
			morphs+=1
			continue
		var uploaded:=cut.upload(skin)
		var old:=cache._prepare(actor,ids)
		assert(old and cache._same_skin(old.skin,skin),id)
		assert(old.colors==uploaded.colors and old.get("has_gear")==uploaded.get("has_gear"),id)
		assert(old.has("face")==uploaded.has("face"),id)
		if old.has("face"):
			assert(old.face.get_size()==uploaded.face.get_size(),id)
			assert(old.face.get_image().get_data()==uploaded.face.get_image().get_data(),id)
		var actual:Array=uploaded.mesh.surface_get_arrays(0)
		var expected:Array=old.mesh.surface_get_arrays(0)
		for slot in actual.size():
			assert(actual[slot]==expected[slot],"%s array %d"%[id,slot])
			if actual[slot]!=null:samples+=actual[slot].size()
	assert(samples>0 and morphs>0)
	print(cache.pending.size()," cuts, ",samples," matched array entries and ",morphs," Broad morphs")
	actor.free()
	return true

func release_party(diners) -> void:
	for g in diners.guests.values():diners._remove(g)
	diners.guests.clear()

func check_queue() -> bool:
	var diners:=Diners.new()
	diners.along=Vector3.RIGHT
	diners.inside=Vector3.BACK
	var cache:=diners.outfits
	var started:=Time.get_ticks_usec()
	cache.prefetch()
	diners.prioritize_outfits({"shift":{"openingQueue":[LINE[0]]},"parties":[{"id":"player","kind":"player","size":1},LINE[1]]})
	assert(diners.prioritized and diners.guests.is_empty())
	var task:=cache.task
	cache.prefetch()
	assert(task>=0 and task==cache.task)
	while not WorkerThreadPool.is_task_completed(task) and Time.get_ticks_usec()-started<10000000:
		OS.delay_msec(2)
	assert(WorkerThreadPool.is_task_completed(task) and renderer.wardrobe_templates.is_empty())
	if DisplayServer.get_name()=="headless":
		# File acquisition still runs in parallel. The dummy driver must
		# not receive material allocations until the owner claims a cut.
		assert(cache.preparation.ready.size()>0)
		for item in cache.preparation.ready.values():
			for source in item.staged:assert(not source.loader and not source.staged.is_empty())
	var elapsed:=Time.get_ticks_usec()-started
	var images:Dictionary=cache.preparation.textures
	for id in ["tailoring","accessory"]:
		if not images.has(id):continue
		var reference:=Guest.Normals.decode(id)
		reference.generate_mipmaps()
		assert(images[id].get_data()==reference.get_data())
	if images.has("layers"):
		var original:=Guest.Normals.read_pages(Guest.Normals.ACTOR)
		for i in original.size():assert(original[i].get_data()==images.layers[i].get_data())
	# A whole party arrives before the first spare upload frame.
	diners._queue(self,LINE,180000,{})
	assert(cache.installed>0 and cache.pending)
	var first:=signatures(diners)
	var portraits:=[]
	for guest in diners.guests.values():
		for piece in guest.panels:
			var paint:ShaderMaterial=piece.get_surface_override_material(0)
			if paint.get_shader_parameter("ink_map"):
				portraits.append(paint)
				paint.set_shader_parameter("displeasure",.98)
			else:
				piece.hide()
				piece.layers=4
				piece.position=Vector3.UP
				piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	assert(portraits.size()==diners.guests.size())
	var actor=diners.guests["queue_a/0"].actor
	while cache.pending:
		var count:=cache.installed
		cache.warm(self,actor,Time.get_ticks_msec())
		assert(cache.installed-count<=1)
	assert(not cache.preparation and cache.task<0)
	print("Worker ",elapsed*.001," ms. Total parse ",cache.parse_us*.001," ms, merge ",cache.merge_us*.001," ms for ",cache.installed," direct uploads")
	for i in 3:
		release_party(diners)
		await process_frame
		assert(cache.rack and cache.rack.size()<=cache.REUSE_LIMIT)
		var ids:=[]
		for piece in cache.rack:
			assert(not piece.get_parent() and not piece.skin)
			assert(piece.visible and piece.layers==1 and piece.transform==Transform3D.IDENTITY)
			assert(piece.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
			ids.append(piece.get_instance_id())
			for key in ["ink_map","ink_palette","dyes","accessory_map"]:
				assert(piece.get_surface_override_material(0).get_shader_parameter(key)==null)
		diners._queue(self,[{"id":"crowd","size":15,"arrivedAt":0}] if i==0 else LINE,180000,{})
		for guest in diners.guests.values():
			for part in guest.panels:
				assert(not part.get_surface_override_material(0) in portraits)
				ids.erase(part.get_instance_id())
		assert(ids.size()==cache.rack.size())
		if i:assert(signatures(diners)==first)
	release_party(diners)
	assert(cache.rack.size()==cache.REUSE_LIMIT)
	# An external room teardown can run ahead of a party removal.
	diners._queue(self,[LINE[0]],180000,{})
	for guest in diners.guests.values():
		guest.actor.free()
		diners._remove(guest)
		assert(guest.panels.is_empty())
	var released:WeakRef=weakref(cache.rack[0])
	diners=null
	cache=null
	assert(not released.get_ref())
	return true

func run() -> void:
	root.add_child(room)
	renderer=Renderer.new()
	renderer.shaders(true)
	if not check_indices() or not check_data():
		quit(1)
		return
	renderer.free()
	renderer=Renderer.new()
	renderer.shaders(true)
	if not await check_queue():
		quit(1)
		return
	for node in room.get_children():node.free()
	renderer.free()
	# Cancel both an active import and a complete preview that was never
	# consumed. Neither a worker callback nor its result can reach the room.
	for ready in [false,true]:
		var cancelled:=Guest.new()
		cancelled.prefetch()
		var job:=cancelled.preparation
		if ready:
			while not WorkerThreadPool.is_task_completed(cancelled.task):await process_frame
			assert(not job.ready.is_empty())
		var started:=Time.get_ticks_usec()
		cancelled=null
		assert(job.cancelled and not job.ready and not job.textures)
		print("Discard ", "ready" if ready else "active", " queue ",Time.get_ticks_usec()-started," us")
		var retiring:WeakRef=weakref(job)
		job=null
		assert(retiring.get_ref())
		for frame in 100:
			if not Guest.Retirement.tasks:break
			await process_frame
		assert(not Guest.Retirement.tasks and not retiring.get_ref())
	print("Guest cut data, queue, reuse and cancellation passed")
	quit()

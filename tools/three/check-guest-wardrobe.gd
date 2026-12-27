extends SceneTree
## Replay the two opening parties with real wardrobe assets, no server or save.
const Diners=preload("res://scripts/live_diners.gd")
const Renderer=preload("res://runtime3d/look_render.gd")
const wardrobe=preload("res://runtime3d/wardrobe.gd")
const appearance=preload("res://runtime3d/appearance.gd")
const ACTOR_SCALE:=preload("res://scripts/world_scale.gd").ACTOR
const LINE:=[{"id":"queue_a","size":2,"arrivedAt":0},{"id":"queue_b","size":3,"arrivedAt":180000}]
var room:=Node3D.new()
var renderer

func _initialize() -> void:
	run.call_deferred()

func signatures(diners) -> Array:
	var rows:=[]
	for guest in diners.guests.values():
		var pieces:=[]
		for piece in guest.actor.find_children("*","MeshInstance3D",true,false):
			var surfaces:=[]
			for i in piece.mesh.get_surface_count():
				var paint=piece.get_surface_override_material(i)
				var colors=paint.get_shader_parameter("dyes") if paint is ShaderMaterial else null
				if colors:assert(paint.get_shader_parameter("tailor_map")==Renderer.surface_map("tailoring"))
				surfaces.append([piece.mesh.surface_get_array_len(i),piece.mesh.surface_get_array_index_len(i),colors])
			pieces.append(surfaces)
		rows.append([guest.identity,guest.style,guest.actor.position,guest.seat,guest.table,guest.queued,pieces])
	return rows

func check_surfaces(cache) -> void:
	# Merged guests share the same UVs and finish tags across all LODs.
	# Flat ink on one lock or ear must not erase its surface finish.
	for cut in ["hair","ash","slacks"]:
		var mesh:ArrayMesh=cache.meshes[cut].mesh
		var arrays:=mesh.surface_get_arrays(0)
		var coords:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		var tags:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2]
		assert(coords.size()==tags.size() and coords[0]!=coords[coords.size()/2])
		match cut:
			"hair":assert(tags.has(Vector2(34.,-3.)))
			"ash":assert(tags.has(Vector2(1.,-1.)) and tags.has(Vector2(34.,-2.)))
			"slacks":assert(tags[0].y>0.)
	# Employee clothing can still change at runtime. Check the original
	# rigged panels with missing UVs, including their body shape controls.
	var shirt:Node3D=renderer.load_art(wardrobe.PATH%"oxford",0)
	var panel:MeshInstance3D=shirt.find_children("*","MeshInstance3D",true,false).front()
	var paint:ShaderMaterial=panel.get_surface_override_material(0)
	assert(panel.skin and panel.find_blend_shape_by_name("Broad")>=0)
	assert(paint.get_shader_parameter("actor_paint") and paint.get_shader_parameter("finish")>0.)
	assert(paint.get_shader_parameter("tailor_map").get_width()==512)
	assert(panel.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]!=null)
	shirt.free()

func replay(warm:bool,preopen:=false) -> Array:
	var diners:=Diners.new()
	renderer=Renderer.new()
	renderer.shaders(true)
	diners.along=Vector3.RIGHT
	diners.inside=Vector3.BACK
	if not preopen:diners._queue(self,[LINE[0]],0,{})
	var cache=diners.outfits
	if warm:
		var initial:=signatures(diners)
		var actor=diners._make(self,"trainer",0,0,true).actor if preopen else diners.guests["queue_a/0"].actor
		var loaded:Array=actor.loaded.keys()
		var worn:Array=actor.active.keys()
		var now:=Time.get_ticks_msec()
		if preopen:cache.warm(self,actor,now)
		var peak:=0
		# Advance the cache clock but allow the real renderer's shared
		# foreground budget to reset before each step.
		var deadline:=now+10000
		while cache.pending and Time.get_ticks_msec()<deadline:
			now+=200
			var started:=Time.get_ticks_usec()
			cache.warm(self,actor,now)
			peak=maxi(peak,Time.get_ticks_usec()-started)
			if DisplayServer.get_name()!="headless":await process_frame
			elif cache.task>=0:OS.delay_msec(2)
		assert(cache.directory and not cache.pending and cache.task<0)
		assert(actor.loaded.keys()==loaded and actor.active.keys()==worn and renderer.contours.is_empty())
		assert(signatures(diners)==initial)
		check_surfaces(cache)
		print("Prepared ",cache.meshes.size()," guest cuts. Peak foreground step ",peak*.001," ms")
	if preopen:
		var first:=Time.get_ticks_usec()
		diners._queue(self,[LINE[0]],0,{})
		print("Two first arrivals after pre-open ",(Time.get_ticks_usec()-first)*.001," ms")
	diners._queue(self,LINE,179999,{})
	assert(diners.guests.size()==2)
	var before:int=cache.meshes.size()
	var started:=Time.get_ticks_usec()
	diners._queue(self,LINE,180000,{})
	print("Warm " if warm else "Cold ","three arrivals ",(Time.get_ticks_usec()-started)*.001," ms")
	assert(diners.guests.size()==5 and (cache.meshes.size()==before)==warm)
	var result:=signatures(diners)
	for node in room.get_children():node.free()
	renderer.free()
	return result

func check_overlap(expected:Array) -> void:
	var diners:=Diners.new()
	renderer=Renderer.new()
	renderer.shaders(true)
	diners.along=Vector3.RIGHT
	diners.inside=Vector3.BACK
	diners._queue(self,[LINE[0]],0,{})
	var cache=diners.outfits
	var actor=diners.guests["queue_a/0"].actor
	var head:String=wardrobe.HEADS[appearance.visitor("queue_b/0",0).head]
	var path:=wardrobe.PATH%head
	assert(not cache.meshes.has(head))
	cache.pending=[head]
	if DisplayServer.get_name()!="headless":await process_frame
	cache.warm(self,actor,cache.next_step)
	assert(cache.task>=0)
	# A walk-in can request the same cut before the next cache step.
	diners._queue(self,LINE,180000,{})
	# A completed direct upload needs no swappable template.
	var live=renderer.wardrobe_templates.get(path)
	var mesh=cache.meshes[head].mesh
	var deadline:=Time.get_ticks_msec()+10000
	while cache.pending and Time.get_ticks_msec()<deadline:
		cache.warm(self,actor,cache.next_step)
		if DisplayServer.get_name()!="headless":await process_frame
		elif cache.task>=0:OS.delay_msec(2)
	assert(not cache.pending and renderer.wardrobe_templates.get(path)==live and cache.meshes[head].mesh==mesh)
	assert(signatures(diners)==expected)
	# Leaving a room with a pending load must also release the worker.
	cache.pending=cache.directory.keys()
	cache.warm(self,actor,cache.next_step)
	assert(cache.task>=0)
	for node in room.get_children():node.free()
	renderer.free()

func run() -> void:
	root.add_child(room)
	var cold:=await replay(false)
	var warm:=await replay(true)
	var preopened:=await replay(true,true)
	if cold!=warm or cold!=preopened:
		push_error("Guest identities, styling, geometry or positions changed during warmup")
		quit(1)
		return
	await check_overlap(cold)
	print("Guest wardrobe replay passed")
	quit()

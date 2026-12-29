extends SceneTree
## Counter geometry, editor previews and service actors, offline.
const Room=preload("res://scripts/iso_room.gd")
const Editor=preload("res://scripts/site_editor.gd")
var view:=Room.new()

func _initialize() -> void:
	run.call_deferred()

func icons() -> void:
	var target:=SubViewport.new()
	target.size=Vector2i(1088,816)
	target.transparent_bg=true
	target.msaa_3d=Viewport.MSAA_4X
	target.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(target)
	var stage:=Node3D.new()
	target.add_child(stage)
	var lens:=Camera3D.new()
	target.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.position=Vector3(-1.8,2.9,-4.)
	lens.look_at(Vector3(0,.48,0))
	var light:=DirectionalLight3D.new()
	target.add_child(light)
	light.rotation_degrees=Vector3(-46,150,0)
	light.light_energy=1.16
	lens.environment=Environment.new()
	lens.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	lens.environment.ambient_light_color=Color.WHITE
	lens.environment.ambient_light_energy=.68
	for key in ["bar-seat","bar-pair"]:
		var model:=view.bar_seating.place(stage,Vector3.ZERO,view.library.index[key])
		lens.size=1.59 if key=="bar-pair" else 1.49
		for i in 5:await process_frame
		await RenderingServer.frame_post_draw
		var image:=target.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		image.resize(544,408,Image.INTERPOLATE_BILINEAR)
		assert(image.save_png(ProjectSettings.globalize_path("res://assets/objects/generated/"+key+".png"))==OK)
		model.queue_free()
	target.queue_free()

func run() -> void:
	view.playable=true
	root.add_child(view)
	view.size=Vector2(1600,900)
	var well:={"id":"well","definitionId":"bar-well","rotation":0,"x":4,"y":7}
	var one:={"id":"one","definitionId":"bar-seat","rotation":0,"variant":"alternate","x":2,"y":7}
	var pair:={"id":"pair","definitionId":"bar-pair","rotation":0,"x":8,"y":7}
	# A cancelled walk past the venue must leave the next room with its
	# own counters. Compare all four worker meshes to the synchronous build.
	var counters:=[one,pair,one,{"definitionId":"bar-seat"},{"definitionId":"bar-pair","variant":"alternate"}]
	var jobs:=preload("res://scripts/room_imports.gd").new()
	jobs.prepare(view,counters)
	assert(jobs.counters.entries.size()==4)
	jobs.cancel()
	assert(not jobs.counters and not view.bar_seating.geometry)
	jobs.prepare(view,counters)
	while not jobs.counters_ready(view):await process_frame
	assert(view.bar_seating.geometry.size()==4)
	jobs.cancel()
	var original:=preload("res://scripts/bar_seating.gd").new()
	for key in view.bar_seating.geometry:
		var entry:Dictionary=view.library.index[key]
		var direct:=original._counter(key,entry)
		var baked:=view.bar_seating._counter(key,entry)
		assert(baked.surface_get_arrays(0)==direct.surface_get_arrays(0))
		assert(baked.get_aabb()==direct.get_aabb())
	jobs.prepare(view,counters)
	assert(not jobs.counters)
	jobs.prepare(view,[well,{"definitionId":"bar-well","rank":2}])
	assert(jobs.counters.parts.size()==3)
	while not jobs.counters_ready(view):await process_frame
	var reference:=preload("res://scripts/bar_well.gd").new()
	for key in ["bar","bar-display","clear_glass"]:
		var baked:=view.bar_art._mount_part(key)
		var direct:=reference._glassware() if key=="clear_glass" else reference._counter(key=="bar-display")
		assert(baked.surface_get_arrays(0)==direct.surface_get_arrays(0))
		assert(baked.surface_get_material(0)==direct.surface_get_material(0))
	assert(not view.bar_art.prepared_parts)
	jobs.cancel()
	var cells:=[]
	var flags:=[]
	var editor:=Editor.new()
	for y in 16:
		for x in 16:
			cells.append({"x":x,"y":y,"surfaceId":"oak-plank"})
			flags.append(0)
			editor.tiles[Vector2i(x,y)]="oak-plank"
	editor.plan={"objects":[well,one]}
	editor.catalog={"bar-well":{"width":4,"height":2},"bar-seat":{"width":2,"height":2}}
	editor.drag={"sku":"bar-pair","rotation":0,"ref":""}
	var spot:=Rect2(8,7,3,2)
	assert(not editor._bar_issue(spot))
	assert(editor._bar_issue(Rect2(9,7,3,2)))
	editor.partitions[Vector2i(7,8)]=1
	assert(editor._bar_issue(spot))
	editor.partitions.clear()
	editor.drag.rotation=180
	assert(editor._bar_issue(spot))
	editor.drag.rotation=0
	editor.protected_cells[Vector2i(9,6)]=true
	assert(editor._bar_issue(spot))
	root.add_child(editor)
	editor.free()
	var layout:={"width":16,"height":16,"walls":[],"objects":[one,well,pair],"cells":cells,
		"collision":{"width":16,"height":16,"boxes":[],"cells":flags},
		"entrance":{"x":.5,"y":.5,"edge":"north"},"lot":{"area":"City","width":16,"height":16}}
	view.update_snapshot({"layout":layout,"parties":[]})
	for key in ["bar-seat-alt","bar-pair"]:
		assert(view.bar_seating.meshes[key].surface_get_material(0) is ShaderMaterial)
	view.diners._routes(view,layout)
	for table in ["one","pair","pair/2"]:
		var entry:Dictionary=view.diners.tables[table].entry
		assert(entry.seats.size()==1)
		assert(view.diners.tables.has("pair/2"))
		var g:Dictionary=view.diners._trainer(view,table)
		g.sign.hide()
		g.plate.show()
		assert(absf(g.plate.position.y-.945)<.001)
		assert(g.plate.position.z>4. and g.plate.position.z<4.5)
		assert(g.aim.origin.z<4.)
		assert(absf(g.aim.origin.y+g.pull.y)<.001)
	if DisplayServer.get_name()!="headless":
		if "--icon" in OS.get_cmdline_user_args():await icons()
		view.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		view.lens.fov=48.
		view.lens.near=.035
		view.lens.position=Vector3(5.1,1.71,6.75)
		view.lens.look_at(Vector3(3.5,.96,4))
		var keylight:=DirectionalLight3D.new()
		view.room.add_child(keylight)
		keylight.rotation_degrees=Vector3(-38,-30,0)
		for i in 12:await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("bar-seating.png"))==OK)
	print("Counter pair, single seat, service positions and editor joints verified")
	view.queue_free()
	await process_frame
	quit()

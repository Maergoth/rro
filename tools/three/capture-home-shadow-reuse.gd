extends SceneTree
## Opt-in matched comparison. No game input, mouse capture, world connection
## or writes to a save. Use -- --rendered <output-directory> [--rt] [--approach]. A
## headless run only validates construction, lamp selection and the edit.
const Room=preload("res://scripts/home_room.gd")
const Video=preload("res://scripts/video_settings.gd")
const SIZE:=Vector2i(1600,900)
var view:Room
var output:=""
var failed:=false

class StreetProbe:
	func show_room(_lot,_view) -> void:pass

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless":
		if args.size()<2 or args[0]!="--rendered" or not args[1].is_absolute_path():
			quit(1)
			return
		output=args[1]
		if DirAccess.make_dir_recursive_absolute(output)!=OK:
			quit(1)
			return
	create_timer(70.).timeout.connect(quit.bind(1))
	run.call_deferred()

func capture(label:String,hour:String) -> void:
	view.outdoor_light({"localTime":hour})
	view.lens.look_at_from_position(Vector3(4.28,1.59,6.37),Vector3(1.11,.57,5.31))
	view._update_shadows(true)
	for i in 45:view._update_shadows(false,null,1./60.)
	# The regular process loop is deliberately off. Update the RT lamp
	# packet and geometry after changing the weather, pose or furniture.
	if view.hardware.effect:view.hardware.update(view,1./60.)
	print(label," fixed ",view.fixed_shadows.entries.size()," live ",view.shadow_lights.size())
	if view.fixed_shadows.entries.is_empty() or view.shadow_lights.is_empty():failed=true
	if not output:return
	view.viewport_3d.size=SIZE
	view.viewport_3d.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	for i in 25:await RenderingServer.frame_post_draw
	var shadow:=view.fixed_shadows
	if shadow.layer:
		var texture:Texture2D=shadow.layer.material_override.get_shader_parameter("mask_atlas")
		print(label," mask ",hash(texture.get_image().get_data())," entries ",hash(shadow.entries.values()),
			" lamps ",hash(view.hardware.lamps)," geometry ",hash(preload("res://scripts/rt_scene.gd").new().build(view)) if view.hardware.effect else 0)
	var img:=view.viewport_3d.get_texture().get_image()
	if not img or img.get_size()!=SIZE or img.save_png(output.path_join(label+".png"))!=OK:failed=true

func run() -> void:
	var path:=OS.get_environment("RRO_HOUSING_TEST_ROOT")
	if path.is_empty():path="run/housing-test"
	if not path.is_absolute_path():path="res://../../"+path
	var data=JSON.parse_string(FileAccess.get_file_as_string(path.path_join("furnished.json")))
	if not data:
		push_error("Generate the housing fixtures first")
		quit(1)
		return
	Video.read_preferences(ConfigFile.new(),root)
	var rt:="--rt" in OS.get_cmdline_user_args()
	if rt and not Video.hardware_rt:
		push_error("Hardware ray tracing is unavailable")
		quit(1)
		return
	Video.preset("Ultra RT" if rt else "Ultra")
	Video.values.merge({"fps":60,"vsync":false,"scale":100,"frame_gen":false},true)
	Video.apply_quality(root)
	var table:={"id":"tea","definitionId":"coffee-table","x":3,"y":11,"rotation":90}
	data.home.layout.objects.append_array([
		table,{"id":"reading","definitionId":"armchair","x":3,"y":8,"rotation":0},
		{"id":"books","definitionId":"bookcase","x":0,"y":7,"rotation":0},
		{"id":"lamp","definitionId":"floor-lamp","x":0,"y":9,"rotation":0}])
	var draft:=Room.Draft.new()
	draft.setup(data)
	view=Room.new()
	view.live_address=true
	root.add_child(view)
	view.set_process(false)
	view.size=SIZE
	if "--approach" in OS.get_cmdline_user_args():
		# Compare the completed street handoff with a direct load at the
		# same server version, including a subsequent table edit.
		var door=load("res://scripts/home_threshold.gd").new()
		door.staged=view
		door.trip={"street":StreetProbe.new()}
		view.viewport_3d.render_target_update_mode=SubViewport.UPDATE_DISABLED
		view.viewport_3d.size=Vector2i(2,2)
		if view.has_method("start_approach"):view.call("setup",draft,true,true)
		else:view.setup(draft,true)
		while door.cursor>=0:
			door.build_more()
			await process_frame
		door.free()
		view.viewport_3d.size=SIZE
		view.viewport_3d.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	view.setup(draft)
	view.perspective(true)
	await process_frame
	await capture("home-noon","12:00")
	await capture("home-night","01:00")
	table.x+=1
	view.refresh()
	await capture("home-edit","01:00")
	view.queue_free()
	await process_frame
	quit(1 if failed else 0)

extends SceneTree
var room:=preload("res://scripts/restaurant_floor.gd").new()
var hud:=preload("res://scripts/floor_hud.gd").new()
var current_role_id:="manager"
func _initialize() -> void:
	run.call_deferred()
func show_guest_care() -> void:
	pass
func capture(label:String) -> void:
	for i in 6:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var dir:=ProjectSettings.globalize_path("res://../../run/models")
	assert(root.get_texture().get_image().save_png(dir.path_join(label+".png"))==OK)
func run() -> void:
	create_timer(17.).timeout.connect(quit.bind(1))
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])).active
	var panel:=Panel.new()
	root.add_child(panel)
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.local_id=data.presences[0].characterId
	room.set_snapshot(data)
	assert(room.toggle_iso())
	room.enable_visits(room.local_id)
	room.floor_hud=hud
	room.add_child(hud)
	hud.setup(self,room,panel)
	assert(not panel.visible)
	assert(hud.events.size()>=4)
	await capture("career-floor")
	var jobs:=hud.events.filter(func(e):return not e.jobs.is_empty())
	assert(not jobs.is_empty())
	hud._select(jobs[0])
	assert(is_instance_valid(hud.picker))
	hud._close_picker()
	hud.toggle_camera()
	var dest:Vector3=room.iso.map_size.x*.5*Vector3.RIGHT+room.iso.map_size.y*.5*Vector3.BACK
	var point:=Vector3(room.motion.position.x*.5,0,room.motion.position.y*.5)
	var offset:=dest-point
	room.look_yaw=atan2(-offset.x,-offset.z)
	assert(room.first_person)
	assert(not room.iso.actors[room.local_id].actor.visible)
	await capture("career-first-person")
	hud.toggle_camera()
	assert(room.iso.actors[room.local_id].actor.visible)
	assert(room.iso.lens.projection==Camera3D.PROJECTION_ORTHOGONAL)
	hud.toggle_tickets()
	assert(panel.visible)
	print("Verified floor HUD")
	quit()

extends SceneTree
## Run with node tools/three/profile-lamps.mjs [label].
const Video=preload("res://scripts/video_settings.gd")
const SAMPLES:=180
var room:=preload("res://scripts/iso_room.gd").new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	Video.values={"fps":0,"vsync":false,"mode":"Windowed","cel":1,"ink":1,"rim":1}
	Video.preset("High")
	Video.apply_quality(root)
	Engine.max_fps=0
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.set_process(false)
	room.update_snapshot(data)
	room.eye_level(true)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.fov=73.
	room.lens.near=.035
	room.lens.position=Vector3(6.48,1.31,2.15)
	room.lens.look_at(Vector3(1.41,.95,5.3))
	room.renderer.strokes.set_shader_parameter("key_direction",room.lens.basis.inverse()*room.sunlight.basis.z)
	for i in 120:room._process(.08)
	var view:SubViewport=room.viewport_3d
	print("GPU ",RenderingServer.get_video_adapter_name()," ",RenderingServer.get_current_rendering_method()," ",view.size," lamps ",room.overhead.size())
	for mode in 5:
		Video.values.lighting=[0,1,1,2,3][mode]
		Video.values.shadows=[0,0,1,2,3][mode]
		Video.apply_quality(root)
		# The replay freezes normal frame processing at this camera pose.
		room._check_frontage()
		for i in 45:await RenderingServer.frame_post_draw
		var times:Array[int]=[]
		var start:=Time.get_ticks_usec()
		for i in SAMPLES:
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			times.append(now-start)
			start=now
		times.sort()
		var ms:=times[SAMPLES/2]/1000.
		var label:String=["off","lights","balanced","high","ultra"][mode]
		print("%s median %.3f ms %.1f FPS p95 %.3f ms calls %d primitives %d"%[label,ms,1000./ms,times[floori(SAMPLES*.95)]/1000.,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		if view.get_texture().get_image().save_png(args[1].path_join(label+".png"))!=OK:
			quit(1)
			return
	# Camera motion should never switch the shadow owner or fade a table light.
	var owner:=room.shadow_owner
	if not owner or not owner.shadow_enabled:quit(1);return
	var maps:=0
	for light in room.overhead+room.weather.windows:
		if light.distance_fade_enabled:quit(1);return
		if light.shadow_enabled:maps+=1
	if maps<2 or maps>8:quit(1);return
	var energy:=owner.light_energy
	for level in [1,0,2]:
		data.shift.lightLevel=level
		room.lens.position.x+=1.
		room.lens.rotate_y(.54)
		room.update_snapshot(data)
		room._process(.08)
		if owner!=room.shadow_owner or owner.light_energy>=energy and level<2 or owner.light_energy<=energy and level==2:
			push_error("Fixture or brightness changed incorrectly")
			quit(1)
			return
		energy=owner.light_energy
	print("Stable anchor, ",maps," fixture shadows and room dimmer passed")
	room.queue_free()
	await process_frame
	quit()

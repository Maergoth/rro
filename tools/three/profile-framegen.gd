extends SceneTree
## Run the staged RTX build with disposable APPDATA, LOCALAPPDATA and HOME:
## --resolution 1440x810 --position 5000,5000 --audio-driver Dummy --disable-vsync
## --script <this script> -- <absolute path to profile-lamps/scene.json>
## frame_post_draw measures rendered frames. Driver-inserted frames do not
## produce extra callbacks, so this test cannot estimate displayed FPS.
const Video=preload("res://scripts/video_settings.gd")
const WARM_FRAMES:=120
const MEASURE_US:=1500000
var room:=preload("res://scripts/iso_room.gd").new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(14.0).timeout.connect(func():push_error("Frame generation test timeout");quit(1))
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not FileAccess.file_exists(args[0]):
		push_error("Pass a local restaurant snapshot after --")
		quit(1)
		return
	Video.read_preferences(ConfigFile.new(),root)
	if not Video.generation_available:
		push_error("DLSS frame generation unavailable")
		quit(1)
		return
	Video.preset("Ultra")
	Video.values.fps=0
	Video.values.vsync=false
	Video.values.dlss=2
	Video.values.frame_gen=false
	Video.apply_quality(root)
	# Windows may force an off-screen window into a smaller desktop.
	root.size=Vector2i(1440,810)
	root.position=Vector2i(5000,5000)
	await process_frame
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.set_process(false)
	room.update_snapshot(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	room.eye_level(true)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.fov=73.0
	room.lens.near=.035
	room.lens.position=Vector3(6.48,1.31,2.15)
	room.lens.look_at(Vector3(1.41,.95,5.3))
	var base:Transform3D=room.lens.transform
	room.refresh_quality()
	for i in 8:await RenderingServer.frame_post_draw
	var view:SubViewport=room.surface
	if view.size!=Vector2i(1440,810):
		push_error("Unexpected viewport size "+str(view.size))
		quit(1)
		return
	print("GPU ",RenderingServer.get_video_adapter_name()," / ",RenderingServer.get_current_rendering_method(),
		" window ",root.size," room ",view.size," scale ",view.scaling_3d_scale,
		" DLSS Quality ",view.get("scaling_3d_mode")==Video.dlss_mode," vsync ",DisplayServer.window_get_vsync_mode()," cap ",Engine.max_fps)
	for method in ClassDB.class_get_method_list("Streamline",true):
		print("Streamline API ",method.name)
	for enabled in [false,true,false]:
		Video.values.frame_gen=enabled
		room.refresh_quality()
		if view.call("get_frame_generation")!=enabled or view.get("scaling_3d_mode")!=Video.dlss_mode:
			push_error("Did not apply the requested mode")
			quit(1)
			return
		# A slow switch can use up a time-based warmup before one frame
		# finishes. Count frames first and report that stall separately.
		var transition:=Time.get_ticks_usec()
		var prev:=transition
		var warm_peak:=0
		for i in WARM_FRAMES:
			room.lens.transform=base.rotated_local(Vector3.UP,sin(float(i-WARM_FRAMES)/WARM_FRAMES*TAU)*.12)
			await RenderingServer.frame_post_draw
			var tick:=Time.get_ticks_usec()
			warm_peak=maxi(warm_peak,tick-prev)
			prev=tick
		var start:=prev
		var times:Array[int]=[]
		while prev-start<MEASURE_US:
			var angle:=sin(float(prev-start)/MEASURE_US*TAU)*.12
			room.lens.transform=base.rotated_local(Vector3.UP,angle)
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			times.append(now-prev)
			prev=now
		times.sort()
		if times.is_empty():
			push_error("No rendered frames")
			quit(1)
			return
		var median:=times[times.size()>>1]/1000.0
		var p95:=times[ceili(times.size()*.95)-1]/1000.0
		print("Warmup %.1f ms (peak %.1f ms). Steady peak %.1f ms, mean %.1f rendered FPS"%[
			(start-transition)/1000.0,warm_peak/1000.0,times.back()/1000.0,times.size()*1000000.0/(prev-start)])
		print("FG %s | %d frames | %.3f ms median (%.1f rendered FPS) | %.3f ms p95 | %.1f engine FPS | %d draw calls | %d primitives"%[
			enabled,times.size(),median,1000.0/median,p95,Engine.get_frames_per_second(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	room.queue_free()
	await process_frame
	quit()

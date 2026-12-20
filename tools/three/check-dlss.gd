extends SceneTree
## Use a disposable APPDATA directory. Test with --require-fsr, --require-dlss or --require-fg.
const Video=preload("res://scripts/video_settings.gd")
var errors:=0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool,message: String) -> void:
	if condition:return
	push_error(message)
	errors+=1

func run() -> void:
	var sample:=preload("res://scripts/frame_generation.gd").new()
	check(not sample.observe(16667,1) and not sample.observe(33334,0),"Resize should allow FG to recover")
	check(not sample.observe(2000000,1) and not sample.observe(2060000,1) and sample.observe(2120000,1),"Persistent swapchain loop should pause FG")
	check(sample.frames==1 and sample.resets==4,"Separate reset frame timing")
	create_timer(75).timeout.connect(func():push_error("Graphics timeout");quit(1))
	var args:=OS.get_cmdline_user_args()
	Video.read_preferences(ConfigFile.new(),root)
	check(Video.values.dlss==(2 if Video.dlss_mode>=0 else 0) and not Video.values.frame_gen,"First-run upscaling")
	var prior:=ConfigFile.new()
	prior.set_value("display","fsr",3)
	Video.read_preferences(prior,root)
	check(not Video.dlss_enabled() and Video.fsr_enabled()==Video.fsr_available,"Keep existing FSR")
	prior.set_value("display","fsr",0)
	prior.set_value("display","dlss",0)
	Video.read_preferences(prior,root)
	check(not Video.temporal(),"Keep explicit native resolution")
	Video.read_preferences(ConfigFile.new(),root)
	print(RenderingServer.get_current_rendering_method()," / ",RenderingServer.get_video_adapter_name()," / DLSS ",Video.dlss_mode," / FSR ",Video.fsr_available," / FG ",Video.generation_available)
	check(Video.dlss_mode>=0 or "--require-dlss" not in args,"DLSS unavailable")
	check(Video.fsr_available or "--require-fsr" not in args,"FSR unavailable")
	check(Video.generation_available or "--require-fg" not in args,"Frame generation unavailable")
	var panel=preload("res://scripts/graphics_panel.gd").new()
	check(panel.renderer_label("RTX")=="Vulkan + DLSS" and panel.renderer_label("Vulkan")=="Vulkan","Renderer labels")
	root.add_child(panel)
	panel.open(Video.fsr_available)
	if Video.dlss_enabled():
		panel.switch("Quality")
		check(panel.rows.scale.next.disabled and panel.rows.aa.prev.disabled,"DLSS should own render scale and AA")
		panel.switch("Display")
		for i in 2:panel.change("dlss",-1)
		check(not Video.temporal(),"Release native controls for endpoint tests")
	# Run these checks even under --headless, without creating a preview.
	panel.switch("Quality")
	for key in Video.QUALITY:
		var initial:int=Video.values[key]
		var choices:=Video.choices(key)
		for step in [-1,1]:
			for i in choices.size()+1:panel.change(key,step)
			var arrow:Button=panel.rows[key].prev if step<0 else panel.rows[key].next
			check(arrow.disabled and arrow.modulate.a<.5 and panel.next_value(key,step)==null,"Endpoint arrow "+key)
			check(Video.values[key]==(choices.front() if step<0 else choices.back()),"Quality wrapped "+key)
		for i in choices.size()-1-choices.find(initial):panel.change(key,-1)
		check(Video.values[key]==initial,"Could not step back from "+key)
	panel.switch("Display")
	if Video.renderers.size()>1:
		var active:=Video.current_renderer
		var direction:=1 if Video.renderers.front()==active else -1
		var restarts:Array[String]=[]
		panel.restart_requested.connect(func():restarts.append(Video.values.renderer))
		panel.change("renderer",direction)
		check(panel.done.text=="Apply" and panel.pending_renderer!=active and Video.values.renderer==active,"Renderer must wait for Apply")
		panel.done.pressed.emit()
		check(is_instance_valid(panel.restart_prompt) and panel.restart_later.has_focus(),"Missing restart choice")
		panel.close()
		check(panel.visible and not is_instance_valid(panel.restart_prompt) and Video.values.renderer==active,"Cancel restart")
		panel.done.pressed.emit()
		panel.restart_later.pressed.emit()
		var saved:=ConfigFile.new()
		check(not panel.visible and saved.load(Video.FILE)==OK and saved.get_value("display","renderer")==Video.values.renderer and active!=Video.values.renderer,"Renderer preference")
		panel.open(false)
		panel.change("renderer",-direction)
		panel.done.pressed.emit()
		check(not panel.visible and Video.values.renderer==active,"Restoring current renderer should not prompt")
		check(restarts.is_empty(),"Cancel, Later or restoring the current renderer requested a restart")
		panel.open(false)
		panel.change("renderer",direction)
		var chosen:String=panel.pending_renderer
		panel.done.pressed.emit()
		panel.restart_now.pressed.emit()
		check(restarts==[chosen] and saved.load(Video.FILE)==OK and saved.get_value("display","renderer")==chosen,"Restart now must save and signal once")
		check(Video.current_renderer==active,"Restart request must not change the running renderer")
		panel.close()
		panel.open(false)
		panel.change("renderer",-direction)
		panel.done.pressed.emit()
		panel.open(Video.fsr_available)
	elif DisplayServer.get_name()=="headless" and OS.get_environment("RRO_RENDERERS").contains(","):
		check(false,"Headless test expected multiple renderer options")
	for key in ["dlss","fsr","frame_gen"]:
		var supported:bool={"fsr":Video.fsr_available,"dlss":Video.dlss_mode>=0,"frame_gen":Video.generation_available}[key]
		check(panel.rows.has(key)==supported,"Incorrect availability "+key)
		if supported:check(panel.rows[key].wrap.visible and panel.rows[key].wrap.get_rect().end.y<=panel.hint.position.y,"Display layout "+key)
	if not Video.fsr_available:
		var unsupported:=ConfigFile.new()
		unsupported.set_value("display","renderer","RTX")
		unsupported.set_value("display","dlss",2)
		unsupported.set_value("display","frame_gen",true)
		unsupported.save(Video.FILE)
		Video.read_preferences(unsupported,root)
		Video.values.fps=120
		Video.save()
		unsupported.load(Video.FILE)
		check(unsupported.get_value("display","renderer")=="RTX" and unsupported.get_value("display","dlss")==2 and unsupported.get_value("display","frame_gen"),"Fallback erased NVIDIA settings")
		var prefs:=ConfigFile.new()
		for key in ["dlss","fsr"]:prefs.set_value("display",key,2)
		prefs.set_value("display","frame_gen",true)
		Video.read_preferences(prefs,root)
		check(not Video.temporal() and not Video.values.frame_gen,"Unsupported renderer activated temporal features")
		print("Graphics endpoint and renderer checks completed with ",errors," failures")
		quit(errors)
		return
	var room: SubViewport=panel.scene.scene.surface
	for key in ["fsr","dlss"]:
		if not panel.rows.has(key):continue
		var mode:=Video.dlss_mode if key=="dlss" else int(Viewport.SCALING_3D_MODE_FSR2)
		for i in [1,2,3,4,5,0]:
			if i==0:
				panel.change(key,1)
				check(Video.values[key]==5 and panel.rows[key].next.disabled,"Overshot "+key)
				for j in 5:panel.change(key,-1)
			else:panel.change(key,1)
			for frame in 16:await process_frame
			print(key," ",i," viewport ",room.size," / ",room.scaling_3d_mode," x ",room.scaling_3d_scale," / MSAA ",room.msaa_3d)
			check(Video.values[key]==i and room.scaling_3d_mode==(mode if i else 0) and is_equal_approx(room.scaling_3d_scale,Video.RATIOS[i]),"Incorrect mode switch")
			check(room.msaa_3d==(Viewport.MSAA_DISABLED if i else Viewport.MSAA_4X),"Incorrect MSAA state")
			if i==2:
				if key=="fsr":
					check(panel.rows.sharpness.wrap.visible and panel.rows.sharpness.wrap.get_rect().end.y<=panel.hint.position.y,"Sharpness layout")
					panel.change("sharpness",1)
					check(is_equal_approx(room.fsr_sharpness,.5),"FSR sharpening")
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("user://"+key+"-display.png")
	if Video.generation_available:
		panel.change("dlss",1)
		panel.change("dlss",1)
		panel.change("frame_gen",1)
		check(not room.call("get_frame_generation"),"Preview took over frame generation")
		for frame in 8:await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://rtx-display.png")
		# Use a full-size restaurant as the only motion source, as during a shift.
		panel.close()
		await process_frame
		var live=preload("res://scripts/iso_room.gd").new()
		live.playable=true
		root.add_child(live)
		live.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var example:=ProjectSettings.globalize_path("res://../../../run/models/profile-lamps/scene.json").simplify_path()
		live.update_snapshot(JSON.parse_string(FileAccess.get_file_as_string(example)))
		live.eye_level(true)
		live.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		live.lens.position=Vector3(6.48,1.31,2.15)
		live.lens.look_at(Vector3(1.41,.95,5.3))
		live.refresh_quality()
		check(live.surface.call("get_frame_generation"),"Missing live FG")
		for frame in 150:
			live.lens.rotate_y(.002)
			await RenderingServer.frame_post_draw
		print("Finished 150 live frames, switching off frame generation")
		root.get_texture().get_image().save_png("user://frame-generation.png")
		var cfg:=ConfigFile.new()
		check(cfg.load(Video.FILE)==OK,"No saved preferences")
		Video.read_preferences(cfg,root)
		check(Video.values.frame_gen and Video.values.dlss==2,"Lost FG preferences")
		panel.open(false)
		panel.change("fsr",1)
		for frame in 12:await process_frame
		check(not live.surface.call("get_frame_generation") and Video.fsr_enabled() and not Video.values.frame_gen and not Video.dlss_enabled(),"FSR must disable DLSS and frame generation")
		panel.restore()
		check(Video.values.dlss==2 and not Video.values.frame_gen and live.surface.msaa_3d==Viewport.MSAA_DISABLED,"Reset did not restore DLSS Quality")
	print("Renderer checks completed with ",errors," failures")
	quit(errors)

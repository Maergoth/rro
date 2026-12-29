extends SceneTree
## Each invocation starts a new engine with the same disposable preferences.
const Video=preload("res://scripts/video_settings.gd")
const PanelScript=preload("res://scripts/graphics_panel.gd")
var directory:=OS.get_environment("RRO_DLSS_ROOT").replace("\\","/")
var phase:=OS.get_environment("RRO_DLSS_STEP")

func isolate_window() -> bool:
	root.unfocusable=true
	root.gui_disable_input=true
	root.position=Vector2i(-25000,-25000)
	if root.unfocusable and root.position.x<-10000 and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:return true
	push_error("Cannot isolate test window")
	quit(1)
	return false

func _initialize() -> void:
	if not isolate_window():return
	if directory.is_empty() or phase not in ["save","restart"] or DisplayServer.get_name()=="headless" \
		or not ProjectSettings.globalize_path(Video.FILE).replace("\\","/").begins_with(directory+"/") \
		or not root.unfocusable or root.position.x>-10000 or RenderingServer.get_current_rendering_driver_name()!="vulkan":
		quit(1)
		return
	create_timer(15.).timeout.connect(quit.bind(1))
	run.call_deferred()

func run() -> void:
	var initial:=ConfigFile.new()
	assert(root.size==Vector2i(1920,1080) and root.mode==Window.MODE_WINDOWED)
	if phase=="restart":
		if initial.load(Video.FILE)!=OK or initial.get_value("display","mode")!="Windowed" or initial.get_value("display","window_size")!=root.size or root.size not in Video.sizes(root):
			quit(1)
			return
		assert(initial.get_value("display","dlss")==2 and initial.get_value("display","fps")==30)
	elif FileAccess.file_exists(Video.FILE):
		quit(1)
		return
	Video.load_display(root)
	if not isolate_window():return
	assert(Video.dlss_mode>=0 and Video.dlss_enabled() and Video.values.dlss==2)
	var room=preload("res://scripts/iso_room.gd").new()
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.update_snapshot(JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RRO_DLSS_SCENE"))))
	room.eye_level(true)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.position=Vector3(6.48,1.31,2.15)
	room.lens.look_at(Vector3(1.41,.95,5.3))
	room.refresh_quality()
	var panel:=PanelScript.new()
	root.add_child(panel)
	# Select Display directly, skipping the menu's keyboard focus request.
	panel.show()
	panel.shade.hide()
	panel.switch("Display")
	if phase=="save":
		# Default is Quality. Leave it, confirm Balanced was written,
		# then select Quality again with a non-default frame cap.
		panel.rows.dlss.next.pressed.emit()
		var changed:=ConfigFile.new()
		assert(changed.load(Video.FILE)==OK and changed.get_value("display","dlss")==3)
		panel.rows.fps.next.pressed.emit()
		panel.rows.dlss.prev.pressed.emit()
	if not isolate_window():return
	for i in 24:
		await RenderingServer.frame_post_draw
		if not root.unfocusable or root.position.x>-10000 or Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
			push_error("Lost isolation at frame %d, no focus %s, position %s, input %d"%[i,root.unfocusable,root.position,Input.mouse_mode])
			quit(1)
			return
	var prefs:=ConfigFile.new()
	assert(prefs.load(Video.FILE)==OK and prefs.get_value("display","dlss")==2 and prefs.get_value("display","fps")==30)
	assert(Video.values.fps==30 and Engine.max_fps==30 and not Video.values.frame_gen and not Video.fsr_enabled())
	var view:SubViewport=room.surface
	assert(view.size==root.size and int(view.scaling_3d_mode)==Video.dlss_mode)
	assert(is_equal_approx(view.scaling_3d_scale,2./3.) and view.msaa_3d==Viewport.MSAA_DISABLED)
	panel.refresh_sampling()
	assert(panel.sampling.visible and "DLSS Quality" in panel.sampling.text and "1280 × 720" in panel.sampling.text)
	assert(root.unfocusable and root.position.x<-10000 and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED)
	assert(root.get_texture().get_image().save_png(directory.path_join(phase+".png"))==OK)
	print("DLSS ",phase," passed (PID ",OS.get_process_id(),") ",panel.sampling.text)
	quit()

extends SceneTree
## Use an isolated APPDATA so this check never changes a player's settings.
const Video=preload("res://scripts/video_settings.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(50).timeout.connect(func():push_error("Graphics timeout");quit(1))
	Video.read_preferences(ConfigFile.new(),root)
	print("Rendering ",RenderingServer.get_current_rendering_method()," / ",RenderingServer.get_video_adapter_name()," / DLSS mode ",Video.dlss_mode)
	var panel=preload("res://scripts/graphics_panel.gd").new()
	root.add_child(panel)
	panel.open(Video.dlss_mode>=0)
	panel.switch("Quality")
	if Video.dlss_mode<0:
		var prefs:=ConfigFile.new()
		prefs.set_value("display","dlss",2)
		Video.read_preferences(prefs,root)
		if Video.dlss_enabled() or panel.rows.has("dlss") or "--require-dlss" in OS.get_cmdline_user_args():
			push_error("Wrong capability for this renderer")
			quit(1)
			return
		print("Unsupported renderer kept native settings")
		quit()
		return
	panel.scene.toggle_camera()
	var room: SubViewport=panel.scene.scene.surface
	for i in [1,2,3,4,0]:
		panel.change("dlss",1)
		for frame in 12:await process_frame
		if i==2:await create_timer(2.5).timeout
		print("Setting ",i," viewport ",room.size," / ",room.scaling_3d_mode," x ",room.scaling_3d_scale," / MSAA ",room.msaa_3d)
		if Video.values.dlss!=i or room.scaling_3d_mode!=(Video.dlss_mode if i else 0) or not is_equal_approx(room.scaling_3d_scale,Video.DLSS_SCALE[i]):
			push_error("Incorrect mode switch")
			quit(1)
			return
		if i and room.msaa_3d!=Viewport.MSAA_DISABLED or not i and room.msaa_3d!=Viewport.MSAA_4X:
			push_error("Incorrect MSAA state")
			quit(1)
			return
		if i==2 or i==0:
			var name_key:="dlss-quality" if i else "native-rtx"
			root.get_texture().get_image().save_png("user://"+name_key+".png")
	print("DLSS and native room switching passed")
	quit()

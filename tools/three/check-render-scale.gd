extends SceneTree
## Run Godot with --path apps/client-godot --resolution 3840x2160
## and --script <absolute path to this file>. Does not load or save a career.
const Video = preload("res://scripts/video_settings.gd")
const UI = preload("res://scripts/atlas_ui.gd")
var failures := 0
var clicks := 0

func _initialize() -> void:
	run.call_deferred()

func check(valid: bool, message: String) -> void:
	if valid:return
	failures += 1
	push_error(message)

func check_view(frame: Control, view: SubViewport) -> void:
	var physical: Vector2 = frame.size * root.get_final_transform().get_scale()
	var target := Vector2i((physical * Video.render_scale()).round())
	check(view.size == target, "%s expected %s pixels, got %s" % [frame.name, target, view.size])
	check(view.msaa_3d == Video.antialiasing(), "%s did not apply MSAA" % frame.name)

func check_preferences() -> void:
	# Exercise both old display formats in memory. Never change desktop mode.
	var prefs := ConfigFile.new()
	prefs.set_value("display","fullscreen",true)
	Video.read_preferences(prefs,root)
	check(Video.values.mode == "Windowed fullscreen", "Lost fullscreen preference")
	prefs.set_value("display","mode","Borderless")
	prefs.set_value("display","fullscreen",false)
	prefs.set_value("display","ink",3)
	prefs.set_value("display","cel",0)
	prefs.set_value("display","rim",2)
	Video.read_preferences(prefs,root)
	check(Video.values.mode == "Windowed fullscreen", "Lost borderless preference")
	check(Video.current_preset() == "High", "Appearance selected a custom quality level")
	for preset in Video.available_presets():
		Video.preset(preset)
		check(Video.current_preset() == preset, "Preset mismatch")
		check(Video.values.ink==3 and not Video.values.has("cel") and Video.values.rim==2, "Preset changed appearance")
		check(Video.values.mode=="Windowed fullscreen", "Preset changed window mode")
	Video.reset_appearance()
	check(Video.current_preset() == Video.available_presets().back(), "Resetting appearance changed quality")

func run() -> void:
	check_preferences()
	Video.read_preferences(ConfigFile.new(),root)
	Video.values.vsync = false
	Video.apply_quality(root)
	var main := Control.new()
	root.add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var canvas := preload("res://scripts/studio_canvas.gd").new()
	main.add_child(canvas)
	var studio := SubViewport.new()
	studio.own_world_3d = true
	canvas.mount(studio)
	var layer := CanvasLayer.new()
	studio.add_child(layer)
	var ui := Control.new()
	layer.add_child(ui)
	ui.size = main.size
	UI.button(ui, Rect2(910,500,500,100), "Check", func():clicks += 1)
	var tile := preload("res://scripts/creator_tile.gd").new()
	UI.place(ui, tile, Rect2(910,200,180,219))
	tile.setup(preload("res://runtime3d/appearance.gd").account({}), "broad")
	var face := preload("res://scripts/career_portrait.gd").new()
	UI.place(main, face, Rect2(100,50,422,600))
	face.setup({})
	var globe := preload("res://scripts/world_globe.gd").new()
	UI.place(main, globe, Rect2(600,75,200,200))
	var room := preload("res://scripts/iso_room.gd").new()
	UI.place(main, room, Rect2(500,565,320,240))
	room.map_size = Vector2(10,8)
	room.refresh_camera()
	# Wait for the tile's skeleton to settle and stop drawing. A subsequent
	# resize must redraw the pose in the newly allocated render target.
	for i in 6:await process_frame
	for preset in ["High","Performance","Ultra","Balanced","High"]:
		Video.preset(preset)
		Video.apply_quality(root)
		for i in 4:await process_frame
		check_view(main, studio)
		check_view(tile, tile.surface)
		check_view(face, face.surface)
		check_view(globe, globe.viewport_3d)
		check_view(room, room.viewport_3d)
		check(studio.get_visible_rect().size.is_equal_approx(main.size), "Logical layout changed")
		# Tap near the leading edge so a scaled hit box cannot silently pass.
		var before := clicks
		for down in [true,false]:
			var event := InputEventMouseButton.new()
			event.pressed = down
			event.position = root.get_final_transform() * Vector2(918,555)
			event.button_index = MOUSE_BUTTON_LEFT
			root.push_input(event)
			await process_frame
		check(clicks == before + 1, "Studio click missed at " + preset)
		for point in [Vector3.ZERO, Vector3(2,0,-1), Vector3(-3,0,2)]:
			var pixel := room.project_to_floor(point)
			check(room.on_floor(pixel).distance_to(point) < .002, "Floor projection drifted at " + preset)
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			for view in [tile.surface, face.surface, globe.viewport_3d]:
				check(view.get_texture().get_image().get_used_rect().has_area(), "Blank preview at " + preset)
		print(preset, " studio ", studio.size, " tile ", tile.surface.size, " room ", room.viewport_3d.size)
	print("Render checks finished with ", failures, " failures")
	quit(1 if failures else 0)

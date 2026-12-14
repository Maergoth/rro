extends SceneTree
## Run through career.mjs --test --render --graphics with a disposable settings directory.
const Video = preload("res://scripts/video_settings.gd")
var game
var target: Viewport
var folder := ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
func _initialize() -> void:
	run.call_deferred()

func shot(name_key: String) -> void:
	for n in 8:await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = target.get_texture().get_image()
	print(name_key," ",image.get_size())
	if image.save_png(folder.path_join("career-"+name_key+".png")) != OK:quit(1)

func pixels(panel) -> String:
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = panel.scene.scene.viewport_3d.get_texture().get_image()
	return Marshalls.raw_to_base64(img.get_data()).sha256_text()

func visible_change(a: Image,b: Image) -> bool:
	# Identical frames can still differ by one code value at a few pixels.
	if a.get_size()!=b.get_size():return false
	var changed := 0
	var samples := 0
	for y in range(0,a.get_height(),4):
		for x in range(0,a.get_width(),4):
			var d := a.get_pixel(x,y)-b.get_pixel(x,y)
			if maxf(absf(d.r),maxf(absf(d.g),absf(d.b))) > .007:changed+=1
			samples+=1
	print("Surface change visible at ",changed," of ",samples," samples")
	return changed > samples*.001

func check_surfaces(panel) -> bool:
	var preview = panel.scene
	if not preview.camera_button.visible:return false
	var end_y: float = panel.presets.High.get_rect().end.y
	for key in Video.QUALITY:
		var row = panel.rows[key]
		if not row.wrap.visible or row.wrap.position.y < end_y:return false
		end_y = row.wrap.get_rect().end.y
	if end_y>panel.hint.position.y:return false
	preview.set_process(false)
	preview.camera_button.pressed.emit()
	if preview.scene.lens.projection!=Camera3D.PROJECTION_PERSPECTIVE:return false
	var previous: Image
	var changes := 0
	for i in 4:
		panel.change("surfaces",1)
		var step: int = Video.values.surfaces
		if step!=i or Video.current_preset()!=("Ultra" if i==3 else "Custom"):return false
		await shot("surfaces-"+str(i))
		var current: Image = preview.scene.viewport_3d.get_texture().get_image()
		if previous and visible_change(previous,current):changes+=1
		previous = current
	for i in preview.VIEWS.size():
		preview.arrows[1].pressed.emit()
		if preview.viewpoint!=(i+1)%preview.VIEWS.size():return false
		if preview.viewpoint:await shot("inspection-"+str(preview.viewpoint))
	if "--review" in OS.get_cmdline_user_args():
		# Compare the very same scene and lighting at the employee camera height.
		var room=preview.scene
		var camera:Camera3D=room.lens
		camera.fov=73.
		camera.position=Vector3(1.91,1.31,3.03)
		camera.look_at(Vector3(1.27,.81,1.96))
		room.renderer.strokes.set_shader_parameter("key_direction",camera.basis.inverse()*room.sunlight.basis.z)
		for level in [0,3]:
			Video.values.surfaces=level
			Video.apply_quality(root)
			room.viewport_3d.size=Vector2i(1440,900)
			for f in 6:await process_frame
			await RenderingServer.frame_post_draw
			var img:Image=room.viewport_3d.get_texture().get_image()
			if img.save_png(folder.path_join("first-person-"+str(level)+".png"))!=OK:return false
		preview.inspect_surface()
		room.refresh_quality()
	panel.tabs.Appearance.pressed.emit()
	preview.set_process(true)
	if preview.camera_button.visible or preview.scene.lens.projection!=Camera3D.PROJECTION_ORTHOGONAL:return false
	if changes!=3:
		push_error("Expected four distinct surface renders at the same camera")
		return false
	print("Surface detail, first-person inspection, camera restore and quality layout passed")
	return true

func run() -> void:
	target = root
	create_timer(70).timeout.connect(func():push_error("Graphics timeout");quit(1))
	# Check pre-surface-detail display profiles without touching a save file.
	for key in Video.PRESETS:
		var legacy := ConfigFile.new()
		for i in Video.QUALITY.size():
			if Video.QUALITY[i]!="surfaces":legacy.set_value("display",Video.QUALITY[i],Video.PRESETS[key][i])
		Video.read_preferences(legacy,root)
		if Video.current_preset()!=key:quit(1);return
	var custom := ConfigFile.new()
	custom.set_value("display","scale",125)
	Video.read_preferences(custom,root)
	if Video.values.surfaces!=0 or Video.current_preset()!="Custom":quit(1);return
	custom.set_value("display","surfaces",1)
	Video.read_preferences(custom,root)
	if Video.values.surfaces!=1 or Video.values.scale!=125:quit(1);return
	# Standalone preview test. Use -- --preview-only with APPDATA set to a
	# disposable directory inside run/. No server or character is required.
	if "--preview-only" in OS.get_cmdline_user_args():
		if not OS.get_user_data_dir().replace("\\","/").begins_with(folder.get_base_dir()+"/"):
			push_error("Use a disposable APPDATA directory in run/")
			quit(1)
			return
		# Windows may clamp offscreen windows to a smaller virtual display.
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		var frame := SubViewportContainer.new()
		root.add_child(frame)
		var screen := SubViewport.new()
		screen.gui_disable_input=true
		screen.size = Vector2i(1280,720)
		screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		frame.add_child(screen)
		target = screen
		Video.read_preferences(ConfigFile.new(),root)
		Video.apply_quality(root)
		var options = preload("res://scripts/graphics_panel.gd").new()
		screen.add_child(options)
		options.open()
		options.tabs.Quality.pressed.emit()
		options.presets.Ultra.pressed.emit()
		await shot("quality-layout")
		var passed := await check_surfaces(options)
		var saved := ConfigFile.new()
		if saved.load(Video.FILE)!=OK:quit(1);return
		Video.preset("Performance")
		Video.read_preferences(saved,root)
		passed = passed and Video.current_preset()=="Ultra"
		frame.free()
		quit(0 if passed else 1)
		return
	game = load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title = game.title_screen
	title.options.pressed.emit()
	var panel = title.settings
	await shot("display")
	var sound=game.sound
	if sound.library.size()!=sound.MUSIC.size()+sound.EFFECTS.size() or sound.library.has("step") or sound.current!="awning" or not sound.decks[sound.active].playing:
		push_error("The audio library and title music must load on launch")
		quit(1)
		return
	panel.audio_button.pressed.emit()
	await shot("sound")
	panel.mixer.rows.music.value=36
	panel.mixer.rows.effects.value=64
	panel.mixer.mute.pressed.emit()
	sound.settings.music=0
	sound.load_settings()
	if not sound.settings.muted or sound.settings.music!=36 or sound.settings.effects!=64:quit(1);return
	panel.mixer.mute.pressed.emit()
	panel.mixer.done.pressed.emit()
	if is_instance_valid(panel.mixer) or not panel.visible:quit(1);return
	print("Audio library, playback, mixer, mute and persistence passed")
	if panel.tabs.keys() != ["Display","Quality","Appearance"] or panel.presets.High.visible:
		push_error("Unexpected graphics tabs or presets on Display")
		quit(1)
		return
	panel.tabs.Quality.pressed.emit()
	if not panel.presets.High.visible or panel.rows.ao.wrap.get_rect().end.y > panel.hint.position.y:
		push_error("Quality controls overlap or are hidden")
		quit(1)
		return
	for name_key in ["Performance","Balanced","High","Ultra"]:
		panel.presets[name_key].pressed.emit()
		if Video.current_preset()!=name_key or Video.values.surfaces!=panel.PRESETS.find(name_key):quit(1);return
		await shot("lighting-"+name_key)
	if not await check_surfaces(panel):quit(1);return
	panel.rows.ink.choices[2].pressed.emit()
	if Video.current_preset()!="Ultra" or Video.values.ink!=2 or panel.presets.Ultra.visible:
		push_error("A style change affected the quality preset")
		quit(1)
		return
	await shot("cel")
	panel.tabs.Quality.pressed.emit()
	panel.rows.aa.prev.pressed.emit()
	if Video.current_preset()!="Custom":quit(1);return
	panel.reset.pressed.emit()
	if Video.current_preset()!="High" or Video.values.ink!=2:quit(1);return
	panel.tabs.Appearance.pressed.emit()
	panel.reset.pressed.emit()
	if Video.current_preset()!="High" or Video.values.ink!=1:quit(1);return
	# Hold the pose still and verify individual switches affect actual pixels.
	if root.size.x<=1920:
		panel.scene.set_process(false)
		for key in ["rim","cel","ink","sun","lamps","rays","ao","aa","scale"]:
			panel.switch("Appearance" if key in Video.APPEARANCE else "Quality")
			var before: String = await pixels(panel)
			panel.change(key,1)
			var after: String = await pixels(panel)
			if before==after:
				push_error("No visual change for "+key)
				quit(1)
				return
			panel.change(key,-1)
		print("All nine quality and appearance controls changed the rendered scene.")
	title.back.pressed.emit()
	title.play.pressed.emit()
	while not is_instance_valid(game.current_editor):await process_frame
	var editor = game.current_editor
	var studio: SubViewport = editor.get_viewport()
	await shot("creator-hd")
	if studio.size!=root.size:
		push_error("Expected native resolution, got "+str(studio.size)+" at "+str(root.size))
		quit(1)
		return
	editor.guide.graphics_requested.emit()
	game.video_panel.tabs.Quality.pressed.emit()
	game.video_panel.presets.Ultra.pressed.emit()
	await shot("creator-settings")
	if studio.size!=Vector2i(Vector2(root.size)*1.5):quit(1);return
	game.video_panel.done.pressed.emit()
	await shot("creator-ultra")
	var tile: Button = editor.guide.choices[1]
	var center: Vector2 = root.get_final_transform() * tile.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = center
	root.push_input(move)
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = center
		click.pressed = down
		click.button_index = MOUSE_BUTTON_LEFT
		root.push_input(click)
		await process_frame
	if not editor.look.broad:
		push_error("Creator hit test failed at "+str(center))
		quit(1)
		return
	# Save a non-default look, clear the in-memory values and reload.
	editor.guide.graphics_requested.emit()
	game.video_panel.tabs.Appearance.pressed.emit()
	game.video_panel.rows.cel.choices[2].pressed.emit()
	game.video_panel.done.pressed.emit()
	Video.preset("Performance")
	Video.reset_appearance()
	Video.load_display(root)
	if Video.current_preset()!="Ultra" or Video.values.cel!=2:quit(1);return
	# A changed appearance must survive Cancel, then allow an explicit exit
	# without committing the draft or navigating through all earlier steps.
	var guide = editor.guide
	guide.forward()
	await process_frame
	if guide.step!=guide.TONE or not guide.back_to_title.is_visible_in_tree():quit(1);return
	guide.back_to_title.pressed.emit()
	await process_frame
	if not guide.leave_dialog.visible:quit(1);return
	guide.leave_dialog.get_cancel_button().pressed.emit()
	await process_frame
	if guide.leave_dialog.visible or not editor.look.broad:quit(1);return
	guide.back_to_title.pressed.emit()
	await process_frame
	guide.leave_dialog.get_ok_button().pressed.emit()
	await process_frame
	if not is_instance_valid(game.title_screen) or is_instance_valid(game.current_editor):quit(1);return
	game.title_screen.play.pressed.emit()
	while not is_instance_valid(game.current_editor):await process_frame
	if game.current_editor.look.broad:quit(1);return
	game.current_editor.guide.back_to_title.pressed.emit()
	await process_frame
	if not is_instance_valid(game.title_screen):quit(1);return
	print("Back to title preserves saved choices and protects unfinished appearances")
	print("Graphics presets, save, live preview and scaled creator input passed")
	game.free()
	await create_timer(.2).timeout
	quit(0)

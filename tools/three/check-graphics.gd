extends SceneTree
## Run through career.mjs --test --render --graphics with a disposable settings directory.
const Video = preload("res://scripts/video_settings.gd")
var game
var folder := ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
func _initialize() -> void:
	run.call_deferred()

func shot(name_key: String) -> void:
	for n in 8:await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	print(name_key," ",image.get_size())
	if image.save_png(folder.path_join("career-"+name_key+".png")) != OK:quit(1)

func pixels(panel) -> String:
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = panel.scene.scene.viewport_3d.get_texture().get_image()
	return Marshalls.raw_to_base64(img.get_data()).sha256_text()

func run() -> void:
	create_timer(70).timeout.connect(func():push_error("Graphics timeout");quit(1))
	game = load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title = game.title_screen
	title.options.pressed.emit()
	var panel = title.settings
	await shot("display")
	var sound=game.sound
	if sound.library.size()!=25 or sound.current!="awning" or not sound.decks[sound.active].playing:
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
		if Video.current_preset()!=name_key:quit(1);return
		await shot("lighting-"+name_key)
	panel.tabs.Appearance.pressed.emit()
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

extends SceneTree
## Render the real startup scene and close it like a player would.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:
		quit(1)
		return
	for frame in 20:await process_frame
	await RenderingServer.frame_post_draw
	if not is_instance_valid(current_scene) or not is_instance_valid(current_scene.title_screen):
		quit(1)
		return
	if OS.get_environment("RRO_TEST_SWITCH")=="1" and RenderingServer.get_current_rendering_method()=="forward_plus":
		var display=current_scene.title_screen.settings
		display.open(false)
		display.change("renderer",-1)
		display.apply_and_close()
		if display.pending_renderer!="OpenGL" or not is_instance_valid(display.restart_prompt):
			quit(1)
			return
		display.restart_now.pressed.emit()
	else:root.close_requested.emit()

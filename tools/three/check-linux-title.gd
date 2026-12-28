extends SceneTree
## Render the real startup scene and close it like a player would.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="vulkan":
		push_error("Linux play requires Vulkan Forward+")
		quit(1)
		return
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:
		quit(1)
		return
	for frame in 20:await process_frame
	await RenderingServer.frame_post_draw
	if not is_instance_valid(current_scene) or not is_instance_valid(current_scene.title_screen):
		quit(1)
		return
	var display=current_scene.title_screen.settings
	display.open(false)
	if display.rows.has("renderer"):
		push_error("Unexpected renderer picker")
		quit(1)
		return
	print("Verified Vulkan Forward+ title and display settings")
	root.close_requested.emit()

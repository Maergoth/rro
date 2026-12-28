extends "res://scripts/preview_surface.gd"
## The street and interior cameras swap roles while sharing the same 3D
## world. Only the foreground camera can present motion to Streamline.

func mount(view:SubViewport) -> void:
	super.mount(view)
	visibility_changed.connect(_camera_visibility)

func player_camera() -> bool:
	return true

func camera_active() -> bool:
	return player_camera() and is_visible_in_tree() and process_mode!=PROCESS_MODE_DISABLED \
		and surface and surface.render_target_update_mode!=SubViewport.UPDATE_DISABLED

func _camera_visibility() -> void:
	refresh_quality()

func refresh_quality() -> void:
	if not surface:return
	# A cached interior or exterior can remain in scaled_views while another
	# camera draws its meshes. Never wake its target on a resize or preset change.
	if not is_visible_in_tree() or process_mode==PROCESS_MODE_DISABLED or surface.render_target_update_mode==SubViewport.UPDATE_DISABLED:
		Video.release_generation(surface)
		return
	super.refresh_quality()

func configure_sampling() -> void:
	if Video.fsr_available:Video.configure_room(surface,camera_active())
	else:super.configure_sampling()

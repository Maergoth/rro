extends SubViewportContainer
## The creator and supplier own interactive 2D controls inside their 3D view.
## Keep the layout and pointer coordinates in logical units even at 4K.
const Surface = preload("res://scripts/preview_surface.gd")
var studio: SubViewport

func mount(view: SubViewport) -> void:
	studio = view
	stretch = true
	texture_filter = TEXTURE_FILTER_LINEAR
	view.size_2d_override_stretch = true
	add_child(view)
	add_to_group("scaled_views")
	get_parent_control().resized.connect(refresh_quality)
	get_window().size_changed.connect(refresh_quality)
	refresh_quality()

func refresh_quality() -> void:
	var frame := get_parent_control()
	if not is_inside_tree() or frame.size.x < 1 or frame.size.y < 1: return
	var target := Surface.pixels(frame)
	scale = frame.size / Vector2(target)
	studio.msaa_3d = Surface.Video.antialiasing()
	studio.size_2d_override = Vector2i(frame.size.round())
	size = Vector2(target)

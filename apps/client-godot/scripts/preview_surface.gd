extends TextureRect
## Render the model at the size of its on-screen rectangle. Keeping the texture
## independent of layout prevents a high-res preview from enlarging its card.
const Video = preload("res://scripts/video_settings.gd")
var surface: SubViewport

static func pixels(frame: Control) -> Vector2i:
	# Includes the window's content stretch and any ancestor viewport. In
	# particular, creator tiles are nested inside the scaled studio canvas.
	var to_screen := frame.get_viewport().get_screen_transform() * frame.get_global_transform_with_canvas()
	var target := frame.size * to_screen.get_scale().abs() * Video.render_scale()
	# Bound MSAA memory on very large and multi-monitor desktops. The full
	# 150% preset fits at 4K. Reduce both axes equally on larger displays.
	var budget := minf(1.0, sqrt(20000000.0 / maxf(1.0, target.x * target.y)))
	budget = minf(budget, 8192.0 / maxf(1.0, maxf(target.x, target.y)))
	return Vector2i((target * budget).round()).max(Vector2i(2, 2))

func mount(view: SubViewport) -> void:
	surface = view
	mouse_filter = MOUSE_FILTER_IGNORE
	expand_mode = EXPAND_IGNORE_SIZE
	texture_filter = TEXTURE_FILTER_LINEAR
	view.gui_disable_input = true
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(view)
	texture = view.get_texture()
	add_to_group("scaled_views")
	resized.connect(refresh_quality)
	get_window().size_changed.connect(refresh_quality)
	refresh_quality()

func configure_sampling() -> void:
	surface.msaa_3d = Video.antialiasing()

func refresh_quality() -> void:
	if not is_inside_tree() or size.x < 1 or size.y < 1: return
	surface.size = pixels(self)
	configure_sampling()
	# Static tiles normally stop drawing after the first pose. Redraw once
	# when their backing texture was reallocated.
	if surface.render_target_update_mode in [SubViewport.UPDATE_DISABLED, SubViewport.UPDATE_ONCE]:
		surface.render_target_update_mode = SubViewport.UPDATE_ONCE

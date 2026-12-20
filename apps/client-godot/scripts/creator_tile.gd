extends "res://scripts/preview_surface.gd"
## Render this option in the player's own colors without running an idle loop.

func when_visible(gallery:ScrollContainer,data:Dictionary,kind:String) -> void:
	set_process(false)
	mouse_filter=MOUSE_FILTER_IGNORE
	var reveal:=func(_offset:=0.):
		if is_instance_valid(surface) or not is_visible_in_tree():return
		if gallery.get_global_rect().intersects(get_global_rect()):setup(data,kind)
	gallery.get_v_scroll_bar().value_changed.connect(reveal)
	reveal.call_deferred()

func setup(data: Dictionary, kind: String) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	mount(view)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var aspect := size.x / maxf(1.0, size.y)
	var center := 1.646
	var yaw := .15
	camera.size = maxf(.542, .411 / aspect)
	match kind:
		"legs":
			camera.size = 1.02
			center = .52
			yaw = .26
		"shoes":
			camera.size = .315
			center = .13
			yaw = .64
		"top","apron":
			camera.size = 1.05
			center = 1.0
			yaw = .28
		"broad":
			camera.size = maxf(1.04, .83 / aspect)
			center = 1.96 - camera.size * .5
			yaw = .06
		"hair":
			camera.size = maxf(.57, .448 / aspect)
			if data.hair >= 21:
				center = 1.71
				camera.size = maxf(.66, .55 / aspect)
			yaw = .48
		"beard":
			camera.size = maxf(.418, .335 / aspect)
			center = 1.611
			yaw = .30
	camera.rotation.x = -.04
	camera.position = Vector3.UP * center + camera.basis.z * 5.0
	view.add_child(camera)

	var renderer = load("res://runtime3d/look_render.gd").new()
	view.add_child(renderer)
	renderer.shaders()
	renderer.strokes.set_shader_parameter("enabled", true)
	var actor = load("res://runtime3d/wardrobe.gd").new()
	renderer.add_child(actor)
	actor.setup(renderer.load_art)
	# Preserve the face, hair, accessories and shirt. Skip modules below the crop.
	var ids: PackedStringArray = actor.outfit(data)
	for part in ["derby", "trainers", "slacks", "chinos", "waist", "tray", "towel", "slacks_upper", "slacks_belt", "chinos_upper", "chinos_belt"]:
		if kind in ["top","apron","legs","shoes"]:continue
		var index := ids.find(part)
		if index >= 0:ids.remove_at(index)
	actor.equip(ids)
	actor.style(data)
	actor.rotation.y = yaw
	actor.pose(0, 0.0)
	# On the first page the enclosing viewport is still sizing its canvas.
	# Give the skeleton its first update before freezing this render.
	set_process(true)

var frames := 0
func _process(_delta: float) -> void:
	frames += 1
	if frames >= 3:
		surface.render_target_update_mode = SubViewport.UPDATE_ONCE
		set_process(false)

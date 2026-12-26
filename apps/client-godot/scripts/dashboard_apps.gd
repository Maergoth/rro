extends "res://scripts/held_order_device.gd"
## Touches use the same camera ray and glass plane as the handheld phone.
## The enlarged app replaces the small live GPS texture on the actual dash.
var nav
var return_pose:Transform3D
var start_pose:Transform3D
var old_near:float
var elapsed:=0.
var street
var ink:StandardMaterial3D

func present(view,screen,content:Control) -> void:
	street=view
	nav=screen
	camera=view.lens
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	binding=Node3D.new()
	nav.display.add_child(binding)
	dimensions=nav.PANEL
	pixels=Vector2(1440,810)
	_mount_surface()
	surface.size=Vector2i(pixels)
	surface.add_child(content)
	content.size=pixels
	ink=StandardMaterial3D.new()
	ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_texture=surface.get_texture()
	ink.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	nav.editing=true
	if nav.reverse_label:nav.reverse_label.hide()
	nav.display.material_override=ink
	old_near=camera.near
	camera.near=.018
	return_pose=camera.global_transform
	start_pose=binding.global_transform.orthonormalized().affine_inverse()*return_pose
	# Passengers keep moving with the driver. Fit the lens after the
	# cockpit and vehicle have advanced for this frame.
	process_priority=10
	refresh()

func _process(dt:float) -> void:
	if not is_instance_valid(binding) or not is_instance_valid(camera) or not is_instance_valid(nav):
		if is_instance_valid(street):street.hud.close_map()
		return
	elapsed+=dt
	_frame()
	if redraw_frames>0:
		redraw_frames-=1
		surface.render_target_update_mode=SubViewport.UPDATE_ONCE

func _frame() -> void:
	if size.x<1. or size.y<1.:return
	var pose:=binding.global_transform.orthonormalized()
	var span:=dimensions*binding.global_basis.get_scale().x
	var fit:=maxf(span.y,span.x*size.y/size.x)/(.89*2.*tan(deg_to_rad(camera.fov)*.5))
	var target:=Transform3D(Basis.IDENTITY,Vector3.BACK*fit)
	lift=smoothstep(0.,.28,elapsed)
	camera.global_transform=pose*start_pose.interpolate_with(target,lift)

func release_screen() -> void:
	if not is_instance_valid(nav) or not nav.editing:return
	nav.editing=false
	nav.display.material_override=null
	nav.next_ms=0
	nav.location=Vector2.INF
	if is_instance_valid(camera):
		camera.near=old_near
		camera.global_transform=binding.global_transform.orthonormalized()*start_pose if is_instance_valid(binding) else return_pose
	set_process(false)

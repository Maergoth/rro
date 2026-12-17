extends SceneTree
## Render the shared cabinet models for the purchase screen.
const Room=preload("res://scripts/iso_room.gd")
var view:=Room.new()

func _initialize() -> void:
	run.call_deferred()

func icons() -> void:
	var target:=SubViewport.new()
	target.size=Vector2i(1088,816)
	target.transparent_bg=true
	target.msaa_3d=Viewport.MSAA_4X
	target.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(target)
	var stage:=Node3D.new()
	target.add_child(stage)
	var lens:=Camera3D.new()
	target.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.position=Vector3(2.4,3.2,4.)
	lens.look_at(Vector3(0,.48,0))
	var light:=DirectionalLight3D.new()
	target.add_child(light)
	light.rotation_degrees=Vector3(-46,150,0)
	light.light_energy=1.16
	lens.environment=Environment.new()
	lens.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	lens.environment.ambient_light_color=Color.WHITE
	lens.environment.ambient_light_energy=.68
	for key in view.parlor_art.SIZES:
		var model:=view.parlor_art.place(stage,Vector3.ZERO,key)
		lens.look_at(Vector3(0,.96 if key!="pool-table" else .39,0))
		lens.size=2.42 if key!="pool-table" else 2.58
		for i in 5:await process_frame
		await RenderingServer.frame_post_draw
		var image:=target.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		image.resize(544,408,Image.INTERPOLATE_BILINEAR)
		if "--icons" in OS.get_cmdline_user_args():assert(image.save_png(ProjectSettings.globalize_path("res://assets/objects/generated/"+key+".png"))==OK)
		model.queue_free()
	target.queue_free()

func run() -> void:
	root.add_child(view)
	await icons()
	print("Rendered all three parlor games")
	quit()

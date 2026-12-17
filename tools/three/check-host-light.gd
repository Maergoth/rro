extends SceneTree
## Isolated first-person light and contact shadow check. Uses the staged art only.
const Video=preload("res://scripts/video_settings.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var view:SubViewport

func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func capture(label:String,rays:int,ao:int) -> Image:
	room.renderer.strokes.set_shader_parameter("ray_steps",rays)
	room.renderer.strokes.set_shader_parameter("occlusion",float(ao)*.17)
	for i in 3:await RenderingServer.frame_post_draw
	var image:=view.get_texture().get_image()
	if OS.get_cmdline_user_args().size():
		image.save_png(OS.get_cmdline_user_args()[0].path_join(label+".png"))
	return image

func run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Requires a GPU viewport")
		quit(1)
		return
	create_timer(20).timeout.connect(func():push_error("Host light test timed out");quit(1))
	Video.detect_features()
	Video.values={"fps":60,"vsync":false,"cel":1,"ink":1,"rim":0,"lighting":3,"shadows":3,"surfaces":2,"aa":0,"scale":100}
	Video.apply_quality(root)
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.set_process(false)
	room.eye_level(true)
	view=room.viewport_3d
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var layout:={"width":10,"height":8,"walls":[],"cells":[],"objects":[
		{"id":"stand","definitionId":"host-stand","x":4,"y":1,"rotation":0},
		{"id":"fern","definitionId":"plants","x":7,"y":1,"rotation":0}]}
	for x in layout.width:
		layout.walls.append({"x":x,"y":0,"edge":"north","openingType":"solid","wallStyleId":"painted-plaster"})
		for y in layout.height:
			layout.cells.append({"x":x,"y":y,"roomTag":"dining","surfaceId":"oak-plank"})
	room.stage(layout)
	room.preview_dimmer(0.)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.fov=68.
	room.lens.near=.035
	room.lens.position=Vector3(2.6,1.43,1.39)
	room.lens.look_at(Vector3(2.54,.85,.75))
	room.renderer.strokes.set_shader_parameter("key_direction",room.lens.basis.inverse()*room.sunlight.basis.z)
	room.resized.disconnect(room.refresh_quality)
	root.size_changed.disconnect(room.refresh_quality)
	view.size=Vector2i(960,540)
	var plain:=await capture("plain",0,0)
	var contact:=await capture("contact",12,2)
	for light in room.overhead:
		if light.position in room.interiors.pendants:light.visible=false
	var off:=await capture("off",0,0)
	var rise:=0.
	var fall:=0.
	var lift:=0.
	var count:=0
	var size:=plain.get_size()
	if size!=contact.get_size() or size!=off.get_size():
		push_error("Viewport changed while sampling")
		quit(1)
		return
	for x in range(size.x/4,size.x*3/4,2):
		for y in range(size.y/4,size.y*3/4,2):
			var rgb:=plain.get_pixel(x,y)
			var shaded:=contact.get_pixel(x,y)
			rise=maxf(rise,maxf(shaded.r-rgb.r,maxf(shaded.g-rgb.g,shaded.b-rgb.b)))
			fall=maxf(fall,rgb.r-shaded.r)
			lift+=rgb.r-off.get_pixel(x,y).r
			count+=1
	print(RenderingServer.get_current_rendering_method()," pendants ",room.interiors.pendants.size()," contact rise ",rise," fall ",fall," desk lift ",lift/count)
	var ok:=room.interiors.pendants.size()==1 and rise<.01 and fall>.01 and lift/count>.04
	for sku in ["host-stand","host-stand-pro"]:
		layout.objects[0].definitionId=sku
		layout.objects[0].variant="alternate"
		layout.objects[0].rotation=90
		room.stage(layout)
		ok=ok and room.interiors.pendants.size()==1
	layout.objects.append({"id":"owned","definitionId":"pendant-light","x":4,"y":1,"rotation":0})
	room.stage(layout)
	ok=ok and room.interiors.pendants.is_empty()
	if not ok:push_error("Expected a lit host desk with shadows that only darken")
	room.queue_free()
	await process_frame
	quit(0 if ok else 1)

extends SceneTree
## GPU regression test. Use --path <staged client> --script <absolute path to this file>.
## Supply a real renderer. A disposable project with just runtime3d/look_render.gd also works.
const Look=preload("res://runtime3d/look_render.gd")
var renderer:=Look.new()
var view:=SubViewport.new()

func _initialize() -> void:
	root.unfocusable=true
	root.gui_disable_input=true
	run.call_deferred()

func panel(center:Vector3,width:float,pigment:Color) -> MeshInstance3D:
	var plate:=MeshInstance3D.new()
	var quad:=QuadMesh.new()
	quad.size=Vector2(width,6.)
	plate.mesh=quad
	plate.position=center
	var paint:=StandardMaterial3D.new()
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color=pigment
	plate.material_override=paint
	view.add_child(plate)
	return plate

func sample(ink:int,lights:bool) -> Image:
	Engine.set_meta("rro_video",{"ink":ink,"rim":2 if lights else 0,"ao":2 if lights else 0,"rays":2 if lights else 0})
	renderer.refresh_ink()
	for i in 3:await RenderingServer.frame_post_draw
	return view.get_texture().get_image()

func stroke_width(image:Image) -> int:
	var pixels:=0
	for x in range(160,166):
		if image.get_pixel(x,90).v<.2:pixels+=1
	return pixels

func check_slanted_edge(plate:MeshInstance3D) -> bool:
	# Exercise subpixel coverage across a tilted silhouette. A straight
	# pixel-aligned cut alone cannot catch a dotted arm or shoulder.
	var tilt:=.136
	plate.rotation.z=tilt
	plate.position=Vector3(-2.*cos(tilt),-2.*sin(tilt),-2.2)
	renderer.strokes.set_shader_parameter("street_ink",true)
	var passed:=true
	for mode in [Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X]:
		view.msaa_3d=mode
		var plain:=await sample(0,false)
		var fine:=await sample(1,false)
		var drawn:=0
		var partial:=0
		for y in range(30,150):
			var strongest:=0.
			for x in range(146,174):
				var darkening:=plain.get_pixel(x,y).r-fine.get_pixel(x,y).r
				strongest=maxf(strongest,darkening)
				if darkening>.05 and darkening<.56:partial+=1
			if strongest>.10:drawn+=1
		print("MSAA mode ",mode," tilted edge ",drawn,"/120 rows, ",partial," partial samples")
		passed=passed and drawn>=118 and partial>=10
	return passed

func run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Ink samples require a GPU viewport")
		quit(1)
		return
	root.position=Vector2i(-25000,-25000)
	print("Ink viewport ",root.unfocusable," ",root.position)
	if not root.unfocusable or root.position.x>-10000:
		push_error("Could not isolate the ink viewport")
		quit(1)
		return
	create_timer(15).timeout.connect(func():push_error("Ink test timed out");quit(1))
	root.add_child(view)
	view.size=Vector2i(320,180)
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var lens:=Camera3D.new()
	lens.fov=60.
	view.add_child(lens)
	# Center seam casts a full silhouette onto the neutral backdrop. The
	# shallow seam on the right creates contact shade below the ink threshold.
	panel(Vector3(0,0,-3),10.,Color("cccccc"))
	var foreground:=panel(Vector3(-2,0,-2.7),4.,Color("777777"))
	panel(Vector3(3.5,0,-2.98),4.,Color("cccccc"))
	view.add_child(renderer)
	renderer.shaders()
	renderer.strokes.set_shader_parameter("enabled",true)
	var plain:=await sample(0,false)
	var fine:=await sample(1,false)
	var medium:=await sample(2,false)
	var bold:=await sample(3,false)
	var effects:=await sample(0,true)
	var both:=await sample(3,true)
	var widths:=[stroke_width(plain),stroke_width(fine),stroke_width(medium),stroke_width(bold)]
	var core:=bold.get_pixel(160,90)
	var rim:=effects.get_pixel(159,90).r-plain.get_pixel(159,90).r
	var shade:=0.
	var drift:=0.
	for x in range(225,250):
		shade=maxf(shade,plain.get_pixel(x,90).r-effects.get_pixel(x,90).r)
		drift=maxf(drift,absf(effects.get_pixel(x,90).r-both.get_pixel(x,90).r))
	print(RenderingServer.get_current_rendering_method()," background #",plain.get_pixel(160,90).to_html(false),
		" ink #",core.to_html(false)," widths ",widths," rim +",rim," shade -",shade," drift ",drift)
	var passed:=plain.get_pixel(160,90).r>.75 and widths==[0,1,2,3]
	passed=passed and core.v<.15 and core.v>.05 and core.b>core.r and core.r>core.g
	passed=passed and both.get_pixel(160,90).v<.15 and rim>.05 and shade>.01 and drift<.01
	passed=passed and absf(effects.get_pixel(159,90).r-both.get_pixel(159,90).r)<.01
	if not passed:push_error("Expected dark ink at each width with independent rim light and contact shading")
	if not await check_slanted_edge(foreground):
		push_error("Expected a continuous antialiased diagonal stroke")
		passed=false
	quit(0 if passed else 1)

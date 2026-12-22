extends SceneTree
const Library=preload("res://runtime3d/library.gd")
var failures:=0
func check(ok:bool,because:String) -> void:
	if not ok:
		push_error(because)
		failures+=1

func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func run() -> void:
	Engine.set_meta("rro_video",{"surfaces":0})
	var library:=Library.new()
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.fov=54.
	camera.look_at_from_position(Vector3(3.23,1.02,3.48),Vector3(2.56,0.,2.61))
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-66,35,0)
	root.add_child(sun)
	var args:=OS.get_cmdline_user_args()
	for key in ["B004","B005","B006"]:
		var stone:bool=key=="B004"
		var tiles:=Node3D.new()
		root.add_child(tiles)
		var source:=library.instantiate(key)
		var mesh:Mesh=source.find_children("*","MeshInstance3D",true,false)[0].mesh
		for i in 10:
			for j in 10:
				var obj:=source.duplicate() as Node3D
				obj.position=Vector3(i+.5,0,j+.5)*.5
				tiles.add_child(obj)
		for tier in [0,1,2,3,0]:
			Engine.set_meta("rro_video",{"surfaces":tier})
			library.refresh_surfaces()
			var paint:=mesh.surface_get_material(0) as ShaderMaterial
			var count:=9 if stone else 6
			check(paint and (paint.get_shader_parameter("slate")==true if stone else paint.get_shader_parameter("boards")==count),"Whole tiles at every quality level")
			if not paint:continue
			var sheet:Texture2D=paint.get_shader_parameter("albedo_tex")
			var pitch:Vector2=paint.get_shader_parameter("tiles_per_metre")
			var bounds:Vector4=paint.get_shader_parameter("uv_rect")
			var n:=1254 if stone else 1024
			check(sheet.get_size()==Vector2(n,n),"Full-length source atlas")
			var sample_px:Vector4=bounds*n
			check(sample_px.is_equal_approx(Vector4(9,9,400,400) if stone else Vector4(12,12,1000,144)),"World-space sample alignment")
			check(minf(pitch.x*sample_px.z,pitch.y*sample_px.w)>=799.99,"At least 800 texels per metre")
			if tier>=2:
				var height:Texture2D=paint.get_shader_parameter("height_tex")
				check(height!=sheet and height.get_size()==sheet.get_size(),"Matched pigment and relief sheets")
			for strip in count:
				var offset:=Vector2i(strip%3,floori(strip/3.))*418 if stone else Vector2i(0,strip*168)
				var rect:=Rect2i(offset+Vector2i(roundi(sample_px.x),roundi(sample_px.y)),Vector2i(roundi(sample_px.z),roundi(sample_px.w)))
				check(Rect2i(0,0,n,n).encloses(rect.grow(9 if stone else 12)),"Filter guard bands")
			if args and DisplayServer.get_name()!="headless":
				for i in 4:await process_frame
				await RenderingServer.frame_post_draw
				check(root.get_texture().get_image().save_png(args[0].path_join(key+"-"+str(tier)+".png"))==OK,"save")
		source.free()
		tiles.free()
	sun.free()
	camera.free()
	print("Floor checks, failures ",failures)
	quit(1 if failures else 0)

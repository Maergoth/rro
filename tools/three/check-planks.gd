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
	for key in ["B005","B006"]:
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
			var count:=4 if key=="B005" else 3
			check(paint and paint.get_shader_parameter("boards")==count,"Whole boards at every quality level")
			if not paint:continue
			# Every plank footprint must have a small buffer from both ends
			# of the source sheet and cannot cross a photographed seam.
			var joints:=[75,260,126,293] if key=="B005" else [91,294,236]
			for strip in count:
				var rect:Vector4=paint.get_shader_parameter("strip%d"%strip)*364.
				check(rect.x>2 and rect.x+rect.z<=360 and (rect.x>joints[strip]+2 or rect.x+rect.z<joints[strip]-2),"Cropped source end joint")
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

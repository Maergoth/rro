extends SceneTree
## Contact sheets rendered by the same Godot material pass as the game.
const Render=preload("res://look_render.gd")
var stage:=Render.new()
var camera:=Camera3D.new()
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(1080,600)
	viewport.own_world_3d=true
	viewport.msaa_3d=Viewport.MSAA_4X
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(stage)
	stage.shaders()
	stage.strokes.set_shader_parameter("enabled",true)
	stage.strokes.set_shader_parameter("choice",0)
	stage.add_child(camera)
	camera.environment=Environment.new()
	camera.environment.background_mode=Environment.BG_COLOR
	camera.environment.background_color=Color("f1ede5")
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect=Camera3D.KEEP_WIDTH
	camera.current=true
	camera.far=50
	camera.rotation.x=-PI/6
	camera.position=camera.basis.z*15.
	camera.size=4.5
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://operations/index.json"))
	var folder:=ProjectSettings.globalize_path("res://../review/supplies").simplify_path()
	DirAccess.make_dir_recursive_absolute(folder)
	for item in catalog.items:
		stage.contours.clear()
		var model:=stage.load_art("res://operations/"+item.code+".glb",0)
		stage.add_child(model)
		var bounds: Array=[]
		var scale:=INF
		for i in 6:
			var v:=model.get_node("V"+str(i)) as Node3D
			v.rotation.y=-.62
			var box:=Rect2()
			var first:=true
			for mesh in v.get_children():
				var a: AABB=mesh.get_aabb()
				var local:=camera.basis.inverse()*v.basis
				for index in 8:
					var p: Vector3=local*(mesh.transform*a.get_endpoint(index))
					var q:=Vector2(p.x,p.y)
					box=Rect2(q,Vector2.ZERO) if first else box.expand(q)
					first=false
			bounds.append(box.get_center())
			scale=minf(scale,minf(1.353/box.size.x,1.086/box.size.y))
		for i in 6:
			var v:=model.get_node("V"+str(i)) as Node3D
			v.scale=Vector3.ONE*scale
			v.position=camera.basis.x*((i/2-1)*1.5-bounds[i].x*scale)+camera.basis.y*((.5-i%2)*1.25-bounds[i].y*scale)
		await process_frame
		await RenderingServer.frame_post_draw
		var result:=viewport.get_texture().get_image().save_webp(folder.path_join(item.code+".webp"),false,.92)
		if result!=OK:
			quit(1)
			return
		model.free()
	print("Rendered ",catalog.items.size()," contact sheets")
	quit()

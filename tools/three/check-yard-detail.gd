extends SceneTree
## Exercise the same merged render batches used at home and in the shop.
const Art=preload("res://scripts/exterior_art.gd")
const Maps=preload("res://scripts/outdoor_surfaces.gd")
var camera:=Camera3D.new()
var errors:PackedStringArray=[]
var output:=""
var art:=Art.new()

func _initialize() -> void:
	root.unfocusable=true
	var args:=OS.get_cmdline_user_args()
	if args and DisplayServer.get_name()!="headless":output=args[0]
	run.call_deferred()

func check(ok:bool,note:String) -> void:
	if ok:return
	push_error(note)
	errors.append(note)

func shot(label:String,from:Vector3,to:Vector3,day:=1.) -> void:
	if not output:return
	camera.look_at_from_position(from,to)
	art.surface.set_shader_parameter("day",day)
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	check(frame.save_png(output.path_join("yard-"+label+".png"))==OK,"save "+label)

func run() -> void:
	root.add_child(camera)
	camera.fov=55.
	camera.environment=Environment.new()
	camera.environment.background_mode=Environment.BG_COLOR
	camera.environment.background_color=Color("9ac5db")
	var items:=[]
	for p in [["birdbath","ocean",3,2],["fountain","cream",1,2],["mailbox","terracotta",7,3],
			["bistro","chestnut",7,1],["chair","sand",8,1],["rock","sand",2,1],["lavender","cream",4,0],
			["lamp","slate",0,1],["sign","ocean",8,3],["urn","cream",3,0],["hedge","sand",2,0],
			["bench","chestnut",1,4],["lantern","ocean",2,4]]:
		items.append({"definitionId":p[0],"colorId":p[1],"x":p[2],"y":p[3],"rotation":0})
	var layout:={"objects":items,"paving":[[0,3,2,"gravel"],[7,0,2,"timber"],[7,1,2,"timber"],
		[7,2,2,"brick"],[8,3,1,"brick"],[4,3,1,"stone"],[4,4,1,"stone"]]}
	root.add_child(art)
	var t:=Time.get_ticks_usec()
	art.setup({"kind":"home","exterior":layout})
	var material:ShaderMaterial=art.surface
	print("First yard + shared textures %.2f ms"%[(Time.get_ticks_usec()-t)*.001])
	var first:=art.get_child(0)
	var second:=ShaderMaterial.new()
	second.shader=material.shader
	Maps.bind(second)
	check(second.get_shader_parameter("outdoor_maps")==material.get_shader_parameter("outdoor_maps"),"Adjacent plots share the atlas")
	for q in [1,2,3,0,2]:
		Maps.refresh(q)
		check(art.get_child(0)==first and material==art.surface,"No batch rebuild when changing detail")
		check(material.get_shader_parameter("detail_level")==q,"Live detail level "+str(q))
		var atlas:Texture2DArray=material.get_shader_parameter("outdoor_maps")
		if not q:
			check(atlas==null and material.get_shader_parameter("wood_map")==null,"Low frees terrain and finish maps")
			check(Maps.current()==null,"Low drops the shared library")
			await shot("off",Vector3(4.81,1.31,4.97),Vector3(4.18,0.,3.7))
			continue
		if not output:continue
		check(atlas and atlas.get_layers()==4 and atlas.has_mipmaps() and atlas.get_width()==1024,"Full mip chain with four detail layers")
		check(material.get_shader_parameter("metal_map")!=null,"Steel and brass relief")
		if q==3:await shot("ground",Vector3(4.81,1.31,4.97),Vector3(4.18,0.,3.7))
	await shot("bowl",Vector3(3.82,1.42,3.52),Vector3(3.5,.65,2.5))
	await shot("night",Vector3(3.82,1.42,3.52),Vector3(3.5,.65,2.5),0.)
	await shot("fountain",Vector3(1.19,1.31,3.9),Vector3(1.5,.68,2.5))
	await shot("post",Vector3(8.22,1.31,4.88),Vector3(7.71,.83,3.5))
	await shot("bistro",Vector3(8.3,1.53,2.28),Vector3(7.52,.99,1.5))
	await shot("lawn",Vector3(4.52,1.31,4.96),Vector3(3.97,.5,1.3))
	await shot("rock",Vector3(2.14,.71,2.41),Vector3(2.5,.302,1.5))
	await shot("seat",Vector3(2.56,1.31,5.88),Vector3(1.84,.534,4.53))
	art.free()
	material=null
	second=null
	await process_frame
	Maps.prune()
	check(Maps.tracked.is_empty(),"Unloaded properties leave no subscribers")
	check(Maps.current()==null,"Last property releases the shared terrain maps")
	print("Yard detail checks ",errors)
	quit(0 if errors.is_empty() else 1)

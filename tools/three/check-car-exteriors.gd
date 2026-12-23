extends SceneTree
## Staged game meshes, materials and baked normals under the real camera.
const Render=preload("res://runtime3d/look_render.gd")
const Art=preload("res://scripts/vehicle_art.gd")
func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func plate_check(model:Node3D,cam:Camera3D,hover:Label3D) -> void:
	var plate:Vector4=model.get_meta("plate_rect")
	var target:=model.to_global(Vector3(plate.x,plate.y,0.))
	cam.position=target+Vector3(-3.,.75,.5)
	cam.look_at(target)
	var px:=cam.unproject_position(target)
	hover.aim(cam,px)
	assert(not hover.visible,"No player IDs on unsold stock")
	Art.identify(model,"character_a713bdfa-f6b1-4018-8048-6605cb92a477")
	hover.aim(cam,px)
	assert(hover.visible and hover.text=="Player ID    A713-BDFA-F6B1" and not hover.no_depth_test)
	hover.aim(cam,cam.unproject_position(target+Vector3.UP*.326))
	assert(not hover.visible,"The trunk is not the plate")
	cam.position=target+Vector3.RIGHT*7.
	cam.look_at(target)
	hover.aim(cam,cam.unproject_position(target))
	assert(not hover.visible,"No reading through the front")
	cam.position=target+Vector3.LEFT*16.
	cam.look_at(target)
	hover.aim(cam,cam.unproject_position(target))
	assert(not hover.visible,"No distant IDs")

func run() -> void:
	var stage:=Render.new()
	root.add_child(stage)
	stage.shaders()
	var cam:=Camera3D.new()
	stage.add_child(cam)
	cam.environment=Environment.new()
	cam.environment.background_mode=Environment.BG_COLOR
	cam.environment.background_color=Color("839bac")
	cam.fov=31.
	cam.current=true
	var hover:=preload("res://scripts/car_plate.gd").new()
	cam.add_child(hover)
	var deck:=MeshInstance3D.new()
	deck.mesh=PlaneMesh.new()
	deck.scale=Vector3(120,1,120)
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("516277")
	deck.material_override=mat
	stage.add_child(deck)
	root.msaa_3d=Viewport.MSAA_4X
	var dest:=OS.get_cmdline_user_args()
	var width:=520
	var height:=294
	var sheet:=Image.create_empty(3*width,4*height,false,Image.FORMAT_RGB8)
	var rear:=Image.create_empty(3*width,4*height,false,Image.FORMAT_RGB8)
	var stock:Array=JSON.parse_string(FileAccess.get_file_as_string("res://runtime3d/data/vehicles.bin")).items.filter(func(i):return i.bay=="personal")
	stock.sort_custom(func(a,b):return a.variants[0].priceCents<b.variants[0].priceCents)
	var samples:=[]
	var largest:=0
	for i in stock.size():
		var car:Dictionary=stock[i]
		for j in 6:
			var start:=Time.get_ticks_usec()
			var model:=Art.instance(stage,car.code,j)
			samples.append((Time.get_ticks_usec()-start)*.001)
			stage.add_child(model)
			assert(model.get_child_count()==1 and stage.contours.size()==1)
			stage.contours.clear()
			if DisplayServer.get_name()=="headless":plate_check(model,cam,hover)
			var parts:=model.find_children("*","MeshInstance3D",true,false)
			assert(parts.size()==5)
			var budget:=0
			for part:MeshInstance3D in parts:
				var body:=part.name.begins_with("body")
				assert(part.mesh.get_surface_count()==(2 if body else 1) and part.mesh.surface_get_format(0)&Mesh.ARRAY_FORMAT_NORMAL)
				if body:
					assert(part.get_active_material(1)==stage.coach_glass())
					assert(part.mesh.surface_get_array_index_len(1)>0)
					budget+=part.mesh.surface_get_array_index_len(1)
					var paint:ShaderMaterial=part.get_active_material(0)
					assert(paint==model.get_meta("coach_material"))
					Art.damage(model,45)
					var partial:Vector4=paint.get_shader_parameter("deformation")
					assert(partial.x>0. and partial.x<1.)
					Art.damage(model,100)
					assert(paint.get_shader_parameter("deformation").x==1.)
					Art.damage(model,0)
					assert(paint.get_shader_parameter("deformation").x==0.)
				budget+=part.mesh.surface_get_array_index_len(0)
			largest=maxi(budget,largest)
			var size:Array=car.variants[j].size
			Art.contact(model,Vector2(size[0],size[1]),.005)
			if dest and DisplayServer.get_name()!="headless" and (j==[0,2,3,4,0,2,3,2,5,4,5,5][i] or j==1):
				var focus:=Vector3.UP*float(size[2])*.44
				cam.position=focus+Vector3(-.69 if j==1 else .68,.28,.82).normalized()*size[0]*maxf(1.37,.82+1.76*float(size[2])/float(size[0]))
				cam.look_at(focus)
				await RenderingServer.frame_post_draw
				var pic:=root.get_texture().get_image()
				if i==11 or i==0 or i==7:pic.save_png(dest[0].path_join(car.recipe+str(j)+".png"))
				pic.convert(Image.FORMAT_RGB8)
				pic.resize(width,height,Image.INTERPOLATE_LANCZOS)
				var canvas:=rear if j==1 else sheet
				canvas.blit_rect(pic,Rect2i(0,0,width,height),Vector2i(i%3*width,floori(i/3.)*height))
				if i==11:canvas.save_png(dest[0].path_join("rear.png" if j==1 else "lineup.png"))
			model.free()
		await process_frame
	samples.sort()
	print("Exterior checks ",samples.size()," cars, max triangles ",largest/3,". Synchronous build ms median ",samples[36]," p95 ",samples[68])
	stage.free()
	quit()

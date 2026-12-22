extends SceneTree
## Exercise the actual staged inventory, utility, crew and prop materials
## while template eviction, tint changes and surface settings are active.
const Library=preload("res://runtime3d/library.gd")
var errors:=0

func check(ok:bool,why:String) -> void:
	if ok:return
	if errors<8:push_error(why)
	errors+=1

func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func run() -> void:
	Engine.set_meta("rro_video",{"surfaces":0})
	var lib:=Library.new()
	var stage:=Node3D.new()
	root.add_child(stage)
	var rows:Array=[]
	var rigs:=0
	var lights:=0
	var models:Dictionary={}
	for entry in lib.data.models:
		var key:String=entry.key
		if key.left(1) not in ["C","P","T","I"] and not entry.id.begins_with("utility-"):continue
		var model:=lib.instantiate(key)
		stage.add_child(model)
		model.hide()
		models[key]=model
		var crew:=key.begins_with("C")
		if crew:
			rigs+=1
			lib.tint(model,rigs%6)
			lib.sample(model,"Walk",.25)
		var count:=0
		for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			for i in part.mesh.get_surface_count():
				var mat:=part.mesh.surface_get_material(i) as ShaderMaterial
				if crew:
					if not mat or not (mat.resource_name.begins_with("Dye_") or mat.resource_name in ["Alloy","Glaze"]):continue
					var uv:PackedVector2Array=part.mesh.surface_get_arrays(i)[Mesh.ARRAY_TEX_UV]
					check(uv.size()==part.mesh.surface_get_array_len(i),key+" rest coordinates")
					if mat.resource_name.begins_with("Dye_"):mat=part.get_surface_override_material(i)
					check(mat.get_shader_parameter("rest_uv"),key+" anchored rig map")
				if mat.resource_name=="Glow":
					check(mat.get_shader_parameter("glow")>.3 and not mat.has_meta("page"),key+" emissive coating")
					lights+=1
					continue
				check(mat.has_meta("page"),key+" missing finish")
				count+=1
				rows.append([key,mat])
		check(count>=int(crew)+1,key+" surface coverage")
	check(models.size()==107 and rigs==20 and lights>0,"Incomplete catalog")
	var twin:=lib.instantiate("C020")
	stage.add_child(twin)
	twin.hide()
	var ink:=Color("851d2b")
	var trim:=Color("21b3ca")
	lib.dye(twin,Color.BLACK,Color.WHITE)
	lib.dye(twin,ink,trim)
	for part:MeshInstance3D in twin.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var mat:=part.get_surface_override_material(i) as ShaderMaterial
			if not mat:continue
			var color:=ink if mat.resource_name=="Dye_Primary" else trim
			check(mat.get_shader_parameter("fabric_tint")==color,"Per-instance dye override")
			for row in rows:
				if row[0]=="C020":check(row[1]!=mat and row[1].get_shader_parameter("fabric_tint")!=color,"Shared dye")
			rows.append(["twin",mat])
	for level in [0,1,3,0,2]:
		Engine.set_meta("rro_video",{"surfaces":level})
		lib.refresh_surfaces()
		for row in rows:
			var mat:ShaderMaterial=row[1]
			check(mat.get_shader_parameter("detail_level")==level,row[0]+" stuck quality")
			var map:=mat.get_shader_parameter("detail_map") as Texture2D
			check((map!=null)==(level>0),row[0]+" map toggle")
			if map:
				var frequency:Vector2=mat.get_shader_parameter("pitch")
				check(frequency.x*map.get_width()>=512 and frequency.y*map.get_height()>=512,row[0]+" low density")
		if level==0:check(lib.relief._maps.is_empty(),"Low retained detail pages")
	if DisplayServer.get_name()!="headless" and OS.get_cmdline_user_args():
		var camera:=Camera3D.new()
		camera.environment=Environment.new()
		camera.environment.background_mode=Environment.BG_COLOR
		camera.environment.background_color=Color("465360")
		camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
		camera.environment.ambient_light_color=Color.WHITE
		camera.environment.ambient_light_energy=.63
		camera.projection=Camera3D.PROJECTION_ORTHOGONAL
		camera.size=1.3
		stage.add_child(camera)
		var sun:=DirectionalLight3D.new()
		sun.rotation_degrees=Vector3(-52,-29,0)
		stage.add_child(sun)
		twin.show()
		twin.position=Vector3(-.758,-.976,0.)
		for item in [["B043",-.218,-.256],["B045",.28,-.256],["I011",.576,-.466],["P022",.36,-.246],["I028",-.124,-.661]]:
			var piece:Node3D=models[item[0]]
			piece.position=Vector3(item[1],item[2],.59 if item[0] in ["I028","P022"] else 0.)
			piece.show()
		camera.look_at_from_position(Vector3(1.6,2.3,5.),Vector3.ZERO)
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])==OK,"Cannot write capture")
	stage.free()
	await process_frame
	print("World surfaces ",rows.size(),", models ",models.size(),", dyed rigs ",rigs,", emissive surfaces ",lights,", errors ",errors)
	quit(int(errors>0))

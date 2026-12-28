extends SceneTree
## After stage.mjs, run Godot --headless --path apps/client-godot
## --script ../../tools/three/check-steel.gd. No scene or user settings saved.
const Library=preload("res://runtime3d/library.gd")
const Bar=preload("res://scripts/bar_well.gd")
const Warmer=preload("res://scripts/hot_hold.gd")
var failed:=false

func check(result:bool,message:String) -> void:
	if not result:
		failed=true
		push_error(message)

func in_palette(swatches:Array[Color],hex:String) -> bool:
	# Godot's uploaded vertex stream is 8-bit linear even for float glTF.
	var tint:=Color(hex).srgb_to_linear()
	var p:=Vector3(tint.r,tint.g,tint.b)
	return swatches.any(func(c:Color):return Vector3(c.r,c.g,c.b).distance_to(p)<.012)

func _initialize() -> void:
	Engine.set_meta("rro_video",{"surfaces":0,"reflections":0})
	var library:=Library.new()
	var objects: Array[Node3D]=[]
	var surfaces: Array=[]
	for key in ["F008","F009","F012","F033","B038"]:
		var obj:=library.instantiate(key)
		objects.append(obj)
		var swatches:Array[Color]=[]
		for part:MeshInstance3D in obj.find_children("*","MeshInstance3D",true,false):
			for i in part.mesh.get_surface_count():
				var mat:=part.mesh.surface_get_material(i)
				surfaces.append([part.mesh,i,mat.resource_name])
				if mat.resource_name!="Alloy":continue
				for c:Color in part.mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]:
					if not swatches.has(c):swatches.append(c)
		check(in_palette(swatches,"bbc1c5"),"No stainless steel on "+key)
		if key=="F012":check(in_palette(swatches,"d5e4ed"),"Missing polished tap")
		if key=="F033":check(in_palette(swatches,"cc8b3c"),"Missing mixed brass and steel surface")
	for mesh:ArrayMesh in [Bar.new()._counter(false),Bar.new()._counter(true),Warmer.new().counter()]:
		var count:=library.relief._meshes.size()
		library.finish_counter(mesh)
		library.finish_counter(mesh)
		check(library.relief._meshes.size()==count+1,"Duplicate counter registration")
		check(mesh.get_surface_count()==1,"Split the procedural counter draw")
		surfaces.append([mesh,0,"Worktop"])
	for detail in [0,1,2,3,0]:
		var bound: Array=[]
		for mode in [0,1,2,0]:
			Engine.set_meta("rro_video",{"surfaces":detail,"reflections":mode})
			library.refresh_surfaces()
			# The dummy renderer checks shader syntax but has no global buffer.
			if DisplayServer.get_name()!="headless":
				check(RenderingServer.global_shader_parameter_get("rro_steel")==float(mode>0),"Wrong renderer switch")
			var active: Array=[]
			for row in surfaces:
				var mat:ShaderMaterial=row[0].surface_get_material(row[1])
				var name:String=row[2]
				var panel:=name=="Alloy" or name=="Worktop"
				active.append(mat)
				check(mat.resource_name==name,"Lost "+name)
				check((mat.get_shader_parameter("alloy")==true)==(name=="Alloy"),"Wrong alloy flag on "+name)
				check((mat.get_shader_parameter("worktop")==true)==(name=="Worktop"),"Wrong counter flag on "+name)
				if not panel:continue
				var uniforms:=mat.shader.get_shader_uniform_list()
				check(uniforms.any(func(u):return u.name=="alloy"),"Invalid steel shader")
				if detail>0:
					var map:Texture2D=mat.get_shader_parameter("detail_tex") if mat.shader.code.contains("#define IS_WALL") else mat.get_shader_parameter("steel")
					check(map==library.relief.load_map("steel"),"Missing shared brush map")
			if bound:check(bound==active,"Reflection change rebuilt materials")
			bound=active
		if not detail:check(library.relief._maps.is_empty(),"Plain detail loaded relief textures")
	for obj in objects:obj.free()
	if not failed:print("Steel passed on five catalog fixtures and both counters at all detail and reflection levels")
	quit(1 if failed else 0)

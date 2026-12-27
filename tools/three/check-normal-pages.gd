extends SceneTree
## Check production shader bindings, memory lifetime and quality changes using
## the dummy renderer only. No window, viewport capture or input devices.
const Look=preload("res://runtime3d/look_render.gd")
const Library=preload("res://runtime3d/library.gd")
const Normals=Look.Normals
const Outdoor=preload("res://scripts/outdoor_surfaces.gd")
const Meal=preload("res://scripts/meal_finish.gd")
const Finishes=preload("res://scripts/finishes.gd")
const Paper=preload("res://scripts/daily_paper.gd")
const Bike=preload("res://scripts/commute_bicycle.gd")
const Home=preload("res://scripts/home_finish.gd")
var errors:=0

func check(ok:bool,note:String) -> void:
	if not ok:
		errors+=1
		push_error(note)

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	run.call_deferred()

func validate(program:Shader,slots:Array) -> void:
	var fields:={}
	for param in program.get_shader_uniform_list():fields[param.name]=true
	for slot:String in slots:check(fields.has(slot),"Missing shader uniform "+slot)

func verify_group(material:ShaderMaterial,group:int,on:bool) -> void:
	var pages:Texture2DArray=material.get_shader_parameter("normal_pages")
	check(material.get_shader_parameter("has_normals")==on and (pages!=null)==on,"Detail state "+str(group))
	if not pages:return
	check(pages==Normals.current(group),"Shared layers")
	check(pages.get_layers()==Normals.SETS[group].size(),"Layer count")
	check(pages.get_width()==(512 if group==Normals.ACTOR else 384),"Resolution")

func inspect() -> void:
	var prep:=preload("res://scripts/street_preparation.gd").new()
	prep.read_ground=true
	prep.normals={Normals.TRIM:[],Normals.YARD:[]}
	prep.prepare_surfaces()
	check(prep.normals[Normals.TRIM][4]==prep.normals[Normals.YARD][6],"Shared woven page decoded twice")
	for id:String in ["steel","timber"]:
		var reference:=Image.new()
		reference.load_webp_from_buffer(FileAccess.get_file_as_bytes(Outdoor.ROOT+"relief-"+id+".bin"))
		reference.generate_mipmaps()
		check(prep.details[id].get_data()==reference.get_data(),"Native mip chain "+id)
		reference.clear_mipmaps()
		reference.convert(Image.FORMAT_RGBA8)
		reference.generate_mipmaps()
		check(prep.normals[Normals.TRIM][Normals.SETS[Normals.TRIM].find(id)].get_data()==reference.get_data(),"RGBA mip chain "+id)
	prep=null
	Engine.set_meta("rro_video",{"surfaces":0,"characters":2})
	var lib:=Library.new()
	var cabinet:=lib.instantiate("F001")
	var prop:=lib.instantiate("P022")
	var look:=Look.new()
	root.add_child(look)
	for mode in 3:
		look.shaders(mode>0,mode==2)
		validate(look.fills,["detail_map","normal_pages","has_normals"])
	var car:=look.coach_paint(Look.Coach.for_car("O257-V4"))
	var gear:=look.load_art(Library.ROOT+"wear-towel.bin",0)
	var cloth:ShaderMaterial
	for mat in look.contours:
		if mat.get_shader_parameter("finish")>0.:cloth=mat
	check(cloth!=null,"Mapped cloth")
	var bike:=Bike.new()
	bike.setup(2,1.)
	var newspaper:=Paper.new().fold().surface_get_material(0) as StandardMaterial3D
	var food:=Meal.served()
	var district:=ShaderMaterial.new()
	district.shader=preload("res://scripts/commute_surface.gdshader")
	Outdoor.bind(district)
	var house:=Home.bind_pages(null,lib.relief)
	validate(lib.pigment,["worktop","alloy"])
	validate(lib.relief.props._program,["detail_map","rest_uv"])
	validate(preload("res://scripts/streetscape.gdshader"),["outdoor_maps","normal_pages"])
	var kit:=Finishes.new()
	var joints:={}
	for id in Finishes.STYLES.merged(Finishes.SHELL):
		var mat:=kit._material(lib,id)
		var pattern:String=Finishes.PATTERNS[mat.get_shader_parameter("motif")]
		if pattern in Finishes.JOINTS:joints[pattern]=mat
	check(joints.has_all(Finishes.JOINTS),"Registered joint pages")
	validate(kit._shader,["detail_map","joint_map","has_joint"])
	validate(car.shader,["rainbow","clear_coat","coat_map","normal_pages","paint_reference","body_rgb"])
	validate(bike.material.shader,["rainbow","clear_coat","normal_pages"])
	validate(food.shader,["meal_map","dish_map","wet_map","cut_map","leaf_map"])
	validate(district.shader,["outdoor_maps","normal_pages"])
	validate(house.shader,["glazed","honed"])
	for scenario in [[0,2],[1,2],[2,2],[3,2],[3,1],[0,0],[2,2]]:
		var level:int=scenario[0]
		var settings:={"surfaces":level,"characters":scenario[1]}
		Engine.set_meta("rro_video",settings)
		Normals.refresh(settings)
		Outdoor.refresh(level)
		Meal.refresh(level)
		look.refresh_ink()
		bike.refresh_quality()
		lib.refresh_surfaces()
		if level>=2:validate(lib.relief._shaders.furniture,["honed","steel","woven","resin","timber","glazed"])
		kit.refresh(lib)
		house=Home.bind_pages(house,lib.relief)
		var on:=level>=2
		verify_group(car,Normals.TRIM,on)
		verify_group(bike.material,Normals.TRIM,on)
		verify_group(district,Normals.YARD,on)
		if cloth:verify_group(cloth,Normals.ACTOR,on and scenario[1]>=2)
		check(newspaper.uv1_triplanar and newspaper.normal_enabled==on and (newspaper.normal_texture!=null)==on,"Newsprint")
		check((food.get_shader_parameter("wet_map")!=null)==on and (food.get_shader_parameter("dish_map")!=null)==on,"Liquid and crockery")
		check((food.get_shader_parameter("cut_map")!=null)==(level>0) and (food.get_shader_parameter("leaf_map")!=null)==on,"Cut and leaf finishes")
		if level>0:check(house.get_shader_parameter("honed")!=house.get_shader_parameter("glazed"),"Stone and enamel")
		for pattern:String in joints:
			var mat:ShaderMaterial=joints[pattern]
			check(mat.get_shader_parameter("has_joint")==on,"Joint switch "+pattern)
			check(mat.get_shader_parameter("joint_map")==(lib.relief.load_map("joint-"+pattern) if on else null),"Joint page "+pattern)
		if not on:
			for group in Normals.SETS.size():check(not Normals.current(group),"Release inactive array "+str(group))
	cabinet.free()
	prop.free()
	gear.free()
	bike.free()
	look.free()

func run() -> void:
	inspect()
	await process_frame
	Normals.prune()
	Outdoor.prune()
	Meal.prune()
	for group in Normals.SETS.size():check(not Normals.current(group),"Release after unload "+str(group))
	check(Normals.tracked.is_empty() and Outdoor.tracked.is_empty() and Meal.live.is_empty(),"Drop dead materials")
	print("Normal maps, 3 shared arrays, 15 joints, 7 quality combinations and unload, errors ",errors)
	quit(1 if errors else 0)

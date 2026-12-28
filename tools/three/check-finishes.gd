extends SceneTree
## Exercise the same geometry for room batches and catalog previews.
const Finishes=preload("res://scripts/finishes.gd")
const Room=preload("res://scripts/iso_room.gd")
const BuilderPalette=preload("res://scripts/builder_palette.gd")
const Tiles=preload("res://scripts/floor_tiles.gd")
const Walls=preload("res://scripts/wall_tiles.gd")
const Venue=preload("res://scripts/venue_finishes.gd")
const Relief=preload("res://runtime3d/surface_relief.gd")
const HomeFinish=preload("res://scripts/home_finish.gd")

func check_contacts(view:Room,base:ShaderMaterial) -> void:
	# Two touching walls, a half-metre door and a translucent partition.
	var solid:={"axis":Vector2i(2,0),"open":false,"glass":false}
	var spans:={Vector2i(1,0):solid, Vector2i(0,1):{"axis":Vector2i(0,2),"open":false,"glass":false},
		Vector2i(3,0):{"open":true}, Vector2i(5,0):solid, Vector2i(4,3):{"axis":Vector2i(0,2),"open":false,"glass":true}}
	var image:=Relief.footprint(Vector2(2,2),spans)
	assert(image.get_pixel(1,1).r==1. and image.get_pixel(1,1).g==1.)
	assert(image.get_pixel(1,2).r==0. and image.get_pixel(1,2).g==1.)
	assert(image.get_pixel(4,1).r==0. and image.get_pixel(0,2).g==0.)
	assert(image.get_pixel(5,4).g>0. and image.get_pixel(5,4).g<.5)
	var accent:ShaderMaterial=view.finishes._paint["sage-plaster"]
	for shader:Shader in [base.shader,accent.shader,view.library.relief._shaders[true]]:
		var fields:={}
		for field in shader.get_shader_uniform_list():fields[field.name]=true
		assert(fields.has_all(["room_from_world","wall_footprint"]))
	var mask:Texture2D=base.get_shader_parameter("wall_footprint")
	assert(mask!=null and mask==accent.get_shader_parameter("wall_footprint"))
	var frame:=Transform3D(Basis(Vector3.UP,PI*.5).scaled(Vector3(.87,1.,.87)),Vector3(-72.,8.,24.))
	view.room.transform=frame
	view.room.force_update_transform()
	for material:ShaderMaterial in [base,accent]:
		var inverse:Transform3D=material.get_shader_parameter("room_from_world")
		assert((inverse*frame).is_equal_approx(Transform3D.IDENTITY))
	view.room.transform=Transform3D.IDENTITY
	view.room.force_update_transform()
	assert(base.get_shader_parameter("room_from_world")==Transform3D.IDENTITY)
	var other:=Relief.new()
	other.place_walls(Vector2(1,1),{})
	assert(other._footprint!=mask)
	view.library.relief.place_walls(Vector2(1,2),{})
	assert(mask.get_size()==Vector2(7,11) and mask==base.get_shader_parameter("wall_footprint"))

func check_catalog_switch() -> void:
	var preferences:Dictionary=Engine.get_meta("rro_video",{})
	var changed:=preferences.duplicate()
	Engine.set_meta("rro_video",changed)
	var catalog:ShaderMaterial
	for level in [0,2,3,1,0]:
		changed.surfaces=level
		catalog=HomeFinish.bind_pages(catalog)
		assert(catalog.get_shader_parameter("quality")==level)
		assert((catalog.get_shader_parameter("steel")!=null)==(level>0))
	Engine.set_meta("rro_video",preferences)

func check_venues() -> void:
	var plan:={"cells":[{"x":1,"y":0,"surfaceId":"oak-plank","roomTag":"dining"},
		{"x":1,"y":1,"surfaceId":"walnut-plank","roomTag":"dining"},
		{"x":2,"y":0,"surfaceId":"rubber-kitchen","roomTag":"kitchen"}],
		"walls":[{"x":1,"y":0,"edge":"north","openingType":"window","wallStyleId":"painted-plaster"},
			{"x":2,"y":0,"edge":"north","openingType":"solid","wallStyleId":"painted-plaster"}],
		"rooms":[{"name":"Private dining","x":0,"y":1,"width":2,"height":1}]}
	var original:=plan.duplicate(true)
	var restaurant:={"id":"pier","isNpc":true,"concept":"Seafood"}
	var decorated:=Venue.materials(plan,restaurant)
	assert(decorated.cells[0].surfaceId!=decorated.cells[1].surfaceId)
	assert(decorated.cells[0].roomTag=="dining" and decorated.cells[1].roomTag=="dining")
	assert(decorated.walls[0].wallStyleId!="painted-plaster" and decorated.walls[0].openingType=="window")
	assert(decorated.cells[2]==plan.cells[2] and decorated.walls[1]==plan.walls[1])
	assert(plan==original and decorated==Venue.materials(plan,restaurant))
	assert(is_same(plan,Venue.materials(plan,{"isNpc":false})))
	assert(is_same(plan,Venue.materials(plan,{"isNpc":true,"ownerCharacterId":"player"})))
	# Exercise a regional wall plus both floors against the same saved room.
	var identity:={}
	var local_plan:=plan.duplicate(true)
	local_plan.walls[0].edge="west"
	for district:String in Venue.DISTRICTS:
		var tenant:={"regionId":district,"isNpc":true,"id":"one","concept":"Lunch Bar"}
		var result:=Venue.materials(local_plan,tenant)
		var floor_id:String=result.cells[0].surfaceId
		var accent:String=result.walls[0].wallStyleId
		assert(Finishes.FLOORS.has(floor_id) and Finishes.WALLS.has(accent))
		assert(floor_id!=result.cells[1].surfaceId)
		assert(result.walls[0].openingType=="window" and result.cells[2]==plan.cells[2])
		identity[floor_id+"/"+accent]=true
	assert(identity.size()==13 and local_plan.cells==original.cells)
	for options:Array in Venue.COLLECTIONS.values():
		for palette:Array in options:
			assert(Finishes.FLOORS.has(palette[0]) and Finishes.FLOORS.has(palette[3]))
			assert(Finishes.WALLS.has(palette[1]) and Finishes.WALLS.has(palette[2]))

func _initialize() -> void:
	run.call_deferred()

func shot(title:String) -> void:
	for i in 5:await process_frame
	var args:=OS.get_cmdline_user_args()
	if not args or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(args[0].path_join(title+".png"))==OK)

func run() -> void:
	create_timer(25.).timeout.connect(quit.bind(1))
	check_venues()
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	preload("res://scripts/video_settings.gd").read_preferences(ConfigFile.new(),root)
	var view:=Room.new()
	view.size=Vector2(1600,900)
	root.add_child(view)
	var grid:=Control.new()
	root.add_child(grid)
	var index:=0
	for id:String in Finishes.STYLES:
		var swatch:=ColorRect.new()
		swatch.size=Vector2(131,131)
		swatch.position=Vector2(index%11*144+14,floori(index/11.)*146+13)
		swatch.material=Finishes.sample(id)
		grid.add_child(swatch)
		index+=1
		assert(Finishes.STYLES[id][1] in Finishes.PATTERNS)
		if Finishes.WALLS.has(id):
			for opening in Finishes.OPENINGS:
				assert(view.ids.has("wall-"+id+"-"+opening))
		var key:String=view.ids["wall-"+id+"-solid" if id in Finishes.WALLS else id]
		var original:Node3D=view.finishes.instantiate(view.library,key)
		var mesh:Mesh=original.find_children("*","MeshInstance3D",true,false)[0].mesh
		assert(mesh.surface_get_material(0).resource_name=="Finish-"+id)
		var twin:Node3D=view.finishes.instantiate(view.library,key)
		assert(twin.find_children("*","MeshInstance3D",true,false)[0].mesh==mesh)
		twin.free()
		original.free()
	await shot("palette")
	grid.free()
	var cells:=[]
	var edges:=[]
	for x in 20:
		var region:String=["us-mid-atlantic","mx-yucatan","fr-provence","jp-kanto","gb-london"][int(x/4.)]
		var w:String=Venue.DISTRICTS[region][0]
		var f:String=Venue.DISTRICTS[region][1]
		edges.append({"x":x,"y":0,"edge":"north","wallStyleId":w,"openingType":"door" if x==17 else "solid"})
		for y in 12:cells.append({"x":x,"y":y,"surfaceId":f})
	view.map_size=Vector2(10,6)
	var panels:=Walls.new()
	view.place_walls(edges,{},panels)
	panels.build(view)
	Tiles.build(view,cells)
	var donor:Node3D=view.library.instantiate(view.ids["oak-plank"])
	var original_floor:ShaderMaterial=donor.find_children("*","MeshInstance3D",true,false)[0].mesh.surface_get_material(0)
	assert(original_floor.resource_name.begins_with("Tile_"))
	donor.free()
	view.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	view.lens.fov=84
	view.lens.position=Vector3(5.,2.6,6.4)
	view.lens.look_at(Vector3(5.,.92,.5))
	view.lens.environment.ambient_light_energy=.76
	view.sunlight.rotation_degrees=Vector3(-37,35,0)
	view.sunlight.shadow_enabled=false
	await shot("room")
	check_contacts(view,original_floor)
	check_catalog_switch()
	view.free()
	var site:=preload("res://scripts/site_editor.gd").new()
	root.add_child(site)
	var palette:=BuilderPalette.new()
	palette.site=site
	palette.size=Vector2(314,820)
	var floors:=[]
	var walls:=[{"id":"painted-plaster","label":"Plaster","costCents":3500}]
	for id:String in Finishes.STYLES:
		if id in Finishes.WALLS:
			walls.append({"id":id,"label":Finishes.WALLS[id][0],"costCents":4200})
		else:
			floors.append({"id":id,"label":Finishes.FLOORS.get(id,"Paver"),"spaceType":"kitchen" if id=="mint-checker" else "dining","costCents":1500})
	palette.content={"furniture":[],"construction":{"surfaces":floors,"wallStyles":walls}}
	palette.tool_selected.connect(site.pick_tool)
	root.add_child(palette)
	palette.choose_group("Walls")
	assert(palette.tiles.size()==walls.size())
	palette.tiles["wall/sage-plaster"].pressed.emit()
	palette.filters.get_child(3).pressed.emit()
	assert(site.brush=="window" and site.brush_id=="sage-plaster")
	palette.tiles["wall/lagoon-zellige"].pressed.emit()
	assert(site.brush=="window" and site.brush_id=="lagoon-zellige")
	await shot("wall-filter")
	palette.choose_group("Floors")
	palette.filters.get_child(3).pressed.emit()
	assert(palette.tiles.keys()==["floor/mint-checker"])
	palette.tiles["floor/mint-checker"].pressed.emit()
	assert(site.brush=="floor" and site.brush_id=="mint-checker")
	await shot("floor-filter")
	palette.free()
	site.free()
	await process_frame
	print("FINISHES OK ",index)
	quit()

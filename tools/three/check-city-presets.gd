extends SceneTree
## A graphics-panel preview on an existing street, without server traffic
## or a simulation tick between preset changes.
const City=preload("res://scripts/city_play.gd")
const Video=City.Video
const PanelView=preload("res://scripts/graphics_panel.gd")

func _initialize() -> void:
	create_timer(10.).timeout.connect(quit.bind(1))
	check.call_deferred()

func parked(city:City,seed:int) -> City.Vehicle:
	var car:=City.Vehicle.new()
	city.district.add_child(car)
	car.park(city.district,city.camera,{"id":str(seed),"paintSeed":seed,"x":50.+seed*4.,"z":40.,"yaw":0.})
	return car

func check_readout(city:City) -> bool:
	var panel:=PanelView.new()
	root.add_child(panel)
	panel.open(false)
	assert(panel.sampling.visible)
	panel.switch("Quality")
	Video.values.fsr=2
	Video.preset("Performance")
	Video.apply_quality(root)
	panel.refresh()
	assert(panel.sampling.text.contains("FSR Quality"))
	assert(panel.rows.scale.value.disabled and panel.rows.aa.value.disabled)
	assert(panel.sampling.position.y>=panel.rows.characters.wrap.get_rect().end.y)
	assert(panel.sampling.get_rect().end.y<=panel.hint.position.y,str([panel.sampling.get_rect(),panel.hint.get_rect()]))
	city.view.size=Vector2i(3840,2160)
	var text:=PanelView.sampling_text(city.view,city.view.size)
	assert(text.contains("2560 × 1440") and text.contains("3840 × 2160"),text)
	Video.values.fsr=0
	Video.preset("High")
	Video.apply_quality(root)
	panel.refresh()
	assert(panel.sampling.text.contains("4× MSAA"))
	assert(panel.rows.aa.value.disabled and not panel.rows.aa.prev.disabled)
	for hint_text:String in [panel.PRESET_HINTS["Ultra RT"],panel.PRESET_HINTS.Performance+" "+panel.temporal_hint()]:
		panel.hint.text=hint_text
		assert(panel.hint.get_line_count()<=panel.hint.get_visible_line_count(),str([hint_text,panel.hint.get_line_count(),panel.hint.get_visible_line_count()]))
	panel.switch("Appearance")
	assert(not panel.sampling.visible)
	city.hide()
	panel.switch("Display")
	assert(not panel.sampling.visible)
	city.show()
	panel.free()
	return true

func check() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Video.preset("Performance")
	Video.apply_quality(root)
	var city:=City.new()
	root.add_child(city)
	city.setup({"video_panel":city},"test",{},"local")
	assert(city.blocked())
	var district:=City.Neighborhood.new()
	city.district=district
	city.view.add_child(district)
	city.camera=Camera3D.new()
	district.add_child(city.camera)
	city.camera.environment=district.exterior
	city.add_child(city.peers)
	city.peers.watch_frontage(city)
	city.walkers.setup(city)
	district.daylight.own_sky=false
	district.daylight_setup()
	var terrain:=City.Terrain.new()
	district.ground=terrain
	district.add_child(terrain)
	var heights:=PackedInt32Array()
	heights.resize(terrain.STRIDE*(terrain.CELLS.y+1))
	var project:={"network":{"nodes":[],"edges":[],"water":[]},"terrain":{"junctionCm":heights},
		"belt":{"waterBeyondM":640.,"lots":[],"outlets":[]},"ordinary":[],"lots":[],"venues":[]}
	terrain.configure(project,{"route":[[0,0],[1,0],[2,0]]},district.paint)
	terrain.install_sun(district.paint,district.daylight,district.sun)
	var tile:=terrain.build_tile(Vector2i.ZERO)
	terrain.tiles[Vector2i.ZERO]=tile
	var zoning:Texture2D=terrain.ground.get_shader_parameter("zoning")
	var sun:=district.daylight.sun
	assert(zoning and tile.material_override==terrain.ground)
	assert(not district.sun.shadow_enabled and terrain.ground.get_shader_parameter("detail_level")==0)

	# Own, test-drive, swap and relinquish cars without losing a passenger's
	# shared pass or adding a second full-screen stroke mesh.
	var original:=parked(city,1)
	var look:City.Look=city.peers.renderer()
	var trial:=parked(city,2)
	assert(original.renderer==look and trial.renderer==look and city.walkers.people.renderer()==look)
	assert(original.exterior.get_meta("coach_material")!=trial.exterior.get_meta("coach_material"))
	var mirrors:=preload("res://scripts/car_mirrors.gd").new()
	trial.add_child(mirrors)
	mirrors._allocate({"lens":city.camera,"vehicle_renderer":trial.renderer,"car_length":trial.size.x})
	var pass_mesh:=look.get_child(0) as MeshInstance3D
	assert(pass_mesh.material_override==look.strokes)
	assert(pass_mesh.layers&city.camera.cull_mask and not (pass_mesh.layers&mirrors.camera.cull_mask))
	trial.free()
	var replacement:=parked(city,3)
	original.free()
	city.create_renderer()
	assert(replacement.renderer==city.vehicle_renderer and city.vehicle_renderer==look)
	replacement.free()
	assert(not look.is_queued_for_deletion() and look==city.peers.renderer())
	assert(city.camera.get_child_count()==1 and look.get_child_count()==1)
	assert(look.get_child(0)==pass_mesh and pass_mesh.material_override==look.strokes)
	var other:=Camera3D.new()
	district.add_child(other)
	assert(City.Vehicle.renderer_for(other)!=look)
	other.free()

	# Exercise both sides of the Forward+ capability gate without a GPU.
	Video.fsr_available=true
	Video.reflection_limit=2
	district.daylight.rain=.7
	for preset:String in ["Ultra","Performance","High"]:
		Video.preset(preset)
		Video.apply_quality(root)
		var shadows:int=Video.values.shadows
		assert(district.sun.shadow_enabled==(shadows>0))
		assert(district.exterior.ssr_enabled==(Video.values.reflections>0))
		assert(look.strokes.get_shader_parameter("street_ink"))
		assert((look.strokes.get_shader_parameter("ray_steps")>0)==(shadows==3))
		assert((look.strokes.get_shader_parameter("occlusion")>0)==(Video.values.lighting>=2))
		assert(is_equal_approx(district.sun.directional_shadow_max_distance,[0.,38.,76.,112.][shadows]))
		for material:ShaderMaterial in [district.paint,terrain.ground]:
			assert(material.get_shader_parameter("sun_maps")==district.sun.shadow_enabled)
			assert(material.get_shader_parameter("bounce_quality")==Video.values.lighting)
			assert(material.get_shader_parameter("detail_level")==Video.values.surfaces)
			assert((material.get_shader_parameter("outdoor_maps")!=null)==(Video.values.surfaces>0))
		assert(terrain.ground.get_shader_parameter("zoning")==zoning)
		assert(terrain.ground.get_shader_parameter("outdoor_maps")==district.paint.get_shader_parameter("outdoor_maps"))
		assert(terrain.tiles.size()==1 and terrain.tiles[Vector2i.ZERO]==tile)
		assert(district.daylight.sun==sun and city.blocked())

	if not check_readout(city):
		quit(1)
		return
	Video.preset("Ultra")
	Video.apply_quality(root)
	assert(district.exterior.ssr_enabled)
	city.camera.rotation.y=.74
	district.tick(Vector2.ZERO,0.,city.camera)
	var direction:=city.camera.basis.inverse()*sun
	assert(direction.is_equal_approx(look.strokes.get_shader_parameter("key_direction")))
	var wet_energy:float=look.strokes.get_shader_parameter("key_energy")
	district.daylight.rain=0.
	terrain.lighting.sync_sun()
	assert(not district.exterior.ssr_enabled and look.strokes.get_shader_parameter("key_energy")>wet_energy)
	district.daylight.daylight=0.
	district.daylight.rain=.7
	Video.fsr_available=false
	terrain.lighting.sync_sun()
	assert(not district.exterior.ssr_enabled and look.strokes.get_shader_parameter("key_energy")==0.)
	assert(look.strokes.get_shader_parameter("occlusion")>0.)
	city.free()
	assert(not is_instance_valid(look))
	print("Live city preset changes updated road surfaces and sun in place, with one camera pass across vehicle swaps.")
	quit()

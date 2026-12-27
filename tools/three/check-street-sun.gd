extends "check-commute-street.gd"
## Exercise the real street, editing one of its streamed blocks in place.
## No viewport readback or GPU is needed for the lighting contracts.
const Video=preload("res://scripts/video_settings.gd")
const Field=preload("res://scripts/street_radiance.gd")

func check_clock(view:Street) -> void:
	var solar=view.sunlight
	var key:DirectionalLight3D=solar.key
	check(key.visible and key.shadow_enabled and key.directional_shadow_max_distance>100.,"Missing daylight shadow range")
	check(key.light_color==Color.BLACK,"Sun spill would double-light room materials on Compatibility")
	check(key.get_parent()==view.district and key.light_cull_mask==Field.LAYER,"Sunlight leaked into the room lighting mask")
	var morning:Vector3=key.basis.z
	var dome:ShaderMaterial=view.street_sky.sky.sky_material
	var cloud_page=dome.get_shader_parameter("cloud_samples")
	check(cloud_page is ImageTexture and cloud_page.get_size()==Vector2(128,128),"Missing cloud samples")
	var clouds:Vector2=dome.get_shader_parameter("drift")
	check(morning.x>.45 and morning.y>.4,"Morning sun in the wrong direction")
	check(morning.is_equal_approx(view.street_sky.sky.sky_material.get_shader_parameter("sun")),"Morning sky and shadow disagree")
	var reflection:=view.lens.basis.inverse()*morning
	solar.update(view,false)
	check(reflection.is_equal_approx(view.vehicle_renderer.strokes.get_shader_parameter("key_direction")),"Wrong camera space contact direction")
	solar.refresh(view,solar.start_ms+4*3600000)
	check(clouds.distance_to(dome.get_shader_parameter("drift"))>.1,"Sky drift did not follow the region")
	check(approx(view.paint.get_shader_parameter("day"),1.) and key.basis.z.y>.91 and abs(key.basis.z.x)<.001,"Noon did not advance with the regional clock")
	check(view.sky_conditions.localTime=="12:00","Wrong time in the shared block")
	solar.refresh(view,solar.start_ms+8*3600000)
	check(key.basis.z.x<-.45,"Afternoon shadows still face west")
	var dry:=key.light_energy
	solar.sync(view,{"hour":16.,"weather":{"cloud":.94,"rain":.9}})
	check(key.light_energy>0. and key.light_energy<dry*.23,"Overcast didn't soften sunlight")
	check(approx(view.asphalt.get_shader_parameter("sun_power"),key.light_energy),"Asphalt lost current weather")
	var indoor:=Transform3D(Basis(Vector3.UP,PI*.5),Vector3(-3.,0.,7.))
	view.align_district(indoor)
	var axes:Basis=dome.get_shader_parameter("sky_axes")
	check((axes*key.global_basis.z).normalized().is_equal_approx(key.basis.z),"Cloud lighting changed at the threshold")
	check(key.global_basis.z.normalized().is_equal_approx(view.street_sky.sky.sky_material.get_shader_parameter("sun")),"Sun turned away from sky through restaurant window")
	view.align_district(Transform3D.IDENTITY)
	solar.sync(view,{"hour":23.,"weather":{"cloud":0.}})
	solar.update(view,false)
	check(not key.visible and key.basis.z.y<0. and approx(view.paint.get_shader_parameter("day"),0.),"Sun remained above the horizon at night")
	check(approx(view.vehicle_renderer.strokes.get_shader_parameter("key_energy"),0.),"Contact sun at night")
	check(approx(solar.hour_at(solar.start_ms+2*3600000),1.),"Clock crossed midnight incorrectly")
	solar.sync(view,{"hour":9.})
	for preset:String in Video.PRESETS:
		Video.preset(preset)
		# No RT device is required to check the shared sunlight contract.
		if preset=="Ultra RT":Video.values.lighting=4
		solar.update(view,true)
		var quality:int=Video.values.shadows
		var distance_m:float=[0.,38.,76.,112.][quality]
		check(key.visible and key.shadow_enabled==(quality>0),preset+" ignored the selected shadow mode")
		check(approx(key.directional_shadow_max_distance,distance_m),preset+" used the wrong shadow reach")
		for material:ShaderMaterial in [view.paint,view.asphalt]:
			check(material.get_shader_parameter("sun_maps")==key.shadow_enabled,preset+" missing shelter fallback")
			check(material.get_shader_parameter("bounce_quality")==Video.values.lighting,preset+" lost the shared street light")
			var reach:Vector2=material.get_shader_parameter("sun_reach")
			check(reach.is_equal_approx(Vector2(.76,1.)*distance_m),preset+" lost the directional fade")

func approx(a:float,b:float) -> bool:
	return abs(a-b)<.0001

func check_field(view:Street) -> void:
	var light=view.sunlight
	var field:Field=light.field
	var count:=0
	for draw:MultiMeshInstance3D in view.district.find_children("*","MultiMeshInstance3D",true,false):
		if draw.material_override!=view.paint:continue
		check(draw.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and (draw.layers&Field.LAYER)!=0,"A street batch didn't cast or receive")
		check(not draw.has_meta(Field.META),"Street retained per-box data")
		count+=1
	check(count>=view.batches.size() and count>5,"Test needs populated blocks")
	check(view.exterior_model.find_children("*","MeshInstance3D",true,false).any(func(n):return n.layers&Field.CAST_ONLY),"Player car doesn't cast a shadow")
	var ground:=false
	for node in view.district.get_children():
		if node is MeshInstance3D and node.material_override==view.asphalt:ground=(node.layers&Field.LAYER)!=0
	check(ground and view.asphalt.get_shader_parameter("bounce_field")==field.texture and view.paint.get_shader_parameter("bounce_field")==field.texture,"Street and building radiance fields differ")
	check(field.map.get_used_rect().has_area(),"No bounce from real street geometry")
	var box:=Street.Block.new()
	box._paint=view.paint
	var key:=Vector2i(29,29)
	var active:=view.batches.duplicate()
	active[key]=box
	var corner:=Vector2(key)*Field.SPAN
	box._box(corner.x+15.,3.,corner.y+15.,8.,6.,8.,"ad5c49")
	box._bake(box)
	field.capture(box,key)
	var p:=Field.offset(key)+Vector2i(24,24)
	var sample:=field.map.get_pixelv(p)
	check(sample.r>sample.g and sample.g>sample.b and abs(sample.a-6./11.)<.01,"Wall paint or height lost in bounce field")
	var start:=Time.get_ticks_usec()
	field.last_upload=0
	field.upload(10,active)
	print("One coalesced light field update, us ",Time.get_ticks_usec()-start)
	check(not field.dirty and field.map.has_mipmaps() and field.last_upload==10,"First bounce upload was delayed")
	field.upload(210,view.batches)
	check(not field.pages.has(Field.offset(key)) and field.map.get_pixelv(p)==Field.EMPTY,"Stale shelter after leaving the district")
	field.capture(box,key)
	box.free()
	box=Street.Block.new()
	field.capture(box,key)
	active[key]=box
	field.upload(211,active)
	check(field.dirty and field.map.get_pixelv(p)==Field.EMPTY,"Removed home left bounce or triggered per-block upload")
	field.upload(410,active)
	check(not field.dirty,"Deferred upload didn't flush")
	box.free()

func run() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Video.preset("Ultra")
	var view:=make(fixture(8.))
	view.activity.set_process(false)
	var fields:=view.paint.shader.get_shader_uniform_list()
	for slot in ["district_sun","bounce_field","bounce_quality","sun_power","sun_maps","sun_reach"]:
		check(fields.any(func(f):return f.name==slot),"Missing district uniform "+slot)
	var sky_fields:Array=view.street_sky.sky.sky_material.shader.get_shader_uniform_list()
	for slot in ["sky_axes","cloud_samples","drift","underside","crest"]:
		check(sky_fields.any(func(f):return f.name==slot),"Missing sky uniform "+slot)
	check(view.vehicle_renderer.strokes.shader.get_shader_uniform_list().any(func(f):return f.name=="key_energy"),"Contact shader failed to compile")
	check_field(view)
	check_clock(view)
	view.free()
	if not errors:print("PASS street daylight, weather, indoor rotation, shadow masks, streaming, indirect light, quality and midnight")
	quit(1 if errors else 0)

extends SceneTree
## Run headless with the staged 3D library. The first lamp is deliberately
## on the kitchen circuit so it cannot stand in for the whole room.
const Video=preload("res://scripts/video_settings.gd")
const RayPass=preload("res://scripts/rt_pass.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var failures:=0

func _initialize() -> void:
	create_timer(12.).timeout.connect(quit.bind(1))
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		failures+=1

func check_fixture(fixture:Node3D,kitchen:bool) -> void:
	var glass:=0
	for part:MeshInstance3D in fixture.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			if part.mesh.surface_get_material(i).resource_name=="Glow":
				glass+=1
				check(part.get_active_material(i)==(room.interiors.kitchen_lens if kitchen else room.interiors.dining_lens),"Wrong circuit for "+fixture.name)
			else:check(not part.get_surface_override_material(i),"Translucent fixture hardware on "+fixture.name)
	check(glass>0,"No diffuser on "+fixture.name)

func walk_pass(level:int,local_time:String) -> void:
	room.light_level=level
	room.preview_dimmer(level)
	room.weather.update(room,{"localTime":local_time})
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	var target:Vector3=room.placed.desk.position+Vector3.UP*.85
	room.lens.look_at_from_position(Vector3(7.,1.65,3.),target)
	room._check_frontage()
	room.hardware.collect_lights(room)
	var selected:=0
	var packed:=0
	var peak:=0.
	var color_changed:=false
	var elapsed:=0
	var anchor:float=room.lens.environment.ambient_light_energy
	var tint:Color=room.lens.environment.ambient_light_color
	var low:bool=Video.values.lighting==0
	check(anchor>=(.47 if low else .24) and tint.r>.87,"Insufficient indoor light at "+local_time)
	if level==2:check(anchor>=(.57 if low else .30),"Missing kitchen working fill")
	var host_energy:float=room.house_lights[0].light_energy
	for i in 720:
		# Four seconds shifting weight on the pass, then two full trips
		# into the kitchen and back. Walk at 4 m/s and pause at each end.
		var x:=7.+.13*sin(i*TAU/60.)
		if i>=240:
			var phase:float=(i-240)%240/60.
			if phase<1.5:x=7.+2.*clampf(phase*2.,0.,1.)
			elif phase<3.5:x=9.-4.*clampf(phase-1.5,0.,1.)
			else:x=5.+4.*(phase-3.5)
		room.lens.look_at_from_position(Vector3(x,1.65,3.),target)
		var eye:Vector3=room.fixture_shadows.last_eye
		var start:=Time.get_ticks_usec()
		room._check_frontage(1./60.)
		if room.hardware.collect_lights(room):packed+=1
		elapsed+=Time.get_ticks_usec()-start
		if room.fixture_shadows.last_eye!=eye:selected+=1
		var fill:float=room.lens.environment.ambient_light_energy
		peak=maxf(peak,absf(fill-anchor))
		color_changed=color_changed or room.lens.environment.ambient_light_color!=tint
	print("Kitchen pass 720 frames, lighting ",Video.values.lighting,", ",local_time,", dimmer ",level,", max exposure change ",peak,", fixture selections ",selected,", lamp packs ",packed,", sampling us ",elapsed)
	check(peak==0. and not color_changed and room.house_lights[0].light_energy==host_energy,"Crossing the pass relit the host stand")
	check(selected<=32 and packed==0,"Crossing the pass kept reselecting or repacking fixed lamps")
	room.refresh_lighting()
	check(room.lens.environment.ambient_light_energy==anchor and room.lens.environment.ambient_light_color==tint,"Refreshing the same settings changed the light")

func ray_parameters() -> void:
	# Exercise the actual buffer layout without a GPU or an RT driver.
	for i in RayPass.MAX_LIGHTS+8:
		room._downlight(Vector3(.5+i%13,2.5,.25+floorf(i/13.)*.75),Color.WHITE,1.5,3.,55.)
	var sampler=room.hardware
	room.lens.position=Vector3(6.96,1.65,3.)
	check(sampler.collect_lights(room) and sampler.lamps.size()==RayPass.MAX_LIGHTS*RayPass.LIGHT_FLOATS,"Oversized light buffer")
	var effect:=RayPass.new()
	effect.update_lights(5,.16,sampler.lamps,false,Vector3.UP,Color.WHITE,Vector3.ONE)
	var full:=effect.view_parameters()
	var header:=RayPass.HEADER*4
	check(full.slice(header)==sampler.lamps.to_byte_array() and full.decode_float(33*4)==RayPass.MAX_LIGHTS,"Missing lamp payload")
	room.lens.position.x=7.04
	check(not sampler.collect_lights(room),"Crossing an integer coordinate reshuffled the closest lamps")
	effect.update_fill(.29)
	var camera:=effect.view_parameters()
	check(camera.size()==header and is_equal_approx(camera.decode_float(34*4),.29) and camera.decode_float(33*4)==RayPass.MAX_LIGHTS,"Fill update retransmitted fixed lamps or lost ambient")
	room.lens.position.x+=1.5
	check(sampler.collect_lights(room),"Walking past the capped set kept distant fixtures")
	effect.update_lights(5,.29,sampler.lamps,true,Vector3.UP,Color.WHITE,Vector3.ONE)
	var next:=effect.view_parameters()
	check(next.slice(header)!=full.slice(header) and next.decode_float(35*4)==1.,"New selection or mirror state missing from buffer")
	effect.update_lights(1,.57,PackedFloat32Array(),false,Vector3.UP,Color.WHITE,Vector3.ONE)
	check(effect.view_parameters().decode_float(33*4)==0.,"Dark room still traced stale lights")
	effect.release()

func run() -> void:
	Video.values={"fps":60,"vsync":false,"lighting":3,"shadows":3,"reflections":0}
	room.playable=true
	root.add_child(room)
	room.set_process(false)
	room.eye_level(true)
	var layout:={"width":28,"height":15,"walls":[],"cells":[],"objects":[],
		"lightSwitch":{"x":0,"y":3,"dx":1,"dy":0},
		"floorTypes":{"quarry-tile":"kitchen","oak-plank":"dining"}}
	for x in layout.width:
		for y in layout.height:
			# Repainted dining room, with deliberately stale structural tags.
			var surface:="quarry-tile" if x>=14 else "oak-plank"
			if x==4 and y==3:surface="outdoor-paver"
			layout.cells.append({"x":x,"y":y,"roomTag":"dining","surfaceId":surface})
	for offset in [14,0]:
		for item in [["pendant-light",1,1],["range",6,5],["bar-well",3,11]]:
			layout.objects.append({"id":item[0]+str(offset),"definitionId":item[0],"x":offset+item[1],
				"y":item[2],"rotation":90 if item[0]=="range" else 0})
	room.stage(layout)
	check(is_instance_valid(room.interiors.kit) and room.interiors.kit.position.y>room.interiors.dimmer.get_parent().position.y,"Kit missing above light switch")
	var lights:=room.overhead.duplicate()
	var panels:=0
	for lamp in lights:
		if lamp.position.x>=7. and lamp.position.y>2.4:
			panels+=1
			check(lamp.light_energy>=3. and lamp.spot_range>=4. and lamp.spot_angle>=60.,"Kitchen worktops have poor direct coverage")
	check(panels>=4,"Missing work lights")
	var shadow:=room.shadow_owner
	check(shadow!=null and lights.size()>8,"Missing fixtures or local shadow")
	check(lights[0].position.x>7. and lights[1].position.x<7.,"Missing purchased pendants")
	for level in [0.,.4,1.,1.5,2.,0.]:
		room.preview_dimmer(level)
		room.hardware.collect_lights(room)
		var feed:PackedFloat32Array=room.hardware.lamps
		var traced:=0
		for i in range(0,feed.size(),12):
			if feed[i]<7. or feed[i+1]<2.4 or feed[i+3]<4.:continue
			check(feed[i+7]<=.501 and feed[i+4]>1.,"Kitchen cone too dark or narrow in ray tracing buffer")
			traced+=1
		check(traced>=4,"Ray tracing missed the overhead work lights")
		check(not room.hardware.collect_lights(room),"Identical ray lighting rebuilt")
		check(is_equal_approx(room.interiors.dining_lens.get_shader_parameter("power"),room.house_gain),"Dining glass missed dimmer")
		check(room.interiors.kitchen_lens.get_shader_parameter("power")==1.,"Kitchen glass dimmed")
		check(is_equal_approx(room.interiors.dimmer.position.y,-.073+.053*level),"Switch stopped tracking")
		for lamp in lights:
			var kitchen:bool=lamp.position.x>=7.
			var expected:float=lamp.get_meta("base_energy")*(1. if kitchen else room.house_gain)
			check(is_equal_approx(lamp.light_energy,expected),"Wrong output at "+str(lamp.position))
			check(lamp.position.x!=2. or lamp.position.z!=1.5,"Outdoor paver got an automatic ceiling panel")
		check(room.overhead==lights and room.shadow_owner==shadow,"Dragging rebuilt lights or moved a shadow")
	var art:=room.interiors
	var glass_count:=0
	for node:MeshInstance3D in art.high.find_children("*","MeshInstance3D",true,false):
		var panel:bool=node.mesh==art.meshes.KitchenDiffusers
		if not panel and node.mesh not in [art.meshes.Diffusers,art.meshes.TaskLight,art.meshes.FrostedGlass]:continue
		var white:bool
		if node.mesh==art.meshes.FrostedGlass:
			var lens:=node.get_active_material(0) as ShaderMaterial
			check(lens and lens.shader==preload("res://scripts/lamp_shade.gdshader"),"Opaque dining globe")
			white=lens==art.kitchen_lens
		else:white=node.get_active_material(0).albedo_color==Color.WHITE
		check(white==(panel or node.position.x>=7.),"Wrong visible brightness on "+node.name)
		glass_count+=1
	check(glass_count==8,"Expected two diffuser groups, two hood lights and four bar pendants")
	for offset in [14,0]:
		check_fixture(room.placed["pendant-light"+str(offset)],offset==14)
		art._sconce(Vector3(offset*.5+.3,1.8,.3),0.)
		var glass:=art.high.get_child(-1).get_node("MilkGlass") as MeshInstance3D
		check(glass.get_active_material(0)==(art.kitchen_lens if offset else art.dining_lens),"Sconce on wrong circuit")
		var strip:ShaderMaterial=room.placed["bar-well"+str(offset)].material_overlay
		check(is_equal_approx(strip.get_shader_parameter("power"),1. if offset else room.house_gain),"Counter strip on wrong circuit")
	# Inspect lamp data before it reaches the steel shader. A change in house
	# brightness must invalidate it even in an empty room.
	var trace:=room.reflections
	trace.enable(room,true)
	for level in [0.,2.,1.]:
		room.preview_dimmer(level)
		trace.update(room,.2)
		for i in 2:
			var at:Vector3=lights[i].position
			var rgb:=trace.frame.get_pixel(int(at.x*trace.GRID),int(at.z*trace.GRID)+trace.bounds.size.y)
			check(absf(rgb.r-(1. if i==0 else room.house_gain))<.005,"Stale reflection for lamp "+str(i))
	trace.disable()
	room.light_level=0
	Video.values.lighting=0
	room.refresh_lighting()
	check(not room.shadow_owner and room.overhead.all(func(l):return not l.visible),"Lowest quality enabled local lighting")
	check(room.lens.environment.ambient_light_energy>.47,"Kitchen missing low quality fill")
	Video.values.lighting=2
	room.refresh_lighting()
	check(is_equal_approx(lights[0].light_energy,2.15) and lights[1].light_energy<2.15,"Quality change reset the dimmer")
	layout.floorTypes["quarry-tile"]="dining"
	room.stage(layout)
	check_fixture(room.placed["pendant-light14"],false)
	check(room.overhead[0].light_energy<2.15,"Floor finish change did not reassign the lamp")
	# Look at one physical host stand from both sides of the pass.
	layout.floorTypes["quarry-tile"]="kitchen"
	layout.objects=[{"id":"desk","definitionId":"host-stand","x":4,"y":1,"rotation":90}]
	room.stage(layout)
	for mode in [3,2,1,0]:
		Video.values.lighting=mode
		Video.values.shadows=mode
		room.refresh_lighting()
		walk_pass(0,"00:30")
		var dim:=room.lens.environment.ambient_light_energy
		room.preview_dimmer(1.)
		var soft:=room.lens.environment.ambient_light_energy
		walk_pass(2,"12:30")
		var bright:=room.lens.environment.ambient_light_energy
		check(dim<soft and soft<bright and dim<bright*.85,"Weak dining dimmer on lighting tier "+str(mode))
	Video.values.lighting=2
	Video.values.shadows=3
	room.refresh_lighting()
	# The host light follows the desk in X/Z but stays on the ceiling.
	check(room.interiors.pendants.size()==1 and is_equal_approx(room.interiors.pendants[0].y,2.165),"Host pendant moved with the worktop")
	layout.objects.append({"id":"owned","definitionId":"essential-acoustic-light","x":4,"y":1,"rotation":0})
	room.stage(layout)
	check(room.interiors.pendants.is_empty(),"Duplicate host pendant")
	check_fixture(room.placed["owned"],false)
	check(room.overhead[0].position.y>1.87 and room.overhead[0].position.y<2.,"Hanging lamp at face height")
	ray_parameters()
	room.queue_free()
	await process_frame
	if not failures:print("PASS Kitchen lights, bulbs, bar strips, house switch, fixture budget and floor changes")
	quit(1 if failures else 0)

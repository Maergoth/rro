extends "check-relay.gd"
## Matched player views in an isolated district. No network or pointer input.
## With approval, supply an output directory and preset after --.
const Kit=preload("res://scripts/relay_fittings.gd")

func cross_district(b:Street) -> void:
	# Sweep the approach in both directions. Compare the weight actually
	# sent to the sky, including a trip into the ordinary neighborhood.
	var previous:=0.
	var intervals:=PackedInt64Array()
	b.sunlight.sync(b,{"hour":14.25,"weather":{"cloud":.16,"rain":0.}})
	b.sunlight.next_sample=Time.get_ticks_msec()+120000
	var cell:=Vector2(Street.Preparation.cell(relay))+Vector2(.5,.5)
	for i in range(-70,71):
		b.position_2d=cell*Street.BLOCK-Vector2(17.,28.+absf(i))
		b.lens.position=Vector3(b.position_2d.x,Street.Walking.EYE,b.position_2d.y)
		b.lens.look_at(b.lens.position+Vector3(.045,.19,1.))
		b.sunlight.update(b,false)
		var weight:float=b.street_sky.sky.sky_material.get_shader_parameter("relay_sky")
		check(absf(weight-previous)<.038 and (weight-previous)*i<=0.,"Discontinuous cloud cover on approach")
		if i==0:check(weight==1.,"Under Relay clouds")
		if absi(i)==70:check(weight==0.,"Ordinary district sky restored")
		previous=weight
		var start:=Time.get_ticks_usec()
		await process_frame
		if absi(i)<65:intervals.append(Time.get_ticks_usec()-start)
	intervals.sort()
	print("Boundary p95/max ms ",intervals[122]*.001," / ",intervals[-1]*.001)

func approach(b:Street) -> void:
	# Fixed timestep on a real cockpit and chassis. Coast to the open
	# island from the street without accepting any desktop input.
	b.sunlight.sync(b,{"hour":14.25,"weather":{"cloud":.16,"rain":0.}})
	b.parking={"x":relay.x-3.7,"z":relay.z-9.8,"yaw":PI,"kind":"street"}
	b.board()
	check(not b.street_sky.ssr_enabled,"Dry drive disables the wet reflection pass")
	b.veil.hide()
	if b.arrival:b.arrival.custom_step(2.)
	b.focused=false
	b.speed=6.96
	for i in 24:await process_frame
	var intervals:=PackedInt64Array()
	var t:=Time.get_ticks_usec()
	for i in 120:
		b.drive(Vector2.ZERO,1./60.)
		b.update_camera(1./60.)
		b.sunlight.update(b,false)
		await process_frame
		var now:=Time.get_ticks_usec()
		intervals.append(now-t)
		t=now
	intervals.sort()
	print("Driving p50/p95/max ms ",intervals[59]*.001," / ",intervals[113]*.001," / ",intervals[119]*.001,
		" travelled ",b.position_2d.y-relay.z+9.8)
	check(absf(b.position_2d.y-relay.z)<1.,"Car reaches the island")
	await shot("driver")

func difference(before:Image,label:String,minimum:float=.004) -> void:
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var after:=root.get_texture().get_image()
	var changed:=0
	var samples:=0
	for y in range(0,before.get_height(),4):
		for x in range(0,before.get_width(),4):
			var a:=before.get_pixel(x,y)
			var b:=after.get_pixel(x,y)
			if maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))>.04:changed+=1
			samples+=1
	print(label," pixel coverage ",100.*changed/samples,"%")
	check(changed>samples*minimum,label+" has no visible effect")

func prepare_art() -> void:
	var started:=Time.get_ticks_usec()
	Kit.prepare()
	preload("res://scripts/street_sun.gd").prepare_banks()
	print("Shared station prep ms ",(Time.get_ticks_usec()-started)*.001)

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var render:=DisplayServer.get_name()!="headless"
	var b:=await prepare_street(prepare_art)
	if not b:return
	var main:=b.batches[Street.Preparation.cell(relay)] as Street.Block
	check(main.station and main.station.handles.size()==4,"Missing live dispensers")
	check(main.station.actor and main.station.actor.has_meta(&"street_light"),"Market clerk ready with local lighting")
	var views:=[
		["street",Vector3(-12.62,Street.Walking.EYE,-6.74),Vector3(.39,.185,1.)],
		["sidewalk",Vector3(-14.7,Street.Walking.EYE,-2.21),Vector3(.46,-.64,2.99)],
		["portrait",Vector3(-14.63,Street.Walking.EYE,-.21),Vector3(.39,-.15,.99)],
		["townhouse",Vector3(-15.,Street.Walking.EYE,28.),Vector3(5.,1.36,9.)],
		["porch",Vector3(-11.46,Street.Walking.EYE,33.45),Vector3(1.13,.32,3.18)],
		["fascia",Vector3(-7.61,Street.Walking.EYE,-6.49),Vector3(.82,2.961,2.29)],
		["avenue",Vector3(-16.35,Street.Walking.EYE,1.5),Vector3(-.67,.127,1.)],
		["houses",Vector3(-22.72,Street.Walking.EYE,-12.22),Vector3(-.63,.189,1.)],
		["garden",Vector3(-13.86,Street.Walking.EYE,7.47),Vector3(-.5,.253,1.)],
		["sky",Vector3(-17.4,Street.Walking.EYE,4.18),Vector3(-.42,.61,1.)],
		["road",Vector3(-18.2,Street.Walking.EYE,-72.),Vector3(.06,.003,1.)],
		["sign",Vector3(-12.1,Street.Walking.EYE,-5.04),Vector3(.083,.71,1.)],
		["pump",Vector3(-2.6,Street.Walking.EYE,-1.48),Vector3(1.,-.205,.29)],
		["shop",Vector3(-3.3,Street.Walking.EYE,5.7),Vector3(.26,.002,1.)],
		["counter",Vector3(.13,Street.Walking.EYE,12.04),Vector3(-.047,-.092,1.)],
		["return",Vector3(2.,Street.Walking.EYE,12.15),Vector3(-.29,-.09,-1.)],
		["cloudy",Vector3(-17.4,Street.Walking.EYE,4.18),Vector3(-.42,.61,1.)],
		["sunset",Vector3(-17.4,Street.Walking.EYE,4.18),Vector3(-1.,.38,-.16)],
		["morning",Vector3(-12.62,Street.Walking.EYE,-6.74),Vector3(.39,.185,1.)],
		["night",Vector3(-12.62,Street.Walking.EYE,-6.74),Vector3(.39,.185,1.)],
		["rain",Vector3(-9.,Street.Walking.EYE,-8.25),Vector3(.6,-.075,1.)],
		["wet_market",Vector3(-8.6,Street.Walking.EYE,4.6),Vector3(1.,-.32,.56)]]
	for view in views:
		if view[0]=="cloudy":
			# A weather-only sync normally includes elapsed time. Resample
			# at exactly the same instant as the light-cloud comparison.
			b.sky_conditions.weather={"cloud":.52,"rain":0.}
			b.sunlight.refresh(b,b.sunlight.start_ms)
		if view[0]=="sunset":b.sunlight.sync(b,{"hour":17.72,"weather":{"cloud":.26,"rain":0.}})
		if view[0]=="morning":b.sunlight.sync(b,{"hour":8.25,"weather":{"cloud":.16,"rain":0.}})
		if view[0]=="night":b.sunlight.sync(b,{"hour":21.5})
		if view[0]=="wet_market":b.sunlight.sync(b,{"hour":18.06})
		if view[0]=="rain":b.sunlight.sync(b,{"hour":16.25,"weather":{"cloud":.88,"rain":.94}})
		b.lens.position=Vector3(relay.x,0.,relay.z)+view[1]
		b.lens.look_at(b.lens.position+view[2])
		b.position_2d=Vector2(b.lens.position.x,b.lens.position.z)
		# Each weather change above refreshes the light. Hold that sample
		# during stills so exporting PNGs can't advance shadows or clouds.
		b.sunlight.next_sample=Time.get_ticks_msec()+120000
		b.sunlight.update(b,false)
		if render:
			if view[0]=="street":
				for i in 36:await process_frame
				if "profile" in args:await survey(b.stage,"Street")
			if view[0]=="wet_market" and "profile" in args:await survey(b.stage,"Wet")
			await shot(view[0])
			# Record the visible view before the lighting probes alter it.
			print(view[0]," draws ",b.stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
				" triangles ",b.stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
			var windows=main.station.windows
			if view[0]=="road":check(not windows.active,"Distant shop does not render a reflection")
			if Display.values.reflections==0:
				check(not main.station.runoff.capture and not windows.capture,"No reflection textures when disabled")
			if view[0]=="shop" and Display.values.reflections>0:
				check(windows.active and is_instance_valid(windows.capture),"Visible storefront has a clipped reflection")
			if view[0]=="return" or Display.values.reflections==0:
				check(not windows.active,"No hidden storefront reflection")
			if "profile" in args:
				if view[0]=="sidewalk" and b.sunlight.key.shadow_enabled:
					var before:=root.get_texture().get_image()
					var modes:={}
					for part:MeshInstance3D in b.activity.walkers.back().node.find_children("*","MeshInstance3D",true,false):
						modes[part]=part.cast_shadow
						part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					await difference(before,"Walker shadow",.00008)
					await shot("sidewalk_without_shadow")
					for part:MeshInstance3D in modes:part.cast_shadow=modes[part]
				if view[0]=="sky":
					var before:=root.get_texture().get_image()
					b.sunlight.weather.sky.set_shader_parameter("relay_sky",0.)
					await difference(before,"Cloud relief",.01)
					b.sunlight.weather.sky.set_shader_parameter("relay_sky",1.)
				if view[0] in ["fascia","sign"]:
					var before:=root.get_texture().get_image()
					main._paint.set_shader_parameter("letter_contact",0.)
					await difference(before,view[0]+" letter AO",.0002)
					await shot(view[0]+"_without_ao")
					main._paint.set_shader_parameter("letter_contact",1.)
				if view[0]=="street" and b.sunlight.key.shadow_enabled:
					var before:=root.get_texture().get_image()
					b.sunlight.key.shadow_enabled=false
					await difference(before,"Directional shadows")
					b.sunlight.key.shadow_enabled=true
				if view[0]=="wet_market" and Display.values.reflections>0:
					check(b.street_sky.ssr_enabled,"Wet drive shows scene reflections")
					check(main.station.runoff.active,"Wet apron capture active")
				if view[0]=="wet_market" and b.street_sky.ssr_enabled:
					var before:=root.get_texture().get_image()
					b.street_sky.ssr_enabled=false
					main.station.runoff.panes[0].hide()
					await difference(before,"Wet pavement")
				if view[0]=="shop" and windows.active:
					var before:=root.get_texture().get_image()
					windows.film.set_shader_parameter("reflected",false)
					await difference(before,"Glass reflection")
					windows.film.set_shader_parameter("reflected",true)
		else:await process_frame
	if render and "profile" in args:
		await cross_district(b)
		await approach(b)
		check(not main.station.runoff.active and not main.station.runoff.capture,"Dry apron releases reflection")
	b.free()
	await process_frame
	quit(int(not errors.is_empty()))

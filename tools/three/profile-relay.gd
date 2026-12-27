extends "check-commute-street.gd"
## Stable camera, fixtures and timers for comparing with older revisions.
## Supply the same script to both projects. Never read player preferences.
const Display=preload("res://scripts/video_settings.gd")
var relay:={"kind":"fuel","id":"fuel-0","name":"Fuel & charge · Central","branchName":"Central","x":180.,"z":210.,
	"facing":-1,"lit":true,"mine":false,"accessible":true,"stories":1,"style":2,"area":"city"}

func survey(view:SubViewport,label:String,frames:=120) -> void:
	var intervals:=PackedInt64Array()
	var times:=PackedFloat64Array()
	var rid:=view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for i in 24:await process_frame
	var last:=Time.get_ticks_usec()
	for i in frames:
		await process_frame
		var now:=Time.get_ticks_usec()
		intervals.append(now-last)
		last=now
		times.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	intervals.sort()
	times.sort()
	var mid:=ceili(frames*.5)-1
	var tail:=ceili(frames*.95)-1
	print(label," p50/p95/max ms ",intervals[mid]*.001," / ",intervals[tail]*.001," / ",intervals[-1]*.001,
		" district GPU p50/p95 ms ",times[mid]," / ",times[tail])
	RenderingServer.viewport_set_measure_render_time(rid,false)

func passerby(b:Street) -> void:
	var people:=b.activity
	var outfit:=people.Appearance.employee("Sam","server")
	outfit.merge({"primary":"671529","secondary":"f7e9d2","head":10,"hair":13,"hair_primary":"502913","hair_secondary":"733f27","tone":4,"top":8,"casual":true,"legs":1,"shoes":1,"apron":2,"tray":false,"towel":false},true)
	people.next_look=outfit
	people.next_parts=people.Actor.outfit(outfit)
	people.outfit=people.Import.new(people.next_parts)
	while not people.wardrobe_ready(true):await process_frame
	people.ready_walkers.push_front(people.make_walker())
	people.rng.seed=142
	people.add_one(people.walkers,true)
	var actor=people.walkers.back().node
	actor.position=Vector3(relay.x-14.24,.008,relay.z+.78)
	actor.rotation.y=PI-.12
	if people.has_method("pose_walker"):people.call("pose_walker",actor,3.38,1.)
	else:actor.pose(1,3.38,1.)
	actor.show()

func prepare_street(prepare:Callable=Callable()) -> Street:
	var args:=OS.get_cmdline_user_args()
	var preset:=args[1] if args.size()>1 else "High"
	var render:=DisplayServer.get_name()!="headless"
	if render:
		root.unfocusable=true
		root.position=Vector2i(-25000,-25000)
		root.gui_disable_input=true
		print("Check view ",output," ",root.unfocusable," ",root.position," ",DirAccess.dir_exists_absolute(output))
	if render and (output.is_empty() or not root.unfocusable or root.position.x>-10000 or not DirAccess.dir_exists_absolute(output)):
		quit(1)
		return null
	root.disable_3d=true
	seed(73921)
	Street.Bindings.apply(Street.Bindings.defaults())
	Display.read_preferences(ConfigFile.new(),root)
	Display.preset(preset)
	# Appearance is independent of the quality preset. Keep manufactured
	# silhouette highlights off without changing the player's saved setup.
	Display.values.rim=0
	if "uncapped" in args:
		Display.values.vsync=false
		Display.values.fps=0
	Display.apply_quality(root)
	if render and "uncapped" in args:
		check(Engine.max_fps==0 and DisplayServer.window_get_vsync_mode()==DisplayServer.VSYNC_DISABLED,"Frame pacing still active")
	check(Engine.get_meta("rro_video").rim==0,"Comparison must run without rim lighting")
	var data:=fixture(14.25)
	# Move the reusable street fixture inland onto the surveyed city grid.
	# Its default cell backs onto water in this region.
	relay.branchName="Southeast"
	data.places.append(relay)
	for chunk in data.chunks:
		chunk.x+=8
		chunk.z+=5
		for lot in chunk.buildings:
			if lot.z in [210,230,250]:
				lot.dwelling=true
				lot.stories=2
			lot.x+=1280
			lot.z+=800
	for place in data.places:
		place.x+=1280
		place.z+=800
	# Optional in-memory district from relay-district.mjs. Keep the seed,
	# person, weather and camera fixed while replacing all of the parcels.
	var site:=OS.get_environment("RRO_RELAY_DISTRICT")
	if not site.is_empty():
		var district=JSON.parse_string(FileAccess.get_file_as_string(site))
		if not district is Dictionary or district.get("origin",{}).get("kind")!="fuel" or district.get("regionId")!=data.regionId:
			push_error("Invalid Relay district")
			quit(1)
			return null
		data.merge(district,true)
		relay=data.origin
		print("District branch ",relay.branchName," ",relay.x,", ",relay.z)
	data.weather={"cloud":.16,"rain":0.}
	data.vehicle="vintage-station-wagon-00"
	data.parking={"x":relay.x-23.15,"z":relay.z+14.82,"yaw":0.,"kind":"street"}
	if prepare.is_valid():prepare.call()
	var b:=make(data)
	b.set_process_input(false)
	b.activity.set_process(false)
	b.hud.hide()
	b.veil.hide()
	b.prepare_driver(true)
	await passerby(b)
	b.position_2d=Street.point(relay)+Vector2(-12.62,-6.74)
	var main:=b.batches[Street.Preparation.cell(relay)] as Street.Block
	check(main.station!=null,"Missing station")
	for i in 600:
		if main.station.actor and main.station.actor.visible:break
		await process_frame
	check(main.station.actor and main.station.actor.visible,"Market clerk ready")
	print("Relay ",Display.current_preset()," ",Display.values," viewport ",b.stage.size," scale ",b.stage.scaling_3d_scale)
	return b

func run() -> void:
	var b:=await prepare_street()
	if not b:return
	b.lens.position=Vector3(relay.x,0.,relay.z)+Vector3(-12.62,Street.Walking.EYE,-6.74)
	b.lens.look_at(b.lens.position+Vector3(.39,.185,1.))
	var solar=b.get("sunlight")
	if solar:
		solar.next_sample=Time.get_ticks_msec()+120000
		solar.update(b,false)
	print("Camera ",b.lens.position," ",b.lens.basis.z," fov ",b.lens.fov)
	if DisplayServer.get_name()!="headless":
		# Let clock speeds settle, especially for fast uncapped runs.
		var ready:=Time.get_ticks_msec()+1500
		while Time.get_ticks_msec()<ready:await process_frame
		for i in 3:await survey(b.stage,"Street",360)
		print("street draws ",b.stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			" triangles ",b.stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
		await shot("street")
	b.free()
	await process_frame
	quit(int(not errors.is_empty()))

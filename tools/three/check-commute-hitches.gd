extends "check-commute-street.gd"
## Isolated, fixed-route capture. No account, network or keyboard input.
var peaks:={}
var draw_start:=0
var draw_end:=0
const Loading=preload("res://scripts/room_loading.gd")

func on_pre_draw() -> void:
	draw_start=Time.get_ticks_usec()

func on_post_draw() -> void:
	draw_end=Time.get_ticks_usec()

func measure() -> void:
	for key in Street.Hitches.stages:
		peaks[key]=maxf(peaks.get(key,0.),snappedf(Street.Hitches.stages[key]*.001,.001))

func run() -> void:
	if not configure_benchmark():return
	var data:=fixture(8.)
	data.width=480
	data.depth=400
	data.destination=cafe
	cafe.x=390
	cafe.z=230
	var b:=Offline.new()
	root.add_child(b)
	# A regular trip follows the character screen. Measure and report the
	# first program creation separately so this cost cannot disappear.
	var intro:=Street.Look.new()
	root.add_child(intro)
	var cold_start:=Time.get_ticks_usec()
	intro.shaders()
	print("First cel shader setup ",snappedf((Time.get_ticks_usec()-cold_start)*.001,.01)," ms")
	intro.free()
	# Compare direct cold launches with a normal transition from an
	# already running title screen. Keep both measurements available.
	if "--warm-start" in OS.get_cmdline_user_args():
		for frame in 10:await process_frame
	RenderingServer.frame_pre_draw.connect(on_pre_draw)
	RenderingServer.frame_post_draw.connect(on_post_draw)
	# Observe the frame before the logger clears stage counters.
	process_frame.connect(measure)
	var frames:=[]
	var crossings:=[]
	b.moved.connect(func(x,z):
		crossings.append(Vector2(x,z))
		b.update_chunks(data))
	var t:=Time.get_ticks_usec()
	if "--sync" in OS.get_cmdline_user_args():b.setup(data)
	elif not await b.load_download(data):
		quit(1)
		return
	if b.load_times.has("prebuilt_blocks"):
		check(not b.driving and not b.cockpit.visible and b.exterior_model.visible,"Parked setup changed boarding state")
		check(b.activity.cars.is_empty() and b.activity.walkers.is_empty(),"Staging advanced the traffic simulation")
		check(b.load_times.prebuilt_cars<=b.activity.counts.x and b.load_times.prebuilt_walkers<=b.activity.counts.y,"Preloading exceeded local density")
		for item in b.activity.ready_cars:check(not item.node.visible,"A reserve car leaked into the street")
		for person in b.activity.ready_walkers:check(not person.visible,"A reserve walker leaked into the street")
		if DisplayServer.get_name()!="headless":
			check(b.load_times.get("cabin_preview",false),"The nearby cabin was not drawn under cover")
	var prefs:Dictionary=Engine.get_meta("rro_video",{})
	if "--sync" not in OS.get_cmdline_user_args() and int(prefs.get("surfaces",2))>=2 and int(prefs.get("characters",2))>=2:
		check(Street.Preparation.Normals.current(Street.Preparation.Normals.ACTOR)!=null,"First driver still needs to decode normal maps")
	b.activity.rng.seed=194
	# Use a deterministic camera path across several blocks and a chunk edge.
	b.set_process(false)
	# Reproduce the same traffic and spawn cadence at any display cap.
	b.activity.set_process(false)
	var setup_ms:=(Time.get_ticks_usec()-t)*.001
	var warm_peak:=0.
	var warm_frame:=-1
	var warm_cpu:=0.
	var warm_scripts:=[]
	var warm_samples:=[]
	var warm_pipelines:=Loading.pipeline_count()
	for i in 45:
		var warm_start:=Time.get_ticks_usec()
		var build_step:int=b.cockpit.cabin_view.build_step if b.building_cabin else -1
		b.prepare_driver()
		var ready_at:=Time.get_ticks_usec()
		b.stream()
		var blocks_at:=Time.get_ticks_usec()
		b.activity._process(1./60.)
		var finished:=Time.get_ticks_usec()
		var cpu:=(finished-warm_start)*.001
		warm_scripts.append(cpu)
		await process_frame
		var elapsed:=(Time.get_ticks_usec()-warm_start)*.001
		var pipelines:=Loading.pipeline_count()
		warm_samples.append([i,elapsed,cpu,build_step,(ready_at-warm_start)*.001,(blocks_at-ready_at)*.001,
			(finished-blocks_at)*.001,(draw_end-draw_start)*.001 if draw_start>warm_start else 0.,pipelines-warm_pipelines])
		warm_pipelines=pipelines
		if elapsed>warm_peak:
			warm_peak=elapsed
			warm_frame=i
			warm_cpu=cpu
	RenderingServer.frame_pre_draw.disconnect(on_pre_draw)
	RenderingServer.frame_post_draw.disconnect(on_post_draw)
	warm_scripts.sort()
	print("Parked warmup peak ",snappedf(warm_peak,.01)," ms on frame ",warm_frame," scripts ",warm_cpu," ms")
	print("Parked script ms p50 ",warm_scripts[22]," p95 ",warm_scripts[42]," max ",warm_scripts.back())
	print("Parked samples [frame, elapsed ms, script ms, cabin step, driver ms, block ms, actors ms, draw+present ms, pipelines] ",JSON.stringify(warm_samples))
	var board_started:=Time.get_ticks_usec()
	b.board()
	check(not b.activity.actor_pages,"Initial street map references survived driver setup")
	print("Parked load ",snappedf(setup_ms,.01)," ms, board ",snappedf((Time.get_ticks_usec()-board_started)*.001,.01)," ms, work ",b.load_times)
	var prior:=Time.get_ticks_usec()
	var probes:=0
	var peak_contact:=0
	for i in 600:
		b.position_2d=Vector2(170.+i*.30,161.7)
		b.yaw=-PI*.5
		b.speed=18.
		b.car.position=Vector3(b.position_2d.x,0.,b.position_2d.y)
		b.car.rotation.y=b.yaw
		b.stream()
		b.activity._process(1./60.)
		# Use the same movement substeps as real driving. Count hits but
		# retain the route so the chunk crossing always remains comparable.
		var start:=Time.get_ticks_usec()
		for distance in [.2,.3]:
			if b.contacts.contact(b,b.position_2d+Vector2.RIGHT*distance,b.yaw):probes+=1
		peak_contact=maxi(peak_contact,Time.get_ticks_usec()-start)
		b.update_camera(1./60.)
		b.hud.refresh(1./60.)
		await process_frame
		if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		var elapsed:=(now-prior)*.001
		prior=now
		if i>0:frames.append(elapsed)
		else:print("First drive interval ",snappedf(elapsed,.01)," ms")
	frames.sort()
	print("Street frames in ms p50 ",frames[299]," p95 ",frames[569]," p99 ",frames[593]," max ",frames.back()," over 33ms ",frames.filter(func(ms):return ms>=33.).size())
	print("Peak stage times in ms ",peaks," final ",b.street_stats()," crossings ",crossings.size())
	print("Contact probes 1200 hits ",probes," peak per-frame time ",peak_contact," us")
	check(crossings.size()==1 and b.activity.walkers.size()>0 and b.activity.cars.size()>0,"The test must include walkers, cars and a chunk crossing")
	if b.load_times.has("prebuilt_blocks"):
		check(b.activity.ready_cars.is_empty() and b.activity.ready_walkers.is_empty(),"Travel did not consume the opening reserve")
		for index in b.activity.cars.size():
			check(is_same(b.activity.fleet[index],b.activity.cars[index]),"Reserve lost vehicle order")
	process_frame.disconnect(measure)
	b.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)

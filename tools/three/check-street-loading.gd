extends "check-home-facade.gd"
## npm run build:server and node tools/three/check-commute-live.mjs --profile-street
## New processes and isolated profiles. Rendering requires an explicit
## --rendered launch and the staged Vulkan client. No pointer capture.
## --materials runs the separate, populated first-use sweep instead.
const Materials=preload("check-street-materials.gd")
var peaks:={}
var tick:=0
var peak_frame:=0
var received:={}
var frames:Array[int]=[]

func observe() -> void:
	var now:=Time.get_ticks_usec()
	if tick:
		peak_frame=maxi(peak_frame,now-tick)
		frames.append(now-tick)
	tick=now
	for key in Street.Hitches.stages:
		peaks[key]=maxi(peaks.get(key,0),Street.Hitches.stages[key])

func stage(label:String,b:Street,count:int) -> void:
	var pipelines:=Loading.pipeline_count()
	frames.clear()
	peaks.clear()
	peak_frame=0
	tick=Time.get_ticks_usec()
	for n in count:
		b.stream()
		b.activity._process(1./60.)
		b.update_camera(1./60.)
		b.hud.refresh(1./60.)
		await process_frame
	frames.sort()
	print("Outdoor ",label," ",b.stage.size," · p50 / p99 / max ms ",frames[count>>1]*.001," / ",frames[floori((count-1)*.99)]*.001,
		" / ",peak_frame*.001," · new pipelines ",Loading.pipeline_count()-pipelines," · cars ",b.activity.cars.size(),
		" · walkers ",b.activity.walkers.size()," · peak stages us ",peaks)

func run() -> void:
	root.gui_disable_input=true
	var api:=RroApiClient.new()
	api.server_url=OS.get_environment("RRO_TEST_URL")
	var rendered:=DisplayServer.get_name()!="headless"
	if not api.server_url.begins_with("http://127.0.0.1:") or (rendered and "--rendered" not in OS.get_cmdline_user_args()):
		api.free()
		quit(1)
		return
	create_timer(48.).timeout.connect(quit.bind(1))
	api.session_token=OS.get_environment("RRO_TEST_TOKEN")
	root.add_child(api)
	# The headless display server ignores --resolution.
	if not rendered:root.size=Vector2i(3840,2160)
	root.content_scale_size=root.size
	Engine.max_fps=240
	if "--settings" in OS.get_cmdline_user_args() and not configure_benchmark():return
	var kind:=OS.get_environment("RRO_TEST_STREET")
	var region:="us-mid-atlantic"
	var complete:=func(ok:bool,data:Dictionary,_code:int):
		assert(ok)
		received=data
	api.get_json("/v1/bootstrap",complete)
	while not received:await process_frame
	var style:Dictionary=received.character.get("appearance",{})
	received={}
	api.post_json("/v1/commute",{"action":"frontage" if kind=="home" else "start","regionId":region},complete)
	while not received:await process_frame
	var packet:=received
	assert(packet.origin.kind=="home" and packet.chunks.size()==9 and packet.frontages.has(packet.origin.id))
	if OS.get_environment("RRO_TEST_NEIGHBORS")=="1":
		assert(packet.frontages.size()==3)
		packet.hour=17. # A fixed dinner rush for a reproducible traffic load.
	packet.character_look=style
	if kind=="materials":
		packet.boarded=true
		var probe:=Materials.new()
		var scene:=Offline.new()
		root.add_child(scene)
		var passed:=await probe.scan(scene,packet,output)
		scene.free()
		await process_frame
		quit(0 if passed else 1)
		return
	var view:=Inside.new()
	root.add_child(view)
	var bridge:=Frontage.new()
	view.add_child(bridge)
	bridge.set_process(false)
	var site:String=packet.origin.id
	bridge.builder={"group_state":{},"draft":{"state":{"home":{"siteId":site},"snapshot":packet.frontages[site]},"level":0,"limit":{"size":view.map_size}},
		"game":{"bootstrap":{"character":{"appearance":style}}},"stage":view,"view":view,"interactions":{},"newer":{}}
	await process_frame
	var pipelines:=Loading.pipeline_count()
	process_frame.connect(observe)
	var start:=Time.get_ticks_usec()
	tick=start
	var b:Street
	if kind=="home":
		await bridge.received(true,packet,200)
		b=bridge.street
	else:
		packet.boarded=true
		b=Offline.new()
		root.add_child(b)
		if OS.get_environment("RRO_STREET_SYNC")=="1":b.setup(packet)
		elif not await b.load_download(packet):
			quit(1)
			return
		assert(b.driving and not b.bicycle)
	var setup_ms:=(Time.get_ticks_usec()-start)*.001
	b.set_process(false)
	b.set_process_input(false)
	b.activity.set_process(false)
	await process_frame
	while bridge.is_processing():await process_frame
	assert(b.map_blocks.size()==144 and b.cockpit.hands and b.cockpit.cabin_view.cluster)
	if OS.get_environment("RRO_STREET_SYNC")!="1":assert(b.exterior_model.has_meta("coach_finish"))
	if rendered and OS.get_environment("RRO_STREET_SYNC")!="1":
		assert(b.load_times.get("cabin_preview",false) and b.cockpit.get_parent()==b.car)
		if kind=="home":
			assert(not b.cockpit.visible and not b.lamps.visible and b.stage.size==Vector2i(2,2))
			assert(b.cockpit.cabin_view.mirrors.capture.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	print("Cold load ",kind," · ",root.size," · street ",b.stage.size," · ",packet.places.size()," addresses · wall ms ",setup_ms,
		" · max frame ms ",peak_frame*.001," · new pipelines ",Loading.pipeline_count()-pipelines," · worker ",b.load_times," · peak stages us ",peaks)
	if kind=="home":
		var lot_key:=Street.Preparation.cell(packet.origin)
		var resident:Street.Block=b.batches[lot_key]
		var start_exit:=Time.get_ticks_usec()
		b=bridge.depart()
		assert(b.batches.has(lot_key) and (not packet.get("frontages",{}).has(packet.origin.id) or b.batches[lot_key]==resident))
		var departed:=Time.get_ticks_usec()
		root.add_child(b)
		var attached:=Time.get_ticks_usec()
		Street.Hitches.watch(b,b.stage)
		b.show()
		b.focused=true
		b.update_camera()
		print("Home door scripts ms ",(Time.get_ticks_usec()-start_exit)*.001,
			" · detach ",(departed-start_exit)*.001," · attach ",(attached-departed)*.001," · phases us ",b.load_times.exit_us)
		await stage("front door",b,12)
		await shot("bench-home-curb")
		var input:=Time.get_ticks_usec()
		b.board(true)
		assert(not b.nearby and not b.reading_distance and not b.hud.action.text.contains("Enter home"))
		print("Ready boarding scripts ms ",(Time.get_ticks_usec()-input)*.001)
		await stage("boarding",b,16)
	b.focused=true
	b.activity.rng.seed=194
	await stage(kind+" traffic",b,220)
	assert(b.activity.cars and b.activity.walkers)
	await shot("bench-"+kind+"-driver")
	process_frame.disconnect(observe)
	b.free()
	view.free()
	await process_frame
	# Leave once with a district job in flight and once partway through a
	# cold cabin build. Neither result may attach to the next street.
	if not rendered and kind=="rejoin":
		for step in [0,6]:
			var interrupted:=Offline.new()
			root.add_child(interrupted)
			interrupted.load_download(packet)
			for i in step:await process_frame
			assert(interrupted.preparation and not interrupted.visible)
			var job=interrupted.preparation
			root.remove_child(interrupted)
			assert(not interrupted.preparation and job.task<0)
			interrupted.free()
			await process_frame
	quit(0)

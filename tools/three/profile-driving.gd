extends "check-commute-street.gd"
## Shared across both projects. Offline only blocks pointer capture.
const Display=preload("res://scripts/video_settings.gd")
const Loading=preload("res://scripts/room_loading.gd")
const REGION="us-mid-atlantic"
const START=Vector2(1290.,1081.7)
const DEST={"id":"pin","kind":"pin","name":"South","x":1640.,"z":1310.,"facing":1}
const METRES=500.
var response:={}
var network_us:=0
var replies:=0
var waiting:=false
var repeat_drive:=false

class Drive extends Offline:
	var stream_us:=0
	var camera_us:=0
	var script_us:=0
	func setup_vehicle(data:Dictionary,indoors:bool) -> void:
		super.setup_vehicle(data,indoors)
		activity.rng.seed=108
		activity.signal_clock=2.
	func stream() -> void:
		var start:=Time.get_ticks_usec()
		super.stream()
		stream_us+=Time.get_ticks_usec()-start
	func update_camera(dt:=0.) -> void:
		var start:=Time.get_ticks_usec()
		super.update_camera(dt)
		camera_us+=Time.get_ticks_usec()-start
	func _process(delta:float) -> void:
		var start:=Time.get_ticks_usec()
		super._process(delta)
		script_us=Time.get_ticks_usec()-start

func fail(reason:String) -> void:
	printerr("Drive failed ",reason)
	quit(1)

func complete(ok:bool,data:Dictionary,code:int) -> void:
	if not ok:fail("HTTP %s"%code)
	response=data

func chunks(x:float,z:float) -> Dictionary:
	return {"action":"chunks","regionId":REGION,"x":x,"z":z,"shopHomes":false}

func light(data:Dictionary) -> void:
	data.hour=17.
	data.weather={"cloud":.16,"rain":0.}

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var smoke:="--smoke" in args
	if smoke:process_frame.connect(func():OS.delay_usec(500))
	root.gui_disable_input=true
	root.unfocusable=true
	if not smoke:root.position=Vector2i(-25000,-25000)
	print("Display ",DisplayServer.get_name()," unfocusable ",root.unfocusable," at ",root.position)
	if smoke!=(DisplayServer.get_name()=="headless") or (not smoke and (not root.unfocusable or root.position.x>-10000)):
		fail("display setup")
		return
	var api:=RroApiClient.new()
	api.server_url=OS.get_environment("RRO_TEST_URL")
	if not api.server_url.begins_with("http://127.0.0.1:") or args.size()<2 or not args[1] in Display.PRESETS:
		fail("requires local test server and a preset")
		return
	api.session_token=OS.get_environment("RRO_TEST_TOKEN")
	root.add_child(api)
	root.disable_3d=true
	root.content_scale_size=root.size
	Street.Bindings.apply(Street.Bindings.defaults())
	seed(73921)
	Display.read_preferences(ConfigFile.new(),root)
	Display.preset(args[1])
	if not smoke and Display.current_preset()!=args[1]:
		fail("Preset unavailable on this renderer")
		return
	if "--launcher-defaults" not in args:
		Display.values.dlss=0
		Display.values.fsr=0
	Display.values.frame_gen=false
	Display.values.rim=0
	Display.values.vsync=false
	Display.values.fps=0
	if "--native" in args:Display.values.scale=100
	if "--no-shadows" in args:Display.values.shadows=0
	if "--no-reflections" in args:Display.values.reflections=0
	Display.apply_quality(root)
	if not smoke and (Engine.max_fps or DisplayServer.window_get_vsync_mode()!=DisplayServer.VSYNC_DISABLED or root.size!=Vector2i(1920,1080)):
		fail("capped or wrong display size "+str(root.size))
		return
	api.get_json("/v1/bootstrap",complete)
	while not response:await process_frame
	var style:Dictionary=response.character.get("appearance",{})
	response={}
	api.post_json("/v1/commute",{"action":"start","regionId":REGION},complete)
	while not response:await process_frame
	var packet:=response
	response={}
	api.post_json("/v1/commute",chunks(START.x,START.y),complete)
	while not response:await process_frame
	packet.merge(response,true)
	light(packet)
	packet.character_look=style
	packet.paintSeed=327
	packet.parking={"kind":"street","x":START.x,"z":START.y,"yaw":-PI*.5}
	packet.resume=packet.parking.duplicate()
	packet.resume.vehicle=packet.vehicle
	packet.destination={}
	packet.boarded=true
	var b:=Drive.new()
	root.add_child(b)
	if not await b.load_download(packet):
		fail("load")
		return
	b.set_process_input(false)
	b.focused=true
	b.moved.connect(func(x:float,z:float):
		if waiting:fail("overlapping requests")
		waiting=true
		api.post_json("/v1/commute",chunks(x,z),func(ok:bool,data:Dictionary,code:int):
			if not ok:
				fail("streaming HTTP %s"%code)
				return
			var t:=Time.get_ticks_usec()
			light(data)
			b.update_chunks(data)
			network_us+=Time.get_ticks_usec()-t
			replies+=1
			waiting=false))
	var rid:=b.stage.get_viewport_rid()
	if not smoke:RenderingServer.viewport_set_measure_render_time(rid,true)
	var metadata:={"engine":Engine.get_version_info().string,"output":[root.size.x,root.size.y],
		"method":RenderingServer.get_current_rendering_method(),"msaa":b.stage.msaa_3d,
		"scale":b.stage.scaling_3d_scale,"rt_mask":Display.rt_mask(),"repeat":repeat_drive}
	var device:RenderingDevice
	if not smoke and "--gpu-span" in args:
		device=RenderingServer.get_rendering_device()
		# The first to last recorded GPU marker covers the active viewports.
		# Inspect marker order before interpreting it. Presentation is outside it.
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		for view in root.find_children("*","SubViewport",true,false):
			RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),true)
	print("Configuration ",metadata)
	var warm:=0.
	while warm<7.:
		await process_frame
		warm+=root.get_process_delta_time()
	print("Start ",b.street_stats()," ",b.position_2d," ",packet.vehicle," ",Display.values)
	if device:
		var markers:=[]
		for i in device.get_captured_timestamps_count():
			markers.append([device.get_captured_timestamp_name(i),device.get_captured_timestamp_gpu_time(i)-device.get_captured_timestamp_gpu_time(0)])
		print("GPU markers ",markers)
	b.set_destination(DEST.duplicate())
	b.start_auto(true)
	print("Route auto ",b.automatic," tablet ",b.can_auto()," length ",b.route.length if b.route else 0.," turns ",b.route.turns if b.route else [])
	if not b.automatic or not b.driving or b.position_2d.distance_to(START)>1. or b.route.length<METRES or not b.activity.cars or not b.activity.walkers:
		fail("route, cabin or traffic invalid")
		return
	b.activity.signal_clock=9.
	b.camera_us=0
	b.stream_us=0
	var rows:=[]
	var prev:=Time.get_ticks_usec()
	var elapsed:=0.
	while b.automatic and b.route.distance<METRES and elapsed<105.:
		await process_frame
		var now:=Time.get_ticks_usec()
		elapsed+=root.get_process_delta_time()
		rows.append([now-prev,b.route.distance,b.speed,b.activity.cars.size(),b.activity.walkers.size(),
			b.pending.size(),b.script_us,b.stream_us,b.camera_us,network_us,Loading.pipeline_count(),
			RenderingServer.viewport_get_measured_render_time_gpu(rid) if not smoke else 0.,
			RenderingServer.viewport_get_measured_render_time_cpu(rid) if not smoke else 0.,
			b.stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			b.stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])
		if device:
			var n:=device.get_captured_timestamps_count()
			rows.back().append((device.get_captured_timestamp_gpu_time(n-1)-device.get_captured_timestamp_gpu_time(0))*.000001 if n>1 else 0.)
		prev=now
		b.stream_us=0
		b.camera_us=0
		network_us=0
	print("Finish ",b.street_stats()," ",b.position_2d," chunks ",replies," frames ",rows.size()," simulated ",elapsed)
	if not b.automatic or b.route.distance<METRES or waiting or replies<3 or not b.activity.cars or not b.activity.walkers:
		fail("incomplete drive")
		return
	if not smoke:
		await shot("finish")
		RenderingServer.viewport_set_measure_render_time(rid,false)
	var file:=FileAccess.open(output.path_join("drive.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"smoke":smoke,"preset":args[1],"quality":Display.values,"chunks":replies,"meta":metadata,
		"gpu":RenderingServer.get_video_adapter_name(),"end":b.street_stats(),
		"columns":["us","distance","speed","cars","walkers","pending","street_us","stream_us","camera_us","apply_us","pipelines","gpu_ms","render_ms","draws","primitives"]+(["span_ms"] if device else []),"frames":rows}))
	file.close()
	if "--repeat" in args and not repeat_drive and not smoke:
		repeat_drive=true
		b.free()
		api.queue_free()
		response={}
		replies=0
		output=output.path_join("warm")
		if DirAccess.make_dir_recursive_absolute(output)!=OK:
			fail("Cannot create repeat directory")
			return
		await process_frame
		run.call_deferred()
		return
	quit(0 if not errors else 1)

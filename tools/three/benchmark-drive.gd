extends SceneTree
## Run only through benchmark-drive.mjs with an isolated desktop profile.
## Replay a measured path through the real city client. Do not capture the desktop.
const Video=preload("res://scripts/video_settings.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")
const NATIVE:=Vector2i(3840,2160)
const SPEED:=16.
const FIRST:=10.
const KEYS:=["us","metres","game_us","submit_us","tail_us","view_cpu_ms","view_gpu_ms","setup_ms","draws","triangles","pipelines","active","scan","pending","retiring","signs","terrain","traffic_refresh","replies","nodes"]
class Driver:
	extends "res://scripts/main.gd"
	func start_client() -> void:
		# Bypass only title and automatic account selection. Keep the ordinary
		# services, HUD, sound library and presence updates in the timed run.
		get_tree().process_frame.connect(hold_focus)
	func hold_focus() -> void:
		if is_instance_valid(city):city.focused=true

var game:=Driver.new()
var out_dir:=OS.get_environment("RRO_DRIVE_OUT")
var preset_name:=OS.get_environment("RRO_DRIVE_PRESET")
var length_m:=float(OS.get_environment("RRO_DRIVE_LENGTH"))
var foot:Dictionary={}
var curve:=Curve2D.new()
var before_draw:=0
var after_draw:=0
var replies:=0
var errors:=0
var route:=[]
var crowd:=[]
var meta:={}
var max_guests:=0
var max_crew:=0
var max_cars:=0
var max_walkers:=0
var timestamps:=[]

func _initialize() -> void:
	root.unfocusable=true
	root.gui_disable_input=true
	root.position=Vector2i(-25000,-25000)
	if DisplayServer.get_name()=="headless" or not root.unfocusable or root.position.x>-10000 or out_dir.is_empty() or not DirAccess.dir_exists_absolute(out_dir) or not OS.get_environment("RRO_CAREER_URL").begins_with("http://127.0.0.1:"):
		quit(1)
		return
	create_timer(210.+length_m/SPEED*2.).timeout.connect(quit.bind(1))
	run.call_deferred()

func count_reply() -> void:
	replies+=1

func pre() -> void:
	before_draw=Time.get_ticks_usec()

func post() -> void:
	after_draw=Time.get_ticks_usec()

func check_view(city) -> void:
	print("Render validation ",[root.size,city.size,city.view.size,city.view.scaling_3d_scale,Engine.max_fps,DisplayServer.window_get_vsync_mode(),city.view.msaa_3d,city.player,city.blocked(),Video.values])
	assert(root.size==NATIVE and city.view.size==NATIVE and is_equal_approx(city.view.scaling_3d_scale,1.))
	assert(Engine.max_fps==0 and DisplayServer.window_get_vsync_mode()==DisplayServer.VSYNC_DISABLED)
	assert(RenderingServer.get_current_rendering_driver_name()=="vulkan" and RenderingServer.get_current_rendering_method()=="forward_plus")
	assert(not Video.temporal() and not Video.values.frame_gen and not Video.values.rim)
	assert(preset_name in Video.available_presets())
	for i in Video.QUALITY.size():
		if Video.QUALITY[i]!="scale":assert(Video.values[Video.QUALITY[i]]==Video.PRESETS[preset_name][i])
	assert(city.view.msaa_3d==Video.antialiasing())
	assert(not city.blocked() and city.connected)
	if foot:
		assert(not city.driving() and city.player.distance_to(Vector2(foot.x,foot.z))<.25)
	else:assert(city.driving() and city.driver_seat)
	assert(root.unfocusable and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED,str([root.unfocusable,root.position,Input.mouse_mode]))

func run() -> void:
	# Native flags can be reapplied when Windows completes window creation.
	root.unfocusable=true
	root.gui_disable_input=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	root.size=NATIVE
	root.position=Vector2i(-25000,-25000)
	root.content_scale_size=NATIVE
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	assert(game.api.server_url==OS.get_environment("RRO_CAREER_URL"))
	game.api.request_failed.connect(func(reason:String):errors+=1;print("Drive API error ",reason))
	Video.reset_appearance()
	assert(preset_name in Video.available_presets(),"Requested preset unavailable")
	Video.preset(preset_name)
	Video.values.merge({"ink":3,"rim":0,"fps":0,"vsync":false,"scale":100,"dlss":0,"fsr":0,"frame_gen":false},true)
	Video.apply_quality(root)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.unfocusable=true
	print("Drive window ",[root.size,root.position,game.size,root.unfocusable,Input.mouse_mode])
	game.load_bootstrap()
	while not is_instance_valid(game.city):await process_frame
	var city=game.city
	while city.pending:await process_frame
	assert(city.connected,city.notice.text)
	while not city.focused:await process_frame
	if OS.get_environment("RRO_DRIVE_FOOT"):
		foot=JSON.parse_string(OS.get_environment("RRO_DRIVE_FOOT"))
	else:
		city.interact()
		while city.pending:await process_frame
		assert(city.driving(),city.notice.text)
	for xy in JSON.parse_string(OS.get_environment("RRO_DRIVE_PATH")):curve.add_point(Vector2(xy[0],xy[1]))
	assert(foot or curve.get_baked_length()>=FIRST+length_m+4.)
	var rid:RID=city.view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	RenderingServer.frame_pre_draw.connect(pre)
	RenderingServer.frame_post_draw.connect(post)
	city.received.connect(count_reply)
	pose(city,FIRST,1,0.)
	# Allow boot-time uploads to complete. No screenshot readback or report
	# serialization until both legs have finished.
	await create_timer(8.).timeout
	check_view(city)
	meta={"preset":preset_name,"graphics":Video.values.duplicate(),"engine":Engine.get_version_info().string,
		"gpu":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),
		"method":RenderingServer.get_current_rendering_method(),"size":[city.view.size.x,city.view.size.y],
		"scale":city.view.scaling_3d_scale,"msaa":city.view.msaa_3d,"rt_mask":Video.rt_mask(),
		"compositor":city.camera.compositor!=null,"device_delay":RenderingServer.get_rendering_device().get_frame_delay(),
		"foot":foot,"speed":0. if foot else SPEED,"length":0. if foot else length_m,"clock":city.district.clock.duplicate(true),"region":city.region}
	print("Drive ready ",meta)
	for direction in [1,-1]:
		if direction<0:
			pose(city,FIRST+length_m,-1,0.)
			await create_timer(2.).timeout
		await leg(city,rid,direction)
		check_view(city)
	RenderingServer.frame_pre_draw.disconnect(pre)
	RenderingServer.frame_post_draw.disconnect(post)
	RenderingServer.viewport_set_measure_render_time(rid,false)
	print("Samples ",route[0].size()," + ",route[1].size()," busy ",[max_cars,max_walkers,max_guests,max_crew]," replies ",replies," errors ",errors)
	var file:=FileAccess.open(out_dir.path_join("frames.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"meta":meta,"keys":KEYS,"legs":route,"samples":crowd,"timestamps":timestamps,
		"sample_keys":["leg","metres","cars","moving","walkers","walking","guests","crew","live","distance_to_door"],
		"errors":errors,"replies":replies}))
	file.close()
	assert(errors==0 and replies>0 and max_cars>0 and max_walkers>0 and (not foot.is_empty() or (max_guests>0 and max_crew>0)),"Missing live workload or API error")
	# Keep the readback outside the timed legs. The street player only sees
	# the isolated city viewport, never a capture of the user's desktop.
	if DisplayServer.get_name()!="headless":
		pose(city,FIRST,1,0.)
		for frame in 8:await process_frame
		await RenderingServer.frame_post_draw
		var image:Image=city.view.get_texture().get_image()
		assert(image.get_size()==NATIVE)
		var status:=image.save_png(out_dir.path_join("street.png"))
		assert(status==OK)
	game.clear_screen()
	for i in 12:await process_frame
	game.free()
	await process_frame
	print("Drive complete")
	quit()

func leg(city,rid:RID,direction:int) -> void:
	var parcels=city.district.parcels
	var terrain=city.district.ground
	var rows:=[]
	await process_frame
	timestamps.append([Time.get_unix_time_from_system(),Time.get_ticks_usec()])
	var at_start:=Time.get_ticks_usec()
	var last:=at_start
	var population_due:=last
	var compiled:=Hitches._pipelines()
	var prior:Vector2=city.district.focus
	var prior_replies:=replies
	var traffic:float=city.traffic.refresh
	while true:
		var distance:=(last-at_start)*.000001*SPEED
		var d:=0. if foot else FIRST+(distance if direction>0 else length_m-distance)
		pose(city,d,direction,SPEED,distance/length_m)
		await process_frame
		var now:=Time.get_ticks_usec()
		var valid:=last<=before_draw and before_draw<=after_draw and after_draw<=now
		var pipelines:=Hitches._pipelines()
		rows.append([now-last,d,before_draw-last if valid else -1,after_draw-before_draw if valid else -1,now-after_draw if valid else -1,
			RenderingServer.viewport_get_measured_render_time_cpu(rid),RenderingServer.viewport_get_measured_render_time_gpu(rid),
			RenderingServer.get_frame_setup_time_cpu(),
			city.view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			city.view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
			pipelines-compiled,city.district.active.size(),int(prior!=city.district.focus),parcels.queued.size(),
			parcels.retired.size(),parcels.pending_boards.size(),terrain.jobs.size()+terrain.waiting.size(),
			int(city.traffic.refresh>traffic),replies-prior_replies,Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		compiled=pipelines
		prior=city.district.focus
		prior_replies=replies
		traffic=city.traffic.refresh
		if now>=population_due:
			population(city,direction,d)
			population_due=now+200000
		last=now
		if now-at_start>=length_m/SPEED*1000000.:break
	route.append(rows)

func population(city,direction:int,d:float) -> void:
	var cars:=0
	var moving:=0
	var walkers:=0
	var walking:=0
	for id in city.traffic.cars:
		var auto:Dictionary=city.traffic.cars[id]
		if auto.has("node"):
			cars+=1
			if auto.speed>.25:moving+=1
	for id in city.walkers.people.others:
		var person:Dictionary=city.walkers.people.others[id]
		if person.has("body"):
			walkers+=1
			if person.get("pace",0.)>.15:walking+=1
	var district=city.district
	var live:bool=district.observer.near_room() and district.observer.occupants.get("data",{}).get("shiftId")!=null
	var guests:int=district.dining.diners.guests.size() if live else 0
	var crew:int=district.dining.coworkers.crew.size() if live else 0
	max_guests=maxi(max_guests,guests)
	max_crew=maxi(max_crew,crew)
	max_cars=maxi(max_cars,moving)
	max_walkers=maxi(max_walkers,walking)
	crowd.append([direction,d,cars,moving,walkers,walking,guests,crew,int(live),city.player.distance_to(district.service_door)])

func pose(city,d:float,direction:int,speed:float,progress:=0.) -> void:
	if foot:
		# One stationary view, then a full pan without changing the address.
		city.aim=foot.yaw+(TAU*progress if direction<0 else 0.)
		city.tilt=.12
		return
	var ahead:=(curve.sample_baked(d+4.)-curve.sample_baked(d-4.))*direction
	city.car.center=curve.sample_baked(d)
	city.car.yaw=-Vector2.UP.angle_to(ahead)
	city.car.speed=speed
	city.car.next_impact=Time.get_ticks_msec()+5000
	city.car.align()
	city.player=city.car.center

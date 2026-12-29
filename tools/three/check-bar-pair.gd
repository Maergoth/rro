extends SceneTree
## Two production socket readers with independent employee views. The parent
## controls only the shift clock, action sequence and confirmed worker position.
const Video=preload("res://scripts/video_settings.gd")
const Tickets=preload("res://scripts/bar_tickets.gd")
const Output=Vector2i(1600,900)
var room:=preload("res://scripts/iso_room.gd").new()
var link:=preload("res://scripts/realtime_client.gd").new()
var profile:=OS.get_environment("RRO_BAR_PROFILE")
var shift:=OS.get_environment("RRO_BAR_SHIFT")
var local_id:=OS.get_environment("RRO_BAR_ACTOR")
var bartender:=OS.get_environment("RRO_BAR_SERVER")
var party:=OS.get_environment("RRO_BAR_PARTY")
var well:=OS.get_environment("RRO_BAR_WELL")
var rendered:=OS.get_environment("RRO_BAR_RENDER")=="1"
var ray:=OS.get_environment("RRO_BAR_ROLE")=="manager"
var frame:Dictionary={}
var receipts:={}

func _initialize() -> void:
	root.unfocusable=true
	root.gui_disable_input=true
	if rendered:
		root.position=Vector2i(-25000,-25000)
		if not root.unfocusable or root.position.x>-10000 or RenderingServer.get_current_rendering_driver_name()!="vulkan":
			quit(1)
			return
	elif DisplayServer.get_name()!="headless":
		quit(1)
		return
	create_timer(140.).timeout.connect(quit.bind(1))
	run.call_deferred()

func fail(why:String) -> void:
	push_error(why)
	quit(1)

func run() -> void:
	root.size=Output
	root.content_scale_size=Output
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	if rendered:
		Video.read_preferences(ConfigFile.new(),root)
		Video.reset_appearance()
		Video.preset("Ultra RT" if ray else "High")
		Video.values.merge({"fps":60,"vsync":false,"rim":0,"scale":100,"dlss":0,"fsr":0,"frame_gen":false},true)
		Video.apply_quality(root)
		root.unfocusable=true
		root.position=Vector2i(-25000,-25000)
		assert(not ray or Video.rt_mask()==5)
	room.playable=true
	root.add_child(room)
	room.size=Output
	room.set_process(false)
	root.add_child(link)
	link.realtime_error.connect(fail)
	link.command_rejected.connect(func(_id:String,why:String):fail(why))
	link.command_acknowledged.connect(func(id:String,result:Dictionary):receipts[id]=result)
	link.snapshot_received.connect(func(snapshot:Dictionary):frame=snapshot)
	link.connect_world(OS.get_environment("RRO_TEST_URL"),OS.get_environment("RRO_TEST_TOKEN"))
	link.subscribe(shift)
	var n:=1
	while true:
		var file:=profile.path_join(str(n)+".json")
		while not FileAccess.file_exists(file):await process_frame
		var step:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file))
		while int(frame.get("serverTime",0))<int(step.now):await process_frame
		var result:={}
		if step.command:
			var id:=link.send_command(step.command,shift,step.payload)
			while not receipts.has(id):await process_frame
			result=receipts[id]
			receipts.erase(id)
		if step.label in ["well","carry","served","charged","ticket","both"]:
			await check_step(step.label)
		print("DONE ",JSON.stringify({"n":n,"result":result}))
		if step.label=="end":break
		n+=1
	var socket:=link.socket
	link.close()
	for i in 100:
		if socket.get_ready_state()!=WebSocketPeer.STATE_CLOSING:break
		socket.poll()
		await process_frame
	room.free()
	link.free()
	await process_frame
	print("SERVICE PASS")
	quit()

func check_step(label:String) -> void:
	room.update_snapshot(frame,local_id)
	room.eye_level(true)
	if label=="well":room.refresh_lighting()
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.fov=65.
	room.lens.near=.035
	for i in 150 if label=="well" else 18:
		room.diners.animate(room,.1)
		room.coworkers.animate(room,.1)
		room._animate_players(.1)
	var worker:Dictionary=room.actors[bartender]
	var near_guest:Dictionary=room.diners.guests[party+"/0"]
	var guest:Dictionary=room.diners.guests[party+"/1"]
	var delivered:=label in ["served","charged","ticket","both"]
	assert(near_guest.table!=guest.table and near_guest.table.trim_suffix("/2")==guest.table.trim_suffix("/2"))
	assert(guest.sit==1. and near_guest.sit==1. and near_guest.cup.visible==(label=="both"))
	assert(worker.has("serving")== (label=="carry"))
	assert(guest.cup.visible==delivered)
	var counter:Node3D=room.placed[well]
	var receipt:MeshInstance3D=counter.get_node("Receipt")
	assert(receipt.visible==(label=="ticket"))
	if label=="well":
		await capture("well",counter.transform*Vector3(0,1.65,.82),counter.transform*Vector3(0,.95,0))
	elif label=="carry":
		var tray:Node3D=worker.serving
		assert(tray.get_meta("hand_glass",false) and tray.find_children("*","MeshInstance3D",true,false).size()>0)
		assert(tray.global_position.y-worker.actor.global_position.y>1.1)
		await capture("carry",tray.global_position+Vector3(.62,.38,.62),tray.global_position)
		await capture("carry-side",tray.global_position+Vector3(-.49,.24,.62),tray.global_position)
	else:
		assert(guest.cup.mesh!=null and guest.cup.drink=="berry" and guest.cup.level>0)
		print(label," seat two ",guest.cup.drink," level ",guest.cup.level," at ",guest.cup.position)
		if label=="served":
			var focus:Vector3=guest.cup.position+Vector3.UP*.22
			await capture("served",focus-guest.aim.basis.z*.94+Vector3.UP*.46,focus)
		elif label=="charged":await lighting()
		elif label=="ticket":
			var gun:MeshInstance3D=counter.get_node("SodaGun")
			assert(not (gun.transform*gun.get_aabb()).intersects(Tickets.SLIP))
			await capture("ticket",counter.transform*Vector3(.67,1.54,.85),counter.transform*(Tickets.SLOT+Vector3.UP*.06))
		elif label=="both":
			assert(near_guest.cup.drink=="peach-tea" and near_guest.cup.level>0)
			var center:Vector3=(guest.cup.position+near_guest.cup.position)*.5+Vector3.UP*.19
			await capture("both",center+guest.aim.basis.z*.88+Vector3.UP*.59,center)

func lighting() -> void:
	# A double-width service doorway in the actual Harbor Light floor.
	# The same dining room and fixtures remain in view through the pass.
	for time in ["12:00","21:30"]:
		room.weather.update(room,{"localTime":time})
		assert(room.weather.daylight==(1. if time=="12:00" else 0.))
		room.refresh_lighting()
		var fill:=room.lens.environment.ambient_light_energy
		var tint:=room.lens.environment.ambient_light_color
		for i in range(61):
			var eye:=Vector3(19.5+float(i)/30.,1.62,4.)
			var focus:=Vector3(10.,1.3,4.)
			room.lens.look_at_from_position(eye,focus)
			room._check_frontage(.016)
			assert(is_equal_approx(fill,room.lens.environment.ambient_light_energy) and tint==room.lens.environment.ambient_light_color)
			if i==0 or i==60:
				await capture(time.left(2)+("-dining" if i==0 else "-kitchen"),eye,focus)
		print("Stable pass ",time," fill ",fill," RT mask ",Video.rt_mask())

func capture(label:String,eye:Vector3,focus:Vector3) -> void:
	if not rendered:return
	assert(root.unfocusable and root.position.x<-10000 and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED)
	room.lens.look_at_from_position(eye,focus)
	for i in 15:
		room._check_frontage(.016)
		if room.hardware.effect:room.hardware.update(room,.016)
		await process_frame
	await RenderingServer.frame_post_draw
	if ray:assert(room.hardware.effect and Video.rt_mask()==5)
	var shot:=room.viewport_3d.get_texture().get_image()
	assert(shot.get_size()==Output and shot.save_png(profile.path_join(label+".png"))==OK)

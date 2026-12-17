extends SceneTree
## Exercise the real socket decoder, floor, HUD and renderer under the same load.
const Video=preload("res://scripts/video_settings.gd")
var saved_display:=OS.has_environment("RRO_PROFILE_DISPLAY")
var realtime:=preload("res://scripts/realtime_client.gd").new()
var room:=preload("res://scripts/restaurant_floor.gd").new()
var hud:=preload("res://scripts/floor_hud.gd").new()
var current_role_id:="manager"
var bootstrap:={}
var current_shift_id:=OS.get_environment("RRO_PROFILE_SHIFT")
var frames:Array[int]=[]
var updates:Array[int]=[]
var stage_times:={}
var next_frame:=false
var packet_frames:Array[int]=[]
var baseline:Array[int]=[]
var received:=0
var start:=0
var joined:=0
var warm_frames:=0
var warm_peak:=0
var previous:=0
var status:=""

func show_status(text:String) -> void:
	status=text

func _initialize() -> void:
	if saved_display:root.unfocusable=true
	run.call_deferred()

func run() -> void:
	if saved_display:
		var prefs:=ConfigFile.new()
		if prefs.load(Video.FILE)!=OK or prefs.get_value("display","mode","Windowed")!="Windowed":
			printerr("The offscreen paired probe needs a windowed display profile")
			quit(1)
			return
		Video.load_display(root)
		root.min_size=prefs.get_value("display","window_size",Video.window_size)
		root.size=root.min_size
		root.position=Vector2i(20000,20000)
	else:root.size=Vector2i(1280,720)
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.set_process(false)
	hud.room=room
	hud.game=self
	hud.add_child(hud.face_name)
	hud.add_child(hud.crew_caption)
	root.add_child(realtime)
	realtime.snapshot_received.connect(on_snapshot)
	realtime.realtime_error.connect(func(text):printerr(text);quit(1))
	realtime.connect_world(OS.get_environment("RRO_PROFILE_URL"),OS.get_environment("RRO_PROFILE_TOKEN"))
	realtime.subscribe(current_shift_id)
	create_timer(48.).timeout.connect(func():printerr("Snapshot timeout");quit(1))

func on_snapshot(data:Dictionary) -> void:
	received+=1
	var before:=Time.get_ticks_usec()
	if received==1:
		room.local_id=data.presences[0].characterId
		bootstrap.character={"id":room.local_id}
		room.snapshot={"layout":data.layout}
		assert(room.enable_3d())
		room.iso.resized.disconnect(room.iso.refresh_quality)
		root.size_changed.disconnect(room.iso.refresh_quality)
		room.iso.viewport_3d.size=Vector2i(Vector2(root.size)*Video.render_scale()) if saved_display else Vector2i(2560,1440)
	room.set_snapshot(data)
	hud.refresh(data)
	if received==1:
		room.iso.eye_level(true)
		room.iso.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		room.iso.lens.near=.035
		room.iso.lens.fov=73.
		print("Paired join %.2f ms, %d parties, %d staff"%[(Time.get_ticks_usec()-before)*.001,data.parties.size(),data.dutySlots.size()])
		joined=Time.get_ticks_usec()
		start=joined
		RenderingServer.frame_pre_draw.connect(aim)
		RenderingServer.frame_post_draw.connect(measure)
	elif warm_frames>=60 and before>=start:
		updates.append(Time.get_ticks_usec()-before)
		for stage in preload("res://scripts/frame_hitches.gd").stages:
			var samples:Array[int]=stage_times.get(stage,[] as Array[int])
			samples.append(preload("res://scripts/frame_hitches.gd").stages[stage])
			stage_times[stage]=samples
		next_frame=true

func aim() -> void:
	var elapsed:=(Time.get_ticks_usec()-start)*.000001
	room.iso.lens.position=Vector3(10.,1.46,1.2)
	room.iso.lens.look_at(Vector3(9.5+sin(elapsed*.65)*6.,1.16,18.))
	room.iso.renderer.strokes.set_shader_parameter("key_direction",room.iso.lens.basis.inverse()*room.iso.sunlight.basis.z)

func report(label:String,samples:Array[int]) -> void:
	if samples.is_empty():return
	samples.sort()
	var n:=samples.size()
	print(label," n %d median %.3f p95 %.3f p99 %.3f peak %.3f ms"%[n,samples[n/2]*.001,
		samples[ceili(n*.95)-1]*.001,samples[ceili(n*.99)-1]*.001,samples.back()*.001])

func measure() -> void:
	var now:=Time.get_ticks_usec()
	if warm_frames<60:
		# A cold renderer can stall after its first draw signal. Record
		# those frames separately, then time the full moving sample.
		var span:=now-(previous if previous else joined)
		warm_peak=maxi(warm_peak,span)
		warm_frames+=1
		if span>=50000:print("Startup frame %d took %.1f ms"%[warm_frames,span*.001])
		previous=now
		if warm_frames<60:return
		print("Paired first 60 after join %.1f ms, peak %.1f ms"%[(now-joined)*.001,warm_peak*.001])
		start=now+3000000
		return
	if previous>=start:
		frames.append(now-previous)
		if next_frame:packet_frames.append(now-previous)
		else:baseline.append(now-previous)
		next_frame=false
	previous=now
	if now-start<15000000 or frames.is_empty():return
	RenderingServer.frame_post_draw.disconnect(measure)
	RenderingServer.frame_pre_draw.disconnect(aim)
	if saved_display:
		var view:SubViewport=room.iso.viewport_3d
		print("Paired display ",root.size," viewport ",view.size," RT mask ",Video.rt_mask()," FG ",Video.generation_available and view.call("get_frame_generation")," cap ",Engine.max_fps)
	print("Paired FPS %.2f, >33 ms %d, >50 ms %d"%[frames.size()*1e6/frames.reduce(func(a,b):return a+b),
		frames.filter(func(t):return t>33333).size(),frames.filter(func(t):return t>50000).size()])
	report("All frames",frames)
	report("No update",baseline)
	report("Update frame",packet_frames)
	report("Apply snapshot",updates)
	for stage in stage_times:report(stage,stage_times[stage])
	finish.call_deferred()

func finish() -> void:
	realtime.close()
	hud.free()
	room.free()
	quit(0 if updates.size()>=10 else 1)

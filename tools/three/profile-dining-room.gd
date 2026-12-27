extends SceneTree
## Replay a disposable full employee view in isolation. No sockets, writes or player data.
## Use --headless for animation and snapshot CPU. Pass -- <snapshot> render for a short GPU run.
## Append <output-dir> breakdown for isolated draw controls. Add quick for a short shared-PC probe.
## frame-log retains individual timings with normal screenshots. first-use
## measures the first order immediately after the production loading cover.
## Use poses instead of breakdown to hold distant or all seated diner poses without hiding meshes.
## Use render <output-dir> saved background long with an isolated display.cfg to time a one-minute pan.
## Historical replays advance 1/120 s each draw. Add step60 to measure the 60 Hz animation workload.
const Room=preload("res://scripts/iso_room.gd")
const Video=preload("res://scripts/video_settings.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")
const DT:=1./120.
var room:=Room.new()
var draw_start:=0

class ProbeCadence:
	extends "res://scripts/pose_cadence.gd"
	var hold_all:=false
	func due(person:Dictionary,delta:float,active:bool) -> bool:
		var center:Vector3=person.actor.global_position+Vector3.UP*.89
		if person.get("parked",false) and (hold_all or eye.distance_squared_to(center)>100.):return false
		return super.due(person,delta,active)

func start_draw() -> void:
	draw_start=Time.get_ticks_usec()

func _initialize() -> void:
	if "background" in OS.get_cmdline_user_args():root.unfocusable=true
	run.call_deferred()

func dist(samples:Array) -> String:
	if samples.is_empty():return "unavailable"
	samples.sort()
	return "median %.3f p95 %.3f max %.3f ms"%[samples[samples.size()/2]*.001,samples[ceili(samples.size()*.95)-1]*.001,samples.back()*.001]

func seated_snapshot(text:String) -> Dictionary:
	var data:Dictionary=JSON.parse_string(text)
	# This isolated camera comparison explicitly seats all 256 people.
	# The paired network benchmark retains arrivals and restroom trips.
	data.shift.openingQueue=[]
	data.layout.restroomTrips=[]
	data.layout.erase("restroomTrip")
	return data

func run() -> void:
	seed(387519)
	var args:=OS.get_cmdline_user_args()
	var path:=args[0] if args else "res://../../run/floor-pass/flagship-replay.json"
	var text:=FileAccess.get_file_as_string(path)
	var data:=seated_snapshot(text)
	var render:bool="render" in args and DisplayServer.get_name()!="headless"
	var poses:=render and "poses" in args
	var breakdown:=render and ("breakdown" in args or poses)
	var record:=breakdown or (render and "frame-log" in args)
	var quick:=render and "quick" in args
	var step:=1./60. if "step60" in args else DT
	var saved_run:=render and "saved" in args
	if (record or saved_run) and (args.size()<3 or not DirAccess.dir_exists_absolute(args[2])):
		push_error("Provide a replay and an existing output directory before the diagnostic options")
		room.free()
		quit(1)
		return
	var tier:=""
	if saved_run:
		# Copy display.cfg into a disposable user folder. Read through the
		# actual client startup path, including feature and hardware checks.
		var profile:=ConfigFile.new()
		if profile.load(Video.FILE)!=OK:
			push_error("Missing isolated display profile")
			room.free()
			quit(1)
			return
		if "background" in args and profile.get_value("display","mode","Windowed")!="Windowed":
			push_error("Offscreen measurements require a windowed profile")
			room.free()
			quit(1)
			return
		Video.load_display(root)
		if root.mode==Window.MODE_WINDOWED:
			var requested:Vector2i=profile.get_value("display","window_size",Video.window_size)
			root.min_size=requested
			root.size=requested
		if "native" in args:
			Video.reset_upscaling()
			Video.values.scale=100
			Video.values.fps=0
			Video.values.vsync=false
			Video.apply_quality(root)
		elif "no-fg" in args:
			Video.values.frame_gen=false
			Video.apply_quality(root)
	elif "ultra-rt" in args or "ultra" in args:
		root.unfocusable="foreground" not in args
		Video.read_preferences(ConfigFile.new(),root)
		tier="Ultra RT" if "ultra-rt" in args else "Ultra"
		if not render or tier not in Video.available_presets():
			push_error("Requested renderer or hardware unavailable")
			room.free()
			quit(1)
			return
		Video.preset(tier)
		Video.values.scale=100
		Video.values.vsync=false
		if "dlss" in args and Video.dlss_mode>=0:Video.values.dlss=2
		Video.apply_quality(root)
		print(tier," at fixed scale, DLSS ",Video.values.dlss," RT mask ",Video.rt_mask())
	var worker:String=data.presences[0].characterId
	room.playable=true
	if not saved_run:root.size=Vector2i(1280,720)
	if render and "background" in args:root.position=Vector2i(20000,20000)
	# The control run retains the import cache but disables garment batching
	# and its distance-based meshes before _ready starts the background job.
	if "original-outfits" in args:room.diners.outfits.initialized=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.set_process(false)
	var fixed_size:=Vector2i.ZERO
	if "1440p" in args or "720p" in args or breakdown or saved_run:
		# Disengage window DPI and preview scaling for the fixed target.
		room.resized.disconnect(room.refresh_quality)
		root.size_changed.disconnect(room.refresh_quality)
		fixed_size=Vector2i(2560,1440) if "1440p" in args else Vector2i(1280,720)
		if saved_run:fixed_size=Vector2i(2560,1440) if "native" in args else Vector2i(Vector2(root.size)*Video.render_scale())
		room.viewport_3d.size=fixed_size
	var started:=Time.get_ticks_usec()
	room.update_snapshot(data,worker)
	print("Join %.1f ms, spawn %.1f ms, static %.1f MB"%[(Time.get_ticks_usec()-started)*.001,Hitches.stages.get("spawn_guest",0)*.001,OS.get_static_memory_usage()/1048576.])
	room.eye_level(true)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.near=.035
	room.lens.fov=73.
	var guests:Dictionary=room.diners.guests
	var expected:=0
	for p in data.parties:expected+=int(p.size)
	assert(guests.size()==expected and expected==256,"Expected the 256-guest fixture")
	for guest in guests.values():
		assert(guest.has("aim"))
		guest.path.clear()
		guest.actor.position=guest.aim.origin
		guest.sit_delay=0.
	for i in 32:room.diners.animate(room,.1)
	for guest in guests.values():assert(guest.sit==1. and guest.actor.position.is_equal_approx(guest.aim.origin))
	print("Seated ",guests.size()," staff ",room.coworkers.crew.size()," nodes ",get_node_count()," meshes ",room.find_children("*","MeshInstance3D",true,false).size())
	if saved_run:
		await profile_saved(args,fixed_size,text.sha256_text())
		return
	var views:={"floor":[Vector3(10.,1.46,1.2),Vector3(9.5,1.16,18.)],"kitchen":[Vector3(24.,1.46,7.),Vector3(33.,1.1,8.)]}
	if render and "first-use" in args:
		var cover:=preload("res://scripts/room_loading.gd").new()
		root.add_child(cover)
		cover.display("Kitchen")
		room.lens.look_at_from_position(views.kitchen[0],views.kitchen[1])
		await cover.warm(room)
		var begin:=Time.get_ticks_usec()
		var count:=cover.pipeline_count()
		var example:=Node3D.new()
		room.lens.add_child(example)
		example.position=Vector3(0,0,-.65)
		var ordered=[room.grill._pan(true,true,"grill"),room.grill._steam(),room.grill._food("house","Burger","grill",4)]
		for i in ordered.size():
			var node:=MeshInstance3D.new()
			node.mesh=ordered[i]
			node.position.x=(i-1)*.26
			example.add_child(node)
		var setup:=Time.get_ticks_usec()-begin
		for i in 12:await RenderingServer.frame_post_draw
		print("First grill setup us ",setup," pipelines ",cover.pipeline_count()-count," 12 draws us ",Time.get_ticks_usec()-begin)
		example.free()
		cover.free()
		room.queue_free()
		await process_frame
		quit(0)
		return
	var rid:=room.viewport_3d.get_viewport_rid()
	var passes:=["floor","kitchen"]
	var normal_cadence:=room.diners.cadence
	var probe:=ProbeCadence.new()
	var saved:Dictionary={}
	var paper_layers:Dictionary={}
	var fixtures:Dictionary={}
	if render:
		RenderingServer.frame_pre_draw.connect(start_draw)
		print("Replay ",text.sha256_text().left(16)," engine ",Engine.get_version_info().string,
			" cap ",Engine.max_fps," step Hz ",roundi(1./step)," vsync ",DisplayServer.window_get_vsync_mode()," position ",root.position,
			" viewport ",room.viewport_3d.size," scale ",room.viewport_3d.scaling_3d_scale," msaa ",room.viewport_3d.msaa_3d)
	if poses:
		passes=["floor","hold_far","hold_all","repeat"]
	elif breakdown:
		# Paper props are siblings of the rigs. Toggle them independently.
		# Do not delete diners, change table state or cut simulation work.
		passes=["floor","frozen","near_only","no_actors","no_paper","no_fixtures","repeat","kitchen"]
		for light in room.overhead:fixtures[light]=light.visible
		for g in guests.values():
			saved[g.actor]=g.actor.visible
			# DiningPaper.animate writes visible each time it updates the pose.
			# Mask only the visuals, so the reading gestures still animate.
			if g.get("paper"):
				for piece in g.paper.find_children("*","GeometryInstance3D",true,false):
					paper_layers[piece]=piece.layers
		print("Diagnostic controls ",saved.size()," guest rigs, ",paper_layers.size()," paper parts, ",fixtures.size()," overhead lights")
	var rows:=PackedStringArray(["pass,frame,utc_ms,frame_us,script_us,draw_span_us,viewport_cpu_us,viewport_gpu_us,calls,primitives,focused"])
	for stage in passes:
		var key:String="kitchen" if stage=="kitchen" else "floor"
		room.lens.position=views[key][0]
		room.lens.look_at(views[key][1])
		room.renderer.strokes.set_shader_parameter("key_direction",room.lens.basis.inverse()*room.sunlight.basis.z)
		if poses:
			probe.hold_all=stage=="hold_all"
			room.diners.cadence=probe if stage in ["hold_far","hold_all"] else normal_cadence
		elif breakdown:
			for g in guests.values():
				var distant:bool=room.lens.global_position.distance_squared_to(g.actor.global_position+Vector3.UP*.89)>100.
				g.actor.visible=saved[g.actor] and stage!="no_actors" and (stage!="near_only" or not distant)
			for piece in paper_layers:piece.layers=0 if stage=="no_paper" else paper_layers[piece]
			for light in fixtures:light.visible=fixtures[light] and stage!="no_fixtures"
		var frames:=[]
		var costs:=[]
		var spans:=[]
		var calls:=[]
		var primitives:=[]
		var focused:=0
		var cpu:=[]
		var gpu:=[]
		var warmup:=12 if quick and stage!="floor" else 24
		var count:=(24 if quick else 90) if render else 240
		if render and "extended" in args:count=600
		var last:=Time.get_ticks_usec()
		for i in warmup+count:
			var before:=Time.get_ticks_usec()
			if render:
				if stage!="frozen":room._process(step)
			else:
				room.diners.animate(room,step)
			if i>=warmup:costs.append(Time.get_ticks_usec()-before)
			if render:
				await RenderingServer.frame_post_draw
				var now:=Time.get_ticks_usec()
				if i>=warmup:
					frames.append(now-last)
					spans.append(now-draw_start)
					calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
					primitives.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
					var active:=int(DisplayServer.window_is_focused())
					focused+=active
					var c:=RenderingServer.viewport_get_measured_render_time_cpu(rid)*1000.
					var v:=RenderingServer.viewport_get_measured_render_time_gpu(rid)*1000.
					if c>0:cpu.append(c)
					if v>0:gpu.append(v)
					if record:
						rows.append("%s,%d,%d,%d,%d,%d,%s,%s,%d,%d,%d"%[stage,i-warmup,roundi(Time.get_unix_time_from_system()*1000.),now-last,costs.back(),spans.back(),str(c) if c>0 else "",str(v) if v>0 else "",calls.back(),primitives.back(),active])
				last=now
		print(stage," ",("all room scripts" if render else "diner animation")," ",dist(costs))
		if render:
			if fixed_size:assert(room.viewport_3d.size==fixed_size)
			calls.sort()
			primitives.sort()
			print("Render CPU ",dist(cpu)," GPU ",dist(gpu))
			print("Draw signal span ",dist(spans)," focused ",focused,"/",count," mean FPS %.2f"%(1.e6*count/frames.reduce(func(a,b):return a+b)))
			print(stage," ",RenderingServer.get_video_adapter_name()," ",RenderingServer.get_current_rendering_method()," ",room.viewport_3d.size," frames ",dist(frames)," median calls ",calls[count/2]," primitives ",primitives[count/2])
			if tier=="Ultra RT":
				assert(room.hardware.effect and room.hardware.effect.dispatches>0)
				var shadowed:=(room.overhead+room.weather.windows).filter(func(light):return light.shadow_enabled).size()
				print("Fixture shadows ",shadowed," contact tier ",Engine.get_meta("rro_video").rays)
				# Fourteen steady lights and two overlap slots during a handoff.
				assert(shadowed>=2 and shadowed<=16 and room.shadow_owner.shadow_enabled)
				assert(Engine.get_meta("rro_video").rays==2 and Video.rt_mask()==5)
				print("Hardware dispatches ",room.hardware.effect.dispatches," scene updates ",room.hardware.effect.builds)
			var suffix:="-"+tier.to_lower().replace(" ","-") if tier else ""
			if "dlss" in args:suffix+="-dlss"
			if args.size()>2 and not breakdown:room.viewport_3d.get_texture().get_image().save_png(args[2].path_join("crowd-"+key+suffix+".png"))
	if record:
		var output:=FileAccess.open(args[2].path_join("frames-"+RenderingServer.get_current_rendering_method()+".csv"),FileAccess.WRITE)
		if not output:
			push_error("Could not write frame timings to the replay output directory")
			quit(1)
			return
		output.store_string("\n".join(rows)+"\n")
		output.close()
	var snapshots:=[]
	var decode:=[]
	for i in 12:
		var start:=Time.get_ticks_usec()
		data=seated_snapshot(text)
		var received:=Time.get_ticks_usec()
		decode.append(received-start)
		data.serverTime+=1000*i
		room.update_snapshot(data,worker)
		snapshots.append(Time.get_ticks_usec()-received)
	print("Decode ",dist(decode)," room refresh ",dist(snapshots))
	room.queue_free()
	await process_frame
	quit()

# Stock frame signals count rendered frames only. DLSS-G may insert extra
# presented frames. Use elapsed time for both camera motion and simulation.
func profile_saved(args:PackedStringArray,expected_size:Vector2i,fixture:String) -> void:
	var view:SubViewport=room.viewport_3d
	var rid:=view.get_viewport_rid()
	var duration:=60. if "long" in args else 10.
	var csv:=PackedStringArray(["camera,elapsed_us,frame_us,room_us,cpu_us,gpu_us,draws,primitives,focused"])
	var summary:={"fixture":fixture,"display":Video.values.duplicate(),"window":str(root.size),"viewport":str(view.size),
		"engine":Engine.get_version_info().string,"method":RenderingServer.get_current_rendering_method(),
		"device":RenderingServer.get_video_adapter_name(),"cap":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode()}
	var start:=Time.get_ticks_usec()
	room.lens.position=Vector3(10.,1.46,1.2)
	room.lens.look_at(Vector3(9.5,1.16,18.))
	# Windows can deliver a desktop-size correction after the first draw.
	# Restore the requested client area before measuring the swap chain.
	await RenderingServer.frame_post_draw
	if root.mode==Window.MODE_WINDOWED and root.size!=root.min_size:
		root.size=root.min_size
		if "background" in args:root.position=Vector2i(20000,20000)
	# Startup shader compilation can exceed the entire timed window.
	for i in 60:
		room._process(1./60.)
		await RenderingServer.frame_post_draw
	print("First 60 frames %.1f ms, window "%[(Time.get_ticks_usec()-start)*.001],root.size," viewport ",view.size," expected ",expected_size)
	summary.window=str(root.size)
	for camera in ["fixed","sweep"]:
		var warmup:=3. if camera=="fixed" else 1.
		var seconds:=4. if camera=="fixed" else duration
		var times:Array[int]=[]
		var draws:Array[int]=[]
		var primitives:Array[int]=[]
		var script:Array[int]=[]
		var cpu:Array[int]=[]
		var gpu:Array[int]=[]
		var over33:=0
		var over50:=0
		var updates:=0
		var guest:Dictionary={}
		var nearest:=6.
		for g in room.diners.guests.values():
			var p:Vector3=g.actor.global_position+Vector3.UP*.89
			var d:=p.distance_to(room.lens.position)
			if d<nearest and p.z>room.lens.position.z+absf(p.x-room.lens.position.x):
				guest=g
				nearest=d
		var previous:=Time.get_ticks_usec()
		var begin:=previous+roundi(warmup*1e6)
		var delta:=1./60.
		while previous-begin<seconds*1e6:
			var t:=(previous-begin)*.000001
			room.lens.look_at(Vector3(9.5+(sin(t*TAU/10.)*6. if camera=="sweep" else 0.),1.16,18.))
			room.renderer.strokes.set_shader_parameter("key_direction",room.lens.basis.inverse()*room.sunlight.basis.z)
			var old_pose:float=guest.get("last_seated_at",0.)
			var before:=Time.get_ticks_usec()
			room._process(delta)
			var cost:=Time.get_ticks_usec()-before
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			var interval:=now-previous
			if previous>=begin:
				times.append(interval)
				script.append(cost)
				if interval>33333:over33+=1
				if interval>50000:over50+=1
				if guest.get("last_seated_at",0.)!=old_pose:updates+=1
				draws.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
				primitives.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
				var c:=roundi(RenderingServer.viewport_get_measured_render_time_cpu(rid)*1000.)
				var v:=roundi(RenderingServer.viewport_get_measured_render_time_gpu(rid)*1000.)
				if c>0:cpu.append(c)
				if v>0:gpu.append(v)
				csv.append("%s,%d,%d,%d,%s,%s,%d,%d,%d"%[camera,now-start,interval,cost,str(c) if c else "",str(v) if v else "",draws.back(),primitives.back(),int(DisplayServer.window_is_focused())])
			previous=now
			delta=minf(.25,interval*.000001)
		if times.is_empty() or view.size!=expected_size:
			push_error("Invalid sample (%s frames) or viewport changed from %s to %s"%[times.size(),expected_size,view.size])
			quit(1)
			return
		var n:=times.size()
		var elapsed:float=times.reduce(func(a,b):return a+b)*.000001
		for samples in [times,draws,primitives,script,cpu,gpu]:samples.sort()
		summary[camera]={"n":n,"fps":n/elapsed,"median_ms":times[n/2]*.001,"p95_ms":times[ceili(n*.95)-1]*.001,
			"p99_ms":times[ceili(n*.99)-1]*.001,"max_ms":times.back()*.001,"over_33":over33,"over_50":over50,
			"draws":draws[n/2],"primitives":primitives[n/2],"room_ms":script[n/2]*.001,
			"cpu_ms":cpu[cpu.size()/2]*.001 if cpu else null,"gpu_ms":gpu[gpu.size()/2]*.001 if gpu else null,
			"near_metres":nearest,"near_hz":updates/elapsed if guest else null}
		print(camera," ",JSON.stringify(summary[camera]))
		if camera=="fixed":view.get_texture().get_image().save_png(args[2].path_join("fixed.png"))
	summary.rt_mask=Video.rt_mask()
	summary.rt_dispatches=room.hardware.effect.dispatches if room.hardware.effect else 0
	summary.fg=Video.generation_available and view.call("get_frame_generation")
	summary.dlss=Video.dlss_mode>=0 and view.get("scaling_3d_mode")==Video.dlss_mode
	summary.scale=view.scaling_3d_scale
	print("Effective profile ",JSON.stringify(summary))
	var out:=FileAccess.open(args[2].path_join("frames.csv"),FileAccess.WRITE)
	out.store_string("\n".join(csv)+"\n")
	out.close()
	out=FileAccess.open(args[2].path_join("results.json"),FileAccess.WRITE)
	out.store_string(JSON.stringify(summary,"\t")+"\n")
	out.close()
	room.queue_free()
	await process_frame
	quit()

extends RefCounted
## Wall clock between process_frame signals includes render/present stalls that
## Engine's capped delta and an averaged FPS counter can both hide. Scope totals
## are inclusive (a snapshot contains guest/path work). Never log packet contents.
const PATH:="user://logs/frame-hitches.jsonl"
const ACTION_PATH:="user://logs/action-latency.jsonl"
const MAX_BYTES:=1048576
static var owner_id:=0
static var prev:=0
static var normal:=0.
static var stages:={}
static var calls:={}
static var context:={}
static var pending:Array[Dictionary]=[]
static var actions:Array[Dictionary]=[]
static var write_task:=-1
static var skipped:=0
static var peak:=0
static var next_flush:=0
static var measured_view:=RID()
static var release:=""
static var sequence:=0
static var before_draw:=0
static var after_draw:=0
static var pipelines:=0
static var device_delay:=-1
static var history:=PackedInt64Array()
static var tail:=0

static func _build() -> String:
	# Both packaged projects sit one directory below their release stamp.
	var stamp:=ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir().path_join("rro-release.json")
	if FileAccess.file_exists(stamp):
		var file:=FileAccess.open(stamp,FileAccess.READ)
		if file and file.get_length()<=512:
			var meta=JSON.parse_string(file.get_as_text())
			if meta is Dictionary and meta.get("version") is String:
				var version:String=meta.version
				if "+build." in version:
					var number:=version.get_slice("+build.",1)
					if number.get_slice_count(".")==2 and number.get_slice(".",0).is_valid_int() and number.get_slice(".",1).is_valid_int():return number
	return "local"

static func _pre_draw() -> void:
	before_draw=Time.get_ticks_usec()

static func _post_draw() -> void:
	after_draw=Time.get_ticks_usec()

static func _pipelines() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH) \
		+ RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE) \
		+ RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW) \
		+ RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION)

static func watch(room:Node,viewport:SubViewport=null) -> void:
	if owner_id==room.get_instance_id():return
	if is_instance_id_valid(owner_id):
		# Leaving a restaurant can reattach the street in this same frame.
		# clear_screen queues the floor's parent, so tree_exiting hasn't
		# released the watch yet. A live preview must never steal it.
		var current:=instance_from_id(owner_id) as Node
		var retiring:=current
		while retiring and not retiring.is_queued_for_deletion():retiring=retiring.get_parent()
		if not retiring and (not current is CanvasItem or current.is_visible_in_tree()):return
		stop(current)
	owner_id=room.get_instance_id()
	if not release:release=_build()
	if DisplayServer.get_name()!="headless":
		RenderingServer.frame_pre_draw.connect(_pre_draw)
		RenderingServer.frame_post_draw.connect(_post_draw)
		pipelines=_pipelines()
		var device:=RenderingServer.get_rendering_device()
		if device:device_delay=device.get_frame_delay()
	prev=Time.get_ticks_usec()
	normal=0.
	if not viewport and "viewport_3d" in room:viewport=room.viewport_3d
	if viewport and DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()!="gl_compatibility":
		measured_view=viewport.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(measured_view,true)
	room.get_tree().process_frame.connect(boundary)
	room.tree_exiting.connect(stop.bind(room),CONNECT_ONE_SHOT)

static func street_event(street:Node,key:StringName,started:int) -> void:
	if owner_id==street.get_instance_id():record(key,started)

static func stop(room:Node) -> void:
	if owner_id!=room.get_instance_id():return
	if room.tree_exiting.is_connected(stop.bind(room)):room.tree_exiting.disconnect(stop.bind(room))
	room.get_tree().process_frame.disconnect(boundary)
	if RenderingServer.frame_pre_draw.is_connected(_pre_draw):
		RenderingServer.frame_pre_draw.disconnect(_pre_draw)
		RenderingServer.frame_post_draw.disconnect(_post_draw)
	before_draw=0
	after_draw=0
	device_delay=-1
	sequence=0
	history.clear()
	tail=0
	if measured_view.is_valid():
		RenderingServer.viewport_set_measure_render_time(measured_view,false)
		measured_view=RID()
	owner_id=0
	if write_task>=0:
		WorkerThreadPool.wait_for_task_completion(write_task)
		write_task=-1
	_write_batch(pending,actions)
	pending=[]
	actions=[]
	stages.clear()
	calls.clear()
	context.clear()
	skipped=0
	peak=0
	next_flush=0

static func record(key:StringName,started:int) -> int:
	var now:=Time.get_ticks_usec()
	if owner_id:
		stages[key]=int(stages.get(key,0))+now-started
		calls[key]=int(calls.get(key,0))+1
	return now

# Measure only confirmed user actions. Never retain the command, player,
# ticket or message. The two machines use independent monotonic durations.
static func action(at:int,sent:int,ack:int,server_ms:int,rejected:bool) -> void:
	if not owner_id or sent<at or ack<sent:return
	if actions.size()>=64:
		actions.back().additional_replies=int(actions.back().get("additional_replies",0))+1
		return
	var sample:={"utc_ms":int(Time.get_unix_time_from_system()*1000),"total_ms":ack-at,
		"queue_ms":sent-at,"reply_ms":ack-sent,"rejected":rejected}
	if server_ms>=0:
		sample.server_ms=server_ms
		sample.transit_and_poll_ms=maxi(0,ack-sent-server_ms)
	actions.append(sample)

static func snapshot(data:Dictionary,packet_bytes:int,received_us:=0,started_us:=0,finished_us:=0,
	clock_offset:=0,packet_backlog:=0,input_backlog:=0,worker:=false) -> void:
	if not owner_id:return
	var layout:Dictionary=data.get("layout",{})
	var previous:=context
	sequence+=1
	var now:=Time.get_ticks_usec()
	if not received_us:received_us=now
	context={"snapshot_sequence":sequence,"server_ms":int(data.get("serverTime",0)),"packet_bytes":packet_bytes,
		"floor_cells":int(layout.get("width",0))*int(layout.get("height",0)),
		"parties":data.get("parties",[]).size(),"tasks":data.get("tasks",[]).size(),
		"crew":layout.get("crewPositions",[]).size(),"received_us":received_us,
		"compact":layout.get("_compact_geometry",false)==true,
		"packet_backlog":packet_backlog,"input_backlog":input_backlog}
	if previous:
		context.receive_gap_ms=snappedf((received_us-previous.received_us)*.001,.1)
		context.server_gap_ms=int(context.server_ms)-int(previous.server_ms)
	if finished_us:
		context.off_thread=worker
		context.decode_wait_ms=snappedf((started_us-received_us)*.001,.001)
		context.decode_ms=snappedf((finished_us-started_us)*.001,.001)
		context.dispatch_wait_ms=snappedf((now-finished_us)*.001,.001)
		context.snapshot_age_at_poll_ms=roundi(received_us*.001)+clock_offset-int(context.server_ms)

static func slow(usec:int,baseline:float) -> bool:
	return usec>=maxf(12000.,minf(baseline*2.25,baseline+30000.))

static func sampling_stats(view:SubViewport) -> Dictionary:
	var scale:=view.scaling_3d_scale
	var mode:=int(view.scaling_3d_mode)
	var generation:bool=view.has_method("get_frame_generation") and view.call("get_frame_generation")
	return {"resolution":[view.size.x,view.size.y],"internal_scale":snappedf(scale,.001),
		"scaling_mode":mode,"msaa":[0,2,4,8][view.msaa_3d],"frame_generation":generation}

static func boundary() -> void:
	var now:=Time.get_ticks_usec()
	var elapsed:=now-prev
	var start:=prev
	prev=now
	var compiled:=_pipelines() if after_draw else pipelines
	if tail:
		for item in pending:
			if item.next_ms.size()<2:item.next_ms.append(snappedf(elapsed*.001,.001))
		tail-=1
	var view=instance_from_id(owner_id)
	var commuting:bool=view!=null and view.has_method("street_stats")
	var home:bool=view!=null and view.has_method("home_stats")
	# Count the first frame and sustained slow rendering across the threshold.
	if (normal>0. and slow(elapsed,normal)) or ((commuting or home) and elapsed>=33000):
		# Cap bursts even under sustained load. Keep their worst frame.
		if pending.size()>=8:
			skipped+=1
			peak=maxi(peak,elapsed)
		else:
			var metrics:=context.duplicate()
			if metrics.has("received_us"):
				metrics.packet_age_ms=snappedf((now-metrics.received_us)*.001,.1)
				metrics.erase("received_us")
			if commuting:
				metrics.merge(view.street_stats(),true)
				metrics.merge(sampling_stats(view.stage),true)
			elif view and view is TextureRect:
				if view.has_meta("loading_phase"):metrics.loading_phase=view.get_meta("loading_phase")
				if home:metrics.merge(view.home_stats(),true)
				else:metrics.guest_actors=view.diners.guests.size()
				metrics.visible=view.is_visible_in_tree()
				metrics.merge(sampling_stats(view.viewport_3d),true)
			# GPU timestamps are asynchronous. Keep the latest completed
			# sample separate from the current frame's inclusive script timers.
			if measured_view.is_valid():
				metrics.render_cpu_ms=snappedf(RenderingServer.viewport_get_measured_render_time_cpu(measured_view),.001)
				metrics.render_gpu_ms=snappedf(RenderingServer.viewport_get_measured_render_time_gpu(measured_view),.001)
				if device_delay>=0:metrics.device_delay_frames=device_delay
			# The last segment also includes pacing, input and physics. It
			# cannot establish a present stall or the age of a GPU timestamp.
			if start<=before_draw and before_draw<=after_draw and after_draw<=now:
				metrics.before_draw_ms=snappedf((before_draw-start)*.001,.001)
				metrics.draw_span_ms=snappedf((after_draw-before_draw)*.001,.001)
				metrics.after_draw_ms=snappedf((now-after_draw)*.001,.001)
				metrics.pipeline_compilations=maxi(0,compiled-pipelines)
			var times:={}
			for key in stages:times[key]=snappedf(stages[key]*.001,.001)
			var prior:=[]
			for us in history:prior.append(snappedf(us*.001,.001))
			pending.append({"utc_ms":int(Time.get_unix_time_from_system()*1000),"frame":maxi(0,Engine.get_process_frames()-1),
				"build":release,"monotonic_us":now,"previous_ms":prior,"next_ms":[],
				"frame_ms":snappedf(elapsed*.001,.001),"baseline_ms":snappedf(normal*.001,.001),
				"stages_ms":times,"calls":calls.duplicate(),"scene":metrics,
				"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				"primitives":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
				"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
				"focused":DisplayServer.window_is_focused(),"renderer":RenderingServer.get_current_rendering_method()})
			tail=2
	if history.size()>=3:history.remove_at(0)
	history.append(elapsed)
	pipelines=compiled
	before_draw=0
	after_draw=0
	if normal==0.:normal=minf(elapsed,16667.)
	else:normal=lerpf(normal,minf(elapsed,normal*1.5),.04)
	stages.clear()
	calls.clear()
	if now<next_flush or (tail and pending.size()<8):return
	if write_task>=0:
		if not WorkerThreadPool.is_task_completed(write_task):return
		WorkerThreadPool.wait_for_task_completion(write_task)
		write_task=-1
	if not pending and not actions:return
	if skipped:
		pending.back().additional_frames=skipped
		pending.back().additional_peak_ms=peak*.001
		skipped=0
		peak=0
	write_task=WorkerThreadPool.add_task(_write_batch.bind(pending,actions))
	pending=[]
	actions=[]
	next_flush=now+500000

static func _write_batch(frames:Array[Dictionary],replies:Array[Dictionary]) -> void:
	if frames:_write(PATH,frames)
	if replies:_write(ACTION_PATH,replies)

static func _write(destination:String,batch:Array[Dictionary]) -> void:
	var path:=ProjectSettings.globalize_path(destination)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file:=FileAccess.open(path,FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if not file:return
	if file.get_length()>=MAX_BYTES:
		file.close()
		if FileAccess.file_exists(path+".1"):DirAccess.remove_absolute(path+".1")
		if DirAccess.rename_absolute(path,path+".1")!=OK:return
		file=FileAccess.open(path,FileAccess.WRITE)
		if not file:return
	file.seek_end()
	for event in batch:file.store_line(JSON.stringify(event))
	file.close()

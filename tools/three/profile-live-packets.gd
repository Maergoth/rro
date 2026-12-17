extends SceneTree
## Offline CPU replay. Supply the in-memory fixture from profile-flagship.mjs.
## No connection, player profile or live shift is required.
const Client:=preload("res://scripts/realtime_client.gd")
var room:=preload("res://scripts/restaurant_floor.gd").new()
var hud:=preload("res://scripts/floor_hud.gd").new()
var realtime:=Client.new()
var current_role_id:="manager"
var bootstrap:={}
var current_shift_id:="test"
var status:=""

func show_status(message:String) -> void:
	status=message

func check_fixtures() -> void:
	var seen:={}
	for event in hud.events:
		if not hud.INSPECT_ONLY.has(event.key):continue
		assert(event.jobs.is_empty())
		var front:Dictionary=hud.data.layout.interactionPoints[event.objectId][0]
		var center:=Vector2(event.point.x,event.point.z)*2.
		room.motion.position=center*2.-Vector2(front.x,front.y)
		hud._select(event)
		assert(status.is_empty(),event.key+" accessible from behind")
		room.motion.position=Vector2(front.x,front.y)
		hud._select(event)
		assert(not status.is_empty(),event.key+" missing status")
		seen[event.key]=true
		status=""
	assert(seen.size()==hud.INSPECT_ONLY.size(),str(seen.keys()))
	print("Directional fixture inspections ",seen.size())

func _initialize() -> void:
	run.call_deferred()

func measure(label:String,f:Callable) -> void:
	var costs:Array[int]=[]
	for i in 44:
		var start:=Time.get_ticks_usec()
		f.call()
		if i>=4:costs.append(Time.get_ticks_usec()-start)
	costs.sort()
	print("%s median %.3f ms   p95 %.3f ms"%[label,costs[19]*.001,costs[37]*.001])

# Include releasing the previous snapshot on the main thread. Waiting for
# a worker is frame time available to play, not part of this CPU measure.
func measure_worker(label:String,packet:PackedByteArray) -> void:
	var costs:Array[int]=[]
	var previous:Dictionary
	for i in 44:
		var start:=Time.get_ticks_usec()
		realtime._start_decode(packet)
		var submit:=Time.get_ticks_usec()-start
		assert(realtime.decoding.task>=0)
		while not WorkerThreadPool.is_task_completed(realtime.decoding.task):await process_frame
		start=Time.get_ticks_usec()
		previous=realtime._finish_decode().message.data
		realtime._restore_layout(previous)
		if i>=4:costs.append(submit+Time.get_ticks_usec()-start)
	costs.sort()
	print("%s median %.3f ms   p95 %.3f ms"%[label,costs[19]*.001,costs[37]*.001])

func run() -> void:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var full:=JSON.stringify({"type":"snapshot","data":data}).to_utf8_buffer()
	var moving:={}
	for key in ["crewPositions","tools","impacts","restroomTrip","restroomTrips"]:
		if data.layout.has(key):moving[key]=data.layout[key]
	var delta:=data.duplicate()
	delta.erase("layout")
	delta.liveLayout=moving
	var compact:=JSON.stringify({"type":"snapshot","data":delta}).to_utf8_buffer()
	# Reuse fixed geometry exactly as the realtime client does between ticks.
	realtime._restore_layout(data)
	realtime._restore_layout(delta)
	var count:=0
	for party in data.parties:count+=int(party.size)
	print("%d guests   %d tasks   %d objects   %d / %d bytes full / compact"%[count,data.tasks.size(),data.layout.objects.size(),full.size(),compact.size()])
	root.add_child(room)
	room.local_id=data.presences[0].characterId
	room.snapshot={"layout":data.layout}
	assert(room.enable_3d())
	room.iso.playable=true
	room.set_process(false)
	room.iso.set_process(false)
	room.process_mode=Node.PROCESS_MODE_DISABLED
	hud.room=room
	hud.game=self
	hud.add_child(hud.face_name)
	bootstrap.character={"id":room.local_id}
	hud.refresh(delta)
	print("Interaction points ",hud.events.size())
	measure("Decode full",func():JSON.parse_string(full.get_string_from_utf8()))
	measure("Decode compact",func():JSON.parse_string(compact.get_string_from_utf8()))
	measure("Reuse geometry",func():room.iso.stage(delta.layout))
	measure("Refresh floor HUD",func():hud.refresh(delta))
	if "--check-fixtures" in OS.get_cmdline_user_args():check_fixtures()
	if full.size()>=Client.ASYNC_BYTES:await measure_worker("Main thread, async full",full)
	if compact.size()>=Client.ASYNC_BYTES:await measure_worker("Main thread, async compact",compact)
	hud.free()
	room.free()
	realtime.free()
	quit()

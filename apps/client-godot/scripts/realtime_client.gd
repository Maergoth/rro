class_name RroRealtimeClient
extends Node
const Feedback=preload("res://scripts/player_feedback.gd")
const Hitches:=preload("res://scripts/frame_hitches.gd")

static func claim_race(id: String, message: String) -> bool:
	return id.begins_with("task.claim-") and message in ["A coworker already owns this task.","A coworker owns this task.","Available task not found."]

signal connected_to_world
signal snapshot_received(snapshot: Dictionary)
signal look_received(character_id: String, angles: Vector2)
signal action_queued
signal command_acknowledged(command_id: String, result: Dictionary)
signal command_rejected(command_id: String, message: String)
signal realtime_error(message: String)
signal account_revoked(message: String)
signal world_notices(state: Dictionary)
signal shift_closed(shift_id: String)

var final_pay: Dictionary={}
var socket := WebSocketPeer.new()
var token := ""
var server_url := "http://127.0.0.1:8788"
var subscribed_shift_id := ""
var authenticated := false
var look_enabled := false
var auth_sent := false
var connection_started := false
var started_at:=0
var retried_auth:=false
var pending_commands: Array[Dictionary] = []
const SEND_MS := 1000
const GRACE_MS := 150
var auth_at := 0
var clock_offset := 0
var round_trip := 0
var next_send := 0
var action_ms := SEND_MS
var next_action := 0
var in_flight := 0
var active_actions: Dictionary = {}
# A recent command receipt is the only evidence of an actual host delay.
# Empty rooms, gaps in movement and late network packets are inconclusive.
var host_wait_ms:=-1
var host_wait_at:=0
var last_layout: Dictionary = {}
var roster:Dictionary={}
var pose_keys:Dictionary={}
var dining_rows:Dictionary={}
var menu_party:=""
var visit_menu:Array=[]
var awaiting_baseline:=false
var subscribed_at:=0

# Large snapshots spend several milliseconds in UTF-8 conversion and JSON.
# One job at a time keeps TCP order and bounds memory. The worker owns only
# its packet, never a socket, Node, signal, clock offset or previous layout.
const ASYNC_BYTES:=32*1024
class Packet:
	var raw:PackedByteArray
	var received_us:int
	var started_us:int
	var finished_us:int
	var message:Dictionary
	var retired:Dictionary
	var valid:=false
	var task:=-1

	func _init(buffer:PackedByteArray) -> void:
		raw=buffer
		received_us=Time.get_ticks_usec()

	func compressed() -> bool:
		return raw.size()>2 and raw[0]==31 and raw[1]==139

	func decode() -> void:
		started_us=Time.get_ticks_usec()
		# Drop only our reference. Never clear or edit shared layout data.
		retired={}
		var json:=JSON.new()
		var bytes:=raw.decompress_dynamic(8*1024*1024,FileAccess.COMPRESSION_GZIP) if compressed() else raw
		if bytes.size() and json.parse(bytes.get_string_from_utf8())==OK and json.data is Dictionary:
			message=json.data
			valid=true
		finished_us=Time.get_ticks_usec()

var decoding:Packet
var dining:Packet
# Releasing a compact snapshot can destroy thousands of small dictionaries.
# Hold one generation past dispatch and release it on the same decode worker.
var delivered:Dictionary
var retired:Dictionary

func connect_world(base_url: String, session_token: String) -> void:
	close()
	server_url = base_url
	token = session_token
	_open_transport()

func _open_transport() -> void:
	started_at=Time.get_ticks_msec()
	# Full snapshots include layout cells, party tasks and role equipment.
	socket.inbound_buffer_size=4*1024*1024
	var ws_url := server_url.replace("https://", "wss://").replace("http://", "ws://").trim_suffix("/") + "/v1/realtime"
	var error := socket.connect_to_url(ws_url)
	if error != OK:
		realtime_error.emit(Feedback.record("WS connect",0,{},error))
		return
	connection_started = true
	set_process(true)

func subscribe(shift_id: String) -> void:
	subscribed_shift_id = shift_id
	host_wait_ms=-1
	dining=null
	dining_rows={}
	_clear_visit_menu()
	pose_keys.clear()
	roster.clear()
	last_layout={}
	awaiting_baseline=true
	if authenticated:
		subscribed_at=Time.get_ticks_msec()
		send_message({"type":"subscribe","shiftId":shift_id,"compact":true,"liveLayout":true,"gzip":true,"roster":true,"poseKeys":true,"dining":true,"diningRows":true,"visitMenu":true})

# Drain stale changes while waiting for the new room. Replies still take
# their usual path, including those already queued before the refresh.
func _refresh_room() -> void:
	dining=null
	if not awaiting_baseline and subscribed_shift_id:subscribe(subscribed_shift_id)

# Save only public rows before applying the private order. A new array keeps
# replacements in this frame from overwriting either baseline or prior frame.
func _restore_dining_rows(room:Dictionary) -> bool:
	if not room.has("generation"):return true
	if room.has("base") and room.base!=dining_rows.get("generation",-1):return false
	var saved:={"generation":room.generation}
	for key in ["parties","dutySlots"]:
		var prior:Array=dining_rows.get(key,[])
		var rows:Array=room[key]
		for i in rows.size():
			if rows[i]!=null:continue
			if not room.has("base") or i>=prior.size():return false
			rows[i]=prior[i]
		saved[key]=rows.duplicate()
	dining_rows=saved
	room.erase("base")
	room.erase("generation")
	return true

func _clear_visit_menu() -> void:
	menu_party=""
	visit_menu=[]

# A shared room and a private course are sent consecutively. Never show a
# half-updated meal or inherit a balance, message or order from a prior tick.
func _merge_dining(room:Dictionary,personal:Dictionary) -> bool:
	if room.shift.id!=personal.shiftId or room.serverTime!=personal.serverTime or room.shift.id!=subscribed_shift_id:
		return false
	if not _restore_dining_rows(room):return false
	var visit:Dictionary=personal.data.get("visit",{})
	if visit.get("reuseMenu",false):
		if menu_party.is_empty() or visit.get("partyId")!=menu_party:return false
		visit.erase("reuseMenu")
		visit.menu=visit_menu
	elif visit.has("menu") and visit.has("partyId"):
		menu_party=visit.partyId
		visit_menu=visit.menu
	else:
		_clear_visit_menu()
	for key in ["parties","tasks"]:
		var own:Dictionary={}
		for row in personal.data[key]:own[row.id]=row
		if own.is_empty():continue
		var rows:Array=room[key]
		for i in rows.size():
			var id=rows[i].id
			if own.has(id):
				rows[i]=own[id]
				own.erase(id)
		rows.append_array(own.values())
	for key in ["visit","social"]:
		if personal.data.has(key):room[key]=personal.data[key]
	return true

func _restore_people(frame:Dictionary) -> bool:
	var delta:=frame.has("rosterRemoved")
	if delta:
		for id in frame.rosterRemoved:
			pose_keys.erase(int(roster.get(id,{}).get("poseKey",0)))
			roster.erase(id)
	else:
		roster.clear()
		pose_keys.clear()
	for row in frame.get("presences",[]):
		var person:Dictionary=row
		if not row.has("characterId"):
			var id:String=pose_keys.get(int(row.poseKey),"")
			if not roster.has(id):return false
			person=roster[id].merged(row,true)
			if not row.has("movePath"):person.erase("movePath")
		roster[person.characterId]=person
		if person.has("poseKey"):pose_keys[int(person.poseKey)]=person.characterId
	if delta:
		frame.presences=roster.values()
		frame.erase("rosterRemoved")
	return true

func _poses(values:Array) -> void:
	for i in range(0,values.size()-2,3):
		var id:String=pose_keys.get(int(values[i]),"")
		if id:look_received.emit(id,Vector2(values[i+1],values[i+2])*.0001)

func _restore_layout(state_data: Dictionary) -> void:
	if state_data.has("layout"):
		last_layout = state_data.layout
	elif state_data.has("liveLayout"):
		# Share fixed geometry without changing the layout in a previous frame.
		var layout := last_layout.duplicate()
		layout._compact_geometry=true
		var moving: Dictionary = state_data.liveLayout
		for key in ["crewPositions", "tools", "impacts", "restroomTrip", "restroomTrips"]:
			if moving.has(key):
				layout[key] = moving[key]
			else:
				layout.erase(key)
		last_layout = layout
		state_data.erase("liveLayout")
	state_data.layout = last_layout

func send_command(command_type: String, shift_id: String, payload: Dictionary) -> String:
	var at:=Time.get_ticks_msec()
	var command_id := "%s-%d-%d" % [command_type, at, randi()]
	if connection_started and pending_commands.size()<(32 if command_type=="move" else 31):
		pending_commands.append({"id":command_id,"type":command_type,"shiftId":shift_id,
			"payload":payload.duplicate(true),"at":at})
		if command_type!="move":
			active_actions[command_id]={"at":at,"type":command_type,"ticket":payload.get("taskId","")}
			if not next_action:next_action=boundary_after(at,action_ms)
			action_queued.emit()
	else:
		var message:=Feedback.record("WS queue",429,{"message":"The link is busy. Please try again."}) if connection_started else Feedback.record("WS offline",0)
		command_rejected.emit.call_deferred(command_id,message)
	return command_id

# Combine consecutive directions, preserving turns, releases and the order
# of movement relative to a visit or other action in the same packet.
func queue_motion(shift_id: String,direction: Vector2,seq: int,fast:=false) -> void:
	if not connection_started:return
	var at:=Time.get_ticks_msec()
	var previous: Dictionary=pending_commands.back() if pending_commands else {}
	var crossed:=authenticated and previous and int(previous.at)<next_send and at>=next_send
	if previous.get("type")!="move" or previous.shiftId!=shift_id or crossed or int(previous.payload.seq)-int(previous.payload.begin)>=74:
		var id:=send_command("move",shift_id,{"runs":[],"seq":seq,"begin":seq})
		previous=pending_commands.back()
		if previous.id!=id:return # Queue full. Don't extend the preceding segment.
	var runs: Array=previous.payload.runs
	if runs and runs.back()[0]==direction.x and runs.back()[1]==direction.y and (runs.back().size()==4)==fast:
		runs.back()[2]+=1
	else:runs.append([direction.x,direction.y,1,true] if fast else [direction.x,direction.y,1])
	previous.payload.seq=seq
	previous.at=at

func discard_motion(shift_id:String) -> void:
	# Keep ordered actions and their original send deadline intact.
	for i in range(pending_commands.size()-1,-1,-1):
		var item:Dictionary=pending_commands[i]
		if item.type=="move" and item.shiftId==shift_id:pending_commands.remove_at(i)

# Use monotonic time throughout a shift. A local wall-clock change must
# never change a click's position in the crew's shared timeline.
func sync_clock(ready: Dictionary) -> void:
	var now:=Time.get_ticks_msec()
	round_trip=maxi(0,now-int(ready.get("clientSentMs",auth_at)))
	clock_offset=int(ready.serverTime)+roundi(round_trip*.5)-now
	action_ms=clampi(int(ready.get("actionMs",SEND_MS)),50,SEND_MS)
	next_send=boundary_after(now)
	_schedule_action()

func _schedule_action() -> void:
	next_action=0
	for item in pending_commands:
		if item.type!="move":
			next_action=boundary_after(item.at,action_ms)
			break

func boundary_after(at: int, interval:=SEND_MS) -> int:
	return at+interval-posmod(at+clock_offset,interval)

func flush_inputs(now: int, interval:=SEND_MS) -> void:
	if not authenticated or not pending_commands:return
	# Godot can deliver input before _process in the very frame that spans
	# a boundary. Keep clicks at or after it for the next shared contest.
	var cutoff:=boundary_after(now,interval)-interval
	var batch: Array[Dictionary]=[]
	while pending_commands and int(pending_commands[0].at)<cutoff:
		var item: Dictionary=pending_commands.pop_front()
		# Only a paused client or a slow handshake can fall outside this
		# contest. Submit that work at the oldest still admissible instant.
		item.issuedAt=clock_offset+maxi(int(item.at),now-SEND_MS-GRACE_MS)
		item.ageMs=clampi(now-int(item.at),0,SEND_MS)
		if active_actions.has(item.id):active_actions[item.id].sent=now
		item.erase("at")
		batch.append(item)
	if not batch:return
	_schedule_action()
	in_flight+=1
	send_message({"type":"commands","shiftId":subscribed_shift_id,"sentAt":now+clock_offset,"commands":batch})

func apply_reply(answer: Dictionary,server_ms:=-1) -> void:
	var id:=str(answer.commandId)
	var action:Dictionary=active_actions.get(id,{})
	var ticket: String=action.get("ticket","")
	if action.has("sent"):
		Hitches.action(action.at,action.sent,Time.get_ticks_msec(),server_ms,answer.has("error"))
	var tracked:=active_actions.erase(id)
	if not answer.has("error"):
		command_acknowledged.emit(id,answer.result)
		return
	var status:=int(answer.error.get("status",500)) if answer.error is Dictionary else 500
	var operation:=id.get_slice("-",0)
	if not operation.replace(".","_").is_valid_identifier() or operation.length()>48:operation="command"
	var message:=Feedback.record("WS "+operation,status,answer.error)
	if not tracked and not id.begins_with("move-"):return
	# A lost claim can have several predicted steps, even across two
	# packets. Cancel just those steps and report the conflict once.
	if ticket and id.begins_with("task.claim-"):
		for other in active_actions.keys():
			if active_actions[other].ticket==ticket:active_actions.erase(other)
		pending_commands=pending_commands.filter(func(item):return item.payload.get("taskId","")!=ticket)
		_schedule_action()
	command_rejected.emit(id,message)

func has_inputs() -> bool:
	return connection_started and (in_flight>0 or not pending_commands.is_empty())

func send_message(message: Dictionary) -> void:
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.send_text(JSON.stringify(message))

func send_look(angles: Vector2) -> void:
	if look_enabled and authenticated and subscribed_shift_id:
		send_message({"type":"look","shiftId":subscribed_shift_id,"yaw":snappedf(angles.x,.001),"pitch":snappedf(angles.y,.001)})

func close() -> void:
	_finish_decode()
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.close(1000, "Client leaving")
	socket = WebSocketPeer.new()
	authenticated = false
	look_enabled = false
	auth_sent = false
	retried_auth=false
	auth_at=0
	connection_started = false
	pending_commands.clear()
	active_actions.clear()
	in_flight=0
	next_send=0
	next_action=0
	action_ms=SEND_MS
	clock_offset=0
	round_trip=0
	last_layout={}
	dining=null
	dining_rows={}
	_clear_visit_menu()
	awaiting_baseline=false
	roster.clear()
	pose_keys.clear()
	delivered={}
	retired={}
	subscribed_shift_id=""
	set_process(false)

func _exit_tree() -> void:
	close()

func _finish_decode() -> Packet:
	var job:=decoding
	if job and job.task>=0:WorkerThreadPool.wait_for_task_completion(job.task)
	decoding=null
	return job

func _start_decode(packet:PackedByteArray) -> void:
	decoding=Packet.new(packet)
	if packet.size()>=ASYNC_BYTES or decoding.compressed():
		decoding.retired=retired
		retired={}
		decoding.task=WorkerThreadPool.add_task(decoding.decode,true,"Realtime JSON")
	else:
		decoding.decode()
		Hitches.record(&"packet_decode",decoding.received_us)

func _send_due() -> void:
	if not authenticated:return
	var now:=Time.get_ticks_msec()
	# Bundle steps leading up to a click with that click. Ordinary movement
	# stays on its original clock, even if a frame spans both boundaries.
	var quick:=next_action>0 and now>=next_action
	if quick or now>=next_send:
		flush_inputs(now,action_ms if quick else SEND_MS)
		if now>=next_send:next_send=boundary_after(now)

func _transport_lost(code:int,reason:String) -> void:
	var phase:="live" if authenticated else "auth"
	if authenticated and awaiting_baseline:phase="subscribe"
	var cause:="transport"
	match reason:
		"Authentication timeout":cause="auth_timeout"
		"Session changed":cause="session_changed"
		"Realtime policy violation":cause="rejected"
		"Realtime client is too far behind":cause="backpressure"
		"Server shutting down":cause="shutdown"
		"Account banned","Disconnected by an administrator":cause="revoked"
		"Connection timed out":cause="connect_timeout"
	print("Shift link closed phase=%s cause=%s code=%d elapsed_ms=%d"%[phase,cause,code,Time.get_ticks_msec()-started_at])
	# No commands could have been sent before ready. Retain only this
	# unopened subscription and its unsent input, never replay a live shift.
	var timed_out:=code==4401 and cause=="auth_timeout"
	if not authenticated and not retried_auth and subscribed_shift_id and (timed_out or code in [-1,1006]):
		_finish_decode()
		retried_auth=true
		if socket.get_ready_state()==WebSocketPeer.STATE_OPEN:socket.close()
		auth_sent=false
		connection_started=false
		socket=WebSocketPeer.new()
		_open_transport()
		return
	close()
	if code==4401 and cause=="revoked":
		account_revoked.emit(reason)
	else:
		realtime_error.emit(Feedback.record("WS close",0,{},code))

func _process(_delta: float) -> void:
	if not connection_started:
		return
	var poll_start:=Time.get_ticks_usec()
	socket.poll()
	Hitches.record(&"socket_poll",poll_start)
	var state := socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN and not auth_sent:
		auth_at=Time.get_ticks_msec()
		send_message({"type":"auth","token":token,"clocked":true,"quickActions":true,"clientSentMs":auth_at,"look":true,"lookBatch":true})
		auth_sent = true
	elif state == WebSocketPeer.STATE_CLOSED:
		_transport_lost(socket.get_close_code(),socket.get_close_reason())
		return
	_send_due()
	# Keep polling and sending inputs every frame. Later packets (including
	# acknowledgements) stay in the bounded socket queue until their turn.
	while connection_started and (decoding or socket.get_available_packet_count()>0):
		if not decoding:_start_decode(socket.get_packet())
		if decoding.task>=0 and not WorkerThreadPool.is_task_completed(decoding.task):break
		var packet:=_finish_decode()
		if not packet.valid:
			Feedback.record("WS packet",500)
			_refresh_room()
			continue
		var message:=packet.message
		var stamp:=Time.get_ticks_usec()
		match str(message.get("type", "")):
			"world.notices":
				if message.get("state") is Dictionary:world_notices.emit(message.state)
			"ready":
				sync_clock(message)
				look_enabled = message.get("look",false)
				authenticated = true
				connected_to_world.emit()
				if not subscribed_shift_id.is_empty():
					subscribe(subscribed_shift_id)
			"look":
				if look_enabled and message.shiftId==subscribed_shift_id:
					look_received.emit(message.characterId,Vector2(message.yaw,message.pitch))
			"looks":
				if look_enabled and message.shiftId==subscribed_shift_id:
					for pose in message.angles:look_received.emit(pose[0],Vector2(pose[1],pose[2]))
			"poses":
				if look_enabled and message.shiftId==subscribed_shift_id:_poses(message.poses)
			"dining":
				if not awaiting_baseline and message.data.shift.id==subscribed_shift_id:dining=packet
			"snapshot","diner":
				var size:=packet.raw.size()
				var state_data:Dictionary=message.data
				if awaiting_baseline and (message.type=="diner" or not state_data.has("layout") or state_data.has("rosterRemoved")):continue
				if message.type=="diner":
					if message.shiftId!=subscribed_shift_id:continue
					if not dining or not _merge_dining(dining.message.data,message):
						_refresh_room()
						continue
					packet=dining
					size+=packet.raw.size()
					state_data=packet.message.data
				elif state_data.has("shift") and state_data.shift.id!=subscribed_shift_id:continue
				else:_clear_visit_menu()
				dining=null
				if not _restore_people(state_data):
					_refresh_room()
					continue
				awaiting_baseline=false
				retired=delivered
				delivered=state_data if packet.task>=0 else {}
				_restore_layout(state_data)
				Hitches.record(&"layout_merge",stamp)
				Hitches.snapshot(state_data,size,packet.received_us,packet.started_us,packet.finished_us,
					clock_offset,socket.get_available_packet_count(),pending_commands.size(),packet.task>=0)
				snapshot_received.emit(state_data)
				Hitches.record(&"snapshot_total",stamp)
			"commands.ack":
				in_flight=maxi(0,in_flight-1)
				host_wait_at=Time.get_ticks_msec()
				host_wait_ms=int(message.get("overrunMs",-1))
				for answer in message.replies:apply_reply(answer,int(message.get("serverMs",-1)))
				Hitches.record(&"input_replies",stamp)
			"command.ack":
				command_acknowledged.emit(str(message.get("commandId", "")), message.get("result", {}))
				Hitches.record(&"input_replies",stamp)
			"shift.closed":
				final_pay=message.pay if message.get("pay") is Dictionary else {}
				shift_closed.emit(str(message.get("shiftId", "")))
				Hitches.record(&"shift_closed",stamp)
			"error":
				in_flight=0
				active_actions.clear()
				var error:Variant=message.get("error",{})
				var status:=int(error.get("status",500)) if error is Dictionary else 500
				if not authenticated or (awaiting_baseline and status in [401,403,404]):
					close()
				realtime_error.emit(Feedback.record("WS",status,error))
	if connection_started and (not authenticated or awaiting_baseline) and Time.get_ticks_msec()-(subscribed_at if authenticated else started_at)>=12000:
		_transport_lost(-1,"Connection timed out")
		return
	_send_due()

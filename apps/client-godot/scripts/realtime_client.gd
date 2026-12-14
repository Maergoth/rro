class_name RroRealtimeClient
extends Node

static func claim_race(id: String, message: String) -> bool:
	return id.begins_with("task.claim-") and message in ["A coworker already owns this task.","A coworker owns this task.","Available task not found."]

signal connected_to_world
signal snapshot_received(snapshot: Dictionary)
signal action_queued
signal command_acknowledged(command_id: String, result: Dictionary)
signal command_rejected(command_id: String, message: String)
signal realtime_error(message: String)
signal shift_closed(shift_id: String)

var final_pay: Dictionary={}
var socket := WebSocketPeer.new()
var token := ""
var server_url := "http://127.0.0.1:8788"
var subscribed_shift_id := ""
var authenticated := false
var auth_sent := false
var connection_started := false
var pending_commands: Array[Dictionary] = []
const SEND_MS := 1000
const GRACE_MS := 150
var auth_at := 0
var clock_offset := 0
var round_trip := 0
var next_send := 0
var in_flight := 0
var active_actions: Dictionary = {}
var last_layout: Dictionary = {}

func connect_world(base_url: String, session_token: String) -> void:
	close()
	# Full snapshots include layout cells, party tasks and role equipment.
	socket.inbound_buffer_size=4*1024*1024
	server_url = base_url
	token = session_token
	var ws_url := base_url.replace("https://", "wss://").replace("http://", "ws://").trim_suffix("/") + "/v1/realtime"
	var error := socket.connect_to_url(ws_url)
	if error != OK:
		realtime_error.emit("Could not open the realtime connection.")
		return
	connection_started = true
	set_process(true)

func subscribe(shift_id: String) -> void:
	subscribed_shift_id = shift_id
	if authenticated:
		send_message({"type":"subscribe","shiftId":shift_id,"compact":true,"liveLayout":true})

func _restore_layout(state_data: Dictionary) -> void:
	if state_data.has("layout"):
		last_layout = state_data.layout
	elif state_data.has("liveLayout"):
		# Share fixed geometry without changing the layout in a previous frame.
		var layout := last_layout.duplicate()
		var moving: Dictionary = state_data.liveLayout
		for key in ["crewPositions", "tools", "impacts", "restroomTrip"]:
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
			action_queued.emit()
	else:command_rejected.emit.call_deferred(command_id,"The link is busy. Please try again.")
	return command_id

# Combine consecutive directions, preserving turns, releases and the order
# of movement relative to a visit or other action in the same packet.
func queue_motion(shift_id: String,direction: Vector2,seq: int,fast:=false) -> void:
	if not connection_started:return
	var at:=Time.get_ticks_msec()
	var previous: Dictionary=pending_commands.back() if pending_commands else {}
	var crossed:=authenticated and previous and int(previous.at)<next_send and at>=next_send
	if previous.get("type")!="move" or crossed or int(previous.payload.seq)-int(previous.payload.begin)>=74:
		send_command("move",shift_id,{"runs":[],"seq":seq,"begin":seq})
		previous=pending_commands.back()
	if previous.get("type")!="move":return
	var runs: Array=previous.payload.runs
	if runs and runs.back()[0]==direction.x and runs.back()[1]==direction.y and (runs.back().size()==4)==fast:
		runs.back()[2]+=1
	else:runs.append([direction.x,direction.y,1,true] if fast else [direction.x,direction.y,1])
	previous.payload.seq=seq
	previous.at=at

# Use monotonic time throughout a shift. A local wall-clock change must
# never change a click's position in the crew's shared timeline.
func sync_clock(ready: Dictionary) -> void:
	var now:=Time.get_ticks_msec()
	round_trip=maxi(0,now-int(ready.get("clientSentMs",auth_at)))
	clock_offset=int(ready.serverTime)+roundi(round_trip*.5)-now
	next_send=boundary_after(now)

func boundary_after(at: int) -> int:
	return at+SEND_MS-posmod(at+clock_offset,SEND_MS)

func flush_inputs(now: int) -> void:
	if not authenticated or not pending_commands:return
	# Godot can deliver input before _process in the very frame that spans
	# a boundary. Keep clicks at or after it for the next shared contest.
	var cutoff:=boundary_after(now)-SEND_MS
	var batch: Array[Dictionary]=[]
	while pending_commands and int(pending_commands[0].at)<cutoff:
		var item: Dictionary=pending_commands.pop_front()
		# Only a paused client or a slow handshake can fall outside this
		# contest. Submit that work at the oldest still admissible instant.
		item.issuedAt=clock_offset+maxi(int(item.at),now-SEND_MS-GRACE_MS)
		item.ageMs=clampi(now-int(item.at),0,SEND_MS)
		item.erase("at")
		batch.append(item)
	if not batch:return
	in_flight+=1
	send_message({"type":"commands","shiftId":subscribed_shift_id,"sentAt":now+clock_offset,"commands":batch})

func apply_reply(answer: Dictionary) -> void:
	var id:=str(answer.commandId)
	var ticket: String=active_actions.get(id,{}).get("ticket","")
	var tracked:=active_actions.erase(id)
	if not answer.has("error"):
		command_acknowledged.emit(id,answer.result)
		return
	if not tracked and not id.begins_with("move-"):return
	# A lost claim can have several predicted steps, even across two
	# packets. Cancel just those steps and report the conflict once.
	if ticket and id.begins_with("task.claim-"):
		for other in active_actions.keys():
			if active_actions[other].ticket==ticket:active_actions.erase(other)
		pending_commands=pending_commands.filter(func(item):return item.payload.get("taskId","")!=ticket)
	command_rejected.emit(id,answer.error.message)

func has_inputs() -> bool:
	return connection_started and (in_flight>0 or not pending_commands.is_empty())

func send_message(message: Dictionary) -> void:
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.send_text(JSON.stringify(message))

func close() -> void:
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.close(1000, "Client leaving")
	socket = WebSocketPeer.new()
	authenticated = false
	auth_sent = false
	connection_started = false
	pending_commands.clear()
	active_actions.clear()
	in_flight=0
	next_send=0
	clock_offset=0
	round_trip=0
	last_layout={}
	subscribed_shift_id=""
	set_process(false)

func _process(_delta: float) -> void:
	if not connection_started:
		return
	socket.poll()
	var state := socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN and not auth_sent:
		auth_at=Time.get_ticks_msec()
		send_message({"type":"auth","token":token,"clocked":true,"clientSentMs":auth_at})
		auth_sent = true
	elif state == WebSocketPeer.STATE_CLOSED:
		var reason := socket.get_close_reason()
		connection_started = false
		authenticated = false
		auth_sent = false
		set_process(false)
		active_actions.clear()
		if reason != "Client leaving":
			realtime_error.emit("Realtime disconnected." if reason.is_empty() else "Realtime disconnected: %s" % reason)
		return
	while socket.get_available_packet_count() > 0:
		var message = JSON.parse_string(socket.get_packet().get_string_from_utf8())
		if not message is Dictionary:
			continue
		match str(message.get("type", "")):
			"ready":
				sync_clock(message)
				authenticated = true
				connected_to_world.emit()
				if not subscribed_shift_id.is_empty():
					subscribe(subscribed_shift_id)
			"snapshot":
				var state_data: Dictionary=message.data
				_restore_layout(state_data)
				snapshot_received.emit(state_data)
			"commands.ack":
				in_flight=maxi(0,in_flight-1)
				for answer in message.replies:apply_reply(answer)
			"command.ack":
				command_acknowledged.emit(str(message.get("commandId", "")), message.get("result", {}))
			"shift.closed":
				final_pay=message.pay if message.get("pay") is Dictionary else {}
				shift_closed.emit(str(message.get("shiftId", "")))
			"error":
				in_flight=0
				active_actions.clear()
				realtime_error.emit(str(message.get("error", {}).get("message", "Realtime command failed.")))
	var now:=Time.get_ticks_msec()
	if authenticated and now>=next_send:
		flush_inputs(now)
		next_send=boundary_after(now)

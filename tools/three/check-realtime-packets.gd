extends SceneTree
## Headless loopback. Fixtures carry no account, save data or production token.
const Client:=preload("res://scripts/realtime_client.gd")
const Hitches:=preload("res://scripts/frame_hitches.gd")
var client:=Client.new()
var server:=TCPServer.new()
var peer:=WebSocketPeer.new()
var history:Array=[]
var snapshots:Array[Dictionary]=[]
var observations:Array[Dictionary]=[]

func _initialize() -> void:
	run.call_deferred()

func send(message:Dictionary) -> void:
	assert(peer.send_text(JSON.stringify(message))==OK)

func run() -> void:
	create_timer(6.).timeout.connect(quit.bind(1))
	root.add_child(client)
	Hitches.watch(client)
	client.snapshot_received.connect(func(s):
		history.append(int(s.sequence))
		snapshots.append(s)
		observations.append(Hitches.context.duplicate()))
	client.command_acknowledged.connect(func(_id,result):history.append(int(result.sequence)))
	assert(server.listen(0,"127.0.0.1")==OK)
	client.connect_world("http://127.0.0.1:%d"%server.get_local_port(),"fixture")
	client.subscribe("simulation")
	while not server.is_connection_available():await process_frame
	assert(peer.accept_stream(server.take_connection())==OK)
	while not peer.get_available_packet_count():
		peer.poll()
		await process_frame
	var auth:Dictionary=JSON.parse_string(peer.get_packet().get_string_from_utf8())
	assert(auth.type=="auth")
	var now:=int(Time.get_unix_time_from_system()*1000.)
	send({"type":"ready","serverTime":now,"clientSentMs":auth.clientSentMs})
	while not peer.get_available_packet_count():
		peer.poll()
		await process_frame
	var subscribe:Dictionary=JSON.parse_string(peer.get_packet().get_string_from_utf8())
	assert(subscribe.type=="subscribe" and subscribe.liveLayout)
	# Send one burst: full, acknowledgment, two compact frames, full. Catch
	# out-of-order delivery, stale room data, and mutation of earlier frames.
	var payload:="P".repeat(Client.ASYNC_BYTES+100)
	var fixed:={"cells":[{"x":1}],"objects":[],"crewPositions":[{"x":1}],"restroomTrips":[{"stall":2}]}
	send({"type":"snapshot","data":{"serverTime":now,"sequence":1,"layout":fixed,"content":payload}})
	send({"type":"commands.ack","replies":[{"commandId":"probe","result":{"sequence":2}}]})
	send({"type":"snapshot","data":{"serverTime":now+1,"sequence":3,"content":payload,"liveLayout":{"tools":[{"id":"broom"}],"crewPositions":[{"x":2}]}}})
	send({"type":"snapshot","data":{"serverTime":now+2,"sequence":4,"liveLayout":{"impacts":[{}]}}})
	fixed.cells[0].x=5
	send({"type":"snapshot","data":{"serverTime":now+3,"sequence":5,"layout":fixed}})
	while history.size()<5:
		peer.poll()
		await process_frame
	assert(history==[1,2,3,4,5])
	var a:Dictionary=snapshots[0].layout
	var b:Dictionary=snapshots[1].layout
	var c:Dictionary=snapshots[2].layout
	var d:Dictionary=snapshots[3].layout
	assert(a.restroomTrips and a.crewPositions[0].x==1 and not a.has("tools"))
	assert(is_same(a.cells,b.cells) and b.crewPositions[0].x==2 and not b.has("restroomTrips"))
	assert(is_same(b.cells,c.cells) and c.impacts and not c.has("tools") and not c.has("crewPositions"))
	assert(not is_same(d.cells,c.cells) and d.cells[0].x==5 and not d.has("_compact_geometry"))
	assert(observations[0].off_thread and observations[1].off_thread and not observations[2].off_thread)
	assert(observations[1].compact and observations[1].server_gap_ms==1)
	assert("payload" not in observations[0] and "content" not in observations[0])
	# Two missing baselines request just one fresh copy. A receipt in the
	# middle must survive the gap, and a late room must stay off screen.
	var action_id:=client.send_command("guest.course","simulation",{"private":"SECRET"})
	while not peer.get_available_packet_count():
		peer.poll()
		await process_frame
	var command:Dictionary=JSON.parse_string(peer.get_packet().get_string_from_utf8())
	assert(command.type=="commands" and command.commands[0].id==action_id)
	for i in 2:
		send({"type":"diner","shiftId":"simulation","serverTime":now+4+i,"data":{}})
	send({"type":"snapshot","data":{"shift":{"id":"old"},"layout":fixed,"sequence":999}})
	send({"type":"snapshot","data":{"shift":{"id":"simulation"},"rosterRemoved":[],"liveLayout":{},"sequence":888}})
	send({"type":"commands.ack","serverMs":2,"replies":[{"commandId":action_id,"result":{"sequence":6}}]})
	while history.size()<6 or not peer.get_available_packet_count():
		peer.poll()
		await process_frame
	var resync:Dictionary=JSON.parse_string(peer.get_packet().get_string_from_utf8())
	assert(resync.type=="subscribe" and resync.shiftId=="simulation" and client.awaiting_baseline)
	assert(history==[1,2,3,4,5,6] and not client.active_actions and client.in_flight==0)
	send({"type":"snapshot","data":{"shift":{"id":"simulation"},"layout":fixed,"sequence":7,"presences":[{"characterId":"server","poseKey":2}]}})
	while history.size()<7:
		peer.poll()
		await process_frame
	assert(not client.awaiting_baseline and client.pose_keys[2]=="server")
	assert(history.back()==7 and not peer.get_available_packet_count())
	# A rejected walk must not drop intervening clicks or change their turn.
	client.queue_motion("simulation",Vector2.RIGHT,10)
	var first:=client.send_command("task.claim","simulation",{"taskId":"A"})
	var deadline:=client.next_action
	client.queue_motion("simulation",Vector2.RIGHT,11)
	var second:=client.send_command("task.action","simulation",{"taskId":"A"})
	client.queue_motion("simulation",Vector2.ZERO,12)
	client.queue_motion("other",Vector2.LEFT,1)
	client.discard_motion("simulation")
	assert(client.pending_commands.size()==3 and client.next_action==deadline)
	assert(client.pending_commands[0].id==first and client.pending_commands[1].id==second)
	assert(client.active_actions.has(first) and client.active_actions.has(second))
	assert(client.pending_commands[2].shiftId=="other" and client.pending_commands[2].payload.seq==1)
	# Leaving must join an outstanding worker and discard its stale result.
	client._start_decode(JSON.stringify({"type":"snapshot","data":{"sequence":8,"content":payload}}).to_utf8_buffer())
	client.close()
	assert(not client.decoding and not client.last_layout and not client.connection_started)
	assert(history.size()==7)
	peer.close()
	server.stop()
	Hitches.stop(client)
	var log_file:=FileAccess.open(Hitches.ACTION_PATH,FileAccess.READ)
	var line:=log_file.get_as_text().strip_edges().split("\n")[-1]
	var timing:Dictionary=JSON.parse_string(line)
	assert(timing.server_ms==2 and timing.total_ms==timing.queue_ms+timing.reply_ms and timing.queue_ms>=0)
	assert(not timing.rejected and "SECRET" not in line and action_id not in line)
	client.free()
	print("PASS Ordered snapshots, one resubscription after missing pairs, receipt timing, private fields and disconnect")
	quit()

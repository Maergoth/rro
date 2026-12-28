extends SceneTree
const Hitches:=preload("res://scripts/frame_hitches.gd")
const Room:=preload("res://scripts/iso_room.gd")

class Street extends Node:
	var stage:=SubViewport.new()
	func _ready() -> void:
		add_child(stage)
	func street_stats() -> Dictionary:
		return {"zone":"street","driving":true,"speed_mps":18.}

func _initialize() -> void:
	run.call_deferred()

func fail(message:String) -> void:
	push_error(message)
	quit(1)

func run() -> void:
	if not Hitches.slow(19000,4000) or Hitches.slow(17500,16667) or Hitches.slow(8500,2100):
		return fail("Adaptive frame thresholds")
	var room:=Room.new()
	var floor_screen:=Control.new()
	root.add_child(floor_screen)
	floor_screen.add_child(room)
	room.set_meta("loading_phase","shaders")
	Hitches.watch(room)
	Hitches.normal=4000
	Hitches.action(100,520,1300,170,true)
	Hitches.action(100,110,120,-1,false)
	if Hitches.actions[0].queue_ms!=420 or Hitches.actions[0].transit_and_poll_ms!=610 or not Hitches.actions[0].rejected:
		return fail("Incorrect action latency attribution")
	if Hitches.actions[1].has("server_ms") or Hitches.actions[1].has("transit_and_poll_ms"):
		return fail("Legacy reply invented server timing")
	for i in 100:Hitches.action(1,2,3,0,false)
	if Hitches.actions.size()!=64 or Hitches.actions.back().additional_replies!=38:return fail("Unbounded reply metrics")
	Hitches.snapshot({"layout":{"width":68,"height":46,"crewPositions":[{}]},"serverTime":321,"parties":[{"name":"PRIVATE"}]},501)
	Hitches.record(&"guest_routes",Time.get_ticks_usec()-36000)
	Hitches.prev=Time.get_ticks_usec()-39000
	Hitches.before_draw=Hitches.prev+15000
	Hitches.after_draw=Hitches.prev+35000
	Hitches.boundary()
	for i in 2:
		Hitches.prev=Time.get_ticks_usec()-7000
		Hitches.boundary()
	var street:=Street.new()
	root.add_child(street)
	Hitches.watch(street)
	if Hitches.owner_id!=room.get_instance_id():return fail("Preview took over the active restaurant")
	# clear_screen queues the restaurant hierarchy, then reattaches the
	# retained street before the old floor has actually left the tree.
	floor_screen.queue_free()
	Hitches.watch(street)
	if Hitches.owner_id!=street.get_instance_id() or Hitches.context:return fail("Street did not get a fresh watch")
	var file:=FileAccess.open(Hitches.PATH,FileAccess.READ)
	if not file:return fail("No hitch log")
	var lines:=file.get_as_text().strip_edges().split("\n")
	var row:Dictionary=JSON.parse_string(lines[-1])
	if row.scene.get("loading_phase")!="shaders":
		return fail("Missing room warmup phase")
	if row.scene.snapshot_sequence!=1 or row.scene.draw_span_ms!=20 or row.scene.before_draw_ms!=15 or row.next_ms.size()!=2 or not row.build:
		return fail("Incorrect trace intervals or context")
	if row.scene.server_ms!=321 or row.stages_ms.guest_routes<36. or row.frame_ms<39. or "PRIVATE" in lines[-1]:
		return fail("Missing stage timing or unexpected packet contents")
	file.close()
	await process_frame
	if is_instance_valid(room) or Hitches.owner_id!=street.get_instance_id():return fail("Old floor cleared the new street watch")
	Hitches.street_event(street,&"block_build",Time.get_ticks_usec()-12000)
	Hitches.prev=Time.get_ticks_usec()-41000
	Hitches.boundary()
	street.free()
	if Hitches.owner_id or process_frame.is_connected(Hitches.boundary):return fail("Retired street leaked the watch")
	file=FileAccess.open(Hitches.PATH,FileAccess.READ)
	lines=file.get_as_text().strip_edges().split("\n")
	row=JSON.parse_string(lines[-1])
	if row.scene.zone!="street" or not row.scene.driving or row.stages_ms.block_build<12. or row.scene.has("server_ms"):
		return fail("Missing driving sample or stale room context")
	file.close()
	print("PASS Individual frame gap, adaptive baseline, stage and packet counts, private fields omitted, room to street handoff, worker flushed")
	quit()

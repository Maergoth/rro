extends SceneTree
const Hitches:=preload("res://scripts/frame_hitches.gd")
const Room:=preload("res://scripts/iso_room.gd")

func _initialize() -> void:
	run.call_deferred()

func fail(message:String) -> void:
	push_error(message)
	quit(1)

func run() -> void:
	if not Hitches.slow(19000,4000) or Hitches.slow(17500,16667) or Hitches.slow(8500,2100):
		return fail("Adaptive frame thresholds")
	var room:=Room.new()
	root.add_child(room)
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
	Hitches.boundary()
	Hitches.stop(room)
	var file:=FileAccess.open(Hitches.PATH,FileAccess.READ)
	if not file:return fail("No hitch log")
	var lines:=file.get_as_text().strip_edges().split("\n")
	var row:Dictionary=JSON.parse_string(lines[-1])
	if row.scene.get("loading_phase")!="shaders":
		return fail("Missing room warmup phase")
	if row.scene.server_ms!=321 or row.stages_ms.guest_routes<36. or row.frame_ms<39. or "PRIVATE" in lines[-1]:
		return fail("Missing stage timing or unexpected packet contents")
	file.close()
	room.queue_free()
	print("PASS Individual frame gap, adaptive baseline, stage and packet counts, private fields omitted, worker flushed")
	quit()

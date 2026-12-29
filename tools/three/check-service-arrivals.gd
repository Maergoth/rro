extends "check-diners.gd"
## Time the live floor after furnishing. Pass -- baseline for the original
## synchronous cast on a separate cold process with the same residents.
var floor_view:=preload("res://scripts/restaurant_floor.gd").new()

func population() -> int:
	return view.diners.guests.size()+view.coworkers.crew.size()

func run() -> void:
	root.size=Vector2i(1600,900)
	root.add_child(floor_view)
	floor_view.local_id="worker"
	floor_view.iso=view
	view.playable=true
	floor_view.add_child(view)
	floor_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	floor_view.set_process(false)
	view.set_process(false)
	var player:={"characterId":"worker","kind":"employee","roleId":"server","name":"Sid",
		"outfit":"casual","primaryColor":"#487a78","secondaryColor":"#f7c586",
		"x":2.5,"y":1.5,"directionX":0.,"directionY":1.}
	var state:={"layout":layout(),"serverTime":9000,"restaurant":{"id":"r"},
		"presences":[player],"shift":{"id":"rush"},"parties":[],"dutySlots":[]}
	state.layout.crewPositions=[]
	floor_view.set_snapshot(state)
	view.eye_level(true)
	assert(view.actors.has("worker"))
	var own=view.actors.worker.actor
	state.parties=[
		{"id":"a","size":5,"kind":"npc","state":"ordering","tableObjectId":"north"},
		{"id":"b","size":2,"kind":"npc","state":"waiting","tableObjectId":"west"},
		{"id":"c","size":3,"kind":"npc","state":"dining","tableObjectId":"east",
			"servedMeals":[null,{"menuId":"house"},null],"servedDrinks":[{"id":"soda"},null,null]}]
	state.shift.openingQueue=[{"id":"line","size":2,"arrivedAt":100}]
	for role in ["server","host-busser","chef","bartender"]:
		var i:int=state.dutySlots.size()
		state.dutySlots.append({"id":role,"staffing":"npc","roleId":role,"slotIndex":0,"npc":{"name":"Crew"+str(i),"level":1}})
		state.layout.crewPositions.append({"id":role,"x":3.5+i,"y":5.})
	var started:=Time.get_ticks_usec()
	if "baseline" in OS.get_cmdline_user_args():
		view.update_snapshot(state,"worker")
		var elapsed:=Time.get_ticks_usec()-started
		assert(population()==16)
		print("Synchronous cast of 16, snapshot %d us"%elapsed)
		floor_view.free()
		quit()
		return
	floor_view.set_snapshot(state)
	var update:=Time.get_ticks_usec()-started
	assert(not population() and view.arrivals.pending and view.actors.worker.actor==own)
	var frames:=0
	var peak:=0
	var sum:=0
	var trace:="trace" in OS.get_cmdline_user_args()
	const Hitches=preload("res://scripts/frame_hitches.gd")
	while view.arrivals.pending and frames<480:
		await process_frame
		var before:=population()
		if trace:
			Hitches.watch(view)
			Hitches.stages.clear()
		started=Time.get_ticks_usec()
		view.arrivals.advance(view)
		var elapsed:=Time.get_ticks_usec()-started
		if trace and elapsed>3000:print("Frame ",frames,"  ",Hitches.stages)
		peak=maxi(peak,elapsed)
		sum+=elapsed
		frames+=1
		view.arrivals.advance(view)
		assert(population()-before in [0,1])
		if frames%5==0:
			var count:=population()
			state.serverTime+=80
			floor_view.set_snapshot(state)
			assert(count==population())
	assert(population()==16 and not view.arrivals.pending and view.actors.worker.actor==own)
	var diners=view.diners.guests
	assert(diners["c/1"].plate.visible and not diners["c/0"].plate.visible)
	assert(diners["c/0"].cup.visible and diners["a/4"].sit==1.)
	assert(diners["line/0"].queued and diners["line/1"].wait!=diners["line/0"].wait)
	assert(diners["b/0"].wait!=diners["b/1"].wait and diners["b/0"].actor.position!=diners["b/1"].actor.position)
	print("Streamed cast of 16, snapshot %d us, %d frames, peak slice %d us, combined slices %d us"%[update,frames,peak,sum])
	# A newer roster supersedes a queued request even without another packet.
	var original=diners["c/1"].actor
	state.shift.openingQueue=[{"id":"old","size":3,"arrivedAt":100}]
	state.dutySlots[1].npc.name="Alex"
	floor_view.set_snapshot(state)
	assert(not view.coworkers.crew.has("host-busser"))
	# Interrupt an already allocated crew rig. Even a one-microsecond
	# frame allowance must eventually advance the uniform by one piece.
	for i in 120:
		view.arrivals._worker(view,Time.get_ticks_usec()+1)
		if view.arrivals.fitting:break
		await process_frame
	var interrupted=view.arrivals.fitting
	assert(interrupted and not interrupted.visible)
	view.arrivals._worker(view,Time.get_ticks_usec()+1)
	assert(view.arrivals.fitted_parts>0)
	await process_frame
	state.shift.openingQueue=[{"id":"new","size":1,"arrivedAt":100}]
	state.dutySlots[1].npc.name="Cameron"
	state.parties[2].servedMeals=[]
	floor_view.set_snapshot(state)
	assert(not is_instance_valid(interrupted) and view.arrivals.paints.is_empty())
	assert(not diners["c/1"].plate.visible and diners["c/1"].actor==original)
	view.set_process(true)
	for i in 180:
		if not view.arrivals.pending:break
		await process_frame
	assert(not view.arrivals.pending and diners.has("new/0") and not diners.has("old/0"))
	assert(view.coworkers.crew["host-busser"].display_name=="Cameron")
	state.shift.openingQueue=[{"id":"late","size":2,"arrivedAt":100}]
	floor_view.set_snapshot(state)
	assert(view.arrivals.pending)
	view.update_snapshot({"layout":state.layout,"restaurant":state.restaurant},"",true)
	assert(not view.arrivals.pending and not view.arrivals.uniform and view.coworkers.crew.size()==4)
	await process_frame
	assert(not diners.has("late/0"))
	print("Cold join, superseded roster, plate updates and return to the street passed.")
	floor_view.free()
	quit()

extends SceneTree
## Three pans cook alongside prep. A paid order uses the same controls.
class TestSession:
	extends RroSessionStore
	func load_server_url() -> String:return OS.get_environment("RRO_CAREER_URL")
	func load_token() -> String:return OS.get_environment("RRO_CAREER_TOKEN")
	func save_server_url(_url: String) -> void:pass
	func save_token(_token: String) -> void:pass
	func clear() -> void:pass

class Fixture:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		store=TestSession.new()
		super._ready()
	func load_server_url() -> String:return store.load_server_url()
	func start_client() -> void:
		api.get_json("/v1/bootstrap",func(ok: bool,data: Dictionary,_code: int) -> void:
			if not ok:return
			bootstrap=data
			join_shift(OS.get_cmdline_user_args()[0],"employee","cook"))

var screen:=Fixture.new()
var stage:="joining as a cook"
const Recipe=preload("res://scripts/recipe_target.gd")
const TimerDial=preload("res://scripts/egg_timer.gd")

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("Pan fixture failed while "+stage+" — "+reason)
	quit(1)

func task(id: String) -> Dictionary:
	for item in screen.latest_snapshot.tasks:
		if item.id==id:return item
	return {}

func capture(file: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join(file))!=OK:fail("Could not save "+file)

func start(id: String):
	var panel:=screen.current_task_panel
	panel.select_task(task(id))
	await process_frame
	if not is_instance_valid(panel.begin) or panel.begin.disabled or not panel.begin.is_visible_in_tree():
		fail("Start activity is missing")
		return null
	panel.begin.pressed.emit()
	while not is_instance_valid(screen.activity_window) or not screen.activity_window.received:await process_frame
	return screen.activity_window

func start_pan(id: String):
	var round_view=await start(id)
	var view=round_view.workspace
	if not view.live_grill or view.buttons[0].disabled:
		fail("Start pan is unavailable")
		return null
	var drawer=round_view.drawer
	var kind: String=drawer.protein
	var selected:=0
	if kind:
		selected=-12 if kind=="steak" else 6
		var choice: Button=drawer.bins[kind][selected]
		if not choice.is_visible_in_tree() or choice.disabled:
			fail("No cut choice before heating")
			return null
		var click:=InputEventMouseButton.new()
		click.position=choice.get_global_rect().get_center()
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=true
		root.push_input(click,true)
		click=click.duplicate()
		click.pressed=false
		root.push_input(click,true)
		await process_frame
		if drawer.chosen!=selected or not round_view.pan_tip.text.contains("%") or round_view.pan_active:
			fail("Clicking a thickness must preview the choice without starting the pan")
			return null
		if stage=="turning a time-limited sear in person":await capture("career-protein-drawer.png")
	view.buttons[0].pressed.emit()
	view.buttons[0].pressed.emit()
	round_view.return_ticket()
	if not round_view.waiting or not round_view.release.disabled or not round_view.risk.disabled:
		fail("Conflicting controls available before acknowledgment")
		return null
	while round_view.waiting or not round_view.pan_active:await process_frame
	if kind and (not drawer.locked or not round_view.pan_tip.text.contains(str(absi(selected))+"%")):
		fail("Started pan did not use the selected thickness")
		return null
	if round_view.release.text!="Step away" or round_view.release.disabled:
		fail("Cannot leave a working burner")
		return null
	for i in 9:
		var turn:=InputEventKey.new()
		turn.keycode=KEY_RIGHT
		turn.pressed=true
		view._input(turn)
	if view.turn_degrees!=90.:
		fail("The grill failed to register a quarter turn")
		return null
	return round_view

func step_away(id: String,round_view) -> void:
	round_view.release.pressed.emit()
	round_view.release.pressed.emit()
	if is_instance_valid(screen.activity_window):
		fail("Step away must immediately return to the floor")
		return
	# The start receipt may have arrived before the first hot snapshot.
	# Wait for confirmation of both the start and the exit before checking.
	while not task(id).context.get("panActive") or task(id).context.get("panAttended"):await process_frame
	var pan:=task(id)
	if not pan.context.get("panActive") or pan.claimedByCharacterId!=screen.bootstrap.character.id or pan.phaseIndex!=0:
		fail("A pan was released or scored early")

func focused_pan(id: String,expected_angle: int) -> bool:
	while true:
		var station=screen.activity_window
		if is_instance_valid(station) and station.task_id==id and station.received and station.pan_active and not station.waiting and not station.claim_pending and task(id).context.get("panAttended"):
			if roundi(absf(station.workspace.turn_degrees))!=expected_angle or task(id).actionCount!=0:
				fail("Returning to the burner changed its rotation or scored it")
				return false
			return true
		await process_frame
	return false

func reopen_grill(own: Array) -> bool:
	stage="opening an unattended pan from the kitchen reading"
	var note=screen.visit_note
	var resume: Button=note.grill_buttons.get(own[0])
	if note.grill_buttons.size()!=3 or not is_instance_valid(resume) or not resume.is_visible_in_tree() or resume.disabled:
		fail("Kitchen visit must offer Open grill on each of the cook's three pans")
		return false
	resume.pressed.emit()
	if not await focused_pan(own[0],90):return false
	var station=screen.activity_window
	var key:=InputEventKey.new()
	key.keycode=KEY_RIGHT
	key.pressed=true
	root.push_input(key,true)
	key.pressed=false
	root.push_input(key,true)
	if roundi(absf(station.workspace.turn_degrees))!=100:
		fail("The reopened pan was not interactive")
		return false
	if not station.help.text.contains("standard thickness") or not station.pan_tip.text.contains("timer") or screen.latest_snapshot.get("eggTimer"):
		fail("Returning to a cut must show its base time, thickness and optional timer")
		return false
	await capture("career-pan-focus.png")
	stage="switching between active pans on a full stove"
	for i in [1,0]:
		var destination: Button=station.grill_queue.buttons.get(own[i])
		if not is_instance_valid(destination) or not destination.is_visible_in_tree() or destination.disabled:
			fail("A full range must still permit switching existing pans")
			return false
		destination.pressed.emit()
		if not await focused_pan(own[i],90 if i else 100):return false
		if screen.activity_window!=station or task(own[1-i]).context.get("panAttended") or screen.latest_snapshot.kitchen.occupied!=6:
			fail("Switching focus must keep one grill open and all six burners occupied")
			return false
	await step_away(own[0],station)
	print("Verified Open grill, switching between occupied burners, and retained independent rotations")
	return true

func shared_burners(args: PackedStringArray) -> void:
	var own: Array=[args[1],args[2],args[4],args[6],args[7],args[8],args[9]]
	var panel:=screen.current_task_panel
	var board=panel.burners
	stage="checking an out-of-service stove"
	panel.select_task(task(own[0]))
	await process_frame
	if not board.visible or not panel.begin.disabled or board.kitchen.capacity!=0 or board.kitchen.disabled!=6:
		fail("Searing should be disabled with all six burners out of service")
		return
	await capture("career-pan-disabled.png")
	print("Repair the range")
	while board.kitchen.available!=6:await process_frame
	stage="another cook fills the range while Reese is choosing a pan"
	var cold=await start(own[0])
	# The local recipe can now open before the shared claim arrives.
	while task(own[0]).state!="claimed":await process_frame
	print("Maya takes six burners")
	while board.kitchen.available!=0:await process_frame
	if board.kitchen.occupied!=6 or not cold.workspace.buttons[0].disabled or cold.release.disabled:
		fail("A cold claim should still respond to a full stove")
		return
	cold.workspace.buttons[0].pressed.emit()
	if cold.waiting:
		fail("This burner is already taken")
		return
	cold.release.pressed.emit()
	while task(own[0]).state!="open":await process_frame
	print("Maya frees three burners")
	while board.kitchen.available!=3:await process_frame
	stage="sharing one six-burner range"
	for i in 3:
		var active=await start_pan(own[i])
		await step_away(own[i],active)
	panel.select_task(task(own[3]))
	await process_frame
	if not panel.begin.disabled or board.kitchen.capacity!=6 or board.kitchen.occupied!=6:
		fail("A seventh pan should be blocked")
		return
	for i in 6:
		if not board.labels[i].text.contains("Maya" if i<3 else "You"):
			fail("The burner board should identify each cook, got "+board.labels[i].text)
			return
	while screen.current_floor.visits_blocked:await process_frame
	screen.current_floor.request_visit("kitchen")
	while not screen.latest_snapshot.get("checkResult"):await process_frame
	var note=screen.visit_note
	if note.pan_buttons.size()!=3 or not note.pan_buttons.has(own[0]):
		fail("Maya's pans cannot be turned by Reese")
		return
	await capture("career-pan-shared.png")
	if not await reopen_grill(own):return
	panel.select_task(task(own[3]))
	await process_frame
	print("Install second range")
	stage="starting seven pans and inspecting six at once"
	while board.kitchen.capacity!=12:await process_frame
	if panel.begin.disabled:
		fail("A free burner should unblock the selected ticket")
		return
	for i in range(3,7):
		var active=await start_pan(own[i])
		await step_away(own[i],active)
	while screen.current_floor.visits_blocked:await process_frame
	if board.kitchen.occupied!=10 or board.kitchen.available!=2:
		fail("The second range should contribute six more burners")
		return
	board.page_button.pressed.emit()
	if not board.labels[3].text.contains("10") or not board.labels[3].text.contains("You"):
		fail("Missing shared slot 10")
		return
	print("Inspect the larger kitchen")
	while not task(own[6]).context.get("panCue"):await process_frame
	screen.current_floor.request_visit("kitchen")
	while note.pan_buttons.size()!=7:await process_frame
	var zones: Array[Rect2]=[]
	for i in 6:
		var btn: Button=note.pan_buttons[own[i]]
		if not btn.is_visible_in_tree() or btn.disabled or btn.size.x<120:
			fail("First page should show six enabled controls")
			return
		for rect in zones:
			if btn.get_global_rect().intersects(rect):
				fail("Two burner controls overlap")
				return
		zones.append(btn.get_global_rect())
	if note.pan_buttons[own[6]].is_visible_in_tree() or not note.alert.text.contains("Pan 10"):
		fail("The seventh pan belongs on page two but its sensed cue should remain visible")
		return
	await capture("career-pan-grid.png")
	note.forward.pressed.emit()
	await process_frame
	if not note.pan_buttons[own[6]].is_visible_in_tree() or note.pan_buttons[own[0]].is_visible_in_tree():
		fail("Wrong pan on page two")
		return
	note.pan_buttons[own[6]].pressed.emit()
	while task(own[6]).actionCount!=1:await process_frame
	if board.kitchen.occupied!=9 or task(own[0]).actionCount!=0:
		fail("Only the selected burner should free up")
		return
	print("Verified shared burners, no heat, six-slot contention, seven personal pans and a second-page turn")
	screen.free()
	await create_timer(.25).timeout
	quit(0)

func run() -> void:
	create_timer(40.0).timeout.connect(fail.bind("timeout"))
	if Recipe.cook_time(480)!="8:00" or Recipe.cook_time(90)!="1:30" or Recipe.cook_time(6.9)!="0:07":
		return fail("Heat times need minutes and seconds")
	for tick in 219:
		var seconds:=TimerDial.wind(tick*2.)
		if seconds!=(tick if tick<=60 else 60+(tick-60)*5 if tick<=168 else 600+(tick-168)*60):
			return fail("Timer skipped a detent at "+str(tick))
	if TimerDial.wind(900.)!=3600 or TimerDial.wind(-80.)!=0:return fail("Dial limits")
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	var args:=OS.get_cmdline_user_args()
	var pan_id:=args[1]
	var other_id:=args[2]
	var timed_id:=args[3]
	var third_id:=args[4]
	var prep_id:=args[5]
	while not is_instance_valid(screen.current_task_panel) or not screen.realtime.authenticated:await process_frame
	if args.size()>6:
		await shared_burners(args)
		return
	stage="turning a time-limited sear in person"
	var round_view=await start_pan(timed_id)
	if not round_view.last_seen.challenge.timeLimitMs:
		fail("Missing order deadline")
		return
	var first: Dictionary=round_view.last_seen.challenge
	var base: float=first.recipe.portion.baseSeconds
	if base<360. or not round_view.help.text.contains(Recipe.cook_time(base)):
		return fail("Missing reference duration for the requested finish")
	if absf(first.target*round_view.workspace.pan_scale/1000.-base*.88)>.01:
		return fail("Actual elapsed heat must reflect the selected 12% thinner cut")
	if task(timed_id).actionCount!=0:return fail("Heat should never advance a step on its own")
	await step_away(timed_id,round_view)
	while screen.current_floor.visits_blocked:await process_frame
	screen.current_floor.request_visit("kitchen")
	while not screen.visit_note.grill_buttons.has(timed_id):await process_frame
	screen.visit_note.grill_buttons[timed_id].pressed.emit()
	if not await focused_pan(timed_id,90):return
	round_view=screen.activity_window
	var view=round_view.workspace
	if view._elapsed<first.target-1 or view._elapsed>first.target+first.tolerance:
		return fail("The clock on an unattended pan was lost or counted twice")
	if not round_view.help.text.contains("standard thickness") or not round_view.pan_tip.text.contains("press F"):
		fail("A cook without a timer must see the cut and the visual check")
		return
	await capture("career-pan-doneness.png")
	var key:=InputEventKey.new()
	key.keycode=KEY_F
	key.pressed=true
	root.push_input(key,true)
	key.pressed=false
	root.push_input(key,true)
	if view._last_check!="Ready" or round_view.waiting:
		fail("Checking an attended sear must leave it cooking")
		return
	view.buttons[0].pressed.emit()
	while round_view.phase!=1 or round_view.waiting:await process_frame
	if round_view.workspace.technique!="baste" or not round_view.help.text.contains("1:00"):
		fail("The steak should advance from searing to butter basting")
		return
	await capture("career-pan-baste.png")
	round_view.release.pressed.emit()
	while task(timed_id).state!="open":await process_frame

	stage="leaving three different pans cooking"
	round_view=await start_pan(pan_id)
	if not round_view.cue.visible or not round_view.cue.text.contains("T5"):
		fail("The sensed table is missing from the active station")
		return
	await create_timer(.4).timeout
	await capture("career-pan-start.png")
	await step_away(pan_id,round_view)
	round_view=await start_pan(other_id)
	await step_away(other_id,round_view)
	round_view=await start_pan(third_id)
	while not task(third_id).context.get("panActive"):await process_frame
	for id in [pan_id,other_id,third_id]:
		if not task(id).context.get("panActive"):
			fail("Concurrent pan vanished")
			return
	await step_away(third_id,round_view)

	stage="sensing one of three pans while preparing a different order"
	round_view=await start(prep_id)
	while not round_view.cue.text.contains("Ready to turn"):await process_frame
	var message: String=round_view.cue.text
	if not round_view.cue.visible or not message.contains("T6") or message.contains("T4") or message.contains("T5"):
		fail("The active cue must identify only the sensed pan")
		return
	await capture("career-pan-cue.png")
	round_view.release.pressed.emit()
	# Return and the kitchen walk can share one input packet.
	while screen.current_floor.visits_blocked:await process_frame

	stage="choosing a specific pan at the stove"
	var kitchen: Button=screen.current_floor.visits.badges.get("kitchen")
	if not is_instance_valid(kitchen) or kitchen.disabled or not kitchen.is_visible_in_tree():
		fail("Missing Kitchen badge")
		return
	kitchen.pressed.emit()
	while not screen.latest_snapshot.get("checkResult"):await process_frame
	var report: Dictionary=screen.latest_snapshot.checkResult
	if report.pans.size()!=3 or report.pans[1].taskId!=other_id or report.pans[1].message!="Ready to turn":
		fail("Kitchen inspection is incomplete. "+str(report))
		return
	await process_frame
	var note=screen.visit_note
	for id in [pan_id,other_id,third_id]:
		var choice: Button=note.pan_buttons.get(id)
		if not is_instance_valid(choice) or not choice.is_visible_in_tree() or choice.disabled:
			fail("No turn button for "+id)
			return
	await capture("career-pan-turn.png")
	var third_position: Vector2=note.pan_buttons[third_id].global_position
	note.pan_buttons[other_id].pressed.emit()
	note.pan_buttons[other_id].pressed.emit()
	while task(other_id).phaseIndex!=1:await process_frame
	if task(other_id).context.get("panActive") or task(other_id).actionCount!=1:
		fail("Turning should remove the selected pan and advance one step")
		return

	stage="seeing a burnt pan without disturbing the other dish"
	while not screen.latest_snapshot.get("panNotice"):await process_frame
	if not note.alert.text.contains("Burnt") or not note.visible or screen.latest_snapshot.panNotice.taskId!=pan_id:
		fail("The cook did not receive the correct burn result")
		return
	if note.pan_buttons[pan_id].text!="Burnt" or note.pan_buttons[other_id].text!="Turned" or note.pan_buttons[third_id].disabled:
		fail("The kitchen panel confused the burnt, turned and still-cooking pans")
		return
	if task(pan_id).context.get("panActive") or task(third_id).phaseIndex!=0 or not task(third_id).context.get("panActive"):
		fail("The wrong pan was removed")
		return
	if is_instance_valid(screen.activity_window) or third_position!=note.pan_buttons[third_id].global_position:
		fail("The remaining pan moved or auto-started an activity. Was "+str(third_position)+" now "+str(note.pan_buttons[third_id].global_position))
		return
	await capture("career-pan-burn.png")
	print("Verified concurrent pans, a manual reading, two turns, skilled sensing and an independent burn")
	screen.free()
	await create_timer(.25).timeout
	quit(0)

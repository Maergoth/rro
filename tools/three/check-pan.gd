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
	view.buttons[0].pressed.emit()
	view.buttons[0].pressed.emit()
	round_view.return_ticket()
	if not round_view.waiting or not round_view.release.disabled or not round_view.risk.disabled:
		fail("Conflicting controls available before acknowledgment")
		return null
	while round_view.waiting or not round_view.pan_active:await process_frame
	if round_view.release.text!="Step away" or round_view.release.disabled:
		fail("Cannot leave a working burner")
		return null
	return round_view

func step_away(id: String,round_view) -> void:
	round_view.release.pressed.emit()
	round_view.release.pressed.emit()
	while is_instance_valid(screen.activity_window) or task(id).context.get("panAttended"):await process_frame
	var pan:=task(id)
	if not pan.context.get("panActive") or pan.claimedByCharacterId!=screen.bootstrap.character.id or pan.phaseIndex!=0:
		fail("A pan was released or scored early")

func run() -> void:
	create_timer(34.0).timeout.connect(fail.bind("timeout"))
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
	stage="turning a time-limited sear in person"
	var round_view=await start_pan(timed_id)
	if not round_view.last_seen.challenge.timeLimitMs:
		fail("Missing order deadline")
		return
	var view=round_view.workspace
	while view._elapsed<round_view.last_seen.challenge.target-80:await process_frame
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
	while task(prep_id).state!="open":await process_frame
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
	quit(0)

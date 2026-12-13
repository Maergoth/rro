extends SceneTree
## An untimed grill ticket can stay on the stove during another activity.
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
	while not is_instance_valid(screen.current_task_panel) or not screen.realtime.authenticated:await process_frame
	stage="checking a time-limited sear"
	var round_view=await start(timed_id)
	if round_view.slow.is_visible_in_tree() or not round_view.last_seen.challenge.timeLimitMs:
		fail("A paid ticket should not offer low heat")
		return
	round_view.release.pressed.emit()
	while task(timed_id).state!="open":await process_frame

	stage="preventing a switch to low heat halfway through a hold"
	round_view=await start(other_id)
	round_view.workspace.buttons[0].button_down.emit()
	round_view.slow.pressed.emit()
	await process_frame
	await process_frame
	if round_view.waiting or not round_view.slow.disabled:
		fail("A live hold must block low heat immediately")
		return
	round_view.return_ticket()
	while task(other_id).state!="open":await process_frame

	stage="starting an ordinary grill ticket"
	round_view=await start(pan_id)
	if not round_view.slow.is_visible_in_tree() or round_view.slow.disabled:
		fail("Low heat is missing on an untimed sear")
		return
	if not round_view.cue.visible or not round_view.cue.text.contains("T5"):
		fail("The sensed table is missing from the active station")
		return
	await capture("career-low-heat.png")
	stage="keeping a pan on the stove"
	round_view.slow.pressed.emit()
	round_view.slow.pressed.emit()
	round_view.return_ticket()
	if not round_view.waiting or not round_view.release.disabled or not round_view.risk.disabled:
		fail("Conflicting controls available before acknowledgment")
		return
	while is_instance_valid(screen.activity_window) or not task(pan_id).context.get("panActive"):await process_frame
	if task(pan_id).claimedByCharacterId!=screen.bootstrap.character.id or task(pan_id).phaseIndex!=0:
		fail("The pan was released or scored early")
		return

	stage="working a separate ticket and sensing the pan"
	round_view=await start(other_id)
	if round_view.slow.visible:
		fail("Two pans could be put on low heat at once")
		return
	while not round_view.cue.text.contains("Ready to turn"):await process_frame
	if not round_view.cue.visible or not round_view.cue.text.contains("T4") or round_view.cue.text.contains("T5"):
		fail("The cook's own pan must take priority over a table call")
		return
	var view=round_view.workspace
	var target:=int(round_view.last_seen.challenge.target)
	view.buttons[0].button_down.emit()
	while Time.get_ticks_msec()-view._down_at<target-140:await process_frame
	var key:=InputEventKey.new()
	key.keycode=KEY_F
	key.pressed=true
	root.push_input(key,true)
	key.pressed=false
	root.push_input(key,true)
	if view._last_check!="Ready" or round_view.waiting:
		fail("Checking the active sear must leave it cooking")
		return
	await capture("career-pan-cue.png")
	while Time.get_ticks_msec()-view._down_at<target:await process_frame
	view.buttons[0].button_up.emit()
	while round_view.phase!=1 or round_view.waiting:await process_frame
	if not task(pan_id).context.get("panActive") or task(pan_id).phaseIndex!=0:
		fail("The first pan changed while working a different dish")
		return
	round_view.release.pressed.emit()
	while task(other_id).state!="open":await process_frame

	stage="walking to the kitchen and turning the pan"
	var kitchen: Button=screen.current_floor.visits.badges.get("kitchen")
	if not is_instance_valid(kitchen) or kitchen.disabled or not kitchen.is_visible_in_tree():
		fail("Missing Kitchen badge")
		return
	kitchen.pressed.emit()
	while not screen.latest_snapshot.get("checkResult"):await process_frame
	var report: Dictionary=screen.latest_snapshot.checkResult
	if not report.get("pan") or report.taskId!=pan_id or report.phase!=0 or not report.message.contains("Ready to turn"):
		fail("The kitchen report did not identify the ready pan. "+str(report))
		return
	await process_frame
	if not screen.visit_note.action.is_visible_in_tree() or screen.visit_note.action.disabled:
		fail("No manual turn available at the kitchen")
		return
	await capture("career-pan-turn.png")
	screen.visit_note.action.pressed.emit()
	while task(pan_id).phaseIndex!=1:await process_frame
	if task(pan_id).context.get("panActive") or task(pan_id).actionCount!=1:
		fail("Turning should remove the pan and advance one step")
		return
	print("Verified low heat, competing cues, another dish and a manual kitchen turn")
	quit(0)

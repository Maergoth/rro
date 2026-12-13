extends SceneTree
## One real chef defending a paid order on an isolated server.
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
			join_shift(OS.get_cmdline_user_args()[0],"employee","chef"))

var screen := Fixture.new()
var stage := "joining the chef station"
var results: Array = []

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("Tasting fixture failed while "+stage+" — "+reason)
	quit(1)

func capture(file: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join(file))!=OK:fail("Could not save "+file)

func run() -> void:
	create_timer(25.0).timeout.connect(fail.bind("timeout"))
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	screen.realtime.command_acknowledged.connect(func(_id: String,result: Dictionary):
		if result.has("score"):results.append(result))
	while not is_instance_valid(screen.current_task_panel) or not screen.realtime.authenticated:await process_frame
	var panel:=screen.current_task_panel
	var task_id:=OS.get_cmdline_user_args()[1]
	if screen.current_role_id!="chef" or not panel.selected_task.is_empty() or is_instance_valid(screen.activity_window):
		fail("The chef must choose a ticket before starting")
		return
	stage="previewing a paid tasting order"
	var ticket: Button
	for candidate in panel.queue_box.get_children():
		if candidate.get_meta("ticket","")==task_id and not candidate.is_queued_for_deletion():ticket=candidate
	if not is_instance_valid(ticket) or ticket.disabled:
		fail("The tasting order is unavailable")
		return
	ticket.pressed.emit()
	await process_frame
	var order: Dictionary=panel.selected_task
	if order.id!=task_id or order.context.orderCents!=2500 or order.rivalry.intensity!="expert":
		fail("Expected an expert tasting order")
		return
	if order.has("challenge") or order.claimedByCharacterId!=null or is_instance_valid(screen.activity_window):
		fail("Preview started the challenge before the chef confirmed")
		return
	await capture("career-expensive.png")
	if not panel.begin.is_visible_in_tree() or panel.begin.disabled:
		fail("No action available to defend the ticket")
		return
	panel.begin.pressed.emit()
	var activity=screen.activity_window
	for step in 3:
		stage="checking the dish in phase "+str(step+1)
		while activity.phase!=step or activity.waiting:await process_frame
		var challenge: Dictionary=activity.last_seen.challenge
		if challenge.kind!="inspect" or challenge.timeLimitMs<=0 or activity.risky:
			fail("Each inspection must have a deadline and default to controlled play")
			return
		if step==0:
			await process_frame
			var initial_time: String=activity.countdown.text
			await create_timer(.55).timeout
			if not activity.countdown.is_visible_in_tree() or not activity.countdown.text.contains("Step") or activity.countdown.text==initial_time:
				fail("Expected a visible, decreasing step timer")
				return
			await capture("career-deadline.png")
		activity.workspace.buttons[int(challenge.target)].pressed.emit()
		while results.size()<=step:await process_frame
		if not results[step].success:
			fail("Inspection did not succeed")
			return
	while screen.shift_tasks_completed!=1 or is_instance_valid(screen.activity_window):await process_frame
	if not results[2].rivalry.resolution.overcome:
		fail("The chef should have served all three steps before the deadline")
		return
	print("Verified timed tasting")
	quit(0)

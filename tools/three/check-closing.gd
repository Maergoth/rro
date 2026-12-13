extends SceneTree
## A real authenticated game client. The disposable process supplies an isolated
## data directory and a one-use career token. No title screen interaction needed.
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
		api.get_json("/v1/bootstrap", func(ok: bool, data: Dictionary, _code: int) -> void:
			if not ok:return
			bootstrap=data
			join_shift(OS.get_cmdline_user_args()[0],"employee","server"))

var screen := Fixture.new()
var stage := "joining service"

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("Closing fixture failed while " + stage + " — " + reason)
	quit(1)

func capture(file: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	var image:=root.get_texture().get_image()
	if image.save_png(folder.path_join(file))!=OK:fail("Could not save "+file)

func run() -> void:
	create_timer(25.0).timeout.connect(fail.bind("timeout"))
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	while not is_instance_valid(screen.current_task_panel) or not screen.realtime.authenticated:await process_frame
	var panel := screen.current_task_panel
	if screen.current_role_id!="server" or screen.latest_snapshot.shift.state!="open":
		fail("Expected an on-duty server at an open restaurant")
		return
	stage="filtering the open kitchen queue"
	if not panel.cleanup_button.visible or panel.cleanup_button.disabled:
		fail("No cleanup option during service")
		return
	panel.cleanup_button.pressed.emit()
	if panel.tasks.is_empty() or panel.tasks.any(func(t):return not t.context.get("cleanup")):
		fail("Cleanup filter did not isolate kitchen work")
		return
	panel.cleanup_button.pressed.emit()
	stage="waiting for last call"
	screen.api.get_json("/v1/shifts?fixture=last-call",func(_ok:bool,_data:Dictionary,_code:int):pass)
	while screen.latest_snapshot.shift.state!="closing":await process_frame
	var initial: Dictionary=screen.latest_snapshot.cleanup
	if initial.workers!=1 or initial.dishes!=2 or initial.perMinuteCents!=300:
		fail("Unexpected closing workload or cost per minute")
		return
	var dishes:=panel.tasks.filter(func(t):return t.ownerRoleId=="dishwasher" and t.context.get("cleanup")=="dishes")
	if dishes.size()!=1 or is_instance_valid(screen.activity_window) or dishes[0].claimedByCharacterId!=null:
		fail("Cleanup must remain unclaimed until the server opts in")
		return
	stage="choosing to cover dishes"
	panel.select_task(dishes[0])
	if not panel.begin.visible or panel.begin.disabled or is_instance_valid(screen.activity_window):
		fail("Selecting a ticket must expose a separate start button")
		return
	await capture("career-closing.png")
	panel.begin.pressed.emit()
	var activity=screen.activity_window
	for step in int(dishes[0].phaseCount):
		stage="scrubbing phase " + str(step+1)
		while activity.phase!=step or activity.waiting:await process_frame
		var challenge: Dictionary=activity.last_seen.challenge
		if challenge.kind!="scrub" or challenge.sequence.is_empty():
			fail("Expected a numbered dishwashing activity")
			return
		for index in challenge.sequence:
			activity.workspace.buttons[int(index)].pressed.emit()
			await process_frame
	stage="checking labor while the worker is still on duty"
	while screen.shift_tasks_completed!=1 or is_instance_valid(screen.activity_window):await process_frame
	while screen.latest_snapshot.cleanup.dishes!=0:await process_frame
	var first_cost:=int(screen.latest_snapshot.cleanup.overtimeCents)
	while int(screen.latest_snapshot.cleanup.overtimeCents)<=first_cost:await process_frame
	var final: Dictionary=screen.latest_snapshot.cleanup
	if screen.latest_snapshot.shift.state!="closing" or final.workers!=1 or screen.current_role_id!="server":
		fail("Finishing dishes must not clock out or change the worker's role")
		return
	print("Overtime cents ",initial.overtimeCents," -> ",first_cost," -> ",final.overtimeCents)
	await capture("career-washed.png")
	stage="clocking out from the service strip"
	var clock: Button
	for control in screen.shift_label.get_parent().get_children():
		if control is Button and control.pressed.is_connected(screen.request_leave_shift):clock=control
	if not is_instance_valid(clock) or clock.disabled:
		fail("Missing clock out action")
		return
	clock.pressed.emit()
	while not screen.current_shift_id.is_empty():await process_frame
	print("Verified cleanup and clock out")
	quit(0)

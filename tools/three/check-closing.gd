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
	var mixed: bool="mixed" in OS.get_cmdline_user_args()
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	while not is_instance_valid(screen.current_task_panel) or not screen.realtime.authenticated:await process_frame
	var panel := screen.current_task_panel
	if not screen.current_floor.first_person or screen.current_floor.iso.lens.projection!=Camera3D.PROJECTION_PERSPECTIVE:
		fail("Untimed service should use the staff member’s first-person camera")
		return
	if screen.current_role_id!="server" or screen.latest_snapshot.shift.state!="open":
		fail("Expected an on-duty server at an open restaurant")
		return
	stage="finding a cover opportunity"
	while panel.cover_suggestion().is_empty():await process_frame
	var offers:=panel.queue_box.get_children().filter(func(b):return not b.is_queued_for_deletion() and b.has_meta("support_id"))
	if offers.size()!=1 or not panel.tasks.is_empty() or is_instance_valid(screen.activity_window):
		fail("An idle station should offer just one optional preview")
		return
	await capture("career-cover-offer.png")
	offers[0].pressed.emit()
	if panel.selected_task.get("id")!=offers[0].get_meta("support_id") or is_instance_valid(screen.activity_window):
		fail("Previewing cover must leave the task unclaimed")
		return
	if panel.cleanup_only:panel.toggle_cleanup()
	panel.show_cover.button_pressed=false
	if DisplayServer.get_name()!="headless":
		stage="checking the physical cleanup events"
		if panel.tasks.any(func(t):return t.context.has("cleanup")):fail("Server saw off-role cleanup before opting in");return
		panel.show_cover.button_pressed=true
		if not panel.tasks.any(func(t):return t.context.has("cleanup")):fail("Cover did not expose kitchen work");return
		panel.show_cover.button_pressed=false
		var room=screen.current_floor.iso
		if not is_instance_valid(room):fail("Missing dining room");return
		for key in ["wash0","trash","spill","repair"]:
			if not room.events.targets.has(key):
				fail("Missing world prop "+key)
				return
		if room.events.reports.has("clog"):fail("Host complaint leaked without Room Scan");return
		await capture("career-incidents.png")
		var point: Vector2=room.project_to_floor(room.events.props.spill.position+Vector3.UP*.12)
		var ticket: String=room.events.at_pixel(room,point)
		if ticket!=room.events.targets.spill:fail("Spill cannot be picked");return
		screen.current_floor.event_selected.emit(ticket)
		if panel.selected_task.get("id")!=ticket or is_instance_valid(screen.activity_window):
			fail("Spill must preview before work starts")
			return
		if panel.cleanup_only:panel.toggle_cleanup()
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
	if initial.workers!=1 or initial.dishes!=(11 if mixed else 2) or initial.perMinuteCents!=300:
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
	if mixed:
		stage="choosing a quick rack"
		await capture("career-dish-choice.png")
		var rack: Button=panel.action_box.get_node_or_null("QuickRack")
		if not is_instance_valid(rack):fail("Missing quick rack option");return
		rack.pressed.emit()
		var wash=screen.activity_window
		for step in 2:
			while wash.phase!=step or wash.waiting:await process_frame
			if wash.last_seen.challenge.kind!="rack":fail("Expected rack activity");return
			if step==0:await capture("career-dish-rack.png")
			var sorter=wash.workspace.sorting
			for idx in sorter.items.size():
				for down in [true,false]:
					var drag:=InputEventMouseButton.new()
					drag.pressed=down
					drag.button_index=MOUSE_BUTTON_LEFT
					drag.position=sorter.source(idx) if down else sorter.slots[sorter.items[idx]].get_center()
					wash.workspace._gui_input(drag)
			await process_frame
		stage="checking for pans the rack cannot clear"
		while not is_instance_valid(wash.continue_button):await process_frame
		wash.dismiss_result()
		while screen.shift_tasks_completed!=1 or is_instance_valid(screen.activity_window):await process_frame
		while screen.latest_snapshot.cleanup.dishes!=3:await process_frame
		dishes=panel.tasks.filter(func(t):return t.context.get("cleanup")=="dishes")
		if dishes.size()!=1 or dishes[0].has("rackSteps") or screen.latest_snapshot.cleanup.pans!=3:
			fail("Pans must stay in the wash queue")
			return
		panel.select_task(dishes[0])
	else:await capture("career-closing.png")
	panel.begin.pressed.emit()
	var activity=screen.activity_window
	for step in int(dishes[0].phaseCount):
		stage="scrubbing phase " + str(step+1)
		while activity.phase!=step or activity.waiting:await process_frame
		var challenge: Dictionary=activity.last_seen.challenge
		if challenge.kind!="scrub" or challenge.sequence.is_empty():
			fail("Expected a dishwashing surface")
			return
		var view=activity.workspace
		if challenge.timeLimitMs or not activity.countdown.text.is_empty():
			fail("Washing must not have a timer")
			return
		if step==0:
			await process_frame
			if "dirty" not in activity.result.text or "Overtime" not in activity.effect.text:
				fail("Missing live queue or closing costs: "+activity.result.text+" // "+activity.effect.text)
				return
			if mixed and not view.pan_wash:fail("A pan should be on the board");return
			await capture("career-dish-pan.png" if mixed else "career-washing.png")
		for code in challenge.sequence:
			if view._done:break
			view._wipe(view.unpack_dot(int(code)))
		if not view._done:
			fail("Incomplete dish after wiping every stain")
			return
		await process_frame
	stage="checking labor while the worker is still on duty"
	while not is_instance_valid(activity.continue_button):await process_frame
	activity.dismiss_result()
	while screen.shift_tasks_completed!=(2 if mixed else 1) or is_instance_valid(screen.activity_window):await process_frame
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
	# Let the audio mixer release its final Ogg voices after the client exits.
	screen.queue_free()
	await create_timer(.32).timeout
	print("Verified cleanup and clock out")
	quit(0)

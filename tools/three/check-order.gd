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
var rejected: Array = []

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
	screen.realtime.command_rejected.connect(func(_id: String,message: String):rejected.append(message))
	screen.realtime.command_acknowledged.connect(func(_id: String,result: Dictionary):
		if result.has("score"):results.append(result))
	while not is_instance_valid(screen.current_task_panel) or not screen.realtime.authenticated:await process_frame
	var network: bool="--network" in OS.get_cmdline_user_args()
	var bar=screen.get_node("ActionBar")
	if network:
		if (screen.realtime.next_send+screen.realtime.clock_offset)%1000!=0 or screen.realtime.clock_offset<1000000000000:
			fail("Client did not synchronize to server time")
			return
		stage="comparing client movement with the server"
		var floor_view=screen.current_floor
		if is_instance_valid(floor_view.iso):floor_view.iso.angle=0.
		# Start on a fresh send interval, hold right into a wall, then turn south.
		while screen.realtime.next_send-Time.get_ticks_msec()<900:await process_frame
		Input.action_press("move_right")
		while floor_view.motion.sequence<25:await process_frame
		Input.action_release("move_right")
		Input.action_press("move_down")
		while floor_view.motion.sequence<35:await process_frame
		Input.action_release("move_down")
		while not floor_view.last_sent_direction.is_zero_approx():await process_frame
		var predicted: Vector2=floor_view.motion.position
		if predicted.x<2.93 or predicted.x>=3 or predicted.y<=2.7 or not floor_view.motion.pending or bar.visible:
			fail("Expected local motion against the wall before a reply, got "+str(predicted))
			return
		while floor_view.motion.pending:await process_frame
		if predicted.distance_to(floor_view.motion.position)>.04:
			fail("Movement diverged after reconciliation "+str(floor_view.motion.position))
			return
		print("Verified predicted movement and authoritative wall collision")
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
	if network:
		# Put the claim just before a boundary and all three subsequent
		# actions into the following interval, still before the claim reply.
		while abs(screen.realtime.next_send-Time.get_ticks_msec()-280)>75:await process_frame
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
			await capture("career-network.png" if network else "career-deadline.png")
			if network and (not bar.visible or bar.fraction<=0 or bar.fraction>=1 or not activity.claim_pending):
				fail("Need a pending bar until the delayed claim is actually confirmed")
				return
		activity.workspace.buttons[int(challenge.target)].pressed.emit()
		if not network:
			while results.size()<=step:await process_frame
		elif step<2 and (activity.phase!=step+1 or activity.waiting):
			fail("Local play waited on a previous step")
			return
	if network and (results or not activity.claim_pending or not activity.waiting or screen.realtime.active_actions.size()!=4):
		fail("Three inspections must remain playable before the claim returns")
		return
	while results.size()<3:await process_frame
	if network and (not bar.visible or bar.failed or bar.fraction!=1. or screen.realtime.active_actions):
		fail("Only the actual receipts should complete the bar")
		return
	for step in 3:
		if not results[step].success:
			fail("Inspection did not succeed")
			return
	stage="accepting the tasting result"
	while not is_instance_valid(activity.continue_button):await process_frame
	activity.dismiss_result()
	while screen.shift_tasks_completed!=1 or is_instance_valid(screen.activity_window):await process_frame
	if not results[2].rivalry.resolution.overcome:
		fail("The chef should have served all three steps before the deadline")
		return
	print("Verified timed tasting")
	if network:
		var id: String=screen.current_shift_id
		var client:=screen.realtime
		stage="splitting a frame across the send boundary"
		while client.next_send-Time.get_ticks_msec()<240:await process_frame
		var edge:=client.next_send
		client.send_command("task.claim",id,{"taskId":"expired-ticket","visual":true})
		client.send_command("task.action",id,{"taskId":"expired-ticket","phase":0})
		# Hold the flush briefly, like a slow frame. A movement sample on
		# the boundary must not merge into the earlier movement segment.
		while Time.get_ticks_msec()<edge-90:await process_frame
		client.set_process(false)
		screen.send_movement(Vector2.LEFT)
		while Time.get_ticks_msec()<edge:await process_frame
		screen.send_movement(Vector2.RIGHT)
		client.pending_commands.back().at=edge
		client.set_process(true)
		await process_frame
		await process_frame
		if client.pending_commands.size()!=1 or client.pending_commands.front().type!="move":
			fail("A boundary input went out one tick early")
			return
		while client.has_inputs():await process_frame
		if rejected.size()!=1 or not bar.failed or not bar.visible or screen.realtime.active_actions:
			fail("Expected one conflict for a lost claim and its dependent step, got "+str(rejected))
			return
		print("Verified delayed claim, three predicted steps across batches, strict send boundary and one race warning")
	screen.free()
	# The audio mixer retires the last active voices asynchronously.
	await create_timer(.25).timeout
	quit(0)

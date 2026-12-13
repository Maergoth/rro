extends SceneTree
## Watch an NPC ask for another plate, then cover and return its ticket.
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
var ticket_id := ""

func ticket() -> Button:
	for item in screen.current_task_panel.queue_box.get_children():
		if item.get_meta("ticket","")==ticket_id and not item.is_queued_for_deletion():return item
	return null

func task() -> Dictionary:
	for item in screen.latest_snapshot.tasks:
		if item.id==ticket_id:return item
	return {}

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("Sense fixture failed while "+stage+" — "+reason)
	quit(1)

func capture(file: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join(file))!=OK:fail("Could not save "+file)

func run() -> void:
	create_timer(32.0 if "--walk" in OS.get_cmdline_user_args() else 25.0).timeout.connect(fail.bind("timeout"))
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	ticket_id=OS.get_cmdline_user_args()[1]
	while not is_instance_valid(screen.current_task_panel) or not screen.realtime.authenticated:await process_frame
	var panel:=screen.current_task_panel
	await create_timer(.45).timeout
	if screen.current_role_id!="chef" or ticket()!=null or not task().is_empty():
		fail("The chef saw a call before noticing the table")
		return
	for party in screen.latest_snapshot.parties:
		if party.order.has("reorder") or party.order.has("canReorder"):
			fail("Diner order details gave away the hidden call")
			return
	if "--walk" in OS.get_cmdline_user_args():
		await walk_and_check(OS.get_cmdline_user_args()[3])
		return
	stage="waiting for the table to be noticed"
	print("Verified hidden call")
	while ticket()==null:await process_frame
	var notice:=ticket()
	var entry:=task()
	if notice.disabled or panel.tasks[0].id!=ticket_id or not notice.text.contains("Glancing around") or not notice.text.begins_with("T4") or not notice.text.contains(" calling"):
		fail("The call should appear first with a table and a cue, got "+notice.text)
		return
	if entry.has("dueAt") or entry.context.has("respondBy") or entry.context.has("senseRoll") or notice.has_meta("due"):
		fail("The unanswered call exposed the roll or an exact deadline")
		return
	if not panel.selected_task.is_empty() or is_instance_valid(screen.activity_window):
		fail("The noticed ticket was selected or started automatically")
		return
	notice.pressed.emit()
	await process_frame
	if panel.selected_task.id!=ticket_id or panel.begin.text!="Start cover" or panel.begin.disabled or not panel.begin.is_visible_in_tree():
		fail("The chef cannot preview and cover this call")
		return
	if task().context.answeredAt or is_instance_valid(screen.activity_window):
		fail("Previewing answered the call")
		return
	await capture("career-sense.png")
	stage="covering the call"
	panel.begin.pressed.emit()
	while not is_instance_valid(screen.activity_window) or not screen.activity_window.received:await process_frame
	var active:=task()
	if active.claimedByCharacterId!=screen.bootstrap.character.id or not active.context.answeredAt or not active.has("challenge"):
		fail("Start cover did not answer the call and start the order")
		return
	stage="returning the answered ticket"
	screen.activity_window.release.pressed.emit()
	while task().get("state")!="open" or ticket()==null or ticket().disabled:await process_frame
	var returned:=task()
	if returned.context.answeredAt!=active.context.answeredAt or returned.dueAt!=active.dueAt or returned.phaseIndex!=0:
		fail("Returning the call changed the answer or deadline")
		return
	if not ticket().text.begins_with("T4") or not ticket().text.contains(" answered") or not ticket().text.contains("Finish in ") or is_instance_valid(screen.activity_window):
		fail("The ticket did not retain its answered status on the floor")
		return
	print("Verified spotted call, explicit cover, return and execution timer")
	quit(0)

func walk_and_check(party_id: String) -> void:
	var floor_view:=screen.current_floor
	var worker_id: String=screen.bootstrap.character.id
	var previous_id: String=""
	for spot in [party_id,"kitchen"]:
		stage="walking to "+spot
		var badge: Button=floor_view.visits.badges.get(spot)
		if not is_instance_valid(badge) or not badge.is_visible_in_tree() or badge.disabled:
			fail("Missing a visible neutral visit badge")
			return
		if spot==party_id and badge.text!="T4":
			fail("The table badge should only show its location")
			return
		badge.pressed.emit()
		while screen.latest_snapshot.get("walkingTo","")!=spot:await process_frame
		if spot==party_id:
			await create_timer(.85).timeout
			if ticket()!=null:
				fail("The hidden call appeared before arrival")
				return
			await capture("career-walk.png")
		stage="checking "+spot
		while screen.latest_snapshot.get("walkingTo",""):await process_frame
		var result=screen.latest_snapshot.get("checkResult")
		if not result or result.spotId!=spot or result.id==previous_id or not result.message:
			fail("No fresh result on arrival")
			return
		if floor_view.visits.nearest_id!=spot:
			fail("The F prompt is not bound to the destination on arrival")
			return
		previous_id=result.id
		if spot==party_id and (result.taskId!=ticket_id or ticket()==null or not task().context.get("answeredAt")):
			fail("Checking the table should answer its hidden call")
			return
		if is_instance_valid(screen.activity_window):
			fail("Walking started a minigame without permission")
			return
		for item in screen.latest_snapshot.tasks:
			if item.claimedByCharacterId==worker_id:
				fail("Walking claimed a ticket without permission")
				return
		await create_timer(.26).timeout
		await capture("career-check.png" if spot==party_id else "career-kitchen.png")
	print("Verified manual checks at an unspotted table and kitchen without claiming work")
	quit(0)

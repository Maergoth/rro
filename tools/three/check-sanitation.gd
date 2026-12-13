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
	push_error("Sanitation fixture failed while " + stage + " — " + reason)
	quit(1)

func capture(file: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	var image:=root.get_texture().get_image()
	if image.save_png(folder.path_join(file))!=OK:fail("Could not save "+file)

func run() -> void:
	create_timer(38.0).timeout.connect(fail.bind("timeout"))
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	while not is_instance_valid(screen.current_task_panel) or not screen.realtime.authenticated:await process_frame
	var panel := screen.current_task_panel
	if screen.current_role_id!="server" or screen.latest_snapshot.shift.state!="open":
		fail("Expected an on-duty server at an open restaurant")
		return
	stage="checking the room"
	var badge=screen.sanitation_button
	var before: int=screen.latest_snapshot.restaurant.sanitation
	if not is_instance_valid(badge) or not badge.visible or badge.text!="Inspector here":
		fail("Visit was not visible")
		return
	var iso=screen.current_floor.iso
	if not iso.diners.inspector.get("actor") or not iso.events.targets.has("prep"):
		fail("Inspector or stain missing")
		return
	if iso.diners.inspector.stops.size()<2:
		fail("Inspection needs a route")
		return
	if not screen.latest_snapshot.specialReviews.is_empty():
		fail("A review appeared before the table left")
		return
	var reviewed_table: String=""
	for kind in ["friend","regular"]:
		stage="seating "+kind
		var visitors: Array=screen.latest_snapshot.parties.filter(func(p):return p.specialGuest==kind)
		if visitors.size()!=1:
			fail("Missing "+kind)
			return
		var guest: Dictionary=iso.diners.guests[str(visitors[0].id)+"/0"]
		while guest.sit<.99:await process_frame
		if not guest.plate.visible:
			fail("Meal missing")
			return
		if kind=="friend":
			if guest.special!=kind or not guest.sign.visible:
				fail("Friend badge missing")
				return
		else:
			reviewed_table=visitors[0].tableLabel
			if guest.special or guest.get("sign") or panel.friend_tables.has(visitors[0].id):
				fail("Anonymous table has a visible marker")
				return
	await capture("career-visitors.png")
	badge.pressed.emit()
	await capture("career-inspector.png")
	stage="revealing a published critic review"
	print("Verified anonymous meal")
	while screen.latest_snapshot.specialReviews.is_empty():await process_frame
	var published: Dictionary=screen.latest_snapshot.specialReviews[0]
	if published.kind!="critic" or published.label!=reviewed_table or badge.text!="Critic review" or not badge.tooltip_text.contains(reviewed_table):
		fail("Missing critic review or incorrect table")
		return
	print("Verified critic reveal")
	await capture("career-guest-report.png")
	# Also exercise the maximum report layout without altering the server's bills or reviews.
	var sample: Dictionary=screen.latest_snapshot.duplicate(true)
	sample.friendGrowth={"label":"T8","gainBp":20,"at":sample.serverTime}
	sample.restaurant.friendChanceBp=120
	sample.specialReviews=[
		{"label":"T6","kind":"critic","rating":4.6,"summary":"Food 4.9/5   ·   Rating +0.23","at":sample.serverTime},
		{"label":"T7","kind":"friend","rating":5.,"summary":"Friends left the table spotless.","at":sample.serverTime}]
	badge.refresh(sample)
	if badge.card.get_global_rect().end.y>screen.size.y:
		fail("Full room report exceeds the viewport")
		return
	badge.refresh(screen.latest_snapshot)
	var chairs: Array=badge.buttons.keys().filter(func(k):return k.begins_with("chairs:"))
	if chairs.size()!=1:
		fail("Expected one table with dirty chairs")
		return
	var finished:=0
	for spot in ["prep",chairs[0]]:
		if finished:badge.pressed.emit()
		if badge.buttons[spot].disabled:
			fail("Expected vacant chairs")
			return
		badge.buttons[spot].pressed.emit()
		if panel.selected_task.get("context",{}).get("surface")!=spot or is_instance_valid(screen.activity_window):
			fail("Expected an unclaimed surface preview")
			return
		stage="wiping "+spot
		panel.begin.pressed.emit()
		var activity=screen.activity_window
		while activity.waiting or not activity.last_seen.has("challenge"):await process_frame
		var challenge: Dictionary=activity.last_seen.challenge
		if challenge.get("surface")!=spot or challenge.timeLimitMs:
			fail("Wrong wipe")
			return
		await capture("career-wipe.png" if not finished else "career-chairs.png")
		var view=activity.workspace
		for code in challenge.sequence:
			if view._done:break
			view._wipe(view.unpack_dot(int(code)))
		stage="checking the inspection record"
		finished+=1
		while screen.shift_tasks_completed!=finished or is_instance_valid(screen.activity_window):await process_frame
		while iso.events.targets.has(spot):await process_frame
		if screen.latest_snapshot.restaurant.sanitation!=before+2+2*finished or screen.latest_snapshot.sanitation.visit.score!=before:
			fail("Wiping should improve the current room and preserve the report")
			return
	print("Verified inspection, voluntary station work and recovery")
	quit(0)

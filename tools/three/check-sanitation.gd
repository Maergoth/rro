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
	if not is_instance_valid(badge) or badge.text!="Find cleanup jobs" or not badge.tooltip_text.contains("spills"):
		fail("The shift menu should explain what the cleanup scan finds")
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
			if guest.special!=kind or not guest.sign is MeshInstance3D or guest.has("tag") or guest.has("stem"):
				fail("Only the gold star may mark a friend")
				return
		else:
			reviewed_table=visitors[0].tableLabel
			if guest.special or guest.get("sign"):
				fail("Anonymous table has a visible marker")
				return
	await capture("career-visitors.png")
	screen.shift_bar.toggle.pressed.emit()
	if not badge.is_visible_in_tree():fail("Cleanup shortcut missing from Shift");return
	badge.pressed.emit()
	if screen.shift_bar.actions.visible or not is_instance_valid(badge.card):fail("Cleanup scan did not replace the menu");return
	await capture("career-inspector.png")
	stage="revealing a published critic review"
	print("Verified anonymous meal")
	while screen.latest_snapshot.specialReviews.is_empty():await process_frame
	var published: Dictionary=screen.latest_snapshot.specialReviews[0]
	if published.kind!="critic" or published.label!=reviewed_table or badge.text!="Find cleanup jobs" or badge.tooltip_text.contains("inspector"):
		fail("Incorrect review or private results on the floor")
		return
	print("Verified critic reveal")
	badge.close()
	var chairs: Array=iso.events.targets.keys().filter(func(k):return k.begins_with("chairs:"))
	if chairs.size()!=1:
		fail("Expected one table with dirty chairs")
		return
	# Freeze the observer's position in this isolated client, keeping stain
	# placement, tickets, job submissions and all charges on the real server.
	var floor_view=screen.current_floor
	floor_view.local_actor={"x":-50,"y":-50}
	badge.toggle()
	if badge.nearby or badge.preview.visible or badge.caption.text!="No mess in sight" or not badge.status.text.contains("Face a spill"):
		fail("Empty cleanup scan needs guidance without disclosing distant work")
		return
	badge.close()
	var finished:=0
	for spot in ["prep",chairs[0]]:
		var stain: Vector3=iso.events.props[spot].position
		var line: String=iso.events.targets[spot]
		floor_view.local_actor={"x":stain.x*2.,"y":stain.z*2.+1.5}
		iso.zoom=.35
		iso.pan=stain-Vector3(iso.map_size.x*.5,iso.focus.y,iso.map_size.y*.5)
		iso.refresh_camera()
		badge.toggle()
		for i in badge.nearby.size():
			if badge.focus==spot:break
			badge.swap.pressed.emit()
		var expected: String="Crumbs" if finished else "Food scraps"
		if badge.focus!=spot or badge.preview.disabled or badge.ticket!=line or badge.caption.text!=expected:
			fail("Did not identify the right stain at "+str(spot))
			return
		if badge.card.get_global_rect().end.y>screen.size.y or badge.card.find_children("*","Label",true,false).size()!=2:
			fail("Cleanup scan includes a report or does not fit")
			return
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
			root.get_texture().get_image().save_png(folder.path_join("career-look-chair.png" if finished else "career-look-prep.png"))
		badge.preview.pressed.emit()
		var hud=floor_view.floor_hud
		if not is_instance_valid(hud.picker) or hud.picker.get_meta("ids")!=[line] or is_instance_valid(screen.activity_window):
			fail("Expected an unclaimed surface preview")
			return
		stage="wiping "+spot
		hud.picker.find_children("*","Button",true,false).back().pressed.emit()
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
		while not is_instance_valid(activity.continue_button):await process_frame
		activity.dismiss_result()
		while screen.shift_tasks_completed!=finished or is_instance_valid(screen.activity_window):await process_frame
		while iso.events.targets.has(spot):await process_frame
		if screen.latest_snapshot.restaurant.sanitation!=before+2+2*finished or screen.latest_snapshot.sanitation.visit.score!=before:
			fail("Wiping should improve the current room and preserve the report")
			return
	print("Verified inspection, voluntary station work and recovery")
	stage="clocking out"
	screen.request_leave_shift()
	while not is_instance_valid(screen.career_view) or not screen.career_view.controls.has("done"):await process_frame
	if is_instance_valid(screen.career_view.loot_card) or not screen.career_view.controls.has("rewards"):
		fail("Expected shift totals first, then a choice to view earned offers")
		return
	await capture("career-report-clockout.png")
	screen.career_view.controls.rewards.pressed.emit()
	if not is_instance_valid(screen.career_view.loot_card) or not screen.career_view.loot_card.photo.texture:
		fail("Shift offers not available")
		return
	print("Verified focused shift report and optional earned offer")
	screen.queue_free()
	await create_timer(.42).timeout
	quit(0)

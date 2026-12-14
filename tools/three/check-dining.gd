extends SceneTree
## Exercise the paper menu against a local server.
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
			join_shift(OS.get_cmdline_user_args()[0],"guest","",1))

var screen := Fixture.new()
var stage := "joining the visiting table"
var receipt: Dictionary = {}

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("Guest fixture failed while "+stage+" — "+reason)
	quit(1)

func capture(file: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join(file))!=OK:
		fail("Could not save "+file)

func push(id:String) -> void:
	stage="choosing "+id
	var button:Button=screen.guest_orders.find_child(id,true,false)
	if not is_instance_valid(button) or button.disabled:
		fail("Missing or disabled button "+id)
		return
	button.pressed.emit()
	await process_frame

func run() -> void:
	create_timer(26.).timeout.connect(fail.bind("timeout"))
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	while not is_instance_valid(screen.guest_orders) or not screen.realtime.authenticated:await process_frame
	var panel=screen.guest_orders
	await create_timer(1.2).timeout
	var room=screen.current_floor
	if room.guest_view.key_input(KEY_V) or not room.guest_view.seated:
		fail("Guest should stay at their seat")
		return
	room.iso.refresh_camera()
	if room.iso.lens.projection!=Camera3D.PROJECTION_PERSPECTIVE or room.guest_view.actor.visible:
		fail("Expected a first-person view of the table")
		return
	await capture("dining-drinks.png")
	await push("Dish_soda")
	await push("PlaceOrder")
	while panel.pending or panel.visit.stage!="waiting":await process_frame
	if panel.visit.lines[0].delivered:fail("Drink appeared without service")
	FileAccess.open(OS.get_environment("RRO_GUEST_MARKER"),FileAccess.WRITE).close()
	while panel.visit.stage=="waiting":await process_frame
	if panel.visit.stage=="starter":
		await capture("dining-starters.png")
		await push("SkipStarter")
	while panel.visit.stage!="main" or panel.pending:await process_frame
	await capture("dining-entrees.png")
	await push("Dish_special")
	await push("Temp_medium-rare")
	await push("Extra_garlic-butter")
	await push("Side_fries")
	await push("Side_potatoes")
	await push("SideExtra_chives")
	await create_timer(.65).timeout
	await capture("dining-steak.png")
	await push("PlaceOrder")
	while panel.pending or panel.visit.stage!="waiting":await process_frame
	await capture("dining-check.png")
	print("Verified delivered drink, starter skip, steak and check")
	screen.realtime.close()
	# Release active Ogg packets before shutting down the headless audio driver.
	for player in screen.sound.decks+screen.sound.voices:
		player.stop()
		player.stream=null
	screen.queue_free()
	await process_frame
	await create_timer(.25).timeout
	quit(0)

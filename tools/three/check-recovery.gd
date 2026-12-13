extends SceneTree
## The Node fixture supplies a one-time career token and a local in-memory server.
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
			join_shift(OS.get_cmdline_user_args()[0],"employee","manager"))

var screen := Fixture.new()
var stage := "joining the manager station"
var preview_checked := false
var receipt: Dictionary = {}

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("Recovery fixture failed while "+stage+" — "+reason)
	quit(1)

func table() -> Dictionary:
	for party in screen.latest_snapshot.get("parties",[]):
		if party.id==OS.get_cmdline_user_args()[1]:return party
	return {}

func capture(file: String="career-recovery.png") -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	var image:=root.get_texture().get_image()
	if image.save_png(folder.path_join(file))!=OK:fail("Could not save recovery preview")

func run() -> void:
	create_timer(25.0).timeout.connect(fail.bind("timeout"))
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	screen.realtime.command_acknowledged.connect(func(_id: String,result: Dictionary):
		if result.has("choice"):receipt=result)
	while not is_instance_valid(screen.current_task_panel) or not screen.realtime.authenticated:await process_frame
	var panel:=screen.current_task_panel
	if screen.current_role_id!="manager" or table().get("recovery",{}).get("loss")!=14:
		fail("Expected an on-duty manager and a 14-point complaint")
		return
	if is_instance_valid(screen.activity_window) or is_instance_valid(screen.care_window):
		fail("A new shift should wait for a deliberate choice")
		return
	stage="requesting cover"
	var invitations: Array=panel.all_tasks.filter(func(t):return t.partyId==table().id and t.state=="open")
	if invitations.is_empty():
		fail("Expected an open host ticket")
		return
	var request: Dictionary=invitations[0]
	panel.preview_from_floor(request)
	await process_frame
	var ask: Button=panel.detail_box.get_node_or_null("CallForCover")
	if not is_instance_valid(ask) or not ask.is_visible_in_tree():
		fail("Missing request button")
		return
	ask.pressed.emit()
	while screen.latest_snapshot.get("managerCallId","")!=request.id:await process_frame
	await process_frame
	var cancel: Button=panel.detail_box.get_node_or_null("CallForCover")
	if not is_instance_valid(cancel) or cancel.text!="Cancel request" or is_instance_valid(screen.activity_window):
		fail("Requested ticket must stay voluntary")
		return
	await capture("career-manager-call.png")
	cancel.pressed.emit()
	while screen.latest_snapshot.has("managerCallId"):await process_frame
	print("Verified voluntary cover request and cancel")
	stage="opening guest care"
	if not panel.care_button.is_visible_in_tree() or panel.care_button.disabled:
		fail("Missing manager option")
		return
	panel.care_button.pressed.emit()
	await process_frame
	var care=screen.care_window
	if not is_instance_valid(care) or not care.options.has("dish"):
		fail("No complimentary dish option")
		return
	stage="previewing a complimentary dish"
	var dish: Button=care.options["dish"]
	if dish.disabled or not dish.is_visible_in_tree():
		fail("Offer should be affordable")
		return
	dish.pressed.emit()
	await process_frame
	await capture()
	screen.api.get_json("/v1/shifts?fixture=recovery-preview",func(ok: bool,_data: Dictionary,_code: int):preview_checked=ok)
	while not preview_checked:await process_frame
	if not receipt.is_empty() or is_instance_valid(screen.activity_window) or not table().recovery.eligible:
		fail("Preview must wait for confirmation without starting a task")
		return
	stage="confirming the offer"
	var confirm: Button=care.confirm
	if not confirm.is_visible_in_tree() or confirm.disabled:
		fail("Missing confirmation button")
		return
	confirm.pressed.emit()
	while receipt.is_empty() or table().get("recovery",{}).get("recovered")!=3:await process_frame
	if receipt.choice!="dish" or receipt.costCents!=1200 or receipt.offset!=3 or receipt.partyId!=table().id:
		fail("Wrong table, cost or recovery amount")
		return
	if table().recovery.eligible or table().satisfaction!=59 or screen.shift_tasks_completed!=0 or is_instance_valid(screen.activity_window):
		fail("Recovery must settle once without claiming minigame work")
		return
	print("Verified manager recovery")
	quit(0)

extends SceneTree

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

var screen:=Fixture.new()

func _initialize() -> void:
	run.call_deferred()

func fail(message: String) -> void:
	push_error("Pass fixture failed. "+message)
	quit(1)

func capture(file: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join(file))!=OK:fail("Could not save "+file)

func run() -> void:
	create_timer(21.).timeout.connect(fail.bind("timeout"))
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	while not is_instance_valid(screen.current_task_panel) or not screen.realtime.authenticated:await process_frame
	var panel:=screen.current_task_panel
	var me: String=screen.bootstrap.character.id
	var id:=OS.get_cmdline_user_args()[1]
	var test_data: Dictionary=screen.latest_snapshot.duplicate(true)
	test_data.parties[0].recovery={"eligible":true}
	test_data.restedXp=500
	for role in ["manager","cook","server","chef"]:
		var copy:=TaskPanel.new()
		copy.visual=true
		copy.rehearsal=true
		screen.add_child(copy)
		copy.size=panel.size
		copy.set_state(test_data,me,role)
		for ticket in test_data.tasks:
			if ticket.id==id:copy.preview_from_floor(ticket)
		for i in 4:await process_frame
		if copy.care_button.visible!=(role=="manager") or copy.pass_status.visible==(role=="manager"):
			fail("Guest care and the pass were incorrectly exposed on "+role);return
		if copy.get_combined_minimum_size().y>panel.size.y+1:
			fail("Panel overflows for %s, needs %s in panel %s"%[role,copy.get_combined_minimum_size(),panel.size]);return
		if role=="manager" and not copy.detail_box.get_node_or_null("CallForCover"):
			fail("Manager cannot call for help.");return
		if not copy.table_target.visible or copy.table_target.text.is_empty():
			fail("Recipe target missing from "+role+" ticket.");return
		copy.queue_free()
	for ticket in panel.tasks:
		if ticket.id==id:panel.select_task(ticket)
	if " + " in panel.prompt_label.text:fail("Plate preview asked for a drink already served.");return
	for i in 5:await process_frame
	var status:=panel.pass_status
	# An assembly ticket is visible to the chef before it holds any food.
	var unmade:={"taskId":"cold-prep","table":"T99","stage":"plating","quantity":1,
		"readyCount":0,"plates":[{"number":1,"ready":false}],"oldestReadyAt":null}
	var entries:Array=[unmade]+status.rows
	status.refresh([unmade],int(test_data.serverTime))
	if status.visible or status.rows:fail("Unmade cold plate activated the pass clock");return
	status.refresh(entries,int(test_data.serverTime))
	if status.rows.size()!=3 or "T99" in status.tooltip_text:fail("Unmade plate mixed in with hot food");return
	if not status.visible or "Need plate 2" not in status.text or "4 waiting" not in status.text:
		fail("Mixed order progress missing. "+status.text);return
	if "Plate now" not in status.tooltip_text or "Pick up" not in status.tooltip_text:
		fail("Incomplete pass breakdown.");return
	if "Browning" not in status.text or "Remake" not in status.tooltip_text:
		fail("Missing lamp feedback or returned order. "+status.tooltip_text);return
	var mixed: Dictionary=status.rows[0].duplicate(true)
	mixed.plates[1]=mixed.plates[0].duplicate(true)
	var cold_at:=int(mixed.oldestReadyAt)+int(mixed.plates[0].lamp.graceMs)+int(mixed.plates[0].lamp.fadeMs)
	mixed.plates[1].readyAt=cold_at
	mixed.readyCount=2
	if preload("res://scripts/pass_status.gd").condition(mixed,cold_at)!="Browning":
		fail("Double does not show the same average loss as delivery.");return
	var before:=status.text
	await capture("career-pass-queue.png")
	await create_timer(1.45).timeout
	if status.text==before:fail("The queue clock stopped");return
	panel.begin.pressed.emit()
	while not is_instance_valid(screen.activity_window) or not screen.activity_window.received:await process_frame
	var station=screen.activity_window.workspace
	if station.orders.size()!=3:fail("Missing rail tickets");return
	station.set_orders(entries,id,int(screen.latest_snapshot.serverTime))
	if station.orders.size()!=3 or station.orders.has(unmade):fail("Unmade plate listed on the pass rail");return
	if " + " in screen.activity_window.order_title.text:fail("Rail asks for a drink already served.");return
	var delayed: Dictionary=panel.selected_task.duplicate(true)
	delayed.context.includeDrink=true
	if " + " not in screen.activity_window.ticket_title(delayed):
		fail("A deferred drink must still appear.");return
	var first: String=station._get_tooltip(Vector2(102,23))
	await capture("career-pass-progress.png")
	await create_timer(1.4).timeout
	if station._get_tooltip(Vector2(102,23))==first:fail("The rail clock stopped");return
	print("Verified pass. ",before," -> ",status.text)
	screen.queue_free()
	await create_timer(.32).timeout
	quit()

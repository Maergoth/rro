extends SceneTree
const UI=preload("res://scripts/atlas_ui.gd")
const Round=preload("res://scripts/activity_round.gd")
var api
var current_shift_id:="shift"
var current_role_id:="server"
var latest_snapshot:={}
var bootstrap:={"character":{"id":"me"}}
var current_floor=Node.new()
var activity_window
var current_task_panel
var realtime:={"authenticated":false}
var sample: Dictionary
var path: String

func _initialize() -> void:
	run.call_deferred()

func post_json(route:String,_payload: Dictionary,receive:Callable) -> void:
	receive.call(true,sample.preview if route.ends_with("preview") else sample,200)

func send_movement(_direction: Vector2) -> void:
	pass

func save(name:String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(path.path_join(name+".png"))!=OK:
		quit(1)

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	sample=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	path=args[1]
	api=self
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var page:=Control.new()
	var client=preload("res://scripts/main.gd").new()
	page.theme=client.make_theme()
	client.sound.free()
	client.free()
	root.add_child(page)
	page.add_child(current_floor)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.block(page,Rect2(0,0,1600,900),Color("09243b"))
	var editor:=preload("res://scripts/menu_editor.gd").new()
	page.add_child(editor)
	editor.setup(self,"house",sample.menu)
	await create_timer(.16).timeout
	assert(editor.options.tasting.tooltip_text.contains("35 seconds"))
	await save("menu")
	editor.hide()
	var hub:=preload("res://scripts/shift_hub.gd").new()
	page.add_child(hub)
	hub.set_process(false)
	hub.game=self
	hub.info=Label.new()
	hub.info.hide()
	hub.add_child(hub.info)
	var school:=preload("res://scripts/menu_training.gd").new()
	page.add_child(school)
	school.setup_menu(hub,"house","First round")
	school.cards.tasting.pressed.emit()
	assert(school.caption.text.contains("85s"))
	school.course_switch.pressed.emit()
	assert(school.caption.text.contains("35s"))
	await save("training")
	school.hide()
	var board:=TaskPanel.new()
	current_task_panel=board
	board.visual=true
	board.rehearsal=true
	var task:Dictionary=sample.task
	var plate:={"number":1,"ready":true,"readyAt":78000,"lamp":{"graceMs":6000,"fadeMs":30000,"maxLoss":30}}
	var row_data:={"table":"T2","taskId":"deliver","stage":"ready","quantity":1,"readyCount":1,"oldestReadyAt":78000,"recook":true,"plates":[plate]}
	latest_snapshot={"shift":{"state":"open"},"tasks":[task],"serverTime":100000,"parties":[{"id":"party","tableLabel":"T2"}],"pass":[row_data]}
	var panel:=PanelContainer.new()
	UI.place(page,panel,Rect2(38,36,410,796))
	panel.add_child(board)
	board.set_state(latest_snapshot,"me","server")
	board.select_task(task)
	var row=board.queue_box.get_child(0)
	assert(row.text.contains("Remake") and row.tooltip_text.contains("65 seconds"))
	assert(board.table_target.text.contains("5s late"))
	assert(Round.Target.live({"targetSeconds":65,"kitchenSense":"","orderedAt":30000},100000)=="Table target 65s")
	panel.hide()
	var station:=Round.new()
	page.add_child(station)
	station.setup(self,task)
	var drink:=station.ticket_title({"partyId":"party","challengeKind":"pour","ownerRoleId":"server","label":"First drink","context":{"drinkId":"soda","menuId":"house"}})
	assert(drink.contains("Plain soda") and not drink.contains("burger"))
	var deferred:=task.duplicate(true)
	deferred.context.includeDrink=true
	deferred.context.drinkId="lime"
	station.show_target(deferred)
	assert(station.order_title.text.contains("+ drink") and station.order_title.tooltip_text.contains("Lime soda"))
	station.show_target(task)
	assert(Round.station_title({"context":{"partySize":2},"activityId":"server-dessert-check-read"})=="Clear or box the meal")
	assert(station.order_title.text.contains("Remake"))
	assert(station.table_clock.text.contains("5s late"))
	station.command="ack"
	station.workspace.drops[0]=Vector2(650,220)
	station.acknowledge("ack",{"completed":true,"success":true,"outcome":"1/1 placed","score":95,"mealLateSeconds":5,"lampLoss":16,"unavailablePlates":1})
	assert(station.help.text.contains("5s past target") and station.help.text.contains("−16"))
	assert(Round.Target.receipt({"returnedPlates":1}).contains("remake"))
	await save("receipt")
	current_floor=null
	await station.tree_exited
	print("Verified meal targets")
	quit()

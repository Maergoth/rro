extends SceneTree
const UI=preload("res://scripts/atlas_ui.gd")
const Round=preload("res://scripts/activity_round.gd")
const Kitchen=preload("res://scripts/kitchen_games.gd")
const Pass=preload("res://scripts/pass_station.gd")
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

func check_duo(page: Control) -> void:
	var grill:=Kitchen.new()
	UI.place(page,grill,Rect2(320,10,960,460))
	grill.live_grill=true
	grill.setup(sample.starter,0)
	var pans:=[]
	var tickets:=[]
	for i in 4:
		var recipe: Dictionary=sample.starter.recipe if not i else sample.steak.recipe
		pans.append({"taskId":str(i),"workerId":"me" if not i else "friend","workerName":"Sam","slot":i+1})
		tickets.append({"id":str(i),"claimedByCharacterId":pans[i].workerId,"challengeKind":"sear","phaseIndex":maxi(0,i-1),
			"context":{"menuId":"tasting","course":recipe.course,"tomato":recipe.tomato}})
	grill.sync_grill({"capacity":4,"available":0,"burners":pans},tickets,"me","0",{})
	grill.show_pan(2.,0)
	grill.set_process(false)
	grill._elapsed=sample.starter.target
	assert(Round.Target.is_tomato(grill.grill[0].menu) and not Round.Target.is_tomato(grill.grill[1].menu))
	var trays:=[]
	for i in 2:
		var tray:=Pass.new()
		UI.place(page,tray,Rect2(38+784*i,484,960,460))
		tray.scale=Vector2(.77,.77)
		tray.setup(sample.plates[i],0)
		tray.drops[0]=Vector2(650,220)
		assert(Round.Target.is_tomato(tray.ticket)==(i==0))
		trays.append(tray)
	await save("duo")
	for tray in trays:tray.free()
	grill.free()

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
	var tasting: Dictionary=sample.menu.choices.filter(func(d):return d.id=="tasting")[0]
	var first: int=tasting.firstCourse.targetSeconds
	var second: int=tasting.secondCourse.targetSeconds
	assert(Round.Target.card(tasting)=="Starter 8 min · Main 15 min")
	assert(Round.Target.card({"targetSeconds":900,"secondCourse":{"targetSeconds":480}})=="1st 15 min   ·   2nd 8 min")
	assert(editor.options.tasting.tooltip_text.contains(Round.Target.allowance(first)))
	assert(editor.options.tasting.tooltip_text.contains(Round.Target.duration(second)))
	assert(editor.options.tasting.tooltip_text.contains(Round.Target.allowance(second)))
	assert(Round.Target.allowance(30).contains("1:30 total"))
	assert(Round.Target.allowance(45).contains("1:45 total"))
	assert(Round.Target.allowance(480).contains("9 min total"))
	assert(Round.Target.allowance(900).contains("16:30 total"))
	assert(Round.Target.allowance(601).contains("11:01.1 total"))
	for band in ["value","premium","standard"]:
		editor.plans[band].pressed.emit()
		await process_frame
		var help: Label=editor.card.get_node("Help")
		assert(editor.pricing==band and help.get_visible_line_count()>=help.get_line_count())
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
	assert(school.caption.text.contains(Round.Target.duration(first)) and school.caption.text.contains(Round.Target.allowance(first)))
	assert(school.pairing.text.contains("Grilled tomato") and school.options.sear.get_node("Count").text=="1 step")
	assert(not school.options.order.disabled and not school.options.pour.disabled)
	assert(school.practice_target(sample.order).contains("Starter 8 min · Main 15 min"))
	await save("training")
	school.course_switch.pressed.emit()
	assert(school.pairing.text.contains("Steak") and school.options.sear.get_node("Count").text=="3 steps")
	assert(school.options.order.disabled and school.options.pour.disabled)
	assert(school.caption.text.contains(Round.Target.duration(second)) and school.caption.text.contains(Round.Target.allowance(second)))
	assert(school.practice_target({"recipe":{"course":2,"targetSeconds":second}}).contains(Round.Target.allowance(second)))
	await save("main")
	school.hide()
	await check_duo(page)
	var board:=TaskPanel.new()
	assert(board.order_label({"menuId":"tasting","course":1,"tomato":true})=="Grilled tomato")
	assert(board.order_label({"menuId":"tasting","course":2,"tomato":false})=="Onion steak")
	assert(board.order_label({"menuId":"tasting","course":1,"reorderStage":"cook"})=="Onion steak")
	assert(board.order_label({"menuId":"tasting","course":2})=="Grilled tomato")
	assert(board.order_label({"menuId":"tasting","course":1})=="Onion steak duo")
	current_task_panel=board
	board.visual=true
	board.rehearsal=true
	var task:Dictionary=sample.task
	var goal:=int(task.context.targetSeconds)
	var target_at:=int(task.context.orderedAt)+1000*goal
	var now:=target_at+5000
	var grace:=Round.Target.grace_ms(goal)
	var extra:=Round.Target.duration(ceili(grace/1000.)-5)+" grace left"
	task.dueAt=now+18000
	var plate:={"number":1,"ready":true,"readyAt":now-22000,"lamp":{"graceMs":6000,"fadeMs":30000,"maxLoss":30}}
	var row_data:={"table":"T2","taskId":"deliver","stage":"ready","quantity":1,"readyCount":1,"oldestReadyAt":plate.readyAt,"recook":true,"plates":[plate]}
	latest_snapshot={"shift":{"state":"open"},"tasks":[task],"serverTime":now,"parties":[{"id":"party","tableLabel":"T2"}],"pass":[row_data]}
	var panel:=PanelContainer.new()
	UI.place(page,panel,Rect2(38,36,410,796))
	panel.add_child(board)
	board.set_state(latest_snapshot,"me","server")
	board.select_task(task)
	var row=board.queue_box.get_child(0)
	assert(row.text.contains("Remake") and row.tooltip_text.contains(Round.Target.duration(goal)))
	assert(board.table_target.text.contains(extra))
	assert(Round.Target.live(task.context,target_at+grace).contains("Grace ends now"))
	assert(Round.Target.live(task.context,target_at+grace+1).contains("1s late"))
	assert(Round.Target.live({"targetSeconds":900},now)=="Table target 15 min")
	assert(Round.Target.live({"targetSeconds":900,"kitchenSense":"","orderedAt":30000},now)=="Table target 15 min")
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
	assert(station.table_clock.text.contains(extra))
	station.command="ack"
	station.workspace.drops[0]=Vector2(650,220)
	station.acknowledge("ack",{"completed":true,"success":true,"outcome":"1/1 placed","score":95,"mealLateSeconds":5,"mealInGrace":1,"mealWaitPenalty":0,"lampLoss":16,"unavailablePlates":1})
	assert(station.help.text.contains("5s past target") and station.help.text.contains("−16"))
	assert(station.help.text.contains("No wait penalty"))
	var late:=Round.Target.receipt({"mealLateSeconds":125,"mealInGrace":0,"mealWaitPenalty":3})
	assert(late.contains("2:05 past target") and late.contains("Wait penalty −3"))
	assert(Round.Target.receipt({"mealLateSeconds":135,"mealInGrace":0,"mealWaitPenalty":0})=="2:15 past target")
	assert(Round.Target.receipt({"returnedPlates":1}).contains("remake"))
	await save("receipt")
	current_floor=null
	await station.tree_exited
	print("Verified meal targets")
	quit()

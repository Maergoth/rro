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
class TestFloor:
	extends Node
	var visits_blocked:=false
var current_floor=TestFloor.new()
var menu_window
var activity_window
var current_task_panel
class FakeConnection:
	extends RefCounted
	var authenticated:=false
	var submitted:Array
	func send_command(_op:String,_shift:String,payload:Dictionary) -> String:
		submitted=payload.inputs
		return "ack"
var realtime:=FakeConnection.new()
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
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(path.path_join(name+".png"))!=OK:
		quit(1)

func drag(view,from:Vector2,to:Vector2) -> void:
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=from if down else to
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		view._gui_input(event)

func arrange(view) -> void:
	for i in view.food.size():
		drag(view,view.source_at(i),view.unpack_point(int(view._game.sequence[i])))
	assert(not view.carry.disabled and view._level(view.drops)>=90 and not view._done)

func check_balance(page:Control) -> void:
	var boards:=[]
	for i in sample.loads.size():
		var view:=Pass.new()
		UI.place(page,view,Rect2(38+784*(i%2),76+389*floori(i/2.),960,460))
		view.scale=Vector2(.77,.77)
		view.setup(sample.loads[i],0)
		assert(view.carry.disabled)
		boards.append(view)
	await save("trays")
	for view in boards:arrange(view)
	await save("balanced")
	var pair=boards[2]
	var first:Vector2=pair.drops[0]
	var other:Vector2=pair.drops[1]
	drag(pair,first,other)
	assert(pair.drops[0]==first and not pair.blocked.is_empty())
	drag(pair,pair.drops[2],pair.source_at(2))
	assert(not pair.drops.has(2) and pair.carry.disabled)
	drag(pair,pair.source_at(2),pair.hub+Vector2(10,130))
	assert(pair._level(pair.drops)<90 and not pair.carry.disabled)
	var single=boards[0]
	drag(single,single.drops[0],single.hub+Vector2(18,0))
	assert(single._level(single.drops)==90)
	drag(single,single.drops[0],single.hub+Vector2(65,12))
	assert(single._level(single.drops)<90)
	await save("tilt")
	for view in boards:
		arrange(view)
		view.carry.pressed.emit()
		assert(view._done and view._picks.size()==view._game.sequence.size())
		for i in view.food.size():assert(view._picks[i]==int(view._game.sequence[i]))
		view.free()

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
		arrange(tray)
		assert(Round.Target.is_tomato(tray.ticket)==(i==0))
		trays.append(tray)
	await save("duo")
	for tray in trays:tray.free()
	grill.free()
	trays.clear()
	for i in sample.pairings.size():
		var tray:=Pass.new()
		UI.place(page,tray,Rect2(38+784*(i%2),76+389*floori(i/2.),960,460))
		tray.scale=Vector2(.77,.77)
		tray.setup(sample.pairings[i],0)
		arrange(tray)
		assert(tray.ticket.side==sample.menu.sideChoices[i].label)
		trays.append(tray)
	await save("sides")
	for tray in trays:tray.free()
	for sheet in ["courses","plating"]:
		trays.clear()
		for i in sample[sheet].size():
			var step:Dictionary=sample[sheet][i]
			var pass_view:=Pass.new()
			UI.place(page,pass_view,Rect2(38+784*(i%2),76+389*floori(i/2.),960,460))
			pass_view.scale=Vector2(.77,.77)
			pass_view.setup(step,step.recipe.phase)
			assert(pass_view.instruction.contains("Drag") and not pass_view.instruction.contains("mark"))
			trays.append(pass_view)
		await save(sheet)
		for view in trays:
			for i in view.food.size():
				var goal:Vector2=Vector2(650 if view.food.size()==1 else 505+290*i,220)+view._offset(view.food[i].kind)
				assert(goal==view.unpack_point(int(view._game.sequence[i])))
				for down in [true,false]:
					var event:=InputEventMouseButton.new()
					event.button_index=MOUSE_BUTTON_LEFT
					event.pressed=down
					event.position=view.source_at(i) if down else goal
					view._gui_input(event)
			assert(view._done and view._picks.size()==view._game.sequence.size())
			for i in view.food.size():assert(view._picks[i]==int(view._game.sequence[i]))
		await save(sheet+"-placed")
		for view in trays:view.free()

func check_serving(page:Control) -> void:
	for key in ["glass","dining"]:
		var glass:bool=key=="glass"
		var step:Dictionary=sample[key]
		var ticket:Dictionary=sample.task.duplicate(true)
		ticket.challenge=step
		ticket.phaseIndex=0 if glass else 1
		ticket.phaseCount=1 if glass else 2
		ticket.context={"menuId":"special","drinkId":"lime","drinkOnly":glass}
		var activity:=Round.new()
		page.add_child(activity)
		activity.setup(self,ticket)
		var view=activity.workspace
		assert(activity.activity_title.text=="Serve the table")
		if glass:assert(activity.order_title.text.contains("Lime soda") and not activity.order_title.text.contains("steak"))
		assert(view.carry.disabled)
		await save(key)
		if glass:
			drag(view,view.source_at(0),view.mat(2))
			view.carry.pressed.emit()
			assert(realtime.submitted.size()==1 and realtime.submitted[0]==2)
			activity.acknowledge("ack",{"completed":true,"success":true,"score":100,"outcome":"Everyone got their order"})
			assert(view.carry.text=="Served")
		else:
			assert(view.food[0].side!=view.food[1].side)
			drag(view,view.source_at(0),view.mat(4))
			drag(view,view.source_at(1),view.mat(1))
			drag(view,view.mat(4),view.mat(1))
			assert(view.placements[1]==4 and view.placements[0]==1)
			drag(view,view.source_at(2),view.mat(4))
			assert(not view.carry.disabled)
			await save("assigned")
			view.carry.pressed.emit()
			assert(realtime.submitted[0]==1 and realtime.submitted[1]==4 and realtime.submitted[2]==4)
			activity.acknowledge("ack",sample.wrong.merged({"completed":true,"score":68}))
			assert(activity.release.disabled and activity.help.text.contains("−2 satisfaction"))
			await create_timer(1.5).timeout
			assert(view.progress>.1 and view.progress<.9)
			await save("correcting")
			await create_timer(1.75).timeout
			assert(view.placements[0]==2 and activity.release.disabled)
			await save("corrected")
		while not is_instance_valid(activity.continue_button):await process_frame
		activity.dismiss_result()
		await activity.tree_exited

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
	var guide:=preload("res://scripts/service_standards.gd").new()
	page.add_child(guide)
	menu_window=guide
	guide.setup(self)
	assert(current_floor.visits_blocked)
	await save("standards")
	for label in guide.find_children("*","Label",true,false):
		assert(label.get_visible_line_count()>=label.get_line_count(),label.text)
		assert(not label.text.to_lower().contains("grace"))
	guide.dismiss.pressed.emit()
	assert(menu_window==null and not current_floor.visits_blocked)
	var editor:=preload("res://scripts/menu_editor.gd").new()
	page.add_child(editor)
	editor.setup(self,"house",sample.menu)
	await create_timer(.16).timeout
	var tasting: Dictionary=sample.menu.choices.filter(func(d):return d.id=="tasting")[0]
	var first: int=tasting.firstCourse.targetSeconds
	var second: int=tasting.secondCourse.targetSeconds
	assert(Round.Target.card(tasting)=="Starter 8 min · Main 15 min")
	assert(Round.Target.card({"targetSeconds":900,"secondCourse":{"targetSeconds":480}})=="1st 15 min   ·   2nd 8 min")
	assert(not editor.options.tasting.tooltip_text.contains("penalty"))
	assert(Round.Target.hint(tasting)==Round.Target.card(tasting))
	for band in ["value","premium","standard"]:
		editor.plans[band].pressed.emit()
		await process_frame
		var help: Label=editor.card.get_node("Help")
		assert(editor.pricing==band and help.get_visible_line_count()>=help.get_line_count())
	await save("menu")
	for id in ["tomato","garden","cake","sundae"]:editor.extras[id].pressed.emit()
	assert(editor._body().starters.is_empty() and editor._body().desserts.is_empty())
	assert(editor.options.tasting.get_node("Title").text=="Onion steak")
	assert(not editor.options.tasting.get_node("Art").paired)
	editor.extras.sundae.pressed.emit()
	assert(editor._body().starters.is_empty() and editor._body().desserts==["sundae"])
	for id in ["fries","potatoes","vegetables"]:editor.side_cards[id].pressed.emit()
	assert(editor._body().sides==["salad"])
	await save("solo")
	editor.extras.tomato.pressed.emit()
	assert(editor.options.tasting.get_node("Art").paired)
	assert(editor.options.tasting.get_node("Timing").text=="Starter 8 min · Main 15 min")
	editor.side_cards.salad.pressed.emit()
	assert(editor._body().sides==["salad"] and editor.note.text.contains("Keep one side"))
	assert(sample.menu.sides.size()==4)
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
	school.side_cards.salad.pressed.emit()
	assert(school.selection.sideId=="salad" and school.pairing.text.contains("Side salad"))
	school.cards.tasting.pressed.emit()
	assert(school.caption.text.contains(Round.Target.duration(first)) and not school.caption.text.contains("penalty"))
	assert(school.pairing.text.contains("Grilled tomato") and school.options.sear.get_node("Count").text=="1 step")
	assert(not school.options.order.disabled and not school.options.pour.disabled)
	assert(school.practice_target(sample.order).contains("Starter 8 min · Main 15 min"))
	await save("training")
	school.course_switch.pressed.emit()
	assert(school.pairing.text.contains("Side salad"))
	assert(school.pairing.text.contains("Steak") and school.options.sear.get_node("Count").text=="3 steps")
	assert(school.options.order.disabled and school.options.pour.disabled)
	assert(school.caption.text.contains(Round.Target.duration(second)) and not school.caption.text.contains("penalty"))
	assert(school.practice_target({"recipe":{"course":2,"targetSeconds":second}}).strip_edges()=="Table target 15 min")
	await save("main")
	school.hide()
	await check_duo(page)
	await check_balance(page)
	var board:=TaskPanel.new()
	assert(board.order_label({"menuId":"tasting","course":1,"tomato":true})=="Grilled tomato")
	assert(board.order_label({"menuId":"tasting","course":2,"tomato":false})=="Onion steak")
	assert(board.order_label({"menuId":"tasting","course":1,"reorderStage":"cook"})=="Onion steak")
	assert(board.order_label({"menuId":"tasting","course":2})=="Grilled tomato")
	assert(board.order_label({"menuId":"tasting","course":1})=="Onion steak duo")
	assert(board.order_label({"menuId":"tasting","part":"main","course":1})=="Onion steak")
	assert(board.order_label({"menuId":"house","part":"dessert","extra":"cake"})=="Chocolate cake")
	assert(board.order_label({"menuId":"special","part":"starter","extra":"garden"})=="Garden salad")
	assert(board.order_label({"drinkId":"lime","part":"refill"})=="Lime soda")
	current_task_panel=board
	board.visual=true
	board.rehearsal=true
	var task:Dictionary=sample.task
	var goal:=int(task.context.targetSeconds)
	var target_at:=int(task.context.orderedAt)+1000*goal
	var now:=target_at+5000
	var extra:="Past target"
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
	assert(Round.Target.live(task.context,target_at-1000).contains("1s left"))
	assert(Round.Target.live(task.context,target_at).contains("Due now"))
	assert(Round.Target.live(task.context,target_at+1)==Round.Target.live(task.context,target_at+100000))
	assert(Round.Target.live({"targetSeconds":900},now)=="Table target 15 min")
	assert(Round.Target.live({"targetSeconds":900,"kitchenSense":"","orderedAt":30000},now)=="Table target 15 min")
	panel.hide()
	await check_serving(page)
	var station:=Round.new()
	page.add_child(station)
	station.setup(self,task)
	var drink:=station.ticket_title({"partyId":"party","challengeKind":"pour","ownerRoleId":"server","label":"First drink","context":{"drinkId":"soda","menuId":"house"}})
	assert(drink.contains("Plain soda") and not drink.contains("burger"))
	var refill:=station.ticket_title({"partyId":"party","challengeKind":"pour","ownerRoleId":"server","label":"Refill","context":{"drinkId":"lime","part":"refill"}})
	assert(refill.contains("Lime soda") and not refill.contains("burger"))
	for part in ["starter","main","refill","dessert"]:
		var concealed:=task.duplicate(true)
		concealed.activityId="server-seat-order"
		concealed.context.merge({"part":part,"conversation":true,"item":"cake","drinkId":"lime","includeDrink":true},true)
		station.show_target(concealed)
		assert(station.order_title.text==board.table_names[task.partyId])
		assert(station.order_title.tooltip_text==station.order_title.text and station.table_clock.text.contains(extra))
		assert(Round.station_title(concealed)!="Load the tray")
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
	arrange(station.workspace)
	station.acknowledge("ack",{"completed":true,"success":true,"outcome":"1/1 placed","score":95,"mealLateSeconds":5,"mealInGrace":1,"mealWaitPenalty":0,"lampLoss":16,"unavailablePlates":1})
	assert(not station.help.text.contains("past target") and station.help.text.contains("−16"))
	assert(not station.help.text.contains("No wait penalty"))
	var late:=Round.Target.receipt({"mealLateSeconds":125,"mealInGrace":0,"mealWaitPenalty":3})
	assert(late=="Guests waited too long")
	assert(Round.Target.receipt({"mealLateSeconds":135,"mealInGrace":0,"mealWaitPenalty":0}).is_empty())
	assert(Round.Target.receipt({"returnedPlates":1}).contains("remake"))
	assert(Round.Target.receipt({"traySpilled":1}).contains("Tray spilled"))
	await save("receipt")
	current_floor=null
	while not is_instance_valid(station.continue_button):await process_frame
	station.dismiss_result()
	await station.tree_exited
	print("Verified meal targets")
	quit()

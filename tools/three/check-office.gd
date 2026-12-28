extends SceneTree

var game

func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func ready_for(condition: Callable,step: String) -> bool:
	var limit:=Time.get_ticks_msec()+9000
	while not condition.call() and Time.get_ticks_msec()<limit:await process_frame
	if condition.call():return true
	push_error("Office fixture timed out at "+step)
	quit(1)
	return false

func shot(key: String) -> void:
	await process_frame
	if DisplayServer.get_name()=="headless":return
	await create_timer(.45).timeout
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	assert(root.get_texture().get_image().save_png(folder.path_join("career-office-"+key+".png"))==OK)

func loaded() -> bool:
	return is_instance_valid(game.menu_window) and "editor" in game.menu_window and not game.menu_window.editor.pending and not game.menu_window.editor.ledger.is_empty()

func open_catalogue(terminal:Button) -> Control:
	if not terminal.is_visible_in_tree():game.find_child("ShiftMenu",true,false).pressed.emit()
	assert(terminal.is_visible_in_tree() and not terminal.disabled)
	terminal.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.menu_window) and not game.menu_window.busy,"office computer"):return null
	var office=game.menu_window
	assert(office.state.owner and office.state.unlocked and game.current_floor.visits_blocked)
	office.frame.get_node("PageOrders").pressed.emit()
	if not await ready_for(func():return not office.busy and office.ledger.has("pos"),"orders ledger"):return null
	for button:Button in office.body.find_children("*","Button",true,false):
		if button.text=="Open catalogue":
			assert(button.is_visible_in_tree() and not button.disabled)
			button.pressed.emit()
			assert(office.suspended and not office.frame.visible)
			if not await ready_for(loaded,"supply catalogue"):return null
			return office
	push_error("No supply catalogue in the Orders page")
	quit(1)
	return null

func leave_office(office:Control,tablets:bool) -> bool:
	if not await ready_for(func():return game.menu_window==office and not office.suspended and not office.busy,"return to Orders"):return false
	assert(office.frame.is_visible_in_tree() and office.page=="Orders" and game.current_floor.visits_blocked)
	assert(office.ledger.pos.tablets==tablets and office.ledger.items.any(func(item):return item.sku=="open-sign-10" and item.arrivesAt!=null))
	press(KEY_ESCAPE)
	return await ready_for(func():return not is_instance_valid(game.menu_window),"Escape from office")

func go_back(vendor) -> void:
	var back=vendor.top.get_child(-1)
	assert(back.text=="Back")
	back.pressed.emit()
	assert(not is_instance_valid(game.menu_window))

func press(key: Key) -> void:
	var event:=InputEventKey.new()
	event.pressed=true
	event.keycode=key
	root.push_input(event)

func arrive_at_work() -> bool:
	if not await ready_for(func():return is_instance_valid(game.travel.street),"work commute"):return false
	await preload("board-trip.gd").drive(game.travel)
	return await ready_for(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.team_room),"arrive at work")

func forecast(job: String) -> void:
	var employee:=job=="server"
	var key:="employee" if employee else "owner"
	if employee:game.career_view.controls.work.pressed.emit()
	else:
		game.career_view.controls.owner.pressed.emit()
		if not await ready_for(func():return is_instance_valid(game.current_site) and not game.current_site.plan.is_empty(),"studio"):return
		game.owner_shift.pressed.emit()
	if not await arrive_at_work():return
	var room=game.career_view.team_room
	if not await ready_for(func():return is_instance_valid(room.open_button) and not room.open_button.disabled,"forecast and wages"):return
	assert(room.wage_labels.size()==7 and room.wage_labels.has("bartender"))
	assert(room.duty_buttons.bartender.visible==(room.wage_policy.barWells>0))
	assert(room.wage_labels.server.text.ends_with("/hr + tips"))
	assert(room.wage_labels.cook.text.ends_with("/hr"))
	assert(room.wage_policy.rates.server<room.wage_policy.rates.cook)
	if employee:
		assert(not room.wage_button.visible)
		room.wage_options()
		assert(not is_instance_valid(room.wage_editor))
		assert(room.promotion and not room.promotion.unlocked and room.hired_role==job)
		assert(room.find_children("*","Label",true,false).any(func(l):return "0/200 XP" in l.text and "80%" in l.text))
		assert(room.duty_buttons.cook.disabled and not room.duty_buttons.server.disabled)
		room.choose("cook")
		assert(room.role==job)
	else:
		assert(room.titleholder and room.duty_buttons.size()==7 and not room.duty_buttons.has("owner"))
		assert(room.wage_button.visible and not room.wage_button.disabled)
		room.wage_button.pressed.emit()
		var editor=room.wage_editor
		assert(editor.amounts.size()==(8 if room.wage_policy.barWells else 6) and editor.save_button.disabled)
		assert(editor.amounts.has("bartender")==(room.wage_policy.barWells>0))
		var original: String=editor.amounts.cook.text
		editor.increases.cook.pressed.emit()
		assert(editor.amounts.cook.text!=original and not editor.save_button.disabled)
		editor.cancel_button.pressed.emit()
		if not await ready_for(func():return not room.wage_loading,"cancel raise"):return
		room.wage_button.pressed.emit()
		editor=room.wage_editor
		assert(editor.amounts.cook.text==original)
		for bad in ["-3","8","1e3","12.345","15.-5","99",""]:
			editor.amounts.cook.text=bad
			editor.refresh()
			assert(editor.save_button.disabled)
		editor.amounts.cook.text="37.25"
		if room.wage_policy.barWells:
			for bad in ["-1","100.01","15.345",""]:
				editor.amounts["bar-share"].text=bad
				editor.refresh()
				assert(editor.save_button.disabled)
			editor.amounts["bar-share"].text="8.25%"
		editor.refresh()
		assert(not editor.save_button.disabled)
		await shot("hourly-wages")
		editor.save_button.pressed.emit()
		if not await ready_for(func():return not is_instance_valid(room.wage_editor),"save wages"):return
		assert(room.wage_labels.cook.text=="$37.25/hr")
		if room.wage_policy.barWells:assert(room.wage_policy.barShareBp==825)
		room.duty_buttons[job].pressed.emit()
		assert(room.role==job and room.titleholder)
		assert(room.wage_labels.cook.text=="$37.25/hr")
	await shot(key+"-duty")
	var period:="lunch" if employee else "breakfast"
	var time:="12:30" if employee else "07:30"
	var pace: Dictionary={}
	for country in room.ui.data.world.countries:
		for region in country.regions:
			for site in region.get("sites",[]):
				if site.id==room.plain_house:pace=site.location.pace
	print(key,"   ",room.forecast.text,"   ",pace)
	assert(pace.size()==3)
	for meal in ["breakfast","lunch","dinner"]:
		assert(traffic_valid(room.traffic_text[meal].text,pace[meal]))
	assert(room.forecast.text==time+" local   ·   "+period.capitalize()+" rush   ·   "+pace[period])
	var guide: Button
	for button in room.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and button.text=="Service Standards":guide=button
	for label in room.find_children("*","Label",true,false):
		if label.is_visible_in_tree():
			for term in ["promoted","required","table pay","quality","promotion"]:
				assert(not term in label.text.to_lower())
	assert(guide)
	guide.pressed.emit()
	assert(game.menu_window.dismiss.text=="Back to team")
	var targets: Array=[]
	for step in game.menu_window.STAGES:
		assert(step.size()==3)
		targets.append(step[2])
	assert(targets==["2 min","2 min","8 min","15 min","2 min","When ready"])
	await shot(key+"-standards")
	game.menu_window.dismiss.pressed.emit()
	assert(room.role==job and not is_instance_valid(game.menu_window))
	room.open_button.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.current_task_panel) and game.realtime.authenticated,"clock in"):return
	assert(game.current_role_id==job and game.current_shift_id!="")
	assert(is_instance_valid(game.find_child("OfficeComputer",true,false))!=employee)
	var shift_menu=game.find_child("ShiftMenu",true,false)
	if shift_menu:shift_menu.pressed.emit()
	var live=game.find_child("ServiceStandards",true,false)
	assert(live and live.is_visible_in_tree())
	live.pressed.emit()
	assert(game.menu_window.dismiss.text=="Back to shift" and game.current_floor.visits_blocked)
	await shot(key+"-guide")
	press(KEY_ESCAPE)
	if not await ready_for(func():return not is_instance_valid(game.menu_window),"Escape from guide"):return
	assert(game.current_role_id==job and not game.current_floor.visits_blocked and not is_instance_valid(game.activity_window))
	var hud=game.current_floor.floor_hud
	# A background offscreen window may have yielded focus to another test.
	hud._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	if not await ready_for(func():return hud.looking,"mouse look after guide"):return
	var shift_id: String=game.current_shift_id
	press(KEY_ESCAPE)
	assert(is_instance_valid(game.directory_view) and game.current_floor.visits_blocked and not hud.looking)
	game.directory_view.close()
	if not await ready_for(func():return hud.looking and not game.current_floor.visits_blocked,"resume shift"):return
	assert(not game.find_child("ShiftSettings",true,false))
	press(KEY_ESCAPE)
	game.directory_view.launcher.open_app("options")
	assert(game.video_panel.visible and not is_instance_valid(game.video_panel.scene))
	assert(game.current_floor.visits_blocked and not game.directory_view.visible)
	var fps=game.video_panel.rows.show_fps.value
	assert(fps.text=="Off" and not game.fps_counter.visible)
	fps.pressed.emit()
	if not await ready_for(func():return game.fps_counter.visible and game.fps_counter.text.ends_with(" FPS "),"Show FPS"):return
	var prefs:=ConfigFile.new()
	assert(prefs.load("user://display.cfg")==OK and prefs.get_value("display","show_fps")==true)
	fps.pressed.emit()
	game.refresh_fps()
	assert(fps.text=="Advanced" and game.fps_details)
	assert(prefs.load("user://display.cfg")==OK and prefs.get_value("display","show_fps")=="advanced")
	if not await ready_for(func():return game.fps_counter.text.contains("CPU") and game.fps_counter.text.contains("GPU"),"Advanced frame samples"):return
	fps.pressed.emit()
	game.refresh_fps()
	assert(fps.text=="Off" and not game.fps_counter.visible and not game.fps_details)
	fps.pressed.emit()
	game.refresh_fps()
	game.on_realtime_snapshot(game.latest_snapshot)
	await shot(key+"-settings")
	assert(not hud.looking and game.current_floor.visits_blocked and game.realtime.authenticated)
	game.video_panel.audio_button.pressed.emit()
	assert(is_instance_valid(game.video_panel.mixer))
	press(KEY_ESCAPE)
	assert(is_instance_valid(game.video_panel) and not is_instance_valid(game.video_panel.mixer))
	if employee:press(KEY_ESCAPE)
	else:game.video_panel.done.pressed.emit()
	assert(game.directory_view.visible)
	game.directory_view.close()
	hud._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	if not await ready_for(func():return hud.looking and not is_instance_valid(game.video_panel),"return to shift from settings"):return
	assert(game.current_shift_id==shift_id and not game.current_floor.visits_blocked and game.fps_counter.visible)
	assert(Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED)
	print("Duty forecast, standards and in-shift settings verified for ",key)
	await finish()

func finish() -> void:
	game.realtime.close()
	for stream in game.sound.decks+game.sound.voices:
		stream.stop()
		stream.stream=null
	game.queue_free()
	await process_frame
	await create_timer(.35).timeout
	quit()

func traffic_valid(value: String,expected: String) -> bool:
	return value==expected and value in ["Busy","Very busy","Busiest"]

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.title_screen.play.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.roster),"roster"):return
	game.roster.resume.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("owner"),"home"):return
	var job:=OS.get_environment("RRO_CLOCK_JOB")
	if job:
		await forecast(job)
		return
	game.career_view.controls.owner.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.current_site) and not game.current_site.plan.is_empty(),"restaurant studio"):return
	var start=game.find_child("OpeningSupply",true,false)
	assert(start and start.is_visible_in_tree() and start.text=="Opening supplies")
	await shot("studio")
	start.pressed.emit()
	if not await ready_for(loaded,"opening supplies"):return
	var vendor=game.menu_window.editor
	assert(vendor.initial_setup and vendor.ledger.shippingMs==0)
	vendor.focus_sku("open-sign-00")
	assert(vendor.buy.visible and vendor.buy.text.begins_with("Buy for"))
	await shot("opening")
	var floor_angle: float=game.current_site.iso.angle
	var model_angle: float=vendor.angle
	press(KEY_Q)
	await process_frame
	print("Office rotation ",vendor.angle-model_angle,", restaurant rotation ",game.current_site.iso.angle-floor_angle)
	assert(is_equal_approx(floor_angle,game.current_site.iso.angle))
	assert(not is_equal_approx(model_angle,vendor.angle))
	vendor.buy.pressed.emit()
	if not await ready_for(func():return not vendor.pending and vendor.ledger.items.size()==1,"opening purchase"):return
	assert(vendor.ledger.items[0].bay=="sign" and vendor.ledger.items[0].arrivesAt==null)
	var funds:=int(vendor.ledger.cash)
	go_back(vendor)
	if not await ready_for(func():return game.current_site.plan.treasuryCents==funds,"studio funds"):return
	print("Opening supplies arrived immediately and the studio refreshed.")
	assert(not game.owner_shift.disabled)
	game.owner_shift.pressed.emit()
	if not await arrive_at_work():return
	var room=game.career_view.team_room
	if not await ready_for(func():return is_instance_valid(room.open_button) and not room.open_button.disabled,"choose duty"):return
	room.duty_buttons.cook.pressed.emit()
	room.open_button.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.current_task_panel) and game.realtime.authenticated,"clock in"):return
	assert(game.current_role_id=="cook")
	var terminal=game.find_child("OfficeComputer",true,false)
	if terminal and not terminal.is_visible_in_tree():game.find_child("ShiftMenu",true,false).pressed.emit()
	assert(terminal and terminal.is_visible_in_tree() and not terminal.disabled)
	var shift: String=game.current_shift_id
	await shot("clocked-in")
	var office:=await open_catalogue(terminal)
	if not office:return
	vendor=game.menu_window.editor
	assert(game.current_floor.visits_blocked and not vendor.initial_setup and vendor.ledger.shippingMs==3600000)
	vendor.focus_sku("open-sign-10")
	assert(vendor.buy.visible and vendor.buy.text.begins_with("Order for"))
	await shot("order")
	vendor.buy.pressed.emit()
	if not await ready_for(func():return not vendor.pending and vendor.ledger.items.size()==2,"order for delivery"):return
	assert(vendor.ledger.items[1].arrivesAt==vendor.ledger.now+3600000)
	assert(vendor.shipments.visible and not vendor.buy.visible)
	await shot("transit")
	go_back(vendor)
	if not await leave_office(office,false):return
	await process_frame
	assert(not game.current_floor.visits_blocked and game.current_shift_id==shift and game.realtime.authenticated)
	office=await open_catalogue(terminal)
	if not office:return
	vendor=game.menu_window.editor
	assert(vendor.shipments.visible and vendor.shipments.item_count==2)
	vendor.shipments.item_selected.emit(1)
	assert(not vendor.buy.visible and vendor.note.text.contains("On the way"))
	var price:=int(vendor.ledger.pos.priceCents)
	var balance:=int(vendor.ledger.cash)
	assert(vendor.tablets.visible and not vendor.tablets.disabled and price>0)
	assert(vendor.tablet_note.text.contains("/month") and not vendor.tablet_plan.visible)
	vendor.tablets.pressed.emit()
	if not await ready_for(func():return not vendor.pending and vendor.ledger.pos.tablets,"service tablets"):return
	assert(not vendor.tablets.visible and vendor.tablet_note.visible and vendor.ledger.cash==balance-price)
	assert(vendor.tablet_plan.visible and vendor.ledger.pos.autoRenew)
	vendor.tablet_plan.pressed.emit()
	if not await ready_for(func():return not vendor.pending and not vendor.ledger.pos.autoRenew,"stop auto-renewal"):return
	assert(vendor.ledger.pos.tablets and vendor.tablet_note.text.contains("Ends"))
	vendor.tablet_plan.pressed.emit()
	if not await ready_for(func():return not vendor.pending and vendor.ledger.pos.autoRenew,"resume auto-renewal"):return
	assert(vendor.ledger.cash==balance-price and vendor.tablet_note.text.contains("Renews"))
	assert(vendor.shipments.item_count==2)
	press(KEY_ESCAPE)
	if not await leave_office(office,true):return
	assert(game.current_shift_id==shift and not game.current_floor.visits_blocked)
	if not await ready_for(func():return game.latest_snapshot.layout.pos.tablets,"crew has tablets"):return
	print("Office ordering verified. Returned to the same live shift with a single shipment in transit.")
	await finish()

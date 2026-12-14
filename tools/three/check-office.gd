extends SceneTree

var game

func _initialize() -> void:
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
	return is_instance_valid(game.menu_window) and not game.menu_window.editor.pending and not game.menu_window.editor.ledger.is_empty()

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

func forecast(job: String) -> void:
	var employee:=job=="server"
	var key:="employee" if employee else "owner"
	if employee:game.career_view.controls.work.pressed.emit()
	else:
		game.career_view.controls.owner.pressed.emit()
		if not await ready_for(func():return is_instance_valid(game.current_site) and not game.current_site.plan.is_empty(),"studio"):return
		game.owner_shift.pressed.emit()
	var room=game.career_view.team_room
	if not await ready_for(func():return is_instance_valid(room.open_button),"forecast"):return
	if employee:
		assert(room.promotion and not room.promotion.unlocked and room.hired_role==job)
		assert(room.duty_buttons.cook.disabled and not room.duty_buttons.server.disabled)
		room.choose("cook")
		assert(room.role==job)
	else:
		assert(room.titleholder and room.duty_buttons.size()==6 and not room.duty_buttons.has("owner"))
		room.duty_buttons[job].pressed.emit()
		assert(room.role==job and room.titleholder)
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
	print("Duty forecast and standards verified for ",key)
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
	var room=game.career_view.team_room
	if not await ready_for(func():return is_instance_valid(room.open_button),"choose duty"):return
	room.duty_buttons.cook.pressed.emit()
	room.open_button.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.current_task_panel) and game.realtime.authenticated,"clock in"):return
	assert(game.current_role_id=="cook")
	var terminal=game.find_child("OfficeComputer",true,false)
	assert(terminal and terminal.is_visible_in_tree() and not terminal.disabled)
	var shift: String=game.current_shift_id
	await shot("clocked-in")
	terminal.pressed.emit()
	if not await ready_for(loaded,"office computer"):return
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
	await process_frame
	assert(not game.current_floor.visits_blocked and game.current_shift_id==shift and game.realtime.authenticated)
	terminal.pressed.emit()
	if not await ready_for(loaded,"reopen computer"):return
	vendor=game.menu_window.editor
	assert(vendor.shipments.visible and vendor.shipments.item_count==2)
	vendor.shipments.item_selected.emit(1)
	assert(not vendor.buy.visible and vendor.note.text.contains("On the way"))
	press(KEY_ESCAPE)
	if not await ready_for(func():return not is_instance_valid(game.menu_window),"Escape from office"):return
	assert(game.current_shift_id==shift and not game.current_floor.visits_blocked)
	print("Office ordering verified. Returned to the same live shift with a single shipment in transit.")
	await finish()

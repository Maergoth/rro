extends SceneTree
var game
var limit: int
var stage: Viewport

func _initialize() -> void:
	run.call_deferred()

func ready_for(condition: Callable,step: String) -> bool:
	while not condition.call() and Time.get_ticks_msec()<limit:await process_frame
	if condition.call():return true
	push_error("Timeout checking "+step)
	quit(1)
	return false

func shot(key: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if stage.get_texture().get_image().save_png(folder.path_join("career-stock-"+key+".png"))!=OK:
		push_error("Could not save "+key)
		quit(1)

func run() -> void:
	game=load("res://scripts/main.gd").new()
	stage=root
	if DisplayServer.get_name()!="headless":
		# Keep fonts at their authored size on small virtual desktops.
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		var frame:=SubViewportContainer.new()
		root.add_child(frame)
		var view:=SubViewport.new()
		view.size=Vector2i(1600,900)
		view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		frame.add_child(view)
		stage=view
	stage.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	limit=Time.get_ticks_msec()+36000
	game.title_screen.play.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.roster),"roster"):return
	game.roster.resume.pressed.emit()
	var key := "chef_stock" if OS.get_environment("RRO_STOCK_ROLE")=="chef" else "stock"
	if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has(key),"dashboard"):return
	await create_timer(.35).timeout
	await shot("chef" if key=="chef_stock" else "home")
	game.career_view.controls[key].pressed.emit()
	var shop=game.menu_window
	if not await ready_for(func():return shop.data.get("firstOrder",false),"first purchase"):return
	assert(shop.rows.has("tuna") and shop.whole_rows.has("tuna"))
	assert(shop.rows.tuna.name_label.text=="Tuna" and shop.whole_rows.tuna.name_label.text=="Tuna loin")
	shop.cuts_scroller.ensure_control_visible(shop.rows.tuna.panel)
	await process_frame
	assert(shop.cuts_scroller.get_global_rect().has_point(shop.rows.tuna.plus.get_global_rect().get_center()))
	shop.rows.tuna.plus.pressed.emit()
	shop.whole_tab.pressed.emit()
	shop.whole_rows.tuna.plus.pressed.emit()
	assert(shop.due.text=="$17.50")
	await shot("tuna")
	shop.reset.pressed.emit()
	shop.ready_tab.pressed.emit()
	shop.cuts_scroller.scroll_vertical=0
	assert(shop.immediate.visible and shop.pay.disabled)
	assert(shop.starter.visible and not shop.starter.disabled)
	shop.starter.pressed.emit()
	assert(shop.starter.disabled and not shop.pay.disabled and shop._total(shop.rows)==25)
	assert(shop.due.text==shop._money(shop.data.starterBasket.totalCents))
	assert(shop.data.firstOrder and not shop.request)
	await shot("basket")
	shop.reset.pressed.emit()
	assert(not shop.starter.disabled and shop.pay.disabled)
	shop.rows.medallion.count.text="500"
	shop.rows.medallion.count.text_changed.emit("500")
	assert(shop.pay.disabled and shop.rows.patty.plus.disabled)
	shop.whole_tab.pressed.emit()
	assert(shop.whole_rows.patty.plus.disabled)
	shop.ingredients_tab.pressed.emit()
	assert(shop.trays.onion.plus.disabled and shop.packs.tomato.plus.disabled)
	shop.whole_tab.pressed.emit()
	shop.reset.pressed.emit()
	shop.whole_rows.patty.count.text="100"
	shop.whole_rows.patty.count.text_changed.emit("100")
	assert(not shop.pay.disabled and shop.rows.steak.plus.disabled and shop.whole_rows.steak.plus.disabled)
	assert(shop.due.text=="$500.00")
	shop.whole_rows.patty.count.text="101"
	shop.whole_rows.patty.count.text_changed.emit("101")
	assert(shop.pay.disabled and shop.note.text.contains("500"))
	shop.reset.pressed.emit()
	shop.ingredients_tab.pressed.emit()
	shop.packs.basil.count.text="99"
	shop.packs.basil.count.text_changed.emit("99")
	shop.trays.cheese.plus.pressed.emit()
	assert(not shop.rows.patty.plus.disabled and shop.whole_rows.medallion.plus.disabled)
	assert(shop.packs.onion.plus.disabled and not shop.trays.onion.plus.disabled)
	shop.trays.onion.count.text="5"
	shop.trays.onion.count.text_changed.emit("5")
	assert(shop.pay.disabled and shop.note.text.contains("500"))
	shop.reset.pressed.emit()
	assert(shop.packs.basil.count.text=="0" and shop.trays.cheese.count.text=="0" and shop.pay.disabled)
	shop.ready_tab.pressed.emit()
	shop.rows.patty.shortcuts[2].pressed.emit()
	shop.rows.steak.shortcuts[1].pressed.emit()
	shop.rows.medallion.shortcuts[0].pressed.emit()
	assert(shop.due.text=="$205.00" and not shop.pay.disabled)
	await shot("first")
	shop.whole_tab.pressed.emit()
	shop.whole_rows.patty.shortcuts[0].pressed.emit()
	shop.whole_rows.steak.plus.pressed.emit()
	shop.whole_rows.medallion.plus.pressed.emit()
	assert(shop.units.text=="85 ready + 4 whole" and shop.savings.text.contains("105 portions") and shop.savings.text.contains("$11.50"))
	assert(shop.due.text=="$251.00" and shop.whole_rows.steak.discount.text.contains("$0.70"))
	shop.ready_tab.pressed.emit()
	assert(shop.rows.steak.count.text=="25" and shop.due.text=="$251.00")
	shop.whole_tab.pressed.emit()
	shop.refresh.pressed.emit()
	if not await ready_for(func():return not shop.loading,"refresh mixed basket"):return
	assert(shop.whole_rows.patty.count.text=="2" and shop.due.text=="$251.00" and shop.active_tab=="whole")
	await shot("whole-first")
	shop.ingredients_tab.pressed.emit()
	assert(shop.trays.cheese.panel.visible and not shop.rows.steak.panel.visible)
	for id in shop.PANTRY:
		shop.packs[id].plus.pressed.emit()
		var amount:=int({"tomato":8,"basil":3,"onion":4,"cheese":2}[id])
		shop.trays[id].count.text=str(amount)
		shop.trays[id].count.text_changed.emit(str(amount))
	shop.packs.tomato.plus.pressed.emit()
	shop.packs.onion.plus.pressed.emit()
	assert(shop.due.text=="$262.35" and shop.savings.text.contains("152 portions") and shop.savings.text.contains("$13.20"))
	shop.refresh.pressed.emit()
	if not await ready_for(func():return not shop.loading,"refresh ingredients"):return
	assert(shop.active_tab=="ingredients" and shop.trays.basil.count.text=="3")
	await shot("ingredients-first")
	shop.pay.pressed.emit()
	if not await ready_for(func():return not shop.busy and not shop.data.firstOrder,"instant delivery"):return
	assert(shop.data.stock.size()==15 and shop.data.pending.is_empty() and shop.data.treasuryCents==93765)
	assert(shop.data.wholeStock.size()==3 and shop.whole_rows.patty.available.text=="2 uncut")
	assert(shop.whole_rows.steak.count.text=="0" and shop.rows.steak.count.text=="0")
	assert(shop.data.pantry.size()==4 and shop.packs.onion.count.text=="0" and shop.trays.tomato.count.text=="0")
	assert(shop.trays.tomato.available.text.contains("2 packs") and shop.trays.tomato.available.text.contains("8 ready"))
	assert(shop.trays.basil.freshness.text.contains("3 expire in"))
	assert(shop.trays.cheese.rate.text.contains("10d"))
	var old_epoch:int=shop.epoch
	shop.epoch+=3*86400000
	assert(not shop._refresh_freshness())
	assert(shop.trays.basil.freshness.get_theme_color("font_color")==shop.CORAL)
	shop.epoch+=86400000
	assert(shop._refresh_freshness())
	shop.epoch=old_epoch
	assert(not shop._refresh_freshness())
	var house:String=shop.restaurant_id
	shop.back.pressed.emit()
	if key=="stock":assert(game.career_view.controls.treasury.text.contains("$937.65"))
	game.travel_to_work(house,"chef")
	if not await ready_for(func():return is_instance_valid(game.travel.street),"work commute"):return
	await preload("board-trip.gd").drive(game.travel)
	if not await ready_for(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.team_room),"arrive at work"):return
	var room=game.career_view.team_room
	assert(room.duty_bonus.text.contains("+10% character XP") and room.duty_bonus.text.contains("Chef"))
	room.duty_buttons.cook.pressed.emit()
	assert(room.duty_bonus.text.contains("Cook"))
	await shot("duty")
	room.duty_buttons.chef.pressed.emit()
	if not await ready_for(func():return is_instance_valid(room.open_button) and not room.open_button.disabled,"wages"):return
	room.open_button.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.current_task_panel),"clock in"):return
	if key=="stock":
		var strip=game.prep_strip
		if not await ready_for(func():return game.realtime.authenticated and strip.seating.visible,"seating"):return
		if not await ready_for(func():return strip.plan_button.visible,"shift plan"):return
		strip.plan_button.pressed.emit()
		for minutes in [2,5,0]:
			strip.plan.options[minutes].pressed.emit()
			if not await ready_for(func():return strip.last_minutes==minutes and strip.seating_request=="","last seating"):return
			assert(strip.plan.options[minutes].disabled and strip.limit==8)
			if minutes==2:await shot("shift-plan")
		strip.plan_button.pressed.emit()
		for cap in [3,0,8]:
			strip.limits[cap].pressed.emit()
			if not await ready_for(func():return strip.limit==cap and strip.seating_request=="","change pace"):return
			if cap==3:await shot("pace")
	game.open_menu(game.current_restaurant_id)
	if not await ready_for(func():return is_instance_valid(game.menu_window) and not game.menu_window.pending,"service menu"):return
	var menu=game.menu_window
	await shot("menu")
	var original:Dictionary=menu._body().dailySales
	var slot:String=menu.mains[0]
	menu.target_button.pressed.emit()
	var sheet=menu.target_book
	assert(sheet.fields.has(slot) and sheet.fields.size()==original.size())
	sheet.fields[slot].text="32"
	sheet.fields[slot].text_changed.emit("32")
	assert(sheet.summary.text.contains("servings per day"))
	await shot("daily-sales")
	menu.close()
	assert(menu._body().dailySales==original and menu.card.visible)
	menu.target_button.pressed.emit()
	sheet=menu.target_book
	sheet.fields[slot].text="32"
	sheet.apply.pressed.emit()
	assert(menu._body().dailySales[slot]==32 and menu.card.visible)
	if not await ready_for(func():return not menu.pending,"target forecast"):return
	assert(menu.forecast.has(menu.pricing))
	menu.doubles.pressed.emit()
	var draft=menu._body()
	menu.stock_button.pressed.emit()
	shop=menu.stock_window
	if not await ready_for(func():return not shop.data.is_empty(),"stock on duty"):return
	shop.rows.steak.shortcuts[0].pressed.emit()
	for n in 5:shop.rows.medallion.plus.pressed.emit()
	shop.shipping.express.button.pressed.emit()
	assert(shop.due.text=="$77.50" and shop.fee.text=="$15.00")
	await shot("order")
	shop.whole_tab.pressed.emit()
	shop.whole_rows.steak.shortcuts[0].pressed.emit()
	shop.whole_rows.medallion.plus.pressed.emit()
	assert(shop.due.text=="$127.50" and shop.fee.text=="$15.00")
	await shot("whole")
	shop.ingredients_tab.pressed.emit()
	for id in shop.PANTRY:
		shop.packs[id].plus.pressed.emit()
		shop.trays[id].plus.pressed.emit()
	assert(shop.due.text=="$133.25" and shop.savings.text.contains("54 portions"))
	await shot("ingredients")
	shop.pay.pressed.emit()
	if not await ready_for(func():return shop.data.pending.size()==1,"express"):return
	assert(shop.whole_rows.steak.available.text=="1 uncut   ·   2 due")
	assert(shop.orders_detail.text.contains("Strip loin × 2") and shop.orders_detail.text.contains("Steak × 10"))
	assert(shop.orders_detail.text.contains("Packs") and shop.orders_detail.text.contains("Prepped"))
	assert(shop.orders_detail.text.count("Cheese × 1")==2)
	assert(shop.packs.tomato.rate.text.contains("1 due") and shop.trays.basil.rate.text.contains("1 due"))
	assert(shop.trays.tomato.available.text.contains("8 ready"))
	shop.ready_tab.pressed.emit()
	assert(shop.rows.steak.available.text=="25 in stock   ·   10 due")
	shop.rows.patty.plus.pressed.emit()
	shop.shipping.rush.button.pressed.emit()
	assert(shop.due.text=="$36.25")
	shop.pay.pressed.emit()
	if not await ready_for(func():return shop.data.pending.size()==2,"rush"):return
	assert(shop.orders_title.text=="Rush delivery")
	shop.following.pressed.emit()
	assert(shop.orders_title.text=="Express delivery")
	game.realtime.send_command("kitchen.portion",game.current_shift_id,{
		"protein":"patty","runId":"stock-patty-expiry","inputs":[[200,200,200],[400,400,400],[600,600,600],[800,800,800]]})
	if not await ready_for(func():return game.latest_snapshot.get("wholeStock",[]).any(
		func(lot):return lot.protein=="patty" and lot.units==1),"hand-cut patties"):return
	shop.refresh.pressed.emit()
	if not await ready_for(func():return not shop.loading,"refresh hand-cut expiry"):return
	assert(shop.rows.patty.freshness.text.contains("expire in 9d"))
	assert(shop.whole_rows.patty.freshness.text.contains("1 expires in 18d"))
	assert(shop.rows.steak.freshness.text.contains("25 expire in"))
	await shot("tracking")
	shop.whole_tab.pressed.emit()
	await shot("whole-tracking")
	shop.ingredients_tab.pressed.emit()
	await shot("ingredients-tracking")
	shop.back.pressed.emit()
	assert(menu._body()==draft and menu.card.visible)
	menu.save.pressed.emit()
	if not await ready_for(func():return not is_instance_valid(game.menu_window),"save targets"):return
	game.open_menu(house)
	if not await ready_for(func():return is_instance_valid(game.menu_window) and not game.menu_window.pending,"saved targets"):return
	assert(game.menu_window._body().dailySales[slot]==32)
	game.menu_window.cancel.pressed.emit()
	print("Kitchen stock verified")
	game.free()
	await create_timer(.4).timeout
	quit()

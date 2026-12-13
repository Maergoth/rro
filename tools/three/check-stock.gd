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
	assert(shop.immediate.visible and shop.pay.disabled)
	shop.rows.medallion.count.text="500"
	shop.rows.medallion.count.text_changed.emit("500")
	assert(shop.pay.disabled and shop.rows.patty.plus.disabled)
	shop.whole_tab.pressed.emit()
	assert(shop.whole_rows.patty.plus.disabled)
	shop.reset.pressed.emit()
	shop.whole_rows.patty.count.text="100"
	shop.whole_rows.patty.count.text_changed.emit("100")
	assert(not shop.pay.disabled and shop.rows.steak.plus.disabled and shop.whole_rows.steak.plus.disabled)
	assert(shop.due.text=="$500.00")
	shop.whole_rows.patty.count.text="101"
	shop.whole_rows.patty.count.text_changed.emit("101")
	assert(shop.pay.disabled and shop.note.text.contains("500"))
	shop.reset.pressed.emit()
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
	assert(shop.whole_rows.patty.count.text=="2" and shop.due.text=="$251.00" and shop.buying_whole)
	await shot("whole-first")
	shop.pay.pressed.emit()
	if not await ready_for(func():return not shop.busy and not shop.data.firstOrder,"instant delivery"):return
	assert(shop.data.stock.size()==15 and shop.data.pending.is_empty() and shop.data.treasuryCents==94900)
	assert(shop.data.wholeStock.size()==3 and shop.whole_rows.patty.available.text=="2 uncut")
	assert(shop.whole_rows.steak.count.text=="0" and shop.rows.steak.count.text=="0")
	shop.back.pressed.emit()
	if key=="stock":assert(game.career_view.controls.treasury.text.contains("$949.00"))
	game.join_shift(OS.get_environment("RRO_TEST_SHIFT"),"employee","chef")
	if not await ready_for(func():return is_instance_valid(game.current_task_panel),"clock in"):return
	game.open_menu(game.current_restaurant_id)
	if not await ready_for(func():return is_instance_valid(game.menu_window) and not game.menu_window.pending,"service menu"):return
	var menu=game.menu_window
	await shot("menu")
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
	shop.pay.pressed.emit()
	if not await ready_for(func():return shop.data.pending.size()==1,"express"):return
	assert(shop.whole_rows.steak.available.text=="1 uncut   ·   2 due")
	assert(shop.orders_detail.text.contains("Strip loin × 2") and shop.orders_detail.text.contains("Steak × 10"))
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
	await shot("tracking")
	shop.whole_tab.pressed.emit()
	await shot("whole-tracking")
	shop.back.pressed.emit()
	assert(menu._body()==draft and menu.card.visible)
	menu.cancel.pressed.emit()
	print("Kitchen stock verified")
	game.free()
	await create_timer(.4).timeout
	quit()

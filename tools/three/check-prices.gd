extends SceneTree
var menu_window
var current_floor
var api
var house:=OS.get_environment("RRO_MENU_ID")
var limit:int
func _initialize() -> void:
	run.call_deferred()

func show_status(message:String) -> void:print(message)

func until(test:Callable) -> bool:
	while Time.get_ticks_msec()<limit:
		if test.call():return true
		await process_frame
	push_error("Menu pricing timed out")
	quit(1)
	return false

func fetch() -> void:
	api.get_json("/v1/restaurants/"+house+"/menu",func(ok:bool,data:Dictionary,_code:int):
		if not ok:push_error(str(data));quit(1);return
		menu_window=load("res://scripts/menu_editor.gd").new()
		root.add_child(menu_window)
		menu_window.setup(self,house,data))

func ready() -> bool:
	return is_instance_valid(menu_window) and not menu_window.pending and menu_window.forecast.size()==3

func shot(name:String) -> void:
	for i in 4:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var dir:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(dir.path_join(name+".png"))!=OK:quit(1)

func click(b:Control) -> void:
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed=down
		event.position=b.get_global_rect().get_center()
		root.push_input(event,true)
		await process_frame

func run() -> void:
	limit=Time.get_ticks_msec()+18000
	api=load("res://scripts/api_client.gd").new()
	root.add_child(api)
	api.server_url=OS.get_environment("RRO_CAREER_URL")
	api.session_token=OS.get_environment("RRO_CAREER_TOKEN")
	fetch()
	if not await until(ready):return
	var e=menu_window
	assert(e.catalog.size()>=116)
	var original:Dictionary=e.forecast.standard
	assert(original.covers==24)
	await click(e.edit_button)
	var page=e.price_book
	assert(page.slots.size()==16)
	page.search.text="smash"
	page.search.text_changed.emit("smash")
	await process_frame
	assert(page.matches.size()==1)
	await click(page.matches.smash)
	assert(page.recipe.id=="smash" and page.art.texture)
	page.price.text="60.01"
	page.price.text_changed.emit("60.01")
	assert(page.accept.disabled)
	page.price.text="3.25"
	page.price.text_changed.emit("3.25")
	assert(not page.accept.disabled and page.cents==325)
	await shot("menu-prices")
	await click(page.accept)
	assert(e.prices.house==325 and e.variations.house=="smash")
	for pair in [["soda","coffee"],["potatoes","baked-potato"]]:
		await click(e.edit_button)
		page=e.price_book
		page.slots[pair[0]].pressed.emit()
		page.matches[pair[1]].pressed.emit()
		if pair[0]=="soda":
			page.price.text="2.39"
			page.price.text_changed.emit("2.39")
		else:assert(not page.price_box.visible)
		await click(page.accept)
	await click(e.plans.premium)
	await click(e.volume)
	assert(e.covers in [40,41])
	e.volume.value=80
	e.volume.value=52
	if not await until(ready):return
	var result: Dictionary=e.forecast.premium
	assert(result.covers==52 and result.laborCents>original.laborCents)
	assert(result.profitCents==result.revenueCents-result.laborCents-result.overheadCents-result.suppliesCents)
	assert(e.costs.profitCents.text==e.money(result.profitCents))
	await shot("menu-profit")
	await click(e.save)
	if not await until(func():return not is_instance_valid(menu_window)):return
	fetch()
	if not await until(ready):return
	assert(menu_window.charge("house")==325 and menu_window.item_for("soda").id=="coffee")
	await click(menu_window.edit_button)
	menu_window.price_book.matches.house.pressed.emit()
	menu_window.close()
	assert(menu_window.item_for("house").id=="smash")
	menu_window.close()
	await process_frame
	print("Price book verified. 52 covers, profit ",result.profitCents," cents.")
	quit()

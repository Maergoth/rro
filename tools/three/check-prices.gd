extends SceneTree
var menu_window
var current_floor
var api
var house:=OS.get_environment("RRO_MENU_ID")
var saved_menu:Dictionary
var limit:int

# Exercise the full training layout with the menu the editor just saved.
class TrainingPreview:
	extends "res://scripts/menu_training.gd"
	func refresh_menu() -> void:
		loaded(true,{"menu":catalog},200)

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
		saved_menu=data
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
	# New entrées live alongside compatible recipes in the original slots.
	e=menu_window
	await click(e.add_main)
	page=e.price_book
	assert(not page.matches.has("smash") and page.matches.has("salmon"))
	page.search.text="salmon"
	page.search.text_changed.emit("salmon")
	await process_frame
	await click(page.matches.salmon)
	page.price.text="6.35"
	page.price.text_changed.emit("6.35")
	await click(page.accept)
	assert(e.mains.has("salmon") and e.prices.salmon==635 and not e.variations.has("salmon"))
	assert(e.options.salmon.visible and not e.options.house.visible)
	await click(e.previous_mains)
	assert(e.options.house.visible and not e.options.salmon.visible)
	await click(e.next_mains)
	await click(e.add_main)
	page=e.price_book
	assert(not page.matches.has("salmon"))
	page.matches.trout.pressed.emit()
	await click(page.accept)
	await click(e.target_button)
	var field:LineEdit=e.target_book.fields.salmon
	field.text="47"
	field.text_changed.emit("47")
	await click(e.target_book.apply)
	if not await until(ready):return
	assert(e.daily_sales.salmon==47 and e.options.trout.visible and e.mains.size()==5)
	await shot("menu-entrees")
	await click(e.save)
	if not await until(func():return not is_instance_valid(menu_window)):return
	fetch()
	if not await until(ready):return
	e=menu_window
	assert(e.mains.has("trout") and e.mains.has("salmon") and e.charge("salmon")==635 and e.daily_sales.salmon==47)
	await click(e.edit_button)
	page=e.price_book
	page.slots.salmon.pressed.emit()
	assert(page.cents==635 and page.matches.has("salmon") and not page.matches.has("trout"))
	await click(page.accept)
	assert(e.options.salmon.visible)
	# Each add offers only distinct recipes, even across all six pages.
	for i in 13:
		await click(e.add_main)
		page=e.price_book
		assert(not page.matches.has("salmon") and not page.matches.has("smash"))
		await click(page.accept)
		assert(e.mains.size()==6+i)
	if not await until(ready):return
	assert(e.add_main.disabled and e.next_mains.disabled and e.main_page==5)
	assert(e.options.values().filter(func(card):return card.visible).size()==3)
	await click(e.save)
	if not await until(func():return not is_instance_valid(menu_window)):return
	fetch()
	if not await until(ready):return
	e=menu_window
	assert(e.options.size()==18 and e.mains.size()==18 and e.add_main.disabled)
	for i in 5:await click(e.next_mains)
	assert(e.next_mains.disabled and e.main_page==5)
	await click(e.target_button)
	for id in e.mains:assert(e.target_book.fields.has(id))
	menu_window.close()
	menu_window.close()
	await process_frame
	var hub=load("res://scripts/shift_hub.gd").new()
	hub.info=Label.new()
	hub.info.hide()
	hub.add_child(hub.info)
	hub.set_process(false)
	root.add_child(hub)
	var drill:=TrainingPreview.new()
	root.add_child(drill)
	drill.catalog=saved_menu
	drill.setup_menu(hub,house,"Training")
	assert(drill.main_cards.size()==18)
	for i in 5:await click(drill.following)
	assert(drill.main_page==5 and drill.following.disabled)
	await click(drill.main_cards.back())
	assert(drill.selection.menuId==saved_menu.choices.back().id)
	drill.menu()
	assert(drill.main_page==5 and drill.main_cards.back().visible)
	await shot("menu-training-full")
	drill.queue_free()
	hub.queue_free()
	await process_frame
	print("Price book verified. 52 covers, profit ",result.profitCents," cents.")
	quit()

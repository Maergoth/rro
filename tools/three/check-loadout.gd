extends SceneTree
var game
var store
var starter:=OS.get_environment("RRO_BAG_STARTER")=="1"

func _initialize() -> void:
	run.call_deferred()

func ready_for(condition: Callable) -> bool:
	var limit:=Time.get_ticks_msec()+8000
	while not condition.call() and Time.get_ticks_msec()<limit:await process_frame
	if condition.call():return true
	push_error("Loadout fixture timed out")
	quit(1)
	return false

func shot(key: String) -> void:
	await process_frame
	if DisplayServer.get_name()=="headless":return
	await create_timer(.45).timeout
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	var name:="career-loadout-"+("starter-" if starter else "")+key+".png"
	assert(root.get_texture().get_image().save_png(folder.path_join(name))==OK)

func buy(tab: String,key: String) -> void:
	if store.section!="gear":store.controls.shop.pressed.emit()
	store.controls[tab].pressed.emit()
	assert(store.buttons.has(key))
	store.buttons[key].pressed.emit()
	var item: Dictionary=store.active_item
	var cost:=int(store.profile.personalUpkeep.totalCents)
	assert(item.id==key and not store.equipped(item))
	assert(store.controls.buy.text.begins_with("Buy") and not store.controls.buy.disabled)
	store.controls.buy.pressed.emit()
	assert(store.section=="bag" and store.active_item.id==key and store.preview=="")
	assert(store.owned(item) and store.equipped(item)==starter)
	assert(store.controls.equip.text==("Unequip" if starter else "Equip"))
	assert(int(store.profile.personalUpkeep.totalCents)==cost+int(item.monthlyCents))
	assert(store.wallet.text.contains("Upkeep"))
	assert(store.edit.look==store.base)

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.title_screen.play.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.roster)):return
	game.roster.resume.pressed.emit()
	if starter:
		if not await ready_for(func():return is_instance_valid(game.current_editor) and is_instance_valid(game.current_editor.guide.loadout)):return
	else:
		if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("Shop")):return
		game.career_view.controls.Shop.pressed.emit()
	store=game.current_editor.guide.loadout
	assert(store.section=="gear" and store.department=="" and store.controls.has("auction")!=starter)
	assert(store.pending==starter)
	assert(store.buttons.has("server-click-pen") and store.buttons.has("manager-morale-candy-tin"))
	assert(not store.buttons.has("cook-fish-turner") and not store.controls.has("Pocket"))
	await shot("shop")
	for item in store.state.catalog:assert(store.Art.texture(item.id)!=null)
	for id in ["opal-cuff","timer"]:
		store.buttons[id].pressed.emit()
		if id=="opal-cuff":assert(store.bonus(store.active_item)=="+0.6 Charisma")
		var key: String="opal_cuff" if id=="opal-cuff" else "pocket_watch"
		assert(store.preview==id and store.edit.look[key] and not store.base.get(key,false))
		assert(store.edit.bodies[0].jewelry[key].visible)
		await shot(key)
	store.buttons["charm"].pressed.emit()
	assert(store.edit.bodies[0].active.has("bracelet"))
	assert(not store.edit.bodies[0].jewelry.opal_cuff.visible and not store.edit.bodies[0].jewelry.pocket_watch.visible)
	for id in ["earring-single","earring-pair"]:
		store.buttons[id].pressed.emit()
		var jewelry: Dictionary=store.edit.bodies[0].jewelry
		assert(jewelry.hoop.visible==(id=="earring-single"))
		assert(store.edit.bodies[0].active.has("earrings")==(id=="earring-pair"))
		if id=="earring-pair":assert(jewelry.garnets.visible)
		await shot(id)
	var duty: String=store.shop.role
	store.controls.roles.item_selected.emit(store.shop.stock.roleSlots.keys().find("server")+1)
	assert(store.buttons.has("server-click-pen") and not store.buttons.has("manager-morale-candy-tin"))
	assert(duty==store.shop.role)
	store.controls.stats.item_selected.emit(2)
	assert(store.buttons.has("server-click-pen") and not store.buttons.has("socks"))
	store.buttons["server-click-pen"].pressed.emit()
	assert(store.bonus(store.active_item)=="+0.3 Intellect" and store.shop.role==duty)
	await shot("filtered")
	store.controls.roles.item_selected.emit(0)
	store.controls.stats.item_selected.emit(5)
	assert(store.buttons.has("star-belt") and not store.buttons.has("earring-pair"))
	store.controls.Shirt.pressed.emit()
	assert(store.buttons.has("top-5") and store.buttons.has("top-11") and not store.buttons.has("top-2"))
	await shot("tailoring")
	store.controls.Grooming.pressed.emit()
	assert(store.buttons.is_empty() and not store.active_item)
	store.controls.Belt.pressed.emit()
	assert(store.buttons.size()==1)
	await shot("luck")
	store.controls.stats.item_selected.emit(0)
	buy("Belt","canvas-belt")
	await shot("purchased")
	if not starter:store.controls.equip.pressed.emit()
	buy("Belt","star-belt")
	if not starter:store.controls.equip.pressed.emit()
	assert("canvas-belt" not in store.state.equipped and "star-belt" in store.state.equipped)
	for pair in [["Shirt","top-2"],["Pants","legs-2"],["Shoes","shoes-1"],["Jewelry","earring-pair"],["Grooming","cologne"]]:
		buy(pair[0],pair[1])
		if not starter:store.controls.equip.pressed.emit()
		assert(store.equipped(store.active_item) and store.state.carried.is_empty())
	buy("Accessories","towel")
	if not starter:store.controls.equip.pressed.emit()
	store.place_bonus("towel",2,1)
	assert(store.state.carried.size()==1 and store.grid.occupying(Vector2i(2,1))=="towel")
	await shot("misc")
	store.buttons["earring-pair"].pressed.emit()
	var upkeep: int=store.profile.personalUpkeep.totalCents
	assert(store.controls.equip.text=="Unequip")
	store.controls.equip.pressed.emit()
	assert(store.state.carried.size()==1 and "earring-pair" not in store.state.equipped)
	assert(upkeep==store.profile.personalUpkeep.totalCents)
	buy("Shoes","economy-nonslip-shoes")
	if not starter:
		assert(store.base.shoes==1)
		store.controls.equip.pressed.emit()
	assert(store.base.shoes==0 and "economy-nonslip-shoes" in store.shop.equipment())
	assert(store.buttons.has("canvas-belt") and store.buttons.has("towel") and store.buttons.has("shoes-1"))
	await shot("inventory")
	store.wallet.pressed.emit()
	await shot("upkeep")
	store.toggle_ledger()
	store.controls.save_gear.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("solo" if starter else "Shop")):return
	print("Loadout verified from purchase through saved gear, replacement, Misc and upkeep")
	game.free()
	await create_timer(.4).timeout
	quit()

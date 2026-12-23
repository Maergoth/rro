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
	var free:=int(store.state.wardrobe.free)
	var worn: Dictionary=store.base.duplicate()
	store.controls.buy.pressed.emit()
	assert(store.section=="bag" and store.active_item.id==key and store.preview=="")
	assert(store.owned(item))
	if item.kind=="clothes":
		assert(not store.controls.has("equip") and not store.equipped(item))
		assert(store.base==worn and store.state.wardrobe.free==free-1 and store.state.wardrobe.used==7-free)
		store.send({"action":"equip","itemId":key})
		assert(store.notice.text.contains("wardrobe") and store.base==worn)
	else:
		assert(store.equipped(item)==starter)
		assert(store.controls.equip.text==("Unequip" if starter else "Equip"))
	assert(int(store.profile.personalUpkeep.totalCents)==cost+int(item.monthlyCents))
	assert(store.wallet.text.contains("Upkeep"))
	assert(store.edit.look==store.base)

func click(from: Vector2i,to: Vector2i,button:=MOUSE_BUTTON_LEFT) -> void:
	var board=store.grid
	var step: Vector2=board.size/Vector2(4,3)
	for press in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=button
		event.pressed=press
		event.position=(Vector2(from if press else to)+Vector2(.5,.5))*step
		board._gui_input(event)

func drag_tile(id: String,cell: Vector2i,accepted:=true) -> void:
	await process_frame
	await process_frame
	var view: Viewport=store.get_viewport()
	var from: Vector2=store.buttons[id].get_global_rect().get_center()
	var to: Vector2=store.grid.get_global_transform() * store.grid.bounds(Rect2i(cell,Vector2i.ONE)).get_center()
	var transform:=root.get_final_transform()
	# Native drag forwarding reads the cursor tracked by Godot Input. Feed the
	# engine virtual coordinates without warping the desktop pointer.
	from=transform*from
	to=transform*to
	var motion:=InputEventMouseMotion.new()
	motion.position=from
	motion.global_position=from
	Input.parse_input_event(motion)
	await process_frame
	var button:=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_LEFT
	button.button_mask=MOUSE_BUTTON_MASK_LEFT
	button.pressed=true
	button.position=from
	button.global_position=from
	Input.parse_input_event(button)
	await process_frame
	for i in 5:
		motion.button_mask=MOUSE_BUTTON_MASK_LEFT
		motion.position=from.lerp(to,(i+1)/5.)
		motion.relative=(to-from)/5.
		motion.global_position=motion.position
		Input.parse_input_event(motion)
		await process_frame
	assert(view.gui_get_drag_data()=={"carry_item":id})
	assert(view.gui_is_dragging())
	button.position=to
	button.pressed=false
	button.button_mask=0
	button.global_position=to
	Input.parse_input_event(button)
	await process_frame
	assert(view.gui_is_drag_successful()==accepted)
	assert(not view.gui_is_dragging())

func arrange_misc() -> void:
	store.buttons["earring-pair"].pressed.emit()
	click(Vector2i.ZERO,Vector2i.ZERO)
	assert(store.controls.empty_target.visible and store.controls.clear_target.visible)
	store.back()
	assert(store.misc_target==store.Grid.OUT)
	buy("Accessories","towel")
	if starter:store.controls.equip.pressed.emit()
	store.buttons["earring-pair"].pressed.emit()
	click(Vector2i(3,2),Vector2i(3,2))
	assert(store.buttons.towel.visible and not store.buttons["earring-pair"].visible)
	store.buttons.towel.pressed.emit()
	assert(store.state.carried.size()==1 and store.grid.occupying(Vector2i(2,1))=="towel")
	assert(store.grid.occupying(Vector2i(3,2))=="towel")
	var info: String=store.grid._get_tooltip(store.grid.size-Vector2.ONE)
	assert(info.contains("Service towel") and info.contains("2 × 2") and info.contains(store.catalog.towel.effect))
	# Preserve the grabbed corner and reject an out-of-range translation.
	click(Vector2i(3,2),Vector2i.ZERO)
	assert(store.notice.text.contains("fit") and store.grid.occupying(Vector2i(2,1))=="towel")
	click(Vector2i(3,2),Vector2i.ONE)
	assert(store.grid.occupying(Vector2i.ZERO)=="towel")
	click(Vector2i.ZERO,Vector2i.ZERO,MOUSE_BUTTON_RIGHT)
	assert(store.state.carried.is_empty())
	click(Vector2i(3,2),Vector2i(3,2))
	assert(store.grid.occupying(Vector2i(2,1))=="towel")
	buy("Accessories","timer")
	if starter:store.controls.equip.pressed.emit()
	buy("Accessories","lucky-coin")
	if starter:store.controls.equip.pressed.emit()
	var step: Vector2=store.grid.size/Vector2(4,3)
	assert(not store.grid._can_drop_data(step*2.5,{"carry_item":"timer"}))
	assert(not store.grid._can_drop_data(step*.5,{"carry_item":"earring-pair"}))
	await drag_tile("timer",Vector2i(3,2),false)
	assert("timer" not in store.state.equipped and store.grid.external_id=="")
	await drag_tile("timer",Vector2i.ZERO)
	assert(store.grid.occupying(Vector2i(1,0))=="timer")
	click(Vector2i(1,0),Vector2i(3,2))
	assert(store.grid.occupying(Vector2i(1,0))=="timer" and store.grid.occupying(Vector2i(3,2))=="towel")
	click(Vector2i(1,0),Vector2i(-1,0))
	assert("timer" not in store.state.equipped)
	store.buttons["lucky-coin"].pressed.emit()
	click(Vector2i.ZERO,Vector2i.ZERO)
	assert(store.grid.occupying(Vector2i.ZERO)=="lucky-coin")
	store.grid.enabled=false
	click(Vector2i.ZERO,Vector2i.ZERO,MOUSE_BUTTON_RIGHT)
	assert(store.grid.occupying(Vector2i.ZERO)=="lucky-coin")
	store.grid.enabled=true
	await process_frame
	assert(store.buttons.towel.get_parent().columns==5 and store.buttons.towel.size.x<=71)
	store.buttons.towel.mouse_entered.emit()
	assert(store.hover_id=="towel" and is_instance_valid(store.hover_card))
	store.buttons.towel.mouse_exited.emit()
	assert(not is_instance_valid(store.hover_card))

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.load_bootstrap()
	if not await ready_for(func():return is_instance_valid(game.career_view)):return
	if starter:game.show_inventory()
	else:game.open_work_shop()
	if not await ready_for(func():return is_instance_valid(game.current_editor) and is_instance_valid(game.current_editor.guide.loadout)):return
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
	for pair in [["Shirt","top-2"],["Pants","legs-2"],["Shoes","shoes-1"],["Shirt","top-3"],["Shirt","top-4"],["Pants","legs-1"]]:
		buy(pair[0],pair[1])
	assert(store.state.wardrobe.free==0)
	store.open_gear("Shirt")
	store.shop_pick("top-5")
	var cash: int=store.shop.wallet.cashCents
	assert(store.controls.buy.disabled and store.notice.text.begins_with("Wardrobe full"))
	store.send({"action":"buy","itemId":"top-5"})
	assert("top-5" not in store.state.owned and cash==store.shop.wallet.cashCents)
	for pair in [["Jewelry","earring-pair"],["Grooming","cologne"]]:
		buy(pair[0],pair[1])
		if not starter:store.controls.equip.pressed.emit()
		assert(store.equipped(store.active_item) and store.state.carried.is_empty())
	await arrange_misc()
	await shot("misc")
	store.buttons["earring-pair"].pressed.emit()
	var upkeep: int=store.profile.personalUpkeep.totalCents
	assert(store.controls.equip.text=="Unequip")
	store.controls.equip.pressed.emit()
	assert(store.state.carried.size()==2 and "earring-pair" not in store.state.equipped)
	assert(upkeep==store.profile.personalUpkeep.totalCents)
	buy("Shoes","economy-nonslip-shoes")
	if not starter:
		assert(store.base.shoes==0)
		store.controls.equip.pressed.emit()
	assert(store.base.shoes==0 and "economy-nonslip-shoes" in store.shop.equipment())
	assert(store.buttons.has("canvas-belt") and store.buttons.has("towel") and store.buttons.has("shoes-1"))
	await shot("inventory")
	store.wallet.pressed.emit()
	await shot("upkeep")
	store.toggle_ledger()
	store.controls.save_gear.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.career_view) and not game.bootstrap.character.styleShop.pending and game.bootstrap.character.styleShop.wardrobe.used==6):return
	print("Loadout verified through wardrobe capacity, uniform changes, + picker, native drag, saved gear and upkeep")
	game.free()
	await create_timer(.4).timeout
	quit()

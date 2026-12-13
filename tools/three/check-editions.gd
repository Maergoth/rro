extends SceneTree
var game

func _initialize() -> void:
	run.call_deferred()

func ready_for(condition: Callable,step: String) -> bool:
	var limit:=Time.get_ticks_msec()+7000
	while not condition.call() and Time.get_ticks_msec()<limit:await process_frame
	if condition.call():return true
	push_error("Timeout checking "+step)
	quit(1)
	return false

func shot(key: String) -> void:
	if DisplayServer.get_name()=="headless":return
	await create_timer(.4).timeout
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join("career-gear-"+key+".png"))!=OK:
		push_error("Could not save "+key)
		quit(1)

func home() -> bool:
	return is_instance_valid(game.career_view) and game.career_view.controls.has("Gear")

func editor() -> bool:
	return is_instance_valid(game.current_editor) and is_instance_valid(game.current_editor.guide.loadout)

func check_card(card: Panel,item: Dictionary,count: String,active: bool) -> void:
	assert(card.get_node("Progress").text==count)
	assert(card.get_node("Status").text==("Active" if active else "Inactive"))
	assert(card.get_node("General").text==item.edition.special)
	assert(card.get_node("Specialty").text==item.edition.specialty)
	if item.edition.required==2:
		assert(card.get_node("SetName").text==item.edition.setName)
		for i in 4:assert(card.get_node("Member%d"%i).text==item.edition.members[i].name)

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.title_screen.play.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.roster),"roster"):return
	game.roster.resume.pressed.emit()
	if not await ready_for(home,"home"):return
	game.career_view.controls.loot.pressed.emit()
	var loot=game.career_view.loot_card
	var item: Dictionary=loot.item
	check_card(loot.effects,item,"1 / 4 equipped",false)
	await shot("set-loot")
	loot.buy.pressed.emit()
	if not await ready_for(func():return loot.result=="buy","loot purchase"):return
	loot.buy.pressed.emit()
	if not await ready_for(editor,"loot gear"):return
	var store=game.current_editor.guide.loadout
	assert(store.shop.role=="cook" and store.selected_item==item.id and not store.controls.buy.visible)
	var first:=OS.get_environment("RRO_TEST_FIRST")
	assert(store.shop.owned(first)==2)
	store.controls.equip.pressed.emit()
	check_card(store.edition_panel,item,"2 / 4 equipped",true)
	assert(item.id in store.shop.equipment() and item.artId in store.shop.equipped_art())
	await shot("set")
	store.show_box(store.buttons[item.id],store.active_item)
	await shot("hover")
	store.hide_box()
	store.controls.right_duty.pressed.emit()
	assert(store.shop.role!="cook")
	check_card(store.edition_panel,item,"0 / 4 equipped",false)
	store.controls.equip.pressed.emit()
	store.shop_pick(first)
	store.controls.equip.pressed.emit()
	check_card(store.edition_panel,item,"2 / 4 equipped",true)
	await shot("cover")
	store.controls.left_duty.pressed.emit()
	assert(store.shop.role=="cook")
	var extra:=OS.get_environment("RRO_TEST_EXTRA").split(",")
	for id in extra:
		store.shop_pick(id)
		store.controls.equip.pressed.emit()
	check_card(store.edition_panel,item,"4 / 4 equipped",true)
	store.controls.back.pressed.emit()
	await shot("slots")
	for id in extra:
		store.shop_pick(id)
		store.controls.equip.pressed.emit()
	store.controls.save_gear.pressed.emit()
	if not await ready_for(home,"save set"):return
	game.career_view.controls["World shop"].pressed.emit()
	var feature=game.career_view.world_shop
	if not await ready_for(func():return not feature.fetching,"world shop"):return
	var legendary: Dictionary=feature.offer.item
	check_card(feature.effects,legendary,"Not equipped",false)
	await shot("legendary-world")
	feature.buy.pressed.emit()
	if not await ready_for(func():return feature.offer.purchased and not feature.busy,"world purchase"):return
	feature.buy.pressed.emit()
	if not await ready_for(editor,"world gear"):return
	store=game.current_editor.guide.loadout
	assert(store.selected_item==legendary.id and not store.controls.buy.visible)
	store.controls.equip.pressed.emit()
	check_card(store.edition_panel,legendary,"Equipped",true)
	await shot("legendary")
	store.shop_pick(first)
	check_card(store.edition_panel,item,"1 / 4 equipped",false)
	store.controls.save_gear.pressed.emit()
	if not await ready_for(home,"save legendary"):return
	print("Gear editions verified")
	game.free()
	await create_timer(.4).timeout
	quit()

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
	assert(store.shop.role=="cook" and store.selected_item==item.id and store.section=="bag" and not store.controls.has("buy"))
	var first:=OS.get_environment("RRO_TEST_FIRST")
	assert(store.shop.owned(first)==2)
	store.controls.equip.pressed.emit()
	check_card(store.edition_panel,item,"2 / 4 equipped",true)
	assert(item.id in store.shop.equipment() and item.id in store.shop.equipped_art())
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
	check_card(store.edition_panel,item,"3 / 4 equipped",true)
	assert(store.section=="bag")
	await shot("slots")
	for id in extra:
		store.shop_pick(id)
		store.controls.equip.pressed.emit()
	store.controls.save_gear.pressed.emit()
	if not await ready_for(home,"save set"):return
	assert(not game.career_view.controls.has("World shop"))
	game.career_view.controls.Shop.pressed.emit()
	if not await ready_for(editor,"shop"):return
	store=game.current_editor.guide.loadout
	var legendary_id:=OS.get_environment("RRO_TEST_LEGENDARY")
	assert(not store.buttons.has(legendary_id) and not store.buttons.has(first))
	store.controls.auction.pressed.emit()
	var feature=store.ledger
	if not await ready_for(func():return not feature.fetching and not feature.offer.is_empty(),"daily auction"):return
	var offer: Dictionary=feature.offer
	assert(offer.item.id==first and offer.item.rarity=="purple" and offer.ownedQuantity==2)
	assert(offer.priceCents==offer.item.priceCents*10 and offer.limit==10)
	var cash:=int(store.shop.wallet.cashCents)
	await shot("auction")
	for increase in [1,2]:
		var amount:=int(offer.priceCents)+int(increase)*100
		feature.entry.text=str(floori(amount/100.))
		feature.entry.text_changed.emit(feature.entry.text)
		await process_frame
		assert(not feature.buy.disabled)
		feature.buy.pressed.emit()
		if not await ready_for(func():return not feature.busy and feature.offer.bidCents==amount,"sealed bid"):return
		assert(feature.offer.bidders==1 and feature.offer.ownedQuantity==2)
		assert(feature.offer.cashCents==cash and store.shop.wallet.cashCents==cash)
	await shot("auction-bid")
	feature.close.pressed.emit()
	if not await ready_for(func():return not is_instance_valid(store.ledger),"auction exit"):return
	store.controls.inventory.pressed.emit()
	store.buttons[legendary_id].pressed.emit()
	assert(store.selected_item==legendary_id and not store.controls.has("buy"))
	check_card(store.edition_panel,store.active_item,"Not equipped",false)
	store.controls.equip.pressed.emit()
	check_card(store.edition_panel,store.active_item,"Equipped",true)
	await shot("legendary")
	store.shop_pick(first)
	check_card(store.edition_panel,item,"1 / 4 equipped",false)
	store.controls.save_gear.pressed.emit()
	if not await ready_for(home,"save legendary"):return
	print("Gear editions verified")
	game.free()
	await create_timer(.4).timeout
	quit()

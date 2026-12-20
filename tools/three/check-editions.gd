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
	var folder:=OS.get_environment("RRO_TEST_CAPTURES")
	if not folder:folder=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join("career-gear-"+key+".png"))!=OK:
		push_error("Could not save "+key)
		quit(1)

func home() -> bool:
	return is_instance_valid(game.career_view) and game.career_view.controls.has("auction")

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

func check_preview() -> void:
	var dashboard=game.career_view
	assert(dashboard.data.character.level==1 and dashboard.controls.auction.text.contains("Bid at Lv 2"))
	assert(dashboard.controls.prize_name.text==dashboard.data.worldShop.item.name)
	await shot("level-one")
	dashboard.controls.auction.pressed.emit()
	var auction=dashboard.auction_window
	if not await ready_for(func():return not auction.fetching and not auction.offer.is_empty(),"preview"):return
	assert(auction.offer.level==1 and auction.offer.levelRequired==2)
	assert(not is_instance_valid(auction.entry) and not is_instance_valid(auction.buy))
	assert(auction.info.text.contains("100 XP"))
	await shot("locked")
	auction.close.pressed.emit()
	assert(not is_instance_valid(dashboard.sheet))
	game.show_title()
	await process_frame
	game.title_screen.play.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.roster),"new draft"):return
	game.roster.create.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.current_editor),"appearance"):return
	var guide=game.current_editor.guide
	guide.go_to(guide.REVIEW)
	guide.name_field.text="Rae"
	guide.name_field.text_changed.emit("Rae")
	guide.forward()
	if not await ready_for(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.training_view),"training"):return
	var train=game.career_view.training_view
	train.role_buttons["host-busser"].pressed.emit()
	train.preset_buttons[0].pressed.emit()
	assert(train.next.disabled and train.strengths.is_empty() and train.stat_buttons.size()==5)
	for key in train.stat_buttons.keys():
		train.stat_buttons[key].mouse_entered.emit()
		assert(train.stat_name.text==train.attributes[key].label)
		assert(train.stat_change.text==train.attributes[key].description)
		train.stat_buttons[key].pressed.emit()
	assert(not train.next.disabled)
	train.stat_buttons.luck.mouse_entered.emit()
	await shot("stats")
	train.next.pressed.emit()
	assert(train.save.disabled and train.nodes.size()==4)
	train.nodes[train.suggested_skill].pressed.emit()
	assert(not train.save.disabled and train.choices==[train.suggested_skill])
	await shot("skills")
	train.save.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.car_picker),"first car"):return
	print("Level one preview and creator stats and skills verified")
	game.free()
	await create_timer(.4).timeout
	quit()

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.title_screen.play.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.roster),"roster"):return
	# Exercise the off-duty dashboard used on returning from the equipment
	# shop. The first login otherwise resumes the 3D home.
	game.entering_career=false
	game.roster.resume.pressed.emit()
	if not await ready_for(home,"home"):return
	if OS.get_environment("RRO_TEST_PREVIEW")=="1":
		await check_preview()
		return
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
	var dashboard=game.career_view
	# The auction features the first piece. Shift loot granted a different one.
	assert(dashboard.data.worldShop.item.id==first)
	assert(dashboard.controls.prize_name.text==dashboard.data.worldShop.item.name)
	assert(dashboard.data.character.level==2 and dashboard.controls.auction.text=="View & bid")
	await shot("level-two")
	dashboard.controls.auction.pressed.emit()
	var preview=dashboard.auction_window
	if not await ready_for(func():return not preview.fetching and not preview.offer.is_empty(),"dashboard auction"):return
	assert(preview.offer.item.id==first and preview.offer.limit==2 and preview.offer.level>=2)
	assert(is_instance_valid(preview.entry) and is_instance_valid(preview.buy))
	await shot("dashboard-bid")
	for lot in ["fixtures","glacier","solstice","royale"]:
		preview.lot_buttons[lot].pressed.emit()
		assert(preview.selected==lot and preview.offer.item.auctionOnly and preview.offer.item.rarity=="purple")
		assert(preview.offer.item.collection==("" if lot=="fixtures" else lot))
		var angle:float=preview.turntable.angle
		preview.turntable.turn(.3)
		assert(not is_equal_approx(angle,preview.turntable.angle) and preview.turntable.bounds.has_volume())
	var furniture_bid:=int(preview.offer.priceCents)+100
	preview.entry.text=str(floori(furniture_bid/100.))
	preview.entry.text_changed.emit(preview.entry.text)
	assert(not preview.buy.disabled)
	preview.buy.pressed.emit()
	if not await ready_for(func():return not preview.busy and preview.offer.bidCents==furniture_bid,"furniture bid"):return
	assert(preview.selected=="royale" and preview.offer.bidders==1)
	preview.lot_buttons[""].pressed.emit()
	assert(preview.offer.item.id==first and not preview.offer.bidCents)
	preview.close.pressed.emit()
	assert(not is_instance_valid(dashboard.sheet))
	game.open_work_shop()
	if not await ready_for(editor,"shop"):return
	store=game.current_editor.guide.loadout
	var legendary_id:=OS.get_environment("RRO_TEST_LEGENDARY")
	assert(not store.buttons.has(legendary_id) and not store.buttons.has(first))
	store.controls.auction.pressed.emit()
	var feature=store.ledger
	if not await ready_for(func():return not feature.fetching and not feature.offer.is_empty(),"world auction"):return
	var offer: Dictionary=feature.offer
	assert(offer.item.id==first and offer.item.rarity=="purple" and offer.ownedQuantity==2)
	assert(offer.priceCents==offer.item.priceCents*10 and offer.limit==2)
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

extends SceneTree
var game
var limit: int
func _initialize() -> void:
	run.call_deferred()

func ready_for(condition: Callable,step: String) -> bool:
	while not condition.call() and Time.get_ticks_msec()<limit:await process_frame
	if condition.call():return true
	push_error("Timeout in menu fixture at "+step)
	quit(1)
	return false

func shot(key: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join("career-"+key+".png"))!=OK:
		push_error("Could not save "+key)
		quit(1)

func click(button: Button,down: bool) -> void:
	var mouse:=InputEventMouseButton.new()
	mouse.position=button.get_global_rect().get_center()
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.pressed=down
	mouse.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(mouse,true)
	await process_frame

func run() -> void:
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	limit=Time.get_ticks_msec()+29000
	game.title_screen.play.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.roster),"roster"):return
	game.roster.resume.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("train_menu"),"new hire"):return
	var home=game.career_view
	await create_timer(.35).timeout
	await shot("menu-home")
	home.controls.train_menu.pressed.emit()
	var book=home.training_view
	if not await ready_for(func():return book.cards.size()==6,"all menu items"):return
	book.cards.special.pressed.emit()
	book.cards.berry.pressed.emit()
	await shot("menu-school")
	for key in book.STAGES:
		book.options[key].pressed.emit()
		if not await ready_for(func():return is_instance_valid(book.workspace),key):return
		var step: Dictionary=book.sample.challenge
		var view=book.workspace
		if step.recipe.id!="special" or step.recipe.drink!="Berry cooler":quit(1);return
		await shot("menu-"+key)
		if key in ["sear","pour"]:
			var now:=Time.get_ticks_msec()
			await click(view.buttons[0],true)
			while Time.get_ticks_msec()-now<int(step.target):await process_frame
			await click(view.buttons[0],false)
		else:
			for index in step.sequence if step.sequence else [step.target]:
				await click(view.buttons[int(index)],true)
				await click(view.buttons[int(index)],false)
		if not await ready_for(func():return book.again.visible,"feedback for "+key):return
		if not book.outcome.get("success"):push_error("Bad result for "+key+" "+str(book.outcome));quit(1);return
		print("Passed ",key)
		if key=="order":
			for i in [1,2]:
				book.advance.pressed.emit()
				if not await ready_for(func():return is_instance_valid(book.workspace),"next order step"):return
				if book.workspace.round_id!=i:quit(1);return
				await shot("menu-order-"+str(i))
				var button: Button=book.workspace.buttons[int(book.sample.challenge.target)]
				await click(button,true)
				await click(button,false)
				if not await ready_for(func():return book.again.visible,"order check"):return
				if not book.outcome.get("success"):quit(1);return
		book.back.pressed.emit()
		if not await ready_for(func():return is_instance_valid(book.options[key]) and book.options[key].is_visible_in_tree(),"return to menu"):return
	book.back.pressed.emit()
	home.controls.edit_menu.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.menu_window),"editor"):return
	var editor=game.menu_window
	for id in ["house","tasting","special"]:editor.options[id].pressed.emit()
	for id in ["orange","lime","berry"]:editor.bar[id].pressed.emit()
	if editor.mains!=["special"] or editor.drinks!=["berry"]:quit(1);return
	editor.doubles.pressed.emit()
	await shot("menu-editor")
	editor.save.pressed.emit()
	if not await ready_for(func():return not is_instance_valid(game.menu_window),"save"):return
	home.controls.train_menu.pressed.emit()
	if not await ready_for(func():return home.training_view.cards.size()==2,"restricted menu"):return
	await shot("menu-pair")
	for cue in ["paper","chop","sizzle","ceramic","pour","glass","complete"]:
		if not game.sound.last_fx.has(cue):
			push_error("Menu training missed the "+cue+" sound")
			quit(1)
			return
	print("Seven training sound triggers verified.")
	print("Six stations verified with a working server, edited menu and new hire.")
	if OS.get_environment("RRO_CHECK_GEAR")=="1":
		home.training_view.back.pressed.emit()
		if home.controls.Shop.disabled:quit(1);return
		home.controls.Shop.pressed.emit()
		var store=game.current_editor.guide.loadout
		if store.section!="gear":quit(1);return
		store.controls.save_gear.pressed.emit()
		if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("work"),"shop exit"):return
		game.career_view.controls.work.pressed.emit()
		await shot("shop-duty")
		game.career_view.team_room.shop_button.pressed.emit()
		store=game.current_editor.guide.loadout
		if store.section!="gear" or store.shop.role!="server":quit(1);return
		store.buttons["server-orbit-tray"].pressed.emit()
		if store.shop.owned("server-orbit-tray")!=2 or store.controls.buy.visible:quit(1);return
		store.controls.equip.pressed.emit()
		await shot("shop-spare")
		store.buttons["server-click-pen"].pressed.emit()
		store.controls.buy.pressed.emit()
		if not store.controls.buy.disabled:quit(1);return
		store.controls.equip.pressed.emit()
		store.controls.save_gear.pressed.emit()
		if not await ready_for(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.team_room),"resume duty"):return
		if game.career_view.team_room.role!="server":quit(1);return
		print("Off-clock shop verified from Home and Choose your duty.")
		game.career_view.team_room.close()
		game.career_view.controls["World shop"].pressed.emit()
		var feature=game.career_view.world_shop
		if not await ready_for(func():return not feature.fetching,"world shop"):return
		var daily: Dictionary=feature.offer
		if feature.buy.disabled or not feature.timer.text.begins_with("Resets in"):quit(1);return
		await shot("world-shop")
		var empty: Dictionary=daily.duplicate()
		empty.remaining=0
		feature.show_offer(empty)
		if not feature.buy.disabled or feature.buy.text!="Sold out":quit(1);return
		feature.show_offer(daily)
		feature.buy.pressed.emit()
		feature.buy.pressed.emit()
		if not await ready_for(func():return feature.offer.purchased and not feature.busy,"world purchase"):return
		if feature.offer.remaining!=daily.remaining-1 or feature.offer.ownedQuantity!=daily.ownedQuantity+1:quit(1);return
		await shot("world-receipt")
		feature.buy.pressed.emit()
		if not await ready_for(func():return is_instance_valid(game.current_editor),"world gear"):return
		store=game.current_editor.guide.loadout
		if store.shop.goods[store.gear_index].id!=daily.item.id or store.controls.buy.visible:quit(1);return
		print("World shop purchase verified, sold-out handling and one-click equipment access.")
	quit(0)

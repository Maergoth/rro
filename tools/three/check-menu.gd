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

func drag_round(view,step: Dictionary) -> void:
	var slicing: bool=step.kind=="prep"
	for i in range(0,step.sequence.size(),2 if slicing else 1):
		var end: Vector2=view.unpack_point(int(step.sequence[i+1 if slicing else i]))
		var start: Vector2=view.unpack_point(int(step.sequence[i])) if slicing else view.source_at(i)
		var event:=InputEventMouseButton.new()
		event.position=view.global_position+start
		event.button_index=MOUSE_BUTTON_LEFT
		event.button_mask=MOUSE_BUTTON_MASK_LEFT
		event.pressed=true
		root.push_input(event,true)
		await process_frame
		var motion:=InputEventMouseMotion.new()
		motion.position=view.global_position+start.lerp(end,.5)
		motion.button_mask=MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion,true)
		await process_frame
		event.position=view.global_position+end
		event.button_mask=0
		event.pressed=false
		root.push_input(event,true)
		await process_frame

func run() -> void:
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	limit=Time.get_ticks_msec()+41000
	game.title_screen.play.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.roster),"roster"):return
	game.roster.resume.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("work"),"new hire"):return
	var home=game.career_view
	await create_timer(.35).timeout
	await shot("menu-home")
	if home.controls.has("train_menu"):quit(1);return
	game.join_shift(OS.get_environment("RRO_TEST_SHIFT"),"employee","server")
	if not await ready_for(func():return is_instance_valid(game.current_task_panel),"on duty"):return
	game.open_staff(true)
	game.staff_hub.menu_button.pressed.emit()
	var book=game.staff_hub.drills
	if not await ready_for(func():return book.cards.size()==8,"all menu items"):return
	book.cards.house.pressed.emit()
	book.cards.soda.pressed.emit()
	book.options.pour.pressed.emit()
	if not await ready_for(func():return is_instance_valid(book.workspace),"plain soda"):return
	var soda=book.sample.challenge
	var tap: Button=book.workspace.buttons[int(soda.sequence[0])]
	await shot("menu-soda")
	var begin_soda:=Time.get_ticks_msec()
	await click(tap,true)
	while Time.get_ticks_msec()-begin_soda<int(soda.target):await process_frame
	await click(tap,false)
	if not await ready_for(func():return book.again.visible,"soda result"):return
	if not book.outcome.get("success") or book.advance.visible:push_error("Soda should take exactly one pour");quit(1);return
	book.back.pressed.emit()
	if not await ready_for(func():return is_instance_valid(book.cards.tasting) and book.cards.tasting.is_visible_in_tree(),"switch from soda"):return
	book.cards.tasting.pressed.emit()
	book.course_switch.pressed.emit()
	if not book.pairing.text.contains("Grilled tomato"):quit(1);return
	await shot("menu-second")
	book.options.prep.pressed.emit()
	if not await ready_for(func():return is_instance_valid(book.workspace),"second course"):return
	var recipe: Dictionary=book.sample.challenge.recipe
	if recipe.course!=2 or recipe.cut!="Grilled tomato" or recipe.includeDrink:quit(1);return
	await drag_round(book.workspace,book.sample.challenge)
	if not await ready_for(func():return book.again.visible,"second course result"):return
	if not book.outcome.get("success"):quit(1);return
	book.back.pressed.emit()
	if not await ready_for(func():return is_instance_valid(book.cards.special) and book.cards.special.is_visible_in_tree(),"switch course"):return
	book.cards.special.pressed.emit()
	if book.course_switch.visible or book.selection.course!=1:quit(1);return
	book.cards.berry.pressed.emit()
	await shot("menu-school")
	for key in book.STAGES:
		book.options[key].pressed.emit()
		if not await ready_for(func():return is_instance_valid(book.workspace),key):return
		var step: Dictionary=book.sample.challenge
		var view=book.workspace
		if step.recipe.id!="special" or step.recipe.drink!="Berry cooler":quit(1);return
		await shot("menu-"+key)
		if key in ["prep","tray","inspect"]:
			await drag_round(view,step)
		elif key in ["sear","pour"]:
			var bottle:=int(step.sequence[0]) if key=="pour" else 0
			var now:=Time.get_ticks_msec()
			await click(view.buttons[bottle],true)
			while Time.get_ticks_msec()-now<int(step.target):await process_frame
			await click(view.buttons[bottle],false)
		else:
			for index in step.sequence if step.sequence else [step.target]:
				await click(view.buttons[int(index)],true)
				await click(view.buttons[int(index)],false)
		if not await ready_for(func():return book.again.visible,"feedback for "+key):return
		if not book.outcome.get("success"):push_error("Bad result for "+key+" "+str(book.outcome));quit(1);return
		if key in ["pour","sear"] and not book.note.text.contains("% match"):quit(1);return
		print("Passed ",key)
		if key=="pour":
			for i in [1,2]:
				book.advance.pressed.emit()
				if not await ready_for(func():return is_instance_valid(book.workspace),"next bottle"):return
				var pour: Dictionary=book.sample.challenge
				if int(pour.recipe.phase)!=i or pour.recipe.ml!=240:quit(1);return
				var part: Button=book.workspace.buttons[int(pour.sequence[0])]
				var start:=Time.get_ticks_msec()
				await click(part,true)
				while Time.get_ticks_msec()-start<int(pour.target):await process_frame
				await click(part,false)
				if not await ready_for(func():return book.again.visible,"drink check"):return
				if not book.outcome.get("success"):push_error("Missed "+str(i));quit(1);return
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
	await process_frame
	game.staff_hub.close_hub()
	game.open_menu(game.current_restaurant_id)
	if not await ready_for(func():return is_instance_valid(game.menu_window),"editor"):return
	var editor=game.menu_window
	if not await ready_for(func():return editor.forecast.size()==3,"menu preview"):return
	await shot("menu-full")
	var original: int=editor.forecast.standard.reach
	for id in ["house","tasting"]:editor.options[id].pressed.emit()
	for id in ["orange","lime","soda","sunset"]:editor.bar[id].pressed.emit()
	if editor.mains!=["special"] or editor.drinks!=["berry"]:quit(1);return
	editor.doubles.pressed.emit()
	if not await ready_for(func():return not editor.pending and editor.forecast.size()==3,"re-priced menu"):return
	if editor.forecast.standard.reach>=original:push_error("Expected reduced reach after dropping basic meals");quit(1);return
	editor.plans.premium.pressed.emit()
	if editor.pricing!="premium":quit(1);return
	await shot("menu-editor")
	editor.save.pressed.emit()
	if not await ready_for(func():return not is_instance_valid(game.menu_window),"save"):return
	game.open_staff(true)
	game.staff_hub.menu_button.pressed.emit()
	if not await ready_for(func():return game.staff_hub.drills.cards.size()==2,"restricted menu"):return
	await shot("menu-pair")
	for cue in ["paper","chop","sizzle","ceramic","pour","glass","complete"]:
		if not game.sound.last_fx.has(cue):
			push_error("Menu training missed the "+cue+" sound")
			quit(1)
			return
	print("Seven training sound triggers verified.")
	print("Six stations verified with a working server, edited menu and new hire.")
	if OS.get_environment("RRO_CHECK_GEAR")=="1":
		game.staff_hub.drills.back.pressed.emit()
		await process_frame
		game.staff_hub.close_hub()
		game.request_leave_shift()
		if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("done"),"recap"):return
		game.career_view.controls.done.pressed.emit()
		if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("Shop"),"off duty"):return
		home=game.career_view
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

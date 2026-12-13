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

# Start and finish are separate clicks. A drag changes the technique without
# stopping the pan, even when the pointer leaves it between gestures.
func set_egg_timer(view) -> bool:
	var dial=game.egg_timer
	if not is_instance_valid(dial):push_error("Timer does not exist");quit(1);return false
	if not await ready_for(func():return dial.is_visible_in_tree(),"shared timer"):return false
	var before:=int(view._elapsed)
	var mouse:=InputEventMouseButton.new()
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.button_mask=MOUSE_BUTTON_MASK_LEFT
	mouse.pressed=true
	var origin: Vector2=dial.get_global_rect().get_center()
	mouse.position=origin
	root.push_input(mouse,true)
	await process_frame
	for distance in [409,20]:
		var motion:=InputEventMouseMotion.new()
		motion.position=origin-Vector2(0,distance)
		motion.button_mask=MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion,true)
		await process_frame
		if dial.seconds!=(3600 if distance==409 else 4):
			push_error("Timer did not wind to requested time "+str(dial.seconds))
			quit(1)
			return false
	await create_timer(1.15).timeout
	await shot("timer-wind")
	await create_timer(1.23).timeout
	mouse.position=origin-Vector2(0,20)
	mouse.pressed=false
	mouse.button_mask=0
	root.push_input(mouse,true)
	if not await ready_for(func():return dial.next_due>0,"starting egg timer"):return false
	if view._elapsed<=before or view._done:
		push_error("Winding the timer stopped cooking")
		quit(1)
		return false
	print("The shared egg timer winds up to an hour and down to four seconds while the grill runs.")
	return true

func grill_step(book,action: String) -> bool:
	var view=book.workspace
	var challenge: Dictionary=book.sample.challenge
	if challenge.recipe.action!=action or view.technique!=action:
		push_error("Unexpected heat step for "+action)
		quit(1)
		return false
	var button: Button=view.buttons[0]
	await click(button,true)
	await click(button,false)
	if not await ready_for(func():return view._down_at>=0 or view._done or not book.outcome.is_empty(),"starting "+action):return false
	if view._done or not book.outcome.is_empty() or view._down_at<0:
		push_error("Button release submitted the "+action+" drill")
		quit(1)
		return false
	var started:=int(view._down_at)
	var initial:=int(view._elapsed)
	var origin: Vector2=view.grill_rect(view.grill_focus).get_center()
	var points: Array[Vector2]=[origin,origin+Vector2(90,0)]
	if action=="baste":
		var edge:=Vector2((view.grill_rect(view.grill_focus).size.y-68.)*.405,0)
		points.assign([origin-edge,origin+edge,origin-edge,origin+edge])
	var local_to_canvas: Transform2D=view.get_global_transform_with_canvas()
	var mouse:=InputEventMouseButton.new()
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.button_mask=MOUSE_BUTTON_MASK_LEFT
	mouse.pressed=true
	mouse.position=local_to_canvas*points.front()
	root.push_input(mouse,true)
	await process_frame
	for i in range(1,points.size()):
		var motion:=InputEventMouseMotion.new()
		motion.button_mask=MOUSE_BUTTON_MASK_LEFT
		motion.position=local_to_canvas*points[i]
		motion.relative=motion.position-local_to_canvas*points[i-1]
		root.push_input(motion,true)
		await process_frame
	mouse.pressed=false
	mouse.button_mask=0
	mouse.position=local_to_canvas*points.back()
	root.push_input(mouse,true)
	await process_frame
	if not await ready_for(func():return view._elapsed>initial or view._done,"independent heating for "+action):return false
	if view._done or not book.outcome.is_empty() or view._down_at!=started or roundi(absf(view.turn_degrees))!=(3 if action=="baste" else 90):
		push_error("Technique or autonomous heat lost in "+action)
		quit(1)
		return false
	if action=="grill" and not await set_egg_timer(view):return false
	await shot("menu-"+action+"-active")
	if not await ready_for(func():return view._elapsed>=int(challenge.target) or view._done,"target heat for "+action):return false
	if view._done or not book.outcome.is_empty():
		push_error("Practice finished before the second click")
		quit(1)
		return false
	await click(button,true)
	await click(button,false)
	if not await ready_for(func():return book.again.visible,"server judgement for "+action):return false
	if not book.outcome.get("success") or book.outcome.get("modifier")!=8 or not book.note.text.contains("% match"):
		push_error("Server did not credit "+action+" technique: "+str(book.outcome))
		quit(1)
		return false
	return true

func select_practice_pan(book,slot: int) -> bool:
	var previous:=int(book.workspace.get_instance_id())
	var button: Button=book.workspace.buttons[3+slot]
	if button.disabled or not button.is_visible_in_tree():
		push_error("Missing practice burner "+str(slot+1))
		quit(1)
		return false
	await click(button,true)
	await click(button,false)
	return await ready_for(func():return is_instance_valid(book.workspace) and book.workspace.get_instance_id()!=previous and book.workspace._down_at>=0,"practice pan "+str(slot+1))

func simultaneous_pans(book) -> bool:
	if not await select_practice_pan(book,1):return false
	var began:=int(book.workspace._down_at)
	var heat:=int(book.workspace._elapsed)
	if book.workspace.buttons.size()>5 and book.workspace.buttons[5].is_visible_in_tree():
		if not await select_practice_pan(book,2):return false
		await create_timer(.25).timeout
		await shot("menu-shared-grill")
		if not await select_practice_pan(book,1):return false
	else:
		await create_timer(.25).timeout
	if book.workspace._done or book.workspace._down_at!=began or book.workspace._elapsed<=heat:
		push_error("Switching practice burners reset the original pan or paused its heat")
		quit(1)
		return false
	print("Practice pans keep cooking while switching burners.")
	return true

func run() -> void:
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	limit=Time.get_ticks_msec()+79000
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
	var prep=game.prep_strip
	if not is_instance_valid(prep) or not prep.declare.visible or game.latest_snapshot.tasks or game.latest_snapshot.parties:
		push_error("Expected staff prep before service")
		quit(1)
		return
	await shot("prep")
	prep.declare.pressed.emit()
	if not prep.confirm.visible or not prep.cancel.visible:quit(1);return
	await shot("prep-confirm")
	prep.cancel.pressed.emit()
	if not prep.declare.visible or game.latest_snapshot.shift.closedTraining:quit(1);return
	prep.declare.pressed.emit()
	prep.confirm.pressed.emit()
	if not await ready_for(func():return game.latest_snapshot.shift.closedTraining and prep.closed,"closed training"):return
	if prep.confirm.visible or prep.declare.visible or game.latest_snapshot.canDeclareTraining:quit(1);return
	game.open_staff(false)
	var supply=game.staff_hub
	if not await ready_for(func():return supply.stock.has("eggTimer") and not supply.busy,"shared timer stock"):return
	if not supply.stock.timerSource:
		await shot("timer-supply")
		supply.actions["buy-cook-four-channel-timer"].pressed.emit()
		if not await ready_for(func():return not supply.busy and supply.stock.timerSource!=null,"restaurant timer purchase"):return
	supply.close_hub()
	await process_frame
	if not await ready_for(func():return game.latest_snapshot.kitchen.timerSource!=null,"kitchen timer delivery"):return
	var quick=game.current_task_panel.action_box.get_children()
	if quick.size()!=2 or quick[1].text!="Practice":push_error("Missing crew shortcuts");quit(1);return
	quick[1].pressed.emit()
	if not is_instance_valid(game.staff_hub):push_error("Practice did not open");quit(1);return
	game.staff_hub.menu_button.pressed.emit()
	var book=game.staff_hub.drills
	if not await ready_for(func():return book.cards.size()==8,"all menu items"):return
	if game.latest_snapshot.trainingTables or game.staff_hub.training_table:
		push_error("Browsing should leave all tables available")
		quit(1)
		return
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
	if book.outcome.restedGranted!=1000 or game.staff_hub.rested_xp!=1000:
		push_error("Expected the first successful pour to fill rested XP")
		quit(1)
		return
	if not await ready_for(func():return game.current_task_panel.rested_xp==1000 and game.latest_snapshot.trainingTables.size()==1,"training table and XP meter"):return
	if game.current_task_panel.rested_meter.max_value!=1000:
		push_error("Rested XP meter must span one full character level")
		quit(1)
		return
	var held=game.latest_snapshot.trainingTables[0]
	if held.tableObjectId!=book.sample.tableObjectId or held.tableLabel!=game.staff_hub.training_table or held.characterId!=game.bootstrap.character.id:
		push_error("Wrong training table")
		quit(1)
		return
	for party in game.latest_snapshot.parties:
		if held.tableObjectId==party.get("tableObjectId") or held.tableLabel==party.get("tableLabel"):
			push_error("Guest occupied the training table")
			quit(1)
			return
	await shot("training-reward")
	game.staff_hub.hide()
	await shot("training-service")
	game.staff_hub.show()
	book.back.pressed.emit()
	if not await ready_for(func():return is_instance_valid(book.cards.tasting) and book.cards.tasting.is_visible_in_tree(),"switch from soda"):return
	book.cards.tasting.pressed.emit()
	if not book.pairing.text.contains("Grilled tomato") or book.options.sear.get_node("Count").text!="1 step":quit(1);return
	book.course_switch.pressed.emit()
	if not book.pairing.text.contains("Steak") or book.options.sear.get_node("Count").text!="3 steps":quit(1);return
	await shot("menu-second")
	book.options.prep.pressed.emit()
	if not await ready_for(func():return is_instance_valid(book.workspace),"second course"):return
	var recipe: Dictionary=book.sample.challenge.recipe
	if recipe.course!=2 or recipe.tomato or recipe.cut!="Steak" or recipe.includeDrink:quit(1);return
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
		elif key=="sear":
			if not await grill_step(book,"grill"):return
			if not book.advance.visible:push_error("Missing second heat step");quit(1);return
			book.advance.pressed.emit()
			if not await ready_for(func():return is_instance_valid(book.workspace) and book.workspace.technique=="baste" and not book.busy,"start butter basting"):return
			if not await grill_step(book,"baste"):return
			if book.advance.visible:push_error("Steak finished but another step is available");quit(1);return
		elif key=="pour":
			var bottle:=int(step.sequence[0])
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
		if key=="sear" and not await simultaneous_pans(book):return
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
	if game.latest_snapshot.trainingTables!=[held]:push_error("Station change moved a trainee");quit(1);return
	game.staff_hub.close_hub()
	if not await ready_for(func():return not is_instance_valid(game.staff_hub) and game.latest_snapshot.trainingTables.is_empty(),"return table to service"):return
	if game.latest_snapshot.tasks or game.latest_snapshot.parties:push_error("Service opened during training");quit(1);return
	await shot("training-only")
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
	for band in ["value","standard","premium"]:
		editor.plans[band].pressed.emit()
		await process_frame
		var copy: Label=editor.crowd.get_parent().get_node("Help")
		# The headless driver does not draw the label. Check the shaped
		# lines against its bounds there, and actual visibility in a window.
		var lines:=copy.get_line_count()
		var needed:=lines*copy.get_line_height()+maxi(0,lines-1)*copy.get_theme_constant("line_spacing")
		var clipped:=needed>copy.size.y if DisplayServer.get_name()=="headless" else copy.get_visible_line_count()<lines
		if editor.pricing!=band or not copy.text.contains(editor.PRICE_EFFECT[band]) or clipped:
			push_error("Price preview for %s selected %s and showed %d/%d lines in %s (needs %d px)"%[band,editor.pricing,copy.get_visible_line_count(),lines,copy.size,needed])
			quit(1)
			return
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
	if game.egg_timer.ringing=="":push_error("Kitchen timer never rang");quit(1);return
	print("Seven training sound triggers verified.")
	print("Six stations verified with a working server, edited menu and new hire.")
	if OS.get_environment("RRO_CHECK_GEAR")=="1":
		game.staff_hub.drills.back.pressed.emit()
		await process_frame
		game.staff_hub.close_hub()
		if not await ready_for(func():return not is_instance_valid(game.staff_hub),"leave preview"):return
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
	# Let the audio mixer release the active music and menu samples.
	for stream in game.sound.decks+game.sound.voices:stream.stop()
	await process_frame
	game.queue_free()
	await create_timer(.5).timeout
	quit(0)

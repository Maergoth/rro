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
	for i in 4:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join("career-"+key+".png"))!=OK:
		push_error("Could not save "+key)
		quit(1)

# Headless mode shapes text but does not draw labels. Check their full
# measured height there and actual visible line counts in a window.
func clipped(label: Label) -> bool:
	var lines:=label.get_line_count()
	if DisplayServer.get_name()!="headless":return label.get_visible_line_count()<lines
	return lines*label.get_line_height()+maxi(0,lines-1)*label.get_theme_constant("line_spacing")>label.size.y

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
	if step.has("balance"):
		assert(not view._done and not view.carry.disabled and view._level(view.drops)>=90)
		await click(view.carry,true)
		await click(view.carry,false)


func choose_sample(book) -> void:
	var drawer=book.cooking.pans[book.cooking.focus].drawer
	if not drawer.protein:return
	assert(not drawer.picked and book.workspace.buttons[0].disabled)
	await click(drawer.prepared[drawer.protein][0],true)
	await click(drawer.prepared[drawer.protein][0],false)
	assert(drawer.picked and not book.workspace.buttons[0].disabled)

func grill_step(book,action: String) -> bool:
	var view=book.workspace
	var challenge: Dictionary=book.sample.challenge
	if challenge.recipe.action!=action or view.technique!=action:
		push_error("Unexpected heat step for "+action)
		quit(1)
		return false
	var target_ms:=480000 if action=="grill" else 60000
	if roundi(challenge.target*book.sample.panScale)!=target_ms or int(challenge.recipe.stageSeconds)*1000!=target_ms or not book.note.text.contains("8:00") or not book.note.text.contains("1:00"):
		push_error("The steak drill must use the live grill and baste durations")
		quit(1)
		return false
	await choose_sample(book)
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
	if not await ready_for(func():return view.grill_rect(view.grill_focus).size.y>10.,"projected practice burner"):return false
	var origin: Vector2=view.grill_rect(view.grill_focus).get_center()
	var radius:float=view.grill_rect(view.grill_focus).size.x*.31
	var points: Array[Vector2]=[origin+Vector2(radius,0),origin+Vector2(0,radius)]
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
	if view._done or not book.outcome.is_empty() or view._down_at!=started or roundi(absf(view.turn_degrees))!=(3 if action=="baste" else 90 if view.crosshatch else 0):
		push_error("Technique or autonomous heat lost in %s (elapsed %d, turn %.1f, crosshatch %s, done %s)"%[action,view._elapsed,view.turn_degrees,view.crosshatch,view._done])
		quit(1)
		return false
	if view.flip_required:
		await click(view.flip_button,true)
		await click(view.flip_button,false)
		assert(view.flips==1)
	await shot("menu-"+action+"-active")
	var clock:=HTTPRequest.new()
	root.add_child(clock)
	var url:=OS.get_environment("RRO_TEST_CLOCK")+"/"+str(book.sample.example)
	assert(clock.request(url,[],HTTPClient.METHOD_POST)==OK)
	var reply: Array=await clock.request_completed
	assert(reply[1]==200)
	var ms:=int(reply[3].get_string_from_utf8())
	assert(ms==target_ms-2000)
	clock.queue_free()
	view.show_pan(book.sample.panScale,ms)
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
	assert(is_instance_valid(book.workspace) and book.workspace.is_visible_in_tree())
	if not await ready_for(func():return is_instance_valid(book.workspace) and book.workspace.get_instance_id()!=previous,"open practice pan "+str(slot+1)):return false
	if book.workspace._down_at<0 and not book.busy:
		await choose_sample(book)
		book.workspace.buttons[0].pressed.emit()
	return await ready_for(func():return book.workspace._down_at>=0,"practice pan "+str(slot+1))

func simultaneous_pans(book) -> bool:
	if not await select_practice_pan(book,1):return false
	var began:=int(book.workspace._down_at)
	var heat:=int(book.workspace._elapsed)
	if book.workspace.buttons.size()>5 and book.workspace.buttons[5].is_visible_in_tree():
		if not await select_practice_pan(book,2):return false
		await create_timer(.65).timeout
		await shot("menu-shared-grill")
		if not await select_practice_pan(book,1):return false
	else:
		await create_timer(.65).timeout
	if book.workspace._done or book.workspace._down_at!=began or book.workspace._elapsed<=heat:
		push_error("Switching practice burners reset the original pan or paused its heat")
		quit(1)
		return false
	print("Practice pans keep cooking while switching burners.")
	var moving=book.workspace
	var center: Vector2=moving.grill_rect(moving.grill_focus).get_center()
	var radius:float=moving.grill_rect(moving.grill_focus).size.x*.31
	var mouse:=InputEventMouseButton.new()
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.button_mask=MOUSE_BUTTON_MASK_LEFT
	mouse.pressed=true
	mouse.position=moving.get_global_transform_with_canvas()*(center+Vector2.LEFT*radius)
	root.push_input(mouse,true)
	await process_frame
	var motion:=InputEventMouseMotion.new()
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	motion.position=moving.get_global_transform_with_canvas()*(center+Vector2.UP*radius)
	motion.relative=motion.position-mouse.position
	root.push_input(motion,true)
	await process_frame
	mouse.pressed=false
	mouse.button_mask=0
	mouse.position=motion.position
	root.push_input(mouse,true)
	await process_frame
	assert(roundi(moving.turn_degrees)==(90 if moving.crosshatch else 0))
	var original: String=book.sample.example
	var cut: String=book.sample.challenge.recipe.id
	moving.buttons[0].pressed.emit()
	if not await ready_for(func():return not book.busy and book.again.visible,"early flip"):return false
	assert(not book.outcome.success)
	book.again.pressed.emit()
	assert(book.busy and moving.is_visible_in_tree())
	if not await ready_for(func():return not book.busy,"retry this burner"):return false
	assert(book.cooking.focus==1 and book.sample.example!=original and book.sample.challenge.recipe.id==cut)
	assert(not book.workspace._done and book.workspace._down_at==-1 and book.workspace.turn_degrees==0.)
	assert(not book.outcome and not book.again.visible and not book.advance.visible)
	assert(book.workspace.grill[0].has("result"))
	if book.workspace.grill.size()>2:assert(book.workspace.grill[2].owner=="Cooking")
	book.cooking.reset.pressed.emit()
	assert(book.busy and book.workspace.is_visible_in_tree())
	if not await ready_for(func():return not book.busy,"reset all practice burners"):return false
	assert(book.cooking.focus==0 and book.sample.challenge.recipe.id=="special" and book.workspace.technique=="grill")
	for pan in book.workspace.grill:
		assert(not pan.has("owner") and not pan.has("result") and not pan.has("heat"))
	assert(book.workspace._down_at==-1 and not book.workspace._elapsed and not book.workspace.turn_degrees)
	assert(not book.outcome and not book.again.visible and not book.advance.visible)
	print("Both rim gestures, retry burner and clean grill reset verified.")
	return true

func take_seat() -> bool:
	var hud=game.current_floor.floor_hud
	var seats:=func():return hud.events.filter(func(e):return e.get("sit",false) and hud._in_reach(e))
	if not await ready_for(func():return not seats.call().is_empty(),"reachable practice seat"):return false
	var table:String=seats.call()[0].objectId
	var walk=game.current_floor.motion
	var seq:int=walk.confirmed
	# Start the seat interaction before the socket has sent the last step.
	game.send_movement(Vector2.RIGHT)
	game.current_floor.last_sent_direction=Vector2.RIGHT
	hud._staff_seat(table)
	assert(hud.seat_request and hud.input_blocked())
	if not await ready_for(func():return game.can_train(game.latest_snapshot) and not hud.seat_request,"take training seat"):return false
	assert(hud.staff_table==table and walk.confirmed==seq+2 and walk.pending.is_empty())
	return true

func leave_seat() -> bool:
	game.staff_hub.close_hub()
	assert(game.can_train(game.latest_snapshot))
	var hud=game.current_floor.floor_hud
	hud._staff_seat()
	return await ready_for(func():return not hud.seat_request and not hud.staff_table and game.latest_snapshot.trainingTables.is_empty(),"return table to service")

func camera_walk() -> bool:
	if not await ready_for(func():return not game.floor_dialog_open(),"clear floor for camera"):return false
	var room=game.current_floor
	var walk=room.motion
	var start:int=walk.confirmed
	var yaw:float=room.look_yaw
	game.shift_phone()
	if not await ready_for(func():return game.directory_view and not game.directory_view.busy,"phone on duty"):return false
	var panel=game.directory_view
	panel.apps.open("camera")
	panel.apps.turn=Vector2(45,12)
	Input.action_press("move_left")
	await create_timer(.21).timeout
	panel.apps.open("games")
	Input.action_release("move_left")
	assert(room.look_yaw<yaw and room.last_sent_direction==Vector2.ZERO)
	if not await ready_for(func():return walk.confirmed>start and walk.pending.is_empty(),"camera movement acknowledged"):return false
	assert(room.visits_blocked)
	panel.close()
	await process_frame
	assert(not room.visits_blocked)
	print("Phone camera walk and stop acknowledged on the restaurant floor.")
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
	if not await ready_for(func():return supply.stock.has("stock") and not supply.busy,"closet stock"):return
	assert(not supply.stock.has("eggTimer"))
	supply.close_hub()
	await process_frame
	if not await take_seat():return
	var quick=game.current_task_panel.action_box.get_children()
	if quick.size()!=2 or quick[1].text!="Practice":push_error("Missing crew shortcuts");quit(1);return
	quick[1].pressed.emit()
	if not is_instance_valid(game.staff_hub):push_error("Practice did not open");quit(1);return
	game.staff_hub.menu_button.pressed.emit()
	var book=game.staff_hub.drills
	if not await ready_for(func():return book.cards.size()==8,"all menu items"):return
	if game.latest_snapshot.trainingTables.size()!=1 or not game.staff_hub.training_table:
		push_error("Browsing should keep just the chosen table")
		quit(1)
		return
	book.cards.house.pressed.emit()
	book.cards.soda.pressed.emit()
	book.options.pour.pressed.emit()
	if not await ready_for(func():return is_instance_valid(book.workspace),"plain soda"):return
	var soda=book.sample.challenge
	var tap: Button=book.workspace.buttons[int(soda.sequence[0])]
	await shot("menu-soda")
	await click(tap,true)
	assert(book.workspace._press_at>=0)
	book.drink._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await process_frame
	await process_frame
	tap=book.workspace.buttons[int(soda.sequence[0])]
	await click(tap,false)
	assert(book.workspace._press_at<0 and book.drink.keep.disabled and not book.drink.pours and not book.busy)
	assert("interrupted" in book.note.text)
	var begin_soda:=Time.get_ticks_msec()
	await click(tap,true)
	while Time.get_ticks_msec()-begin_soda<int(soda.target):await process_frame
	await click(tap,false)
	book.drink._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(not book.drink.keep.disabled and not book.outcome and not book.busy)
	var keep:=InputEventKey.new()
	keep.keycode=KEY_E
	keep.pressed=true
	root.push_input(keep,true)
	keep.pressed=false
	root.push_input(keep,true)
	if not await ready_for(func():return book.again.visible,"soda result"):return
	if not book.outcome.get("success") or book.advance.visible:push_error("Soda should take exactly one pour");quit(1);return
	if book.outcome.restedGranted!=1000 or game.staff_hub.rested_xp!=1000:
		push_error("Expected the first successful pour to fill rested XP")
		quit(1)
		return
	if not await ready_for(func():return game.current_task_panel.rested_xp==1000 and game.latest_snapshot.trainingTables.size()==1,"training table and rested XP"):return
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
	if not book.tip.text.contains("Grill 4:00"):quit(1);return
	await shot("menu-starter")
	# A short pour retries the same drink on the starter. The second
	# course never offers another glass for the same table.
	book.options.pour.pressed.emit()
	if not await ready_for(func():return is_instance_valid(book.drink) and book.workspace.buttons[0].is_visible_in_tree(),"paired soda"):return
	tap=book.workspace.buttons[0]
	await click(tap,true)
	await click(tap,false)
	book.drink.keep.pressed.emit()
	if not await ready_for(func():return book.again.visible,"short pour"):return
	assert(not book.outcome.success and not book.outcome.restedGranted and book.again.text=="Retry drink")
	var attempted:String=book.sample.example
	book.again.pressed.emit()
	if not await ready_for(func():return is_instance_valid(book.drink) and not book.busy,"retry soda"):return
	assert(book.sample.example!=attempted and not book.drink.pours and not book.outcome)
	book.back.pressed.emit()
	if not await ready_for(func():return is_instance_valid(book.course_switch) and book.course_switch.is_visible_in_tree(),"return to starter"):return
	assert(book.selection.drinkId=="soda" and book.selection.menuId=="tasting" and book.selection.course==1)
	assert(not book.options.pour.disabled and not book.selection.has("phase"))
	book.course_switch.pressed.emit()
	assert(book.options.pour.disabled)
	if not book.pairing.text.contains("Steak") or book.options.sear.get_node("Count").text!="3 steps":quit(1);return
	if not book.tip.text.contains("Grill 7:00") or not book.tip.text.contains("Finish onions 1:30"):quit(1);return
	await shot("menu-second")
	if clipped(book.tip):
		push_error("Course two clips its heating references (%d lines of %dpx in %s)"%[book.tip.get_line_count(),book.tip.get_line_height(),book.tip.size])
		quit(1)
		return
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
			assert(book.drink.steps.size()==3 and book.drink.keep.disabled)
			var wrong:Button=view.buttons[(int(step.sequence[0])+1)%3]
			await click(wrong,true)
			await click(wrong,false)
			assert("Wrong tap" in book.drink.readings[0].text and not book.outcome)
			book.drink.redo.pressed.emit()
			assert(not book.drink.pours and not book.workspace._base_ml)
			for pour in book.drink.steps:
				var part:Button=book.workspace.buttons[int(pour.sequence[0])]
				if not await ready_for(func():return part.is_visible_in_tree(),"next tap"):return
				assert(book.workspace._pour_part==int(pour.recipe.phase) and pour.recipe.ml==240)
				await click(part,true)
				var start:=Time.get_ticks_msec()
				while Time.get_ticks_msec()-start<int(pour.target):await process_frame
				await click(part,false)
				assert(not book.outcome and not book.busy and not book.advance.visible)
			assert(not book.drink.keep.disabled and book.drink.pours.size()==3)
			await click(book.drink.keep,true)
			await click(book.drink.keep,false)
		else:
			for index in step.sequence if step.sequence else [step.target]:
				await click(view.buttons[int(index)],true)
				await click(view.buttons[int(index)],false)
		if not await ready_for(func():return book.again.visible,"feedback for "+key):return
		if not book.outcome.get("success"):push_error("Bad result for "+key+" "+str(book.outcome));quit(1);return
		if key in ["pour","sear"] and not book.note.text.contains("% match"):quit(1);return
		print("Passed ",key)
		if key=="sear" and not await simultaneous_pans(book):return
		if key=="pour":assert(not book.advance.visible and book.drink.submitted)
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
	game.staff_hub.practice_role("cook")
	var station=game.staff_hub.drills
	if not await ready_for(func():return station.options.has("sear"),"cook station"):return
	station.options.sear.pressed.emit()
	if not await ready_for(func():return is_instance_valid(station.workspace),"role grill"):return
	var dish: String=station.sample.challenge.recipe.id
	await choose_sample(station)
	station.workspace.buttons[0].pressed.emit()
	if not await ready_for(func():return station.workspace._down_at>=0,"role heat"):return
	station.workspace.buttons[0].pressed.emit()
	if not await ready_for(func():return station.again.visible,"role feedback"):return
	station.again.pressed.emit()
	if not await ready_for(func():return not station.busy,"role retry"):return
	assert(station.sample.challenge.recipe.id==dish and station.sample.phaseCount==1)
	assert(station.workspace._down_at==-1 and not station.outcome)
	station.back.pressed.emit()
	if not await ready_for(func():return not station.busy and station.kind=="","return to role"):return
	assert(station.selection.is_empty())
	station.back.pressed.emit()
	await process_frame
	if game.latest_snapshot.trainingTables!=[held]:push_error("Station change moved a trainee");quit(1);return
	if not await leave_seat():return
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
	for id in ["fries","potatoes","vegetables"]:editor.side_cards[id].pressed.emit()
	if editor.sides!=["salad"]:quit(1);return
	if editor.mains!=["special"] or editor.drinks!=["berry"]:quit(1);return
	editor.doubles.pressed.emit()
	if not await ready_for(func():return not editor.pending and editor.forecast.size()==3,"re-priced menu"):return
	if editor.forecast.standard.reach>=original:push_error("Expected reduced reach after dropping basic meals");quit(1);return
	for band in ["value","standard","premium"]:
		editor.plans[band].pressed.emit()
		await process_frame
		var copy: Label=editor.crowd.get_parent().get_node("Help")
		if editor.pricing!=band or not copy.text.contains(editor.PRICE_EFFECT[band]) or clipped(copy):
			push_error("Price preview for %s selected %s and showed %d/%d lines in %s"%[band,editor.pricing,copy.get_visible_line_count(),copy.get_line_count(),copy.size])
			quit(1)
			return
	await shot("menu-editor")
	editor.save.pressed.emit()
	if not await ready_for(func():return not is_instance_valid(game.menu_window),"save"):return
	if not await take_seat():return
	game.open_staff(true)
	game.staff_hub.menu_button.pressed.emit()
	if not await ready_for(func():return game.staff_hub.drills.cards.size()==2,"restricted menu"):return
	if game.staff_hub.drills.side_cards.keys()!=["salad"]:quit(1);return
	await shot("menu-pair")
	for cue in ["paper","chop","sizzle","ceramic","pour","glass","complete"]:
		if not game.sound.last_fx.has(cue):
			push_error("Menu training missed the "+cue+" sound")
			quit(1)
			return
	print("Seven training sound triggers verified.")
	print("Six stations verified with a working server, edited menu and new hire.")
	game.staff_hub.drills.back.pressed.emit()
	await process_frame
	if not await leave_seat():return
	if not await camera_walk():return
	if OS.get_environment("RRO_CHECK_GEAR")=="1":
		if not await ready_for(func():return not is_instance_valid(game.staff_hub),"leave preview"):return
		game.request_leave_shift()
		if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("done"),"recap"):return
		game.career_view.controls.done.pressed.emit()
		if game.travel:
			if not await ready_for(func():return game.travel.street and not game.travel.street.frozen,"outside work"):return
			game.travel.cancel()
		if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("Shop"),"off duty"):return
		home=game.career_view
		if home.controls.Shop.disabled:quit(1);return
		home.controls.Shop.pressed.emit()
		var store=game.current_editor.guide.loadout
		if store.section!="gear":quit(1);return
		store.controls.save_gear.pressed.emit()
		if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("work"),"shop exit"):return
		game.career_view.controls.work.pressed.emit()
		if not await ready_for(func():return is_instance_valid(game.travel.street),"work commute"):return
		await preload("board-trip.gd").drive(game.travel)
		if not await ready_for(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.team_room),"arrive at work"):return
		await shot("shop-duty")
		assert(game.career_view.team_room.find_children("*","Button").all(func(b):return b.text!="Shop"))
		game.show_home()
		game.career_view.controls.Shop.pressed.emit()
		store=game.current_editor.guide.loadout
		if store.section!="gear" or store.shop.role!="server":quit(1);return
		if store.buttons.has("server-orbit-tray"):quit(1);return
		store.controls.inventory.pressed.emit()
		store.buttons["server-orbit-tray"].pressed.emit()
		if store.shop.owned("server-orbit-tray")!=2 or store.controls.has("buy"):quit(1);return
		store.controls.equip.pressed.emit()
		await shot("shop-spare")
		store.controls.shop.pressed.emit()
		store.controls.Accessories.pressed.emit()
		store.buttons["server-click-pen"].pressed.emit()
		store.controls.buy.pressed.emit()
		if store.section!="bag" or store.controls.has("buy") or "server-click-pen" in store.shop.equipment():quit(1);return
		store.controls.equip.pressed.emit()
		store.controls.save_gear.pressed.emit()
		if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("work"),"resume home"):return
		print("Off-clock shop verified from Home and absent at clock-in.")
		game.show_home()
		if game.career_view.controls.has("World shop"):quit(1);return
		game.career_view.controls.Shop.pressed.emit()
		store=game.current_editor.guide.loadout
		store.controls.auction.pressed.emit()
		var feature=store.ledger
		if not await ready_for(func():return not feature.fetching and not feature.offer.is_empty(),"world auction"):return
		var daily: Dictionary=feature.offer
		if daily.item.rarity!="purple" or daily.priceCents!=daily.item.priceCents*10 or daily.bidCents:quit(1);return
		await shot("daily-auction")
		var reserve:=floori(daily.priceCents/100.)
		for amount in [reserve-1,floori(daily.cashCents/100.)+1,reserve]:
			feature.entry.text=str(amount)
			feature.entry.text_changed.emit(feature.entry.text)
			await process_frame
			if feature.buy.disabled!=(amount!=reserve):push_error("Incorrect bid limits");quit(1);return
		feature.buy.pressed.emit()
		feature.buy.pressed.emit()
		if not await ready_for(func():return feature.offer.bidCents==daily.priceCents and not feature.busy,"bid receipt"):return
		if feature.offer.ownedQuantity!=daily.ownedQuantity or feature.offer.cashCents!=daily.cashCents:quit(1);return
		await shot("daily-bid")
		feature.close.pressed.emit()
		if not await ready_for(func():return not is_instance_valid(store.ledger),"auction exit"):return
		store.controls.auction.pressed.emit()
		feature=store.ledger
		if not await ready_for(func():return not feature.fetching and not feature.offer.is_empty(),"auction reload"):return
		if feature.offer.bidCents!=daily.priceCents or feature.offer.bidders!=1:quit(1);return
		print("World auction bid verified, no funds or items transferred yet.")
	# Let the audio mixer release the active music and menu samples.
	for stream in game.sound.decks+game.sound.voices:stream.stop()
	await process_frame
	game.queue_free()
	await create_timer(.5).timeout
	quit(0)

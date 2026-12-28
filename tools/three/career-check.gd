extends SceneTree
const STARTING_CASH:=500_000
var game
var deadline: int
func _initialize() -> void:
	var feedback=preload("res://scripts/player_feedback.gd")
	var legacy:="Character name must be at least two characters."
	for path in ["/v1/auth/signup","/v1/auth/login"]:
		assert(feedback.account_message(path,400,legacy).contains("update and restart"))
		assert(feedback.account_message(path,426,"").contains("update and restart"))
		assert(feedback.account_message(path,401,"Incorrect password")=="Incorrect password")
	assert(feedback.account_message("/v1/character/checkout",400,legacy)==legacy)
	run.call_deferred()
func check(condition: Callable,step: String) -> bool:
	var until:=mini(deadline,Time.get_ticks_msec()+20000)
	while not condition.call() and Time.get_ticks_msec()<until:await process_frame
	if condition.call():return true
	push_error("Timeout at "+step)
	quit(1)
	return false

func from_home(step:String) -> bool:
	if not await check(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.housing_window) and is_instance_valid(game.career_view.housing_window.builder),step):return false
	var room=game.career_view.housing_window.builder
	if game.bootstrap.housing.tenure!="family" or room.can_move:
		push_error("Expected a read-only family home")
		quit(1)
		return false
	room.unlock()
	room.back()
	return await check(func():return is_instance_valid(game.career_view) and not is_instance_valid(game.career_view.housing_window) and game.career_view.controls.has("Skills"),step+" menu")

func shot(title: String) -> void:
	print("Scene ",title)
	await create_timer(.45).timeout
	if not "--render" in OS.get_cmdline_user_args():return
	await RenderingServer.frame_post_draw
	var path:=ProjectSettings.globalize_path("res://").path_join("../../run/models/"+title+".png")
	if root.get_texture().get_image().save_png(path)!=OK:push_error("Screenshot failed")

func mouse(button: Button,down: bool) -> void:
	var click:=InputEventMouseButton.new()
	click.position=button.get_global_rect().get_center()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=down
	click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(click,true)
	await process_frame

func wipe_surface(view,step: Dictionary) -> bool:
	if view.stain_data:
		await shot("activity-"+str(step.kind))
		var held:=InputEventMouseButton.new()
		held.button_index=MOUSE_BUTTON_RIGHT
		held.pressed=true
		held.button_mask=MOUSE_BUTTON_MASK_RIGHT
		held.position=view.global_position+view.ORIGIN+Vector2.ONE
		root.push_input(held,true)
		if not view.scour:return false
		for sweep in 5:
			if not view.remaining:break
			for y in range(22,440,30):
				for x in [2,458]:
					var stroke:=InputEventMouseMotion.new()
					stroke.position=view.global_position+view.ORIGIN+Vector2(x,y)
					stroke.relative=stroke.position-held.position
					stroke.button_mask=MOUSE_BUTTON_MASK_RIGHT
					root.push_input(stroke,true)
					held.position=stroke.position
		held.pressed=false
		held.button_mask=0
		root.push_input(held,true)
		return not is_instance_valid(view) or view._done
	if step.timeLimitMs or step.tolerance or step.scrubRadius<32:return false
	var positions: Array=step.sequence.duplicate()
	positions.reverse()
	var button:=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_LEFT
	button.pressed=true
	button.button_mask=MOUSE_BUTTON_MASK_LEFT
	button.position=view.global_position+view.ORIGIN+view.unpack_dot(int(positions[0]))
	root.push_input(button,true)
	await process_frame
	if view.remaining.is_empty() or view.remaining.size()>=positions.size():return false
	await shot("activity-"+str(step.kind))
	var last:=button.position
	for code in positions:
		if view._done:break
		if view.unpack_dot(int(code)) not in view.remaining:continue
		var motion:=InputEventMouseMotion.new()
		motion.position=view.global_position+view.ORIGIN+view.unpack_dot(int(code))
		motion.button_mask=MOUSE_BUTTON_MASK_LEFT
		motion.relative=motion.position-last
		last=motion.position
		root.push_input(motion,true)
		await process_frame
	button.pressed=false
	button.button_mask=0
	button.position=last
	root.push_input(button,true)
	return view._done and view._inputs.size()<positions.size()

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
		view.carry.pressed.emit()
		await process_frame

func move_item(view,from:Vector2,to:Vector2,arc:=false) -> void:
	var origin:Vector2=view.global_position
	var event:=InputEventMouseButton.new()
	event.position=origin+from
	event.button_index=MOUSE_BUTTON_LEFT
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	event.pressed=true
	root.push_input(event,true)
	await process_frame
	for i in range(1,6):
		var motion:=InputEventMouseMotion.new()
		var f:=i/5.
		var mid:=from.lerp(to,f)
		if arc:mid=view.SOCKET+(from-view.SOCKET).slerp(to-view.SOCKET,f)
		motion.position=origin+mid
		motion.button_mask=MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion,true)
		await process_frame
	event.position=origin+to
	event.button_mask=0
	event.pressed=false
	root.push_input(event,true)
	await process_frame

func load_station(view,step:Dictionary) -> bool:
	if step.kind=="maintenance":
		var source:=Vector2(656,82+148*int(step.target))
		await move_item(view,source,source)
		if view._done or view.installed>=0:return false
		await move_item(view,source,view.SOCKET)
		if view._done or view.installed!=int(step.target):return false
		await shot("activity-maintenance")
		var handle:Vector2=view.SOCKET+Vector2.from_angle(view.angle)*83
		await move_item(view,handle,view.SOCKET+Vector2.UP*83,true)
		return true
	if step.sequence.size()!=3:return false
	await move_item(view,view.sorting.source(0),view.sorting.source(0))
	if view._done or view.sorting.drops.count(-1)!=3:return false
	for i in [2,0,1]:
		var slot:=int(step.sequence[i])
		await move_item(view,view.sorting.source(i),view.sorting.slots[slot].get_center())
		if i!=1 and (view._done or view.sorting.drops[i]!=slot):return false
		if i==2:await shot("activity-"+str(step.kind))
	return true

func bar_pointer(view,point:Vector2,button:=0,down:=false)->void:
	var event:InputEventMouse=InputEventMouseButton.new() if button else InputEventMouseMotion.new()
	event.position=view.stage.get_global_transform_with_canvas()*point
	if button:
		event.button_index=button
		event.pressed=down
	view._input(event)

func service_station(view,step:Dictionary,kind:String) -> void:
	match kind:
		"greet":
			for index in step.sequence:
				var line:Button=view.conversation.choices[int(index)]
				await mouse(line,true)
				await mouse(line,false)
		"order":
			var pad=view.conversation
			pad.table_number.text=step.conversation.table.trim_prefix("T")
			pad.table_number.text_changed.emit(pad.table_number.text)
			pad.tabs.entrees.pressed.emit()
			var id:String=step.conversation.ids[int(step.target)]
			for button in pad.choices:
				if pad.menu[button.get_meta("item")].id==id:button.pressed.emit()
			var detail:=int(step.sequence[1])
			if detail>=0:
				var label:String=step.conversation.modifiers[detail]
				for button in pad.modifiers:
					if button.tooltip_text==label:button.pressed.emit()
			pad.tabs.sides.pressed.emit()
			pad.choices[int(step.sequence[3])].pressed.emit()
			for button in pad.modifiers:
				if button.get_meta("modifier")==int(step.sequence[4]):button.pressed.emit()
			await process_frame
			assert(not pad.send.disabled)
			await mouse(pad.send,true)
			await mouse(pad.send,false)
		"checkback":
			for i in step.sequence.size():
				await move_item(view,view.sources[int(step.sequence[i])].get_center(),view.targets[i].get_center())
		"payment":
			for index in step.sequence.slice(0,-1):
				var split:Vector2=view.sources[int(index)-1].get_center()
				await move_item(view,split,split)
			var receipt:Vector2=view.targets[int(step.sequence.back())].get_center()
			await move_item(view,receipt,receipt)
		"seat":
			var best:int=step.seating.choices.find_custom(func(row):return not row.dirty and row.capacity==2*ceili(step.seating.guests/2.))
			var table:Vector2=view._row(best).get_center()
			await move_item(view,table,table)
			for i in int(step.seating.guests):
				var seat:Vector2=view.targets[i].get_center()
				await move_item(view,seat,seat)
		"prebus","reset":
			for plate in view.plates:
				if view.stack:await move_item(view,plate,view.TUB.get_center())
			for spot in view.spots:
				if view._done:break
				await move_item(view,spot,spot)

func all_stations(tree,skip:Array=[]) -> bool:
	var expected:=["greet","order","pour","tray","checkback","payment","rack","trash","scrub","pan","spill","maintenance",
		"prep","sear","inspect","reset","prebus","seat","restock","draw","mix","blend","staff","dispatch"]
	var tested:={}
	for role in ["server","dishwasher","cook","chef","host-busser","bartender","manager"]:
		tree.tabs[role].pressed.emit()
		var drills=tree.drills
		if not await check(func():return is_instance_valid(drills) and drills.role==role and drills.options.size()>=2,"practice "+role):return false
		if role=="dishwasher":await shot("career-practice")
		if role=="manager" and not expected.all(func(kind):return drills.options.has(kind)):
			push_error("Manager must be able to cross-train at every station")
			quit(1)
			return false
		for kind in drills.stations:
			if tested.has(kind) or kind in skip:continue
			drills.options[kind].pressed.emit()
			if not await check(func():return is_instance_valid(drills.workspace),kind):return false
			await process_frame
			var view=drills.workspace
			var step: Dictionary=drills.sample.challenge
			if drills.sample.kind!=kind:
				push_error("Expected "+kind+" but opened "+str(drills.sample.kind))
				quit(1)
				return false
			if kind in ["greet","order","checkback","payment","seat","prebus","reset"]:
				await service_station(view,step,kind)
			elif kind in ["scrub","spill","pan"]:
				if not await wipe_surface(view,step):
					push_error("Failed to clean "+kind+" by dragging")
					quit(1)
					return false
			elif kind in ["trash","rack","maintenance","restock"]:
				if kind=="rack":
					if not await wipe_surface(view,drills.sample.wash) or drills.rack_strokes.is_empty():
						push_error("Rack must be washed before sorting")
						quit(1)
						return false
					view=drills.workspace
				if not await load_station(view,step):
					push_error("Incomplete cleaning interaction for "+kind)
					quit(1)
					return false
			elif kind in ["prep","inspect","tray"]:
				await shot("activity-"+kind)
				await drag_round(view,step)
				for phase in range(1,int(drills.sample.phaseCount)):
					if not await check(func():return drills.advance.visible,kind+" next step"):return false
					drills.advance.pressed.emit()
					if not await check(func():return not drills.busy and is_instance_valid(drills.workspace),kind+" recipe"):return false
					await process_frame
					await drag_round(drills.workspace,drills.sample.challenge)
			elif kind=="sear":
				var drawer=drills.cooking.pans[drills.cooking.focus].drawer
				if drawer.protein:
					await mouse(drawer.bins[drawer.protein][0],true)
					await mouse(drawer.bins[drawer.protein][0],false)
				var start_button: Button=view.buttons[0]
				await mouse(start_button,true)
				await mouse(start_button,false)
				if not await check(func():return view._down_at>=0 or view._done or not drills.outcome.is_empty(),"start practice grill"):return false
				if view._done or not drills.outcome.is_empty() or view._down_at<0:
					push_error("Releasing Start must leave the practice pan cooking")
					quit(1)
					return false
				# This disposable pan was advanced by the launcher. Mirror its
				# elapsed heat without changing the actual recipe or server grade.
				view.show_pan(view.pan_scale,maxi(0,roundi(step.target*view.pan_scale)-3000))
				var began:=int(view._down_at)
				var initial:=int(view._elapsed)
				for i in 9:
					var key:=InputEventKey.new()
					key.keycode=KEY_RIGHT
					key.pressed=true
					root.push_input(key,true)
					key.pressed=false
					root.push_input(key,true)
				if not await check(func():return view._elapsed>initial or view._done,"hands-off practice heat"):return false
				if view._done or view._down_at!=began or roundi(absf(view.turn_degrees))!=(90 if step.get("crosshatch") else 0):
					push_error("Only a crosshatch steak should rotate on the practice grill")
					quit(1)
					return false
				if "--render" in OS.get_cmdline_user_args():await shot("activity-sear")
				if not await check(func():return view._elapsed>=int(step.target) or view._done,"practice target heat"):return false
				if view._done or not drills.outcome.is_empty():push_error("Practice submitted before Finish");quit(1);return false
				if view.flip_required:view.flip_button.pressed.emit()
				await mouse(start_button,true)
				await mouse(start_button,false)
			elif kind in ["draw","mix","blend"] or drills.sample.get("drink",{}).has("well"):
				if not await check(func():return view.camera.settled,"practice well"):return false
				for part in view.recipe.ingredients:
					var tap:int=view.order.find_custom(func(row):return row.id==part.id)
					var hold_ms:=roundi(1000.*float(part.ml)/float(part.mlPerSec))
					var grip:Vector2=view.gestures._local(view.camera.bottle_at(tap))
					bar_pointer(view,grip,MOUSE_BUTTON_LEFT,true)
					bar_pointer(view,view.gestures.target)
					bar_pointer(view,view.gestures.target,MOUSE_BUTTON_RIGHT,true)
					if view.gestures.held!=tap or view.pressed!=tap:
						push_error("Could not aim "+str(part.id)+" in "+kind+" practice")
						quit(1)
						return false
					while Time.get_ticks_msec()-view.started<hold_ms:await process_frame
					bar_pointer(view,view.gestures.target,MOUSE_BUTTON_RIGHT,false)
					bar_pointer(view,grip)
					await create_timer(.26).timeout
					bar_pointer(view,grip,MOUSE_BUTTON_LEFT,false)
					if view.gestures.held>=0:
						push_error("Could not return bottle to rack")
						quit(1)
						return false
				if view.recipe.blendMs:
					view.taps[0].button_down.emit()
					while Time.get_ticks_msec()-view.started<view.recipe.blendMs:await process_frame
					view.taps[0].button_up.emit()
				if view.recipe.garnish:view.taps[view.GARNISH.find(view.recipe.garnish)].button_down.emit()
				if not await check(func():return not view.keep.disabled,"complete "+kind):return false
				await shot("activity-"+kind)
				view.keep.pressed.emit()
			elif kind=="pour":
				for pour in drills.drink.steps:
					var tap:Button=drills.workspace.buttons[int(pour.sequence[0])]
					if not await check(func():return tap.is_visible_in_tree(),"projected tap"):return false
					await mouse(tap,true)
					var start:=Time.get_ticks_msec()
					if "--render" in OS.get_cmdline_user_args():await shot("activity-"+kind)
					while Time.get_ticks_msec()-start<int(pour.target):await process_frame
					await mouse(tap,false)
					assert(not drills.outcome and not drills.busy)
				await mouse(drills.drink.keep,true)
				await mouse(drills.drink.keep,false)
			else:
				if "--render" in OS.get_cmdline_user_args():await shot("activity-"+kind)
				for index in step.sequence if step.sequence else [step.target]:
					await mouse(view.buttons[int(index)],true)
					await mouse(view.buttons[int(index)],false)
			if not await check(func():return not drills.outcome.is_empty(),kind+" judgement"):return false
			if not drills.outcome.get("success",false) or (kind=="sear" and drills.outcome.get("modifier")!=8):
				push_error(kind+" failed "+str(drills.outcome))
				quit(1)
				return false
			tested[kind]=true
			drills.back.pressed.emit()
			# Leaving the grill waits for the server to release all practice
			# pans. A second Back while that request is pending is ignored.
			if not await check(func():return not drills.busy and drills.kind=="" and not is_instance_valid(drills.workspace),"station menu after "+kind):return false
		drills.back.pressed.emit()
		if not await check(func():return not is_instance_valid(tree.drills) and tree.sheet.visible,"role selection after "+role):return false
	for key in skip:expected.erase(key)
	var missing:=expected.filter(func(kind):return not tested.has(kind))
	if not missing.is_empty() or tested.size()!=expected.size():
		push_error("Missing activity types "+str(missing)+" after testing "+str(tested.keys()))
		quit(1)
		return false
	print("Verified ",tested.size()," distinct visual activities via mouse.")
	tree.practice_role("server",true)
	var lesson=tree.drills
	if not await check(func():return is_instance_valid(lesson.workspace),"tableside practice"):return false
	await drag_round(lesson.workspace,lesson.sample.run[0])
	if not await check(func():return lesson.run_answers.size()==1,"pickup complete"):return false
	var service=lesson.workspace
	assert(not service.carry.visible)
	for index in lesson.sample.run[1].parts.size():
		var seat:=int(lesson.sample.run[1].sequence[index])
		await move_item(service,service.source_at(index),service.mat(seat))
	if not await check(func():return lesson.run_answers.size()==2,"delivery complete"):return false
	await process_frame
	var bill=lesson.workspace
	var sequence:Array=lesson.sample.run[2].sequence
	var split:Vector2=bill.sources[int(sequence[0])-1].get_center()
	var receipt:Vector2=bill.targets[int(sequence[1])].get_center()
	await move_item(bill,split,split)
	await move_item(bill,receipt,receipt)
	if not await check(func():return lesson.outcome.get("success",false),"payment complete"):return false
	tree.go_back()
	if not await check(func():return not is_instance_valid(tree.drills),"table drill closed"):return false
	print("Verified tray pickup, individual delivery and split payment in a seated drill.")
	return true

func run() -> void:
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deadline=Time.get_ticks_msec()+165000
	if not await check(func():return is_instance_valid(game.title_screen),"title"):return
	var title=game.title_screen
	if not game.bootstrap.is_empty() or is_instance_valid(game.current_editor) or title.menu.find_children("*","Button",true,false).size()!=3:
		push_error("Title must wait for Play and show only Play, Options and Quit")
		quit(1)
		return
	title.play.release_focus()
	title.play.disabled=true
	await shot("career-title")
	title.options.pressed.emit()
	if not title.settings.visible or title.menu.visible:quit(1);return
	await shot("career-options")
	title.back.pressed.emit()
	if not title.menu.visible or title.settings.visible:quit(1);return
	title.play.disabled=false
	title.play.pressed.emit()
	if not await check(func():return is_instance_valid(game.current_editor),"appearance"):return
	await shot("career-creator")
	var edit=game.current_editor
	var guide=edit.guide
	if guide.step!=guide.BUILD or edit.bodies.size()!=1:quit(1);return
	var motion:=InputEventMouseMotion.new()
	motion.position=guide.choices[1].get_global_rect().get_center()
	root.push_input(motion,true)
	await process_frame
	if edit.get_viewport().gui_get_hovered_control()!=guide.choices[1]:push_error("Blocked thumbnail");quit(1);return
	for down in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=motion.position
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=down
		click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(click,true)
		await process_frame
	if not edit.look.broad:push_error("Build tile did not receive mouse input");quit(1);return
	guide.reaction_time=1.5
	guide.pending="salute"
	await shot("career-salute")
	if not edit.look.broad or guide.reaction!="salute":quit(1);return
	edit.continue_button.pressed.emit()
	guide.choices[8].pressed.emit()
	await shot("career-tone")
	guide.previous.pressed.emit()
	if not edit.look.broad or edit.look.tone!=8:quit(1);return
	guide.choices[0].pressed.emit()
	edit.continue_button.pressed.emit()
	guide.choices[5].pressed.emit()
	edit.continue_button.pressed.emit()
	guide.browse(1)
	guide.choices[11].pressed.emit()
	await shot("career-faces")
	var saved_head: int=edit.look.head
	edit.lock_buttons.head.pressed.emit()
	edit.continue_button.pressed.emit()
	guide.browse(1)
	guide.browse(1)
	if guide.controls.has("hair_shop") or guide.allowed_values("hair").size()!=24:quit(1);return
	guide.choices[21].pressed.emit()
	await shot("career-hair")
	edit.continue_button.pressed.emit()
	edit.lock_buttons.hair_primary.pressed.emit()
	var tint: String=edit.look.hair_primary
	var before: Dictionary=edit.look.duplicate()
	guide.shuffle_button.pressed.emit()
	if edit.look.head!=saved_head or edit.look.hair_primary!=tint:push_error("Randomizer ignored locks");quit(1);return
	guide.undo.pressed.emit()
	if edit.look!=before:quit(1);return
	edit.dyes.hair_primary.pressed.emit()
	var hex:LineEdit=edit.wheel_panel.find_child("HexColor",true,false)
	hex.text_changed.emit("xx")
	if edit.look.hair_primary!=tint:push_error("Invalid hex changed dye");quit(1);return
	hex.text_changed.emit("#A906BA")
	if edit.look.hair_primary!="a906ba":push_error("Valid hex ignored");quit(1);return
	var scroll:=InputEventMouseButton.new()
	scroll.pressed=true
	scroll.button_index=MOUSE_BUTTON_WHEEL_UP
	scroll.position=Vector2(200,300)
	guide._unhandled_input(scroll)
	if guide.magnification<=1.:push_error("Zoom blocked by color dialog");quit(1);return
	await shot("career-wheel")
	edit.dye(Color("843344"),"hair_primary")
	guide.back()
	if edit.look.hair_primary!=tint:quit(1);return
	edit.dyes.hair_secondary.pressed.emit()
	edit.dye(Color("d08150"),"hair_secondary")
	guide.close_color(true)
	await shot("career-dye")
	edit.continue_button.pressed.emit()
	guide.choices[2].pressed.emit()
	await shot("career-beard")
	edit.continue_button.pressed.emit()
	guide.choices[2].pressed.emit()
	await shot("career-palette")
	edit.continue_button.pressed.emit()
	if guide.controls.has("shop") or edit.look.towel or edit.look.earrings or edit.look.apron!=2:quit(1);return
	guide.open_store("clothes")
	if is_instance_valid(guide.loadout):quit(1);return
	guide.go_to(guide.FACE,true)
	edit.continue_button.pressed.emit()
	if guide.step!=guide.REVIEW or edit.look.hair_secondary!="d08150":quit(1);return
	await shot("career-review")
	edit.continue_button.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.training_view),"training"):return
	game.career_view.controls.title.pressed.emit()
	await process_frame
	if not is_instance_valid(game.character_draft.leaving):push_error("Missing draft warning");quit(1);return
	game.character_draft.leaving.discard_button.pressed.emit()
	if not await check(func():return is_instance_valid(game.title_screen),"back to title from training"):return
	game.title_screen.play.pressed.emit()
	if not await check(func():return is_instance_valid(game.current_editor),"discarded start"):return
	guide=game.current_editor.guide
	if guide.step!=guide.BUILD or game.bootstrap.character.appearance.creator:push_error("Draft persisted early");quit(1);return
	guide.go_to(guide.REVIEW)
	guide.forward()
	if not await check(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.training_view),"fresh training"):return
	if "--render" in OS.get_cmdline_user_args():
		# Keep the creator reference sheets at design resolution on smaller desktops.
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		root.content_scale_size=Vector2i(1600,900)
	await shot("career-direction")
	var train=game.career_view.training_view
	if train.role_id!="" or train.stat_buttons or train.nodes or train.save:quit(1);return
	if train.attributes.keys()!=["stamina","intellect","dexterity","charisma","luck"]:push_error("Wrong stat sheet");quit(1);return
	if train.role_buttons.has("owner") or train.role_buttons.size()!=7:push_error("Expected seven career jobs");quit(1);return
	for role in train.DIRECTIONS:
		train.role_buttons[role].pressed.emit()
		for i in 3:
			train.preset_buttons[i].pressed.emit()
			if train.remaining()!=1 or train.strengths or train.choices or not train.next.disabled or train.stat_buttons.size()!=5:
				push_error("Path spent points before input: "+role);quit(1);return
			if train.primary_stats.size()!=2:quit(1);return
			for key in train.stat_buttons:
				var row: Control=train.stat_buttons[key].get_parent()
				if train.stat_value(key)!=5 or row.has_node("Recommendation")!=(key in train.primary_stats):quit(1);return
				if row.has_node("Recommendation") and row.get_node("Recommendation").mouse_filter!=Control.MOUSE_FILTER_IGNORE:quit(1);return
				train.stat_buttons[key].mouse_entered.emit()
				if train.stat_change.text!=train.attributes[key].description or train.stat_name.text!=train.attributes[key].label:quit(1);return
				if train.stat_rows.size()!=2 or train.stat_rows[0].caption.text!=train.attributes[key].effects[0].label:quit(1);return
				if key=="luck" and ("halve" not in train.stat_rows[0].caption.text or train.stat_rows[0].amount.text!="+10%"):quit(1);return
			if role=="dishwasher" and i==0:
				train.show_stat("luck")
				await shot("career-luck")
				train.show_stat("stamina")
				await shot("career-dish-stats")
			for n in 5:
				if not train.next.disabled:quit(1);return
				train.stat_buttons[train.primary_stats[0 if n<3 else 1]].pressed.emit()
			if train.next.disabled or train.stat_value(train.primary_stats[0])!=8 or train.stat_value(train.primary_stats[1])!=7:quit(1);return
			if role=="dishwasher" and i==0:
				train.refunds.dexterity.grab_focus()
				if train.stat_value("stamina")!=8 or train.stat_value("dexterity")!=7:quit(1);return
				await shot("career-dish-example")
			train.next.pressed.emit()
			if train.nodes.size()!=4 or train.remaining()!=1 or not train.save.disabled:quit(1);return
			for skill_id in train.nodes:
				var recommended: bool=train.skills[skill_id].branch==train.roles_by_id[role].branches[i].id
				if train.nodes[skill_id].has_node("Recommendation")!=recommended:quit(1);return
			if role=="dishwasher" and i==1:await shot("career-dish-skills")
			train.nodes[train.suggested_skill].pressed.emit()
			if train.save.disabled or train.remaining()!=0 or train.choices!=[train.suggested_skill]:quit(1);return
			train.change_page("presets")
			train.preset_buttons[i].pressed.emit()
			if train.strengths.size()!=5 or train.choices!=[train.suggested_skill]:quit(1);return
			train.change_page("presets")
			await process_frame
		train.change_page("roles")
		await process_frame
	train.role_buttons.cook.pressed.emit()
	await shot("career-presets")
	train.preset_buttons[0].pressed.emit()
	await shot("career-stats")
	for n in 3:train.stat_buttons.dexterity.pressed.emit()
	for n in 2:train.stat_buttons.luck.pressed.emit()
	train.refunds.dexterity.grab_focus()
	await shot("career-stat")
	if train.last_stat!="dexterity" or train.stat_value("dexterity")!=8:quit(1);return
	train.refunds.dexterity.pressed.emit()
	if not train.next.disabled or train.stat_value("dexterity")!=7:quit(1);return
	train.stat_buttons.stamina.pressed.emit()
	if train.next.disabled or train.stat_value("stamina")!=6:quit(1);return
	train.clear_stats()
	if not train.next.disabled or train.strengths:quit(1);return
	for i in 5:train.stat_buttons.dexterity.pressed.emit()
	if train.stat_value("dexterity")!=10 or not train.stat_buttons.dexterity.disabled or train.next.disabled:quit(1);return
	train.clear_stats()
	for n in 3:train.stat_buttons.dexterity.pressed.emit()
	for n in 2:train.stat_buttons.luck.pressed.emit()
	if train.stat_value("dexterity")!=8 or train.stat_value("luck")!=7:quit(1);return
	train.next.pressed.emit()
	if train.stat_buttons or train.nodes.size()!=4:quit(1);return
	await shot("career-training")
	train.nodes["cook-fundamental-1"].pressed.emit()
	if train.remaining()!=0 or train.choices.size()!=1 or train.preview()!="Cook":quit(1);return
	train.nodes["cook-stations-1"].pressed.emit()
	if train.choices.count("cook-stations-1")!=1 or train.preview()!="Cook · Station Timing":quit(1);return
	train.change_page("mix")
	train.role_buttons.server.pressed.emit()
	train.nodes["server-timing-1"].pressed.emit()
	train.nodes["server-timing-1"].pressed.emit()
	if train.remaining()!=0 or train.preview()!="Server · Drinks" or train.save.disabled:quit(1);return
	await shot("career-skill-info")
	train.nodes["server-sales-1"].pressed.emit()
	if train.choices.size()!=1 or train.preview()!="Server · Menu Fluency":
		push_error("Unexpected starter sales preview "+train.preview())
		quit(1);return
	train.clear_skill()
	if not train.save.disabled or train.remaining()!=1:
		push_error("Clearing training must free the first point and disable save")
		quit(1);return
	train.change_page("mix")
	train.role_buttons.cook.pressed.emit()
	train.nodes["cook-stations-1"].pressed.emit()
	if train.preview()!="Cook · Station Timing":quit(1);return
	train.device_button.pressed.emit()
	train.picker.cards.slate.pressed.emit()
	var after_device:int=STARTING_CASH-train.device_offer().price
	train.save.pressed.emit()
	if not await check(func():return is_instance_valid(game.car_picker) and game.car_picker.street!=null,"first car"):return
	var lot=game.car_picker.street
	var dealer=lot.dealer
	if dealer.ledger.cash!=after_device or dealer.offer(0).priceCents!=40_000:
		push_error("First lot must preserve the wallet after a phone purchase and the $400 city car")
		quit(1);return
	await shot("career-car")
	dealer.browse()
	dealer.sheet.buttons.bike.pressed.emit()
	dealer.sheet.buttons.take.pressed.emit()
	if not await check(func():return dealer.offers.is_empty(),"bike pickup"):return
	lot.position_2d=lot.exit_point()
	lot.nearest()
	lot.interact()
	if not await check(func():return is_instance_valid(game.home_picker),"first home"):return
	game.home_picker.controls.family.pressed.emit()
	game.home_picker.controls.parcel.pressed.emit()
	if not await check(func():return not game.home_picker.picker.controls.confirm.disabled,"family addresses"):return
	game.home_picker.picker.controls.confirm.pressed.emit()
	game.home_picker.controls.confirm.pressed.emit()
	if not await check(func():return not is_instance_valid(game.home_picker) or not game.home_picker.busy,"home purchase"):return
	if is_instance_valid(game.home_picker):
		push_error("Move failed: "+game.home_picker.controls.status.text)
		quit(1);return
	if not await check(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.housing_window) and is_instance_valid(game.career_view.housing_window.builder),"moving in"):return
	game.career_view.housing_window.builder.unlock()
	game.read_local("paper",Callable())
	if not await check(func():return not game.directory_view.busy and not game.directory_view.supplies.is_empty(),"newspaper"):return
	game.directory_view.clothes()
	if not await check(func():return is_instance_valid(game.current_editor) and is_instance_valid(game.current_editor.guide.loadout),"personal items"):return
	var store=game.current_editor.guide.loadout
	if store.shop.wallet.cashCents!=after_device or store.shop.role!="cook" or store.pending:quit(1);return
	await shot("career-start-gear")
	for id in ["earring-pair","towel","nose-ring"]:
		if store.section!="gear":store.controls.shop.pressed.emit()
		store.controls["Accessories" if id=="towel" else "Jewelry"].pressed.emit()
		store.buttons[id].pressed.emit()
		store.current_action.pressed.emit()
		if not await check(func():return not store.busy,"buy "+id):return
		store.send({"action":"equip","itemId":id})
		if id not in store.state.owned or id not in store.state.equipped:quit(1);return
	if store.state.carried.size()!=1 or store.state.carried[0].itemId!="towel":quit(1);return
	store.place_bonus("towel",2,1)
	if not await check(func():return not store.busy,"rearrange"):return
	await shot("career-bag")
	store.buttons["towel"].grab_focus()
	await shot("career-accessory")
	store.controls.shop.pressed.emit()
	store.controls.Shirt.pressed.emit()
	store.buttons["top-1"].pressed.emit()
	await shot("career-clothes")
	var original_top:=int(store.base.top)
	var hangers:=int(store.state.wardrobe.free)
	store.current_action.pressed.emit()
	if not await check(func():return not store.busy,"reserve wardrobe hanger"):return
	if "top-1" not in store.state.owned or store.state.wardrobe.free!=hangers-1 or store.base.top!=original_top or store.controls.has("equip"):
		push_error("A shirt should go to the wardrobe without changing the outfit")
		quit(1);return
	store.open_gear("Shoes")
	if store.buttons.has("cook-fish-turner"):quit(1);return
	store.buttons["economy-nonslip-shoes"].pressed.emit()
	if store.shop.goods.any(func(item):return item.lootOnly):push_error("An exclusive appeared in the shop");quit(1);return
	store.buttons["economy-nonslip-shoes"].grab_focus()
	await shot("career-item")
	if not is_instance_valid(store.hover_card):quit(1);return
	store.controls.buy.pressed.emit()
	if not await check(func():return not store.locked(),"gear purchase"):return
	store.transact_gear("equip")
	if not game.current_editor.bodies[0].active.has("clogs"):push_error("No skinned clogs");quit(1);return
	await shot("career-clogs")
	if not await check(func():return not store.locked(),"equip"):return
	if "economy-nonslip-shoes" not in store.shop.equipment():push_error("Gear missing");quit(1);return
	await shot("career-equipped")
	store.toggle_ledger()
	await shot("career-ledger")
	store.toggle_ledger()
	var before_checkout: Dictionary={}
	game.api.get_json("/v1/bootstrap",func(ok: bool,body: Dictionary,_status: int):
		if ok:before_checkout.merge(body.character))
	if not await check(func():return before_checkout.has("training"),"draft isolation"):return
	if not before_checkout.appearance.creator or before_checkout.training.starter or before_checkout.cashCents!=after_device or before_checkout.styleShop.owned:
		push_error("Draft changed server before checkout")
		quit(1)
		return
	var balance_due: int=store.shop.wallet.cashCents
	store.controls.continue_button.pressed.emit()
	if not await check(func():return not is_instance_valid(game.directory_view),"return from the shop"):return
	if game.bootstrap.character.cashCents!=balance_due or not game.bootstrap.character.appearance.creator or game.bootstrap.character.training.starter:
		push_error("Draft checkout failed")
		quit(1)
		return
	print("Character, bike and home saved before the first personal order")
	await shot("career-path")
	if not await from_home("new character home"):return
	game.career_view.controls.World.pressed.emit()
	await shot("career-start")
	var screen=game.career_view
	if screen.first_home or not screen.globe.visible or screen.market.id!=game.bootstrap.character.homeRegionId:quit(1);return
	screen.map_button.pressed.emit()
	if not await check(func():return screen.board.ready_for_input,"district"):return
	if screen.board.venue.staff.size()<3:quit(1);return
	await shot("career-board")
	var city=screen.board.town
	if city._map.texture==null or city.layer!="demand":push_error("Missing district art or demand layer");quit(1);return
	var sale:=-1
	for point in city.cells.values():
		var i:=int(point.cell)
		if city.tiles.has(i)!=(point.forSale or city.shops.has(i)):push_error("Unlisted marker");quit(1);return
		if point.forSale:sale=i
	if sale<0:push_error("Missing weekly listings");quit(1);return
	city.tiles[sale].pressed.emit()
	if not screen.board.venue.is_empty() or screen.board.current!=sale:quit(1);return
	city.set_layer("competition")
	await shot("career-rivals")
	city.set_layer("costIndex")
	city.set_layer("produce")
	city.magnify(1.35)
	if not await check(func():return city.zoom>1.1,"district zoom"):return
	city.reset_view()
	screen.map_button.pressed.emit()
	screen.back()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("Skills"),"home"):return
	await shot("career-home")
	var region=game.bootstrap.character.homeRegionId
	game.career_view.settings()
	game.career_view.controls.title.pressed.emit()
	await process_frame
	if not is_instance_valid(game.title_screen) or not game.bootstrap.is_empty():quit(1);return
	game.title_screen.play.pressed.emit()
	if not await check(func():return is_instance_valid(game.roster),"character list"):return
	game.roster.resume.pressed.emit()
	if not await from_home("resume"):return
	if game.bootstrap.character.homeRegionId!=region:quit(1);return
	game.show_creator()
	if not await check(func():return is_instance_valid(game.current_editor) and game.current_editor.guide.saved.size()>0,"edit appearance"):return
	guide=game.current_editor.guide
	guide.edit.look.broad=not guide.saved.broad
	guide.open_store("bag")
	guide.back_to_title.pressed.emit()
	await process_frame
	if not guide.leave_dialog.visible:push_error("Shop exit lost the pending appearance");quit(1);return
	guide.leave_dialog.discard_button.pressed.emit()
	if not await check(func():return is_instance_valid(game.title_screen),"leave shop"):return
	game.title_screen.play.pressed.emit()
	if not await check(func():return is_instance_valid(game.roster),"return to character list"):return
	game.roster.resume.pressed.emit()
	if not await from_home("resume after shop"):return
	game.career_view.controls.Skills.pressed.emit()
	await shot("career-skills")
	var practice=game.career_view.training_view.web
	assert(practice.graph.zoom==practice.graph.min_zoom and practice.roles.size()==7)
	practice.roles.server.pressed.emit()
	practice.list.item_selected.emit(practice.list_ids["drink-forgiveness"])
	assert(practice.graph.selected=="drink-forgiveness" and practice.detail.get_parsed_text().contains("drink ticket"))
	await shot("career-drinks")
	game.career_view.dismiss()
	screen=game.career_view
	screen.controls.calendar.pressed.emit()
	await shot("career-calendar")
	screen.dismiss()
	screen.controls.team.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view.team_room.create_button),"crew invite"):return
	await shot("career-invite")
	screen.team_room.create_button.pressed.emit()
	if not await check(func():return game.career_view.team_room.crew.joined,"create crew"):return
	await shot("career-team")
	screen.dismiss()
	screen.controls.World.pressed.emit()
	var world=game.career_view
	if not is_instance_valid(world.globe) or world.market.id!=region:quit(1);return
	world.flags["jp" if world.nation.id=="us" else "us"].pressed.emit()
	world.pick.pressed.emit()
	if not await check(func():return world.board.ready_for_input,"visiting another region"):return
	if world.board.region.id==region or world.board.controls.has("work"):quit(1);return
	world.board.back.pressed.emit()
	if is_instance_valid(world.sheet) or not world.globe.visible:quit(1);return
	game.navigate_back()
	screen=game.career_view
	screen.controls.work.pressed.emit()
	var district=screen.board
	if not is_instance_valid(district) or district.region.id!=region or is_instance_valid(screen.globe):
		push_error("Find work must open the home district directly")
		quit(1)
		return
	if not await check(func():return district.ready_for_input,"restaurants"):return
	await shot("career-work")
	for cell in district.places:
		if cell!=district.current and district.places[cell].isNpc and district.places[cell].jobOpenings:
			district.town.tiles[cell].pressed.emit()
			if district.current!=cell or district.venue.staff.is_empty():quit(1);return
			break
	await shot("career-jobs")
	if not district.venue.isNpc or not district.venue.jobOpenings:quit(1);return
	district.controls.work.pressed.emit()
	if district.roles.keys()!=district.venue.jobOpenings:quit(1);return
	var posted_role: String=district.venue.jobOpenings.back()
	district.roles[posted_role].pressed.emit()
	if district.role!=posted_role:quit(1);return
	await shot("career-hiring")
	district.controls.cancel.pressed.emit()
	district.back.pressed.emit()
	if game.career_view!=screen or is_instance_valid(screen.sheet):quit(1);return
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("owner"),"back"):return
	game.career_view.controls.owner.pressed.emit()
	world=game.career_view
	world.pick.pressed.emit()
	if not await check(func():return world.board.ready_for_input,"commercial district map"):return
	district=world.board
	var target_site:=preload("res://scripts/district.gd").first_free(district.region)
	assert(target_site>=0)
	district.town.tiles[target_site].pressed.emit()
	assert(district.controls.has("property") and not is_instance_valid(game.property_market))
	district.controls.property.pressed.emit()
	if not await check(func():return game.travel and game.travel.street,"commercial site route"):return
	var street=game.travel.street
	var sign:Dictionary=street.realty.selected
	assert(sign.cell==target_site and not street.driving and not is_instance_valid(game.property_market))
	var side:=-1. if fposmod(sign.point.y,40.)<20. else 1.
	street.position_2d=sign.point+Vector2(0,side*1.6)
	street.yaw=0. if side>0 else PI
	street.pitch=-.21
	street.stream()
	if not await check(func():
		street.nearest()
		return street.realty.target==sign,"commercial For Sale sign"):return
	street.interact()
	if not await check(func():return is_instance_valid(game.property_market),"on-site offer"):return
	var ui=game.property_market
	assert(ui.site_index==target_site and ui.site_region.id==region and ui.buy.disabled)
	ui.area("Rural")
	ui.cards.get_child(2).pressed.emit()
	ui.finance.button_pressed=true
	assert(ui.site_index==target_site and ui.buy.disabled)
	ui.consent.button_pressed=true
	await shot("career-market")
	ui.buy.pressed.emit()
	if not await check(func():return is_instance_valid(game.current_site) and not game.current_site.plan.is_empty(),"restaurant"):return
	if not game.current_site.plan.has("kitchen") or game.current_site.catalog.get("range",{}).get("burners")!=6:
		push_error("Site editor did not receive kitchen capacity or the six-burner range")
		quit(1)
		return
	await shot("career-site")
	game.navigate_back()
	await shot("career-owner")
	screen=game.career_view
	screen.controls.hours.pressed.emit()
	var today:=int(game.bootstrap.opening.today)
	var override_day:=today+2
	if not screen.day_buttons.has(override_day):
		screen.month_offset+=1
		screen.render_calendar()
	screen.day_buttons[override_day].pressed.emit()
	await shot("career-schedule")
	var previous_id:int=screen.get_instance_id()
	screen.controls.save_hours.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.get_instance_id()!=previous_id,"save days"):return
	if game.bootstrap.opening.exceptions.get(str(override_day),true):push_error("Date override did not persist");quit(1);return
	game.career_view.controls.owner.pressed.emit()
	if not await check(func():return is_instance_valid(game.current_site) and not game.current_site.plan.is_empty(),"return to lot"):return
	game.navigate_back()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("team"),"team home"):return
	game.career_view.controls.team.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view.team_room.open_button),"crew departure"):return
	assert(game.career_view.team_room.duty_buttons.is_empty() and not game.career_view.team_room.ready_button)
	game.career_view.team_room.open_button.pressed.emit()
	if not await check(func():return is_instance_valid(game.travel.street),"crew commute"):return
	await preload("board-trip.gd").drive(game.travel)
	if not await check(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.team_room) and is_instance_valid(game.career_view.team_room.ready_button),"ready check"):return
	var crew_room=game.career_view.team_room
	if not await check(func():return not crew_room.wage_loading,"crew wages"):return
	if not crew_room.titleholder or crew_room.duty_buttons.has("owner") or crew_room.duty_buttons.values().filter(func(b):return b.visible).size()!=6 or crew_room.duty_buttons.bartender.visible:
		push_error("Owners should have six duties before adding a bar")
		quit(1)
		return
	crew_room.duty_buttons.manager.pressed.emit()
	game.career_view.team_room.ready_button.pressed.emit()
	if not await check(func():return game.career_view.team_room.crew.get("ready",false),"confirmed seat"):return
	await shot("career-seat")
	game.career_view.team_room.menu_button.pressed.emit()
	if not await check(func():return is_instance_valid(game.menu_window),"menu editor"):return
	if game.menu_window.bulk or game.menu_window.mains.size()!=3:quit(1);return
	game.menu_window.doubles.pressed.emit()
	if not await check(func():return game.menu_window.forecast.size()==3,"menu pricing"):return
	await shot("career-menu")
	game.menu_window.save.pressed.emit()
	if not await check(func():return not is_instance_valid(game.menu_window),"save menu"):return
	game.career_view.team_room.menu_button.pressed.emit()
	if not await check(func():return is_instance_valid(game.menu_window) and game.menu_window.bulk,"double orders enabled"):return
	game.menu_window.close()
	game.career_view.team_room.open_button.pressed.emit()
	if not await check(func():return is_instance_valid(game.current_task_panel) and not game.current_task_panel.staff_only and game.current_task_panel.all_tasks.size()>0,"working"):return
	if game.current_role_id!="manager" or game.latest_snapshot.restaurant.ownerCharacterId!=game.bootstrap.character.id:
		push_error("Ownership replaced the selected job")
		quit(1)
		return
	await shot("career-live")
	var room=game.current_floor.iso
	room.zoom=room.zoom_limit
	room.refresh_camera()
	await shot("career-street")
	room.key_input(KEY_HOME)
	var tickets=game.current_task_panel
	tickets.play_key(KEY_SPACE)
	if not tickets.selected_task.is_empty() or is_instance_valid(game.activity_window):push_error("Unrequested activity");quit(1);return
	tickets.show_cover.button_pressed=true
	if not await check(func():return tickets.tasks.any(func(t):return t.activityId=="manager-lineup-deployment" and t.claimedByCharacterId==null),"opening handoff"):return
	var ticket_id: String=tickets.tasks.filter(func(t):return t.activityId=="manager-lineup-deployment" and t.claimedByCharacterId==null)[0].id
	tickets.select_task(tickets.tasks.filter(func(t):return t.id==ticket_id)[0])
	tickets.play_key(KEY_SPACE)
	await shot("career-preview")
	if is_instance_valid(game.activity_window) or tickets.selected_task.claimedByCharacterId!=null:push_error("Preview claimed ticket");quit(1);return
	tickets.begin.pressed.emit()
	if not await check(func():return is_instance_valid(game.activity_window) and game.activity_window.phase==0,"explicit start"):return
	game.activity_window.release.pressed.emit()
	if not await check(func():return tickets.tasks.any(func(t):return t.id==ticket_id and t.claimedByCharacterId==null),"release ticket"):return
	if is_instance_valid(game.activity_window) or tickets.selected_task:quit(1);return
	tickets.select_task(tickets.tasks.filter(func(t):return t.id==ticket_id)[0])
	tickets.begin.pressed.emit()
	for i in 3:
		var step:=i
		if not await check(func():return is_instance_valid(game.activity_window) and game.activity_window.phase==step,"visual step "+str(i)):return
		var round_ui=game.activity_window
		if i==0:await shot("career-action")
		var choice=round_ui.workspace.buttons[int(round_ui.last_seen.challenge.target)]
		for down in [true,false]:
			var click:=InputEventMouseButton.new()
			click.position=choice.get_global_rect().get_center()
			click.button_index=MOUSE_BUTTON_LEFT
			click.pressed=down
			click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
			root.push_input(click,true)
			await process_frame
	if not await check(func():return is_instance_valid(game.activity_window) and is_instance_valid(game.activity_window.continue_button),"ticket result"):return
	game.activity_window.dismiss_result()
	if not await check(func():return game.shift_tasks_completed>0 and not is_instance_valid(game.activity_window),"voluntary ticket payout"):return
	await create_timer(.4).timeout
	if tickets.selected_task or is_instance_valid(game.activity_window):push_error("Unwanted next ticket");quit(1);return
	game.open_staff(false)
	var hub=game.staff_hub
	if not await check(func():return hub.actions.size()>0,"owner closet"):return
	var supply: String="owner-leather-ledger"
	hub.actions["buy-"+supply].pressed.emit()
	if not await check(func():return not hub.busy and not hub.actions[supply].disabled,"buy house equipment"):return
	hub.actions[supply].pressed.emit()
	if not await check(func():return not hub.busy and hub.actions[supply].text=="Return","borrow house equipment"):return
	await shot("career-closet")
	hub.close_hub()
	await process_frame
	var floor_hud=game.current_floor.floor_hud
	var chairs:=func():return floor_hud.events.filter(func(event):return event.get("sit",false) and floor_hud._in_reach(event))
	if not await check(func():return not chairs.call().is_empty(),"reachable dining chair"):return
	floor_hud._staff_seat(chairs.call()[0].objectId)
	if not await check(func():return game.can_train(game.latest_snapshot),"sit before training"):return
	game.open_staff(true)
	await shot("career-training")
	if not await all_stations(game.staff_hub):return
	game.staff_hub.close_hub()
	if not game.can_train(game.latest_snapshot):push_error("Closing training must leave the employee seated");quit(1);return
	floor_hud._staff_seat()
	if not await check(func():return not is_instance_valid(game.staff_hub) and game.latest_snapshot.trainingTables.is_empty(),"return to service"):return
	var worked: String=game.current_shift_id
	game.request_leave_shift()
	if not await check(func():return game.current_shift_id=="","departure"):return
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("done"),"earnings"):return
	await shot("career-recap")
	if not await check_loot(worked):quit(1);return
	print("Title, options, resume, creator locks, wheel, 21 paths with manual allocation, separate stats and skills, starter car, inventory, clothes, item cards, upkeep, crew selection, globe, property, schedule, crew seat, map, employee roster, preview, explicit start, release, visual play and payout passed.")
	# Finish the last shop transition before disposing the viewport and wait
	# for the dummy mixer to release its playing streams before engine shutdown.
	await create_timer(.4).timeout
	for stream in game.sound.decks+game.sound.voices:stream.stop()
	await process_frame
	game.queue_free()
	await create_timer(.5).timeout
	quit(0)

func check_loot(worked: String) -> bool:
	var screen=game.career_view
	var offers: Array=game.bootstrap.lootOffers
	var extended: bool="--loot" in OS.get_cmdline_user_args()
	if offers.size()!=(2 if extended else 1) or is_instance_valid(screen.loot_card) or not screen.controls.has("rewards"):
		push_error("Expected one discount plus one item per hour. Got "+str(offers.size()))
		return false
	screen.controls.rewards.pressed.emit()
	if not is_instance_valid(screen.loot_card):return false
	var base: Dictionary=offers.front()
	if base.shiftId!=worked or base.kind!="discount" or base.item.lootOnly or base.discountPercent<=0 or not screen.loot_card.photo.texture:
		push_error("Missing guaranteed discounted shop item or artwork")
		return false
	var before: int=game.bootstrap.character.cashCents
	screen.loot_card.later.pressed.emit()
	if screen.curb_report:
		await process_frame
		await process_frame
		assert(is_instance_valid(screen.sheet) and game.travel.report==screen)
		screen.controls.done.pressed.emit()
		await process_frame
		await process_frame
		assert(game.travel.street and not game.travel.street.driving and not game.travel.street.frozen)
		game.travel.cancel()
		if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("loot"),"gear dashboard"):return false
		screen=game.career_view
	if is_instance_valid(screen.sheet) or not screen.controls.loot.visible or game.bootstrap.character.cashCents!=before:
		push_error("Closing the recap must keep the offers and cash")
		return false
	if not extended:return true
	var hourly: Dictionary=offers.back()
	if hourly.id==base.id or hourly.kind!="hourly" or hourly.hour!=1 or hourly.score<=0:return false
	if hourly.item.rarity=="green" or (hourly.item.rarity=="blue" and hourly.discountPercent!=25):
		push_error("Hourly offers must be Rare at 25% off, Epic or Legendary")
		return false
	if "--render" in OS.get_cmdline_user_args():
		await preview_specials(screen,hourly)
	screen.controls.loot.pressed.emit()
	var card=screen.loot_card
	if card.offer.id!=base.id:return false
	card.next.pressed.emit()
	if card.offer.id!=hourly.id or not card.source.text.contains("Hour 1"):return false
	await shot("career-loot")
	card.previous.pressed.emit()
	if card.offer.id!=base.id or game.bootstrap.character.cashCents!=before:return false
	if "--pass" in OS.get_cmdline_user_args():
		card.decline.pressed.emit()
		if not await check(func():return card.result=="pass","decline discount"):return false
		if game.bootstrap.lootOffers.size()!=1 or game.bootstrap.loot.id!=hourly.id:return false
		card.decline.pressed.emit()
		if card.offer.id!=hourly.id or card.result!="":return false
		card.decline.pressed.emit()
		if not await check(func():return card.result=="pass","decline hourly offer"):return false
		return not game.bootstrap.loot and game.bootstrap.character.cashCents==before
	if hourly.item.kind=="equipment" or base.item.kind=="consumable":card.next.pressed.emit()
	var offer: Dictionary=card.offer
	var other: Dictionary=base if offer.id==hourly.id else hourly
	if card.buy.disabled:return false
	card.buy.pressed.emit()
	if not await check(func():return card.result=="buy","purchase loot"):return false
	await shot("career-loot-receipt")
	if game.bootstrap.lootOffers.size()!=1 or game.bootstrap.loot.id!=other.id or game.bootstrap.character.cashCents!=before-int(offer.priceCents):return false
	card.decline.pressed.emit()
	if card.offer.id!=other.id or card.result!="":return false
	if other.item.id==offer.item.id and card.offer.ownedQuantity!=1:return false
	card.previous.pressed.emit()
	if card.result!="buy":return false
	card.buy.pressed.emit()
	if not await check(func():return is_instance_valid(game.current_editor) and is_instance_valid(game.current_editor.guide.loadout),"open won gear"):return false
	var store=game.current_editor.guide.loadout
	var item: Dictionary=offer.item
	if store.shop.owned(item.id)<1 or store.shop.goods[store.gear_index].id!=item.id or store.shop.role!=offer.roleId:return false
	if store.section!="bag" or store.controls.has("buy"):return false
	await shot("career-loot-gear")
	if item.kind=="equipment":
		if store.controls.equip.disabled:return false
		store.controls.equip.pressed.emit()
		if item.id not in store.shop.equipment() or item.id not in store.shop.equipped_art():return false
	store.controls.save_gear.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("Gear"),"save won gear"):return false
	if item.kind=="equipment" and not game.bootstrap.inventory.loadouts.any(func(row):return row.itemId==item.id):return false
	if game.bootstrap.loot.id!=other.id or not game.career_view.controls.loot.visible:return false
	await shot("career-loot-home")
	game.career_view.controls.loot.pressed.emit()
	var final_card=game.career_view.loot_card
	if final_card.offers.size()!=1 or final_card.offer.id!=other.id:return false
	final_card.decline.pressed.emit()
	if not await check(func():return final_card.result=="pass","decline remaining offer"):return false
	if game.bootstrap.lootOffers or game.career_view.controls.loot.visible:return false
	var old: int=game.career_view.get_instance_id()
	final_card.later.pressed.emit()
	if not await check(func():return is_instance_valid(game.career_view) and game.career_view.get_instance_id()!=old,"return after receipt"):return false
	if game.bootstrap.loot or game.bootstrap.character.cashCents!=before-int(offer.priceCents):return false
	game.career_view.controls.Shop.pressed.emit()
	if not await check(func():return is_instance_valid(game.current_editor) and game.current_editor.guide.loadout.section=="gear","shop from home"):return false
	print("Shift offers verified ",item.rarity," ",item.id,", equip, one remaining offer, decline and off-clock shop")
	return true

func preview_specials(screen,hourly: Dictionary) -> void:
	# Exercise a tips-based Legendary and duplicate without purchasing either.
	var real: Array=screen.data.lootOffers
	var pool: Array=game.bootstrap.content.roleEquipment.items.filter(func(row):return row.rarity=="orange" and "server" in row.allowedRoleIds)
	var example: Dictionary=pool.front()
	var preview:=hourly.duplicate(true)
	preview.merge({"roleId":"server","item":example,"priceCents":example.priceCents,"listPriceCents":example.priceCents,
		"monthlyCents":example.monthlyCents,"discountPercent":0,"tipCents":88200,"tables":55,"score":98,"basis":"tips",
		"orangeChance":3,"purpleChance":13,"blueChance":84,"ownedQuantity":0},true)
	screen.data.lootOffers=[real.front(),preview]
	screen.show_loot()
	screen.loot_card.next.pressed.emit()
	await shot("career-loot-exclusive")
	preview.ownedQuantity=1
	screen.loot_card.open(1)
	if screen.loot_card.buy.disabled or not screen.loot_card.note.text.contains("stack"):
		push_error("Duplicate gear needs a spare warning and an enabled buy button")
		quit(1)
	await shot("career-loot-spare")
	screen.dismiss()
	screen.data.lootOffers=real

extends SceneTree
## End-to-end check for tools/three/conversation-fixture.mjs.
var game
var party:=""
var spoken:=""

func _initialize() -> void:
	run.call_deferred()

func ready_for(condition: Callable,step: String) -> bool:
	var limit:=Time.get_ticks_msec()+(40000 if step=="server-seat-order" else 20000)
	while not condition.call() and Time.get_ticks_msec()<limit:await process_frame
	if condition.call():return true
	push_error("Conversation fixture timed out at "+step)
	quit(1)
	return false

func ticket(activity: String) -> Dictionary:
	for task in game.latest_snapshot.get("tasks",[]):
		if task.activityId==activity and (not party or party==task.partyId) and not task.claimedByCharacterId and task.context.get("conversation"):
			return task
	return {}

func current(part: String) -> bool:
	var window=game.activity_window
	return is_instance_valid(window) and is_instance_valid(window.workspace) and window.workspace.visible and window.workspace.conversation.order.part==part

func claim(activity: String,part: String) -> bool:
	if not await ready_for(func():return not ticket(activity).is_empty(),activity):return false
	var row:=ticket(activity)
	party=row.partyId
	assert(not row.get("steps") and not row.get("challenge"))
	for key in ["menuId","drinkId","orderSide","quantity","guestVoice"]:assert(not row.context.has(key))
	var panel=game.current_task_panel
	panel.select_task(row)
	assert(panel.prompt_label.text==("Greet the table" if part=="tone" else "Take the order"))
	panel.begin.pressed.emit()
	if not await ready_for(func():return current(part),"initial "+part):return false
	var window=game.activity_window
	assert(not window.order_title.text.contains(panel.table_names[party]))
	assert(window.order_title.tooltip_text==window.order_title.text)
	assert(not window.has_method("toggle_risk"))
	if part=="tone":assert(window.help.text=="Choose two lines." and not window.result.text.contains("rapport"))
	else:assert(not window.effect.text)
	var guest=game.current_floor.iso.diners.guests[party+"/0"]
	assert(guest.style==window.workspace.guest_style)
	return true

func listen(part: String) -> bool:
	if not await ready_for(func():return current(part),part):return false
	var window=game.activity_window
	var pad=window.workspace.conversation
	assert(not pad.order.seen and pad.order.line and pad.choices and pad.tabs.has("drinks") and pad.tabs.has("entrees"))
	if part=="drink":assert(pad.order.reaction and pad.order.tone)
	if not await ready_for(func():return pad.listening,"speech"):return false
	assert(pad.speaker and pad.speaker.tracks.size()==pad.order.phraseGaps.size())
	assert(pad.speech.is_visible_in_tree())
	spoken=pad.order.line.to_lower()
	assert(pad.choices and pad.send.disabled)
	assert(not is_instance_valid(pad.quote) or pad.quote.text.is_empty())
	for label in [window.order_title,window.help,window.effect,window.result,window.countdown]:
		assert(not label.text.contains(pad.order.line) and not label.tooltip_text.contains(pad.order.line))
	print(part," spoken over ",pad.menu.size()," choices")
	return true

func remember(labels: Array) -> int:
	var best:=-1
	var answer:=-1
	for i in labels.size():
		var where:=spoken.rfind(str(labels[i]).to_lower())
		if where>best:
			answer=i
			best=where
	assert(answer>=0)
	return answer

func choose() -> void:
	var window=game.activity_window
	var pad=window.workspace.conversation
	var selected:String=pad.order.ids[remember(pad.order.choices)]
	var index:int=pad.menu.find_custom(func(row):return row.id==selected)
	var row:Dictionary=pad.menu[index]
	pad.tabs[row.category].pressed.emit()
	for b in pad.choices:
		if b.get_meta("item")==index:b.pressed.emit()
	pad.table_number.text=str(game.current_task_panel.table_names[party]).get_slice("+",0).trim_prefix("Table ").trim_prefix("T").strip_edges()
	pad.table_number.text_changed.emit(pad.table_number.text)
	assert(not pad.send.disabled and pad.modifiers.all(func(b):return b.tooltip_text!="As served"))
	if pad.order.modifiers:
		var modifier:String=pad.order.modifiers[remember(pad.order.modifiers)]
		var button=pad.modifiers.filter(func(b):return b.tooltip_text==modifier).front()
		button.pressed.emit()
		assert(pad.change==row.modifiers.find(modifier))
	assert(not pad.send.disabled)
	pad.send.pressed.emit()
	assert(window.waiting and not window.workspace.visible)

func accept_result(part: String) -> bool:
	var window=game.activity_window
	if not await ready_for(func():return is_instance_valid(window) and is_instance_valid(window.continue_button),"receive "+part+" result"):return false
	assert(window.finished and window.continue_button.visible and not window.release.visible)
	window.dismiss_result()
	return await ready_for(func():return not is_instance_valid(game.activity_window),"dismiss "+part+" result")

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	game=load("res://scripts/main.gd").new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.title_screen.play.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.roster),"roster"):return
	game.roster.resume.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.career_view) and game.career_view.controls.has("work"),"home"):return
	game.career_view.controls.work.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.travel.street),"work commute"):return
	await preload("board-trip.gd").drive(game.travel)
	if not await ready_for(func():return is_instance_valid(game.career_view) and is_instance_valid(game.career_view.team_room),"arrive at work"):return
	var room=game.career_view.team_room
	if not await ready_for(func():return is_instance_valid(room.open_button) and not room.open_button.disabled,"forecast and wages"):return
	room.open_button.pressed.emit()
	if not await ready_for(func():return is_instance_valid(game.current_task_panel) and game.realtime.authenticated,"clock in"):return
	if not await claim("server-contextual-greeting","tone"):return
	var tone=game.activity_window.workspace.conversation
	assert(tone.choices.size()==4 and tone.order.greeting)
	tone.choices[0].pressed.emit()
	assert(not game.activity_window.waiting and game.activity_window.step_label.text=="LINES  1 / 2")
	tone.choices[2].pressed.emit()
	assert(game.activity_window.waiting and game.activity_window.workspace.visible)
	assert(game.activity_window.step_label.text=="LINES  2 / 2")
	assert(tone.greeting.rapport==50 and not tone.repeat_hint)
	if not await listen("drink"):return
	choose()
	if not await accept_result("drink"):return
	if not await claim("server-seat-order","main"):return
	if not await listen("main"):return
	game.activity_window.release.pressed.emit()
	if not await claim("server-seat-order","main"):return
	var retry=game.activity_window.workspace.conversation
	assert(retry.order.seen and not retry.order.line and not retry.order.laughAtMs and retry.choices)
	assert(game.activity_window.last_seen.challenge.conversation.seen)
	retry.repeat_button.pressed.emit()
	if not await ready_for(func():return retry.listening,"repeat"):return
	assert(retry.order.laughAtMs==0 and retry.order.line.to_lower()==spoken)
	print("Second claim opens directly on choices and allows a paid repeat")
	choose()
	if not await listen("side"):return
	choose()
	if not await accept_result("order"):return
	print("Live conversation verified")
	game.realtime.close()
	game.free()
	await create_timer(2.0).timeout
	quit()

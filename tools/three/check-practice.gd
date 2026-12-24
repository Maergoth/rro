extends "res://../../tools/three/career-check.gd"
## Exercise private table drills through the same UI and HTTP calls as service.
class TestApi extends RroApiClient:
	var drop:=false
	var original:Dictionary={}
	var reviewed:Dictionary={}

	func post_json(path:String,payload:Dictionary,callback:Callable) -> void:
		if drop and payload.has("inputs"):
			drop=false
			original=payload.duplicate(true)
			super.post_json(path,payload,func(ok,data,_code):
				assert(ok)
				reviewed=data
				callback.call(false,{},0))
			return
		if original and payload.has("inputs"):
			assert(payload==original)
			original={}
		super.post_json(path,payload,callback)

var api:=TestApi.new()
var current_role_id:="server"
var current_shift_id:=OS.get_environment("RRO_TEST_SHIFT")
var current_restaurant_id:=OS.get_environment("RRO_TEST_HOUSE")
var bootstrap:={"character":{"id":"fixture","training":{"roles":[]}}}
var latest_snapshot:={"restaurant":{"name":"Practice"}}

func readable(lesson) -> void:
	for label:Label in [lesson.caption,lesson.note,lesson.status]:
		var lines:=label.get_line_count()
		var height:=lines*label.get_line_height()+maxi(0,lines-1)*label.get_theme_constant("line_spacing")
		assert(height<=label.size.y,label.text)
		if label.autowrap_mode==TextServer.AUTOWRAP_OFF:
			var font:=label.get_theme_font("font")
			var pt:=label.get_theme_font_size("font_size")
			assert(font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x<=label.size.x,label.text)

func corrections(hub) -> bool:
	hub.practice_role("manager")
	var lesson=hub.drills
	if not await check(func():return lesson.options.has("staff"),"manager list"):return false
	await process_frame
	readable(lesson)
	for button:Button in lesson.options.values():
		assert(lesson.area.get_global_rect().encloses(button.get_global_rect()),button.text)
		var font:=button.get_theme_font("font")
		var pt:=button.get_theme_font_size("font_size")
		assert(font.get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x<=button.size.x-6,button.text)
	for kind in ["staff","dispatch","trash","pan"]:
		lesson.options[kind].pressed.emit()
		if not await check(func():return is_instance_valid(lesson.workspace),kind+" example"):return false
		var view=lesson.workspace
		var step:Dictionary=lesson.sample.challenge
		readable(lesson)
		if kind=="staff":view.pick((int(step.target)+1)%3)
		elif kind=="dispatch":
			for i in range(2,-1,-1):view.pick(int(step.sequence[i]))
		elif kind=="trash":
			for i in step.sequence.size():
				var wrong:Vector2=view.sorting.slots[(int(step.sequence[i])+1)%3].get_center()
				await move_item(view,view.sorting.source(i),wrong)
		else:lesson.check_inputs([])
		if not await check(func():return lesson.again.visible,"correction for "+kind):return false
		assert(not lesson.outcome.success and lesson.outcome.restedGranted==0)
		assert("\n" in lesson.note.text,lesson.note.text)
		readable(lesson)
		hub.go_back()
	hub.go_back()
	await process_frame
	hub.learn_menu()
	var menu=hub.drills
	if not await check(func():return menu.options.has("order"),"study menu"):return false
	menu.options.order.pressed.emit()
	for phase in 3:
		if not await check(func():return is_instance_valid(menu.workspace),"study step"):return false
		assert(menu.sample.challenge.recipe.phase==phase)
		if phase==1:
			var wrong:Button=menu.workspace.buttons[(int(menu.sample.challenge.target)+1)%menu.workspace.buttons.size()]
			wrong.pressed.emit()
			if not await check(func():return menu.again.visible,"side correction"):return false
			assert(not menu.advance.visible and menu.again.text=="Retry step")
			menu.again.pressed.emit()
			if not await check(func():return is_instance_valid(menu.workspace),"same side"):return false
			assert(menu.sample.challenge.recipe.phase==phase)
		menu.workspace.buttons[int(menu.sample.challenge.target)].pressed.emit()
		if not await check(func():return menu.again.visible,"step reviewed"):return false
		readable(menu)
		assert(menu.outcome.success and menu.advance.visible==(phase<2))
		if phase<2:menu.advance.pressed.emit()
	assert(menu.again.text=="Repeat drill")
	menu.again.pressed.emit()
	if not await check(func():return is_instance_valid(menu.workspace),"repeat pairing"):return false
	assert(menu.sample.challenge.recipe.phase==0)
	hub.go_back()
	hub.go_back()
	await process_frame
	return true

func run() -> void:
	deadline=Time.get_ticks_msec()+45000
	root.size=Vector2i(1600,900)
	api.server_url=OS.get_environment("RRO_CAREER_URL")
	api.session_token=OS.get_environment("RRO_CAREER_TOKEN")
	assert(api.server_url.begins_with("http://127.0.0.1:"))
	root.add_child(api)
	for role in ["server","dishwasher","cook","chef","host-busser","bartender","manager"]:
		bootstrap.character.training.roles.append({"id":role})
	var hub=preload("res://scripts/shift_hub.gd").new()
	root.add_child(hub)
	hub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hub.start_hub(self,true)
	hub.practice_role("server")
	var lesson=hub.drills
	if not await check(func():return lesson.options.has("order"),"role list"):return
	lesson.options.order.pressed.emit()
	# Back while setting up. The delayed sample cannot overwrite the next board.
	hub.go_back()
	assert(lesson.kind=="")
	lesson.options.order.pressed.emit()
	if not await check(func():return is_instance_valid(lesson.workspace),"practice pad"):return
	var pad=lesson.workspace.conversation
	assert(pad.listening and pad.send.disabled)
	pad._update_line(int(pad.order.readMs)+1)
	assert(not pad.listening and not pad.repeat_button.disabled)
	pad.repeat_button.pressed.emit()
	assert(pad.listening and not pad.pending)
	hub.go_back()
	await process_frame
	assert(not is_instance_valid(pad) and lesson.kind=="")
	lesson.options.payment.pressed.emit()
	if not await check(func():return is_instance_valid(lesson.workspace),"check splitting"):return
	api.drop=true
	await service_station(lesson.workspace,lesson.sample.challenge,"payment")
	if not await check(func():return lesson.again.visible,"lost result"):return
	assert(lesson.pending_grade and lesson.again.text=="Retry check")
	lesson.again.pressed.emit()
	if not await check(func():return not lesson.busy,"retry receipt"):return
	assert(not lesson.pending_grade and lesson.outcome==api.reviewed and lesson.outcome.restedGranted==1000)
	hub.go_back()
	hub.go_back()
	await process_frame
	if not await corrections(hub):return
	# Heating and drink timing have dedicated fixtures. Verify all other roles.
	if not await all_stations(hub,["sear","pour","draw","mix","blend"]):return
	hub.queue_free()
	api.queue_free()
	await process_frame
	print("Table interruptions and retry verified.")
	quit()

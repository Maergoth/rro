extends SceneTree
## Local service counter, real lens and physics-free interaction. No account or network.
var current_floor:=preload("res://scripts/restaurant_floor.gd").new()
var iso:=preload("res://scripts/iso_room.gd").new()
var sound:=preload("res://scripts/sound.gd").new()

var bootstrap:={"character":{"id":"worker","training":{"roles":[]}}}
var latest_snapshot:Dictionary

func _initialize() -> void:
	run.call_deferred()

func layout() -> Dictionary:
	var cells:=[]
	for y in 12:
		for x in 15:cells.append({"x":x,"y":y,"surfaceId":"oak-plank"})
	return {"width":15,"height":12,"cells":cells,"walls":[],"objects":[
		{"id":"counter","definitionId":"service-station","x":5,"y":4,"rotation":90,"rank":1,"width":2,"height":2}],
		"collision":{"width":15,"height":12,"cells":[],"boxes":[]},"entrance":{"x":2.5,"y":.5,"edge":"north"},
		"lot":{"area":"City","width":15,"height":12},"walkToWork":true,"interactionRadius":1.15,
		"interactionPoints":{"counter":[{"x":4.5,"y":5.5}]}}

func shot(label:String) -> void:
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args():return
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var dir:=OS.get_cmdline_user_args()[0]
	assert(root.get_texture().get_image().save_png(dir.path_join("drink-"+label+".png"))==OK)

func run() -> void:
	create_timer(25.).timeout.connect(quit.bind(1))
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.add_child(sound)
	root.add_child(current_floor)
	current_floor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	current_floor.iso=iso
	current_floor.add_child(iso)
	current_floor.local_id="worker"
	iso.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	iso.playable=true
	iso.set_process(false)
	latest_snapshot={"layout":layout(),"shift":{"id":"test","state":"open"},"bar":{},
		"serverTime":40000,"restaurant":{"ownerCharacterId":"owner","isNpc":false},"tasks":[],"parties":[]}
	iso.update_snapshot(latest_snapshot)
	iso.eye_level(true)
	await process_frame
	var model:Node3D=iso.placed.counter
	iso.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	iso.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	iso.lens.near=.035
	iso.lens.fov=56.
	iso.lens.global_position=model.to_global(Vector3(.0,1.93,.89))
	iso.lens.look_at(model.to_global(Vector3(0,1.15,0)))
	await shot("overview")
	# Keep the synthetic held intervals positive even under a headless clock.
	if Time.get_ticks_msec()<2000:await create_timer(2.).timeout
	var before:=iso.lens.global_transform
	current_floor.floor_hud=self
	realtime=self
	for tea in [true,false]:
		await exercise(tea)
		await practice_counter(tea)
		assert(iso.lens.global_transform.is_equal_approx(before))
		assert(not current_floor.has_meta("overhead_grill"))
	var training:=Brew.new()
	root.add_child(training)
	training.size=Vector2(960,460)
	training.setup(trial(true),0)
	for i in 4:await process_frame
	assert(training._ready and training._preview and training.dial.x>training.pump.x)
	await shot("practice")
	training.free()
	# The final coffee sound varies in length with its pitch. Drain the
	# dummy audio thread before disposing the fixture's sound library.
	for voice in sound.voices:voice.stop()
	await create_timer(.25).timeout
	sound.queue_free()
	current_floor.queue_free()
	for i in 4:await process_frame
	print("Tea and coffee passed at a rotated service station, including redo, keep, practice and camera restoration.")
	quit(0)

const Brew=preload("res://scripts/hot_brew.gd")
const Round=preload("res://scripts/activity_round.gd")
var sent:=[]
var realtime
var authenticated:=false
var notebook
var current_shift_id:="test"
var api
var practice_sample:Dictionary
var grade_request:Dictionary
var grade_reply:Callable

func post_json(path:String,data:Dictionary,reply:Callable) -> void:
	assert(path=="/v1/character/practice" and data.shiftId=="test")
	if data.has("inputs"):
		assert(not grade_request)
		grade_request=data
		grade_reply=reply
	elif data.has("kind"):reply.call(true,practice_sample,200)
	else:reply.call(true,{"menu":{},"kinds":["pour"]},200)

func practice_counter(tea:bool) -> void:
	var old_count:=sent.size()
	var prior_nodes:int=iso.placed.counter.get_child_count()
	api=self
	grade_request={}
	var sample:=trial(tea)
	sample.recipe.id="house"
	practice_sample={"challenge":sample,"drink":{"more":[],"slot":"berry"},"example":"warm","started":1}
	var hub:=preload("res://scripts/shift_hub.gd").new()
	hub.game=self
	root.add_child(hub)
	hub.set_process(false)
	hub.info=Label.new()
	hub.add_child(hub.info)
	var book:=preload("res://scripts/practice.gd").new()
	hub.add_child(book)
	book.size=Vector2(1600,900)
	book.setup(hub,"manager" if tea else "server")
	assert(book.station_name("pour")=="Make a drink")
	book.options.pour.pressed.emit()
	for i in 3:await process_frame
	var drill=book.drink
	var work:Brew=book.workspace
	assert(work._ready and work._counter==drill.camera and drill.camera.brewing and drill.keep.disabled)
	assert(not work._preview and drill.studio.viewport_3d.own_world_3d)
	assert(drill.counter.get_global_rect().encloses(work.get_global_rect()))
	for p in [work.dial,work.pump,work.cup,work.handle,work.tag]:
		assert(Rect2(Vector2.ZERO,work.size).has_point(p))
	adjust(work,89)
	drill.redo.pressed.emit()
	await process_frame
	await process_frame
	work=book.workspace
	assert(work._temp==78 and drill.keep.disabled and not drill.pours and not grade_request)
	adjust(work,sample.brew.temperatureC)
	var origin:=work.global_position
	if not tea:
		var end:=origin+work.handle+Vector2.DOWN*work._travel*.58
		click(origin+work.handle)
		drag(end)
		click(end,false)
		assert(work._press==58)
		work._process(.5)
	assert(work._stage==Brew.Stage.FILL)
	click(origin+work.pump)
	work._since=Time.get_ticks_msec()-int(sample.target)
	work._started-=int(sample.target)
	click(origin+work.pump,false)
	if tea:
		assert(work._stage==Brew.Stage.STEEP and drill.keep.disabled)
		click(origin+work.tag)
		drag(origin+work.cup)
		work._since=Time.get_ticks_msec()-int(sample.brew.steepMs)
		work._started-=int(sample.brew.steepMs)
		drag(origin+work.tag)
		click(origin+work.tag,false)
	assert(not drill.keep.disabled and not grade_request)
	for row in drill.readings:assert(row.get_theme_color("font_color")==book.GREEN)
	drill.keep.pressed.emit()
	drill.keep.pressed.emit()
	assert(book.busy and grade_request.inputs.size()==1 and grade_request.inputs[0].inputs.size()==4)
	assert(grade_request.roleId==book.role and grade_request.drinkId=="berry")
	grade_reply.call(false,{"error":{"message":"Interrupted"}},0)
	assert(not book.busy and drill.keep.disabled and drill.redo.disabled and "Interrupted" in book.note.text)
	assert(book.again.text=="Retry check" and book.again.visible)
	var first:=grade_request
	grade_request={}
	book.again.pressed.emit()
	assert(grade_request==first)
	grade_reply.call(true,{"success":true,"modifier":8,"matchPercent":100,"outcome":"On target"},200)
	assert(not drill.keep.visible and book.again.visible and "100% match" in book.note.text)
	book.again.pressed.emit()
	await process_frame
	await process_frame
	assert(not is_instance_valid(drill) and not book.drink.pours and book.drink.keep.disabled)
	book.leave()
	await process_frame
	assert(not book.workspace and not book.drink and not book.selection)
	assert(sent.size()==old_count and iso.placed.counter.get_child_count()==prior_nodes)
	hub.queue_free()
	await process_frame

func send_movement(direction:Vector2) -> void:
	assert(direction==Vector2.ZERO)

func send_command(event:String,shift:String,payload:Dictionary) -> String:
	assert(shift=="test" and event=="task.action")
	sent.append(payload.duplicate(true))
	return str(sent.size())

func fountain_in_reach() -> String:
	return "counter"

func trial(tea:bool) -> Dictionary:
	var label:="Black tea" if tea else "House coffee"
	var ml:=240 if tea else 230
	return {"kind":"pour","variant":3,"target":1440 if tea else 1610,"tolerance":320,"timeLimitMs":0,
		"assist":label+" · "+("96°C" if tea else "93°C")+" · %d ml"%ml,
		"brew":{"method":"tea","temperatureC":96,"steepMs":1850} if tea else {"method":"coffee","temperatureC":93,"pressure":58},
		"recipe":{"ml":ml,"phase":0,"drink":label},"mix":{"slots":[0],"parts":[{"label":label,"ml":ml,"msPerMl":6 if tea else 7}]}}

func click(p:Vector2,down:=true) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=down
	event.position=p
	root.push_input(event,true)

func drag(p:Vector2) -> void:
	var event:=InputEventMouseMotion.new()
	event.position=p
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,true)

func adjust(work:Brew,temp:int) -> void:
	click(work.global_position+work.dial)
	var to:=work.global_position+work.dial+Vector2.from_angle(work._angle(temp))*59.*work._scale
	drag(to)
	click(to,false)
	assert(work._temp==temp)

func exercise(tea:bool) -> void:
	var panel:=Round.new()
	root.add_child(panel)
	var test:=trial(tea)
	var stage:={"challenge":test,"actions":["careful"]}
	var task:={"id":"test","ownerRoleId":"server","label":"Drink","challengeKind":"pour","phaseIndex":0,"phaseCount":1,
		"context":{"freePour":true,"drinkLabel":test.recipe.drink},"steps":[stage],"phase":stage,
		"challenge":test,"rivalry":false,"claimedByCharacterId":"worker"}
	panel.setup(self,task)
	panel.fountain.update(.5)
	await process_frame
	await process_frame
	var work:Brew=panel.workspace
	var previous:=sent.size()
	assert(work._ready and panel.pouring and panel.fountain.brewing)
	assert(not panel.fountain.cup.visible)
	if tea:
		await shot("heat")
		adjust(work,89)
		click(work.pump)
		await process_frame
		click(work.pump,false)
		assert(work._stage==Brew.Stage.STEEP)
		click(work.tag)
		drag(work.cup)
		work._since-=210
		click(work.cup,false)
		assert(panel.keep_pour.visible)
		panel.redo_pour.pressed.emit()
		await process_frame
		await process_frame
		assert(not panel.pours and not panel.keep_pour.visible and sent.size()==previous)
		work=panel.workspace
		assert(work._temp==78 and work.machine.body.visible and not work.machine.liquid.visible)
	adjust(work,test.brew.temperatureC)
	if not tea:
		assert(work._stage==Brew.Stage.PRESS)
		click(work.handle)
		var end:=work.handle+Vector2.DOWN*work._travel*.58
		drag(end)
		await shot("press")
		click(end,false)
		assert(work._press==58)
		work._process(.5)
		assert(work.machine.basket.position.x<0.)
	assert(work._stage==Brew.Stage.FILL)
	click(work.pump)
	assert(work._held==Brew.Grip.PUMP)
	work._since-=1120
	work._started-=1120
	work._process(.01)
	assert(work.machine.stream.visible and work.machine.liquid.visible)
	await shot("fill" if tea else "coffee")
	work._since=Time.get_ticks_msec()-int(test.target)
	work._started-=600
	click(work.pump,false)
	if tea:
		assert(work._stage==Brew.Stage.STEEP)
		click(work.tag)
		click(work.tag,false)
		assert(not panel.pours)
		click(work.tag)
		drag(work.cup)
		assert(work._since>=0)
		work._since-=1250
		work._started-=2000
		work._process(.01)
		await shot("tea")
		work._since=Time.get_ticks_msec()-int(test.brew.steepMs)
		drag(work.tag)
		click(work.tag,false)
	assert(panel.pours.size()==1 and panel.keep_pour.visible and sent.size()==previous)
	var steps:Array=panel.pours[0].inputs
	assert(steps[0]==0 and steps[1]==test.brew.temperatureC)
	assert(absi(steps[2]-(1850 if tea else 58))<10 and absi(steps[3]-test.target)<10)
	await shot("tea-ready" if tea else "coffee-ready")
	panel.keep_pour.pressed.emit()
	assert(sent.size()==previous+1 and sent.back().pours[0].inputs==steps)
	panel.free()
	await process_frame

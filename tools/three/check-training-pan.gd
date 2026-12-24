extends "check-world-grill.gd"
## Exercise the practice screen over a live appliance with a customer order.

class Floor extends Control:
	var iso

class Mock extends RefCounted:
	var current_floor
	var current_shift_id:="drill"
	var api
	func post_json(_path,_body,_callback):pass

func sample(id:String,label:String) -> Dictionary:
	return {"practiceBurners":3,"phaseCount":1,"panScale":100,"example":id,
		"challenge":{"kind":"sear","seed":1,"target":2200,"tolerance":120,"variant":0,
			"assist":"Check the temperature.","targetTempF":145,"flipRequired":id=="special",
			"crosshatch":id=="special","grillMarks":"crosshatch" if id=="special" else "none",
			"recipe":{"id":id,"course":1,"name":label,"cut":label,"stageSeconds":220,"protein":"tuna" if id=="special" else "patty"}}}

func click_pan(point:Vector2) -> void:
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.pressed=down
		event.button_index=MOUSE_BUTTON_LEFT
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		event.position=point
		root.push_input(event,true)
		await process_frame

func run() -> void:
	root.size=Vector2i(1600,900)
	var room:=Floor.new()
	room.iso=view
	root.add_child(room)
	room.add_child(view)
	view.size=root.get_visible_rect().size
	frame=snapshot()
	frame.layout.objects=[{"id":"range","definitionId":"range","x":4,"y":3,"rotation":0}]
	frame.incidents=[]
	frame["pass"]=[]
	occupied(6)
	view.eye_level(true)
	await process_frame
	var start:Transform3D=view.lens.global_transform
	var hub:=preload("res://scripts/shift_hub.gd").new()
	root.add_child(hub)
	hub.set_process(false)
	hub.game=Mock.new()
	hub.game.api=Mock.new()
	hub.game.current_floor=room
	hub.info=Label.new()
	hub.info.hide()
	hub.add_child(hub.info)
	var board:=preload("res://scripts/practice.gd").new()
	hub.add_child(board)
	board.setup(hub,"cook")
	board.house_menu={"mains":["special","house","tasting"],"drinks":["soda"],"choices":[
		{"id":"special","label":"Ribeye"},{"id":"house","label":"Burger"},{"id":"tasting","label":"Onion steak"}]}
	board.clear_area()
	board.kind="sear"
	board.heading.text="Grill"
	board.begin(true,sample("special","Ribeye"),200,board.area)
	var grill=board.cooking
	if not grill.camera.active or room.has_meta("overhead_grill") or grill.camera.stage.find_world_3d()==view.viewport_3d.find_world_3d():return fail("Did not isolate the practice stage")
	grill.sync_surface(.5)
	if board.workspace.anchors.size()!=3 or board.workspace.grill[0].position!=1:return fail("Practice slots depend on live pans")
	if not view.grill.live.pan0.root.visible:return fail("Replaced a customer pan")
	var drawer=grill.pans[0].drawer
	assert(not drawer.picked and not view.grill.previews and board.workspace.buttons[0].disabled)
	grill.operate()
	assert(not board.busy)
	await click_pan(drawer.prepared.tuna[0].get_global_rect().get_center())
	assert(drawer.picked and drawer.hand_cut and not board.busy and not board.workspace.buttons[0].disabled)
	await click_pan(board.workspace.buttons[0].get_global_rect().get_center())
	if not board.busy:return fail("Start control did not start the drill")
	grill.started(true,{"panScale":100,"heatedMs":140000},200)
	board.workspace._check_sear()
	assert(board.workspace._last_check.contains("Ready to flip") and board.workspace.buttons[1].disabled)
	board.workspace.flip_button.pressed.emit()
	board.workspace.flip_button.pressed.emit()
	assert(board.workspace.flips==2 and not board.workspace._done and not board.busy)
	var rotate:=InputEventKey.new()
	rotate.keycode=KEY_RIGHT
	rotate.pressed=true
	for i in 9:board.workspace._input(rotate)
	assert(board.workspace.turn_degrees==90.)
	var first=grill.pans[0].preview
	await click_pan(board.workspace.buttons[4].get_global_rect().get_center())
	if not board.busy:return fail("Could not select the next projected practice burner")
	grill.offered(true,sample("house","Burger"),200,1,false)
	drawer=grill.pans[1].drawer
	assert(not drawer.picked and not board.busy and board.workspace.buttons[0].disabled)
	await click_pan(drawer.bins.patty[0].get_global_rect().get_center())
	await click_pan(board.workspace.buttons[0].get_global_rect().get_center())
	assert(board.busy and drawer.picked and not drawer.hand_cut)
	grill.started(true,{"panScale":100,"heatedMs":46000},200)
	assert(not board.workspace.flip_button.visible)
	board.workspace._input(rotate)
	assert(board.workspace.turn_degrees==0.)
	board.workspace._check_sear()
	assert(board.workspace._last_check.contains("145°F") and not board.workspace._last_check.contains("flip"))
	await click_pan(grill.selectors[0].get_global_rect().get_center())
	if grill.focus!=0:return fail("Unable to switch by name")
	assert(board.workspace.flips==2 and board.workspace.buttons[1].disabled)
	await display("practice-grill")
	var practice=grill.camera.grill
	if practice.previews.size()!=2 or not is_equal_approx(practice.previews[first].food.rotation.y,-PI*.5):return fail("Practice lost pan state")
	occupied(1)
	occupied(6)
	if view.grill.previews or view.grill.live.size()!=6 or practice.previews.size()!=2:return fail("Shared burner state")
	for pan in view.grill.live.values():
		if not pan.root.visible:return fail("Training hid a new live pan")
	if not start.is_equal_approx(view.lens.global_transform):return fail("Training moved the player camera")
	for point in board.workspace.anchors:
		if not Rect2(0,0,960,400).has_point(point):return fail("Projected off the training card")
	grill.prepare(sample("special","Ribeye"))
	if practice.previews or view.grill.previews or board.workspace._down_at>=0 or grill.pans[0].drawer.picked:return fail("Reset left hot pans behind")
	grill.exit_station()
	if room.has_meta("overhead_grill") or view.grill.previews or not view.grill.live.pan0.root.visible:return fail("Leaving training lost live pans")
	if not start.is_equal_approx(view.lens.global_transform):return fail("Training did not restore the player camera")
	print("Training camera, three projected burners, two temperatures, rotation, reset and live pan preservation passed")
	quit()

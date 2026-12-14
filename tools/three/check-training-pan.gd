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
			"assist":"Watch for a golden crust.",
			"recipe":{"id":id,"course":1,"name":label,"cut":label,"stageSeconds":220}}}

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
	occupied(1)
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
	if not grill.camera.active or not room.has_meta("overhead_grill"):return fail("Did not bind to the real floor")
	grill.sync_surface(.5)
	if board.workspace.anchors.size()!=3 or board.workspace.grill[0].position!=2:return fail("Burner projection ignored a live pan")
	if not view.grill.live.pan0.root.visible:return fail("Replaced a customer pan")
	await click_pan(board.workspace.buttons[0].get_global_rect().get_center())
	if not board.busy:return fail("Start control did not start the drill")
	grill.started(true,{"panScale":100,"heatedMs":140000},200)
	board.workspace.turn_degrees=74.
	var first=grill.pans[0].preview
	await click_pan(board.workspace.buttons[4].get_global_rect().get_center())
	if not board.busy:return fail("Could not select the next projected practice burner")
	grill.offered(true,sample("house","Burger"),200,1,false)
	grill.started(true,{"panScale":100,"heatedMs":46000},200)
	await click_pan(grill.selectors[0].get_global_rect().get_center())
	if grill.focus!=0:return fail("Unable to switch by name")
	await display("practice-grill")
	if view.grill.previews.size()!=2 or not is_equal_approx(view.grill.previews[first].food.rotation.y,-deg_to_rad(74.)):return fail("Practice lost pan state")
	for point in board.workspace.anchors:
		if not Rect2(0,0,960,400).has_point(point):return fail("Projected off the training card")
	grill.prepare(sample("special","Ribeye"))
	if view.grill.previews.size()!=1 or board.workspace._down_at>=0:return fail("Reset left hot pans behind")
	grill.exit_station()
	if room.has_meta("overhead_grill") or view.grill.previews or not view.grill.live.pan0.root.visible:return fail("Leaving training lost live pans")
	if not start.is_equal_approx(view.lens.global_transform):return fail("Training did not restore the player camera")
	print("Training camera, three projected burners, two temperatures, rotation, reset and live pan preservation passed")
	quit()

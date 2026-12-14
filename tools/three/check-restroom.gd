extends "check-floor-events.gd"

func drag(board,index:int,slot:int) -> void:
	var down:=InputEventMouseButton.new()
	down.button_index=MOUSE_BUTTON_LEFT
	down.pressed=true
	down.position=board.sorting.source(index)
	board._gui_input(down)
	var up:=InputEventMouseButton.new()
	up.button_index=MOUSE_BUTTON_LEFT
	up.position=board.sorting.slots[slot].get_center()
	board._gui_input(up)

func run() -> void:
	root.size=Vector2i(1600,900)
	root.add_child(view)
	view.size=root.get_visible_rect().size
	frame=snapshot()
	frame.layout.restroom={"x":8,"y":0,"sink":{"x":11,"y":3}}
	frame.layout.janitorDock={"x":9,"y":5}
	for y in 4:
		frame.layout.walls.append({"x":7,"y":y,"edge":"east","wallStyleId":"painted-plaster","openingType":"door" if y in [1,2] else "solid"})
	view.update_snapshot(frame)
	var room=view.washroom
	if not room.door or room.opening>0.:return fail("Restroom must start closed")
	view.eye_view=true
	view.lens.position=room.door.global_position+Vector3(-.8,1.5,0)
	room.animate(view,.3)
	if room.opening<1.:return fail("Approach did not open the entrance")
	view.lens.position=Vector3(1.,1.5,1.)
	room.animate(view,.3)
	if room.opening<1.:return fail("Door closed too soon")
	room.animate(view,1.)
	if room.opening>0.:return fail("Door stayed open")
	var guest:=Node3D.new()
	view.room.add_child(guest)
	guest.position=room.door.global_position+Vector3(.5,0,0)
	view.diners.guests.test={"actor":guest}
	room.animate(view,.3)
	view.diners.guests.erase("test")
	guest.free()
	if room.opening<1.:return fail("NPC did not open the entrance")
	room.restock_state({"sanitation":{"stations":[{"key":"restroom-supplies","loss":2}]}})
	if not room.indicator.visible or room.reserve.visible or not room.soap.visible:return fail("Missing low supply cue")
	room.restock_state({"sanitation":{"stations":[{"key":"restroom-supplies","loss":4}]}})
	if room.soap.visible or room.paper.visible or not room.empty.visible:return fail("Missing empty soap cue")
	room.restock_state({})
	if not room.soap.visible or not room.paper.visible or room.indicator.visible:return fail("Did not refill dispensers")
	var board=preload("res://scripts/cleanup_games.gd").new()
	root.add_child(board)
	board.setup({"kind":"restock","seed":3,"target":2,"sequence":[2,0,1],"variant":0,"tolerance":0},0)
	await process_frame
	drag(board,0,0)
	if board.sorting.drops[0]!=-1:return fail("Wrong refill stayed in dispenser")
	drag(board,1,0)
	drag(board,0,2)
	drag(board,2,1)
	if not board._done or board._inputs!=[2,0,1]:return fail("Wrong refill result")
	print("PASS Restroom door, supply levels and dispenser drag matching")
	quit()

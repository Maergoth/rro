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
	create_timer(20.).timeout.connect(quit.bind(1))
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
	if room.taps.size()!=1 or view.mirrors.panes.size()!=1:return fail("One pane per basin")
	var first=view.mirrors.panes[0]
	if first.name!="SilveredGlass" or first.mesh.size!=room.Stand.Glass.GLASS_SIZE:return fail("Fitted mirror")
	if not first.global_position.is_equal_approx(room.taps[0].get_parent().to_global(room.Stand.MOUNT)):return fail("Mirror insert off frame")
	room.restock_state({"serverTime":10,"presences":[{"x":11,"y":3,"washingUntil":20}]})
	if not room.taps[0].visible:return fail("Wash did not open faucet")
	room.restock_state({"serverTime":11,"presences":[{"x":11,"y":3}]})
	if room.taps[0].visible:return fail("Cancelled wash left water on")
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
	if room.opening<1.:return fail("NPC did not open the entrance")
	# Guest trip stops are the centres of the two cells beside the fixtures.
	view.lens.position=room.door.global_position+Vector3(-.25,1.5,.25)
	for z in [-.25,.25]:
		guest.position=room.door.global_position+Vector3(.75,0,z)
		room.animate(view,.5)
		if room.opening>0.:return fail("Passing the occupied restroom opened the door")
	guest.position=room.door.global_position+Vector3(.45,0,.25)
	room.animate(view,.3)
	if room.opening<1.:return fail("NPC could not leave the restroom")
	view.lens.position=room.door.global_position+Vector3(.75,1.5,.25)
	guest.position=room.door.global_position+Vector3(-.6,0,0)
	room.animate(view,.5)
	if room.opening>0.:return fail("First-person occupant lost privacy to passing NPC")
	view.lens.position=room.door.global_position+Vector3(.4,1.5,0)
	room.animate(view,.3)
	if room.opening<1.:return fail("First-person occupant could not leave")
	view.diners.guests.erase("test")
	guest.free()
	room.restock_state({"sanitation":{"stations":[{"key":"restroom-supplies","loss":2}]}})
	if not room.indicator.visible or room.reserve.visible or not room.soap.visible:return fail("Missing low supply cue")
	room.restock_state({"sanitation":{"stations":[{"key":"restroom-supplies","loss":4}]}})
	if room.soap.visible or room.paper.visible or not room.empty.visible:return fail("Missing empty soap cue")
	room.restock_state({})
	if not room.soap.visible or not room.paper.visible or room.indicator.visible:return fail("Did not refill dispensers")
	var stock:={"soap":12,"towels":18,"paper":0,"capacity":24,"cleanliness":64}
	room.restock_state({"sanitation":{"restroom":stock}})
	if not room.pumps[0].global_position.is_equal_approx(Vector3(5.735,.874,1.836)):return fail("Soap pump aim moved")
	if not room.pumps[0].visible or not is_equal_approx(room.soap.scale.y,.5):return fail("Half fill window")
	if room.paper.visible or not room.paper.get_parent().visible:return fail("Empty roll still present or missing holder")
	if not is_equal_approx(room.reserve.scale.y,.75) or not room.indicator.visible or room.empty.visible:return fail("Independent towel supply")
	if not room.splashes[0].visible or room.splashes[0].scale.x>=1.:return fail("Missing splash buildup")
	frame.layout.restroom={"x":0,"y":0,"width":12,"height":4,"sinks":[{"x":1,"y":.75},{"x":3,"y":.75}],
		"sink":{"x":1,"y":.75},"stalls":[{"x":5},{"x":7},{"x":9},{"x":11}]}
	view.update_snapshot(frame)
	if room.taps.size()!=2 or view.mirrors.panes.size()!=2:return fail("Paired basin mirrors")
	var workers:=[{"x":3,"y":.75,"washingUntil":20},{"x":1,"y":.75,"washingUntil":17},{"x":15,"y":2,"washingUntil":60}]
	room.restock_state({"serverTime":15,"presences":workers})
	if not room.taps[0].visible or not room.taps[1].visible:return fail("Simultaneous basin wash")
	room.restock_state({"serverTime":18,"presences":workers})
	if room.taps[0].visible or not room.taps[1].visible:return fail("Wrong sink or timer")
	room.restock_state({"serverTime":20,"presences":workers})
	if room.taps[0].visible or room.taps[1].visible:return fail("Distant wash opened a tap")
	if room.cubicles.size()!=4 or room.dispensers.size()!=6:return fail("Missing cubicles or sinks")
	var levels:={"soap":0,"towels":6,"paper":16,"capacity":24,"cleanliness":0}
	room.restock_state({"sanitation":{"restroom":levels}})
	if room.pumps.size()!=2 or room.rolls.size()!=4 or room.towels.size()!=2:return fail("Missing working dispenser")
	if not room.empty.visible or room.liquids.any(func(item):return item.visible):return fail("Empty soap cartridge")
	for pump in room.pumps:
		if not pump.visible or pump.mesh!=room.pumps[0].mesh:return fail("Inaccessible pump or uncached mesh")
	for sheet in room.rolls:
		if not sheet.visible or not (sheet.scale.z<1. and sheet.scale.z>.65 and sheet.scale.z==sheet.scale.y):return fail("Incorrect paper roll")
	for stack in room.towels:
		if not stack.visible or not is_equal_approx(stack.scale.y,.25):return fail("Towels out of sync")
	var prior:Mesh=room.towels[0].mesh
	room.restock_state({"sanitation":{"restroom":{"soap":24,"towels":24,"paper":24,"capacity":24,"cleanliness":100}}})
	if room.splashes.any(func(item):return item.visible) or room.indicator.visible or room.empty.visible:return fail("Missing cleaned room")
	if prior!=room.towels[0].mesh or room.towels[0].scale.y!=1.:return fail("Stack was not reused")
	view.eye_view=true
	view.lens.position=Vector3(3.6,1.57,.75)
	room.animate(view,.4)
	for i in 4:
		if (room.cubicles[i].get_node("Panel").scale.x>.95)!=(i==1):return fail("Independent stall doors")
	view.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	view.lens.position=Vector3(.36,1.59,1.756)
	view.lens.look_at(Vector3(2.7,1.24,.66))
	room.animate(view,.4)
	await display("flagship-restroom")
	var board=preload("res://scripts/cleanup_games.gd").new()
	root.add_child(board)
	board.setup({"kind":"restock","seed":3,"target":2,"sequence":[2,0,1],"variant":0,"tolerance":0},0)
	board.restroom_levels(stock)
	for i in 3:
		if board.quantity(i)!=stock[board.STOCK_KEYS[board._order[i]]]:return fail("Refill levels mislabelled")
	await process_frame
	drag(board,0,0)
	if board.sorting.drops[0]!=-1:return fail("Wrong refill stayed in dispenser")
	drag(board,1,0)
	if board.quantity(0)!=24:return fail("Fitted refill preview")
	drag(board,0,2)
	drag(board,2,1)
	if not board._done or board._inputs!=[2,0,1]:return fail("Wrong refill result")
	var wash:=preload("res://scripts/wash_station.gd").new()
	root.add_child(wash)
	wash.setup({"kind":"scrub","seed":3,"target":0,"sequence":[80914,82020],"variant":0,"tolerance":0,
		"scrubRadius":32,"surface":"restroom","surfaceName":"Restroom sink"},0)
	wash.restroom_levels(stock)
	if not is_equal_approx(wash.clean_fraction(),.64):return fail("Room started at wrong cleanliness")
	wash.remaining.pop_back()
	if not is_equal_approx(wash.clean_fraction(),.82):return fail("Wrong cleanliness progress")
	wash.remaining.clear()
	if not is_equal_approx(wash.clean_fraction(),1.):return fail("Room not fully cleaned")
	print("PASS Restroom door, supply levels and dispenser drag matching")
	quit()

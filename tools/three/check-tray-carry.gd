extends "check-floor-events.gd"
## Orthographic carriers and camera-mounted trays reuse the same serving meshes.

func run() -> void:
	root.size=Vector2i(1400,850)
	root.add_child(view)
	view.size=root.get_visible_rect().size
	frame=snapshot()
	frame.incidents=[]
	frame["pass"]=[{"taskId":"food","menuId":"house","side":"Fries","quantity":2,
		"plates":[{"ready":true},{"ready":true}],"table":"T1"}]
	var orders:=[{"slot":"house","id":"smash","side":"fries","modifiers":["cheddar"]},{"slot":"special","id":"salmon","side":"salad"}]
	frame["pass"][0].meals=orders
	frame.tasks=[{"activityId":"server-delivery-seat-match","id":"food","challengeKind":"tray","phaseIndex":1,
		"state":"claimed","claimedByCharacterId":"cook","context":{"quantity":2,"seatPlan":{"sides":["Fries","Salad"]}}},
		{"activityId":"server-delivery-seat-match","id":"glass","challengeKind":"tray","phaseIndex":0,
		"state":"claimed","claimedByCharacterId":"host","context":{"drinkOnly":true,"drinkCarried":true,"drinkId":"orange"}}]
	frame.presences=[]
	for id in ["cook","host"]:
		frame.presences.append({"name":"Leigh" if id=="cook" else "Sid","characterId":id,"x":6.0 if id=="cook" else 8.4,"y":7.9,
			"outfit":"casual","primaryColor":"#487a78" if id=="cook" else "#a95a3e","secondaryColor":"#f7c586",
			"directionX":.37,"directionY":1.,"kind":"employee","roleId":"server"})
	view.update_snapshot(frame)
	view.focus=Vector3(3.65,.81,3.95)
	view.zoom=.31
	view.refresh_camera()
	await display("career-tray-carry")
	var cook:Dictionary=view.actors.cook
	var host:Dictionary=view.actors.host
	if cook.serving.get_child_count()!=2 or host.serving.get_child_count()!=1:return fail("Wrong tray contents")
	for i in 2:
		if cook.serving.get_child(i).mesh!=view.serving_trays.serving(orders[i]):return fail("Tray changed a guest's meal")
	if view.events.props.has("plate0"):return fail("Loaded food still on pass")
	var original:int=host.serving.get_instance_id()
	view.update_snapshot(frame)
	if host.serving.get_instance_id()!=original:return fail("Tray was rebuilt")
	view.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	view.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	view.lens.near=.035
	view.lens.fov=73.
	view.lens.position=Vector3(4.2,1.31,3.95)
	view.lens.rotation=Vector3(-.24,0,0)
	host.actor.hide()
	await display("career-tray-eye")
	if host.serving.get_parent()!=view.lens:return fail("Missing first-person drink")
	frame.tasks[1].state="open"
	frame.tasks[1].context.erase("drinkCarried")
	frame.tasks[0].phaseIndex=0
	view.update_snapshot(frame)
	if cook.has("serving") or host.has("serving"):return fail("Tray not cleared after return")
	for i in 2:
		if view.events.props["plate"+str(i)].mesh!=view.serving_trays.serving(orders[i]):return fail("Wrong meal after return to the pass")
	frame["pass"][0].plates[0].ready=false
	frame.tasks[1].context.drinks=[{"id":"orange"},{"id":"latte"}]
	frame.tasks[1].state="claimed"
	frame.tasks[1].context.drinkCarried=true
	view.update_snapshot(frame)
	if view.events.props.has("plate1") or view.events.props.plate0.mesh!=view.serving_trays.serving(orders[1]):return fail("Wrong member of a partial order")
	if host.serving.get_child_count()!=2 or host.serving.get_child(1).mesh!=view.serving_trays._glass("latte"):return fail("Lost drink type on tray")
	await process_frame
	frame.presences=[]
	view.update_snapshot(frame)
	if view.lens.get_node_or_null("ServingTray"):return fail("Orphaned camera prop")
	print("PASS Pickup, hot trays, two different sides, first person, reload, release and disconnect")
	quit()

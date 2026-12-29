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
	if not _guest_handoff(host):return fail("Drink did not travel from the runner's tray to the guest's place")
	for i in 2:
		if cook.serving.get_child(i).mesh!=view.serving_trays.serving(orders[i]):return fail("Tray changed a guest's meal")
	if view.events.props.has("plate0"):return fail("Loaded food still on pass")
	var original:int=host.serving.get_instance_id()
	view.update_snapshot(frame)
	if host.serving.get_instance_id()!=original:return fail("Tray was rebuilt")
	frame.tasks[0].context.handedOut=[1,0]
	view.update_snapshot(frame)
	if cook.serving.get_child_count()!=1 or cook.serving.get_child(0).mesh!=view.serving_trays.serving(orders[1]):return fail("Served meal still on tray")
	frame.tasks[0].context.erase("handedOut")
	view.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	view.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	view.lens.near=.035
	view.lens.fov=73.
	view.lens.position=Vector3(4.2,1.31,3.95)
	view.lens.rotation=Vector3(-.24,0,0)
	host.actor.hide()
	await display("career-tray-eye")
	if host.serving.get_parent()!=view.lens:return fail("Missing first-person drink")
	if not level_carry(view,"host"):return fail("Looking around tipped the drink or moved it out of the server's hands")
	var held:Dictionary=frame.tasks[1].duplicate(true)
	var berry:={"id":"berry","glass":"rocks","color":"b9386a","iceScoops":1,"modifiers":[],"garnish":"lime"}
	held.phaseIndex=1
	held.context.merge({"drinks":[berry],"traySize":"","freePour":true,"looseBar":true,
		"drinkRun":held.id,"trayPositions":[252*1024+540]},true)
	frame.tasks[1]=held
	view.update_snapshot(frame)
	view.lens.rotation=Vector3.ZERO
	view.serving_trays.pose(view,host)
	if host.serving.mesh or host.serving.get_child_count()!=1:return fail("Hand pickup created a phantom tray or glass")
	var cup:MeshInstance3D=host.serving.get_child(0)
	if cup.mesh!=preload("res://scripts/bar_glass.gd").make(view.serving_trays,berry,6):return fail("Hand pickup lost the bar glass")
	for i in 8:
		if not view.lens.is_position_in_frustum(cup.global_transform*cup.get_aabb().get_endpoint(i)):return fail("Handheld glass clipped at level eye")
	host.actor.show()
	for i in 8:
		host.stride=i/8.
		host.weight=1.
		host.actor.pose(1,host.stride*TAU,host.weight)
		view.serving_trays.pose(view,host)
		var wrist:Vector3=host.actor.rig.get_bone_global_pose(host.actor.bind.Hand_R[0]).origin
		var hand:Vector3=host.actor.rig.to_global(wrist)
		if hand.distance_to(cup.global_position)>.16 or cup.global_position.y-host.actor.global_position.y<1.1:
			return fail("Remote handheld glass lost its grip or clipped the counter")
	host.weight=0.
	host.actor.hide()
	held.context={"drinkOnly":true,"drinkCarried":true,"drinkId":"orange"}
	held.phaseIndex=0
	view.update_snapshot(frame)
	host.actor.show()
	view.serving_trays.pose(view,host)
	if host.serving.get_parent()!=host.actor or not host.serving.rotation.is_zero_approx():return fail("First-person orientation leaked into the runner pose")
	cook.actor.hide()
	if not level_carry(view,"cook"):return fail("Looking around tipped the meal")
	cook.actor.show()
	host.actor.hide()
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
	var first:Dictionary=frame.tasks[1]
	first.createdAt=1
	first.phaseIndex=1
	first.context.freePour=true
	first.context.drinkRun="round"
	var second:Dictionary=first.duplicate(true)
	second.id="another"
	second.createdAt=2
	second.context.drinks=[{"id":"latte","temperature":"iced","modifiers":["vanilla"]},{"id":"water"}]
	second.phaseIndex=0
	second.context.drinkCarried=false
	frame.tasks.append(second)
	view.update_snapshot(frame)
	if host.serving.get_child_count()!=2:return fail("Staged drinks appeared before loading")
	second.phaseIndex=1
	second.context.drinkCarried=true
	second.claimedByCharacterId="cook"
	view.update_snapshot(frame)
	var iced:=view.serving_trays._glass("latte",["vanilla"],"iced")
	if host.serving.get_child_count()!=2 or cook.serving.get_child(0).mesh!=iced:return fail("Pours crossed workers")
	second.claimedByCharacterId="host"
	view.update_snapshot(frame)
	if host.serving.get_child_count()!=4 or host.serving.get_child(2).mesh!=iced:return fail("Lost a recipe when combining pours")
	if first.context.drinks.size()!=2 or first.context.has("handedOut"):return fail("Tray modified a delivery ticket")
	original=host.serving.get_instance_id()
	frame.tasks.reverse()
	view.update_snapshot(frame)
	if host.serving.get_instance_id()!=original:return fail("Ticket priority rearranged the tray")
	second.context.handedOut=[0,3]
	view.update_snapshot(frame)
	if host.serving.get_child_count()!=3 or host.serving.get_child(2).mesh!=iced:return fail("Later handoff removed the wrong drink")
	first.context.handedOut=[1,0]
	view.update_snapshot(frame)
	if host.serving.get_child_count()!=2 or host.serving.get_child(0).mesh!=view.serving_trays._glass("latte"):return fail("Handoffs crossed orders")
	first.state="completed"
	view.update_snapshot(frame)
	if host.serving.get_child_count()!=1 or host.serving.get_child(0).mesh!=iced:return fail("Serving one ticket cleared another")
	second.context.handedOut=[2,3]
	view.update_snapshot(frame)
	if host.has("serving"):return fail("Empty drink tray still in hand")
	second.context.erase("handedOut")
	first.state="claimed"
	first.context.erase("handedOut")
	view.update_snapshot(frame)
	frame.tasks.erase(second)
	view.update_snapshot(frame)
	if host.serving.get_child_count()!=2:return fail("Removed order left glasses on the tray")
	first.context.drinks[1]={"id":"water"}
	view.update_snapshot(frame)
	if host.serving.get_child(1).mesh!=view.serving_trays._glass("water"):return fail("Replacement pour used an old recipe")
	second.context.drinks=[]
	for i in 6:second.context.drinks.append({"id":"water"})
	frame.tasks.append(second)
	view.update_snapshot(frame)
	if host.serving.get_child_count()!=8:return fail("Lost glasses on a full tray")
	if not level_carry(view,"host"):return fail("Looking around tipped a mixed drink run")
	first.state="completed"
	var wine:={"id":"red-wine","glass":"wine","color":"8b1c33"}
	second.context={"drinkOnly":true,"drinkCarried":true,"barGlass":true,"drinks":[wine]}
	view.update_snapshot(frame)
	if host.serving.get_child_count()!=1 or host.serving.get_child(0).mesh!=preload("res://scripts/bar_glass.gd").make(view.serving_trays,wine,6):
		return fail("Single bar order lost its glass")
	await process_frame
	frame.presences=[]
	view.update_snapshot(frame)
	if view.lens.get_node_or_null("ServingTray"):return fail("Orphaned camera prop")
	print("PASS Pickup, hot trays, sides, mixed drink runs, partial handoffs, first person, reload, release and disconnect")
	quit()

static func level_carry(iso,id:String) -> bool:
	# The HUD applies mouse motion after the room pose. Check the same frame.
	var lens:Camera3D=iso.lens
	var hud:=preload("res://scripts/floor_hud.gd").new()
	var floor:=preload("res://scripts/restaurant_floor.gd").new()
	hud.add_child(hud.face_name)
	hud.add_child(hud.crew_caption)
	hud.add_child(floor)
	hud.room=floor
	floor.iso=iso
	hud.equipment=iso.equipment
	floor.local_id=id
	floor.motion.position=Vector2(lens.position.x,lens.position.z)*2.
	var tray:Node3D=iso.actors[id].serving
	var origin:=Vector3.ZERO
	var ok:=true
	for look in [Vector3.ZERO,Vector3(-1.35,1.7,0.),Vector3(1.23,-2.6,0.),Vector3(-.66,.23,0.)]:
		floor.look_pitch=look.x
		floor.look_yaw=look.y
		hud._eye()
		if not tray.global_basis.y.normalized().is_equal_approx(Vector3.UP):ok=false
		var offset:Vector3=(tray.global_position-lens.global_position).rotated(Vector3.UP,-look.y)
		if look==Vector3.ZERO:origin=offset
		if origin.distance_to(offset)>.0001 or offset.y>=0. or offset.z>=0.:ok=false
		for item in tray.get_children():
			if not item.global_basis.y.normalized().is_equal_approx(Vector3.UP):ok=false
	hud.free()
	return ok

func _guest_handoff(host:Dictionary) -> bool:
	var guest:=preload("res://scripts/guest_view.gd").new()
	view.add_child(guest)
	guest.set_process(false)
	guest.view=view
	guest.room={"visits_blocked":true}
	guest.add_child(guest.face_name)
	guest.add_child(guest.attention)
	guest.add_child(guest.reply)
	view.room.add_child(guest.setting)
	guest.setting.add_child(guest.glass)
	guest.setting.add_child(guest.plate)
	var start:Vector3=host.serving.get_child(0).global_position
	var end:=start+Vector3(.07,-.176,.12)
	guest.glass.global_position=end
	guest.carrier={"actor":host.actor,"item":host.serving.get_child(0),"from":start}
	guest._deliver(guest.glass)
	var ok:bool=guest.handoff.get("runner")==host.actor and guest.glass.global_position.is_equal_approx(start)
	guest._process(.22)
	ok=ok and guest.glass.global_position.distance_to(start)>.01 and guest.glass.global_position.distance_to(end)>.01
	guest._process(.4)
	ok=ok and guest.handoff.is_empty() and guest.glass.global_position.is_equal_approx(end)
	guest.setting.free()
	guest.free()
	return ok

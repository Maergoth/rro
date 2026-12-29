extends "check-host-floor.gd"
## Host-station and face-hover checks against the release's own HUD.
var label:=OS.get_environment("RRO_HUD_LABEL")
var directory:=OS.get_environment("RRO_HUD_UPDATE")
var link:=preload("res://scripts/realtime_client.gd").new()
var restock:=false
var rendered:=DisplayServer.get_name()!="headless"

func _initialize() -> void:
	root.unfocusable=true
	root.gui_disable_input=true
	if directory.is_empty() or label.is_empty():
		quit(1)
		return
	if rendered:
		root.position=Vector2i(-25000,-25000)
		if not root.unfocusable or root.position.x>-10000 or RenderingServer.get_current_rendering_driver_name()!="vulkan":
			quit(1)
			return
	run.call_deferred()

func failed(msg:String) -> void:
	push_error(msg)
	quit(1)

func send_movement(direction:Vector2) -> void:
	assert(direction==Vector2.ZERO)

func verify_window() -> void:
	if not root.unfocusable or root.position.x>-10000 or Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		failed("Window guard failed, unfocusable %s, position %s, input %d"%[root.unfocusable,root.position,Input.mouse_mode])

func simulate_pointer() -> void:
	# An unfocusable window can receive an application-focus event during
	# network or screenshot waits. Only enable aim inside the simulated HUD.
	assert(preload("res://scripts/pointer_capture.gd").simulated(hud))
	if not hud.app_active:print("Resumed simulated HUD focus")
	hud.app_active=true
	assert(not hud.input_blocked())

func shot(name:String) -> void:
	if not rendered:return
	for i in 8:await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(directory.path_join(label+"-"+name+".png"))==OK)

func counter(id:String,blocked:bool) -> void:
	approach("host-stand")
	for i in 4:await process_frame
	var plan:=hud.picker.get_node("HostFloor") as HostFloor
	assert(plan.tables[id].blocked!=blocked and hud.get_global_rect().encloses(plan.get_global_rect()))
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=plan._hitboxes[id].get_center()
	event.pressed=true
	plan._gui_input(event)
	for i in 4:await process_frame
	var toggle:=hud.picker.find_child("HostBlock",true,false) as Button
	assert(plan.selected==id and not toggle.disabled and toggle.is_visible_in_tree())
	assert(hud.get_global_rect().encloses(toggle.get_global_rect()))
	if not blocked:await shot("host")
	toggle.pressed.emit()
	while latest_snapshot.hostStand.floorTables.filter(func(t):return t.tableObjectId==id)[0].blocked!=blocked:await process_frame
	hud._close_picker()
	room.set_snapshot(latest_snapshot)
	hud.refresh(latest_snapshot)
	await process_frame

func check_people(key:String) -> void:
	var view:=room.iso
	# Development spreads new diners and coworkers across several frames.
	# Keep the real room running until the target models exist.
	for i in 600:
		if view.diners.guests.has(key) and not view.coworkers.crew.is_empty():break
		await process_frame
	assert(view.diners.guests.has(key),"Waiting for seated guest "+key)
	view.set_process(false)
	hud.set_process(false)
	for i in 130:view.diners.animate(view,.1)
	var guest:Dictionary=view.diners.guests[key]
	var found:bool=await check_face(guest,"guest")
	assert(found,"No view of the diner")
	for worker_id in view.coworkers.crew:
		var worker:Dictionary=view.coworkers.crew[worker_id]
		if not await check_face(worker,"crew"):continue
		assert(latest_snapshot.dutySlots.any(func(slot):return slot.id==worker_id and slot.npc.name==worker.display_name))
		return
	failed("Could not aim at a coworker")

func check_face(person:Dictionary,kind:String) -> bool:
	simulate_pointer()
	var face:Transform3D=hud.face_name.head_pose(person.actor)
	var focus:Vector3=face*Vector3(0.,1.615,.12)
	# Prefer an aisle at an angle to the table so the other diner's hair
	# doesn't cover the view. Keep the actual eye height and name ray.
	var places:=[]
	for cell in room.iso.coworkers.cells:
		var pos:=Vector2(cell)+Vector2(.5,.5)
		var ray:=focus-Vector3(pos.x*.5,preload("res://scripts/local_walk.gd").EYE,pos.y*.5)
		var dot:=face.basis.z.dot(-ray.normalized())
		if dot<.4 or ray.length()>2.5:continue
		places.append({"pos":pos,"ray":ray,"cost":absf(dot-.72)+absf(ray.length()-1.14)})
	places.sort_custom(func(a,b):return a.cost<b.cost)
	for spot in places:
		room.motion.position=spot.pos
		room.look_yaw=atan2(-spot.ray.x,-spot.ray.z)
		room.look_pitch=asin(spot.ray.normalized().y)
		hud._process(.016)
		if not hud.face_name.visible or hud.face_name.target!=person.actor:continue
		var name:=hud.face_name.text
		print("Hovered ",kind," ",name)
		assert(hud.get_global_rect().encloses(hud.face_name.get_global_rect()))
		if label.begins_with("updated") or kind=="crew":
			assert(name==person.display_name and name not in ["","Customer","NPC"])
		await shot(kind)
		hud.face_name.hide()
		return true
	return false

func check_garage(vehicle:String) -> void:
	var request:=HTTPRequest.new()
	root.add_child(request)
	var headers:=PackedStringArray(["Content-Type: application/json","Authorization: Bearer "+OS.get_environment("RRO_TEST_TOKEN")])
	var url:=OS.get_environment("RRO_TEST_URL")+"/v1/character/garage"
	var sent_code:=request.request(url,headers,HTTPClient.METHOD_POST,JSON.stringify({"action":"view"}))
	assert(sent_code==OK)
	var result:Array=await request.request_completed
	assert(result[1]==200)
	var cars:Dictionary=JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8())
	assert(cars.items.any(func(c):return c.sku==vehicle and c.bay=="personal"))
	request.queue_free()
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("garage.json")))
	var city:=preload("res://scripts/city_neighborhood.gd").new()
	root.add_child(city)
	var terrain:=preload("res://scripts/city_terrain.gd").new()
	city.configure(data.project,data.trip,data.houses,terrain,preload("res://scripts/city_venue.gd").plan(data.trip))
	city.sync_homes(data.saved)
	city.stream(Vector2(data.plot.centerX,data.plot.centerZ))
	var tour=city.tours[data.plot.id]
	var outside:Vector2=tour.point(Vector2(4.,18.))
	city.stream(outside)
	city.gallery=tour.base
	assert(tour.rooms[0].dressing.has_node("GarageDoor"))
	var inside:Vector2=tour.point(Vector2(4.,7.))
	var p:=outside
	for goal:Vector2 in [inside,outside]:
		var step:=(goal-p)/120.
		for i in 120:p=city.walk(p,step)
		assert(p.distance_to(goal)<.05,"Saved garage door blocks the owner")
	print("Retained vehicle and garage access ",vehicle)
	city.free()
	await process_frame

func run() -> void:
	create_timer(60.).timeout.connect(quit.bind(1))
	var config:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("shift.json")))
	var area:=Vector2i(800,450) if label.ends_with("800x450") else Vector2i(3840,2160)
	var profile:=OS.get_environment("APPDATA").simplify_path()+"/"
	assert(OS.get_user_data_dir().simplify_path().begins_with(profile))
	var marker:="user://host-upgrade.txt"
	var identity:=str(area)+" "+str(config.me)
	if label.begins_with("package"):
		assert(not FileAccess.file_exists(marker))
		var file:=FileAccess.open(marker,FileAccess.WRITE)
		file.store_string(identity)
		file.close()
	else:assert(FileAccess.get_file_as_string(marker)==identity)
	root.content_scale_size=area
	root.size=area
	if rendered:
		root.unfocusable=true
		root.position=Vector2i(-25000,-25000)
		process_frame.connect(verify_window)
		verify_window()
	await check_garage(config.vehicle)
	current_shift_id=config.id
	current_role_id="host-busser"
	root.add_child(link)
	link.realtime_error.connect(failed)
	link.command_rejected.connect(func(_id:String,why:String):failed(why))
	link.command_acknowledged.connect(func(_id:String,result:Dictionary):restock=result.get("restroomService",false))
	link.snapshot_received.connect(func(data:Dictionary):latest_snapshot=data)
	link.connect_world(OS.get_environment("RRO_TEST_URL"),OS.get_environment("RRO_TEST_TOKEN"))
	link.subscribe(current_shift_id)
	while not latest_snapshot:await process_frame
	await prepare_floor(latest_snapshot,config.furniture,config.me)
	realtime=link
	for i in 4:await process_frame
	assert(hud.size==Vector2(area))
	assert(latest_snapshot.shift.state=="open")
	var id:String=latest_snapshot.hostStand.floorTables.filter(func(t):return not t.held and not t.blocked).back().tableObjectId
	for block in [true,false]:await counter(id,block)
	print("Blocked and reopened ",id)
	await check_people(config.party+"/0")
	print("CHECK SINK")
	var sink:Dictionary=latest_snapshot.layout.restroom.sink
	while not latest_snapshot.presences.any(func(p):return p.characterId==config.me and p.x==sink.x and p.y==sink.y):await process_frame
	var stock:Dictionary=latest_snapshot.sanitation.restroom
	assert(stock==config.left)
	room.set_snapshot(latest_snapshot)
	hud.refresh(latest_snapshot)
	simulate_pointer()
	var basin:Dictionary=hud.events.filter(func(e):return e.key=="restroom")[0]
	var pump:Vector3=room.iso.washroom.pumps[basin.basin].global_position+Vector3.UP*.12
	for cell in room.iso.coworkers.cells:
		room.motion.position=Vector2(cell)+Vector2(.5,.5)
		if not hud._in_reach(basin):continue
		var ray:=pump-Vector3(room.motion.position.x*.5,preload("res://scripts/local_walk.gd").EYE,room.motion.position.y*.5)
		room.look_yaw=atan2(-ray.x,-ray.z)
		room.look_pitch=asin(ray.normalized().y)
		hud._process(.016)
		if hud.focus.get("upkeep")=="restroom-supplies":break
	var supplies:Dictionary=hud.focus
	if not supplies.has("upkeep"):
		failed("Could not reach the soap pump. Aim %s, hint %s, blocked %s"%[supplies.get("key","none"),hud.info.text,hud.input_blocked()])
		return
	assert(supplies.upkeep=="restroom-supplies" and "Soap 7" in supplies.title and "Paper 8" in supplies.title)
	assert(hud.info.visible and supplies.title in hud.info.text)
	await shot("pump")
	print("Retained stock ",supplies.title," clean ",stock.cleanliness)
	if label=="updated-3840x2160":
		hud._select(supplies)
		while not restock:await process_frame
		print("Supply task accepted")
	var socket:=link.socket
	link.close()
	for i in 100:
		if socket.get_ready_state()!=WebSocketPeer.STATE_CLOSING:break
		socket.poll()
		await process_frame
	print("HOST PASS")
	quit()

extends "check-city-client.gd"
## The only out-of-band synchronization here is to sequence the steps.
## Door locks, identity, pose and seat use come from the ordinary API.
var role:=OS.get_environment("PAIR_ROLE")
var shared:=OS.get_environment("PAIR_DIR")
var host:=OS.get_environment("PAIR_HOST")
var guest:=OS.get_environment("PAIR_GUEST")
var lot_id:=OS.get_environment("PAIR_LOT")
var address:=OS.get_environment("PAIR_ADDRESS")
var again:=OS.get_environment("PAIR_RETURN")=="1"

func signal_peer(label:String) -> void:
	var flag:=FileAccess.open(shared.path_join(label),FileAccess.WRITE)
	flag.close()

func wait_for(label:String) -> void:
	while not FileAccess.file_exists(shared.path_join(label)):await process_frame

func send_pose(city) -> void:
	while city.reporting:await process_frame
	city.report()
	await city.received

func boot_pair() -> void:
	assert(DisplayServer.get_name()=="headless")
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	game.load_bootstrap()
	while not is_instance_valid(game.city) or game.city.pending:await process_frame
	var city=game.city
	assert(city.connected,city.notice.text)
	var home:Dictionary=city.homes[0]
	print(address," ",role," reconnect ",again," at ",city.player," height ",city.district.gallery)
	assert(home.address==address and home.mine==(role=="host"))

func run() -> void:
	await boot_pair()
	var city=game.city
	var district=city.district
	var home:Dictionary=city.homes[0]
	var tower:bool=home.get("tower",false)
	if again and tower:
		assert(not home.accessible and not home.has("layout") and not district.tours.has(lot_id))
		var landing=district.active[lot_id].apartments_by_id[lot_id].point(0.,.85)
		assert(city.player.distance_to(landing)<.02,"Reconnected behind the locked door")
		assert(not walk(city,landing+Vector2.UP*1.6))
		signal_peer("done")
	else:
		var tour=district.tours[lot_id]
		assert(home.accessible and tour.rooms.size()==(1 if tower else 2))
		if again:
			await complete_climb(city,tour)
			signal_peer("done")
		elif role=="host":
			assert(city.visiting()==home.siteId)
			signal_peer("ready")
			if tower:await watch_turn(city)
			await wait_for("inside")
			while not city.peers.others.has(guest):await process_frame
			if tower:await desk_seat(city,tour)
			else:signal_peer("seen")
			await verify_edit(city,tour,home)
			signal_peer("updated")
			await wait_for("done")
		else:
			await wait_for("ready")
			assert(city.player.distance_to(tour.door+Vector2.DOWN*.7)<.02,str(tour.door))
			if tower:await reverse_stair(city,tour)
			for i in 24:district.tick(city.player,.02,city.camera)
			assert(walk(city,tour.door+Vector2.UP*.75))
			assert(city.visiting()==home.siteId)
			await send_pose(city)
			signal_peer("inside")
			if tower:await see_seat(city,tour)
			else:await wait_for("seen")
			print("HOME_EDIT_NOW")
			await verify_edit(city,tour,home)
			await wait_for("updated")
			if not tower:await start_climb(city,district.tours[lot_id])
			await send_pose(city)
			print("HOME_DROP_NOW")
			while true:await process_frame
	print(role," complete")
	await finish()

func watch_turn(city) -> void:
	await wait_for("turn")
	var core=city.district.active[lot_id]
	var stair=core.apartments_by_id[lot_id]
	var expected:float=core.position.y+3.*stair.RISE
	var corner:Vector2=stair.point(-.78,stair.TURN+.62)
	for i in 360:
		var peer:Dictionary=city.peers.others.get(guest,{})
		if peer.has("body") and peer.point.distance_to(corner)<.08 and absf(peer.height-expected)<.08:
			signal_peer("seen-turn")
			return
		await process_frame
	assert(false,"Host lost the guest on the stair turn")

func reverse_stair(city,tour) -> void:
	var core=city.district.active[lot_id]
	var stair=core.apartments_by_id[lot_id]
	var turn:float=stair.TURN+.62
	var route:=[stair.point(0.,.85),stair.point(-.78,.85),stair.point(-.78,turn),
		stair.point(.78,turn),stair.point(.78,.85),stair.point(0.,.85)]
	var start:=route.slice(0,3)
	for p in start:assert(tower_step(city,p))
	await send_pose(city)
	signal_peer("turn")
	await wait_for("seen-turn")
	start.reverse()
	for p in start:assert(tower_step(city,p))
	for p in route:assert(tower_step(city,p))
	assert(await tower_landing(city,lot_id,2))
	route.reverse()
	for p in route:assert(tower_step(city,p))
	assert(city.district.active[lot_id]==core and city.district.tours[lot_id]==tour)
	assert(absf(city.district.gallery-core.position.y-2.*stair.RISE)<.02)
	print("Observed public stair turn, reversal and return")

func verify_edit(city,tour,home:Dictionary) -> void:
	var before:int=tour.rooms[0].placements.size()
	var core=city.district.active[lot_id]
	var next=city.district.tours.get(lot_id+"/2")
	while city.district.tours.get(lot_id)==tour:
		assert(city.visiting()==home.siteId,"Lost the occupied address during an edit")
		await process_frame
	assert(city.visiting()==home.siteId,"Room unloaded under an occupant during an edit")
	var after=city.district.tours[lot_id]
	assert(after.rooms[0].placements.size()==before-1 and after.resident.version!=home.version)
	if next:
		assert(city.district.active[lot_id]==core and city.district.tours.get(lot_id+"/2")==next)
	print(role," updated in place")

func aim_item(city,layer,definition:String) -> Node3D:
	var item:Dictionary=layer.draft.plan.objects.filter(func(p):return p.definitionId==definition).front()
	city.update_camera()
	var target:Vector3=layer.room.to_global(layer.targets[item.id].get_center())
	var v:Vector3=target-city.camera.global_position
	city.aim=-Vector2.UP.angle_to(Vector2(v.x,v.z))
	city.tilt=atan2(v.y,Vector2(v.x,v.z).length())
	city.update_camera()
	return layer.placements[item.id].model

func desk_seat(city,tour) -> void:
	assert(walk(city,tour.point(Vector2(5.5,4.5))))
	aim_item(city,tour.rooms[0],"chair")
	assert(city.furniture.target().get("kind")=="chair")
	key(KEY_E)
	while city.pending:await process_frame
	assert(city.furniture.seated,city.notice.text)

func see_seat(city,tour) -> void:
	while true:
		var peer:Dictionary=city.peers.others.get(host,{})
		if peer.get("home_pose",{}).get("kind")=="sit" and peer.has("body"):
			var chair:Node3D=tour.rooms[0].placements[peer.home_pose.objectId].model
			if peer.node.global_position.distance_to(chair.global_position)<.35:break
		await process_frame
	print("Observed occupied desk chair")

func step_stair(city,shaft,distance:float) -> void:
	var delta:=Vector2.UP.rotated(-shaft.facing)*distance
	city.player=city.district.walk(city.player,delta)
	city.aim+=city.district.turn_delta
	city.district.turn_delta=0.

func start_climb(city,tour) -> void:
	var shaft=tour.rooms[0].stairs
	var center:=Vector2(tour.rooms[0].draft.steps.get_center())
	assert(walk(city,tour.point(center+Vector2(.5,2.5))))
	assert(walk(city,tour.point(center+Vector2(.5,1.5))))
	for i in 41:
		step_stair(city,shaft,.05)
		if i%5==0:await process_frame
	assert(shaft.walking() and absf(shaft.progress-.5)<.05)
	print("Interrupted private climb ",city.player," height ",city.district.gallery)

func complete_climb(city,tour) -> void:
	var shaft=tour.rooms[0].stairs
	assert(shaft.walking() and absf(shaft.progress-.5)<.05,"Lost the stair path after reconnect")
	var last:float=city.district.gallery
	step_stair(city,shaft,-.05)
	assert(city.district.gallery<last)
	for i in 60:
		if not shaft.walking():break
		step_stair(city,shaft,.05)
		if i%5==0:await process_frame
	assert(not shaft.walking() and absf(city.district.gallery-tour.base-tour.HEIGHT)<.01)
	assert(walk(city,tour.point(Vector2(tour.rooms[0].draft.steps.get_center())+Vector2(-.5,2.5))))
	await send_pose(city)

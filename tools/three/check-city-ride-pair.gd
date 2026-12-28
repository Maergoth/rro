extends "check-city-client.gd"
## One half of the headless pair. Coordination files only sequence actions.
## World state always comes from the ordinary clients and local server.
var role:=OS.get_environment("PAIR_ROLE")
var scenario:=OS.get_environment("PAIR_CASE")
var shared:=OS.get_environment("PAIR_DIR")
var driver_id:=OS.get_environment("PAIR_DRIVER")

func step(label:String) -> void:
	print(role," ",scenario," ",label)

func signal_peer(label:String) -> void:
	var flag:=FileAccess.open(shared.path_join(label),FileAccess.WRITE)
	flag.close()

func wait_for(label:String) -> void:
	while not FileAccess.file_exists(shared.path_join(label)):await process_frame

func check_ride(city) -> void:
	assert(DisplayServer.get_name()=="headless" and city.connected)
	var pickup:Vector2=city.player
	var own:Vector2=city.car.center
	step("connected")
	if OS.get_environment("PAIR_RECONNECT"):
		assert(not city.driving() and not city.ride.driver_id and not city.ride.seat)
		await saved(city)
	elif role=="driver":await drive_pair(city,own)
	else:await passenger(city,pickup,own)
	step("complete")
	await finish()

func drive_pair(city,origin:Vector2) -> void:
	assert(city.car.near_door(city.player))
	city.interact()
	while city.pending:await process_frame
	assert(city.driving() and city.driver_seat,city.notice.text)
	var eye:Vector3=city.car.to_local(city.camera.global_position)
	assert(eye.x<-.21 and eye.y>1.,str(eye))
	step("driving")
	while not city.ride.applicant:await process_frame
	assert(city.ride.applicant=="AJones")
	key(KEY_Y)
	await wait_for("seated")
	assert(city.ride.companion=="AJones" and city.driving())
	step("passenger seated")
	if scenario=="flood":
		city.car.speed=12.
		for i in 120:
			city.car.drive(Vector2.UP,false,1./120.)
			if city.car.incident:break
		assert(city.car.incident.get("flood",false))
		city.report_impact()
		while city.pending:await process_frame
		assert(not city.driving() and city.vehicle.damage==100 and city.notice.text.contains("Towed") and city.notice.text.contains("Repair"),city.notice.text)
		assert(city.player.distance_to(city.car.center)<15. and not city.district.ground.water_at(city.player))
		step("towed to Relay")
	else:
		if scenario=="impact":
			city.car.speed=12.
			for i in 36:
				city.car.drive(Vector2.UP,false,1./120.)
				if city.car.incident:break
			assert(city.car.incident and not city.car.incident.flood)
			city.report_impact()
			while city.pending:await process_frame
			assert(city.vehicle.damage>0 and city.driving(),city.notice.text)
			step("collision confirmed")
		else:
			for i in 36:city.car.drive(Vector2.UP,false,.016)
			for i in 24:city.car.drive(Vector2.ZERO,true,.016)
		assert(origin.distance_to(city.car.center)>.2)
		await wait_for("moving")
		if scenario=="driver-drop":
			await cut()
			return
		if scenario=="passenger-drop":
			while city.ride.companion:await process_frame
			assert(city.driving() and city.driver_seat)
			step("passenger timed out")
		city.interact()
		while city.pending:await process_frame
		assert(not city.driving() and city.exit_motion,city.notice.text)
		while city.exit_motion:await process_frame
		assert(city.car.exterior.visible)
	await saved(city)
	if scenario!="passenger-drop":await wait_for("witness")

func cut() -> void:
	# The launcher kills this process without sending a leave message.
	print("PAIR_DROP_NOW")
	while true:await process_frame

func passenger(city,pickup:Vector2,own:Vector2) -> void:
	city.tilt=-.36
	while city.ride.target(city)!=driver_id:await process_frame
	step("requesting")
	city.interact()
	while not city.ride.seat:await process_frame
	assert(city.ride.driver_id==driver_id and not city.driving())
	assert(not city.ride.seat.exterior_model.visible and city.ride.seat.cockpit.from_right)
	var eye:Vector3=city.ride.seat.car.to_local(city.camera.global_position)
	assert(eye.x>.21 and eye.y>1.,str(eye))
	step("right seat")
	var start:Vector2=city.player
	signal_peer("seated")
	if scenario!="flood":
		while city.player.distance_to(start)<.2:await process_frame
		if scenario=="impact":
			while not city.ride.seat.peer.get("damage",0):await process_frame
			assert(city.ride.driver_id==driver_id and not city.driving())
			step("collision observed")
		step("followed driver")
		signal_peer("moving")
		if scenario=="passenger-drop":
			await cut()
			return
	while city.ride.driver_id:await process_frame
	assert(city.ride.ack and not city.ride.seat and not city.driving())
	assert(city.car.center==own)
	if scenario=="driver-drop":
		assert(city.player.distance_to(pickup)<.1 and city.notice.text.contains("disconnected"))
	elif scenario=="flood":
		assert(city.notice.text.contains("Relay") and not city.district.ground.water_at(city.player))
	else:
		assert(city.exit_motion)
		while city.exit_motion:await process_frame
	await saved(city)
	signal_peer("witness")

func saved(city) -> void:
	var point:Vector2
	if role=="driver":point=city.car.center
	else:
		var parked:=driver_id+"/park"
		while not city.parked.has(parked) or not city.peers.others.get(parked,{}).has("model"):await process_frame
		var peer:Dictionary=city.peers.others[parked]
		point=peer.point
		assert(city.district.flat(city.parked[parked].position).distance_to(point)<.05)
		assert(peer.model.visible and city.parked[parked].solids.size()==1)
	var result:=FileAccess.open(shared.path_join(role+".json"),FileAccess.WRITE)
	result.store_string(JSON.stringify({"x":point.x,"z":point.y,"player":[city.player.x,city.player.y],"own":[city.car.center.x,city.car.center.y]}))
	result.close()
	step("saved parking")

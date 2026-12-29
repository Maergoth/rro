extends "check-city-client.gd"
## One half of the client pair. Coordination files only sequence actions.
## World state always comes from the ordinary clients and local server.
var role:=OS.get_environment("PAIR_ROLE")
var scenario:=OS.get_environment("PAIR_CASE")
var shared:=OS.get_environment("PAIR_DIR")
var driver_id:=OS.get_environment("PAIR_DRIVER")

func step(label:String) -> void:
	print(role," ",scenario," ",label," @ ",Time.get_ticks_msec()," ms")

func signal_peer(label:String) -> void:
	var flag:=FileAccess.open(shared.path_join(label),FileAccess.WRITE)
	flag.close()

func wait_for(label:String) -> void:
	while not FileAccess.file_exists(shared.path_join(label)):await process_frame

func check_ride(city) -> void:
	if capture_path:
		root.unfocusable=true
		root.position=Vector2i(-25000,-25000)
		assert(root.unfocusable and root.position.x<-10000)
	else:assert(DisplayServer.get_name()=="headless")
	assert(city.connected,city.notice.text)
	var pickup:Vector2=city.player
	var own:Vector2=city.car.center
	step("connected")
	if OS.get_environment("PAIR_RECONNECT"):
		assert(not city.driving() and not city.ride.driver_id and not city.ride.seat)
		await saved(city)
	elif scenario in ["gas","electric"]:
		await forecourt(city)
	elif scenario=="tow":await roadside(city)
	elif role=="driver":await drive_pair(city,own)
	else:await passenger(city,pickup,own)
	step("complete")
	await finish()

func drive_pair(city,origin:Vector2) -> void:
	assert(city.car.near_door(city.player))
	var cold:=not OS.get_environment("PAIR_COLD").is_empty()
	if cold:
		if city.reporting:await city.received
		signal_peer("boarding")
	city.interact()
	if cold:
		# Simulate a frame held up in the renderer. No client processing or
		# deferred callbacks can advance the socket on this thread.
		var start:=Time.get_ticks_msec()
		while not FileAccess.file_exists(shared.path_join("boarded")) and Time.get_ticks_msec()-start<3000:
			OS.delay_msec(5)
		assert(FileAccess.file_exists(shared.path_join("boarded")),"Boarding blocked on next game frame")
		assert(city.pending)
		step("server answered while main thread paused after %d ms"%(Time.get_ticks_msec()-start))
	while city.pending:await process_frame
	assert(city.driving() and city.driver_seat,city.notice.text)
	var eye:Vector3=city.car.to_local(city.camera.global_position)
	assert(eye.x<-.21 and eye.y>1.,str(eye))
	step("driving")
	if OS.get_environment("PAIR_CABIN_DELAY"):
		# One cold cabin frame, longer than the street pose lifetime
		# but shorter than the driver's window to accept an invitation.
		OS.delay_msec(9000)
	while not city.ride.applicant:await process_frame
	assert(city.ride.applicant=="AJones")
	step("received invitation")
	key(KEY_Y)
	await wait_for("seated")
	assert(city.ride.companion=="AJones" and city.driving())
	step("passenger seated")
	if scenario in ["park","dashboard"]:
		await wait_for("passenger controls")
		await cabin_frame(city,"dashboard")
		await dashboard(city)
		var cluster=city.driver_seat.cockpit.cabin_view.cluster
		assert(cluster.energy_panel.is_visible_in_tree() and cluster.energy_label.text=="%d%%"%city.stops.energy.percent)
		if capture_path:
			var seat=city.driver_seat
			var v:Vector3=city.car.to_local(cluster.energy_panel.global_position)-city.car.to_local(city.camera.global_position)
			seat.orbit=atan2(-v.x,-v.z)
			seat.pitch=atan2(v.y,Vector2(v.x,v.z).length())
			seat.update(.016)
			await cabin_frame(city,"instruments")
			seat.pitch=seat.ROAD_PITCH
			seat.orbit=0.
			seat.update(.016)
		step("driver controls")
	if scenario=="flood":
		step("pre-flood camera "+str([city.view.scaling_3d_mode,city.camera.near,city.camera.position]))
		city.car.speed=12.
		for i in 120:
			city.car.drive(Vector2.UP,false,1./120.)
			if city.car.incident:break
		assert(city.car.incident.get("flood",false))
		city.report_impact()
		while city.pending:await process_frame
		assert(not city.driving() and city.vehicle.damage==100 and city.notice.text.contains("Towed") and city.notice.text.contains("Repair"),city.notice.text)
		assert(city.player.distance_to(city.car.center)<15. and not city.district.ground.water_at(city.player))
		step("post-flood camera "+str([city.view.scaling_3d_mode,city.camera.near,city.camera.position]))
		await cabin_frame(city,"recovery",24)
		if capture_path:
			assert(is_equal_approx(city.camera.near,.035))
			point_at(city,Vector3(city.car.center.x,.9,city.car.center.y))
			await cabin_frame(city,"parking")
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
		await finish_exit(city)
		assert(city.car.exterior.visible)
	await saved(city)
	if scenario!="passenger-drop":await wait_for("witness")

func cut() -> void:
	# The launcher kills this process without sending a leave message.
	print("PAIR_DROP_NOW")
	while true:await process_frame

func finish_exit(city) -> void:
	while city.exit_motion and city.exit_time<.48:await process_frame
	assert(city.exit_motion and city.exit_motion.cab.swing[city.exit_motion.door]>.85)
	await cabin_frame(city,"alight",0)
	while city.exit_motion:await process_frame
	await cabin_frame(city,"parked")

func passenger(city,pickup:Vector2,own:Vector2) -> void:
	city.tilt=-.36
	while city.ride.target(city)!=driver_id:await process_frame
	step("requesting")
	city.interact()
	assert(city.ride.queued)
	var invited:=false
	while not city.ride.seat:
		await process_frame
		if not invited and city.ride.waiting:
			invited=true
			step("waiting for driver")
		assert(not invited or city.ride.waiting or city.ride.driver_id,city.notice.text)
	assert(city.ride.driver_id==driver_id and not city.driving())
	assert(not city.ride.seat.exterior_model.visible and city.ride.seat.cockpit.from_right)
	var eye:Vector3=city.ride.seat.car.to_local(city.camera.global_position)
	assert(eye.x>.21 and eye.y>1.,str(eye))
	step("right seat")
	var start:Vector2=city.player
	signal_peer("seated")
	if scenario in ["park","dashboard"]:
		var seat=city.ride.seat
		var cab=seat.cockpit.cabin_view
		await cabin_frame(city,"dashboard")
		assert(not cab.cluster.energy_panel.is_visible_in_tree())
		var before:bool=cab.lights
		key(KEY_L)
		assert(cab.lights==before)
		aim_cabin(seat,cab.navigation.to_global(cab.button_at(0)),"")
		if scenario=="dashboard":
			assert(cab.touch_display())
			var nav=cab.navigation
			aim_cabin(seat,nav.global_position,"map")
			var zoom:int=nav.regional.zoom
			assert(cab.zoom_dashboard(seat,-1) and nav.regional.zoom==zoom-1)
			await cabin_frame(city,"navigation")
		else:
			# The passenger's phone does not occupy the driver's mount.
			assert(not cab.mount and not cab.phone)
		step("passenger controls")
		signal_peer("passenger controls")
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
		await cabin_frame(city,"recovery",24)
	else:
		assert(city.exit_motion)
		await finish_exit(city)
	await saved(city)
	signal_peer("witness")

func roadside(city) -> void:
	var from:Vector2=city.player
	var cash:int=game.bootstrap.character.cashCents
	if role=="passenger":
		var id:=driver_id+"/park"
		while not city.parked.has(id):await process_frame
		var at:Vector2=city.district.flat(city.parked[id].position)
		point_at(city,Vector3(at.x,.9,at.y))
		await cabin_frame(city,"before",18)
		signal_peer("watching")
		while not city.parked.has(id) or city.district.flat(city.parked[id].position).distance_to(at)<5.:await process_frame
		assert(cash==game.bootstrap.character.cashCents)
		await saved(city)
		at=city.district.flat(city.parked[id].position)
		point_at(city,Vector3(at.x,.9,at.y))
		await cabin_frame(city,"after",18)
		signal_peer("witness")
	else:
		await wait_for("watching")
		key(KEY_M)
		var phone=game.directory_view
		phone.launcher.body.tow.pressed.emit()
		var app=phone.launcher.body
		while app.pending:await process_frame
		assert(app.buttons.has("tow"))
		app.buttons.tow.pressed.emit()
		app.buttons.cancel.pressed.emit()
		assert(not app.selected and cash==game.bootstrap.character.cashCents)
		app.buttons.tow.pressed.emit()
		app.buttons.confirm.pressed.emit()
		while app.pending:await process_frame
		assert(app.notice.contains("Paid") and cash-game.bootstrap.character.cashCents==750,app.notice)
		assert(city.destination.id=="car" and city.car.center.distance_to(Vector2(city.destination.x,city.destination.z))<.01)
		phone.close()
		await saved(city)
		point_at(city,Vector3(city.car.center.x,.9,city.car.center.y))
		await cabin_frame(city,"after",18)
		await wait_for("witness")
	assert(city.player.distance_to(from)<.01)

func approach(city,goal:Vector2) -> void:
	# A whole forecourt crossed in one frame would put the first observed
	# trigger several metres ahead of the interpolated walker.
	while city.player.distance_to(goal)>.01:
		var step:float=clampf(city.get_process_delta_time()*3.,.001,.16)
		assert(walk(city,city.player.move_toward(goal,step)))
		await process_frame

func forecourt(city) -> void:
	var stops=city.stops
	var site:Dictionary=stops.places.filter(func(s):return s.kind=="fuel")[0]
	var block=stops.batches[stops.Preparation.cell(site)]
	var electric:=scenario=="electric"
	var handle=block.station.handles.filter(func(h):return h.electric==electric and h.lane==1)[0]
	var grip:Vector3=handle.holster*Vector3(0,-.09,.224)
	point_at(city,grip)
	var cash:int=game.bootstrap.character.cashCents
	if role=="passenger":
		# Wait for the actual rig, not only its presence packet. The observer
		# should see the person and the connector together at the filler.
		while not city.peers.others.get(driver_id,{}).has("body"):await process_frame
		assert(city.peers.others[driver_id].body.is_visible_in_tree())
		signal_peer("watching")
		while not handle.held_by:await process_frame
		assert(handle.held_by==driver_id and handle.has_port)
		while not handle.socket_open or not handle.squeezing:await process_frame
		assert(handle.pose.origin.distance_to(handle.socket.origin)<.01)
		var socket:=Vector2(handle.socket.origin.x,handle.socket.origin.z)
		while city.peers.others[driver_id].point.distance_to(socket)>1.25:await process_frame
		var viewer:Dictionary=city.peers.others[driver_id]
		while viewer.pace>.1 or Vector2.UP.rotated(-viewer.heading).dot(viewer.point.direction_to(socket))<.92:
			assert(handle.held_by==driver_id and handle.socket_open and handle.squeezing)
			await process_frame
		assert(handle.socket_open and handle.squeezing)
		step("observed connected handle")
		point_at(city,handle.socket.origin)
		await cabin_frame(city,"observed")
		signal_peer("pumping")
		while handle.held_by or handle.returning:await process_frame
		assert(not handle.has_port and handle.pose.origin.distance_to(handle.holster.origin)<.01)
		assert(cash==game.bootstrap.character.cashCents)
		await saved(city)
		signal_peer("witness")
		return
	await wait_for("watching")
	var pump=stops.refuel
	var before:int=stops.energy.percent
	assert(stops.energy.electric==electric)
	await approach(city,Vector2(grip.x+handle.side*1.06,grip.z))
	point_at(city,grip)
	assert(pump.available==handle and pump.target==handle)
	await cabin_frame(city,"dispenser")
	city.interact(true)
	while pump.busy:await process_frame
	assert(pump.lease and pump.active==handle,city.notice.text)
	var inlet:Vector3=handle.socket.origin
	await approach(city,Vector2(inlet.x-handle.side*.9,inlet.z))
	point_at(city,inlet)
	assert(pump.port_hit)
	city.interact(true)
	assert(pump.connected)
	point_at(city,handle.socket*Vector3(0,-.07,.207))
	city.interact(true)
	while pump.busy:await process_frame
	assert(pump.started>=0,city.notice.text)
	await cabin_frame(city,"filler")
	await wait_for("pumping")
	await create_timer(.4).timeout
	pump.release_trigger()
	while pump.busy:await process_frame
	assert(pump.paid>0 and cash-game.bootstrap.character.cashCents==pump.paid)
	assert(stops.energy.percent>before and handle.digits.text==handle.repeater.text)
	assert(handle.units==("kWh" if electric else "L") and handle.digits.text.contains(pump.total()))
	step("paid "+pump.total())
	key(KEY_E)
	assert(not pump.connected)
	await approach(city,Vector2(grip.x+handle.side*1.06,grip.z))
	point_at(city,grip)
	city.interact(true)
	assert(not pump.busy_hands())
	await saved(city)
	await wait_for("witness")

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

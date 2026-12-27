extends RefCounted
## Legacy dashboard tests start their restaurant trip with a known destination.
## Use the real controls, route and parking callbacks. Advance simulation
## time in batches so long drives fit within the test timeout.
static func drive(trip) -> void:
	var street=trip.street
	assert(street.destination and street.car)
	if not street.driving:
		street.position_2d=street.boarding_point()
		street.take_seat()
	if not trip.choice:trip.choose_destination()
	if not trip.choice.buttons.has("manual"):street.hud.select(street.destination)
	select_mode(trip.choice)
	var target:Dictionary=street.destination
	await follow_route(street)
	if target.kind=="restaurant":await walk_in(street,target)

static func walk_in(street,venue:Dictionary,ask:=true) -> void:
	var tree:SceneTree=street.get_tree()
	var entry=street.dining
	while entry.trip.waiting or street.arrival:await tree.process_frame
	assert(not street.frozen and not street.driving and not street.destination)
	# Start at the pavement, independently of which bay was available.
	street.position_2d=street.door(venue)
	street.yaw=PI if venue.facing<0 else 0.
	street.stream()
	street.nearest()
	street.update_camera()
	var deadline:=Time.get_ticks_msec()+6000
	while not (entry.ready_room and entry.matches(venue.id)) and Time.get_ticks_msec()<deadline:await tree.process_frame
	assert(entry.ready_room and entry.matches(venue.id),"Restaurant did not stream at "+str(street.position_2d))
	var frame:Transform3D=entry.staged.room.transform
	var lens=street.lens
	var visit=entry.trip
	street.interact()
	assert(not street.frozen and not entry.waiting_at_door and not entry.inside())
	for toward in [true,false,true]:
		var input:Vector2=Vector2.UP if toward else Vector2.DOWN
		var side:=Vector2(0.,venue.facing)
		for i in 100:
			var before:Vector2=street.position_2d
			entry._process(1./90.)
			street.walk(input,1./90.)
			street.nearest()
			assert(not street.walk_through_door(input))
			street.update_camera()
			assert(street.position_2d.distance_to(before)<.12)
			var depth:float=(street.position_2d-entry.opening).dot(side)
			if depth<-.32 if toward else depth>1.2:break
		assert(entry.inside()==toward,"Failed door passage at %s facing %s to %s (%s)"%[street.position_2d,venue.facing,entry.opening,entry.prompt(venue)])
		assert(visit==entry.trip and not visit.game.current_shift_id and not street.frozen)
		assert(lens==street.lens and frame==entry.staged.room.transform and entry.staged.viewport_3d.world_3d==street.stage.world_3d)
		assert(not street.walkable(entry.opening+Vector2(.7,0.)))
	face_host(street)
	print("Walked in, out and back through ",venue.name," without joining or changing worlds")
	if ask:street.interact()

static func face_host(street) -> void:
	var entry=street.dining
	assert(entry.host_stands,"There must be a host stand inside the entrance")
	var stand:Transform2D=entry.host_stands.front()
	var offset:Vector2=stand.origin-street.position_2d
	street.yaw=-Vector2.UP.angle_to(offset)+PI
	assert(not entry.can_interact(street.nearby))
	street.interact()
	assert(not street.frozen and not entry.waiting_at_door and not entry.trip.game.current_shift_id)
	street.yaw-=PI
	street.update_camera()
	assert(entry.can_interact(street.nearby),"Cannot reach front of host stand at %s from %s"%[stand,street.position_2d])

static func select_mode(choice) -> void:
	var street=choice.street
	assert(not choice.buttons.has("skip"))
	assert(choice.buttons.has("automatic")==street.can_auto())
	choice.buttons["automatic" if street.can_auto() else "manual"].pressed.emit()
	assert(street.automatic==street.can_auto())

static func follow_route(street) -> void:
	# Starter vehicles cannot auto-drive. Drive the test vehicle along the
	# map's path without granting it the equipment or skipping the journey.
	var manual:bool=not street.automatic
	if manual:
		assert(not street.can_auto() and street.driving and street.destination)
		if street.in_garage:street.leave_garage()
		if street.arrival:street.arrival.custom_step(2.)
		street.plan_route()
	var tree:SceneTree=street.get_tree()
	for step in 3200:
		if not is_instance_valid(street) or not (street.route or street.arrival):return
		if street.arrival:street.arrival.custom_step(2.)
		else:
			# The controller follows moving traffic. Keep signals and cars
			# on the same clock as the accelerated drive.
			street.activity._process(.25)
			if manual:
				street.stream()
				for i in 24:
					var start:Vector2=street.position_2d
					var done:bool=street.route.advance(street,.25/24.)
					street.energy.consume(street.position_2d.distance_to(start))
					if done:
						street.finish_route()
						break
				street.update_camera(.25)
			else:street._process(.25)
		if step%16==0:await tree.process_frame
	assert(false,"Travel stalled at %s toward %s, speed %.2f"%[street.position_2d,street.destination,street.speed])

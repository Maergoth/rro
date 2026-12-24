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
	select_mode(trip.choice)
	await follow_route(street)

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

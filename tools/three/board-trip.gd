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
	assert(trip.choice and not trip.choice.buttons.has("skip"))
	trip.choice.buttons.automatic.pressed.emit()
	await follow_route(street)

static func follow_route(street) -> void:
	assert(street.automatic)
	var tree:SceneTree=street.get_tree()
	for step in 3200:
		if not is_instance_valid(street) or not (street.automatic or street.arrival):return
		if street.arrival:street.arrival.custom_step(2.)
		else:
			# The controller follows moving traffic. Keep signals and cars
			# on the same clock as the accelerated drive.
			street.activity._process(.25)
			street._process(.25)
		if step%16==0:await tree.process_frame
	assert(false,"Automatic travel stalled at %s toward %s, speed %.2f"%[street.position_2d,street.destination,street.speed])

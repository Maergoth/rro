extends RefCounted
## Legacy dashboard tests start their restaurant trip with a known destination.
## Board the real vehicle, then take the same Skip action as the player.
static func skip(trip) -> void:
	var street=trip.street
	assert(street.destination and street.car)
	if not street.driving:
		street.position_2d=street.boarding_point()
		street.take_seat()
	assert(trip.choice and trip.choice.buttons.has("skip"))
	trip.choice.buttons.skip.pressed.emit()

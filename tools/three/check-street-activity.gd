extends "check-commute-street.gd"
const Activity=preload("res://scripts/commute_activity.gd")

func run() -> void:
	var peak:=Activity.density("city",8.)
	var late:=Activity.density("city",3.)
	check(late.x>0 and late.y>0 and late.x<peak.x and late.y<peak.y,"Night population")
	check(Activity.density("country",3.)<late,"Rural traffic")
	var data:=fixture(8.)
	data.width=360
	data.depth=360
	var street:=make(data)
	# Check the normal lane without a parked vehicle diverting traffic.
	# check-traffic.gd separately exercises the lateral clearance at the curb.
	street.in_garage=true
	var traffic:Activity
	for child in street.get_children():
		if child is Activity:traffic=child
	check(traffic!=null,"Ambient traffic missing")
	traffic.set_process(false)
	traffic.rng.seed=348
	traffic.signal_clock=0.
	for step in 1200:
		# make() disables the normal street loop. The player and walkers
		# share a skeleton, so finish the player import just as the loop does.
		street.prepare_driver()
		traffic._process(.02)
		if traffic.cars.size()==peak.x and traffic.walkers.size()==peak.y:break
		# Vehicle decoding runs independently and can outlast the last outfit.
		if traffic.task>=0 or (traffic.outfit and traffic.outfit.task>=0) or (street.driver and street.driver.task>=0):await process_frame
	check(traffic.cars.size()==peak.x and traffic.walkers.size()==peak.y,
		"City expected %s, got %d cars and %d walkers"%[peak,traffic.cars.size(),traffic.walkers.size()])
	for entry in traffic.cars+traffic.walkers:
		check(entry.point.distance_to(street.position_2d)<91.,"Distant agent")
		var cross:float=entry.dir.cross(entry.point)
		var x:=fposmod(cross,40.)
		if entry in traffic.cars:check(absf(x-1.7)<.005,"Car lane")
		else:check(x>5.5 and x<6.,"Walkway")
	# Face along the sidewalk, with enough time to see the walk cycles.
	street.in_garage=false
	street.position_2d=Vector2(169.,165.5)
	street.yaw=-PI/2
	street.pitch=-.06
	street.update_camera()
	await shot("traffic")
	# A stopped lead car blocks the automatic driver until its lane clears.
	for other in traffic.cars:other.node.hide()
	var lead:=traffic.cars[0]
	lead.node.show()
	lead.dir=Vector2.RIGHT
	lead.point=Vector2(196.,161.7)
	lead.speed=0.
	street.board()
	street.position_2d=Vector2(169.,161.7)
	street.destination={"kind":"restaurant","x":230.,"z":170.,"facing":-1}
	street.plan_route()
	for step in 400:street.route.advance(street,.01)
	var remaining:float=lead.point.x-street.position_2d.x
	check(remaining>4. and remaining<7. and street.speed<.1,"Auto braking distance")
	lead.point.y-=3.4
	for step in 230:street.route.advance(street,.01)
	check(street.position_2d.x>lead.point.x,"Auto blocked by adjacent lane")
	street.position_2d=Vector2(68.,67.)
	for step in 200:traffic._process(.02)
	for item in traffic.cars+traffic.walkers:
		check(not item.node.visible or item.point.distance_to(street.position_2d)<91.,"Agent did not recycle")
	street.queue_free()
	await process_frame
	print("Traffic passed ",peak," city rush, ",late," overnight") if not errors else print(errors)
	quit(int(not errors.is_empty()))

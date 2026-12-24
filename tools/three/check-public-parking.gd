extends "check-commute-street.gd"
## Headless reproduction of the cross-traffic queue at Tide & Timber.
const Parking=preload("res://scripts/public_parking.gd")
const Activity=preload("res://scripts/commute_activity.gd")
var pier:={"kind":"fishing","id":"pier-0","name":"Tide & Timber","x":170.,"z":210.,
	"facing":-1,"pier":0,"lit":true,"mine":false,"accessible":true,"stories":1,"style":0,"area":"city"}

func fleet_car(at:Vector2,dir:Vector2) -> Dictionary:
	var node:=Node3D.new()
	root.add_child(node)
	return {"point":at,"dir":dir,"node":node,"cruise":9.,"speed":9.,"length":5.19,"width":2.38,"lane":dir.cross(at)}

func advance_car(a:Activity,car:Dictionary,cars:Array[Dictionary]) -> void:
	car.speed=minf(a.speed_at(car,cars,false),car.speed+.24)
	if car.has("itinerary"):a.follow(car,false,.05)
	else:
		car.point+=car.dir*car.speed*.05
		a.pass_curb(car,.05)

func pier_traffic(b:Street) -> void:
	var traffic:=b.activity
	traffic.signal_clock=0.
	b.position_2d=Street.door(pier)
	b.car_width=2.38
	b.car_length=5.19
	for offset in [2.8,1.7,0.,-1.7,-2.8]:
		b.parking={"x":170.,"z":200.+offset,"kind":"street","yaw":-PI*.5}
		b.park_model(b.parking)
		var cars:Array[Dictionary]=[fleet_car(Vector2(138.,201.7),Vector2.RIGHT),fleet_car(Vector2(202.,198.3),Vector2.LEFT),
			fleet_car(Vector2(128.,201.7),Vector2.RIGHT),fleet_car(Vector2(212.,198.3),Vector2.LEFT)]
		var overlaps:=0
		var started:=Time.get_ticks_usec()
		for i in 550:
			for vehicle in cars:advance_car(traffic,vehicle,cars)
			for vehicle in cars:
				var delta:Vector2=(vehicle.point-Street.point(b.parking)).abs()
				if delta.x<5.19 and delta.y<2.38:overlaps+=1
				for other in cars:
					if is_same(vehicle,other):continue
					delta=(vehicle.point-other.point).abs()
					if delta.x<5.19 and delta.y<2.38:overlaps+=1
		print("Pier offset ",offset,"  four-car step us ",(Time.get_ticks_usec()-started)/550.,"  overlaps ",overlaps)
		check(not overlaps,"Overlapping vehicles at lateral offset "+str(offset))
		for car in cars:
			check((car.point-Vector2(170.,200.)).dot(car.dir)>26.,"Through traffic remains queued "+str([offset,car.point]))
			car.node.free()
		traffic.passing={}
	var cross:=fleet_car(Vector2(161.7,201.7),Vector2.UP)
	var lead:=fleet_car(Vector2(140.,201.7),Vector2.RIGHT)
	var queue:Array[Dictionary]=[lead,cross]
	var path:=Curve2D.new()
	path.add_point(lead.point)
	path.add_point(Vector2(240.,201.7))
	lead.merge({"itinerary":path,"progress":0.,"junctions":[20.],"lateral":0.})
	b.parking=Parking.slot(pier,0)
	b.park_model(b.parking)
	for i in 120:advance_car(traffic,lead,queue)
	check(lead.point.x<152. and lead.speed<.01,"Queue stays outside occupied crossing on green")
	lead.junctions=[]
	for i in 110:advance_car(traffic,lead,queue)
	check(lead.point.x<158. and lead.speed<.01,"Perpendicular car blocks the vehicle footprint "+str([lead.point,lead.speed]))
	cross.node.hide()
	for i in 90:advance_car(traffic,lead,queue)
	check(lead.point.x>175.,"Cross traffic clears and the line moves")
	for car in queue:car.node.free()

func check_spaces(b:Street) -> void:
	b.car_width=2.38
	b.car_length=5.19
	for site in [pier,cafe]:
		for i in Parking.count(site):
			var space:=Parking.slot(site,i)
			var road:=Parking.entrance(space)
			check(b.roads.contains(road,.1),"No driveway on cross street")
			b.parking=space
			b.park_model(space)
			var at:=Street.point(space)
			for step in 7:
				var test:=at.lerp(road,step/7.)
				check(b.contacts.contact(b,test,space.yaw,true)=="","Parking aisle blocked "+str([space,test]))
			check(b.walkable(b.exit_point()),"No clear exit "+str(space))
			check(b.parked_address()==site.id,"Parking belongs to venue")
			check(b.legal_pose(at,space.yaw),"Reconnection to public space")
	check(b.walkable(Street.door(pier)) and b.walkable(Street.door(cafe)),"Entrances remain accessible")
	for z in range(207,233):
		check(b.walkable(Vector2(187.94,z)),"East-bank walkway remains clear")

func check_restaurant_blocks() -> void:
	for x in [170.,190.]:
		for z in [170.,190.]:
			for shape in ["single","wide","deep","block"]:
				var p:=cafe.merged({"x":x,"z":z,"shopShape":shape,"facing":-1 if z==170. else 1},true)
				var room:=Parking.envelope(p)
				var cells:=Parking.lots(p)
				var wide:bool=shape in ["wide","block"]
				var deep:bool=shape in ["deep","block"]
				check(cells.size()==(2 if wide else 1)*(2 if deep else 1),"Restaurant land "+shape)
				var origin:=Vector2(166. if x==170. or wide else 180.,166. if z==170. or deep else 180.)
				var bounds:=Rect2(origin,Vector2(28. if wide else 14.,28. if deep else 14.))
				check(bounds.encloses(room.grow(.5)),"Wall/roof would cross a deed "+str(p))
				var parking:Array[Rect2]=[]
				for n in Parking.count(p):
					var at:=Street.point(Parking.slot(p,n))
					var strip:=Rect2(at-Vector2(2.975,1.6),Vector2(5.95,3.2))
					check(bounds.encloses(strip) and not room.grow(.5).intersects(strip),"Space overlaps room "+str([p,at]))
					for other in parking:check(not strip.grow(-.01).intersects(other),"Overlapping spaces")
					parking.append(strip)

func run() -> void:
	check_restaurant_blocks()
	cafe.merge({"shopShape":"block","buildWidth":24,"buildHeight":16},true)
	var data:=fixture(14.)
	# Mimic authoritative chunk masking, including both rows of rear bays.
	for chunk in data.chunks:
		chunk.buildings=chunk.buildings.filter(func(item):return not Parking.lots(cafe).has(Street.point(item)))
	data.places.append(pier)
	var b:=make(data)
	b.activity.set_process(false)
	pier_traffic(b)
	check_spaces(b)
	var busy:=pier.merged({"takenBays":3},true)
	b.update_places([home,cafe,busy])
	b.build_more(10)
	b.board()
	var full:=pier.merged({"takenBays":63},true)
	b.set_destination(full)
	b.plan_route()
	check(b.route.slot.kind=="street" and b.hud.route(b.position_2d,full)[-1].is_equal_approx(Street.point(b.route.slot)),"A full lot routes to the curb")
	b.set_destination(busy)
	b.start_auto()
	if b.arrival:b.arrival.custom_step(2.)
	var slot:=Parking.slot(busy,2)
	check(b.route.slot==slot and b.hud.route(b.position_2d,busy)[-1].is_equal_approx(Street.point(slot)),"GPS and auto skip reserved spaces")
	play_route(b)
	check(b.parking==slot and b.can_board() and not b.frozen and not b.driving,"Auto parks at the pier and exits on foot")
	b.board()
	b.drive(Vector2.UP,.01)
	if b.arrival:b.arrival.custom_step(2.)
	check(b.legal_pose(b.position_2d,b.yaw) and not b.in_garage,"Departure returns to cross street")
	b.position_2d=Parking.entrance(Parking.slot(busy,1))-Vector2(1.7,0.)
	b.nearest()
	press(b,KEY_G)
	check(not b.arrival and b.hud.toast.contains("taken"),"A reserved bay rejects manual parking")
	b.position_2d=Parking.entrance(Parking.slot(busy,5))-Vector2(1.7,0.)
	b.nearest()
	b.hud.refresh(8.)
	check(b.hud.action.text.contains("bay 6"),"Driver sees the manual bay shortcut "+b.hud.action.text)
	press(b,KEY_G)
	if b.arrival:b.arrival.custom_step(2.)
	if b.exit_motion:b.arrival.custom_step(2.)
	check(b.parking.bay==5 and b.can_board(),"Manual parking and boarding")
	b.parking={"x":170.,"z":201.7,"kind":"street","yaw":-PI*.5}
	b.park_model(b.parking)
	b.position_2d=Street.door(pier)
	b.arm_tow(710000,110000)
	b.hud.refresh(1.)
	check(b.hud.action.text.contains("10:00"),"Ten-minute notice uses server time")
	var trip:=FakeTrip.new()
	trip.street=b
	root.add_child(trip)
	var players:=StreetPlayers.new()
	players.setup(trip)
	var before:=b.position_2d
	b.parking.towClock=0
	players.report()
	check(trip.game.api.sent.back().towAt==710000,"Expired timer requests the authoritative location")
	players.received(true,{"parking":slot.merged({"towedAt":709999})},200)
	check(b.parking.kind=="street","Discard a late previous tow")
	players.received(true,{"parking":slot.merged({"towedAt":710000})},200)
	check(b.position_2d==before and b.parking.kind=="lot" and b.hud.toast.contains("Towed"),"Tow only the car and announce location")
	check(Vector2(b.car.position.x,b.car.position.z).is_equal_approx(Street.point(slot)),"Move the vehicle marker and body")
	trip.free()
	b.free()
	await process_frame
	print("Parking checks ",errors)
	quit(int(not errors.is_empty()))

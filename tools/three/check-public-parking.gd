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
	# Repro from the restaurant window. A right turn's tangent crosses
	# the eastbound line, but the actual path stays in the westbound lane.
	var turn:=fleet_car(Vector2(236.595,197.4),Vector2.DOWN)
	var facing:=fleet_car(Vector2(232.15,201.7),Vector2.RIGHT)
	var approach:Array[Dictionary]=[turn,facing]
	var arc:=Curve2D.new()
	arc.bake_interval=.45
	arc.add_point(Vector2(238.3,193.8),Vector2.ZERO,Vector2(0.,2.61))
	arc.add_point(Vector2(233.8,198.3),Vector2(2.61,0.))
	arc.add_point(Vector2(201.,198.3))
	turn.merge({"itinerary":arc,"progress":arc.get_closest_offset(turn.point),"junctions":[],"lateral":0.})
	traffic.follow(turn,false,0.)
	facing.speed=0.
	turn.speed=0.
	facing.point.y=198.3
	check(not traffic.clears_queue(turn,facing,facing.point-turn.point),"Do not release toward a vehicle in the exit lane")
	facing.point.y=201.7
	var closest:=INF
	for i in 70:
		advance_car(traffic,turn,approach)
		var clearance:float=facing.point.y-turn.point.y-(absf(turn.dir.x)*turn.width+absf(turn.dir.y)*turn.length+facing.width)*.5
		closest=minf(closest,clearance)
	check(turn.point.x<220. and closest>.1,"Turning traffic clears the opposing queue instead of appearing parked")
	for car in approach:car.node.free()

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
				# Check both sides of each building, even for a future expansion
				# to its full footprint. Leave the sidewalk behind the grate.
				var trunks:Array[Vector2]=[]
				var grove:=Street.Block.Grove.Survey.new(func(pos,_size,_tint,_form):trunks.append(pos))
				Street.Block.Grove.avenues(grove,Vector2(160.,160.),[p],"us-mid-atlantic",15,true,null)
				for at in trunks:
					var grate:=Rect2(at-Vector2(.459,.745),Vector2(.918,1.49))
					check(not room.grow(.8).intersects(grate),"Tree grate blocks the sidewalk to the parking row "+str([p,at]))
				if not wide:check(trunks.size()>=2,"Preserve the avenue trees on the far side of the block")
				for i in [-1,-2]:
					var spot:=Parking.guest_slot(p,i)
					check((not spot.is_empty())==(wide or (x==170.)==(i==-1)),"Curb belongs to venue frontage")
					if not spot:continue
					var center:=Street.point(spot)
					var along:=minf(fposmod(center.x,40.),40.-fposmod(center.x,40.))
					check(is_equal_approx(along,12.) and is_equal_approx(absf(center.y-roundf(center.y/40.)*40.),4.),"Guest between the two end caps and clear of driving lanes")
					check(is_equal_approx(absf(spot.yaw),PI*.5),"Parallel to curb")
				check(not Parking.guest_slot(p,-3) and not Parking.guest_slot(p,Parking.count(p)),"Reject stale curb and rear spaces")
				check(not Parking.guest_slot(p.merged({"takenBays":1}),0),"Reserved space cannot also host a customer")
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

func check_utility_parking() -> void:
	var data:=fixture(14.)
	# All four plot corners. Deliberately retain stale scenery on each
	# parking parcel, as can happen on a places refresh ahead of chunks.
	var venues:=[
		pier.merged({"kind":"dealer","id":"car-shop","name":"Motor Row","x":140,"z":170,"parkingLot":{"x":150,"z":150,"facing":1}},true),
		pier.merged({"kind":"clinic","id":"clinic-0","name":"Clinic","x":220,"z":210,"branchName":"Central","parkingLot":{"x":250,"z":210,"facing":-1}},true),
		pier.merged({"kind":"fuel","id":"fuel-0","name":"Relay","x":100,"z":210,"branchName":"West","parkingLot":{"x":130,"z":230,"facing":1}},true),
		pier.merged({"z":250,"parkingLot":{"x":150,"z":250,"facing":-1}},true)]
	data.places.append_array(venues)
	var b:=make(data)
	b.activity.set_process(false)
	for actor in b.activity.cars+b.activity.walkers:actor.node.hide()
	b.car_width=2.38
	b.car_length=5.27
	for site in venues:
		var lot:=Parking.parcel(site)
		var cell:=Street.Preparation.cell(lot)
		var entries:Array=b.map_blocks[cell]
		check(entries.has(lot) and entries.size()>1 and entries.filter(func(item):return Street.point(item)==Street.point(lot)).size()==1,"Replace just the parking plot "+site.id)
		check(b.batches.has(cell) and not b.batches[cell].seats.is_empty(),"Furnished parking court "+site.id)
		var start:=0 if site.kind=="dealer" else 6
		check(Parking.count(site)==start+6,"Retain original spaces "+site.id)
		var center:=Street.point(lot)+Vector2(3. if fposmod(lot.x,40.)<20. else -3.,-3.*lot.facing)
		var bounds:=Rect2(center-Vector2.ONE*7.,Vector2.ONE*14.)
		var slots:Array[Rect2]=[]
		for i in 6:
			var space:=Parking.slot(site,start+i)
			var at:=Street.point(space)
			check(space==Parking.slot(lot,i) and b.parking_space(at)==space,"Correct space address "+str(space))
			var span:=Vector2(5.95,3.2) if i<4 else Vector2(3.2,5.95)
			var stripe:=Rect2(at-span*.5,span)
			check(bounds.encloses(stripe),"All stripes inside deed "+str(space))
			for other in slots:check(not stripe.grow(-.01).intersects(other),"Rows overlap "+str(space))
			slots.append(stripe)
			var road:=Parking.entrance(space)
			check(b.roads.contains(road,.1),"Open driveway "+str(space))
			for step in 18:
				var p:=at.lerp(road,step/17.)
				check(b.contacts.contact(b,p,space.yaw,true)=="","Clear aisle "+str([space,p]))
			b.parking=space
			b.park_model(space)
			check(b.walkable(b.exit_point()) and b.legal_pose(at,space.yaw+PI),"Step out or resume backed into "+str(space))
		var old_venue=b.batches[Street.Preparation.cell(site)]
		var old_lot=b.batches[cell]
		var busy:Array=data.places.duplicate(true)
		busy[data.places.find(site)].takenBays=1<<(start+5)
		b.update_places(busy)
		b.build_more(10)
		var last:=Parking.slot(site,start+5)
		var point:=Street.point(last)
		check(is_instance_valid(old_venue) and not is_instance_valid(old_lot),"Only the gate's block rebuilt "+site.id)
		check(b.parking_space(point).get("taken",false) and not b.legal_pose(point,last.yaw),"Occupied gate "+site.id)
		b.update_places(data.places)
		b.build_more(10)
		check(b.parking_space(point)==last and b.legal_pose(point,last.yaw),"Reopened gate "+site.id)
		b.board()
		stop_in_space(b,last,Vector2(.1,.08),PI)
		exit_driver_door(b)
		if b.exit_motion:b.arrival.custom_step(2.)
		check(not b.driving and b.parking.bay==start+5 and b.parked_address()==site.id and b.can_board(),"Park by exiting, facing in "+site.id)
		b.board()
		b.leave_garage()
		if b.arrival:b.arrival.custom_step(2.)
		check(b.legal_pose(b.position_2d,b.yaw),"Drive away onto the perpendicular street "+site.id)
		b.disembark()
		if b.exit_motion:b.arrival.custom_step(2.)
	var key:=Street.Preparation.cell(venues[0].parkingLot)
	b.position_2d=Vector2(750.,750.)
	b.update_chunks({"chunks":[]})
	check(not b.batches.has(key) and not b.map_blocks.has(key),"Visitor parking unloads with the district")
	b.position_2d=Street.point(home)
	b.update_chunks(data)
	b.build_more(100)
	check(b.batches.has(key) and b.map_blocks[key].has(Parking.parcel(venues[0])),"Visitor parking reappears on return")
	b.free()

class ServicePad:
	extends Node3D
	var solids:Array[Rect2]=[]
	func _box(_x,_y,_z,_w,_h,_d,_tone) -> void:pass

func check_service_signs() -> void:
	# Supply the surveyed pad centre, including stations whose service
	# aisle would coincide exactly with a former 40 m street line.
	for kind in ["fuel","clinic"]:
		for x:float in [80.,90.85,100.,109.15,5627.36]:
			var block:=ServicePad.new()
			Parking.build(block,{"kind":kind,"id":"stop","x":x,"z":381.,"facing":-1})
			check(block.get_child_count()==2,"One marker per row at "+str(x))
			for title:Label3D in block.get_children():
				var side:=signf(title.position.x-x)
				check(is_equal_approx(title.basis.z.x,side) and absf(title.position.x-x)<10.85,"Parking marker faces open aisle "+str([kind,x,title.position]))
			block.free()

func run() -> void:
	check_service_signs()
	check_restaurant_blocks()
	check_utility_parking()
	cafe.merge({"shopShape":"block","buildWidth":24,"buildHeight":16},true)
	var data:=fixture(14.)
	# Mimic authoritative chunk masking, including both rows of rear bays.
	for chunk in data.chunks:
		chunk.buildings=chunk.buildings.filter(func(item):return not Parking.lots(cafe).has(Street.point(item)))
	data.places.append(pier)
	var b:=make(data)
	b.activity.set_process(false)
	var customers=b.activity.customers
	var before:=b.position_2d
	b.position_2d=Street.point(cafe)
	b.build_more(100)
	var snapshot:=[[cafe.id,-1,3024],[cafe.id,0,146],[cafe.id,0,211],[cafe.id,-3,120],[cafe.id,6,96],[home.id,0,221]]
	customers.sync(b,snapshot)
	check(customers.wanted.size()==2,"Ignore stale, invalid and duplicate spaces")
	var started:=Time.get_ticks_msec()
	while customers.cars.size()<2 and Time.get_ticks_msec()-started<4000:
		customers.advance(b.activity,.016)
		await process_frame
	check(customers.cars.size()==2 and Parking.first(cafe).bay==1,"Restaurant guests occupy the curb and the first bay")
	var to_room:Transform3D=b.batches[Street.Preparation.cell(cafe)].shops[cafe.id].placement.affine_inverse()
	b.align_district(to_room)
	for guest in customers.cars:
		var space:=Parking.guest_slot(cafe,guest.bay)
		check(guest.node.global_position.is_equal_approx(to_room*Vector3(space.x,.027,space.z)),"Real restaurant window transform preserves the marked parking row")
		check(guest.node.visible and customers.blocks(guest.point,.3),"A parked guest has a visible body and blocks walking")
		check(b.contacts.contact(b,guest.point,guest.yaw,true)=="Parked car","Drivers cannot pass through parked customer vehicles")
	b.align_district(Transform3D.IDENTITY)
	var threshold:=preload("res://scripts/restaurant_threshold.gd").new()
	threshold.street=b
	threshold.handed_off=true
	threshold._window_parking([])
	threshold.free()
	customers.advance(b.activity,.26)
	check(not customers.cars and Parking.first(cafe).bay==0,"Departing customers release their transport and space")
	b.position_2d=before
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
	stop_in_space(b,Parking.slot(busy,1))
	b.step_out()
	check(b.driving and not b.arrival and b.hud.toast.contains("taken"),"A reserved bay rejects manual parking")
	var last:=Parking.slot(busy,5)
	for offset:Vector2 in [Vector2.ZERO,Vector2(1.35,0.)]:
		stop_in_space(b,last,offset,PI*.5 if offset==Vector2.ZERO else 0.)
		var stop:=b.position_2d
		var heading:=b.yaw
		b.step_out()
		if b.exit_motion:b.arrival.custom_step(2.)
		check(not b.driving and b.parking.kind=="street" and Street.point(b.parking)==stop and b.parking.yaw==heading,"Unmarked stop keeps the precise pose: "+b.hud.toast)
		if not b.driving:b.board()
	stop_in_space(b,last,Vector2(.3,.15),PI-.1)
	b.speed=.8
	b.step_out()
	check(b.driving and not b.arrival,"Do not exit or reserve while moving")
	b.speed=0.
	b.hud.refresh(8.)
	check(b.hud.action.text.contains("Get out"),"Driver exits without a bay prompt "+b.hud.action.text)
	press(b,KEY_G)
	check(b.driving and not b.arrival,"A parking key cannot snap or reserve a bay")
	var actual:=b.position_2d
	var angle:=b.yaw
	exit_driver_door(b)
	if b.exit_motion:b.arrival.custom_step(2.)
	check(b.parking.bay==5 and b.can_board() and Street.point(b.parking)==actual and b.parking.yaw==angle,"Manual exit preserves pose and boarding")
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
	var before_tow:=b.position_2d
	b.parking.towClock=0
	players.report()
	check(trip.game.api.sent.back().towAt==710000,"Expired timer requests the authoritative location")
	players.received(true,{"parking":slot.merged({"towedAt":709999})},200)
	check(b.parking.kind=="street","Discard a late previous tow")
	players.received(true,{"parking":slot.merged({"towedAt":710000})},200)
	check(b.position_2d==before_tow and b.parking.kind=="lot" and b.hud.toast.contains("Towed"),"Tow only the car and announce location")
	check(Vector2(b.car.position.x,b.car.position.z).is_equal_approx(Street.point(slot)),"Move the vehicle marker and body")
	trip.free()
	b.free()
	await process_frame
	print("Parking checks ",errors)
	quit(int(not errors.is_empty()))

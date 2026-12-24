extends "check-commute-street.gd"
const Parking=preload("res://scripts/public_parking.gd")
var relay:={"kind":"fuel","id":"fuel-0","name":"Fuel & charge · Central","branchName":"Central","x":180.,"z":210.,
	"facing":-1,"lit":true,"mine":false,"accessible":true,"stories":1,"style":2,"area":"city"}
var visits:Array=[]

func run() -> void:
	Street.Bindings.apply(Street.Bindings.defaults())
	var data:=fixture(14.)
	data.places.append(relay)
	var b:=make(data)
	b.activity.set_process(false)
	b.fuel_requested.connect(func(place):visits.append(place.id))
	b.board()
	var key:=Street.Preparation.cell(relay)
	var block:=b.batches[key] as Street.Block
	check(block.station!=null and b.map_blocks[key].size()==1,"Only the station occupies its block")
	var center:=Street.point(relay)
	var left:=center-Vector2(3.7,0.)
	var right:=center+Vector2(3.7,0.)
	b.car_length=5.19
	b.car_width=2.38
	for at in [left,right]:
		for dz in range(-10,7):
			check(b.contacts.contact(b,at+Vector2(0.,dz),0.,true)=="","Pump lane obstructed at "+str([at,dz]))
		check(b.legal_pose(at,0.),"Restore a driver at the pump")
	for n in Parking.count(relay):
		var bay:=Parking.slot(relay,n)
		var road:=Parking.entrance(bay)
		check(b.roads.contains(road,.1),"No approach to station parking")
		for i in 10:
			check(b.contacts.contact(b,road.lerp(Street.point(bay),i*.1),bay.yaw,true)=="","Bay blocked "+str(n))
	var parked:=b.parking.duplicate()
	b.set_destination(relay)
	b.start_auto()
	check(b.route.slot.kind=="pump" and Street.point(b.route.slot).is_equal_approx(left),"GPS approach to lane one")
	b.update_pumps([left,right])
	check(b.route.slot.kind=="lot","Both pumps busy, use a shop space")
	b.update_pumps([left])
	check(Street.point(b.route.slot).is_equal_approx(right) and b.hud.route(b.position_2d,relay)[-1].is_equal_approx(right),"Open second pump")
	play_route(b)
	check(b.driving and b.speed==0. and not b.automatic and b.parking==parked and not b.destination,"Pump stop stays seated without a new reservation")
	check(b.position_2d.is_equal_approx(right) and b.hud.action.text.contains("Fill up"),"Stopped gasoline prompt "+b.hud.action.text)
	press(b,KEY_E)
	check(visits==["fuel-0"] and not b.doors_open(),"Seated interaction")
	b.energy.kind="electric"
	b.hud.refresh(.2)
	check(b.hud.action.text.contains("Charge"),"Electric billing prompt")
	b.speed=.4
	b.nearest()
	press(b,KEY_E)
	check(visits.size()==1 and not b.fuel_station,"No service while moving")
	b.speed=0.
	b.position_2d=center+Vector2(0.,-7.05)
	b.nearest()
	check(not b.fuel_station,"No service outside pump range")
	b.position_2d=Parking.entrance(Parking.slot(relay,4))-Vector2(1.7,0.)
	b.nearest()
	press(b,KEY_G)
	if b.arrival:b.arrival.custom_step(2.)
	if b.exit_motion:b.arrival.custom_step(2.)
	check(not b.driving and b.parking.placeId==relay.id and b.can_board(),"Shop parking exits within boarding reach")
	var walk:=Street.door(relay)
	check(walk.distance_to(center)<17. and b.walkable(walk),"Walkable counter in service range")
	check(not b.walkable(center+Vector2(0.,14.)) and not b.walkable(center),"Counter and dispenser solid")
	for i in 53:check(b.walkable(walk-Vector2(0.,i*.1)),"Shop entrance open")
	b.position_2d=walk
	b.nearest()
	b.hud.timer=0.
	b.hud.refresh(1.)
	check(b.hud.action.text.contains("snacks"),"Counter prompt "+b.hud.action.text)
	press(b,KEY_E)
	check(visits==["fuel-0","fuel-0"],"On-foot interaction")
	for i in 600:
		if block.station.actor and block.station.actor.visible:break
		await process_frame
	check(block.station.actor and block.station.actor.visible and block.station.actor.rig,"Clerk and outfit loaded")
	var clerk:WeakRef=weakref(block.station.actor)
	b.position_2d=Vector2(415.,415.)
	b.stream()
	check(not clerk.get_ref(),"Station actor unloaded")
	b.free()
	data.vehicle=""
	b=make(data)
	b.position_2d=left+Vector2(-5.,-10.)
	b.set_destination(relay)
	b.start_auto()
	for i in range(ceili(b.route.length/.1)):
		var p:=b.route.line.sample_baked(i*.1)
		check(b.walkable(p),"Blocked pedestrian route at "+str(p))
	play_route(b)
	check(not b.driving and b.position_2d.distance_to(walk)<.1 and b.fuel_station==relay,"On-foot GPS terminates at counter")
	b.free()
	await process_frame
	print("Relay station checks ",errors)
	quit(int(not errors.is_empty()))

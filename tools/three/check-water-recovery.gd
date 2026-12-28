extends "check-district-network.gd"
## Headless. Use the real district, street controls, shared ride and chunk
## pipeline. Delay the garage reply to check input and late network packets.
const Trip=preload("res://scripts/travel.gd")
class TowAPI extends Node:
	var sent:Array=[]
	var tow:Callable
	var chunk:Callable
	func request_json(_path:String,_method:int,body:Dictionary,reply:Callable,_quiet:=false) -> void:
		sent.append(body)
		match body.action:
			"flood":tow=reply
			"chunks":chunk=reply
			"presence":
				if reply.is_valid():reply.call(true,{"players":[]},200)
	func post_json(path:String,body:Dictionary,reply:Callable) -> void:
		request_json(path,HTTPClient.METHOD_POST,body,reply)
class Host extends Node:
	var api:=TowAPI.new()
	var bootstrap:={"character":{"homeRegionId":"us-gulf-coast"}}
	var car_context:={"parking":{}}
	var directory_view
	var trip:=Trip.new()

func make_trip(sku:String) -> Host:
	var host:=Host.new()
	root.add_child(host)
	host.add_child(host.api)
	host.add_child(host.trip)
	var trip:=host.trip
	trip.game=host
	trip.region="us-gulf-coast"
	var data:=gulf()
	data.places.erase(data.origin)
	for p in data.places:p.merge({"roleId":"","serving":true,"isNpc":true})
	data.origin=home.merged({"x":1770.,"z":1450.,"kind":"start","id":""},true)
	data.places.append(home.merged({"residential":true},true))
	data.vehicle=sku
	data.boarded=true
	data.parking={"kind":"street","x":1780.,"z":1442.8,"yaw":-PI*.5}
	var b:=Offline.new()
	trip.add_child(b)
	b.setup(data)
	trip.attach(b)
	b.set_process(false)
	b.activity.set_process(false)
	trip.players.set_process(false)
	b.refresh_ring()
	b.build_more(100)
	return host

# Find a surveyed, unguarded shoreline. Do not disable barriers, paint
# water into the fixture or move through an unloaded block.
func approach(b:Street) -> Vector2:
	for x in range(1660,1890,2):
		for y in range(1350,1540,2):
			var p:=Vector2(x,y)
			if b.roads.water(p) or not b.roads.water(p+Vector2(1.,0.)):continue
			var clear:=true
			for i in 17:
				var q:=p+Vector2(.5*i,0.)
				if (i>=2 and not b.roads.water(q)) or b.contacts.contact(b,q,-PI*.5):
					clear=false
					break
			if clear:return p
	return Vector2.INF

func run() -> void:
	var host:=make_trip("puddlejumper-city-car-00")
	var trip:=host.trip
	var b:Street=trip.street
	var original:=b.position_2d
	var bank_edge:=Vector2(1706.66662597656,1585.)
	check(not b.roads.water(bank_edge) and b.roads.water(bank_edge+Vector2(.001,0.)),"Gulf survey matches server on a rounded float32 crossing")
	for edge in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		var edge_center:Vector2=b.extent*(Vector2.ONE+edge)*.5
		var heading:float=Vector2.UP.angle_to(edge)*-1.
		check(not b.roads.water(edge_center+edge*6.35),"Keep the edge sidewalk dry")
		for depth in [6.4,8.,12.]:
			var wet:Vector2=edge_center+edge*depth
			check(b.roads.water(wet) and not b.contacts.contact(b,wet,heading),"Car cannot reach open sea on "+str(edge))
		check(b.contacts.contact(b,edge_center+edge*16.,heading)=="District boundary","Driving beyond recovery area")
	b.position_2d=original
	b.speed=12.
	for i in 48:b.drive(Vector2.UP,1./90.)
	check(b.position_2d.x>1784. and not b.water_entry.is_finite(),"Gulf bridge is dry")
	var start:=approach(b)
	check(start.is_finite(),"Reachable unguarded shore")
	if not start.is_finite():
		host.free()
		quit(1)
		return
	b.position_2d=start
	var preview:=b.position_2d
	b.bicycle=true
	b.position_2d+=Vector2(2,0)
	b.check_water(start)
	check(not b.water_entry.is_finite(),"Bike cannot flood an owned car")
	b.bicycle=false
	b.dealer=Street.Dealer.new(b,{"id":"dealer","x":1600.,"z":1550.},Callable())
	b.dealer.seated=true
	b.dealer.testing=true
	b.check_water(start)
	check(not b.water_entry.is_finite(),"Dealer test drive excluded")
	b.dealer=null
	b.position_2d=preview
	b.speed=10.
	for i in 22:b.drive(Vector2.UP,1./90.)
	check(b.water_entry.is_finite() and not b.recovering,"Short dip")
	b.speed=-6.
	for i in 44:b.drive(Vector2.DOWN,1./90.)
	check(not b.water_entry.is_finite() and not b.recovering,"Reverse clears shallow dip")
	b.set_destination(cafe)
	trip.route=cafe
	b.speed=10.
	for i in 22:b.drive(Vector2.UP,1./90.)
	check(not b.recovering,"Separate dips do not accumulate")
	b.speed=0.
	for i in 90:b.drive(Vector2.ZERO,1./90.)
	check(not b.recovering,"Stationary car cannot gain wet distance")
	var rider:=make_trip("bike")
	var passenger:Street=rider.trip.street
	passenger.disembark()
	var own_bike:=passenger.parking.duplicate()
	var occupant:={"name":"Passenger","appearance":{}}
	var sample:Dictionary=trip.ride.pose()
	sample.at=1
	rider.trip.ride.notice({"token":"one","driver":false,"peer":occupant,"pose":sample,"vehicle":b.vehicle_id})
	trip.ride.notice({"token":"one","driver":true,"peer":occupant,"pose":sample,"vehicle":b.vehicle_id})
	b.speed=18.
	for i in 40:b.drive(Vector2.UP,1./90.)
	check(b.recovering and b.speed==0. and not b.automatic and not trip.ride.token,"Stop once and end shared ride")
	var jobs:=host.api.sent.filter(func(body):return body.action=="flood")
	check(jobs.size()==1,"One tow per crossing")
	if jobs.is_empty():quit(1);return
	var wet:=Street.point(jobs[0]).distance_to(Vector2(jobs[0].entryX,jobs[0].entryZ))
	check(wet>=b.car_length and wet<b.car_length+.25,"Actual car length "+str(wet))
	var leave:Dictionary=host.api.sent.filter(func(body):return body.get("operation")=="leave").front()
	rider.trip.ride.synced(true,{"ended":true,"pose":leave.pose},200,rider.trip.ride.sequence,{})
	check(not passenger.driving and passenger.bicycle and passenger.parking==own_bike,"Passenger retains own bike")
	check(passenger.walkable(passenger.position_2d) and not passenger.roads.water(passenger.position_2d),"Passenger exits on dry land")
	check(not rider.api.tow.is_valid(),"No rider damage")
	var slot:=Street.garage_slot(b.places.back(),true)
	var ack:={"damage":100,"repairCents":4050,"regionId":b.region,"parking":slot}
	host.api.tow.call(true,ack,200)
	check(b.exterior_model.get_meta("damage")==100,"Maximum visible damage after flood")
	check(b.pending_exit and not b.driving and host.api.chunk.is_valid(),"Wait for remote home block")
	host.api.chunk.call(true,{"chunks":[{"x":1,"z":1,"buildings":[]}]},200)
	b._process(.016)
	check(b.walkable(b.position_2d) and b.can_board() and not b.pending_exit,"Safe, boardable driveway")
	check(b.parking==Street.garage_slot(b.places.back()) and b.car.position==Vector3(b.parking.x,0.,b.parking.z),"Rendered garage bay")
	check(not host.car_context and not b.destination and not trip.route and b.hud.toast.contains("Towed home") and b.hud.toast.contains("Repair quote $40.50"),"GPS, feedback and old selection")
	trip.garage_received(true,{"damage":2,"wearCents":10,"repairCents":1},200,{"action":"impact"},0)
	check(b.hud.toast.contains("100%"),"Stale impact reply ignored")
	b.board(true)
	check(b.in_garage and b.driving and not b.recovering and not b.water_entry.is_finite(),"Can drive again for repair")
	rider.free()
	host.free()
	var rejected:=make_trip("puddlejumper-city-car-00")
	var c:Street=rejected.trip.street
	c.position_2d=start
	c.speed=18.
	for i in 55:c.drive(Vector2.UP,1./90.)
	check(c.recovering and rejected.api.tow.is_valid(),"Pending bank verification")
	if rejected.api.tow.is_valid():
		var dry_pose:=c.water_bank
		rejected.api.tow.call(false,{"error":{"message":"The car must be in open water."}},400)
		check(not rejected.trip.loading and c.driving and not c.recovering,"Rejected tow returns control")
		check(c.position_2d==dry_pose and not c.roads.water(c.position_2d) and c.wait_for_neutral,"Safe dry bank with throttle released")
		check(c.hud.toast.contains("No flood damage") and c.exterior_model.get_meta("damage",0)<100,"No false damage or validation jargon")
		c.wait_for_neutral=false
		c.speed=-5.
		c.drive(Vector2.DOWN,1./90.)
		check(c.position_2d.x<dry_pose.x and not c.water_entry.is_finite(),"Can back away from the bank")
	rejected.free()
	await process_frame
	print("Water recovery ",errors)
	quit(int(not errors.is_empty()))

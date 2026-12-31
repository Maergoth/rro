extends "check-shared-ride.gd"
## Run node tools/three/check-shared-ride.mjs --services. Use a local,
## disposable server and the same input, receipts and presence as play.
const Parking=preload("res://scripts/public_parking.gd")
const Counter=preload("res://scripts/road_services.gd")
var downloaded:Dictionary={}

func open_at(trip:Trip,site:Dictionary) -> Counter:
	var b:Street=trip.street
	b.nearest()
	press(b,KEY_E)
	var counter:Counter=trip.services if is_instance_valid(trip.services) else null
	check(is_instance_valid(counter),"Open "+site.name)
	if not counter:return null
	check(b.frozen and not b.hud.visible and counter.visible,"Counter owns input")
	trip.service_counter(site)
	check(trip.services==counter,"Only one counter opens")
	await until(func():return not counter.busy,site.name+" quote")
	for bounds:Vector2 in [Vector2(640.,360.),Vector2(1600.,900.)]:
		trip.size=bounds
		check(Rect2(Vector2.ZERO,bounds).encloses(counter.panel.get_global_rect()),"Counter fits "+str(bounds))
	return counter

func close_at(trip:Trip,cancel:=false) -> void:
	var b:Street=trip.street
	var original:=b.position_2d
	var modal:WeakRef=weakref(trip.services)
	if cancel:
		var event:=InputEventKey.new()
		event.keycode=KEY_ESCAPE
		event.pressed=true
		root.push_input(event)
		event.pressed=false
		root.push_input(event)
	else:trip.services.leave.pressed.emit()
	await process_frame
	check(not modal.get_ref() and not is_instance_valid(trip.services),"Counter released")
	check(not b.frozen and b.hud.visible and b.position_2d==original,"Return to the same spot")

func purchase(counter:Counter,key:String,paid:int,notice:String) -> void:
	var button:=counter.details.get_node_or_null(key) as Button
	check(button and not button.disabled,"Enabled offer "+key)
	if not button:return
	var bootstrap:Dictionary=counter.trip.game.bootstrap
	var balance:=int(bootstrap.character.cashCents)
	# Real pointer input, then a second signal before either HTTP reply.
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=button.get_global_rect().get_center()
	event.global_position=event.position
	for pressed in [true,false]:
		event.pressed=pressed
		root.push_input(event.duplicate(),true)
	check(counter.submitted and button.disabled and counter.leave.disabled,"Locked after clicking "+key)
	button.pressed.emit()
	counter.close()
	check(not counter.is_queued_for_deletion(),"Finish payment before closing")
	await until(func():return not counter.busy,key+" receipt")
	check(counter.message.text.contains(notice) and counter.message.text.contains(Counter.UI.money(paid)),"Payment feedback for "+key+" — "+counter.message.text)
	check(not counter.leave.disabled and not counter.details.has_node(key),"Purchased offer withdrawn")
	check(bootstrap.character.cashCents==balance-paid and bootstrap.inventory.cashCents==balance-paid,"Wallet and inventory debited once")
	check(counter.cash.text.contains(Counter.UI.money(balance-paid)),"Wallet readout")

func aim_handle(b:Street,at:Vector3) -> void:
	var diff:=at-b.lens.position
	b.pitch=asin(diff.normalized().y)
	b.yaw=-Vector2.UP.angle_to(Vector2(diff.x,diff.z))
	b.update_camera()
	b.nearest()
	b.hud.refresh(.1)

func primary(b:Street,down:=true) -> void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	b.focused=true
	b._input(e)

func reach(b:Street,site:Dictionary,point:Vector2) -> void:
	b.position_2d=point
	b.stream()
	var key:=Street.Preparation.cell(site)
	await until(func():return b.map_blocks.has(key),"Stream real block for "+site.id)
	b.build_more(3)
	check(b.batches.has(key),"Built "+site.id)
	if b.driving:
		b.in_garage=false
		b.yaw=0.
		b.car.position=Vector3(point.x,0.,point.y)
		b.car.rotation.y=0.
		check(b.legal_pose(point,0.),"Valid pump stop")
	else:check(b.walkable(point),"Walkable counter "+site.id)
	b.update_camera()
	b.nearest()

# A second real account approaches the other lane. Use a separate street
# and stream the same station, so no local car or handle can pass this check.
func observer(electric:bool,site:Dictionary) -> TestGame:
	var game:=TestGame.new()
	root.add_child(game)
	game.add_child(game.api)
	game.api.server_url="http://127.0.0.1:"+OS.get_environment("RIDE_PORT")
	game.api.session_token=OS.get_environment("RIDE_A" if electric else "RIDE_B")
	var trip:=game.trip
	game.add_child(trip)
	trip.game=game
	trip.region="us-mid-atlantic"
	trip.size=Vector2(1600,900)
	downloaded={}
	game.api.post_json("/v1/commute",{"action":"start","regionId":trip.region},func(ok,data,_status):
		if ok:downloaded=data)
	if not await until(func():return not downloaded.is_empty(),"Observer street start"):return null
	var b:=Offline.new()
	trip.add_child(b)
	trip.street=b
	b.moved.connect(trip.stream)
	b.setup(downloaded)
	b.set_process(false)
	b.activity.set_process(false)
	b.board()
	await reach(b,site,Street.point(site)+Vector2(-3.7,0.))
	trip.players=StreetPlayers.new()
	trip.players.setup(trip)
	trip.players.set_process(false)
	return game

func share(driver:Trip,viewer:Trip) -> void:
	for peers in [driver.players,viewer.players]:
		if peers.waiting:await peers.position_reported
		peers.report()
		if peers.waiting:await peers.position_reported
	# position_reported unblocks the sender before applying its incoming roster.
	await process_frame
	viewer.players.animate(.016)

func visit(electric:bool) -> void:
	var game:=TestGame.new()
	root.add_child(game)
	game.add_child(game.api)
	game.api.server_url="http://127.0.0.1:"+OS.get_environment("RIDE_PORT")
	game.api.session_token=OS.get_environment("RIDE_B" if electric else "RIDE_A")
	game.api.request_failed.connect(func(reason:String):print("Service request failed ",reason))
	game.bootstrap={}
	game.api.get_json("/v1/bootstrap",func(ok,data,_status):
		if ok:game.bootstrap=data)
	if not await until(func():return not game.bootstrap.is_empty(),"Bootstrap"):return
	var trip:=game.trip
	game.add_child(trip)
	trip.game=game
	trip.region="us-mid-atlantic"
	trip.size=Vector2(1600,900)
	downloaded={}
	game.api.post_json("/v1/commute",{"action":"start","regionId":trip.region},func(ok,data,_status):
		if ok:downloaded=data)
	if not await until(func():return not downloaded.is_empty(),"Street start"):return
	var b:=Offline.new()
	trip.add_child(b)
	b.setup(downloaded)
	b.set_process(false)
	b.activity.set_process(false)
	trip.attach(b)
	b.board()
	var site:Dictionary=b.places.filter(func(p):return p.id=="fuel-0")[0]
	var clinic:Dictionary=b.places.filter(func(p):return p.id=="clinic-0")[0]
	var funds:=int(game.bootstrap.character.cashCents)
	var fill:=1050 if electric else 1140
	check(b.energy.electric==electric and b.energy.percent==(50 if electric else 75),"Initial server gauge")
	await reach(b,site,Street.point(site)+Vector2(3.7,0.))
	var peer:=await observer(electric,site)
	if not peer:return
	var viewer:=peer.trip
	var roster:Dictionary=viewer.players.others
	var driver_id:=str(game.bootstrap.character.id)
	await share(trip,viewer)
	check(roster.has(driver_id),"Second driver sees approaching car "+str([driver_id,roster.keys(),viewer.street.position_2d,b.position_2d]))
	if not roster.has(driver_id):return
	var original:Node3D=roster[driver_id].node
	exit_driver_door(b)
	if b.exit_motion:b.arrival.custom_step(2.)
	await until(func():return not trip.waiting,"Pump parking saved")
	check(not is_instance_valid(trip.services) and not b.driving and not b.frozen,"Driver gets out directly at the pumps")
	await reach(b,site,Street.point(site)+Vector2(5.75 if electric else 1.8,1.1))
	var refuel=b.refuel
	var handle=refuel.available
	check(is_instance_valid(handle) and handle.electric==electric,"Matching dispenser alongside parked car")
	if not is_instance_valid(handle):return
	await share(trip,viewer)
	var parked:=driver_id+"/park"
	check(roster.has(parked) and roster[parked].node==original and not roster[parked].tag.visible and roster[driver_id].mode=="foot","Driver exits without losing their car or duplicating nameplates")
	check(viewer.street.occupied_pumps.has(Street.point(b.parking)),"Maps still sees the occupied pump")
	check(Parking.destination(site,false,viewer.street.occupied_pumps).x<site.x,"Maps routes the second driver to the opposite lane")
	var grip:Vector3=handle.holster*Vector3(0,-.09,.224)
	aim_handle(b,grip)
	primary(b)
	primary(b,false)
	await until(func():return not refuel.busy,"Handle quote")
	check(refuel.active==handle and refuel.info.get("fillCents")==fill and not b.can_board(),"Picked up physical handle at quoted price "+b.hud.toast)
	if not refuel.active:return
	await share(trip,viewer)
	var remote=roster[driver_id].get("handle")
	check(is_instance_valid(remote) and remote.held_by==driver_id and remote.unlatched and not remote.socket_open and remote.electric==electric and remote.lane==handle.lane,"Second driver sees the correct handle lifted and the cover open before docking")
	if not is_instance_valid(remote):return
	aim_handle(b,handle.socket.origin)
	primary(b)
	primary(b,false)
	check(refuel.connected and handle.pose.is_equal_approx(handle.socket),"Handle in port")
	aim_handle(b,handle.socket*Vector3(0,-.07,.207))
	primary(b)
	primary(b,false)
	await until(func():return not refuel.busy,"Short tap")
	check(not refuel.trigger and refuel.started<0 and game.bootstrap.character.cashCents==funds,"Tap released before response cannot start flow")
	await share(trip,viewer)
	check(remote.socket_open and not remote.squeezing and remote.pose.is_equal_approx(handle.socket),"Observers see the disconnected trigger and the same inlet position")
	primary(b)
	await until(func():return refuel.started>=0,"Trigger engaged")
	if refuel.started<0:return
	await share(trip,viewer)
	check(remote.squeezing,"Trigger motion follows held pump")
	var stop:=Time.get_ticks_msec()+14000
	while refuel.trigger and Time.get_ticks_msec()<stop:
		b.nearest()
		await process_frame
	primary(b,false)
	await until(func():return not refuel.busy,"Fill receipt")
	check(b.energy.revision==1 and b.energy.percent==100 and not b.driving and not b.frozen,"Inlet shut off at full")
	check(game.bootstrap.character.cashCents==funds-fill and game.bootstrap.inventory.cashCents==funds-fill,"Single wallet debit")
	check(handle.digits.text.contains(Counter.UI.money(fill)),"Physical meter price "+handle.digits.text)
	press(b,KEY_E)
	aim_handle(b,grip)
	primary(b)
	primary(b,false)
	check(not refuel.busy_hands() and b.can_board(),"Put the handle back before driving")
	await share(trip,viewer)
	check(not remote.held_by and not remote.has_port and not roster[driver_id].has("handle"),"Returned handle released for the second driver")
	b.board()
	await share(trip,viewer)
	check(not roster.has(parked) and roster[driver_id].node==original and roster[driver_id].tag.visible,"Boarding keeps the same car for observers")
	viewer.players.depart()
	peer.queue_free()
	var bay:=Parking.slot(site,11 if electric else 6)
	b.build_more(8)
	stop_in_space(b,bay,Vector2(.12,.15),PI+.056)
	exit_driver_door(b)
	if b.exit_motion:b.arrival.custom_step(2.)
	await until(func():return not trip.waiting,"Station parking saved")
	check(not b.driving and b.parking.get("placeId")==site.id and b.parking.bay==bay.bay,"Park for the shop")
	await reach(b,site,Street.door(site))
	var counter:=await open_at(trip,site)
	check(counter.details.get_child_count()==3,"Three snack choices on foot")
	check(counter.details.get_node("trail-mix").disabled==not electric,"Unaffordable snack disabled")
	var snack:="citrus-cup" if electric else "oat-bar"
	await purchase(counter,snack,225 if electric else 125,"Packed")
	await close_at(trip,true)
	counter=await open_at(trip,site)
	check(counter.info.snack.id==snack and counter.message.text.contains("Already packed"),"Snack persists on revisit")
	await close_at(trip)
	await reach(b,clinic,Street.door(clinic))
	counter=await open_at(trip,clinic)
	check(counter.clinic and counter.details.has_node("doctor"),"Offer treatment after injury")
	if electric:
		await purchase(counter,"doctor",2500,"restored")
		var health:Dictionary=game.bootstrap.vitals
		check(health.physical==health.physicalMax and health.mental==health.mentalMax,"Physical and mental health both restored")
		await close_at(trip,true)
		counter=await open_at(trip,clinic)
		check(not counter.details.has_node("doctor") and counter.message.text.contains("good health"),"No second payment for full health")
	else:
		var offer:=counter.details.get_node("doctor") as Button
		check(offer.disabled and offer.text.contains("Low funds"),"Cannot overdraw at the clinic")
	await close_at(trip)
	trip.players.depart()
	game.queue_free()
	await process_frame

func run() -> void:
	if not OS.get_environment("RIDE_PORT").is_valid_int():
		quit(1)
		return
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	Street.Bindings.apply(Street.Bindings.defaults())
	await visit(false)
	await visit(true)
	print("Road services checks ",errors)
	quit(1 if errors else 0)

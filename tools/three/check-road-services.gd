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

func refresh(counter:Counter) -> void:
	var retry:=counter.details.get_child(0) as Button
	check(retry and retry.text=="Refresh" and not counter.leave.disabled,"Retry or leave after failure")
	if retry:retry.pressed.emit()
	await until(func():return not counter.busy,"Refresh after rejected request")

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
	# Escape while the opening read is in flight. A stale quote must not
	# reopen a counter or move money after the player leaves.
	press(b,KEY_E)
	await close_at(trip,true)
	var counter:=await open_at(trip,site)
	if not counter:return
	check(counter.info.fillCents==fill and counter.pump and counter.details.get_node("fill").text.begins_with("Charge" if electric else "Fill"),"Correct pump and quoted price")
	counter._buy("fill",fill+1)
	await until(func():return not counter.busy,"Stale quote response")
	check(not counter.message.text.is_empty() and game.bootstrap.character.cashCents==funds,"Price change rejected without debit")
	await refresh(counter)
	await purchase(counter,"fill",fill,"Vehicle full")
	check(b.energy.revision==1 and b.energy.percent==100 and b.driving,"Fill updates dashboard in seat")
	await close_at(trip)
	# Simulate reopening an old client after a different session refilled.
	b.energy.revision=0
	b.energy.meters=9000.
	counter=await open_at(trip,site)
	await refresh(counter)
	check(b.energy.revision==1 and b.energy.percent==100 and counter.message.text.contains("full"),"Refresh recovers an older tank revision")
	await close_at(trip,true)
	var bay:=Parking.first(site)
	b.position_2d=Parking.entrance(bay)+Vector2(1.7 if bay.bay<3 else -1.7,0.)
	b.nearest()
	press(b,KEY_G)
	if b.arrival:b.arrival.custom_step(2.)
	if b.exit_motion:b.arrival.custom_step(2.)
	await until(func():return not trip.waiting,"Station parking saved")
	check(not b.driving and b.parking.get("placeId")==site.id,"Park for the shop")
	await reach(b,site,Street.door(site))
	counter=await open_at(trip,site)
	check(not counter.pump and counter.details.get_child_count()==3,"Three snack choices on foot")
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

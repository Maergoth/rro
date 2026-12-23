extends "check-dealer.gd"
## Manual garage entry in the real streamed lot. No live account or graphics.
func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var shop:={"id":"car-shop-3","kind":"dealer","branchName":"Northeast Motors","name":"Car shop",
		"x":220,"z":250,"facing":-1,"mine":false,"accessible":true}
	var data:=fixture(14.)
	data.places.append(shop)
	data.origin=shop
	data.boarded=true
	data.damage=34
	data.parking={"x":226.,"z":242.8,"kind":"street","yaw":-PI*.5}
	var b:=make(data)
	var d=b.dealer
	var yard:Lot=d.lot()
	var bay:Vector2=d.entrance+Vector2(0.,28.5)
	check(b.driving and yard and not d.at_lift(),"No lift at curb")
	var saved:=b.parking.duplicate(true)
	var quote:=inventory(d)
	var sku:=b.vehicle_id
	var item:=own(sku)
	item.repairAt=1800000010101
	quote.items=[item]
	var calls:=[]
	b.garage_request.connect(func(body):calls.append(body))
	check(d.apply_stock(quote.duplicate(true)),"Initial stock")
	var max_height:=0.
	# All trims fit down the center aisle. The displays and cabinet stop
	# movement outside the approach and the back wall stays solid.
	var actual:=Vector2(b.car_length,b.car_width)
	for model in d.stock:
		for variant in model.variants:
			b.car_length=variant.size[0]
			b.car_width=variant.size[1]
			max_height=maxf(max_height,variant.size[2])
			for i in 101:
				var point:Vector2=d.entrance+Vector2(0.,5.+i*.25)
				check(b.contacts.contact(b,point,PI,true).is_empty(),"Clear approach "+variant.key)
	check(max_height+.027<2.64,"All vehicle heights clear lintel")
	b.car_length=actual.x
	b.car_width=actual.y
	check(b.contacts.contact(b,bay+Vector2(0,3.),PI,true)=="Obstacle","Solid end wall")
	check(b.contacts.contact(b,d.entrance+Lot.location(4),PI,true)=="Parked car","Display collision")
	b.position_2d=d.entrance+Vector2(0.,5.)
	b.yaw=PI
	for i in 800:
		b.speed=3.
		b.drive(Vector2.ZERO,1./90.)
		if b.position_2d.y>=bay.y-.08:break
	check(b.position_2d.distance_to(bay)<.1 and not d.at_lift(),"Drive into bay with speed lock")
	b.hud.refresh(3.)
	check(yard.service_sign.text=="STOP" and b.hud.action.text.contains("Stop"),"Stop cue")
	press(b,KEY_E)
	check(not d.menu_open() and not calls,"No repairs in motion")
	b.speed=0.
	var trip:=FakeTrip.new()
	trip.street=b
	root.add_child(trip)
	var players:=StreetPlayers.new()
	players.setup(trip)
	players.set_process(false)
	await players.confirm_driver(true)
	var report:Dictionary=trip.game.api.sent.back()
	check(report.stopped and report.mode=="car" and report.vehicle==sku and report.z==b.position_2d.y,"Report stopped driver in the bay")
	await players.confirm_driver(true)
	check(trip.game.api.sent.size()==1,"Reuse fresh stationary report")
	trip.free()
	b.hud.refresh(3.)
	check(yard.service_sign.text=="READY" and b.hud.action.text.contains("E    Review"),"Ready cue")
	check(not yard.in_bay(bay+Vector2(1.51,0),PI) and not yard.in_bay(bay+Vector2(0,1.26),PI) and not yard.in_bay(bay,PI*.5),"Out of bounds")
	d.seated=true
	check(not d.at_lift(),"Test drive cannot be repaired")
	d.seated=false
	b.ride=FakeRide.new()
	check(not d.at_lift(),"No passenger access")
	b.ride=null
	check(d.at_lift() and b.legal_pose(b.position_2d,b.yaw),"Stopped on lift and resumable")
	var stopped:=b.position_2d
	press(b,KEY_E)
	check(d.sheet.drive_in and calls.back().action=="view" and not d.sheet.buttons.has("confirm"),"Check quote first")
	press(b,KEY_ESCAPE)
	d.received(true,quote.duplicate(true),calls.back())
	check(not d.menu_open() and not b.frozen and b.driving and calls.size()==1,"Esc during quote returns to driver")
	press(b,KEY_E)
	d.received(true,quote.merged({"cash":100},true),calls.back())
	check(d.sheet.buttons.confirm.disabled,"Insufficient funds")
	d.request("service")
	check(calls.size()==2,"No payment while unaffordable")
	d.sheet.buttons.back.pressed.emit()
	press(b,KEY_E)
	d.received(true,quote.duplicate(true),calls.back())
	check(not d.sheet.buttons.confirm.disabled and not d.sheet.buttons.has("collect"),"Only own car on lift")
	d.sheet.buttons.confirm.pressed.emit()
	d.sheet.buttons.confirm.pressed.emit()
	press(b,KEY_ESCAPE)
	check(calls.size()==4 and d.menu_open() and d.pending=="service","Duplicate pay and Esc ignored while paying")
	check(calls.back()=={"action":"service","pickupRegion":b.region,"pickupShop":shop.id,"sku":sku,
		"repairCents":item.repairCents,"repairAt":item.repairAt},"Exact work order")
	d.received(false,{"error":{"message":"Refresh quote"}},calls.back())
	check(b.exterior_model.get_meta("damage")==34,"Rejected repair keeps existing dents")
	check(d.sheet.buttons.has("retry") and d.sheet.drive_in,"Quote rejection stays in car")
	d.sheet.buttons.retry.pressed.emit()
	d.received(true,quote.duplicate(true),calls.back())
	d.sheet.buttons.confirm.pressed.emit()
	quote.cash-=item.repairCents
	item.merge({"wearCents":0,"damage":0,"repairCents":0,"monthlyCents":63500},true)
	d.received(true,quote.duplicate(true),calls.back())
	check(not d.menu_open() and not b.frozen and b.driving and b.hud.toast.contains("Repaired"),"Success returns to driving")
	check(b.exterior_model.get_meta("damage")==0 and b.exterior_model.get_meta("hood_material").get_shader_parameter("deformation").x==0.,"Repair removes exterior and driver hood damage")
	check(d.current_car().damage==0 and b.position_2d==stopped and b.parking==saved and events.is_empty(),"Repair without changing parking")
	press(b,KEY_E)
	d.received(true,quote.duplicate(true),calls.back())
	check(not d.sheet.buttons.has("confirm"),"No charge if undamaged")
	press(b,KEY_ESCAPE)
	for i in 800:
		b.speed=-3.
		b.drive(Vector2.ZERO,1./90.)
		if b.position_2d.y<=d.entrance.y+5.1:break
	check(not d.at_lift() and b.position_2d.y<=d.entrance.y+5.1,"Clear exit")
	b.free()
	data.erase("boarded")
	data.resume={"vehicle":sku,"x":stopped.x,"z":stopped.y,"yaw":PI}
	var resumed:=make(data)
	check(resumed.driving and resumed.dealer.at_lift() and resumed.position_2d==stopped and resumed.parking==saved,"Resume at lift")
	resumed.free()
	await process_frame
	print("Drive-in garage checks, errors ",errors)
	quit(1 if errors else 0)

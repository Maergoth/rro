extends "check-local-directory.gd"
## Run node tools/three/check-shared-ride.mjs --tow against a disposable host.
var start_data:Dictionary={}

func service_button(app,key:String) -> bool:
	if not app.buttons.has(key):
		check(false,"Missing "+key+" in "+str(app.buttons.keys())+" "+app.notice)
		return false
	await press_control(app.buttons[key],key)
	return await until(func():return not app.pending,key+" request completed")

func bounds(app) -> void:
	var sheet:=Rect2(Vector2.ZERO,app.size).grow(.5)
	for b:Button in app.buttons.values():
		var local:=b.get_global_rect()
		local.position-=app.global_position
		check(sheet.encloses(local),"Tow control stays in the phone "+b.name)

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	game=Local.new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.api.get_json("/v1/bootstrap",func(ok,data,_status):
		if ok:game.bootstrap=data)
	if not await until(func():return not game.bootstrap.is_empty(),"initial session"):
		quit(1)
		return
	const REGION:="us-mid-atlantic"
	game.api.post_json("/v1/commute",{"action":"start","regionId":REGION},func(ok,data,_status):
		if ok:start_data=data)
	if not await until(func():return not start_data.is_empty(),"commute start"):
		quit(1)
		return
	var trip:=Trip.new()
	game.add_child(trip)
	game.travel=trip
	trip.game=game
	trip.region=REGION
	trip.size=Vector2(1600,900)
	var b:=Offline.new()
	trip.add_child(b)
	b.setup(start_data)
	b.set_process(false)
	trip.attach(b)
	check(b.energy.empty() and b.energy.electric,"Load depleted car from server")
	var original:=b.position_2d
	var funds:=int(game.bootstrap.character.cashCents)
	trip.read_directory("phone")
	var panel=game.directory_view
	await until(func():return panel.phone.lift==1.,"raise phone")
	await tile("Utilities")
	await tile("Tow")
	var app=panel.launcher.body
	if not await until(func():return not app.pending,"load quote"):
		quit(1)
		return
	bounds(app)
	check(app.buttons.has_all(["tow","rescue"]) and not app.buttons.has("charge"),"Towing and emergency options on foot")
	await service_button(app,"rescue")
	await rotate_grip()
	bounds(app)
	await dock("Back")
	check(panel.tab=="tow" and not app.selected and b.energy.empty(),"Back cancels without purchase")
	await press_control(app.buttons.maps,"Maps from Tow")
	check(panel.tab=="maps","Maps opens from service")
	await press_control(panel.launcher.body.tow,"Maps roadside shortcut")
	app=panel.launcher.body
	await until(func():return not app.pending,"quote from Maps")
	check(panel.tab=="tow" and app.buttons.has("rescue"),"Tow opens from Maps")
	app.state.rescueCents+=1
	await service_button(app,"rescue")
	await service_button(app,"confirm")
	check(app.notice and b.energy.empty() and game.bootstrap.character.cashCents==funds,"Requote a stale price without charging or replaying")
	await service_button(app,"rescue")
	var price:=int(app.state.rescueCents)
	await service_button(app,"confirm")
	funds-=price
	check(b.energy.percent==15 and not app.buttons.has("rescue"),"Emergency service updates battery")
	check(game.bootstrap.character.cashCents==funds and game.bootstrap.inventory.cashCents==funds,"Payment reaches both balances")
	bounds(app)
	await rotate_grip()
	await service_button(app,"tow")
	await service_button(app,"cancel")
	check(b.position_2d==original and b.parking.x==170.,"Cancel leaves player and car in place")
	await service_button(app,"tow")
	price=int(app.state.towCents)
	await service_button(app,"confirm")
	funds-=price
	check(game.bootstrap.character.cashCents==funds and b.position_2d==original,"Tow moves only the car and charges once")
	check(b.car.position==Vector3(b.parking.x,0.,b.parking.z) and b.parking.x!=170.,"Authoritative parking reaches the street")
	check(not app.buttons.has("tow"),"Cannot tow again from home")
	panel.close()
	await process_frame
	# Go inside to charge at the actual residence, keeping the saved car.
	trip.players.depart()
	game.travel=null
	trip.free()
	game.api.post_json("/v1/housing/visits",{"action":"enter","ownerId":game.bootstrap.character.id},func(ok,data,_status):
		if ok:visit=data)
	if not await until(func():return not visit.is_empty(),"home visit"):
		quit(1)
		return
	await open("phone")
	panel=game.directory_view
	await until(func():return panel.phone.lift==1.,"phone indoors")
	panel.launcher.open_app("tow")
	app=panel.launcher.body
	await until(func():return not app.pending,"home quote")
	check(app.buttons.has("charge") and not app.buttons.has("tow"),"Home outlet available only after towing home")
	await service_button(app,"charge")
	price=int(app.state.homeCents)
	await service_button(app,"confirm")
	funds-=price
	check(app.state.percent==100 and not app.buttons.has("charge"),"One paid charge fills the battery")
	await service_button(app,"refresh")
	check(game.bootstrap.character.cashCents==funds and app.state.percent==100,"Server persists payment and charged state")
	panel.close()
	game.queue_free()
	await process_frame
	print("Tow and charging checks ",errors)
	quit(1 if errors else 0)

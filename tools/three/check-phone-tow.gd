extends "check-local-directory.gd"
## Run node tools/three/check-shared-ride.mjs --tow against a disposable host.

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

func help_pages(panel) -> void:
	await tile("Support")
	var help=panel.launcher.tools
	await tap("Map credits")
	check(help.article=="Map credits","Open map data sources from Support")
	var links=help.content.find_children("*","LinkButton",true,false)
	check(links.size()==4 and links[2].uri=="https://www.openstreetmap.org/copyright","Reachable map source links")
	await dock("Back")
	check(not help.article and button("Copy support details")!=null,"Back returns to support topics")
	await process_frame
	help.list.ensure_control_visible(button("Restaurant building"))
	await process_frame
	var position:int=help.list.scroll_vertical
	check(position>0,"Long help list scrolls to building directions")
	await tap("Restaurant building")
	check(help.article=="Restaurant building","Open a topic below the first screen")
	await tap("‹")
	await process_frame
	await process_frame
	check(help.list.scroll_vertical==position,"Results button restores the topic position")
	help.filter.text="version"
	help.filter.text_changed.emit(help.filter.text)
	check(button("Copy support details")!=null,"Support diagnostics are searchable")
	help.filter.text="nothing has this phrase"
	help.filter.text_changed.emit(help.filter.text)
	check(not help.items.get_child_count() and panel.notice.text.begins_with("Nothing found"),"A failed search explains how to recover")
	help.filter.text="charge emergency"
	help.filter.text_changed.emit(help.filter.text)
	await process_frame
	await tap("Gas, charging")
	check(help.article=="Gas, charging and emergency service","Find help by words in any order")
	await rotate_grip()
	check(help.content.size.x<=help.reader.size.x and help.article!="","Article reflows on rotation")
	await dock("Back")
	check(panel.tab=="support" and help.filter.text=="charge emergency" and button("Gas, charging")!=null,"Keep the search when leaving an article")
	await rotate_grip()
	await dock("Back")
	check(panel.tab=="utilities","Leave help for the same folder")

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	game=Local.new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var city=await arrive_at("driver")
	if not city:
		quit(1)
		return
	var b=city.stops
	check(b.energy.empty() and b.energy.electric,"Load depleted car from server")
	var original:Vector2=city.player
	var parked:Vector2=city.car.center
	var funds:=int(game.bootstrap.character.cashCents)
	city.release()
	game.read_local("phone",city.capture,{},city.camera)
	if not await until(func():return game.directory_view and not game.directory_view.busy and game.directory_view.phone.lift==1.,"raise phone"):
		quit(1)
		return
	var panel=game.directory_view
	await tile("Utilities")
	await help_pages(panel)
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
	check(panel.tab=="maps" and panel.launcher.body.city==city,"Maps opens from service")
	await press_control(panel.launcher.body.tow,"Maps roadside shortcut")
	app=panel.launcher.body
	if not await until(func():return panel.tab=="tow" and not app.pending,"quote from Maps"):
		quit(1)
		return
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
	check(city.player==original and city.car.center==parked,"Cancel leaves player and car in place")
	await service_button(app,"tow")
	price=int(app.state.towCents)
	await service_button(app,"confirm")
	funds-=price
	check(game.bootstrap.character.cashCents==funds and city.player==original,"Tow moves only the car and charges once")
	var relay:Vector2=city.car.center
	check(parked!=relay and city.destination.get("id")=="car" and "Relay" in app.notice,"Authoritative parking reaches the street")
	panel.close()
	city=await arrive_at("resume")
	if not city:
		quit(1)
		return
	check(city.car.center.distance_to(relay)<.01 and city.player.distance_to(original)<.01,"Rejoin preserves tow and player location")
	city.release()
	game.read_local("phone",city.capture,{},city.camera)
	if not await until(func():return game.directory_view and not game.directory_view.busy and game.directory_view.phone.lift==1.,"raise phone at Relay"):
		quit(1)
		return
	panel=game.directory_view
	panel.launcher.open_app("tow")
	app=panel.launcher.body
	await until(func():return not app.pending,"quote for home delivery")
	await service_button(app,"tow")
	check(app.buttons.has_all(["home","relay"]),"Both destinations available")
	await service_button(app,"home")
	await rotate_grip()
	bounds(app)
	check(app.home_lot==city.owned.lot and city.owned.address in app._detail("tow"),"Confirm the saved address")
	await service_button(app,"cancel")
	check(city.car.center==relay and game.bootstrap.character.cashCents==funds,"Cancelling home tow is free")
	await service_button(app,"tow")
	check(not app.home_lot,"New quote defaults to Relay")
	await service_button(app,"home")
	await service_button(app,"confirm")
	funds-=price
	var delivered:Vector2=city.car.center
	check(delivered!=relay and city.owned.address in app.notice and city.destination.id=="car","Home tow reaches Maps")
	check(game.bootstrap.character.cashCents==funds and city.player==original,"Home tow bills once, leaving the walker in place")
	panel.close()
	city=await arrive_at("resume")
	if not city:
		quit(1)
		return
	check(city.car.center.distance_to(delivered)<.01 and city.player.distance_to(original)<.01,"Rejoin preserves home delivery")
	# Start a second leg with the saved EV parked at the actual home outlet.
	city=await arrive_at("outlet")
	if not city:
		quit(1)
		return
	# The server enables home charging only after the walker reports a position on this deed.
	if not city.reporting:city.report()
	await city.received
	city.release()
	game.read_local("phone",city.capture,{},city.camera)
	if not await until(func():return game.directory_view and not game.directory_view.busy and game.directory_view.phone.lift==1.,"phone beside car"):
		quit(1)
		return
	panel=game.directory_view
	panel.launcher.open_app("tow")
	app=panel.launcher.body
	await until(func():return not app.pending,"home quote")
	check(app.buttons.has("charge") and city.car.near_door(city.player),"Home outlet available beside the parked car")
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

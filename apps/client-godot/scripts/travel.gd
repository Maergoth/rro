extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## Boarding, choosing a stop and driving share the same street and camera.
const UI=preload("res://scripts/atlas_ui.gd")
const PATH:="/v1/commute"
const WHITE=Color("fbfeff")
var game
var source
var source_mode:int
var choice
var ride
var chunk_started:=0
var curb_arrival:Dictionary={}
var status:Label
var direct:Callable
var route:Dictionary
var region:String
var street
var vehicle:String
var loading:=false
var leaving:=false
var waiting:=false
var queued:Dictionary={}
var departure:=false
var parked_again:=false
var tow_notice:=""
var damage_epoch:=0 # Ignore impact replies predating a tow, repair or change of vehicle.
var origin_id:=""
var shift_report:Dictionary={}
var report
var request_number:=0
var players
const Threshold=preload("res://scripts/home_threshold.gd")
var threshold:Threshold
var lot_editor
var tour
var dining
var services
var places_pending:=false

func setup(host,destination:Dictionary,quick:Callable,origin:="",outside=null) -> void:
	game=host
	route=destination
	direct=quick
	region=route.regionId
	departure=route.get("outside",false) or not origin.is_empty()
	origin_id=origin
	source=game.career_view
	if is_instance_valid(source):
		source_mode=source.process_mode
		source.process_mode=PROCESS_MODE_DISABLED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if outside:
		attach(outside)
		street.Hitches.watch(street,street.stage)
		street.show()
		street.capture()
		if not street.map_blocks.has(street.last_block):stream(street.position_2d.x,street.position_2d.y)
		return
	status=UI.text(self,Rect2(410,762,780,62),"Heading outside…",22,WHITE,760,HORIZONTAL_ALIGNMENT_CENTER)
	status.add_theme_stylebox_override("normal",UI.box(Color("092638ee"),Color.TRANSPARENT,22))
	loading=true
	var car=game.get("car_context")
	if not departure and car and car.regionId==region:origin_id=car.originId
	game.api.post_json(PATH,{"action":"start","regionId":region,"destinationId":route.get("id",""),"originId":origin_id,"resume":route.get("resume",false)},received)

func _input(event:InputEvent) -> void:
	if game is Node and is_instance_valid(game.get("directory_view")):return
	if is_instance_valid(street) and street.hud.map_open:return
	if leaving or not event.is_action_pressed("ui_cancel"):return
	if is_instance_valid(report):
		get_viewport().set_input_as_handled()
		report.back(true)
		return
	if is_instance_valid(street) and not street.choosing:return
	get_viewport().set_input_as_handled()
	if departure and not is_instance_valid(street):return
	if is_instance_valid(choice):choice.go_back()
	else:cancel()

func service_counter(site:Dictionary) -> void:
	if loading or leaving or is_instance_valid(services) or street.frozen or street.driving:return
	services=preload("res://scripts/road_services.gd").new()
	add_child(services)
	services.setup(self,site)

func attach(view) -> void:
	street=view
	vehicle=street.vehicle_id
	if street.get_parent()!=self:add_child(street)
	if is_instance_valid(street.angling):street.angling.queue_free()
	street.angling=preload("res://scripts/fishing.gd").new()
	street.angling.setup(self)
	ride=preload("res://scripts/ride_session.gd").new()
	add_child(ride)
	ride.setup(self)
	street.moved.connect(stream)
	street.enter.connect(arrive)
	street.parked.connect(park)
	street.mileage.connect(report_mileage)
	street.fuel_requested.connect(service_counter)
	street.refuel.trip=self
	street.clinic_requested.connect(service_counter)
	street.energy.sending=false
	street.boarded.connect(choose_destination)
	street.shop_homes_requested.connect(shop_homes)
	street.build_requested.connect(build_on_site)
	street.back.connect(street_back)
	street.garage_request.connect(garage_request)
	street.directory_requested.connect(read_directory)
	street.places_wanted.connect(refresh_places)
	# Keys and invitations can arrive mid-drive. Poll the light places list
	# so the map, GPS list and door prompts catch up without a new trip.
	var places_timer:=Timer.new()
	places_timer.wait_time=20.
	places_timer.timeout.connect(refresh_places)
	add_child(places_timer)
	places_timer.start()
	# Other players in this block and the eight around it. Freed with the trip,
	# which removes this player from everyone's street at once.
	players=preload("res://scripts/street_players.gd").new()
	players.setup(self)
	threshold=Threshold.new()
	threshold.trip=self
	add_child(threshold)
	if is_instance_valid(street.dining):
		dining=street.dining
		dining.reparent(self,false)
		dining.trip=self
		dining.set_process(true)
	else:
		dining=preload("res://scripts/restaurant_threshold.gd").new()
		dining.setup(self)
		street.dining=dining
	set_profile(street)
	if game.get("phone_services"):game.phone_services.apply_route(street)
	if is_instance_valid(source):source.hide()

func set_profile(view) -> void:
	var profile:Dictionary=game.bootstrap.get("character",{})
	view.walk_scale=1.+float(profile.get("webEffects",{}).get("speed",0.))/100.
	view.listener_id=profile.get("id","")
	if view.exterior_model and not (view.dealer and view.dealer.seated) and not (view.ride and view.ride.rider):
		preload("res://scripts/vehicle_art.gd").identify(view.exterior_model,view.listener_id)
	view.has_phone=profile.get("phone",false)
	view.has_tablet=profile.get("workTablet",false)
	view.phone_model=profile.get("phoneModel","")
	view.job_search=not game.bootstrap.get("employment") and profile.get("homeRegionId","")==region
func read_directory(channel:String,employer:Dictionary={}) -> void:
	if leaving or loading or street.choosing:return
	if channel=="sign":
		if street.driving or not street.realty.target or street.frozen:return
		employer=street.realty.target
	street.auto_phone=channel=="phone" and street.automatic and street.hud.can_phone()
	street.frozen=true
	street.release()
	street.hud.hide()
	if channel=="sign" and players:
		# A player can get out and inspect the sign between presence ticks.
		await players.confirm_walk()
		if leaving or not is_instance_valid(street):return
		if street.driving or street.realty.target!=employer:
			resume_directory()
			return
	if channel=="sign" and street.tour_place.has("apartmentFloor") and street.tour_place.id=="tour-"+str(int(employer.lot)):
		employer=employer.merged({"apartmentFloor":street.tour_place.apartmentFloor},true)
	game.read_local(channel,resume_directory,employer,street.lens,street.photo_input)

func shop_homes() -> void:
	if leaving or loading or not street.driving or (ride and ride.rider):return
	if street.has_navigation() and (not is_instance_valid(choice) or not choice.visible):return
	street.shopping_homes=not street.shopping_homes
	close_choices()
	if street.shopping_homes:
		street.hud.tell(Bindings.hint("Look for FOR SALE signs. Walk up and press E to inspect."))
		stream(street.position_2d.x,street.position_2d.y)
	else:
		street.realty.refresh(street)
		street.hud.tell("For-sale signs hidden")


func start_tour(data:Dictionary) -> void:
	if leaving or loading or not street or street.driving:return
	if is_instance_valid(tour):tour.finish()
	tour=preload("res://scripts/open_house.gd").new()
	add_child(tour)
	tour.start(self,data)

func build_on_site(site:Dictionary) -> void:
	if loading or leaving or street.frozen or is_instance_valid(lot_editor):return
	street.nearest()
	if street.build_site.get("id")!=site.id or street.driving or street.automatic or street.seated or street.arrival:return
	lot_editor=preload("res://scripts/street_build.gd").new()
	add_child(lot_editor)
	lot_editor.start(self,site)

func refresh_homes(completed:Callable) -> void:
	if is_instance_valid(tour):tour.finish()
	# Only a change of address needs new GPS places. Keep the street,
	# passengers, and every unrelated vehicle in the current session.
	game.api.post_json(PATH,{"action":"frontage","regionId":region},func(ok:bool,data:Dictionary,_code:int):
		if leaving or not is_instance_valid(street):return
		if ok:
			street.refresh_addresses(data)
			stream(street.position_2d.x,street.position_2d.y)
		if completed.is_valid():completed.call(ok))

func accessible_places() -> Array:
	return street.places.filter(func(place):return place.get("accessible",false)).map(func(place):return place.id)

func refresh_places() -> void:
	if leaving or loading or places_pending or not is_instance_valid(street):return
	places_pending=true
	# Quiet: a failed background refresh keeps the current list without alerts.
	var stamp:int=street.angling.sequence if street.angling else -1
	game.api.request_json(PATH,HTTPClient.METHOD_POST,{"action":"places","regionId":region},places_received.bind(stamp),true)

func places_received(ok:bool,data:Dictionary,_code:int,stamp:=-1) -> void:
	places_pending=false
	if leaving or not is_instance_valid(street) or not ok or data.get("regionId","")!=region:return
	var before:=accessible_places()
	street.update_places(data.get("places",[]))
	street.activity.customers.sync(street,data.get("guestParking",[]))
	# A GPS reply sent before a new catch must not clear the new chart.
	if street.angling and not street.angling.visible and street.angling.sequence==stamp:
		street.angling.set_chart(data.get("treasureMap",{}))
	if before==accessible_places():return
	# Newly accessible homes show their interiors through the windows.
	stream(street.position_2d.x,street.position_2d.y)
	if street.choosing and is_instance_valid(choice) and choice.visible:choice.access_changed()

func resume_directory() -> void:
	if leaving or not is_instance_valid(street):return
	var was_seeking:bool=street.job_search
	set_profile(street)
	for place in street.places:
		if game.bootstrap.get("employment") and place.id==game.bootstrap.employment.restaurantId:
			place.roleId=game.bootstrap.employment.roleId
			place.accessible=true
			if was_seeking and street.destination.get("id","")==place.id:street.set_destination({})
	street.hud.show()
	street.frozen=false
	street.nearest()
	street.capture()
	street.dismiss_phone()

func received(ok:bool,data:Dictionary,_code:int) -> void:
	if leaving or not is_inside_tree():return
	if not ok:
		loading=false
		status.text=data.get("error",{}).get("message","Could not reach the street.")
		if departure:
			var retry:=UI.button(self,Rect2(675,681,250,54),"Retry",_retry_street)
			retry.name="RetryStreet"
		else:UI.back_button(self,Rect2(45,35,126,54),cancel)
		return
	preload("res://scripts/health_strip.gd").sync(game,data)
	data.character_look=game.bootstrap.get("character",{}).get("appearance",{})
	var car=game.get("car_context")
	if data.get("parking",{}).has("towedAt") or data.get("parking",{}).has("towAt"):
		# A saved lobby pose may predate an unattended stop or a tow.
		if car:game.car_context={}
	elif not departure and car and car.regionId==region and car.vehicle==data.vehicle:
		if car.parking.get("kind")!="lot" and data.parking.get("kind")!="lot":data.parking=car.parking
		data.boarded=true
	elif route.get("parked"):
		if route.parked.get("kind")!="lot" and data.parking.get("kind")!="lot":data.parking=route.parked
		data.beside_vehicle=true
	origin_id=data.origin.id
	if departure:data.destination={}
	if route.has("exit_door"):data.exit_door=route.exit_door
	# Publish the street to rides, input and presence only after its own
	# landing area and any restored driver are ready to play.
	var outside:=preload("res://scripts/commute_street.gd").new()
	set_profile(outside)
	add_child(outside)
	if not await outside.load_download(data):return
	if leaving or not is_inside_tree():return
	status.hide()
	attach(outside)
	street.angling.set_chart(data.get("treasureMap",{}))
	loading=false
	vehicle=data.vehicle
	if tow_notice:
		street.hud.tell(tow_notice)
		street.hud.timer=7.
		street.hud.refresh(0.)
		tow_notice=""
	if shift_report:
		show_report()
		return
	# Joining a vehicle never takes the wheel away from the driver.
	if street.driving and not street.destination:street.free_roam=true

func show_report() -> void:
	street.frozen=true
	street.hud.hide()
	street.release()
	report=preload("res://scripts/career_view.gd").new()
	add_child(report)
	game.career_view=report
	report.show_curb_report(game,shift_report,_report_done)
	shift_report={}

func _retry_street() -> void:
	if loading or leaving:return
	loading=true
	$RetryStreet.queue_free()
	status.text="Heading outside…"
	game.api.post_json(PATH,{"action":"start","regionId":region,"originId":origin_id,"resume":route.get("resume",false)},received)

func _report_done() -> void:
	report.queue_free()
	game.career_view=null
	report=null
	street.frozen=false
	street.hud.show()
	street.nearest()
	street.capture()

func resume_street() -> void:
	if is_instance_valid(street) and not leaving:
		street.frozen=false
		street.capture()

func street_back() -> void:
	if street.hud.can_phone():read_directory("phone")
	else:game.open_game_menu(resume_street)

func choose_destination() -> void:
	if leaving or street.choosing:return
	if not street.has_navigation():
		street.free_roam=true
		if not street.in_garage:street.hud.tell(Bindings.hint("V   Shop homes   ·   Get a phone or tablet from the paper for GPS"))
		return
	street.hud.show_map(self)

func mount_choices(page:Control) -> void:
	street.choosing=true
	choice=preload("res://scripts/ride_choices.gd").new()
	page.add_child(choice)
	choice.setup(self)
	choice.destinations()

func close_choices(departing:=true) -> void:
	if not street.choosing or not is_instance_valid(choice):return
	if street.doors_open():
		street.cockpit.cabin_view.latch()
		if ride and ride.peer:
			ride.control("door0",0)
			ride.control("door1",0)
	# Dismounting is an explicit action. Closing the GPS keeps the current
	# route, or hands control straight back to the driver with no route.
	if departing and street.driving and not street.destination:
		street.manual()
		street.free_roam=true
	street.choosing=false
	choice.hide()
	choice.queue_free()
	choice=null
	if street.hud.map_open:
		street.hud.close_map()
		return
	street.hud.show()
	street.hud.refresh(1.)
	street.capture()

func choose(place:Dictionary,mode:String) -> void:
	if waiting or leaving or not street.choosing or not street.has_navigation():return
	if mode not in ["manual","automatic"] or (ride and ride.rider):return
	if mode=="automatic" and not street.can_auto():return
	street.manual()
	street.set_destination(place)
	if route.get("id","")!=place.get("id",""):
		direct=Callable()
		route=place
	street.free_roam=true
	close_choices()
	if mode=="automatic":street.start_auto()

func get_out(place:Dictionary) -> void:
	if waiting or leaving or not street.choosing or not street.has_navigation() or (ride and ride.rider):return
	if not choice.parked_at(place):return
	close_choices(false)
	street.set_destination(place)
	street.disembark(true)
	if not street.exit_motion:street.arrive()

func stream(x:float,z:float) -> void:
	request_number+=1
	chunk_started=Time.get_ticks_msec()
	# Perimeter roads run past the district edge; the server serves only the inside.
	send_chunk(clampf(x,0.,street.extent.x),clampf(z,0.,street.extent.y),request_number,0)

func send_chunk(x:float,z:float,sequence:int,retry:int) -> void:
	if leaving or sequence!=request_number:return
	# Quiet: the street shows its own reconnect notice instead of a failure sound per retry.
	game.api.request_json(PATH,HTTPClient.METHOD_POST,{"action":"chunks","regionId":region,"x":x,"z":z,"shopHomes":street.shopping_homes},chunks_received.bind(x,z,sequence,retry),true)

func chunks_received(ok:bool,result:Dictionary,_code:int,x:float,z:float,sequence:int,retry:int) -> void:
	if leaving or sequence!=request_number:return
	if ok:
		street.chunk_wait_ms=Time.get_ticks_msec()-chunk_started
		street.update_chunks(result)
		if curb_arrival and game.restaurant_curb and game.restaurant_curb.id==curb_arrival.id:
			game.restaurant_curb.capture(street,curb_arrival)
			curb_arrival={}
	else:
		if retry==0:street.hud.tell("Reconnecting to the district…")
		get_tree().create_timer(minf(6.,1.+retry)).timeout.connect(send_chunk.bind(x,z,sequence,retry+1))

func report_mileage(meter) -> void:
	if leaving or meter!=street.energy or meter.sending or not meter.owned:return
	var body:Dictionary=meter.request_body("consume",region)
	meter.sending=true
	# Keep the meter that actually sent this report. A passenger seat,
	# preview or replacement vehicle may already have taken its place.
	game.api.request_json("/v1/character/energy",HTTPClient.METHOD_POST,body,mileage_received.bind(meter,body),true)

func mileage_received(ok:bool,result:Dictionary,code:int,meter,body:Dictionary) -> void:
	meter.sending=false
	if ok:meter.apply(result.get("energy",{}))
	if leaving or not is_instance_valid(street) or meter!=street.energy or meter.revision!=body.revision:return
	if code==409:
		# A refill from another session can advance the tank revision. Read
		# the current one once, without retrying an obsolete distance.
		game.api.request_json("/v1/character/energy",HTTPClient.METHOD_POST,{"action":"view"},func(fresh:bool,reply:Dictionary,_status:int):
			if fresh:meter.apply(reply.get("energy",{}))
		,true)
	elif meter.empty() and body.meters<meter.range_meters:
		# The car ran dry while the previous report was in flight.
		report_mileage(meter)

func park(slot:Dictionary) -> void:
	var payload:=slot.duplicate()
	if slot.kind=="lot" and not slot.get("stopped"):payload.curbIfTaken=true
	payload.merge({"action":"park","regionId":region,"vehicle":vehicle},true)
	payload.merge(street.energy.snapshot(),true)
	waiting=true
	game.api.post_json(PATH,payload,park_received)

func park_received(ok:bool,result:Dictionary,_code:int) -> void:
	if leaving:return
	waiting=false
	var next:=queued
	queued={}
	street.park_result(ok)
	if not ok:
		if street.choosing:close_choices(false)
		if street.driving:street.disembark()
		street.resume_trip(result.get("error",{}).get("message","Try a different parking spot."))
		if _code==409:refresh_places()
		return
	street.energy.apply(result.get("energy",{}))
	if result.has("parking"):
		street.parking=result.parking
		street.park_model(street.parking)
		street.hud.tell("Bay taken   ·   Parked at the curb")
		refresh_places()
	elif result.has("towAt"):
		street.arm_tow(result.towAt,result.serverTime)
		street.hud.tell("Move out of traffic within 10 minutes to avoid a tow")
		street.hud.timer=6.
	elif street.parking.kind=="lot":street.hud.tell("Parked in bay "+str(int(street.parking.bay)+1))
	origin_id=street.parked_address()
	if game.get("car_context"):
		game.car_context={"regionId":region,"originId":origin_id,"parking":street.parking,"vehicle":vehicle}
		parked_again=true
	if next:arrive(next)

func arrive(place:Dictionary) -> void:
	if leaving or loading:return
	if place.get("tour",false):
		if is_instance_valid(tour):tour.open_door()
		else:street.resume_trip("Check the sign again for availability.")
		return
	if waiting:
		queued=place
		return
	if place.get("kind")=="dealer" and street.dealer:
		street.dealer.arrive(place)
		return
	if place.get("kind")=="restaurant" and (place.get("seeking",false) or (street.job_search and not place.mine and not place.roleId and not place.get("crew",false))):
		read_directory("door",place)
		return
	if place.get("kind")=="restaurant" and "restaurant_curb" in game:
		var scene:=preload("res://scripts/curb_snapshot.gd").new()
		scene.capture(street,place)
		game.restaurant_curb=scene
		curb_arrival=place
		dining.reach(place)
	if place.get("kind")=="home" and place.get("ownerId") and (not direct.is_valid() or street.entering_door.x>=0):
		# Keep the same street visible until the server grants entry. Never
		# open the listings screen, and never consume an invite on approach.
		if not Threshold.Room.available():
			street.resume_trip("Repair the installation to restore the 3D home files.")
			return
		loading=true
		var request:={"action":"enter","ownerId":place.ownerId,"siteId":place.id}
		var door:Vector2i=street.entering_door
		if door.x>=0:
			threshold.reach(place,door)
			request.door=[door.x,door.y]
		var cached:=threshold.cached_entry(place,request)
		game.api.request_json(Threshold.PATH,HTTPClient.METHOD_POST,request,admitted.bind(cached),true)
	elif place.get("id")==route.get("id") and direct.is_valid():
		finish(direct)
	elif place.get("kind")=="home" and place.get("ownerId"):
		finish(game.open_address.bind(region,place.ownerId))
	elif place.get("kind")=="restaurant":
		if place.mine or place.roleId:
			finish(game.work_at_door.bind(place.id,place.roleId))
		elif place.get("crew",false):
			finish(game.work_at_door.bind(place.id,"",true))
		elif place.serving:
			join(place.shiftId)
		elif place.isNpc:
			loading=true
			game.api.post_json("/v1/restaurants/%s/visit"%place.id,{"partySize":1},visit_received)
		else:
			dining.waiting_at_door=false
			street.resume_trip("This restaurant is closed.")
	else:cancel()

func admitted(ok:bool,data:Dictionary,_code:int,cached:Dictionary={}) -> void:
	if leaving or not is_inside_tree() or not is_instance_valid(street):return
	if not ok:
		loading=false
		threshold.handle=Transform2D.IDENTITY
		threshold.discard()
		street.entering_door=Vector2i(-1,-1)
		street.door_blocked=true
		street.update_camera()
		street.resume_trip(data.get("error",{}).get("message","The door is locked."))
		refresh_places()
		return
	if data.get("reuseGround",false):
		data.data.home.layout=cached.home.layout.merged(data.data.home.layout,true)
		if not data.data.has("furniture"):data.data.furniture=cached.furniture
	if threshold.handle!=Transform2D.IDENTITY:
		threshold.unlock(data)
		return
	cross_door(data)

func cross_door(data:Dictionary) -> void:
	loading=false
	if data.get("tour",false):
		tour.enter()
		return
	var crossing:={"session":data,"street":street,"view":threshold.take(data)}
	finish(game.open_address.bind(region,data.ownerId,crossing))

func garage_request(body:Dictionary) -> void:
	if body.action=="service":
		await players.confirm_driver(true)
		if leaving or not is_instance_valid(street):return
	if body.action=="flood":
		damage_epoch+=1
		loading=true
		await players.confirm_driver()
		send_tow(body)
		return
	game.api.post_json("/v1/character/garage",body,garage_received.bind(body,damage_epoch))

func send_tow(body:Dictionary,attempt:=0) -> void:
	if leaving or not is_instance_valid(street) or not street.recovering:return
	game.api.request_json("/v1/character/garage",HTTPClient.METHOD_POST,body,tow_received.bind(body,attempt),true)

func tow_received(ok:bool,data:Dictionary,code:int,body:Dictionary,attempt:int) -> void:
	if ok:preload("res://scripts/health_strip.gd").sync(game,data)
	if leaving or not is_instance_valid(street) or not street.recovering:return
	if not ok and (code==0 or code>=500) and attempt<2:
		street.hud.tell("Checking tow status   ·   Reconnecting…")
		street.hud.refresh(0.)
		get_tree().create_timer(1.+attempt).timeout.connect(send_tow.bind(body,attempt+1))
		return
	# Only a first, definitive shoreline rejection can restore the last
	# dry pose. After a lost acknowledgement the server may have towed us.
	if not ok and code==400 and attempt==0 and street.return_to_bank():
		loading=false
		players.last_point=Vector2.INF
		players.clock=0.
		return
	var notice:="Couldn’t confirm tow   ·   Check your car’s saved location"
	if code==400 and attempt==0:notice="Returned to saved parking   ·   No flood damage added"
	elif code==409:notice="Driver or car changed   ·   Checking saved parking"
	var slot:Dictionary=data.get("parking",{})
	if ok:
		var home_curb:bool=slot.kind=="street" and street.places.any(func(p):return p.kind=="home" and p.mine and Vector2(p.x,p.z).distance_to(Vector2(slot.x,slot.z))<8.)
		var where:="home" if slot.kind=="garage" or home_curb or data.regionId!=region else "to Motor Row"
		notice="Flooded   ·   Towed %s   ·   %d%% damage   ·   Repair quote $%.2f"%[where,data.damage,data.repairCents/100.]
	# Reload the authoritative street if the driver moved districts, changed
	# houses elsewhere, or lost the connection and cannot confirm the move.
	if not ok or data.regionId!=region or (slot.kind=="garage" and not street.places.any(func(p):return p.id==slot.placeId and p.mine)):
		leaving=true
		game.car_context={}
		street.release()
		game.step_outside("",data.get("regionId",region))
		game.travel.tow_notice=notice
		return
	loading=false
	request_number+=1
	parked_again=true
	origin_id=slot.placeId
	game.car_context={}
	direct=Callable()
	route={}
	queued={}
	curb_arrival={}
	if street.dealer:street.dealer.quoted_at=-31000
	players.last_point=Vector2.INF
	players.clock=0.
	apply_damage(body.sku,int(data.damage))
	street.complete_tow(slot,notice)

func roadside_tow(result:Dictionary) -> void:
	# Unlike flood recovery, roadside service leaves the walker in place.
	if leaving or not is_instance_valid(street) or result.energy.sku!=vehicle:return
	parked_again=true
	game.car_context={}
	street.parking_before={}
	if region==result.regionId:
		street.parking=street.garage_position(result.parking)
		if street.car:street.park_model(street.parking)
	else:
		street.release_vehicle()
		street.parking={}
		street.energy.owned=false
	if street.dealer:street.dealer.quoted_at=-31000
	if players:players.clock=0.
	street.nearest()
	street.hud.refresh(1.)
	refresh_places()

func apply_damage(sku:String,amount:int) -> void:
	# An impact reply can arrive after boarding another player's car or a demo.
	var parked:Dictionary={}
	if street.dealer and street.dealer.seated:parked=street.dealer.original
	elif street.ride and street.ride.rider:parked=street.ride.original
	if parked.get("vehicle_sku",street.vehicle_sku)==sku:
		var car:Node3D=parked.get("exterior_model",street.exterior_model)
		if is_instance_valid(car) and amount>=int(car.get_meta("damage",0)):
			preload("res://scripts/vehicle_art.gd").damage(car,amount)

func garage_received(ok:bool,data:Dictionary,_code:int,body:Dictionary,epoch:int) -> void:
	if ok:preload("res://scripts/health_strip.gd").sync(game,data)
	if leaving or not is_instance_valid(street):return
	if body.action=="impact":
		if epoch!=damage_epoch:return
		if not ok:
			street.hud.tell(data.get("error",{}).get("message","Couldn’t update vehicle damage"))
			return
		if street.dealer:street.dealer.quoted_at=-31000
		apply_damage(body.sku,int(data.damage))
		street.hud.tell("Damage %d%%   ·   +$%.2f / month   ·   Repair $%.2f"%[data.damage,data.wearCents/100.,data.repairCents/100.])
		return
	if ok:
		if body.action in ["repair","service","buy","select"]:damage_epoch+=1
		game.bootstrap.character.cashCents=data.cash
		if game.bootstrap.has("inventory"):game.bootstrap.inventory.cashCents=data.cash
		if data.has("pickup"):
			vehicle=body.sku
			origin_id=street.dealer.shop.id
			game.car_context={}
			parked_again=true
			direct=Callable()
			route={}
	street.dealer.received(ok,data,body)
	if ok and data.has("pickup"):street.energy.apply(data.get("energy",{}))

func visit_received(ok:bool,data:Dictionary,_code:int) -> void:
	if ok:join(data.id)
	else:rejected(data)

func join(id:String) -> void:
	loading=true
	game.join_shift(id,"guest","",1,0,rejected)

func rejected(data:Dictionary) -> void:
	dining.waiting_at_door=false
	loading=false
	street.resume_trip(data.get("error",{}).get("message","The restaurant is unavailable."))

func cancel() -> void:
	if leaving:return
	if departure or not is_instance_valid(source):finish(game.load_bootstrap)
	elif parked_again:finish(game.show_home)
	else:finish(Callable())

func finish(action:Callable) -> void:
	if action.is_valid() and is_instance_valid(dining) and dining.waiting_at_door:dining.retain(game)
	leaving=true
	game.travel=null
	if is_instance_valid(street):
		street.frozen=true
		street.release()
	if is_instance_valid(source):
		source.process_mode=source_mode
		source.show()
	hide()
	queue_free()
	if action.is_valid():action.call()

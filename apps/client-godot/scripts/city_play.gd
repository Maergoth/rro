extends Control
## A live region uses the same physical doorways and elevations as the
## survey walk. The server supplies the survey, property and people.
const Neighborhood=preload("res://scripts/city_neighborhood.gd")
const Terrain=preload("res://scripts/city_terrain.gd")
const Venue=preload("res://scripts/city_venue.gd")
const Vehicle=preload("res://scripts/city_vehicle.gd")
const Builder=preload("res://scripts/home_builder.gd")
const Peers=preload("res://scripts/street_players.gd")
const Look=preload("res://runtime3d/look_render.gd")
const Bindings=preload("res://scripts/control_bindings.gd")
const Pointer=preload("res://scripts/pointer_capture.gd")
const Video=preload("res://scripts/video_settings.gd")
const PATH:="/v1/city"
const REPORT:=.55
const REACH:=3.45
var game
var region:String
var revision:String
var journey:=""
var district:Neighborhood
var camera:Camera3D
var lens:Camera3D:
	get:return camera
var ride:=preload("res://scripts/city_ride.gd").new()
var furniture:=preload("res://scripts/city_furniture.gd").new()
var service
const Stops=preload("res://scripts/city_stops.gd")
var stops:Stops
var player:Vector2
var aim:=0.
var tilt:=-.08
var car:Vehicle
const Seat=preload("res://scripts/city_trial_seat.gd")
var driver_seat:Seat
const Exit=preload("res://scripts/car_exit.gd")
const EXIT_DURATION:=1.5
var exit_motion:Exit
var exit_seat:Seat
var exit_time:=0.
var exit_trial:=false
var exit_peer:=""
var vehicle:Dictionary
var peers:=Peers.new()
var traffic
var walkers:=preload("res://scripts/city_walkers.gd").new()
var vehicle_renderer:Look
var sunlight
var paint:ShaderMaterial
var activity:={"window_scale":Vector3.ONE}
var position_2d:Vector2:
	get:return player
var footsteps:=preload("res://scripts/footfalls.gd").new()
var view:=SubViewport.new()
var canvas:=preload("res://scripts/world_surface.gd").new()
var hint:=Label.new()
var notice:=Label.new()
var guide:=Label.new()
var marker:=Label.new()
var destination:Dictionary
var directions:=preload("res://scripts/city_directions.gd").new()
var homes:Array=[]
var homes_revision:=""
var parcels:={}
var signs:={}
var commercial:Array=[]
var parked:={}
var selected:Dictionary
var toured:Dictionary
var owned:Dictionary
var builder:Builder
var studio_site:=""
var pending:=false
var busy:=false
var reporting:=false
var last_visit:=""
var connected:=false
var focused:=true
var captured:=false
var elapsed:=0.
var remaining:=0.
var priming_street:=false
var restoring_street:=false
var recovery_near:=0.
var hold_recovery_camera:=false
var recovery_view:=PackedStringArray()
var recovery_until:=0
var arrival:Dictionary
signal received
signal car_relocated
var delivery_ack:=""

func update_car_marker(slot:Dictionary,guide:bool) -> void:
	if guide or not destination or destination.get("kind")=="car":
		destination={"id":"car","kind":"car","name":"My car","x":slot.x,"z":slot.z}
	car_relocated.emit()

func report_impact() -> void:
	pending=true
	if driver_seat and is_instance_valid(driver_seat.sound_drive):
		driver_seat.sound_drive.impact(absf(car.incident.speed)/19.)
	var body:=pose("car").merged(car.incident,true)
	car.incident={}
	body.action="incident"
	body.incidentId=str(Time.get_ticks_usec())
	if reporting:await received
	if not connected:return
	game.api.post_json(PATH,body,impact_result.bind(body,false))

func impact_result(ok:bool,data:Dictionary,code:int,body:Dictionary,retry:bool) -> void:
	if not connected:return
	if not ok and not retry and (code<=0 or code>=500):
		game.api.post_json(PATH,body,impact_result.bind(body,true))
		return
	pending=false
	if not ok:
		tell(data.get("error",{}).get("message","Couldn’t confirm the collision."))
		return
	var repair:Dictionary=data.repair
	vehicle.damage=repair.damage
	Vehicle.Art.damage(car.exterior,int(repair.damage))
	if data.get("recovery"):
		var tow:Dictionary=data.recovery
		car.driver=false
		car.motion.reset()
		car.center=Vector2(tow.parking.x,tow.parking.z)
		car.yaw=tow.parking.yaw
		car.align()
		player=Vector2(tow.spawn.x,tow.spawn.z)
		aim=tow.spawn.yaw
		district.gallery=tow.spawn.y
		restore_street()
		destination={}
		tell("Flooded  ·  Towed to Relay, %s  ·  Repair $%.2f"%[tow.station,repair.repairCents/100.],7.)
	else:
		tell("Damage %d%%  ·  Repair $%.2f"%[repair.damage,repair.repairCents/100.])
	apply_reply(data)
	update_camera()

func restore_street() -> void:
	# A tow or lost ride can change the neighbourhood by kilometres. Keep
	# controls and the recovery notice live while the destination streams.
	district.stream(player,false,true)
	stops.stream()
	# DLSS inverts the transform between the last and current projections.
	# A 35 mm near plane at either end of a kilometre-scale cut can lose
	# enough precision to make it singular. Draw one masked frame at each
	# end with the same longer near plane. Gameplay has already moved.
	if not recovery_near and int(view.scaling_3d_mode)==Video.dlss_mode and Vector2(camera.position.x,camera.position.z).distance_to(player)>100.:
		recovery_near=camera.near
		hold_recovery_camera=true
		camera.near=64.
		RenderingServer.frame_post_draw.connect(_cross_to_street,CONNECT_ONE_SHOT)
	recovery_view=district.parcels.return_view(district,player,aim)
	if recovery_near or recovery_view or not district.ground.paved_around(player):
		recovery_until=Time.get_ticks_msec()+1600
		restoring_street=true
		canvas.self_modulate=Color.BLACK

func _cross_to_street() -> void:
	hold_recovery_camera=false
	if not connected or not is_instance_valid(camera):
		_restore_near()
		return
	update_camera()
	RenderingServer.frame_post_draw.connect(_restore_near,CONNECT_ONE_SHOT)

func _restore_near() -> void:
	if is_instance_valid(camera):camera.near=recovery_near
	recovery_near=0.

func reveal_street(dt:float) -> void:
	if not restoring_street or recovery_near or not district.ground.paved_around(player):return
	# Never hold a playable return indefinitely if a property edit, second
	# jump or immediate move cancels the initial facade request. Terrain
	# and the restored near plane remain mandatory on every device.
	if recovery_until:
		if Time.get_ticks_msec()<recovery_until:
			if district.blocks.guards:return
			for id:String in recovery_view:
				if not district.active.has(id):return
		recovery_view.clear()
		recovery_until=0
	var exposure:=minf(1.,canvas.self_modulate.r+dt*6.)
	canvas.self_modulate=Color(exposure,exposure,exposure)
	restoring_street=exposure<1.

func setup(host,key:String,where:Dictionary={},started_journey:="") -> void:
	game=host
	region=key
	arrival=where
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(canvas)
	add_child(furniture)
	furniture.setup(self)
	canvas.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	view.own_world_3d=true
	view.audio_listener_enable_3d=true
	view.handle_input_locally=false
	canvas.mount(view)
	for label:Label in [guide,hint,notice,marker]:
		add_child(label)
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter=MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size",18)
		label.add_theme_color_override("font_outline_color",Color("081e2e"))
		label.add_theme_constant_override("outline_size",6)
		label.set_anchors_and_offsets_preset(PRESET_CENTER)
	marker.text="•"
	notice.add_theme_color_override("font_color",Color("ffdf94"))
	resized.connect(layout_hud)
	layout_hud()
	if started_journey:journey=started_journey
	else:begin()

func layout_hud() -> void:
	for label:Label in [hint,guide,notice,marker]:
		var y:=size.y-68. if label==hint else 22. if label==guide else size.y*.5+(35. if label==notice else -22.)
		label.size=Vector2(size.x,44)
		label.position=Vector2(0,y)

func begin() -> void:
	marker.hide()
	hint.text="" if district else "Esc    Back"
	notice.text="" if district else "Loading your surroundings…"
	pending=true
	journey="%d-%d"%[get_instance_id(),Time.get_ticks_usec()]
	var request:={"action":"start","regionId":region,"journey":journey}
	for key in ["home","bed","restaurantId"]:
		if arrival.has(key):request[key]=arrival[key]
	game.api.post_json(PATH,request,started)

func started(ok:bool,data:Dictionary,_status:int) -> void:
	if not is_inside_tree() or is_queued_for_deletion():return
	if not ok or not data.get("project") or not data.get("trip") or not data.get("spawn"):
		pending=false
		notice.text=data.get("error",{}).get("message","Couldn’t load your surroundings.")
		hint.text=Bindings.hint("E    Retry        Esc    Back")
		return
	var returning:=is_instance_valid(district)
	if returning and not service.can_resume(data):
		# Reuse the server's new journey and spawn, never a stale floor or
		# vehicle. The old suspended city no longer owns a street presence.
		var replacement=get_script().new()
		queue_free()
		game.city=replacement
		game.add_child(replacement)
		replacement.setup(game,region,arrival,journey)
		replacement.started(ok,data,_status)
		return
	if not returning:build_district(data)
	player=Vector2(data.spawn.x,data.spawn.z)
	aim=data.spawn.yaw
	tilt=-.08
	# Select the initial stair landing at the saved elevation, including
	# upstairs reconnects and doorsteps on land below sea level.
	district.gallery=vehicle_elevation(player) if data.spawn.get("ground") else data.spawn.y
	district.stream(player,false,returning)
	if not data.spawn.get("ground"):player=district.parcels.resume(district,player)
	if returning:
		if car:
			vehicle=data.vehicle
			car.center=Vector2(vehicle.x,vehicle.z)
			car.yaw=vehicle.yaw
			car.align()
			Vehicle.Art.damage(car.exterior,int(vehicle.get("damage",0)))
		if data.get("energy"):stops.energy.apply(data.energy)
		stops.stream()
	else:build_activity(data)
	connected=true
	apply_reply(data)
	update_camera()
	# Streamline can hold a later street draw for longer than an accepted
	# passenger's lease. Finish submitting and retiring the first queue
	# under the existing loading notice before offering control. A single
	# GPU timestamp can arrive before DLSS completes its first evaluation.
	if not returning and int(view.scaling_3d_mode)==Video.dlss_mode and canvas.camera_active() and RenderingServer.get_rendering_device():
		pending=true
		priming_street=true
		var source:=journey
		var depth:=RenderingServer.get_rendering_device().get_frame_delay()+1
		var count:int=preload("res://scripts/room_loading.gd").MIN_DRAWS if Video.generation.source==view else depth*2
		canvas.self_modulate=Color.BLACK
		for i in count:
			await RenderingServer.frame_post_draw
			if not connected or not is_inside_tree() or is_queued_for_deletion() or journey!=source:return
		canvas.self_modulate=Color.WHITE
		priming_street=false
	pending=false
	if not returning:tell(Bindings.hint("WASD    Move        E    Interact        M    Maps        P    Phone        Esc    Menu"),6.)
	if arrival.get("work"):route_to_work(arrival.work,arrival)
	elif arrival.get("destination"):route_to(arrival.destination)
	elif arrival.get("lot"):route_to({"lot":arrival.lot})
	elif game.phone_services and game.phone_services.pending.get("region")==region:
		route_to(game.phone_services.pending.place)
		game.phone_services.pending={}
	if arrival.get("report"):
		busy=true
		game.career_view=preload("res://scripts/career_view.gd").new()
		add_child(game.career_view)
		game.career_view.show_curb_report(game,arrival.report,finish_report)
	else:capture()

func build_district(data:Dictionary) -> void:
	# Overlap one-time street effects with world setup. This
	# synchronous loading section has no yields or early returns.
	const CarAudio=preload("res://scripts/car_audio.gd")
	var mixer=get_tree().get_first_node_in_group("rro_audio")
	var samples:={}
	var audio_job:=-1
	const Pets=preload("res://scripts/street_animal_audio.gd")
	if mixer:
		var vehicles:bool=not mixer.library.has(CarAudio.HORN)
		var animals:bool=not mixer.library.has(Pets.PURR)
		if vehicles or animals:audio_job=WorkerThreadPool.add_task(Pets.prepare.bind(samples,vehicles,animals),false,"Street effects")
	revision=data.revision
	district=Neighborhood.new()
	view.add_child(district)
	camera=Camera3D.new()
	district.add_child(camera)
	camera.near=.035
	camera.far=1300.
	camera.current=true
	if data.get("clock"):district.clock=data.clock
	district.configure(data.project,data.trip,data.houses,Terrain.new(),Venue.plan(data.trip))
	stops=Stops.new()
	district.add_child(stops)
	stops.setup(self,data)
	directions.setup(district.ground,data.project)
	camera.environment=district.exterior
	district.open_restaurant()
	parcels=district.parcels.parcels
	for lot:Dictionary in parcels.values():add_sign(lot)
	sync_homes(data.get("homes",[]))
	if audio_job>=0:
		WorkerThreadPool.wait_for_task_completion(audio_job)
		CarAudio.install(mixer.library,samples)

func build_activity(data:Dictionary) -> void:
	# The street still needs its single contact/ink pass when arriving on foot.
	create_renderer()
	if data.get("vehicle"):
		vehicle=data.vehicle
		car=Vehicle.new()
		district.add_child(car)
		car.park(district,camera,vehicle)
		district.car=car
	sunlight=district.ground.lighting.light
	paint=district.paint
	stops.stream()
	add_child(peers)
	peers.watch_frontage(self)
	traffic=preload("res://scripts/city_traffic.gd").new()
	district.traffic=traffic
	district.add_child(traffic)
	traffic.setup(self)
	walkers.setup(self)
	service=preload("res://scripts/city_service.gd").new()
	service.setup(self)
	if DisplayServer.get_name()!="headless":_prime_servings()

# A plate uses a separate meal shader. Submit it once during initial
# district setup so the first seated guest cannot trigger its cold compile.
# Never put the sample in the street camera, shadow map or mirror.
func _prime_servings() -> void:
	var room=district.dining
	if not room:return
	room.diners.outfits.prepare_pages(0)
	var target:=SubViewport.new()
	target.size=Vector2i(64,64)
	target.own_world_3d=true
	target.gui_disable_input=true
	target.msaa_3d=view.msaa_3d
	target.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(target)
	var preview:=Camera3D.new()
	target.add_child(preview)
	preview.position=Vector3(0,.32,.16)
	preview.look_at(Vector3.ZERO)
	var plate:=MeshInstance3D.new()
	plate.mesh=room.serving_trays.serving({})
	target.add_child(plate)
	# The first restaurant may not have a bar. Exercise both the opaque
	# bottle and transparent ice with the same street MSAA during boot.
	var bottle:=MeshInstance3D.new()
	bottle.mesh=room.bar_art._bottle(0)
	bottle.position=Vector3(-.066,.004,0.)
	target.add_child(bottle)
	var ice:=MeshInstance3D.new()
	ice.mesh=room.bar_art._cubes(1)
	ice.position=Vector3(.21,.035,.12)
	target.add_child(ice)
	_prime_rig(target,vehicle_renderer,room.renderer)
	_prime_trim(preview)
	district.parcels.prime_home(district,preview,room)
	RenderingServer.frame_post_draw.connect(target.queue_free,CONNECT_ONE_SHOT)

# Submit one vent slider and one pane. The opaque trim and windscreen
# use different formats. No cabin, mirror or second viewport is needed.
static func _prime_trim(preview:Node3D) -> void:
	const Cabin=preload("res://scripts/car_cabin.gd")
	const Trim=preload("res://scripts/car_trim.gd")
	const Normals=preload("res://runtime3d/normal_pages.gd")
	var trim:=Trim.new()
	trim.plate(Vector3.ZERO,.036,.009,.011,Cabin.STEEL)
	var steel:=ShaderMaterial.new()
	steel.shader=Trim.MATERIAL
	Normals.bind(steel,Normals.TRIM)
	var slider:=trim.build(preview,steel,"VentSlider")
	slider.position=Vector3(-.086,.067,-.32)
	var pane:=Cabin.fixed_glass(PackedVector3Array([
		Vector3(-.04,0.,0.),Vector3(.04,0.,0.),Vector3(.038,.03,.01),Vector3(-.038,.03,.01)]),
		PackedInt32Array([0,1,2,0,2,3]))
	pane.position=Vector3(-.086,.055,-.30)
	preview.add_child(pane)

# The first skinned street material can halt an invitation or a walk.
# Use the same single-draw target as the plate. Share just the neutral
# cut between room and street, never a live skeleton or its dye overrides.
static func _prime_rig(target:Node,street:Look,room:Look) -> void:
	const Actor=preload("res://runtime3d/wardrobe.gd")
	var path:=Actor.PATH%"person"
	if not street.wardrobe_templates.has(path) and room.wardrobe_templates.has(path):
		street.wardrobe_templates[path]=room.wardrobe_templates[path]
	var actor:=Actor.new()
	var first:=street.contours.size()
	actor.setup(street.load_art)
	street.contours.resize(first)
	if not room.wardrobe_templates.has(path) and street.wardrobe_templates.has(path):
		room.wardrobe_templates[path]=street.wardrobe_templates[path]
	actor.position=Vector3(.092,0.,0.)
	actor.scale=Vector3.ONE*.065
	actor.tree_exiting.connect(Peers.discard_partial.bind(actor),CONNECT_ONE_SHOT)
	target.add_child(actor)

func finish_report() -> void:
	game.career_view.queue_free()
	game.career_view=null
	busy=false
	capture()

func route_to_work(id:String,plan:Dictionary={}) -> void:
	route_to({"id":id,"kind":"work","role":plan.get("role",""),"crew":plan.get("crew",false)})

func route_to(stop:Dictionary) -> void:
	# Refresh addresses against the current survey. A pin or workplace
	# selected on a phone never becomes a spawn point.
	var id:String=stop.get("id","")
	service.visit={}
	for walk:Dictionary in district.project.walks:
		if walk.restaurantId!=id:continue
		var vacant:bool=not walk.get("built",true)
		if vacant and not service.owns(id):continue
		var door:Array=walk.access.path[-1]
		destination={"id":id,"name":walk.name,"address":walk.get("address",""),"kind":"restaurant","x":door[0],"z":door[1]}
		if vacant:
			tell(Bindings.hint("Follow the route to %s and press B to build."%walk.name),5.)
			return
		if stop.get("kind") in ["work","dining","apply"]:service.visit=stop
		tell("Follow the route to %s and check in at the host stand."%walk.name,5.)
		return
	for home:Dictionary in homes:
		if not home.accessible:continue
		if id!=home.siteId and stop.get("siteId")!=home.siteId and (not stop.get("ownerId") or stop.ownerId!=home.ownerId):continue
		var parcel:Dictionary=parcels[int(home.lot)]
		destination=directions.property_stop(district,parcel,home)
		return
	if stop.get("siteId"):
		destination={}
		tell("This home is no longer available. Choose another stop in Maps.")
		return
	for listing:Dictionary in commercial:
		if id!=listing.id:continue
		destination={"id":id,"x":listing.sign[0],"z":listing.sign[1],"name":listing.title,"address":listing.address}
		return
	if stop.has("lot"):
		var target:Dictionary=parcels.get(int(stop.lot),{})
		if target and (not id or target.id==id) and stop.get("revision",revision)==revision:
			destination={"id":target.id,"x":target.sign[0],"z":target.sign[1],"name":"Sale sign","address":target.address}
			return
	elif stop.has("x") and stop.has("z") and stop.get("kind") not in ["restaurant","work","dining","commercial"]:
		destination=stop
		return
	tell("This address is no longer available. Choose another stop in Maps.")

func create_renderer() -> void:
	vehicle_renderer=Vehicle.renderer_for(camera)
	district.ground.lighting.bind_camera(camera,vehicle_renderer.strokes)

func vehicle_elevation(point:Vector2) -> float:
	return district.ground.height_at(point)

func align_vehicle(root:Node3D,point:Vector2,yaw:float,span:Vector2) -> void:
	Vehicle.ground_car(root,district.ground,point,Vector2.UP.rotated(-yaw),span)
	root.position.y+=.027

func surface_at(point:Vector2,height:float) -> float:
	return district.floor_at(point,height)

func sync_homes(list:Array) -> void:
	homes=list
	if destination.get("siteId") and destination.get("kind")=="home":
		var site_id:String=destination.siteId
		if not homes.any(func(h:Dictionary):return h.get("siteId")==site_id and h.get("accessible",false)):
			destination={}
	var previous:String=owned.get("id","")
	owned={}
	for home:Dictionary in homes:
		if not home.get("mine"):continue
		owned=parcels.get(int(home.lot),{})
		if owned and owned.width>100.:
			var moving_in:bool=connected and previous!=owned.id
			if moving_in or (not connected and arrival.get("home")) or destination.get("id")==owned.id+"/gate":
				destination=directions.property_stop(district,owned,home)
	district.sync_homes(homes,player if connected else Vector2.INF)
	if connected:district.stream(player,not ride.driver_id.is_empty(),true)

func add_sign(site:Dictionary) -> void:
	var tile:=Terrain.tile_at(Neighborhood.point(site.sign))
	if not signs.has(tile):signs[tile]=[]
	signs[tile].append(site)

func sync_parking(data:Dictionary) -> Array:
	var nearby:Array=data.get("players",[]).duplicate()
	var present:={}
	var forecourts:={}
	for entry:Dictionary in nearby:
		if entry.get("forecourt"):forecourts[entry.id]=true
	# Local axes keep oblique street parking aligned with the car. The
	# normal walk, door clearance and drive checks now share this footprint.
	for field:String in ["parked","guestParking"]:
		for saved:Dictionary in data.get(field,[]):
			var id:=str(saved.id).trim_suffix("/park")+"/park"
			if not forecourts.has(saved.id):nearby.append(saved.merged({"mode":"car","id":id},true))
			present[id]=true
			var spec:=Peers.find_vehicle(saved.vehicle,false)
			if not spec:continue
			var at:=Vector2(saved.x,saved.z)
			if not parked.has(id):parked[id]=district.make_block(0.,id)
			var block:Neighborhood.Block=parked[id]
			block.position=Neighborhood.world(at,vehicle_elevation(at))
			block.rotation.y=saved.yaw
			var span:=Vector2(spec.width,spec.length)
			block.solids.clear()
			block.solids.append(Rect2(-span*.5,span))
	for id:String in parked.keys():
		if not present.has(id):district.retire(parked,id)
	return nearby

func apply_reply(data:Dictionary) -> void:
	if data.get("carDelivery"):receive_car(data.carDelivery)
	elif data.has("players"):delivery_ack=""
	if stops.dealer and data.has("players"):stops.dealer.sync_displays(data.players,data.get("away",[]))
	stops.angling.sync_chests(data.get("chests",[]))
	if data.has("serverTime"):traffic.sync_time(int(data.serverTime))
	var check_bay:bool=driver_seat and driver_seat.automatic and (data.has("homes") or (data.has("walks") and district.project.walks!=data.walks))
	service.sync(data)
	walkers.sync(data)
	if data.has("commercial") and data.commercial!=commercial:
		for site:Dictionary in commercial:
			signs[Terrain.tile_at(Neighborhood.point(site.sign))].erase(site)
		commercial=data.commercial
		for site:Dictionary in commercial:add_sign(site)
	if data.has("homes"):
		if data.homes!=homes:sync_homes(data.homes)
		homes_revision=data.get("homesRevision","")
	if check_bay and driver_seat.automatic and not driver_seat.pilot.review_parking(self):
		driver_seat.manual()
		tell("That frontage is now occupied. Take the wheel or choose another stop.")
	if data.has("players") or data.has("parked"):
		# Detach the passenger cabin before a parked driver becomes a pedestrian.
		ride.sync(self,data)
		peers.sync(sync_parking(data))

func receive_car(delivery:Dictionary) -> void:
	if delivery.token==delivery_ack or not car or driving() or vehicle.vehicle!=delivery.vehicle:return
	delivery_ack=delivery.token
	stops.tow({"cityParking":delivery},false)
	tell("Your car is parked "+directions.distance(player.distance_to(car.center))+" away. Find it in Maps.",6.)

func pose(mode:String) -> Dictionary:
	var driving:=mode=="car"
	var at:=car.center if driving else player
	var y:float=car.position.y if driving else district.gallery
	var body:={"action":"presence","regionId":region,"revision":revision,"journey":journey,
		"frontRoom":district.trip.restaurantId,"homesRevision":homes_revision,
		"mode":mode,"x":at.x,"z":at.y,"y":y,"yaw":wrapf(car.yaw if driving else aim,-PI,PI),
		"vehicle":vehicle.vehicle if driving else "","speed":car.speed if driving else 0.}
	if delivery_ack:body.carDeliveryAck=delivery_ack
	if stops.refuel.connected:
		body.connected=true
		body.trigger=stops.refuel.trigger
	elif not driving and not ride.driver_id:furniture.share_pose(body)
	return body

func visiting() -> String:
	if not driving() and not ride.driver_id:
		for room in district.tours.values():
			if room.occupied_site and room.bounds.has_point(player) and room.contains(player,district.gallery):
				return room.occupied_site
	return ""

func report() -> void:
	if reporting or not connected:return
	last_visit=visiting()
	reporting=true
	elapsed=0.
	var body:=pose("car" if driving() else "foot")
	ride.attach(body)
	walkers.attach(body)
	game.api.request_json(PATH,HTTPClient.METHOD_POST,body,reported.bind(journey),true)

func reported(ok:bool,data:Dictionary,_status:int,source:String) -> void:
	if source!=journey:return
	reporting=false
	if not connected:return
	if ok:
		apply_reply(data)
		furniture.received(data)
	else:tell(data.get("error",{}).get("message","Lost contact with the server. Retrying…"))
	received.emit()

func refresh_homes() -> void:
	if reporting:await received
	if not connected:return
	# Always fetch a new ownership view after editing or changing address.
	report()

func _exit_tree() -> void:
	if is_instance_valid(view):Video.release_generation(view)
	leave_street()

func leave_street() -> void:
	release()
	ride.cancel_fitting()
	if priming_street:
		if is_instance_valid(canvas):canvas.self_modulate=Color.WHITE
		priming_street=false
	if not connected:return
	stops.refuel.reset()
	connected=false
	reporting=false
	if is_instance_valid(game.api) and game.api.is_inside_tree():
		game.api.request_json(PATH,HTTPClient.METHOD_POST,{"action":"leave","regionId":region,"revision":revision,"journey":journey},Callable(),true)

func driving() -> bool:
	return car and car.driver

func trial() -> bool:
	return stops and stops.dealer and stops.dealer.seated

func blocked(require_focus:=true) -> bool:
	return exit_motion!=null or is_instance_valid(furniture.parlor) or (require_focus and not focused) or pending or busy or is_instance_valid(builder) or is_instance_valid(game.get("directory_view")) or is_instance_valid(game.get("video_panel")) or is_instance_valid(game.get("game_menu"))

func capture() -> void:
	if connected and not blocked() and is_visible_in_tree() and not is_queued_for_deletion():captured=Pointer.capture(self)

func release() -> void:
	if connected and stops.refuel.trigger:stops.refuel.release_trigger()
	if captured and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	captured=false

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		focused=false
		release()
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:
		focused=true
		capture()

func tell(message:String,duration:=3.5) -> void:
	notice.text=message
	remaining=duration

func _unhandled_key_input(event:InputEvent) -> void:
	if not event.pressed or event.echo or is_queued_for_deletion() or studio_site:return
	if is_instance_valid(builder):
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			builder.back()
		return
	if is_instance_valid(game.get("directory_view")) or is_instance_valid(game.get("game_menu")):return
	var key:=Bindings.code(event)
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if connected and stops.dealer and stops.dealer.menu_open():
			stops.dealer.sheet.back()
			return
		if busy:return
		release()
		if connected:game.open_game_menu(capture)
		else:game.show_title()
		return
	if blocked():return
	if not connected:
		if key==KEY_E:
			get_viewport().set_input_as_handled()
			begin()
		return
	if ride.answer(self,key):
		get_viewport().set_input_as_handled()
		return
	if (ride.driver_id or ride.waiting) and key not in [KEY_E,KEY_M,KEY_P]:return
	match key:
		KEY_E:interact()
		KEY_F:
			if not driver_seat:return
			if driver_seat.automatic:driver_seat.manual()
			else:driver_seat.start_auto()
		KEY_L:
			var seat:=current_seat()
			if not seat:return
			seat.cockpit.cabin_view.cycle_lights(seat)
		KEY_R:
			if not stops.dealer or not stops.dealer.open_service():return
		KEY_I:
			if not stops.refuel.busy_hands():stops.angling.open_box(false)
		KEY_B:build()
		KEY_P,KEY_M:open_phone(key==KEY_M)
		_:return
	get_viewport().set_input_as_handled()

func _input(event:InputEvent) -> void:
	if not connected or blocked() or is_queued_for_deletion():return
	if furniture.active():
		furniture.handle(event)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and captured and ride.driver_id:
		ride.look(event.relative)
	elif event is InputEventMouseMotion and captured and trial() and stops.dealer.cabin:
		stops.dealer.cabin.look(event.relative)
	elif event is InputEventMouseMotion and captured and driving() and driver_seat:
		driver_seat.look(event.relative)
	elif event is InputEventMouseMotion and captured and not driving():
		aim=wrapf(aim-event.relative.x*.0032,-PI,PI)
		tilt=clampf(tilt-event.relative.y*.0032,-1.34,1.3)
	if event is InputEventMouseButton and captured:
		if not event.pressed and event.button_index==MOUSE_BUTTON_LEFT and stops.refuel.trigger:
			stops.refuel.release_trigger()
			get_viewport().set_input_as_handled()
			return
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if ride.driver_id or driving():
				var seat:=current_seat()
				if seat:seat.cockpit.cabin_view.zoom_dashboard(seat,1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1)
				get_viewport().set_input_as_handled()
				return
			if furniture.tune(1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1):
				get_viewport().set_input_as_handled()
				return
			if stops.cycle(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1):
				get_viewport().set_input_as_handled()
				return
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if captured:interact(true)
		else:capture()
		get_viewport().set_input_as_handled()

func on_property() -> bool:
	return owned and game.bootstrap.get("housing") and game.bootstrap.housing.get("tenure")!="family" and not driving() and Terrain.lot_rect(owned).has_point(player)

func nearest_sign() -> Dictionary:
	if driving():return {}
	var facing:=Vector2.UP.rotated(-aim)
	var best:=REACH
	var result:Dictionary={}
	var key:=Terrain.tile_at(player)
	for x in range(key.x-1,key.x+2):
		for z in range(key.y-1,key.y+2):
			for lot:Dictionary in signs.get(Vector2i(x,z),[]):
				if not district.parcels.boards.has(lot.id):continue
				var offset:=Neighborhood.point(lot.sign)-player
				var dist:=offset.length()
				if dist>best or offset.dot(facing)<=0. or absf(offset.cross(facing))>.78:continue
				var y:=district.gallery+Neighborhood.EYE+tan(tilt)*dist-vehicle_elevation(Neighborhood.point(lot.sign))
				if y<.48 or y>2.:continue
				result=lot
				best=dist
	return result

func interact(pointer:=false) -> void:
	if blocked() or not connected:return
	if pointer and (driving() or ride.driver_id):
		var seat:=current_seat()
		if seat:
			var cabin=seat.cockpit.cabin_view
			if ride.driver_id and cabin.available(seat)=="door1":ride.interact(self)
			else:cabin.interact(seat)
		return
	if ride.interact(self):return
	if driving():
		if trial():
			stops.dealer.finish()
			return
		var exit:=car.leave()
		if not exit.is_finite():
			tell("Come to a stop outside the traffic lanes and leave space for the door.")
			return
		car.driver=true
		transaction("park",exit)
	elif furniture.target():transaction("furniture")
	elif stops.interact(pointer):return
	elif not pointer and walkers.greet():return
	elif car and car.near_door(player):
		transaction("board")
	elif district.at_host(player,aim,tilt):
		service.enter(district.trip.restaurantId)
	else:
		selected=nearest_sign()
		if selected:transaction("inspect")

func transaction(kind:String,exit:=Vector2.INF) -> void:
	pending=true
	if reporting:await received
	if not connected:return
	# A player can cross several metres since the last periodic pose.
	# Confirm the foot position before attempting to take the wheel.
	var body:=pose("foot" if kind in ["inspect","board","build","studio","furniture"] else "car")
	if kind=="furniture":furniture.request_seat(body)
	if kind=="park":
		body.action="park"
		body.odometer=stops.energy.snapshot()
		body.exit={"x":exit.x,"z":exit.y,"y":vehicle_elevation(exit),"yaw":wrapf(car.yaw,-PI,PI)}
	game.api.post_json(PATH,body,confirmed.bind(kind,exit))

func confirmed(ok:bool,data:Dictionary,_code:int,kind:String,exit:Vector2) -> void:
	if not connected:return
	pending=false
	if not ok:
		if kind=="studio":studio_site=""
		tell(data.get("error",{}).get("message","The server couldn’t confirm the action."))
		return
	apply_reply(data)
	match kind:
		"furniture":
			furniture.use(data.get("seatedObject",""))
			return
		"build":
			if not on_property():return
			pending=true
			game.api.get_json("/v1/housing?regionId="+region.uri_encode(),builder_ready)
			return
		"studio":
			if not studio_site or service.owned_site()!=studio_site or not focused:
				studio_site=""
				tell("Stand on your own restaurant site to build.")
				return
			busy=true
			release()
			hide()
			game.open_city_studio(studio_site,studio_closed)
			return
		"board":
			if car.near_door(player):transaction("drive")
			return
		"drive":
			car.driver=true
			player=car.center
			destination={} if destination.get("kind")=="car" else destination
		"park":
			car.driver=false
			player=exit
			aim=-Vector2.UP.angle_to(car.center-player)
			tilt=-.19
			district.gallery=vehicle_elevation(player)
			alight(driver_seat)
			driver_seat=null
		"inspect":
			if nearest_sign().get("id")!=selected.id:return
			var title:String={"studio":"Apartments","house":"House","manor":"Manor","plot":"Land"}.get(selected.model,"For sale")
			var offer:=selected.merged({"listingId":"restaurant"}) if selected.model=="restaurant" else {"lot":selected.lot,"shape":selected.shape,"listingId":selected.model,"title":title,"address":selected.address,"revision":revision}
			if toured.get("lot")==selected.lot:offer.apartmentFloor=toured.floor
			release()
			game.read_local("sign",capture,offer,camera)
	update_camera()

func start_tour(data:Dictionary) -> void:
	district.start_tour(data)
	district.stream(player,false,true)
	if selected.get("model")=="manor":
		destination=directions.property_stop(district,selected)
		tell("Follow the driveway to the front door. Return to the sign to move in.",6.)
	elif data.home.get("apartmentFloor"):
		toured={"lot":selected.lot,"floor":data.home.apartmentFloor}
		destination=directions.property_stop(district,selected,{"apartmentFloor":toured.floor})
		destination.tour=true
		destination.name="Tour  ·  Unit %d01"%(int(toured.floor)+1)
		tell("Take the shared stairs to unit %d01. Return to the sign to move in."%(int(toured.floor)+1),6.)
	else:tell("Follow the path and walk through the front door. Return to the sign to move in.",6.)

func build() -> void:
	if blocked() or furniture.active() or stops.refuel.busy_hands():return
	if on_property():
		transaction("build")
		return
	studio_site=service.owned_site()
	if studio_site:transaction("studio")

func studio_closed() -> void:
	if not studio_site or not connected:return
	# Wait out any old street snapshot before asking for the new list of
	# built venues and the edited room. Reuse the camera and walking point.
	if reporting:await received
	if not connected or is_queued_for_deletion():return
	service.edited(studio_site)
	studio_site=""
	busy=false
	show()
	capture()
	report()

func builder_ready(ok:bool,data:Dictionary,_code:int) -> void:
	if not connected:return
	pending=false
	if not ok or not on_property() or not data.get("home") or not data.home.get("parcel") or int(data.home.parcel.lot)!=int(owned.lot) or data.home.regionId!=region:
		tell(data.get("error",{}).get("message","Stand on your own property to build."))
		return
	release()
	canvas.hide()
	builder=Builder.new()
	builder.from_ground=true
	builder.ground_city=self
	add_child(builder)
	builder.closed.connect(finished)
	builder.setup(game,data,true)

func finished(data:Dictionary) -> void:
	builder.queue_free()
	builder=null
	canvas.show()
	if data.get("home"):
		game.bootstrap.character.cashCents=data.cashCents
		game.bootstrap.housing=data.home.duplicate()
		game.bootstrap.housing.erase("layout")
	refresh_homes()
	capture()

func _process(dt:float) -> void:
	if not connected or is_queued_for_deletion():return
	elapsed+=dt
	# Report a crossed threshold immediately, even for a very short visit.
	var in_motion:=not ride.stopped if ride.driver_id else driving() and absf(car.speed)>.05
	var interval:=.14 if ride.companion and in_motion else REPORT
	if not pending and not reporting and (elapsed>=interval or last_visit!=visiting()):report()
	if service.next_walk:service.prepare_step()
	peers.animate(dt)
	if ride.fitting:ride.prepare_step(self)
	walkers.step(dt)
	traffic.tick(dt)
	if exit_motion:
		step_out(dt)
		return
	if ride.driver_id:
		ride.follow(self,dt)
		reveal_street(dt)
		return
	if restoring_street:
		# The menu and furniture editor pause ordinary movement. They must
		# still allow worker handoffs and the first view of the new block.
		if blocked() or furniture.active() or furniture.saving:district.stream(player,false,true)
		reveal_street(dt)
	if is_instance_valid(furniture.parlor) and not furniture.valid():furniture.parlor.close()
	if furniture.active() and not furniture.rising and (not furniture.valid() or not focused):furniture.close()
	# Losing focus releases the controls. An occupied car still moves,
	# reports its position and collides with the same traffic.
	if blocked(not driving()):return
	if furniture.active() or furniture.saving:
		district.tick(player,minf(dt,.1),camera)
		update_hud(dt)
		return
	var axes:=Vector2.ZERO if not focused else Vector2(float(Bindings.held(KEY_D))-float(Bindings.held(KEY_A)),float(Bindings.held(KEY_S))-float(Bindings.held(KEY_W))).limit_length()
	if trial() and not stops.dealer.testing and axes.y:stops.dealer.launch()
	var span:=minf(dt,.1)
	var brake:=focused and Bindings.held(KEY_SPACE)
	if driver_seat and driver_seat.automatic:
		if brake or axes!=Vector2.ZERO:driver_seat.manual()
		else:
			var pedals:=driver_seat.assistance(span)
			axes=Vector2(pedals.x,pedals.y)
			brake=pedals.z>0.
	var count:=maxi(1,ceili(span*120.))
	var delta:=span/count
	var bumper_start:=car.center if driving() else Vector2.ZERO
	for i in count:
		if driving():
			var empty:bool=stops.energy.empty()
			var seat:=current_seat()
			var stopped:bool=empty or (seat and seat.cockpit.cabin_view.door_open())
			car.drive(Vector2(axes.x,0.) if stopped else axes,brake or stopped,delta)
			if car.incident:
				report_impact()
				break
			if not trial() and stops.energy.consume(player.distance_to(car.center)):stops.save_meter()
			player=car.center
		else:
			var step:=axes.rotated(-aim)*delta*(5.8 if Bindings.held(KEY_SHIFT) else 3.55)
			if step.x:player=district.walk(player,Vector2(step.x,0.))
			if step.y:player=district.walk(player,Vector2(0.,step.y))
			aim+=district.turn_delta
			district.turn_delta=0.
	if driving():
		walkers.bumper(bumper_start,car)
		footsteps.previous=Vector2.INF
	else:footsteps.moved(player,game.get("sound"),district)
	district.stream(player,false,true)
	stops.stream()
	update_camera()
	district.tick(player,span,camera)
	update_hud(dt)

func alight(seat:Seat,passenger:=false,temporary:=false) -> void:
	district.stream(player,false,true)
	stops.stream()
	if not seat or not is_instance_valid(seat.car) or not is_instance_valid(seat.cockpit):
		if seat:seat.leave()
		return
	exit_seat=seat
	exit_trial=temporary
	exit_motion=Exit.new(seat,passenger)
	exit_time=0.
	if passenger:
		exit_peer=seat.peer.id+"/park"
		seat.cockpit.reparent(district,true)
		# The shared driver model belongs to the peer renderer.
		exit_motion.borrowed=false
	seat.lamps.hide()
	exit_motion.prepare_exit(Neighborhood.world(player,district.gallery+Neighborhood.EYE),Vector3(tilt,aim,0.))
	marker.hide()
	hint.text=""

func step_out(dt:float) -> void:
	# Use the walk through the door to stage the surrounding interiors.
	district.stream(player,false,true)
	district.tick(player,minf(dt,.1),camera)
	exit_time+=minf(dt,.1)
	exit_motion.sample(minf(1.,exit_time/EXIT_DURATION))
	if exit_peer:
		var shell=peers.others.get(exit_peer,{}).get("model")
		if is_instance_valid(shell):shell.visible=exit_motion.outdoors
	if exit_time<EXIT_DURATION:return
	exit_seat.leave()
	if exit_trial:
		exit_seat.car.hide()
		exit_seat.car.queue_free()
		stops.dealer.update_display(stops.dealer.chosen)
	exit_motion=null
	exit_peer=""
	exit_seat=null
	update_camera()
	update_hud(dt)
	if not captured:capture()

func release_driver_seat() -> void:
	if not driver_seat:return
	driver_seat.leave()
	driver_seat=null

func standing_camera() -> Transform3D:
	return district.global_transform*Transform3D(Basis.from_euler(Vector3(tilt,aim,0.)),Neighborhood.world(player,district.gallery+Neighborhood.EYE))

func update_camera() -> void:
	if exit_motion or furniture.rising:return
	if driver_seat and (not driving() or driver_seat.car!=car):release_driver_seat()
	if hold_recovery_camera:return
	if trial() and stops.dealer.cabin:
		stops.dealer.cabin.update(minf(.1,get_process_delta_time()))
		return
	if not driving():
		camera.position=Neighborhood.world(player,district.gallery+Neighborhood.EYE)
		camera.rotation=Vector3(tilt,aim,0.)
		walkers.pet_camera()
		return
	if not driver_seat:
		var spec:=Vehicle.Preparation.select_model(Vehicle.Preparation.catalogue().items,vehicle.get("vehicle",""))
		driver_seat=Seat.new()
		driver_seat.setup(self,spec.item,spec.item.variants[spec.index],false)
	driver_seat.update(minf(.1,get_process_delta_time()))

func current_seat() -> Seat:
	if ride.driver_id:return ride.seat
	return stops.dealer.cabin if trial() else driver_seat

func open_phone(maps:bool) -> void:
	release()
	game.read_local("phone",capture,{},camera)
	if maps and is_instance_valid(game.directory_view) and game.directory_view.launcher:
		game.directory_view.launcher.open_app("maps")

func update_hud(dt:float) -> void:
	remaining-=dt
	if remaining<=0.:notice.text=""
	marker.visible=not furniture.active()
	var ride_hint:=ride.hint(self,dt)
	if ride_hint:
		hint.text=ride_hint
		guide.text=""
		return
	stops.refresh()
	var action:=furniture.hint()
	var hello:="" if driving() or action or stops.hint or furniture.active() else walkers.greeting()
	if driving():
		var gauge:=("Battery" if stops.energy.electric else "Fuel")+" %d%%"%stops.energy.percent
		if stops.energy.empty():gauge=stops.energy.recovery_hint()
		hint.text=gauge+Bindings.hint("        Space    Brake        L    Lights        M    Maps" if trial() else "        Space    Brake        L    Lights        E    Get out        M    Maps")
		if stops.hint:hint.text+="        "+Bindings.hint(stops.hint)
		var seat:=current_seat()
		if seat and seat.cockpit.cabin_view.hint:hint.text=seat.cockpit.cabin_view.hint
	elif action or furniture.active():hint.text=action
	elif stops.hint:hint.text=Bindings.hint(stops.hint)
	elif hello:hint.text=Bindings.hint(hello)
	elif car and car.near_door(player):hint.text=Bindings.hint("E    Get in the car")
	elif district.at_host(player,aim,tilt):
		hint.text=Bindings.hint("E    Host stand        P    Phone")
	else:
		var posted:=nearest_sign()
		if posted:hint.text=Bindings.hint("E    Inspect the sign")+"    ·    "+posted.address
		elif on_property():hint.text=Bindings.hint("B    Build here")
		else:hint.text=""
	if not on_property() and not furniture.active() and not stops.refuel.busy_hands() and service.owned_site():
		if hint.text:hint.text+="        "
		hint.text+=Bindings.hint("B    Build restaurant")
	guide.text=route_guide()

func route_guide() -> String:
	if not destination:return ""
	if destination.get("apartmentFloor") and destination.get("building"):
		if not driving():
			var cue:=directions.stair_guide(district,player,destination)
			if cue=="reached":
				if destination.get("tour"):
					tell("Unit %d01    ·    Return to the sale sign to move in."%(destination.apartmentFloor+1),5.)
				destination={}
				return ""
			if cue:return cue
	elif not (driver_seat and driver_seat.automatic) and player.distance_to(Vector2(destination.x,destination.z))<2.5:
		destination={}
		return ""
	return directions.guide(player,car.yaw if driving() else aim,destination,driving())

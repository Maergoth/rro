extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## The server owns addresses, discovery and the saved parking space.
## Movement between doors is cosmetic and never advances a service shift.
signal moved(x:float,z:float)
signal enter(place:Dictionary)
signal back
signal parked(parking:Dictionary)
signal boarded
signal shop_homes_requested
signal build_requested(site:Dictionary)
signal garage_request(body:Dictionary)
signal mileage(meter)
signal fuel_requested(place:Dictionary)
signal clinic_requested(place:Dictionary)
signal directory_requested(source:String)
signal places_wanted
signal loading_step
var doorstep:Node3D
var reading_distance:=false
var has_phone:=false
var has_tablet:=false
var phone_model:=""
var job_search:=false
var shopping_homes:=false
var realty:=preload("res://scripts/street_realty.gd").new()
const Dealer=preload("res://scripts/car_dealer.gd")
var dealer:Dealer
var angling
var dealerships:Array=[]
var ride
var in_crew:=false
var character_style:Dictionary
const Block=preload("res://scripts/commute_block.gd")
const Jobs=preload("res://scripts/frame_jobs.gd")
# This is a ceiling on optional work during the initial street reveal,
# never a delay at a doorway or a requirement to finish before driving.
const RESERVE_MS:=1200
const Screen=preload("res://scripts/world_surface.gd")
const Weather=preload("res://scripts/room_weather.gd")
const Walking=preload("res://scripts/local_walk.gd")
const Look=preload("res://runtime3d/look_render.gd")
const HUD=preload("res://scripts/commute_hud.gd")
const Route=preload("res://scripts/commute_route.gd")
const Parking=preload("res://scripts/public_parking.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")
const Outfit=preload("res://scripts/guest_meshes.gd").OutfitImport
const DISTRICT_SHADER=preload("res://scripts/commute_surface.gdshader")
const Preparation=preload("res://scripts/street_preparation.gd")
var preparation:Preparation
var load_times:={}
const ROAD_HALF:=4.
const CHUNK:=160.
const BLOCK:=40.
const CURB:=2.8
const WALK_RADIUS:=.30
var walk_scale:=1.
var door_blocked:=false
var roads:=preload("res://scripts/district_roads.gd").new()
var region:String
var extent:Vector2
var places:Array
var destination:Dictionary
var owns_cursor:=false
var free_roam:bool
var automatic:=false
var auto_phone:=false
var phone_stop:Dictionary={}
var choosing:=false
var in_garage:=false
var inside_id:=""
var ground_id:=""
var retained_room
var street_sky:Environment
var sunlight:=preload("res://scripts/street_sun.gd").new()
var street_atlas:=0
var light_states:Dictionary={}
var vehicle_id:=""
const VehicleEnergy=preload("res://scripts/vehicle_energy.gd")
var energy:=VehicleEnergy.new()
var refuel:=preload("res://scripts/refueling.gd").new()
var listener_id:=""
var pending_exit:={}
var vehicle_recipe:=""
var vehicle_sku:=""
var catalog_price:=0
var base_price:=0
var lamps
var district:=Node3D.new()
var chunk_wait_ms:=0
var route:Route
var sky_conditions:Dictionary
var horizon:=preload("res://scripts/district_horizon.gd").new()
var solid_buildings:=0
var position_2d:Vector2
var stair_height:=0.
var locked_unit:=""
var parking:Dictionary
var car:Node3D
var vehicle_renderer:Look
var activity:=preload("res://scripts/commute_activity.gd").new()
var contacts:=preload("res://scripts/street_contacts.gd").new()
var handling:=preload("res://scripts/car_motion.gd").new()
var wait_for_neutral:=false
var sound_drive:=preload("res://scripts/driving_audio.gd").new()
var exterior_model:Node3D
var cockpit
var driver:Outfit
var building_cabin:=false
var boarding_deadline:=0
var driving:=false
var driving_lens:=false
var speed:=0.
var max_mph:=80
var yaw:=0.
var pitch:=-.10
var orbit:=0.
var steering:=0.
var bicycle:=false
var car_length:=4.
var car_width:=2.
var water_entry:=Vector2.INF
var water_bank:=Vector2.INF
var bank_yaw:=0.
var recovering:=false
const WATER_WARNING:="Open water   ·   Steer back to shore"
var frozen:=false
var last_chunk:=Vector2i(-1,-1)
var last_block:=Vector2i(-1,-1)
var map_blocks:={}
var batches:={}
var pending:Array[Vector2i]=[]
var staging_block:Block
var staging_key:Vector2i
var stage:=SubViewport.new()
var lens:=Camera3D.new()
var paint:=ShaderMaterial.new()
var asphalt:ShaderMaterial
var hud:=HUD.new()
var nearby:Dictionary={}
var build_site:Dictionary={}
var tour_place:Dictionary={}
var dining
var fuel_station:Dictionary={}
var clinic_reception:Dictionary={}
var occupied_pumps:Array[Vector2]=[]
var bench_target:=Vector3.ZERO
var seated:=Vector3.ZERO
var stand_at:Vector2
var nearby_door:=Vector2i(-1,-1)
var entering_door:=Vector2i(-1,-1)
var garage:Dictionary={}
var parking_before:Dictionary={}
var orbit_delay:=0.
var focused:=true
const CarExit=preload("res://scripts/car_exit.gd")
var exit_motion:CarExit
var enter_after_exit:=false
var arrival:Tween
var blend:Tween
var veil:=ColorRect.new()

static func point(place:Dictionary) -> Vector2:
	return Vector2(place.x,place.z)

static func door(place:Dictionary) -> Vector2:
	if place.get("kind") in ["pin","clinic"]:return point(place)
	if place.get("kind")=="fuel":return Block.Relay.counter(place)
	if place.get("kind")=="fishing":return point(place)+Vector2(0.,-3.5)
	if place.get("kind")=="restaurant" and place.get("buildWidth") and place.get("buildHeight"):
		# Leave a clear shoulder on either side between the shop wall
		# and the streetlight line even at a wide mid-block entrance.
		return Block.Shop.plan(place).door+Vector2(0.,.62*float(place.facing))
	if place.has("apartmentStories"):
		return point(place)+Vector2(Block.door_offset(place)+2.25*place.facing,(Block.Facade.FRONT+.85)*place.facing)
	var step:float=Block.Facade.front_z(place)+1.8 if place.has("residential") else 4.87
	return point(place)+Vector2(Block.door_offset(place),step*float(place.facing))

static func garage_slot(place:Dictionary,saved:=false) -> Dictionary:
	var custom:=Block.Facade.custom(place)
	var bay:=Block.custom_bay(place) if custom else Vector2.INF
	var covered:bool=bay.is_finite() if custom else place.get("hasGarage",true)
	if not covered:
		return {"x":place.x,"z":place.z+place.facing*(10.-CURB),"kind":"street","yaw":-PI*.5 if place.facing<0 else PI*.5}
	# The server stores the original five-metre address marker. Recover
	# the centre of the rendered bay from the lot, never from an old pose.
	var x:float=float(place.x)+(5. if fposmod(place.x,BLOCK)<20. else -5.)
	var z:=float(place.z)
	if custom and not saved:
		x=bay.x
		z=bay.y
	elif place.has("residential") and not saved:
		x=place.x+Block.door_offset(place)-Block.Facade.ENTRY_SHIFT*place.facing+Block.Facade.frontage_direction(place)*(Block.Facade.DRIVE+Block.Facade.expansion(place).x)
		z+=(Block.Facade.FRONT-Block.Facade.BAY_DEPTH)*float(place.facing)
	return {"x":x,"z":z,"yaw":PI if place.facing>0 else 0.,"kind":"garage","placeId":place.id}

static func garage_to_road(p:Vector2,angle:float) -> float:
	# A deep bay may be closer to the back street. Always leave through
	# the opening, even when parked in the rear half of a doubled parcel.
	var side:=forward(angle).y
	var road:float=(ceilf(p.y/BLOCK) if side>0. else floorf(p.y/BLOCK))*BLOCK
	return (road-p.y)*side

func garage_position(slot:Dictionary,saved:=false) -> Dictionary:
	if slot.get("kind")=="garage":
		for place in places:
			if place.id==slot.placeId:return garage_slot(place,saved)
	return slot

func refresh_garage() -> void:
	if parking.get("kind")!="garage" or (driving and not in_garage) or arrival:return
	var updated:=garage_position(parking)
	if updated==parking:return
	parking=updated
	if is_instance_valid(car):park_model(parking)
	if in_garage:
		position_2d=point(parking)
		yaw=parking.yaw
		in_garage=parking.kind=="garage"
		update_camera()
	if parking.kind=="street":parked.emit(parking)

func deliver_paper() -> void:
	if is_instance_valid(doorstep):
		doorstep.queue_free()
		doorstep=null
	for place in places:
		if place.kind=="home" and place.get("mine",false):
			doorstep=preload("res://scripts/daily_paper.gd").deliver(district,door(place),place.facing)
			break

func refresh_addresses(data:Dictionary) -> void:
	update_chunks(data)
	deliver_paper()
	var available:=func(id):return places.any(func(place):return place.id==id and place.accessible)
	if destination.get("kind")=="home" and not available.call(destination.id):set_destination({})
	if parking.get("kind")!="garage" or available.call(parking.placeId):return
	# A move invalidates garage parking. Keep the old street and place
	# the vehicle at its curb rather than inside the new lot's walls.
	var curb:=point(parking)+forward(parking.yaw)*(garage_to_road(point(parking),parking.yaw)-CURB)
	parking=street_slot(curb,-PI*.5)
	park_model(parking)
	if in_garage:
		in_garage=false
		position_2d=point(parking)
		yaw=parking.yaw
		update_camera()
	parked.emit(parking)

func request_places() -> void:
	places_wanted.emit()

# Keys and invitations can change during a drive. Refresh the GPS list, map
# markers and door prompts without rebuilding the loaded street.
func update_places(list:Array) -> void:
	# Only rebuild a streamed lot whose reservation mask actually changed.
	# A route still in transit can take the next free space at that venue.
	var changed:={}
	for place in list:
		if not Parking.count(place):continue
		var key:=Preparation.cell(place)
		if destination.get("id")==place.id and (place.get("takenBays",0)!=destination.get("takenBays",0) or place.get("shopShape")!=destination.get("shopShape")):
			set_destination(place)
		if place.has("parkingLot"):
			var other:=Preparation.cell(place.parkingLot)
			for entry in map_blocks.get(other,[]):
				if entry.kind!="parking" or entry.id!=place.id:continue
				var mask:=int(place.get("takenBays",0))>>int(entry.firstBay)
				if mask!=entry.takenBays:
					entry.takenBays=mask
					changed[other]=true
		for shown in map_blocks.get(key,[]):
			if shown.id!=place.id:continue
			var expanded:bool=shown.get("shopShape")!=place.get("shopShape")
			if expanded and parking.get("kind")=="lot" and parking.placeId==place.id:
				parking.merge(Parking.slot(place,parking.bay),true)
				if in_garage:position_2d=point(parking)
				if not driving or in_garage:park_model(parking)
			if expanded:
				var cells:=Parking.lots(place)
				map_blocks[key]=map_blocks[key].filter(func(item):return item.id==place.id or not cells.has(point(item)))
			var difference:=int(shown.get("takenBays",0))^int(place.get("takenBays",0))
			if not expanded and not (difference&((1<<Parking.on_site(place))-1)) and shown.get("buildWidth")==place.get("buildWidth") and shown.get("buildHeight")==place.get("buildHeight"):continue
			for field in ["shopShape","buildWidth","buildHeight"]:
				if place.has(field):shown[field]=place[field]
			shown.takenBays=place.get("takenBays",0)
			changed[key]=true
	for key:Vector2i in changed:
		if batches.has(key):
			batches[key].free()
			batches.erase(key)
			pending.push_front(key)
	places=list
	refresh_garage()
	roads.refresh(places)
	index_services()
	if destination.get("kind")=="home" and not places.any(func(place):return place.id==destination.get("id") and place.accessible):
		set_destination({})
	nearest()
	if hud.map_open and is_instance_valid(hud.chart):hud.refresh_stops()

func index_services() -> void:
	dealerships=places.filter(func(place):return place.kind=="dealer")
	if dealerships and not dealer:dealer=Dealer.new(self,dealerships.front(),garage_request.emit)
	nearest_dealer()

func nearest_dealer() -> void:
	if not dealer or dealerships.is_empty():return
	var best:Dictionary=dealerships[0]
	var distance:=INF
	for shop:Dictionary in dealerships:
		var gap:=position_2d.distance_squared_to(point(shop)+Vector2(0,10))
		if gap<distance:
			best=shop
			distance=gap
	dealer.select_shop(best)

static func forward(angle:float) -> Vector2:
	return Vector2.UP.rotated(-angle)

func street_slot(p:Vector2,angle:float) -> Dictionary:
	var requested:=p
	if roads and roads.base:p=roads.curb_point(p)
	var center:=(p/BLOCK).round()*BLOCK
	var offset:=p-center
	var horizontal:=absf(offset.y)<=absf(offset.x)
	offset=requested-center
	# Avoid the crossings even when requesting parking immediately after a turn.
	if horizontal:
		var x:=floorf(p.x/BLOCK)*BLOCK+clampf(fposmod(p.x,BLOCK),8.,32.)
		var south:=offset.y>0. if absf(offset.y)>.25 else forward(angle).x>0.
		if center.y==0. or center.y>=extent.y:south=center.y==0.
		var across:=4. if roads and roads.city(Vector2(x,center.y)) else CURB
		return {"kind":"street","x":x,"z":center.y+(across if south else -across),"yaw":-PI*.5 if forward(angle).x>=0. else PI*.5}
	var z:=floorf(p.y/BLOCK)*BLOCK+clampf(fposmod(p.y,BLOCK),8.,32.)
	var east:=offset.x>0. if absf(offset.x)>.25 else forward(angle).y<0.
	if center.x==0. or center.x>=extent.x:east=center.x==0.
	var along:=4. if roads and roads.city(Vector2(center.x,z)) else CURB
	return {"kind":"street","z":z,"x":center.x+(along if east else -along),"yaw":0. if forward(angle).y<=0. else PI}

func setup(data:Dictionary,indoors:=false) -> void:
	var started:=Time.get_ticks_usec()
	setup_site(data,indoors)
	setup_vehicle(data,indoors)
	build_more(2 if indoors else 5)
	Hitches.street_event(self,&"street_setup",started)
	if not indoors:activate(data)

# Downloaded payloads are private to this load. Keep a hidden street inert
# while preparing its first visible ring, including a resumed cockpit.
# Only the scene owner may turn that preparation into a playable street.
func load_download(data:Dictionary,indoors:=false) -> bool:
	var tree:=get_tree()
	# A player can close the tour while this street is still being prepared.
	# Resume our own waiters on cancellation as well as on the next frame.
	tree.process_frame.connect(advance_load)
	var mode:=process_mode
	process_mode=Node.PROCESS_MODE_DISABLED
	hide()
	preparation=Preparation.new()
	preparation.launch(data)
	# All districts reuse the same cloud, arbor and housing profiles.
	Weather.prepare_banks()
	Block.Grove.prepare()
	Block.Architecture.Residences.prepare()
	for place in data.get("places",[]):
		if place.kind=="fuel":
			preload("res://scripts/relay_fittings.gd").prepare()
			break
	# Begin the local outfit at the same time as the district. Both jobs
	# own their imports. A cancelled load owns these nodes via the stage
	# and district until setup_site and spawn_vehicle take over.
	var sku:String=data.get("vehicle","")
	var immediate:bool=not indoors and sku!="" and (data.get("boarded",false) or data.get("automatic",false)
		or data.get("resume",{}).get("vehicle","")==sku)
	# Newly issued curb parking starts beside the player. Overlap outfit
	# parsing with the district download, just as for a resumed drive.
	var prepare_early:bool=immediate or (not indoors and sku!="" and not data.get("parking")
		and not data.get("resume") and DisplayServer.get_name()!="headless")
	if prepare_early:
		vehicle_renderer=Look.new()
		stage.add_child(vehicle_renderer)
		create_driver(district,data.get("character_look",{}))
		driver.prefetch(vehicle_renderer)
	while preparation and not WorkerThreadPool.is_task_completed(preparation.task):
		if prepare_early:driver.advance(vehicle_renderer)
		await loading_step
	if not preparation or not is_inside_tree():return false
	preparation.join()
	var started:=Time.get_ticks_usec()
	load_times={"queue_us":preparation.started-preparation.queued,"worker_us":preparation.finished-preparation.started,
		"pickup_us":started-preparation.finished,"attach_us":0,"peak_us":0}
	setup_site(data,indoors)
	finish_slice(started)
	await loading_step
	if not preparation or not is_inside_tree():return false
	started=Time.get_ticks_usec()
	setup_vehicle(data,indoors)
	# When the player starts beside a parked car they can board immediately.
	# Warm its material passes while the loading cover is still up. A parked
	# car elsewhere in the district never gets a driver or mirror preview.
	var warm_driver:bool=immediate or (not indoors and not bicycle and nearby_cabin() and DisplayServer.get_name()!="headless")
	if warm_driver and not prepare_early and driver:driver.prefetch(vehicle_renderer)
	finish_slice(started)
	var target:=mini(pending.size(),2 if indoors else 5)
	var reserve_until:=Time.get_ticks_msec()+RESERVE_MS
	while batches.size()<target or (warm_driver and (driver!=null or building_cabin)) or (
			not indoors and Time.get_ticks_msec()<reserve_until and (pending or activity.reserve_needed())):
		await loading_step
		if not preparation or not is_inside_tree():return false
		started=Time.get_ticks_usec()
		if warm_driver:
			while (driver!=null or building_cabin) and Time.get_ticks_usec()-started<1750:
				prepare_driver()
				if driver and driver.task>=0:break
		# The input and view are still covered. Prepare the same local
		# models that would otherwise arrive in the first few moving frames.
		# A home window never requests a whole district ring.
		var reserve:bool=not indoors and Time.get_ticks_msec()<reserve_until
		if reserve and activity.reserve_needed() and Time.get_ticks_usec()-started<3200:
			activity.reserve_step()
		while pending and (reserve or batches.size()<target) and Time.get_ticks_usec()-started<(3900 if reserve else 1700):
			build_more(1)
		finish_slice(started)
	if not indoors:
		load_times.prebuilt_blocks=batches.size()
		load_times.prebuilt_cars=activity.ready_cars.size()
		load_times.prebuilt_walkers=activity.ready_walkers.size()
	tree.process_frame.disconnect(advance_load)
	if warm_driver:
		await warm_cabin()
		if not preparation or not is_inside_tree():return false
	preparation=null
	process_mode=mode
	if not indoors:
		show()
		activate(data)
	return true

func advance_load() -> void:
	loading_step.emit()

func finish_slice(started:int) -> void:
	var took:=Time.get_ticks_usec()-started
	load_times.attach_us+=took
	load_times.peak_us=maxi(load_times.peak_us,took)
	Hitches.street_event(self,&"street_setup",started)

func setup_site(data:Dictionary,indoors:bool) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	region=data.regionId
	vehicle_id=data.get("vehicle","")
	character_style=data.get("character_look",{})
	if indoors:
		inside_id=data.origin.id
		hide()
	extent=Vector2(data.width,data.depth)
	places=data.places
	if preparation:
		roads=preparation.roads
		roads.install()
	else:roads.setup(region,extent,places,data)
	in_crew=data.get("inCrew",false)
	destination=data.get("destination",{})
	free_roam=destination.is_empty()
	var origin:Dictionary=data.origin
	position_2d=door(origin)
	index_services()
	yaw=PI if origin.facing>0 else 0.
	parking=garage_position(data.get("parking",{}))
	if parking.has("towAt"):arm_tow(parking.towAt,data.get("serverTime",parking.towAt))
	var frame:=Screen.new()
	add_child(frame)
	if indoors:
		# Avoid allocating full desktop-sized render targets (including
		# MSAA) for the first draw of a hidden home preview.
		frame.size=Vector2(160,90)
	else:frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.world_3d=World3D.new()
	frame.mount(stage)
	if not indoors:Hitches.watch(self,stage)
	stage.add_child(lens)
	lens.add_child(preload("res://scripts/car_plate.gd").new())
	stage.add_child(district)
	deliver_paper()
	Walking.standing_lens(lens)
	lens.far=1320.
	landscape(data)
	create_renderer()

func setup_vehicle(data:Dictionary,indoors:bool) -> void:
	if preparation and preparation.normals.has(Preparation.Normals.TRIM):
		vehicle_renderer.trim_pages=preparation.take_normals(Preparation.Normals.TRIM)
	if preparation:
		activity.actor_pages=preparation.take_normals(Preparation.Normals.ACTOR)
	var origin:Dictionary=data.origin
	if data.get("vehicle",""):
		var saved:=not parking.is_empty()
		if parking.is_empty():
			var street:=point(origin)+Vector2(Block.door_offset(origin),float(origin.facing)*(10.-CURB))
			var east:bool=destination.is_empty() or destination.x>=origin.x
			parking=street_slot(street,-PI*.5 if east else PI*.5)
		var vehicle_start:=Time.get_ticks_usec()
		spawn_vehicle(vehicle_id,character_style,preparation,int(data.get("paintSeed",0)))
		Block.Lot.Art.damage(exterior_model,int(data.get("damage",0)))
		# Prepare the parked driver's known outfit while the first ring and
		# street shaders are loading. Attaching the rig still happens a part
		# at a time, and a vehicle parked elsewhere never starts the job.
		if indoors and driver and nearby_cabin():driver.prefetch(vehicle_renderer)
		Hitches.street_event(self,&"player_vehicle",vehicle_start)
		if saved and (origin.kind=="start" or data.get("beside_vehicle")):position_2d=exit_point()
		var toward:=boarding_point()-position_2d
		if toward.length_squared()<.08:toward=point(parking)-position_2d
		yaw=-Vector2.UP.angle_to(toward)
		pitch=-.28 if toward.length()<5. else -.06
	else:
		parking={}
	energy.apply(data.get("energy",{}))
	add_child(hud)
	hud.setup(self,data)
	if parking.has("towedAt"):tow_message(parking)
	add_child(veil)
	veil.mouse_filter=MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color=Color("0c2e42")
	veil.hide()
	var saved_pose:Dictionary=data.get("resume",{}) if not indoors else {}
	if saved_pose:
		position_2d=point(saved_pose)
		yaw=float(saved_pose.yaw)
		pitch=-.08
	update_chunks(data,preparation)
	activity.setup(self,float(data.hour))
	if preparation:activity.choose_fleet(preparation.stock)
	activity.customers.sync(self,data.get("guestParking",[]))
	sound_drive.setup(self)

func activate(data:Dictionary) -> void:
	var saved_pose:Dictionary=data.get("resume",{})
	if saved_pose:
		if not saved_pose.get("vehicle",""):
			var saved_height:=float(saved_pose.get("y",0.))
			var floor_y:=surface_at(position_2d,saved_height)
			if absf(floor_y-saved_height)<.24:stair_height=floor_y
			elif saved_height>0.:
				var clear:=safe_exit(position_2d,yaw,0.,0.,false,false)
				position_2d=clear if clear.is_finite() else door(data.origin)
		if car and saved_pose.get("vehicle")==vehicle_id and legal_pose(position_2d,yaw):
			board(true)
			in_garage=parking.get("kind") in ["lot","garage"] and point(parking).distance_squared_to(point(saved_pose))<1.
			position_2d=point(saved_pose)
			yaw=float(saved_pose.yaw)
			park_model(saved_pose)
		elif not walkable(position_2d):
			# A lot may have been built or parking changed while away.
			var clear:=safe_exit(position_2d,yaw,0.,0.,false,false)
			position_2d=clear if clear.is_finite() else door(data.origin)
	elif car and not walkable(position_2d):position_2d=exit_point()
	if data.has("exit_door") and data.origin.id==data.exit_door.site:
		leave_house(data.origin,data.exit_door.key,data.exit_door.yaw,data.exit_door.pitch)
	if data.get("automatic",false) and destination:start_auto(true)
	elif data.get("boarded",false) and car:board()
	nearest()
	update_camera()
	hud.refresh(1.)
	capture()

func street_stats() -> Dictionary:
	return {"zone":"street","driving":driving,"automatic":automatic,"choosing":choosing,"boarding":boarding_deadline>0,
		"bicycle":bicycle,"speed_mps":snappedf(speed,.1),"blocks":batches.size(),"pending_blocks":pending.size(),
		"cars":activity.cars.size(),"pedestrians":activity.walkers.size(),"last_chunk_roundtrip_ms":chunk_wait_ms,
		"resolution":[stage.size.x,stage.size.y],"visible":is_visible_in_tree(),"street_load":load_times}

func nearby_cabin() -> bool:
	return (driver!=null or building_cabin) and position_2d.distance_squared_to(point(parking))<144.

func warm_frontage() -> void:
	# Draw the actual parked view once during home arrival. Compiling the
	# street pipelines at the door can otherwise block the first motion.
	# A tiny target uses the same renderer and sample count. No street
	# controls, simulation or extra network requests run during this draw.
	if DisplayServer.get_name()=="headless":return
	update_camera()
	stage.size=Vector2i(160,90)
	# The occupied home deliberately omits its own shell. Include its
	# transparent window pass in the hidden draw before walking outside.
	var pane:=Block.Facade.sample_pane()
	lens.add_child(pane)
	stage.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if is_instance_valid(pane):pane.free()

func warm_cabin() -> void:
	# Draw real driver, instruments, mirror glass and headlight materials
	# once without boarding, advancing the radio or running traffic. At
	# home only the hidden cockpit leaves the house viewport for this draw.
	if DisplayServer.get_name()=="headless" or bicycle or not cockpit or not cockpit.cabin_view:return
	var at_home:=not inside_id.is_empty()
	var previous_size:=stage.size
	var previous_mode:=stage.render_target_update_mode
	if at_home:cockpit.reparent(stage,false)
	else:exterior_model.hide()
	cockpit.show()
	lens.position=cockpit.global_transform*Vector3(cockpit.eye)
	lens.rotation=Vector3(-.25,0. if at_home else car.rotation.y,0.)
	cockpit.cabin_view.mirrors.prime(self)
	lamps.show()
	stage.size=Vector2i(160,90)
	stage.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or not is_instance_valid(cockpit):return
	# An exit between the ready signal and draw already restored the street.
	if at_home and cockpit.get_parent()!=stage:return
	cockpit.hide()
	lamps.hide()
	if at_home:cockpit.reparent(car,false)
	else:exterior_model.show()
	stage.size=previous_size
	stage.render_target_update_mode=previous_mode
	update_camera()
	load_times.cabin_preview=true

func landscape(data:Dictionary) -> void:
	var weather:=Weather.new()
	var sky:=Environment.new()
	sky.background_mode=Environment.BG_SKY
	weather.setup(sky)
	var hour:=float(data.hour)
	sky_conditions={"localTime":"%02d:%02d"%[int(hour),int(hour*60.)%60],"weather":data.get("weather",{"cloud":.31})}
	weather._sample(sky_conditions)
	lens.environment=sky
	street_sky=sky
	street_atlas=stage.positional_shadow_atlas_size
	paint.shader=DISTRICT_SHADER
	if preparation:
		var _yard:=preparation.take_normals(Preparation.Normals.YARD)
		Preparation.Surfaces.bind(paint,preparation.ground,preparation.details)
		preparation.ground.clear()
		preparation.details.clear()
	else:Preparation.Surfaces.bind(paint)
	paint.set_shader_parameter("sun",weather.sun)
	paint.set_shader_parameter("horizon",weather.horizon)
	paint.set_shader_parameter("day",weather.daylight)
	paint.set_shader_parameter("cloud",weather.cloud)
	paint.set_shader_parameter("visibility_km",lerpf(1.03,.53,weather.rain))
	if preparation:horizon=preparation.horizon
	else:horizon.prepare(region,roads,places,data.get("chunks",[]))
	horizon.install(district,roads,paint)
	var ground:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=extent+Vector2.ONE*2280.
	ground.mesh=plane
	ground.position=Vector3(extent.x*.5,0.,extent.y*.5)
	asphalt=paint.duplicate() as ShaderMaterial
	Preparation.Surfaces.bind(asphalt)
	asphalt.set_shader_parameter("ground",true)
	asphalt.set_shader_parameter("zoning",roads.mask)
	asphalt.set_shader_parameter("terrain",roads.terrain)
	ground.material_override=asphalt
	district.add_child(ground)
	sunlight.install(self,weather,hour,ground)

func create_renderer() -> void:
	if not vehicle_renderer:
		vehicle_renderer=Look.new()
		stage.add_child(vehicle_renderer)
	var renderer:=vehicle_renderer
	var shader_start:=Time.get_ticks_usec()
	renderer.shaders(false,false,true)
	Hitches.street_event(self,&"vehicle_shaders",shader_start)
	# Keep the edge pass near the camera even for distant addresses.
	renderer.reparent(lens,false)
	renderer.strokes.set_shader_parameter("enabled",true)
	renderer.strokes.set_shader_parameter("choice",0)

func spawn_vehicle(sku:String,character_look:Dictionary,prepared:Preparation=null,paint_seed:=0) -> void:
	if not vehicle_renderer:create_renderer()
	var renderer:=vehicle_renderer
	car=Node3D.new()
	district.add_child(car)
	park_model(parking)
	var selection:=prepared.model if prepared else Preparation.select_model(Preparation.catalogue().items,sku)
	var found:Dictionary=selection.item
	var index:int=selection.index
	var dimensions:Array=found.variants[index].size
	car_length=float(dimensions[0])
	car_width=float(dimensions[1])
	vehicle_recipe=found.recipe
	vehicle_sku=found.variants[index].key
	max_mph=int(found.variants[index].get("stats",{}).get("maxMph",80))
	base_price=roundi(float(found.variants[0].get("priceCents",0))/100.)
	catalog_price=roundi(float(found.variants[index].get("priceCents",0))/100.)
	bicycle=vehicle_recipe=="bike"
	energy=VehicleEnergy.new(self,sku,vehicle_recipe,not (dealer and dealer.seated) and not (ride and ride.rider))
	var load_started:=Time.get_ticks_usec()
	var model:Node3D
	if bicycle:
		model=preload("res://scripts/commute_bicycle.gd").new().setup(index,paint.get_shader_parameter("day"))
		model.riding(false)
		car_width=maxf(.64,car_width)
	else:
		model=Block.Lot.Art.instance(renderer,found.code,index,prepared.parsed if prepared else null,paint_seed)
		if not paint_seed and prepared and prepared.finish.a:model.set_meta("coach_finish",prepared.finish)
	Hitches.street_event(self,&"vehicle_model",load_started)
	car.add_child(model)
	exterior_model=model
	if not (dealer and dealer.seated) and not (ride and ride.rider):Block.Lot.Art.identify(model,listener_id)
	model.rotation.y=PI*.5 # Supply models face local +X.
	model.position.y=.027
	if is_instance_valid(cockpit) and cockpit.get_parent()==district:cockpit.reparent(car,false)
	else:create_driver(car,character_look)
	var tint:=Color("747f9e").lerp(Color.WHITE,paint.get_shader_parameter("day"))
	for material in renderer.contours:material.set_shader_parameter("outdoor_tint",tint)
	renderer.contours.clear()
	Block.Lot.Art.contact(model,Vector2(car_length,car_width),-.011,bicycle)

func create_driver(parent:Node3D,character_look:Dictionary) -> void:
	cockpit=preload("res://scripts/commute_cockpit.gd").new()
	parent.add_child(cockpit)
	cockpit.hide()
	driver=Outfit.new(cockpit.prepare(character_look,ride!=null and ride.rider))

func prepare_driver(immediate:=false) -> void:
	if not driver and not building_cabin:return
	var started:=Time.get_ticks_usec()
	var part:=&"driver_controls"
	if building_cabin:
		part=StringName("cabin_"+str(cockpit.cabin_view.build_step))
		building_cabin=not cockpit.cabin_view.build_next(self)
	elif not immediate and not driver.advance(vehicle_renderer):part=&"driver_import"
	elif not immediate and not activity.stage_body(cockpit.actor,cockpit.ids):part=&"driver_rig"
	else:
		driver=null
		cockpit.setup(vehicle_renderer,bicycle,car_width,float(paint.get_shader_parameter("day")),self)
		if immediate:activity.actor_pages=null
		if not bicycle:
			building_cabin=true
			lamps=preload("res://scripts/car_headlights.gd").new()
			lens.add_child(lamps)
			lamps.setup(self)
		activity.tint_new_meshes()
	Hitches.street_event(self,part,started)
	# Routine preloading advances one part at a time. On early entry use
	# spare time for ready parts, without waiting on the outfit worker.
	while building_cabin and (immediate or (boarding_deadline and Time.get_ticks_usec()-started<1800)):
		building_cabin=not cockpit.cabin_view.build_next(self)
	Hitches.street_event(self,&"driver_load",started)

func park_model(slot:Dictionary) -> void:
	car.position=Vector3(slot.x,0.,slot.z)
	car.rotation.y=slot.yaw

func release_vehicle() -> void:
	# A dashboard or phone button may still be handling this click.
	for node in [lamps,car]:
		if node:
			node.hide()
			node.queue_free()
	lamps=null
	car=null
	cockpit=null
	exterior_model=null
	driver=null
	building_cabin=false

func arm_tow(deadline:int,server_now:int) -> void:
	parking.towAt=deadline
	parking.towClock=Time.get_ticks_msec()+maxi(0,deadline-server_now)

func tow_seconds() -> int:
	return maxi(0,ceili((int(parking.get("towClock",0))-Time.get_ticks_msec())*.001))

func tow_message(slot:Dictionary) -> void:
	var where:="the curb"
	if slot.kind=="lot":
		for place in places:
			if place.id==slot.placeId:
				where=place.name+"   ·   Bay "+str(int(slot.bay)+1)
				break
	hud.tell("Towed to "+where+"   ·   Follow the car marker")
	hud.timer=8.

func align_district(offset:Transform3D) -> void:
	district.transform=offset
	sunlight.align(self)
	if horizon.range_basis!=offset.basis:horizon.update_range(offset.basis)
	for surface in [paint,asphalt,horizon.material]:surface.set_shader_parameter("to_street",offset.affine_inverse())
	for batch:Block in batches.values():
		if batch._paint and batch._paint!=paint:batch._paint.set_shader_parameter("to_street",offset.affine_inverse())

static func apply_front_snapshot(lots:Array,lot:Dictionary,snapshot:Dictionary) -> void:
	if snapshot:
		for entry in lots:
			if entry.id==lot.id:entry.snapshot=snapshot

# One world per streamed district. Both cameras use the same light sources and
# the same meshes. Changing the active camera never requires a second block.
func room_frame(lot:Dictionary,span:Vector2i,level:=0) -> Transform3D:
	var garden:Dictionary=lot.get("exterior",{})
	for entry in map_blocks.get(Preparation.cell(lot),[]):
		if entry.id==lot.id:garden=entry.get("exterior",{})
	return Block.Facade.to_street(lot,span,level,Block.door_offset(lot),garden)

func bind_world(view) -> void:
	var previous:World3D=view.viewport_3d.world_3d
	# Keep the previous scenario referenced until the viewport has detached.
	if previous!=stage.world_3d:view.viewport_3d.world_3d=stage.world_3d
	for segment in view.walls:
		if not segment[2]:sunlight.Radiance.caster(segment[0])
	preload("res://scripts/fixture_shadow_maps.gd").configure(stage,view.viewport_3d.positional_shadow_atlas_size)

func show_room(lot:Dictionary,view) -> void:
	if view:
		ground_id=lot.id
		bind_world(view)
		view.room.transform=room_frame(lot,view.draft.limit.size)
		view.lens.environment.sky=street_sky.sky
		view.lens.environment.background_mode=Environment.BG_SKY
		view.outdoor_light(sky_conditions)
		view.renderer.hide()
		lens.environment=view.lens.environment
		stage.positional_shadow_atlas_size=view.viewport_3d.positional_shadow_atlas_size
	else:
		ground_id=""
		lens.environment=street_sky
		stage.positional_shadow_atlas_size=street_atlas
	var block:=batches.get(Preparation.cell(lot)) as Block
	if block:block.reveal(lot.id,view!=null)

func replace_front(lot:Dictionary,omit:String,snapshot:Dictionary={},edited:=false) -> void:
	inside_id=omit
	var key:=Preparation.cell(lot)
	var lots:Array=map_blocks.get(key,[])
	var block:=batches.get(key) as Block
	for entry in lots:
		if entry.id!=lot.id:continue
		if snapshot and (not block or not block.properties.has(lot.id) or snapshot!=block.properties[lot.id].address.snapshot):
			entry.snapshot=snapshot
			edited=true
		break
	if block and not edited and block.properties.has(lot.id):
		block.reveal(lot.id,omit!="",omit!="")
	else:
		if block:
			block.free()
			batches.erase(key)
		if map_blocks.has(key):
			block=Block.new()
			district.add_child(block)
			build_block(block,key,lots,inside_id)
			batches[key]=block
	refresh_ring()

func update_chunks(data:Dictionary,prepared:Preparation=null) -> void:
	if data.get("regionId",region)!=region:return
	sunlight.sync(self,data)
	var started:=Time.get_ticks_usec()
	if data.has("places") and not prepared:
		places=data.places
		refresh_garage()
		roads.refresh(places)
		index_services()
	var center:=Vector2i((position_2d.clamp(Vector2.ZERO,extent-Vector2.ONE*.01)/CHUNK).floor())
	var blocks:=prepared.blocks if prepared else Preparation.partition(data,places)
	if shopping_homes and data.chunks and data.chunks[0].has("sales"):realty.read(data.chunks,roundi(extent.x/20.))
	for key:Vector2i in map_blocks.keys():
		var delta:Vector2i=(key/4-center).abs()
		if maxi(delta.x,delta.y)>1:map_blocks.erase(key)
	for key:Vector2i in blocks:
		var delta:Vector2i=(key/4-center).abs()
		if maxi(delta.x,delta.y)>1:continue
		if batches.has(key) and map_blocks.get(key)!=blocks[key]:
			batches[key].free()
			batches.erase(key)
		map_blocks[key]=blocks[key]
	last_chunk=center
	refresh_ring()
	Hitches.street_event(self,&"chunk_apply",started)

func stream() -> void:
	# Perimeter roads run half a lane past the district edge. Stream the
	# nearest point inside the district, the only area the server serves.
	var inside:=position_2d.clamp(Vector2.ZERO,extent-Vector2.ONE*.01)
	var current:=Vector2i((inside/CHUNK).floor())
	if current!=last_chunk:
		last_chunk=current
		moved.emit(inside.x,inside.y)
	if Vector2i((position_2d/BLOCK).floor())!=last_block:refresh_ring()
	if pending:
		# Always serve the nearest pending block first. Keep urgent lots
		# synchronous and share the remaining allowance with the outer ring.
		var started:=Jobs.start(&"stream_block",true)
		build_more(1,Jobs.slice_us(1700))
		Jobs.finish(&"stream_block",started)

func prepare_during_transition() -> void:
	# Use spare time while the player takes a seat or steps out. Never
	# hold the animation or take a turn away from a visible block.
	if not activity.reserve_needed() or pending or activity.window_mode:return
	var started:=Jobs.start(&"street_reserve")
	if started:
		activity.reserve_step()
		Jobs.finish(&"street_reserve",started)

func refresh_ring() -> void:
	var started:=Time.get_ticks_usec()
	# A new heading, lease, tour or plan may have replaced the source lots.
	discard_staging()
	last_block=Vector2i((position_2d/BLOCK).floor())
	nearest_dealer()
	for key:Vector2i in batches.keys():
		if (key-last_block).length_squared()>20 or not map_blocks.has(key):
			batches[key].free()
			batches.erase(key)
		else:
			batches[key].window_detail((key-last_block).length_squared()<=2)
	pending.clear()
	for key:Vector2i in map_blocks:
		if batches.has(key) or (key-last_block).length_squared()>16:continue
		pending.append(key)
	pending.sort_custom(func(a,b):return position_2d.distance_squared_to((Vector2(a)+Vector2.ONE*.5)*BLOCK)<position_2d.distance_squared_to((Vector2(b)+Vector2.ONE*.5)*BLOCK))
	if shopping_homes:realty.refresh(self)
	Hitches.street_event(self,&"block_culling",started)

func discard_staging() -> void:
	if staging_block:
		staging_block.free()
		staging_block=null

func build_more(count:int,slice_us:=0) -> void:
	for i in mini(count,pending.size()):
		var started:=Time.get_ticks_usec()
		var key:=pending[0]
		if staging_block and staging_key!=key:discard_staging()
		var block:Block
		if staging_block or (slice_us>0 and (key-last_block).length_squared()>2 and
				not (tour_place and Preparation.cell(tour_place)==key) and
				map_blocks[key].all(func(lot):return lot.kind in ["home","scenery"])):
			# Build off-tree. The skyline, live collisions, lamps and map keep
			# the last complete representation until all parcels are ready.
			if not staging_block:
				staging_key=key
				staging_block=Block.new()
				staging_block.build(Vector2(key)*BLOCK,map_blocks[key],paint,region,inside_id,roads.at(key),roads if roads.base else null,true)
			# A storey or batch is atomic. Leave headroom before starting
			# the next one so a near-full frame doesn't take a second bake.
			var cutoff:=slice_us-mini(850,floori(slice_us*2./3.))
			while staging_block.parts:
				staging_block.assemble()
				if slice_us and Time.get_ticks_usec()-started>=cutoff:
					Hitches.street_event(self,&"block_build",started)
					return
			block=staging_block
			staging_block=null
			district.add_child(block)
			publish_block(block,key,inside_id)
		else:
			block=Block.new()
			district.add_child(block)
			build_block(block,key,map_blocks[key],inside_id)
		pending.pop_front()
		batches[key]=block
		if shopping_homes:realty.build(self,key)
		Hitches.street_event(self,&"block_build",started)

func build_block(block:Block,key:Vector2i,lots:Array,omit:String="") -> void:
	# Keep the streamed records intact. The chosen model only replaces the
	# for-sale frontage for this walker, even across a chunk refresh.
	if tour_place and Preparation.cell(tour_place)==key:
		lots=lots.filter(func(other):
			if other.kind=="home" and other.has("apartmentFloor") and tour_place.has("apartmentFloor") and int(other.apartmentFloor)!=int(tour_place.apartmentFloor):return true
			return not Preparation.occupies(tour_place,other))
		lots.append(tour_place)
	block.build(Vector2(key)*BLOCK,lots,paint,region,omit,roads.at(key),roads if roads.base else null)
	publish_block(block,key,omit)

func publish_block(block:Block,key:Vector2i,omit:String) -> void:
	if sunlight.key:sunlight.field.capture(block,key)
	if block.station:block.station.street=self
	if ground_id and not omit:block.reveal(ground_id,true)
	block.window_detail((key-last_block).length_squared()<=2)
	horizon.detail(key,true)
	block.tree_entered.connect(horizon.detail.bind(key,true))
	block.tree_exiting.connect(horizon.detail.bind(key,false))
	if block.cores:
		var count:=block.cores.size()
		if block.is_inside_tree():count_buildings(count)
		block.tree_entered.connect(count_buildings.bind(count))
		block.tree_exiting.connect(count_buildings.bind(-count))

# Only pay for the software occlusion pass in a built-up district. Leave
# headlamp, mirror and home viewports in charge of their own culling.
func count_buildings(change:int) -> void:
	solid_buildings+=change
	if not is_instance_valid(stage):return
	if solid_buildings>=24 and not stage.use_occlusion_culling:stage.use_occlusion_culling=true
	elif solid_buildings<16 and stage.use_occlusion_culling:stage.use_occlusion_culling=false

func walkable(p:Vector2) -> bool:
	if not Rect2(Vector2.ZERO,extent).has_point(p):return false
	if roads and roads.water(p):return false
	var block:=batches.get(Vector2i((p/BLOCK).floor())) as Block
	if not block:return false
	if block.dealer_lot and block.dealer_lot.blocked(p,WALK_RADIUS):return false
	for rect in block.solids:
		if not rect.grow(WALK_RADIUS).has_point(p):continue
		if not driving and is_instance_valid(dining) and dining.allows(rect,p):continue
		return false
	if activity.customers.blocks(p,WALK_RADIUS):return false
	if car and not driving:
		var local:Vector2=(p-point(parking)).rotated(float(parking.yaw)).abs()
		if local.x<car_width*.5+WALK_RADIUS and local.y<car_length*.5+WALK_RADIUS:return false
	return true

func ground_height() -> float:
	return 0. if driving else stair_height

func surface_at(p:Vector2,previous:float) -> float:
	var block:=batches.get(Vector2i((p/BLOCK).floor())) as Block
	if block:
		for id in block.apartments_by_id:
			var stair:Block.Apartment=block.apartments_by_id[id]
			var q:=stair.local(p)
			if absf(q.x)<=stair.HALF and q.y>=0. and q.y<=stair.END:return stair.height_at(p,previous)
	return 0.

func walk_axis(step:Vector2) -> void:
	if not step:return
	var p:=position_2d+step
	if not walkable(p):return
	var height:=surface_at(p,stair_height)
	if absf(height-stair_height)>.24:return
	position_2d=p
	stair_height=height

func walk(input:Vector2,dt:float) -> void:
	var step:=input.rotated(-yaw)*dt*walk_scale*(5.8 if Bindings.held(KEY_SHIFT) else 3.55)
	walk_axis(Vector2(step.x,0.))
	walk_axis(Vector2(0.,step.y))

func turn_view(turn:Vector2) -> void:
	if driving:
		orbit=clampf(orbit-turn.x*.003,-1.63,1.63)
		orbit_delay=1.24
		pitch=clampf(pitch-turn.y*.0025,-1.27,.66)
	else:
		yaw=wrapf(yaw-turn.x*Walking.LOOK,-PI,PI)
		pitch=clampf(pitch-turn.y*Walking.LOOK,-1.42,1.23)

func photo_input(turn:Vector2,movement:Vector2,dt:float) -> void:
	if not frozen or not focused or not is_visible_in_tree() or pending_exit or arrival or choosing:return
	if turn:turn_view(turn)
	# Passengers already follow the driver. A parked driver may look but
	# typing and walking keys on the phone must never operate the vehicle.
	if ride and ride.rider:return
	if not driving:
		stream()
		var remaining:=dt
		while movement and remaining>0.:
			var step:=minf(remaining,1./90.)
			walk(movement,step)
			remaining-=step
	if turn or (not driving and movement):update_camera(dt)

func legal_pose(p:Vector2,angle:float) -> bool:
	# Reconnecting during an inspection must keep the driver in the bay
	# even when their last legal parking space was on a different block.
	if dealer and dealer.lot() and dealer.lot().in_bay(p,angle):
		return contacts.contact(self,p,angle,true).is_empty()
	# Parking and reconnect use the same ground and solid body checks.
	# A plot, forecourt or verge is valid without a road or a marked bay.
	var dir:=forward(angle)
	if not Rect2(Vector2.ZERO,extent).has_point(p):return false
	if roads:
		for i:float in [-.5,-.25,0.,.25,.5]:
			for j:float in [-.5,0.,.5]:
				if roads.water(p+dir*car_length*i+dir.orthogonal()*car_width*j):return false
	return batches.is_empty() or contacts.contact(self,p,angle,true).is_empty()

func record_distance(meters:float) -> void:
	if energy.consume(meters):mileage.emit(energy)

func drive(input:Vector2,dt:float) -> void:
	if recovering:return
	var controls:=focused and not frozen and not wait_for_neutral
	if not controls:input=Vector2.ZERO
	if doors_open():
		speed=0.
		handling.grip()
		var cabin=cockpit.cabin_view
		if not arrival and cabin.open[0] and cabin.swing[0]>.5 and (input.x<-.5 or input.rotated(-orbit).x<-.55):
			step_out()
		return
	if dealer and dealer.seated and not dealer.testing:return
	var brake:=controls and not bicycle and not automatic and (Input.is_action_pressed("handbrake") if InputMap.has_action("handbrake") else Bindings.held(KEY_SPACE))
	var empty:=energy.empty()
	if in_garage:
		if input.y<-.2 and not empty and not brake and not arrival:leave_garage()
		return
	var boost:=controls and Bindings.held(KEY_SHIFT) and input.y<0.
	var top:float=(11.8 if boost else 7.2) if bicycle else (max_mph if boost else 50)*.44704
	if brake:
		speed=move_toward(speed,0.,(10.8+absf(speed)*.08)*dt)
	elif empty:
		# An empty tank removes torque in both directions. Steering and
		# ordinary braking still work during the coast to a safe stop.
		speed=move_toward(speed,0.,dt*(14. if speed*input.y>0. else 1.5+absf(speed)*.13))
	elif absf(input.y)>.01:
		var accel:=14. if speed*input.y>0. else 6.6 if input.y<0. else 4.
		speed=move_toward(speed,-input.y*top*(1. if input.y<0 else .28),accel*dt)
	else:speed=move_toward(speed,0.,dt*(1.5+absf(speed)*.13))
	# Bicycle steering reverses when backing up. Ease into each turn.
	steering=move_toward(steering,input.x,dt*6.4)
	var turn:=yaw-steering*clampf(speed/2.,-1.8,1.8)*dt if bicycle else yaw+handling.turn(speed,steering,brake,dt)
	var next:=position_2d+forward(turn+(0. if bicycle else handling.slip))*speed*dt
	if is_zero_approx(speed):return
	# The physics loop advances at most 0.4 metres per step even at 80 mph.
	var hit:=contacts.contact(self,next,turn)
	if hit.is_empty():
		record_distance(position_2d.distance_to(next))
		position_2d=next
		yaw=turn
	else:
		contacts.stop(self,hit)
		handling.grip()
	car.position=Vector3(position_2d.x,0.,position_2d.y)
	car.rotation.y=yaw
	if hit.is_empty():check_water(contacts.previous)

# Sample only accepted physics steps. Measure displacement from the last
# shoreline, so rocking back and forth or dipping twice cannot add up.
func check_water(previous:Vector2) -> void:
	if not driving or bicycle or not vehicle_id or (dealer and dealer.seated) or (ride and ride.rider) or recovering:return
	if not roads.water(position_2d):
		if water_entry.is_finite() and hud.toast==WATER_WARNING:hud.timer=0.
		water_entry=Vector2.INF
		water_bank=Vector2.INF
		return
	if not water_entry.is_finite():
		water_bank=previous if not roads.water(previous) else Vector2.INF
		bank_yaw=yaw
		# Resolve just the first wet step to avoid a speed-dependent grace
		# distance. The deck of a bridge counts as dry ground.
		water_entry=position_2d
		for i in 8:
			var mid:=(previous+water_entry)*.5
			if roads.water(mid):water_entry=mid
			else:previous=mid
		hud.tell(WATER_WARNING)
	if position_2d.distance_squared_to(water_entry)<car_length*car_length:return
	recovering=true
	manual()
	speed=0.
	steering=0.
	contacts.recoil=0.
	if ride and ride.token:ride.stop()
	if hud.menu_open:hud.release_menu()
	hud.tell("Engine stalled   ·   Calling for a tow…")
	hud.refresh(0.)
	garage_request.emit({"action":"flood","sku":vehicle_id,"regionId":region,"x":position_2d.x,"z":position_2d.y,
		"entryX":water_entry.x,"entryZ":water_entry.y})

# An authoritative rejection means no tow was committed. Undo only the
# submerged stretch if the last dry driving pose is still unobstructed.
func return_to_bank() -> bool:
	if not recovering or not driving or not car or not water_bank.is_finite():return false
	if position_2d.distance_to(water_bank)>car_length+1.5 or roads.water(water_bank):return false
	if not contacts.contact(self,water_bank,bank_yaw,true).is_empty():return false
	position_2d=water_bank
	yaw=bank_yaw
	car.position=Vector3(position_2d.x,0.,position_2d.y)
	car.rotation.y=yaw
	handling.reset()
	recovering=false
	wait_for_neutral=true
	water_entry=Vector2.INF
	water_bank=Vector2.INF
	hud.tell("Back at the bank   ·   No flood damage added")
	hud.timer=6.
	hud.refresh(0.)
	update_camera()
	return true

func complete_tow(slot:Dictionary,message:String) -> void:
	recovering=false
	water_entry=Vector2.INF
	water_bank=Vector2.INF
	parking_before={}
	parking=garage_position(slot)
	park_model(parking)
	position_2d=point(parking)
	driving=false
	in_garage=false
	orbit=0.
	orbit_delay=0.
	pitch=-.21
	destination={}
	free_roam=true
	garage={}
	pending_exit={"point":position_2d,"angle":parking.yaw,"width":car_width,"length":car_length,
		"garage":parking.kind=="garage","tow":message}
	if not map_blocks.has(Vector2i((position_2d/BLOCK).floor())):last_chunk=Vector2i(-1,-1)
	stream()
	if not finish_exit():
		if blend:blend.kill()
		veil.modulate.a=.75
		veil.show()
		hud.tell("Returning to the street…")
		hud.refresh(0.)

func doors_open() -> bool:
	return driving and not bicycle and cockpit.cabin_view.door_open()

func safe_departure() -> bool:
	if not doors_open():return true
	hud.tell("Close the doors first")
	return false

func update_camera(dt:=0.) -> void:
	if exit_motion:return
	if car:
		cockpit.visible=driving
		exterior_model.visible=not driving or bicycle
		if bicycle:exterior_model.riding(driving)
	if driving_lens!=driving:
		driving_lens=driving
		if driving:
			lens.fov=76.
			lens.near=.062
		else:Walking.standing_lens(lens)
	if driving:
		cockpit.update(self,dt)
		contacts.jolt(lens,dt)
	else:
		lens.position=Vector3(position_2d.x,(1.19 if seated else Walking.EYE)+ground_height(),position_2d.y)
		lens.rotation=Vector3(pitch,yaw,0.)
	if lamps:lamps.update(self,driving and cockpit.cabin_view.lights,driving and cockpit.cabin_view.high_beams)

func step_out() -> void:
	if arrival or not driving or automatic:return
	if dealer and dealer.seated:
		dealer.finish()
		return
	if absf(speed)>.05:
		hud.tell("Stop before getting out")
		return
	if in_garage:
		disembark()
		return
	# A door click and the last steering step can arrive in the same frame.
	# Save only on exit, and keep the car exactly as the driver left it.
	garage=parking_space(position_2d)
	# A covered garage has a separate walking exit at its front. The
	# driver's side may be against a wall even in the centre of the bay.
	if garage.get("kind")=="garage" and Parking.aligned(garage,position_2d,yaw):
		parking_before=parking
		parking=garage
		disembark()
		park_model(parking)
		parked.emit(garage_position(parking,true))
		return
	if garage.get("taken") and Parking.aligned(garage,position_2d,yaw):
		hud.tell("Space taken   ·   Leave room for the other vehicle")
		return
	if not legal_pose(position_2d,yaw):
		hud.tell("Leave the vehicle on clear, dry ground")
		return
	var slot:={"x":position_2d.x,"z":position_2d.y,"kind":"street","yaw":yaw,"stopped":true}
	if garage.get("kind")=="lot" and Parking.aligned(garage,position_2d,yaw):
		slot.merge({"placeId":garage.placeId,"bay":garage.bay,"kind":"lot"},true)
	var side:=forward(yaw).orthogonal()
	if not batches.is_empty() and not walkable(position_2d+side*(car_width*.5+.65)):
		hud.tell("Leave room to open the driver’s door")
		return
	parking_before=parking
	parking=slot
	disembark()
	park_model(parking)
	parked.emit(garage_position(slot,true))

func bench_at(p:Vector2,aim:=false) -> Vector3:
	var block:=batches.get(Vector2i((p/BLOCK).floor())) as Block
	if not block:return Vector3.ZERO
	var best:=INF
	var found:=Vector3.ZERO
	for seat in block.seats:
		var offset:=Vector2(seat.x,seat.y)-p
		if not aim:
			if offset.length_squared()<.001:return seat
			continue
		if offset.length_squared()>2.25*2.25 or offset.x*seat.z>-.3:continue
		var face:=forward(yaw)
		var miss:=absf(offset.cross(face))
		if offset.dot(face)<.3 or miss>.57 or miss>=best:continue
		# Only reach a seat from its open side, never through a wall.
		var landing:=Vector2(seat.x+seat.z*.76,seat.y)
		if not walkable(landing) or not walkable(p.lerp(landing,.5)):continue
		best=miss
		found=seat
	return found

func stand_up() -> void:
	position_2d=stand_at
	seated=Vector3.ZERO
	nearest()
	update_camera()

func interact(pointer:=false) -> void:
	if automatic or boarding_deadline or exit_motion:return
	if seated:
		stand_up()
		return
	if not driving and (refuel.busy_hands() or refuel.site):
		nearest()
		if refuel.interact(self,pointer):return
	if fuel_station or clinic_reception:
		nearest()
		if fuel_station and not driving:
			fuel_requested.emit(fuel_station)
			return
		if clinic_reception:
			clinic_requested.emit(clinic_reception)
			return
	if driving and dealer and dealer.open_service():return
	# A mouse turn and click can arrive in one input frame.
	if not driving:
		if ride and ride.ask_at_reticle():return
		nearest()
	if driving and not bicycle:
		var cabin=cockpit.cabin_view
		if absf(speed)>.05:
			hud.tell("Stop before opening a door")
		elif cabin.open[0]:hud.tell("Walk left to step out")
		else:
			cabin.focus="door0"
			cabin.operate(self)
			if ride and ride.peer:ride.control("door0",1)
		return
	if locked_unit:
		hud.tell(locked_unit)
		return
	if shopping_homes and not driving and realty.target:
		directory_requested.emit("sign")
		return
	if dealer and dealer.interact():return
	if bench_target:
		stand_at=position_2d
		seated=bench_target
		position_2d=Vector2(seated.x,seated.y)
		yaw=-Vector2.UP.angle_to(Vector2(seated.z,0.))
		pitch=-.09
		update_camera()
		return
	if not driving and angling and angling.prompt():
		angling.open_box()
		return
	if reading_distance and not driving:
		directory_requested.emit("paper")
		return
	if driving:
		step_out()
	elif nearby:
		if nearby.kind=="restaurant" and is_instance_valid(dining) and not dining.can_interact(nearby):
			hud.tell(dining.prompt(nearby))
			return
		send_enter(nearby,nearby_door)
	elif can_board():
		if driver or building_cabin:
			boarding_deadline=Time.get_ticks_msec()+5000
			fade_cabin(.84)
		else:take_seat()

func take_seat() -> void:
	boarding_deadline=0
	board(true)
	# Motor Row onboarding still needs an address before the first drive.
	if dealer and dealer.first_visit:
		boarded.emit()
		return
	if not destination:free_roam=true
	if not in_garage and has_navigation():hud.tell(Bindings.hint("M   Maps"))

func cancel_boarding() -> void:
	if not boarding_deadline:return
	boarding_deadline=0
	fade_cabin(0.)

func can_board() -> bool:
	if not car or driving or seated or stair_height>.15 or refuel.busy_hands():return false
	if parking.has("towAt") and not tow_seconds():return false
	return position_2d.distance_to(boarding_point())<=(1.94 if parking.kind=="garage" else 3.25)

func boarding_point() -> Vector2:
	var slot:=point(parking)
	if parking.kind=="garage":return slot+forward(float(parking.yaw))*4.61
	return slot

func parked_address() -> String:
	if parking.kind in ["garage","lot"]:return parking.placeId
	var closest:=9.
	var address:=""
	var curb:=point(parking)
	for place in places:
		if not place.get("accessible",false):continue
		var d:=curb.distance_to(door(place))
		if d<closest:
			closest=d
			address=place.id
	return address

func fade_cabin(target:float) -> void:
	if blend:blend.kill()
	if not veil.visible:veil.modulate.a=0.
	veil.show()
	blend=create_tween()
	blend.tween_property(veil,"modulate:a",target,.21)
	if target==0.:blend.tween_callback(veil.hide)

func camera_cut() -> void:
	veil.show()
	veil.modulate.a=.84
	fade_cabin(0.)

func board(_at_rest:=false) -> void:
	stair_height=0.
	water_entry=Vector2.INF
	water_bank=Vector2.INF
	handling.reset()
	prepare_driver(true)
	camera_cut()
	position_2d=point(parking)
	yaw=parking.yaw
	orbit=0.
	pitch=-.36 if bicycle else cockpit.ROAD_PITCH
	cockpit.previous_yaw=yaw
	speed=0.
	steering=0.
	driving=true
	in_garage=parking.kind in ["garage","lot"]
	nearest()
	hud.refresh(1.)
	update_camera()
	if in_garage:hud.tell("Accelerate to pull out of the bay" if parking.kind=="lot" else "Accelerate to pull out of the garage")
	energy.alert()

func leave_garage() -> void:
	if in_garage:
		in_garage=false
		# Clear the bay before turning, including when backing out.
		if parking.kind=="lot":
			var road:=Parking.entrance(parking)
			var outward:=(road-point(parking)).normalized()
			var mouth:=road-outward*2.35
			var angle:=0. if destination.is_empty() or destination.z<position_2d.y else PI
			if outward.y:angle=-PI*.5 if destination.is_empty() or destination.x>=position_2d.x else PI*.5
			animate_slot({"kind":"street","x":mouth.x,"z":mouth.y,"yaw":angle},false)
			return
		var street:=position_2d+forward(yaw)*(garage_to_road(position_2d,yaw)-2.35)
		var heading:=-PI*.5 if destination.is_empty() or destination.x>=position_2d.x else PI*.5
		animate_slot({"kind":"street","x":street.x,"z":street.y,"yaw":heading},false)

func built_in_tablet() -> bool:
	return car!=null and not bicycle and preload("res://scripts/car_design.gd").built_in_tablet(vehicle_recipe,catalog_price)

func can_auto() -> bool:
	if (ride and ride.rider) or (dealer and dealer.seated):return false
	# The pedestrian route never starts a motor or boards a parked vehicle.
	return not car or built_in_tablet()

func start_auto(initial:=false) -> void:
	if refuel.busy_hands():
		hud.tell("Return the handle first")
		return
	if dealer and dealer.seated:return
	if not can_auto():
		hud.tell("Auto drive requires a car with a built-in tablet")
		return
	if car and energy.empty():
		hud.tell(energy.recovery_hint())
		return
	if not safe_departure():return
	if destination.is_empty() or (arrival and not driving):return
	if not initial and car and not driving and not can_board():
		hud.tell("Walk back to your vehicle first")
		return
	handling.grip()
	automatic=true
	if not driving and car:board()
	if in_garage:leave_garage()
	if not arrival:plan_route()

func plan_route() -> void:
	route=Route.new()
	route.plan(self)
	if driving and speed<.1 and route.length>.1:
		yaw=route.heading
		car.rotation.y=yaw
	if not driving:pitch=-.08
	orbit=0.

func manual() -> void:
	automatic=false
	route=null

func finish_route() -> void:
	var slot:=route.slot
	manual()
	if slot.get("kind")=="pump":
		speed=0.
		steering=0.
		animate_slot(slot,true)
	elif slot:park(slot,true)
	else:arrive()

func arrive() -> void:
	if not destination:return
	if destination.get("kind")=="parking":
		set_destination({})
		free_roam=true
		hud.tell("Arrived   ·   Public parking")
		return
	if destination.get("kind") in ["fuel","clinic"]:
		var clinic:bool=destination.kind=="clinic"
		var shop:=door(destination)
		set_destination({})
		free_roam=true
		if not driving:
			yaw=-Vector2.UP.angle_to(shop+Vector2.DOWN-position_2d)
			pitch=-.1
		nearest()
		update_camera()
		hud.timer=0.
		if clinic:
			if not clinic_reception:hud.tell("Clinic   ·   Walk around to the front entrance for reception")
		elif not fuel_station:hud.tell("Relay market   ·   Walk to the counter for snacks")
		hud.refresh(1.)
		return
	if auto_phone:
		# Parking can finish behind the phone. Leave the player in the
		# street until they put it away before opening a venue or menu.
		phone_stop=destination
		return
	if destination.get("kind")=="fishing":
		var shop:=int(destination.pier)==0
		yaw=-Vector2.UP.angle_to(point(destination)-position_2d)
		pitch=-.1
		set_destination({})
		free_roam=true
		nearest()
		update_camera()
		hud.tell(Bindings.hint("Walk up to the shop counter and press E") if shop else Bindings.hint("Walk to the water and press E to fish"))
		return
	if destination.get("kind")=="pin":
		set_destination({})
		hud.tell("Reached your pin")
		return
	if destination.get("kind")=="home":
		arrive_outside(destination)
		return
	if destination.get("kind")=="restaurant" and is_instance_valid(dining):
		var entrance:=door(destination)-Vector2(0.,destination.facing*1.49)
		set_destination({})
		free_roam=true
		if not driving:
			yaw=-Vector2.UP.angle_to(entrance-position_2d)
			pitch=-.1
		nearest()
		update_camera()
		hud.tell("Arrived   ·   Walk through the front door")
		return
	send_enter(destination)

# Parking and a visit are separate decisions. Keep the real dismount
# position and point toward the house. Only an interaction at an accessible
# door may start a visit or consume a one-time invitation.
func arrive_outside(home:Dictionary) -> void:
	set_destination({})
	free_roam=true
	var entrance:=point(home)+Vector2(Block.door_offset(home),Block.Facade.front_z(home)*float(home.facing))
	yaw=-Vector2.UP.angle_to(entrance-position_2d)
	pitch=-.1
	nearest()
	update_camera()
	hud.tell(Bindings.hint("Arrived   ·   B to build on your land" if home.get("canBuild",false) else "Arrived   ·   Walk to the door"))

func park(slot:Dictionary,complete:=false) -> void:
	if dealer and dealer.seated:return
	if slot.get("taken"):
		hud.tell("Space taken   ·   Try another bay")
		return
	if doors_open() and (slot.kind=="garage" or position_2d.distance_to(point(slot))>.45):
		hud.tell("Close the doors before parking")
		return
	parking_before=parking
	speed=0.
	animate_slot(slot,true,complete)

func park_result(ok:bool) -> void:
	if not ok and parking_before:
		enter_after_exit=false
		parking=parking_before
		if not driving:park_model(parking)
	parking_before={}

func animate_slot(slot:Dictionary,arriving:bool,complete:=false) -> void:
	var from:=position_2d
	var start_yaw:=yaw
	var end_yaw:=float(slot.yaw)
	var pump:bool=slot.kind=="pump"
	var garage_move:bool=slot.kind in ["garage","lot","pump"] or not arriving
	# Keep the turn at the street end of a long driveway. The full length
	# of the vehicle must be straight before it reaches the door posts.
	var distance:=from.distance_to(point(slot)) if slot.kind=="garage" or (not arriving and parking.get("kind")=="garage") else 0.
	var turn_fraction:=minf(.35,3.6/maxf(.01,distance)) if garage_move else 1.
	arrival=create_tween()
	arrival.tween_method(func(t:float):
		var turn:=t
		if garage_move:turn=smoothstep(.0,turn_fraction,t) if arriving else smoothstep(1.-turn_fraction,1.,t)
		car.rotation.y=lerp_angle(start_yaw,end_yaw,turn)
		var p:=from.lerp(point(slot),t)
		car.position=Vector3(p.x,0.,p.y)
	,0.,1.,maxf(1.05,distance/9.) if garage_move else .33).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if arriving and not pump and not bicycle and driving:
		arrival.tween_callback(func():
			if not cockpit.cabin_view.open[0]:
				cockpit.cabin_view.audio.door(true)
				cockpit.cabin_view.open[0]=true
		)
		arrival.tween_interval(.39)
	arrival.tween_callback(func():
		arrival=null
		if pump:
			position_2d=point(slot)
			yaw=end_yaw
			record_distance(from.distance_to(position_2d))
			arrive()
		elif arriving:
			parking=slot
			disembark(complete)
			parked.emit(garage_position(slot,true))
			if complete and not exit_motion:arrive()
		else:
			position_2d=point(slot)
			yaw=end_yaw
			if automatic:plan_route()
			camera_cut()
			update_camera()
	)

func safe_exit(p:Vector2,angle:float,width:float,length:float,right:bool,bay:bool) -> Vector2:
	var ahead:=forward(angle)
	var side:=ahead.orthogonal()*(-1. if right else 1.)
	var gap:=width*.5+.65
	# The solid garage facade hides the parked car. Walk out through its
	# apron, not through a door into the house or neighbouring wall.
	if bay:
		for lateral in [0.,.75,-.75,1.45,-1.45]:
			var apron:Vector2=p+ahead*4.61+side*lateral
			if walkable(apron):return apron
	for direction in [1.,-1.]:
		for offset in [0.,.6,-.6,1.2,-1.2]:
			var step:Vector2=p+side*gap*direction+ahead*offset
			if walkable(step):return step
	# Either door may be blocked. Only consider points outside the full
	# footprint of the shared car as well as the rider's own parked car.
	for ring in range(2,13):
		for i in 16:
			var offset:Vector2=Vector2.UP.rotated(TAU*i/16.)*ring
			var local:Vector2=offset.rotated(angle).abs()
			if local.x<width*.5+WALK_RADIUS and local.y<length*.5+WALK_RADIUS:continue
			if walkable(p+offset):return p+offset
	return Vector2.INF

func exit_point() -> Vector2:
	if batches.is_empty():return boarding_point() if parking.kind=="garage" else point(parking)+forward(parking.yaw).orthogonal()*(car_width*.5+.65)
	var result:=safe_exit(point(parking),parking.yaw,car_width,car_length,false,parking.kind=="garage")
	return result if result.is_finite() else position_2d

func finish_exit(motion:CarExit=null) -> bool:
	var tow:String=pending_exit.get("tow","")
	if tow and not batches.has(last_block):return false
	var pos:=safe_exit(pending_exit.point,pending_exit.angle,pending_exit.width,pending_exit.length,not tow,pending_exit.garage)
	if not pos.is_finite():return false
	position_2d=pos
	if tow:
		yaw=-Vector2.UP.angle_to(point(parking)-position_2d)
		hud.tell(tow)
		hud.timer=7.
	pending_exit={}
	if motion:play_exit(motion)
	else:
		camera_cut()
		update_camera()
	nearest()
	hud.refresh(1.)
	capture()
	return true

func play_exit(motion:CarExit,complete:=false) -> void:
	exit_motion=motion
	enter_after_exit=complete
	arrival=create_tween()
	arrival.tween_method(motion.sample,0.,1.,motion.prepare(self))
	arrival.tween_callback(func():
		exit_motion.close()
		exit_motion=null
		arrival=null
		nearest()
		update_camera()
		hud.refresh(1.)
		if enter_after_exit:
			enter_after_exit=false
			arrive()
	)

func disembark(complete:=false) -> void:
	if exit_motion:return
	handling.reset()
	if ride and ride.token:ride.stop()
	var motion:=CarExit.new(self) if driving and not bicycle else null
	in_garage=false
	driving=false
	var p:=point(parking)
	position_2d=exit_point()
	yaw=-Vector2.UP.angle_to(p-position_2d)
	orbit=0.
	pitch=-.21
	if motion:
		# Turn toward a destination the same way arrive() would, so the
		# final step and the next walk share the same heading.
		if complete and destination.get("kind") in ["home","fishing"]:
			var target:=point(destination)
			if destination.kind=="home":target+=Vector2(Block.door_offset(destination),Block.Facade.front_z(destination)*float(destination.facing))
			yaw=-Vector2.UP.angle_to(target-position_2d)
			pitch=-.1
		play_exit(motion,complete)
	else:
		camera_cut()
		update_camera()

func house_entrances(place:Dictionary,departing:=false) -> Dictionary:
	if not departing and inside_id and inside_id==place.id:return {}
	var block:=batches.get(Preparation.cell(place)) as Block
	return block.house_doors.get(place.id,{}) if block else {}

func leave_house(place:Dictionary,key:Vector2i,heading:float,tilt:float) -> void:
	stair_height=float(place.get("apartmentFloor",0))*Block.Facade.STOREY
	yaw=wrapf(heading+(PI if place.facing<0 else 0.),-PI,PI)
	pitch=tilt
	var entrances:=house_entrances(place,true)
	if not entrances.has(key):return
	var frame:Transform2D=entrances[key]
	# Stay on the selected side even when a car or garden piece is close.
	for gap in [.46,.36,.62,.82]:
		var step:Vector2=frame.origin+frame.y*gap
		if walkable(step):
			position_2d=step
			return

func door_reach(frame:Transform2D) -> float:
	var offset:=position_2d-frame.origin
	if offset.length_squared()>2.65*2.65:return INF
	var depth:=offset.dot(frame.y)
	var aim:=forward(yaw)
	var facing:=-aim.dot(frame.y)
	if depth<.25 or facing<=.35 or pitch<-.99 or pitch>.8:return INF
	var miss:=absf((offset+aim*(depth/facing)).cross(frame.y))
	if miss>.45*frame.x.length():return INF
	# Check only the short final approach. A solid garage, fence or parked
	# car must not let the reticle reach a door on the far side.
	# Inset wall solids extend .065 m either side of their surveyed centre.
	var landing:=frame.origin+frame.y*(WALK_RADIUS+.075)
	var samples:=ceili(position_2d.distance_to(landing)/.35)
	for i in range(1,samples+1):
		if not walkable(position_2d.lerp(landing,float(i)/samples)):return INF
	return miss+depth*.1

# Only the current streamed block can contain the stopped car. A venue's
# second lot may be across a chunk boundary from its entrance.
func parking_space(p:Vector2) -> Dictionary:
	var result:={}
	var best:=INF
	for place in map_blocks.get(Vector2i((p/BLOCK).floor()),[]):
		if place.kind=="home" and place.mine:
			var home_bay:=garage_slot(place)
			if home_bay.kind!="garage":continue
			var offset:=p-point(home_bay)
			if Block.Facade.custom(place) and absf(offset.y)>1.75:continue
			if absf(offset.x)<1.85 and offset.y*place.facing>=-1.75:return home_bay
		if place.kind not in ["restaurant","fishing","fuel","clinic","parking"]:continue
		var bay:=Parking.nearby(place,p)
		if bay:
			var distance:=p.distance_squared_to(point(bay))
			if distance<best:
				best=distance
				result=bay
	return result

func nearest() -> void:
	nearby={}
	build_site={}
	locked_unit=""
	fuel_station={}
	clinic_reception={}
	nearby_door=Vector2i(-1,-1)
	bench_target=Vector3.ZERO if driving or seated or pitch>.35 else bench_at(position_2d,true)
	garage={}
	reading_distance=false
	if not driving and is_instance_valid(dining) and dining.inside():
		nearby=dining.current_place()
		bench_target=Vector3.ZERO
		return
	if doorstep and not driving:
		var offset:=Vector2(doorstep.position.x,doorstep.position.z)-position_2d
		doorstep.visible=offset.length_squared()<900.
		# At the curb the paper and driver door can both be within reach.
		# Match the interaction to the spot on the pavement under the reticle.
		if stair_height<.15 and offset.length_squared()<4.8 and pitch<-.4:
			var aim:=forward(yaw)*((1.65-doorstep.position.y)/tan(-pitch))
			reading_distance=aim.distance_squared_to(offset)<.36
	elif doorstep:doorstep.visible=false
	if shopping_homes:
		if stair_height>.15:realty.target={}
		else:realty.aim(self)
	if dealer and dealer.seated:return
	var best:=2.05
	var forecourt:Dictionary={}
	# Unoccupied apartment buildings have no entry in the private address
	# directory. Check just the staircase underfoot for a locked unit.
	if not driving:
		var block:=batches.get(Vector2i((position_2d/BLOCK).floor())) as Block
		if block:
			for id in block.apartments_by_id:
				var stair:Block.Apartment=block.apartments_by_id[id]
				if not stair.stock or stair.origin.distance_squared_to(position_2d)>7.:continue
				var landing:=roundi(stair_height/Block.Facade.STOREY)
				if absf(stair_height-landing*Block.Facade.STOREY)>.08:continue
				var frame:=Transform2D(Vector2.RIGHT*stair.facing,Vector2.DOWN*stair.facing,stair.origin)
				if door_reach(frame)<best:
					locked_unit="Unit %d01   ·   Locked"%(landing+1)
					return
	if driving and not in_garage and not automatic:garage=parking_space(position_2d)
	for place in (places if not tour_place else places+[tour_place]):
		if dealer and dealer.first_visit and (place.id!=dealer.shop.id or not dealer.offers):continue
		if place.kind=="clinic":
			if not driving and not automatic and not seated and not (ride and ride.rider) and Block.Clinic.at_reception(position_2d-point(place)) and walkable(position_2d):
				clinic_reception=place
			continue
		if place.kind=="fuel":
			if driving:
				if not bicycle and not arrival and not automatic and not (ride and ride.rider) and absf(speed)<=.05 and position_2d.distance_squared_to(point(place))<=49.:
					fuel_station=place
			elif position_2d.distance_squared_to(point(place))<15.*15.:
				forecourt=place
			if not driving and position_2d.distance_squared_to(door(place))<1.95*1.95 and position_2d.y<place.z+13.5:
				fuel_station=place
			continue
		if place.kind in ["fishing","parking"]:continue
		var ask:bool=job_search and place.kind=="restaurant" and not place.mine and not place.roleId
		if not driving and place.has("apartmentStories") and position_2d.distance_squared_to(point(place))<144.:
			var unit:=int(place.get("apartmentFloor",0))
			var landing:=roundi(stair_height/Block.Facade.STOREY)
			if landing!=unit or not place.get("accessible",false):
				var doors:=house_entrances(place)
				for key in doors:
					if key.x==2 and door_reach(doors[key])<2.05:
						locked_unit="Unit %d01   ·   Locked"%(landing+1)
						if place.get("accessible",false):locked_unit+="   ·   Your stop is %d01"%(unit+1)
						break
				continue
		if driving or not (ask or place.get("accessible",false) or (place.kind=="restaurant" and is_instance_valid(dining))):continue
		if place.kind=="home" and place.has("residential"):
			if place.get("mine",false) and place.get("canBuild",false) and not place.has("apartmentStories") and Block.Facade.on_deed(place,position_2d):
				build_site=place
			if absf(stair_height-Block.Facade.STOREY*float(place.get("apartmentFloor",0)))>.08:continue
			var radius:=36. if Block.Facade.custom(place) else 16.
			if position_2d.distance_squared_to(point(place))>radius*radius:continue
			var entrances:=house_entrances(place)
			for key:Vector2i in entrances:
				var score:=door_reach(entrances[key])
				if score<best:
					best=score
					nearby=place
					nearby_door=key
			# An address is not a door. Wait for its physical openings even
			# if GPS updated before the block, and leave open land walkable.
			continue
		if place.kind=="restaurant" and position_2d.distance_squared_to(point(place))>40.*40.:continue
		var handle:=door(place)
		var gap:=position_2d.distance_to(handle)
		var face:=Vector2(handle.x,place.z)-position_2d
		if gap<best and (not can_board() or face.dot(forward(yaw))>0.):
			nearby=place.merged({"seeking":true}) if ask else place
			nearby_door=Vector2i(-1,-1)
			best=gap
	# The door on this landing takes precedence over locked neighbours
	# with precisely the same street coordinates above or below it.
	if nearby.has("apartmentFloor"):locked_unit=""
	refuel.refresh(self,forecourt)

func walk_through_door(input:Vector2) -> bool:
	# Only pushing through the actual opening counts. Walking alongside a
	# wall, looking down at the newspaper, or stopping at the curb never does.
	if not input:
		door_blocked=false
		return false
	if driving or frozen or door_blocked or reading_distance or not nearby.get("accessible",false):return false
	if nearby_door.x<0:return false
	var doors:=house_entrances(nearby)
	if not doors.has(nearby_door):return false
	var frame:Transform2D=doors[nearby_door]
	var offset:=position_2d-frame.origin
	# Reach for the handle on the last step, while there is still room to
	# walk up to a closed door. Require movement aimed through the opening.
	var depth:=offset.dot(frame.y)
	var step:=input.rotated(-yaw)
	var inward:=-step.dot(frame.y)
	if depth>1.15 or inward<.45:return false
	if absf(offset.cross(frame.y))>.42*frame.x.length():return false
	if absf((offset+step*(depth/inward)).cross(frame.y))>.45*frame.x.length():return false
	send_enter(nearby,nearby_door)
	return true

func send_enter(place:Dictionary,key:=Vector2i(-1,-1)) -> void:
	if dealer and dealer.seated:return
	entering_door=key
	frozen=true
	if key.x<0:release()
	enter.emit(place)

func dismiss_phone() -> void:
	auto_phone=false
	var reached:=not phone_stop.is_empty() and phone_stop==destination
	phone_stop={}
	if reached:arrive()

func phone_drive_active() -> bool:
	# Keep traffic, lights and coasting on the same clock as the car while
	# the phone owns the keyboard. An empty vehicle rolls to a stop.
	return auto_phone and (automatic or arrival!=null or (driving and energy.empty() and not is_zero_approx(speed)))

func has_navigation() -> bool:
	return has_phone or has_tablet or (driving and built_in_tablet())

func navigation_model() -> String:
	return (phone_model if phone_model else "slate") if has_phone else "harbor" if has_tablet else ""

func update_pumps(stopped:Array[Vector2]) -> void:
	if occupied_pumps==stopped:return
	occupied_pumps=stopped
	if destination.get("kind")!="fuel" or not driving or bicycle:return
	hud.cached_stop={}
	if automatic and route and not arrival:
		var next:=Parking.destination(destination,false,stopped)
		if next and next!=route.slot:plan_route()

func set_destination(place:Dictionary) -> void:
	destination=place
	if automatic and not arrival:
		if destination:plan_route()
		else:manual()

func resume_trip(message:String) -> void:
	frozen=false
	hud.close_map()
	capture()
	hud.tell(message)

func _process(delta:float) -> void:
	if not hud.view or recovering:return
	if dealer and is_visible_in_tree() and (not frozen or dealer.menu_open()):dealer.stream()
	if boarding_deadline:
		if frozen or not focused or not is_visible_in_tree() or not can_board():
			cancel_boarding()
		elif Time.get_ticks_msec()>=boarding_deadline:
			cancel_boarding()
			hud.tell("Couldn’t get in. Try again.")
		else:
			prepare_driver()
			if not driver and not building_cabin:prepare_during_transition()
			if not driver and not building_cabin:take_seat()
			return
	if not is_visible_in_tree():return
	if pending_exit:
		stream()
		finish_exit()
		return
	var riding:bool=ride!=null and ride.rider
	if frozen and not riding and not phone_drive_active():return
	prepare_driver()
	stream()
	if angling and angling.visible:return
	if ride and ride.rider:
		ride.follow(delta)
		return
	if arrival:
		if exit_motion:prepare_during_transition()
		update_camera(delta)
		return
	if choosing or hud.map_open or (hud.menu_open and not automatic):
		if driving and not bicycle:cockpit.cabin_view.update(self,delta)
		return
	if not automatic and not frozen:
		if not focused and not driving:
			hud.refresh(delta)
			return
		if focused and editing_text():return
		if focused and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED and not preload("res://scripts/pointer_capture.gd").simulated(self):return
	var input:=Vector2.ZERO if automatic or frozen or not focused else Input.get_vector("move_left","move_right","move_up","move_down")
	if wait_for_neutral and focused:
		wait_for_neutral=not input.is_zero_approx() or Bindings.held(KEY_SPACE)
		input=Vector2.ZERO
	if seated:
		if input or automatic or not bench_at(position_2d):stand_up()
		else:
			update_camera(delta)
			hud.refresh(delta)
			return
	var remaining:=minf(.75 if automatic else .12,delta)
	while remaining>0.:
		var dt:=minf(remaining,1./90.)
		if automatic:
			var before:=position_2d
			var done:=route.advance(self,dt)
			if driving and before!=position_2d:
				record_distance(before.distance_to(position_2d))
				check_water(before)
			if recovering:return
			if driving and energy.empty():
				manual()
				break
			if done:
				finish_route()
				return
		elif driving:
			drive(input,dt)
			if recovering or not driving or arrival:return
		elif input:walk(input,dt)
		remaining-=dt
	if not automatic and destination.get("kind")=="pin" and position_2d.distance_to(point(destination))<4.5:
		arrive()
	if driving:
		orbit_delay-=delta
		if orbit_delay<0. and absf(speed)>.5:
			orbit=lerp_angle(orbit,0.,1.-exp(-delta*5.))
			if not bicycle and absf(speed)>2.5:pitch=lerpf(pitch,cockpit.ROAD_PITCH,1.-exp(-delta*4.))
	nearest()
	if not driving and walk_through_door(input):return
	update_camera(delta)
	hud.refresh(delta)

func editing_text() -> bool:
	var active:=get_viewport().gui_get_focus_owner()
	return active is TextEdit or active is LineEdit

func capture() -> void:
	if focused and not frozen and not choosing and not hud.map_open and not hud.menu_open and is_visible_in_tree() and not (angling and angling.visible):
		owns_cursor=preload("res://scripts/pointer_capture.gd").capture(self)

func release() -> void:
	refuel.release_trigger()
	# A hidden street gets reparented after the destination has taken input.
	# Never let a late _exit_tree undo the new room's mouse capture.
	if owns_cursor and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	owns_cursor=false

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		focused=false
		if driving and not automatic and not arrival and not (ride and ride.rider):
			# Clear input, not momentum. Continue the same bounded steps
			# with drag, contacts and water recovery until the car rests.
			steering=0.
			handling.handbrake=false
			wait_for_neutral=true
		cancel_boarding()
		release()
	if what==NOTIFICATION_APPLICATION_FOCUS_IN:
		focused=true
		if wait_for_neutral:
			wait_for_neutral=not Input.get_vector("move_left","move_right","move_up","move_down").is_zero_approx() or Bindings.held(KEY_SPACE)
		if is_instance_valid(hud) and hud.is_inside_tree() and not hud.map_open and not editing_text():capture()

func _exit_tree() -> void:
	discard_staging()
	refuel.reset()
	if preparation:
		# An interrupted rig may have newly attached surfaces whose
		# material overrides are still queued for the next renderer flush.
		# Unbind those meshes before releasing the partial outfit.
		if driver and is_instance_valid(cockpit) and is_instance_valid(cockpit.actor.rig):
			for mesh:MeshInstance3D in cockpit.actor.find_children("*","MeshInstance3D",true,false):
				mesh.mesh=null
		preparation.cancel()
		preparation=null
		if get_tree().process_frame.is_connected(advance_load):
			get_tree().process_frame.disconnect(advance_load)
			advance_load()
		driver=null
		# Interruptions can occur before setup_site or setup_vehicle has
		# transferred these initially detached nodes to the scene tree.
		for child in [lens,district,stage,hud,veil,activity,sound_drive]:
			if is_instance_valid(child) and not child.get_parent():child.free()
	release()

func _input(event:InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed and event.button_index==MOUSE_BUTTON_LEFT:refuel.release_trigger()
	if event is InputEventKey and event.alt_pressed:return
	if recovering and not event.is_action_pressed("ui_cancel"):return
	if boarding_deadline:
		if event.is_action_pressed("ui_cancel"):cancel_boarding()
		if event is InputEventKey or event is InputEventMouseButton:get_viewport().set_input_as_handled()
		return
	if frozen and not (dealer and dealer.menu_open()):return
	if angling and angling.visible:return
	if hud.menu_open and is_visible_in_tree() and focused and not frozen and not choosing:
		if event is InputEventKey and event.pressed and not event.echo:
			match Bindings.code(event):
				KEY_ESCAPE,KEY_TAB:hud.toggle_menu()
				KEY_C:hud.open_character()
				KEY_I:hud.open_inventory()
				KEY_P:hud.open_phone()
				KEY_M:hud.show_map()
				_:return
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and not hud.bar.get_global_rect().has_point(event.position):
			hud.toggle_menu()
			get_viewport().set_input_as_handled()
		return
	if dealer and is_visible_in_tree() and focused and dealer.handle(event):
		get_viewport().set_input_as_handled()
		return
	if exit_motion or frozen or pending_exit or choosing or not focused or not is_visible_in_tree() or editing_text():return
	if event is InputEventMouseMotion and not hud.map_open:
		if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:return
		turn_view(event.relative)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if driving and not bicycle and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and cockpit.cabin_view.zoom_dashboard(self,1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and not hud.map_open and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED and not preload("res://scripts/pointer_capture.gd").simulated(self):capture()
		elif not arrival:
			if driving and not bicycle:cockpit.cabin_view.interact(self)
			else:interact(true)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_TAB and not hud.map_open:
			hud.toggle_menu()
			get_viewport().set_input_as_handled()
			return
		if ride and ride.rider:
			if event.keycode==KEY_F8:return
			if hud.map_open:
				if Bindings.code(event) in [KEY_ESCAPE,KEY_M]:hud.close_map()
				else:return
			elif Bindings.code(event)==KEY_M:hud.show_map()
			elif Bindings.code(event)==KEY_P:hud.open_phone()
			elif event.keycode==KEY_ESCAPE:
				frozen=true
				release()
				back.emit()
			elif Bindings.code(event)==KEY_E:hud.tell("Open the passenger door at a stop and walk out")
			get_viewport().set_input_as_handled()
			return
		if hud.map_open:
			if Bindings.code(event) in [KEY_ESCAPE,KEY_M]:hud.close_map()
			else:return
		else:
			match Bindings.code(event):
				KEY_B:
					if driving or automatic or arrival or seated or not build_site:return
					build_requested.emit(build_site)
				KEY_C:hud.open_character()
				KEY_I:hud.open_inventory()
				KEY_P:hud.open_phone()
				KEY_ESCAPE:
					frozen=true
					release()
					back.emit()
				KEY_V:
					if driving and not automatic and not arrival and absf(speed)<.25 and not (dealer and dealer.seated) and safe_departure():
						if has_navigation():boarded.emit()
						else:shop_homes_requested.emit()
				KEY_F:
					if automatic:manual()
					elif destination:start_auto()
				KEY_L:
					if driving and not bicycle:cockpit.cabin_view.cycle_lights(self)
				KEY_M:
					if not arrival:hud.show_map()
				KEY_N:
					if ride and ride.peer and not arrival and not automatic and absf(speed)<=.05:ride.stop("Ride ended")
				KEY_E:
					if not arrival:interact()
				_:return
	else:return
	if is_inside_tree():get_viewport().set_input_as_handled()

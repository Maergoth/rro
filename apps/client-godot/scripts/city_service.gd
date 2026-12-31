extends RefCounted
## The observer uses the same streaming actors as the smaller district. The
## server supplies a public floor only for the nearest live dining room.
const Threshold=preload("res://scripts/restaurant_threshold.gd")
const Venue=preload("res://scripts/city_venue.gd")
const Jobs=preload("res://scripts/frame_jobs.gd")
var city
var district
var observer:Threshold
var pending:=""
var next_walk:Dictionary={}
var next_data:Dictionary={}
var preparing:Threshold.Room
var next_plan:Dictionary={}
var next_lot:Node3D
var next_front:Node3D
var awaiting_stage:=false
var generation:=0
var refresh_id:=""
var sites:={}
var visit:Dictionary={}
var position_2d:Vector2:
	get:return city.player
var lens:Camera3D:
	get:return city.camera
var sky_conditions:Dictionary:
	get:return district.clock

func point(_place:Dictionary) -> Vector2:
	return district.service_door

func setup(control) -> void:
	city=control
	district=city.district
	observer=Threshold.new()
	district.add_child(observer)
	observer.set_process(false)
	observer.street=self
	district.observer=observer
	index_sites()
	bind_room()

func bind_room() -> void:
	observer.bounds=district.plan.restaurant_bounds
	observer.place=district.plan.restaurant
	observer.floor_plan=district.trip.room.layout
	observer.staged=district.dining
	observer.ready_room=true

# The city and the service floor use one world. Suspend the street journey
# while the shift owns the player, including while choosing a duty at the door.
var room_frame:=Transform3D.IDENTITY

func matches(region:String,id:String) -> bool:
	return city.region==region and id==district.trip.restaurantId and is_instance_valid(observer.staged)

func retain() -> void:
	generation+=1
	_cancel()
	city.game.retained_city=city
	city.leave_street()
	city.process_mode=Node.PROCESS_MODE_DISABLED
	city.hide()
	city.view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	# The player presence channel is closed. A frozen pedestrian or driver
	# must not stand outside as a second copy of someone now serving inside.
	for id:String in city.peers.others.keys():
		if not id.ends_with("/park"):city.peers.remove(id)

func accepts(state:Dictionary) -> bool:
	var house:Dictionary=state.get("restaurant",{})
	var plan:Dictionary=state.get("layout",{})
	if not plan or not matches(house.get("regionId",city.region),house.get("id","")):return false
	return observer.staged.layout_signature(plan,house)==observer.staged.map_hash

func _align(frame:Transform3D) -> void:
	# Shift cameras and tools work in restaurant coordinates. Move the
	# surrounding block as one unit, keeping lighting in survey coordinates.
	district.transform=frame.affine_inverse()
	for surface:ShaderMaterial in district.ground.lighting.surfaces:
		surface.set_shader_parameter("to_street",frame)

func take(state:Dictionary):
	var room:=observer.staged
	observer.handed_off=true
	observer._transfer_cast(true,state)
	room_frame=room.room.transform
	room.room.transform=Transform3D.IDENTITY
	_align(room_frame)
	# Both cameras see the shared world, including each other's ink quad.
	if city.vehicle_renderer:city.vehicle_renderer.hide()
	room.renderer.show()
	room.viewport_3d.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	room.process_mode=Node.PROCESS_MODE_INHERIT
	return room

func advance(dt:float,state:Dictionary) -> void:
	if not observer.handed_off or not state:return
	# The camera still sees this street through the windows. Use the shift
	# clock and crew for local street activity without a second subscription.
	var clock:Dictionary=state.get("shift",{}).get("service",{})
	if clock and clock!=district.clock:
		district.clock=clock
		district.daylight._sample(clock)
		district.ground.lighting.sync_sun()
	if state.has("dutySlots") and not is_same(state.dutySlots,observer.occupants.get("roster")):
		observer.occupants.roster=state.dutySlots
		observer.occupants.frame={"dutySlots":state.dutySlots.filter(func(slot):return slot.get("npc") is Dictionary)}
	# Only parked cars remain here. Complete pending imports, but don't
	# expire cars merely because the street reports have been suspended.
	city.peers.build_step()
	city.walkers.step(dt)
	city.traffic.tick(dt)

func return_room() -> void:
	if observer.handed_off:
		var room:=observer.staged
		if city.game.realtime.look_received.is_connected(room.set_look):
			city.game.realtime.look_received.disconnect(room.set_look)
		room.process_mode=Node.PROCESS_MODE_DISABLED
		room.viewport_3d.render_target_update_mode=SubViewport.UPDATE_DISABLED
		room.hide()
		if is_instance_valid(room.guest_view):room.guest_view.setting.queue_free()
		room.guest_view=null
		room.eye_level(true)
		room.renderer.hide()
		if city.vehicle_renderer:city.vehicle_renderer.show()
		observer._transfer_cast(false)
		room.update_snapshot({"layout":observer.floor_plan,"restaurant":district.trip.room.restaurant,
			"serverTime":0,"shift":{"service":district.clock,"lightLevel":room.light_level}},"",true)
		room.reparent(district,false)
		room.room.transform=room_frame
		_align(Transform3D.IDENTITY)
		room.viewport_3d.size=Vector2i(2,2)
		observer.handed_off=false
		if district.shop:room.lobby.hold=.6
		# Show the surveyed exit while waiting for the new street journey.
		# Its reply can still move the player clear of an occupied kerb.
		var access:Dictionary=district.trip.access
		var normal:Vector2=district.point(access.doorNormal)
		city.player=district.point(access.path[-1])
		district.gallery=city.vehicle_elevation(city.player)
		city.aim=atan2(normal.x,normal.y)
		city.tilt=-.08
		city.update_camera()
	visit={}
	city.destination={}
	city.busy=false
	city.process_mode=Node.PROCESS_MODE_INHERIT
	city.view.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	city.show()
	city.camera.current=true

func can_resume(data:Dictionary) -> bool:
	var trip:Dictionary=data.trip
	var saved:Dictionary=data.vehicle if data.get("vehicle") else {}
	return data.revision==city.revision and trip.restaurantId==district.trip.restaurantId \
		and trip.get("planRevision")==district.trip.get("planRevision") and trip.access==district.trip.access \
		and accepts(trip.room) and saved.get("id")==city.vehicle.get("id") \
		and saved.get("vehicle")==city.vehicle.get("vehicle") and saved.get("paintSeed")==city.vehicle.get("paintSeed")

func owns(id:String) -> bool:
	for venue:Dictionary in city.game.bootstrap.get("ownedRestaurants",[]):
		if venue.id==id and venue.regionId==city.region:return true
	return false

# The pad is shared by the entrance path, the parking court and the
# building. Its survey survives the first build, a new door and extensions.
func index_sites() -> void:
	sites.clear()
	var pads:Array=district.project.pads
	for walk:Dictionary in district.project.walks:
		var cell:=int(walk.venue.cell)
		if cell<0 or cell>=pads.size():continue
		var pad:Dictionary=pads[cell]
		if pad.entrance!=walk.access.entrance:continue
		sites[walk.restaurantId]={"area":Rect2(pad.x,pad.z,pad.width,pad.depth),"level":float(pad.padCm)*.01}

func owned_site() -> String:
	if city.driving():return ""
	for venue:Dictionary in city.game.bootstrap.get("ownedRestaurants",[]):
		if venue.regionId!=city.region or not sites.has(venue.id):continue
		var plot:Dictionary=sites[venue.id]
		if not plot.area.has_point(position_2d):continue
		if absf(district.gallery-plot.level)<=.75:return venue.id
		if venue.id==district.trip.restaurantId and district.trip.room.layout.has("site") and district.plan.restaurant_bounds.has_point(position_2d):return venue.id
	return ""

func edited(id:String) -> void:
	# Ignore a pre-edit request, even when the restaurant ID stayed the same.
	generation+=1
	_cancel()
	refresh_id=id

func sync(data:Dictionary) -> void:
	if data.has("commercial"):district.parcels.listings(district,data.commercial)
	if data.has("walks") and district.project.walks!=data.walks:
		for updated:Dictionary in data.walks:
			if updated.restaurantId==district.trip.restaurantId and updated.get("planRevision")!=district.trip.get("planRevision"):
				edited(updated.restaurantId)
		district.project.walks=data.walks
		index_sites()
		city.walkers.venue=""
	if data.has("clock") and district.clock!=data.clock:
		district.clock=data.clock
		district.daylight._sample(data.clock)
		district.ground.lighting.sync_sun()
		district.dining.weather.update(district.dining,data.clock)
		district.dining.interiors.service({"shift":{"service":data.clock,"lightLevel":district.dining.light_level}})
	if data.get("frontRoom"):
		observer.activity(data.frontRoom,int(data.serverTime))
	if pending or city.busy:return
	var walk:=nearest()
	if not walk or (walk.restaurantId==district.trip.restaurantId and walk.restaurantId!=refresh_id):return
	pending=walk.restaurantId
	city.game.api.request_json("/v1/restaurants/%s/front-room"%pending,HTTPClient.METHOD_GET,{},received.bind(walk,generation),true)

func nearest() -> Dictionary:
	var site:=owned_site()
	var best:=175.
	var nearest_walk:Dictionary={}
	var current:Dictionary={}
	var active:=INF
	for walk:Dictionary in district.project.walks:
		if not walk.get("built",true):continue
		if walk.restaurantId==site:return walk
		var distance:=position_2d.distance_to(district.point(walk.access.path[-1]))
		if walk.restaurantId==district.trip.restaurantId:
			current=walk
			active=distance
		if distance>=best:continue
		nearest_walk=walk
		best=distance
	# A second restaurant just across the street shouldn't replace the
	# whole dining room every time the player steps over the midpoint.
	# Approaching the other entrance still wins, including on short blocks.
	if current and active<Threshold.RETAIN_DISTANCE:
		if district.plan.restaurant_bounds.has_point(position_2d):return current
		if active<=68. and best>24.:return current
		if active<=best+minf(best*.5,24.):return current
	return nearest_walk

func received(ok:bool,data:Dictionary,_status:int,walk:Dictionary,request_generation:int) -> void:
	if request_generation!=generation:return
	pending=""
	if not is_instance_valid(city) or not city.connected or city.busy:return
	if not ok or data.get("restaurant",{}).get("id")!=walk.restaurantId or walk!=nearest():return
	if refresh_id==walk.restaurantId:
		refresh_id=""
		if data==district.trip.room:return
	if district.trip.restaurantId!=walk.restaurantId:
		# Never build a whole layout on the HTTP completion frame.
		pending=walk.restaurantId
		next_walk=walk
		next_data=data
		return
	# Edits to the occupied floor must replace its collision immediately.
	_publish(walk,data,null)

func _cancel() -> void:
	if is_instance_valid(preparing):preparing.queue_free()
	if is_instance_valid(next_lot):next_lot.queue_free()
	if is_instance_valid(next_front):next_front.queue_free()
	next_plan={}
	next_lot=null
	next_front=null
	preparing=null
	awaiting_stage=false
	next_walk={}
	next_data={}
	pending=""

func prepare_step() -> void:
	if not next_walk:return
	if city.busy or not city.connected or next_walk!=nearest():
		_cancel()
		return
	var start:=Jobs.start(&"city_restaurant")
	if not start:return
	# Keep the old room live while the private viewport and the floor plan
	# are built on different frames. A reversal can cancel either step.
	if not preparing:
		preparing=district.restaurant_node(next_data)
		preparing.incoming=Threshold.Room.RoomPlan.new()
		preparing.incoming.start(next_data.layout,next_data.restaurant,preparing.ids,preparing.doorway_fit)
		awaiting_stage=true
	elif awaiting_stage:
		if preparing.incoming.ready():
			district.stage_restaurant(preparing,next_data,true)
			awaiting_stage=false
	elif preparing.prepared_room:preparing.furnish_slice(Jobs.slice_us(1500))
	elif not next_lot:
		next_plan=Venue.plan(_trip(next_walk,next_data))
		next_lot=district.prepare_parking(next_plan)
	elif not next_front:
		next_front=district.prepare_front(_trip(next_walk,next_data),next_plan)
	else:
		_publish(next_walk,next_data,preparing)
		preparing=null
		next_lot=null
		next_front=null
		_cancel()
	Jobs.finish(&"city_restaurant",start)

func _trip(walk:Dictionary,data:Dictionary) -> Dictionary:
	var trip:Dictionary=district.trip.merged(walk,true)
	trip.room=data
	return trip

func _publish(walk:Dictionary,data:Dictionary,room:Threshold.Room) -> void:
	var trip:=_trip(walk,data)
	observer.release_activity()
	if room:district.replace_venue(trip,next_plan,room,next_lot,next_front)
	else:district.replace_venue(trip,Venue.plan(trip))
	bind_room()
	city.walkers.venue=""

func enter(id:String) -> void:
	if city.busy or id!=district.trip.restaurantId or not district.at_host(city.player,city.aim,city.tilt):return
	var game=city.game
	var job=game.bootstrap.get("employment")
	var staff:bool=job!=null and job.get("restaurantId")==id
	var owner:bool=game.bootstrap.get("ownedRestaurants",[]).any(func(p):return p.id==id)
	var plan:Dictionary=visit if visit.get("id")==id else {}
	var crew:bool=plan.get("crew",false)
	var working:bool=(staff or owner or crew) and plan.get("kind")!="dining"
	if not working and not staff and not owner:
		city.release()
		game.read_local("host",city.capture,{"id":id,"name":district.trip.name,
			"seating":observer.place.get("serving",false) or observer.place.get("isNpc",false),
			"partySize":plan.get("partySize",1),"regionId":city.region},city.camera)
		return
	check_in(id,working,plan.get("role",job.roleId if staff else ""),crew)

func check_in(id:String,working:=false,role:="",crew:=false) -> void:
	if not city.connected or city.busy or id!=district.trip.restaurantId or not district.at_host(city.player,city.aim,city.tilt):
		city.tell("Step back up to the host stand.")
		return
	var game=city.game
	var place:=observer.place
	if not working and not place.get("serving",false) and not place.get("isNpc",false):
		city.tell("The host isn’t seating guests right now.")
		return
	game.return_city={"region":city.region,"restaurantId":id}
	city.busy=true
	if working:
		city.release()
		game.work_at_door(id,role,crew)
	elif place.get("serving",false):
		join(place.shiftId)
	else:
		var count:int=visit.get("partySize",1) if visit.get("id")==id else 1
		game.api.post_json("/v1/restaurants/%s/visit"%id,{"partySize":count},visit_received)

func visit_received(ok:bool,data:Dictionary,_status:int) -> void:
	if not is_instance_valid(city) or not city.connected:return
	if ok:join(data.id)
	else:rejected(data)

func join(id:String) -> void:
	var count:int=visit.get("partySize",1) if visit.get("id")==district.trip.restaurantId else 1
	city.game.join_shift(id,"guest","",count,0,rejected)

func rejected(data:Dictionary) -> void:
	if not is_instance_valid(city):return
	city.busy=false
	city.game.return_city={}
	city.tell(data.get("error",{}).get("message","The host couldn’t seat you."))

extends RefCounted
## The observer uses the same streaming actors as the smaller district. The
## server supplies a public floor only for the nearest live dining room.
const Threshold=preload("res://scripts/restaurant_threshold.gd")
const Venue=preload("res://scripts/city_venue.gd")
var city
var district
var observer:Threshold
var pending:=""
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
	pending=""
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
	for walk:Dictionary in district.project.walks:
		if not walk.get("built",true):continue
		if walk.restaurantId==site:return walk
		var distance:=position_2d.distance_to(district.point(walk.access.path[-1]))
		if distance>=best:continue
		nearest_walk=walk
		best=distance
	return nearest_walk

func received(ok:bool,data:Dictionary,_status:int,walk:Dictionary,request_generation:int) -> void:
	if request_generation!=generation:return
	pending=""
	if not is_instance_valid(city) or not city.connected or city.busy:return
	if not ok or data.get("restaurant",{}).get("id")!=walk.restaurantId or walk!=nearest():return
	if refresh_id==walk.restaurantId:
		refresh_id=""
		if data==district.trip.room:return
	var trip:Dictionary=district.trip.merged(walk,true)
	trip.room=data
	observer.clear_activity()
	district.replace_venue(trip,Venue.plan(trip))
	bind_room()
	city.walkers.venue=""

func enter(id:String) -> void:
	if city.busy or id!=district.trip.restaurantId or not district.at_host(city.player,city.aim,city.tilt):return
	var game=city.game
	var job=game.bootstrap.get("employment")
	var staff:bool=job!=null and job.get("restaurantId")==id
	var owner:bool=game.bootstrap.get("ownedRestaurants",[]).any(func(p):return p.id==id)
	var plan:Dictionary=visit if visit.get("id")==id else {}
	if plan.get("kind")=="apply" and not job and not owner:
		city.release()
		game.read_local("phone",city.capture,{},city.camera)
		game.directory_view.launcher.open_app("jobs")
		return
	var crew:bool=plan.get("crew",false)
	var working:bool=(staff or owner or crew) and plan.get("kind")!="dining"
	var place:=observer.place
	if not working and not place.get("serving",false) and not place.get("isNpc",false):
		city.tell("The host isn’t seating guests right now.")
		return
	game.return_city={"region":city.region,"restaurantId":id}
	city.busy=true
	if working:
		city.release()
		game.work_at_door(id,plan.get("role",job.roleId if staff else ""),crew)
	elif place.get("serving",false):
		join(place.shiftId)
	else:
		game.api.post_json("/v1/restaurants/%s/visit"%id,{"partySize":plan.get("partySize",1)},visit_received)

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

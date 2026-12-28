extends SceneTree
const Street=preload("res://scripts/city_neighborhood.gd")
const Venue=preload("res://scripts/city_venue.gd")
const People=preload("res://scripts/city_walkers.gd")
const Routes=People.Routes
var issues:=[]
var crossings:=0
var walks:=0
var visits:=0
var commutes:=0
var carpools:=0

class Traffic:
	var moving:=true
	func approaching(_point:Vector2,_seconds:float) -> bool:return moving

func check_curb(street:Street) -> void:
	var traffic:=Traffic.new()
	var walkers:=People.new()
	walkers.city={"traffic":traffic,"district":street}
	var a:=Vector2(0.,0.)
	var b:=Vector2(0.,0.)
	var survey:Routes.Terrain.Survey=street.ground.survey
	for id in survey.edges.size():
		var m:=survey.markings[id]
		if maxf(m.z,m.w)<0.:continue
		var start:=survey.nodes[survey.edges[id][0]]
		var end:=survey.nodes[survey.edges[id][1]]
		var mid:=start.move_toward(end,maxf(m.z,m.w))
		var normal:=start.direction_to(end).orthogonal()
		a=mid-normal*Routes.WALK
		b=mid+normal*Routes.WALK
		break
	var route:=People.journey("crossing",PackedVector2Array([a,b]))
	var cursor:float=(Routes.WALK-6.7)/route.speed-route.offset
	var here:=People.at_time(route,cursor)
	check(walkers.waiting(here),"Yield before entering "+street.region)
	traffic.moving=false
	check(not walkers.waiting(here),"Resume after traffic "+street.region)
	walkers.people.free()

func wait_visits(walkers:People) -> void:
	# Only this headless comparison waits. The live loop keeps the previous
	# errands intact and polls once per pedestrian step.
	var deadline:=Time.get_ticks_msec()+5000
	while not WorkerThreadPool.is_task_completed(walkers.pending.task):
		if Time.get_ticks_msec()>deadline:
			check(false,"Sidewalk task timeout")
			return
		OS.delay_msec(1)

func check_tile_change(street:Street) -> void:
	var tile:=Routes.Terrain.tile_at(street.service_door)
	var reference:=Routes.new()
	reference.network(street.ground,(Vector2(tile)+Vector2.ONE*.5)*Routes.Terrain.PITCH,365.)
	var expected:={}
	for z in range(tile.y-1,tile.y+2):
		for x in range(tile.x-1,tile.x+2):
			expected.merge(reference.visits(street.origins.get(Vector2i(x,z),[])))
	check(not expected.is_empty(),"Tokyo block needs active walkers")
	var walkers:=People.new()
	var old:=tile+Vector2i.LEFT
	walkers.block=old
	if expected:
		var id:String=expected.keys()[0]
		walkers.errands[id]=People.journey(id+"/visit",expected[id])
		walkers.errands[id].delay=.65
	walkers.neighborhood(street,tile)
	check(walkers.pending!=null and walkers.block==old,"Tile change must queue, not solve inline")
	wait_visits(walkers)
	walkers.neighborhood(street,tile)
	check(not walkers.pending and walkers.block==tile,"New routes published")
	check(walkers.errands.keys()==expected.keys(),"Deterministic population")
	for id:String in expected:
		check(walkers.errands.has(id) and walkers.errands[id].path==expected[id],"Route changed "+id)
	if expected:check(walkers.errands[expected.keys()[0]].delay==.65,"Crossing reset walker delay")
	# Turn back before a completed search is consumed. It must be joined
	# without replacing the current population or scheduling duplicate work.
	walkers.neighborhood(street,old)
	wait_visits(walkers)
	walkers.neighborhood(street,tile)
	check(not walkers.pending and walkers.block==tile and walkers.errands.keys()==expected.keys(),"Stale result applied")
	walkers.neighborhood(street,old)
	walkers.cancel_visits()
	check(not walkers.pending,"Unloaded street still holds a job")
	walkers.people.free()

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or not OS.get_environment("RRO_WALK_TEST"):
		quit(1)
		return
	call_deferred("run")

func check(ok:bool,reason:String) -> void:
	if not ok and issues.size()<30:issues.append(reason)

func check_pools(street:Street,traffic) -> void:
	var planned:=Routes.new().plan(street,96)
	var room:Dictionary=street.trip.room
	var crew:=People.Residents.shifts(street.region,street.trip.restaurantId,room,planned)
	for worker in crew:
		if not room.get("residents"):continue
		var record:=People.journey(worker.id,planned[worker.home]).merged(worker)
		var pool:Dictionary=traffic.carpool(record)
		if not pool:continue
		record.pool=pool
		carpools+=1
		var full:float=record.length/record.speed
		var inbound_start:float=worker.arrival-(full-pool.last)-pool.there/pool.path.speed-4.
		for start:float in [inbound_start,worker.departure+full-pool.last]:
			var midway:=start+3.
			var leg:=People.Residents.commute(record,midway)
			var walk:=People.at_time(record,start+.5)
			var drop:=People.at_time(record,start+leg.duration+4.1)
			check(not walk.is_empty() and walk.point.distance_to(pool.path.sample(leg.pickup))<7.5,"Missed pickup "+worker.id)
			check(not drop.is_empty() and drop.point.distance_to(pool.path.sample(leg.pickup+leg.distance))<7.5,"Missed drop "+worker.id)
			check(People.at_time(record,midway).is_empty(),"Duplicate rider on pavement "+worker.id)
			var mid:Vector2=pool.path.sample(leg.pickup+pool.path.speed)
			traffic.city.player=mid+Vector2(15.,13.)
			traffic.serve(record,midway,.1)
			check(traffic.cars.size()==1,"Missing car "+worker.id)
			var car:Dictionary=traffic.cars.values()[0]
			check(car.crew==worker.name and car.point.distance_to(mid)<.01,"Lost crew identity "+worker.id)
			var spec:Dictionary=car.spec
			check(record.get("car_spec",spec)==spec,"Changed vehicle "+worker.id)
			record.car_spec=spec
			for i in ceili(leg.distance):
				var p:Vector2=pool.path.sample(leg.pickup+i)
				check(street.ground.road_distance(p)<4.5 and not street.ground.water_at(p),"Crew left the road "+worker.id)
			# A blocked car must not release its passenger on schedule
			# while it is still waiting for the crosswalk to clear.
			var initial:Vector2=car.point
			traffic.advance(car,[car.point+car.dir],.1)
			check(car.point.is_equal_approx(initial),"Did not yield "+worker.id)
			traffic.serve(record,start+leg.duration+2.1,.1)
			check(record.delay>0.,"Ignored local queue "+worker.id)
			for i in ceili(leg.duration*10.)+60:
				traffic.advance(car,[],.1)
			check(car.point.distance_to(drop.point)<7.5 and car.pace<.05,"Missed curbside stop "+worker.id)
			traffic.serve(record,start+leg.duration+4.5,.1)
			check(not car.has("crew") and not car.has("stop"),"Car still occupied "+worker.id)
			record.delay=0.
			traffic.cars.clear()
		check(People.at_time(record,worker.arrival).point.distance_to(record.path[-1])<.02,"Missed host "+worker.id)

func check_shifts(street:Street,routes:Dictionary) -> void:
	var traffic:=preload("res://scripts/city_traffic.gd").new()
	traffic.setup({"district":street,"player":street.service_door,"car":null,"peers":{"others":{}}})
	check_pools(street,traffic)
	var venue:String=street.trip.restaurantId
	var room:Dictionary=street.trip.room
	var crew:=People.Residents.shifts(street.region,venue,room,routes)
	var second:=People.Residents.shifts(street.region,venue,room,routes)
	check(crew.size()>=3 and crew==second,"Roster mismatch "+street.region)
	var seen:={}
	for worker in crew:
		commutes+=1
		check(worker.name.length()>3 and not seen.has(worker.id),"Missing or repeated commuter "+street.region)
		seen[worker.id]=true
		check(worker.work==venue and routes.has(worker.home),"No home or workplace "+worker.id)
		if room.get("residents"):
			check(worker.identity==venue+worker.name and room.residents.any(func(slot):return slot.name==worker.name and slot.roleId==worker.role),"Disconnected roster "+worker.id)
		var trip:=People.journey(worker.id,routes[worker.home]).merged(worker)
		# Feed an actual synchronization packet to the street walker.
		# The UTC stamp and service clock intentionally differ by hours.
		var walkers:=People.new()
		walkers.city={"traffic":null,"district":street,"player":street.service_door,"car":null}
		var local:="%02d:%02d"%[floori(float(worker.arrival)/3600.),floori(float(worker.arrival)/60.)%60]
		walkers.sync({"serverTime":(worker.arrival+21600)*1000,"clock":{"localTime":local}})
		var rows:=[]
		walkers.update(trip,rows,.1)
		check(rows.size()==1 and rows[0].id==worker.id and rows[0].name.contains(worker.name)
			and People.Appearance.valid(rows[0].look.creator),"No identifiable arrival "+worker.id)
		walkers.clock+=60.
		rows.clear()
		walkers.update(trip,rows,.1)
		check(rows.is_empty(),"Worker duplicated on street during service "+worker.id)
		walkers.people.free()
		var travel:float=trip.length/trip.speed
		var departure:float=worker.arrival-travel
		var stamp:=departure+travel*.5
		var near:=People.at_time(trip,stamp)
		check(near.inbound and near.point.distance_to(People.at_time(trip,stamp+86400.).point)<.005,"Changed overnight "+worker.id)
		check(People.at_time(trip,departure-1.).is_empty(),"Early departure "+worker.id)
		check(People.at_time(trip,worker.arrival).point.distance_to(trip.path[-1])<.01,"Missing shift arrival "+worker.id)
		check(People.at_time(trip,worker.arrival+30.).is_empty(),"Commuter on street during shift "+worker.id)
		var back:=People.at_time(trip,worker.departure+travel-.01)
		check(not back.inbound and back.point.distance_to(trip.path[0])<.03,"Missed return "+worker.id)
		check(People.at_time(trip,worker.departure+travel+1.).is_empty(),"Commuter never went home "+worker.id)
		trip.delay=5.
		check(People.at_time(trip,stamp+5.).point.is_equal_approx(near.point),"Lost crossing delay "+worker.id)
	traffic.free()
	var empty:=People.Residents.shifts(street.region,venue,{"layout":{"objects":[]},"restaurant":room.restaurant},routes)
	check(empty.size()==3 and empty.size()<=crew.size(),"Demand should follow working tables")
	check(People.Residents.local_time({"localTime":"17:32"},86417.5)==63137.5,"Local time mismatch")

func check_leg(street:Street,a:Vector2,b:Vector2) -> void:
	var ground=street.ground
	var mid:=(a+b)*.5
	var crossing:bool=a.distance_to(b)>=12. and ground.road_distance(mid)<.05
	var label:=street.region+" "+str(a)+" → "+str(b)
	if crossing:
		crossings+=1
		var survey:Routes.Terrain.Survey=ground.survey
		var marked:=false
		for id:int in survey.edges_near(mid,.05):
			var point:=survey.nodes[survey.edges[id][0]]
			var m:=survey.markings[id]
			var dist:=point.distance_to(mid)
			if absf(dist-m.z)<.05 or absf(dist-m.w)<.05:marked=true
		check(marked,"Unmarked crossing "+label)
	var steps:=maxi(1,ceili(a.distance_to(b)/.25))
	for i in steps+1:
		var p:=a.lerp(b,float(i)/steps)
		if ground.water_at(p) or (not crossing and ground.road_distance(p)<6.):
			check(false,"Road or water "+label+" at "+str(p))
			break
		if p.distance_to(street.service_door)>1.65 and not street.plan.restaurant_bounds.has_point(p) and not street.clear_at(p,p,.25):
			check(false,"Obstructed path "+label+" at "+str(p))
			break

func run() -> void:
	var dir:=OS.get_environment("RRO_WALK_TEST")
	var houses:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("houses.json")))
	var count:=0
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".city"):continue
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(file)))
		var trip:Dictionary=data.trip
		var street:=Street.new()
		root.add_child(street)
		street.configure(data,trip,houses,Routes.Terrain.new(),Venue.plan(trip))
		street.open_restaurant()
		street.stream(Street.point(trip.unit.sign))
		check_curb(street)
		if data.region=="jp-kanto":check_tile_change(street)
		var planner:=Routes.new()
		var routes:=planner.plan(street)
		check_shifts(street,routes)
		check(routes.has(trip.unit.id),"Missing arrival route "+data.region)
		check(routes.court[0]==street.plan.exit,"Parking origin "+data.region)
		check(routes.court[-1].distance_to(street.host.origin)<1.6,"Host reach "+data.region+" "+str(routes.court[-1])+" "+str(street.host.origin))
		for id:String in routes:
			var path:PackedVector2Array=routes[id]
			walks+=1
			for i in range(1,path.size()):check_leg(street,path[i-1],path[i])
			var record:=People.journey(id,path)
			var stamp:float=record.length/record.speed-record.offset
			check(People.at_time(record,stamp).point.distance_to(path[-1])<.01,"Arrival "+id)
			check(People.at_time(record,stamp+record.pause+record.length/record.speed).point.distance_to(path[0])<.01,"Return "+id)
			check(People.at_time(record,93.)==People.at_time(People.journey(id,path),93.),"Shared clock "+id)
		var block:=Routes.Terrain.tile_at(street.service_door)
		for path:PackedVector2Array in planner.visits(street.origins.get(block,[])).values():
			visits+=1
			for i in range(1,path.size()):check_leg(street,path[i-1],path[i])
		count+=1
		street.queue_free()
		await process_frame
		await process_frame
	print("Checked ",count," city walks, ",walks," routes, ",visits," local visits, ",crossings," crossings, ",commutes," daily commutes")
	check(crossings>0,"Exercise real road crossings")
	print("Mapped crew carpools ",carpools)
	check(carpools>0,"Exercise mapped worker commutes")
	check(visits>0,"Exercise public routes between neighbouring homes")
	for issue in issues:print(issue)
	quit(int(not issues.is_empty()))

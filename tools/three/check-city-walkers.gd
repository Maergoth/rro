extends SceneTree
const Street=preload("res://scripts/city_neighborhood.gd")
const Venue=preload("res://scripts/city_venue.gd")
const People=preload("res://scripts/city_walkers.gd")
const Routes=People.Routes
var issues:=[]
var crossings:=0
var walks:=0
var visits:=0
var separated:=0
var commutes:=0
var carpools:=0
var arrivals:=0
var queues:=0
var crossings_held:=0
var observed:Array=[]
const Vehicle=preload("res://scripts/city_vehicle.gd")
const Flow=preload("res://scripts/city_traffic.gd")

class Traffic:
	var moving:=true
	func approaching(_point:Vector2,_seconds:float) -> bool:return moving

class View extends Node:
	var district:=Node3D.new()

func check_cold_vehicle() -> void:
	var view:=View.new()
	var peers:=People.People.new()
	root.add_child(view)
	view.add_child(view.district)
	view.add_child(peers)
	peers.street=view
	var point:=Vector2(-3.,7.)
	var state:={"id":"driver","generation":0,"point":point,"heading":PI*.5,"height":0.}
	peers.others.driver=state
	peers.rebuild(state,"car","hatch")
	check(state.has("size") and not state.has("model"),"Vehicle clearance waited for mesh")
	var walkers:=People.new()
	walkers.city={"car":null,"peers":peers}
	if state.has("size"):
		var offset:float=(state.size.x+state.size.z)*.25+.3
		check(walkers.vehicle_blocks(point+Vector2.RIGHT*offset) and not walkers.vehicle_blocks(point+Vector2.UP*offset),"Vehicle heading ignored")
	peers.rebuild(state,"foot","")
	check(not state.has("size") and not walkers.vehicle_blocks(point),"Phantom parked car after driver left")
	walkers.people.free()
	view.free()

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
	var arrivals_queue:=People.Pedestrians.new()
	arrivals_queue.others={"far":{"point":Vector2(0,-81)},"behind":{"point":Vector2(0,11)},
		"approaching":{"point":Vector2(0,-13)},"close":{"point":Vector2(0,3)}}
	arrivals_queue.queue.assign(["far","behind","approaching","close"])
	for expected_first:String in ["close","approaching","behind","far"]:
		arrivals_queue.prioritize(Vector2.ZERO,Vector2.UP)
		check(arrivals_queue.queue.pop_front()==expected_first,"Pedestrian arrival order")
	arrivals_queue.queue.assign(["far","close"])
	arrivals_queue.prioritize(Vector2.ZERO,Vector2.UP)
	check(arrivals_queue.queue[0]=="far","Pedestrian request starved")
	arrivals_queue.others.side={"point":Vector2(14,-1)}
	arrivals_queue.others.across={"point":Vector2(1,-56)}
	arrivals_queue.queue.assign(["side","across"])
	arrivals_queue.prioritize(Vector2.ZERO,Vector2.UP)
	check(arrivals_queue.queue[0]=="across","A visible pedestrian lost to a side street")
	var admissions:int=arrivals_queue.admissions
	arrivals_queue.prioritize(Vector2.ZERO,Vector2.RIGHT,true)
	check(arrivals_queue.queue[0]=="side" and arrivals_queue.admissions==admissions,"Turn kept the old choice or spent another fairness slot")
	arrivals_queue.prioritize(Vector2.ZERO,Vector2.UP,true)
	arrivals_queue.prioritize(Vector2.ZERO,Vector2.ZERO)
	check(arrivals_queue.queue[0]=="side","Mirrors require distance priority around the car")
	arrivals_queue.others.clear()
	arrivals_queue.free()
	var footfall:=People.new()
	var crowd:=footfall.people.others
	crowd.one={"target":Vector2(0,-.8),"yaw":0.}
	crowd.two={"target":Vector2.ZERO,"yaw":0.}
	check(footfall.following("two",Vector2(0,-.2),0.,.12),"Walker passed through slower neighbour")
	check(not footfall.following("one",Vector2(0,-1.),0.,.12),"Leader waited for follower")
	crowd.one.yaw=PI
	check(not footfall.following("two",Vector2.ZERO,0.,.12),"Opposing walkers waited for each other")
	crowd.one.yaw=0.
	crowd.one.target=Vector2(.76,-.05)
	check(not footfall.following("two",Vector2.ZERO,0.,.12),"Side-by-side pedestrians stopped")
	crowd.one.target=Vector2.ZERO
	check(footfall.following("two",Vector2.ZERO,0.,.12) and not footfall.following("one",Vector2.ZERO,0.,.12),"Identical starting points deadlocked")
	crowd.clear()
	footfall.people.free()
	var sample:=[]
	for i in 32:sample.append({"model":"plot","stories":20})
	check(Routes.visit_limit(sample)==2,"Vacant plots created foot traffic")
	for i in 18:sample[i]={"model":"house","stories":1}
	check(Routes.visit_limit(sample)==2,"Quiet block is too busy")
	for i in 18:sample[i]={"model":"studio","stories":20}
	check(Routes.visit_limit(sample)==8,"Tower sidewalks should carry more visits")
	for i in 32:sample[i]={"model":"studio","stories":20}
	check(Routes.visit_limit(sample)==12,"Ordinary apartment visitor budget")
	for lot:Dictionary in sample:lot.tower=true
	check(Routes.visit_limit(sample)==16,"Mapped tower visitor budget")
	var turn:=People.journey("test",PackedVector2Array([Vector2.ZERO,Vector2(160.,1.),Vector2(0.,4.)]))
	check(turn.reach.has_point(Vector2(160.,113.4)) and not turn.reach.has_point(Vector2(390.,4.)),"Shortcut clipped a bend or its sidewalk offset")
	# Deeds are grouped by street. An early exit after eight pairs in
	# that order would never reach the opposite two rows of towers.
	var rows:=[]
	for i in 4:
		for j in 16:
			rows.append([str(i,"/",j),0,PackedVector2Array([Vector2(j*10,i*48)]),2.,i])
	var pairs:=Routes.visit_pairs(rows,8)
	rows.reverse()
	check(pairs==Routes.visit_pairs(rows,8),"Visits depend on deed order")
	var reached:={}
	var used:={}
	for pair in pairs.slice(0,8):
		reached[pair[0][4]]=true
		for endpoint in pair:
			check(not used.has(endpoint[0]),"Repeated visit endpoint")
			used[endpoint[0]]=true
	check(reached.size()==4 and used.size()==16,"Visit coverage across frontages")
	var tile:=Routes.Terrain.tile_at(street.service_door)
	var reference:=Routes.new()
	reference.network(street.ground,(Vector2(tile)+Vector2.ONE*.5)*Routes.Terrain.PITCH,365.)
	var expected:={}
	for z in range(tile.y-1,tile.y+2):
		for x in range(tile.x-1,tile.x+2):
			expected.merge(reference.visits(street.origins.get(Vector2i(x,z),[])))
	check(expected.size()>18 and expected.size()<=72,"Tokyo block needs active walkers within budget")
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
	# Venue swaps used to solve a second, larger graph on the main thread.
	# Compare the worker result after a superseded request and tile change.
	var expected_routes:=Routes.new().plan(street,96)
	walkers.city={"district":street,"traffic":null,"player":street.service_door}
	walkers.destinations()
	var first=walkers.pending
	check(first!=null and walkers.paths.is_empty(),"Venue search ran inline")
	walkers.venue=""
	walkers.destinations()
	check(walkers.pending!=first,"Replaced venue kept a stale search")
	wait_visits(walkers)
	walkers.city.player+=Vector2.RIGHT*Routes.Terrain.PITCH
	walkers.destinations()
	check(walkers.pending!=null and walkers.paths.keys()==expected_routes.keys().slice(0,5),"Lost venue routes on tile crossing")
	for id:String in walkers.paths:
		check(walkers.paths[id].path==expected_routes[id],"Changed route to host "+id)
	walkers.cancel_visits()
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
	var prior:=carpools
	var longest:=0.
	# Two independent copies of the active street controllers. The driver
	# sees the observer on foot. The observer sees the driver's peer pose.
	var driver:=Vehicle.new()
	driver.body.half_width=.95
	driver.body.half_length=2.2
	driver.driver=true
	driver.size=Vector2(4.4,1.9)
	var local:=People.new()
	var remote:=People.new()
	local.city={"district":street,"player":Vector2.ZERO,"car":driver,"peers":{"others":{
		"observer":{"mode":"foot","point":Vector2.ZERO}}},"traffic":Flow.new()}
	remote.city={"district":street,"player":Vector2.ZERO,"car":null,"peers":{"others":{
		"driver":{"mode":"car","halted":true,"yaw":0.,"target":Vector2.ZERO,"point":Vector2.ZERO,"heading":0.,"size":Vector3(1.9,1.4,4.4)}}},"traffic":Flow.new()}
	local.city.traffic.setup(local.city)
	remote.city.traffic.setup(remote.city)
	for worker in crew:
		if not room.get("residents"):continue
		var record:=People.journey(worker.id,planned[worker.home]).merged(worker)
		longest=maxf(longest,record.length)
		var pool:Dictionary=traffic.carpool(record)
		check_observers(local,remote,record)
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
			# Keep both clocks and the ride assignment alive while the car
			# brakes, waits for signals and pulls in at the destination.
			for i in ceili(leg.duration*10.)+450:
				traffic.time+=.1
				traffic.serve(record,start+leg.duration+2.1+float(i)*.1,.1)
				traffic.reserve()
				traffic.advance(car,[],.1)
				if car.get("stop",INF)<.05 and car.pace<.05:break
			check(car.point.distance_to(drop.point)<7.5 and car.pace<.05,"Missed curbside stop "+worker.id)
			traffic.serve(record,start+leg.duration+4.5+record.delay,.1)
			check(not car.has("crew") and not car.has("stop"),"Car still occupied "+worker.id)
			record.delay=0.
			traffic.cars.clear()
		check(People.at_time(record,worker.arrival).point.distance_to(record.path[-1])<.02,"Missed host "+worker.id)
	print(street.region," sampled ",crew.size()," from ",planned.size()-1," homes; pools ",carpools-prior," longest ",snappedf(longest,.1)," m")
	if prior==carpools and room.get("residents"):
		# Distinguish a crew legitimately close to work from an entire region
		# without any eligible route. Use one walking speed across all homes.
		var eligible:=0
		for home:String in planned:
			if home=="court":continue
			var candidate:=People.journey("sample",planned[home])
			candidate.speed=1.42
			if traffic.carpool(candidate):eligible+=1
		check(eligible>0,"No home has a valid pool route "+street.region)
		print(street.region," pool candidates at 1.42 m/s ",eligible,"/",planned.size()-1)
	driver.free()
	for walkers:People in [local,remote]:
		walkers.city.traffic.free()
		walkers.people.free()

func place_players(a:People,b:People,point:Vector2) -> void:
	a.city.player=point
	a.city.car.center=point
	b.city.peers.others.driver.point=point
	b.city.peers.others.driver.target=point
	b.city.player=point+Vector2(16.,19.)
	a.city.peers.others.observer.point=b.city.player

func check_observers(a:People,b:People,record:Dictionary) -> void:
	var street:Street=a.city.district
	var path:PackedVector2Array=record.path
	var pair:Array[People]=[a,b]
	var jobs:Array[Dictionary]=[]
	var id:String=record.id
	for walkers:People in pair:
		var trip:=record.duplicate()
		var pool:Dictionary=walkers.city.traffic.carpool(trip)
		if pool:trip.pool=pool
		jobs.append(trip)
	place_players(a,b,path[-1]+Vector2(14.,0.))
	var shared:=[]
	var saved=street.observer
	for i in 2:
		var walkers:=pair[i]
		var trip:=jobs[i]
		walkers.clock=trip.arrival
		var rows:=[]
		walkers.update(trip,rows,.1)
		check(rows.size()==1 and rows[0].name.begins_with(record.name),"No arrival "+id)
		if i==0:shared=rows
		else:check(rows==shared,"Different approaches "+id)
		street.observer={"occupants":{"frame":{"dutySlots":observed}}}
		rows=[]
		walkers.update(trip,rows,.1)
		check(rows.is_empty(),"Duplicate commuter on shift "+id)
		street.observer=saved
	check(observed.any(func(slot):return slot.npc.name==record.name and slot.npc.roleId==record.role),"Roster drift "+id)
	arrivals+=1
	if jobs[0].has("pool"):
		var pool:Dictionary=jobs[0].pool
		var start:float=record.arrival-record.length/record.speed+pool.last-pool.there/pool.path.speed-4.
		var midway:=start+3.
		var p:Vector2=pool.path.sample(pool.home+pool.path.speed)
		place_players(a,b,p)
		for i in 2:
			var flow:Flow=pair[i].city.traffic
			flow.serve(jobs[i],midway,.1)
			# A parallel car may queue behind a stopped driver on a late join.
			# Neither observer should ever see bodies intersect.
			if not flow.cars.is_empty():
				var queued:Dictionary=flow.cars.values()[0]
				check(Flow.queued_behind(p-queued.point,queued.dir,queued.span,Vector2.UP,a.city.car.size) and queued.pace==0.,"Spawned inside stopped driver "+id)
			if i==0:shared=flow.cars.keys()
			else:check(flow.cars.keys()==shared,"Different stopped driver queues "+id)
			flow.cars.clear()
			jobs[i].delay=0.
		place_players(a,b,p+Vector2(15.,10.))
		for i in 2:pair[i].city.traffic.serve(jobs[i],midway,.1)
		var car:Dictionary=a.city.traffic.cars.values()[0]
		var other:Dictionary=b.city.traffic.cars.values()[0]
		place_players(a,b,car.point+car.dir*2.)
		for step in 24:
			for i in 2:pair[i].city.traffic.advance(car if i==0 else other,[],.05)
			check(car.point.is_equal_approx(other.point) and car.crew==other.crew and is_equal_approx(car.pace,other.pace),"Split queue "+id)
			if step<8:check(car.point.is_equal_approx(p),"Carpool passed through driver "+id)
			if step==7:place_players(a,b,p+Vector2(15.,10.))
		check(car.crew==record.name and car.point.distance_to(p)>.5,"Crew failed to resume "+id)
		street.observer={"occupants":{"frame":{"dutySlots":observed}}}
		for i in 2:
			pair[i].clock=midway
			pair[i].update(jobs[i],[],.1)
			check(not pair[i].city.traffic.cars.values()[0].has("crew"),"Crew stayed in car during shift "+id)
			pair[i].city.traffic.cars.clear()
		street.observer=saved
		queues+=1
		return
	# Stop the driver's car in an actual marked crossing. The person
	# already approaching it must wait on both clients and resume together.
	for edge in range(1,path.size()):
		var point:Vector2=path[edge].lerp(path[edge-1],.5)
		if path[edge].distance_to(path[edge-1])<12. or street.ground.road_distance(point)>.05:continue
		place_players(a,b,point)
		var stamp:float=record.arrival-(record.length-(record.stops[edge]+record.stops[edge-1])*.5)/record.speed
		for walkers:People in pair:walkers.people.others[id]={}
		for step in 10:
			if step==6:place_players(a,b,point+Vector2(15.,10.))
			for i in 2:
				pair[i].clock=stamp+step*.1
				var rows:=[]
				pair[i].update(jobs[i],rows,.1)
				if i==0:shared=rows
				else:check(rows==shared and not rows.is_empty(),"Walked through peer vehicle "+id)
		check(jobs[0].delay>.45 and is_equal_approx(jobs[0].delay,jobs[1].delay),"Split pedestrian wait "+id)
		for walkers:People in pair:walkers.people.others.erase(id)
		crossings_held+=1
		break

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
			for block in street.buildings:
				if block.city_bounds.has_area() and not block.city_bounds.grow(.25).has_point(p):continue
				var q:=Street.flat(block.transform.affine_inverse()*Street.world(p))
				for solid:Rect2 in block.solids:
					if solid.grow(.25).has_point(q):print("Blocked by ",block.name," ",solid," near ",q)
			check(false,"Obstructed path "+label+" at "+str(p))
			break

func run() -> void:
	check_cold_vehicle()
	var dir:=OS.get_environment("RRO_WALK_TEST")
	var houses:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("houses.json")))
	var count:=0
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".city"):continue
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(file)))
		var trip:Dictionary=data.trip
		observed=data.crew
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
			var visit:=planner.visit_journey("passing",path)
			var lanes:PackedVector2Array=visit.lanes
			check(lanes[0]==Vector2.ZERO and lanes[-1]==Vector2.ZERO,"Offset at porch")
			for i in range(1,path.size()):
				if lanes[i]==Vector2.ZERO and lanes[i-1]==Vector2.ZERO:
					check_leg(street,path[i-1],path[i])
					continue
				for side in [-1.,1.]:
					check_leg(street,path[i-1]+lanes[i-1]*side,path[i]+lanes[i]*side)
				if lanes[i]!=Vector2.ZERO:
					var t:float=visit.stops[i]/visit.speed
					var outgoing:=People.at_time(visit,t-visit.offset)
					var incoming:=People.at_time(visit,2.*visit.length/visit.speed+visit.pause-t-visit.offset)
					check(outgoing.point.distance_to(incoming.point)>.73,"Walkers did not pass on opposite sides")
					separated+=1
		count+=1
		street.queue_free()
		await process_frame
		await process_frame
	print("Checked ",count," city walks, ",walks," routes, ",visits," local visits, ",crossings," crossings, ",commutes," daily commutes")
	check(crossings>0,"Exercise real road crossings")
	print("Mapped crew carpools ",carpools)
	print("Two viewpoints, arrivals ",arrivals,", pooled queues ",queues,", blocked walks ",crossings_held)
	check(arrivals>=commutes and queues==carpools and crossings_held>0,"Exercise shared shift and street")
	check(carpools>0,"Exercise mapped worker commutes")
	check(visits>0,"Exercise public routes between neighbouring homes")
	print("Separated ",separated," two-way sidewalk samples")
	check(separated>0,"Exercise two-way sidewalks")
	for issue in issues:print(issue)
	quit(int(not issues.is_empty()))

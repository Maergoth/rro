extends SceneTree
## Both processes drive the unmodified traffic and walking controllers with
## HTTP presence from the temporary API. Compare at 50 ms intervals even
## when the two players advance with different frame times.
const Street=preload("res://scripts/city_neighborhood.gd")
const Venue=preload("res://scripts/city_venue.gd")
const People=preload("res://scripts/city_walkers.gd")
const Flow=preload("res://scripts/city_traffic.gd")
const Vehicle=preload("res://scripts/city_vehicle.gd")

class Client extends Node:
	var district:=Street.new()
	var peers:=People.People.new()
	var traffic:=Flow.new()
	var player:=Vector2.ZERO
	var car
	var ride

var city:=Client.new()
var walkers:=People.new()
var http:=HTTPRequest.new()
var dir:=OS.get_environment("RRO_COMMUTE_ROOT")
var role:=OS.get_environment("RRO_COMMUTE_ROLE")
var driver:=role=="driver"
var request_body:={}
var distance:Array[float]=[]
var following:Array[float]=[]
var release_ticks:=0
var held_report:Array=[]
var missed:=false

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or dir.is_empty() or role not in ["driver","observer"]:
		quit(1)
		return
	create_timer(38.).timeout.connect(quit.bind(1))
	run.call_deferred()

func write(name:String,content:Dictionary={}) -> void:
	var file:=FileAccess.open(dir.path_join(name),FileAccess.WRITE)
	file.store_string(JSON.stringify(content))
	file.close()

func barrier(stage:String) -> void:
	write(role+"-"+stage)
	var peer:="observer" if driver else "driver"
	while not FileAccess.file_exists(dir.path_join(peer+"-"+stage)):await create_timer(.02).timeout

func post(body:Dictionary) -> Dictionary:
	var url:="http://127.0.0.1:"+OS.get_environment("RRO_COMMUTE_PORT")+"/v1/city"
	var headers:=PackedStringArray(["Content-Type: application/json","Authorization: Bearer "+OS.get_environment("RRO_COMMUTE_TOKEN")])
	var error:=http.request(url,headers,HTTPClient.METHOD_POST,JSON.stringify(request_body.merged(body,true)))
	assert(error==OK)
	var reply:Array=await http.request_completed
	var text:String=reply[3].get_string_from_utf8()
	assert(reply[1]==200,"City request: "+text.left(200))
	return JSON.parse_string(text)

func position_at(point:Vector2,yaw:float) -> Dictionary:
	return {"x":point.x,"y":city.district.ground.height_at(point),"z":point.y,"yaw":yaw}

func report(stage:String,pose:Dictionary) -> void:
	var body:=pose.merged({"action":"presence","mode":"car" if driver else "foot"})
	if driver:
		body.vehicle=city.district.project.sku
		body.speed=0.
	city.player=Vector2(pose.x,pose.z)
	if driver:city.car.center=city.player
	await post(body)
	await barrier(stage)
	var packet:=await post(body)
	assert(packet.players.size()==1)
	var peer:Dictionary=packet.players[0]
	assert(peer.mode==("foot" if driver else "car") and (driver or peer.stopped))
	# The observer can receive the driver's departure several ticks later.
	# Keep the previous report in force until the new one actually arrives.
	if not driver and stage=="clear" and release_ticks:
		# Simulate losing the entire response. A fresh HTTP request is required.
		if not missed:held_report=packet.players
	else:city.peers.sync(packet.players)
	assert(city.peers.others.size()==1)
	await barrier(stage+"-seen")

func run() -> void:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("city.json")))
	release_ticks=int(data.get("releaseTicks",0))
	var varied:bool=data.get("varied",false)
	var join:bool=data.get("join",false)
	missed=data.get("missed",false)
	var trip:Dictionary=data.trip
	request_body={"regionId":data.region,"revision":data.revision,"journey":role+"-commute"}
	root.add_child(city)
	for node:Node in [city.district,city.peers,city.traffic,http,walkers.people]:city.add_child(node)
	city.peers.street=city
	city.peers.set_process(false)
	city.district.configure(data,trip,data.houses,People.Routes.Terrain.new(),Venue.plan(trip))
	city.district.open_restaurant()
	city.district.stream(Street.point(trip.unit.sign))
	city.traffic.setup(city)
	walkers.city=city
	walkers.venue=trip.restaurantId
	var routes:=People.Routes.new().plan(city.district,96)
	var tile:=People.Routes.Terrain.tile_at(city.district.service_door)
	var survey:=People.Routes.new()
	survey.network(city.district.ground,(Vector2(tile)+Vector2.ONE*.5)*People.Routes.Terrain.PITCH,365.)
	var expected:={}
	for z in range(tile.y-1,tile.y+2):
		for x in range(tile.x-1,tile.x+2):
			expected.merge(survey.visits(city.district.origins.get(Vector2i(x,z),[])))
	print("Tokyo, planned local walks ",expected.size())
	walkers._publish_routes(city.district,routes)
	var names:=[]
	var job:Dictionary
	for worker:Dictionary in walkers.commutes:
		assert(data.crew.any(func(person):return person.name==worker.name and person.roleId==worker.role))
		names.append(worker.name)
		if worker.has("pool") and job.is_empty():job=worker
	names.sort()
	assert(not job.is_empty())
	var pool:Dictionary=job.pool
	var path:Flow.Circuit=pool.path
	var marker:float=pool.home+path.speed
	var p:=path.sample(marker)
	var direction:=path.heading(marker)
	var yaw:=-Vector2.UP.angle_to(direction)
	var side:=direction.orthogonal()
	var shoulder:=position_at(p+side*8.,yaw)
	var foot:=position_at(p-side*10.,yaw)
	var plan:={"car":shoulder,"foot":foot,"yaw":yaw,"worker":job.name}
	write(role+".json",plan)
	write(role+".ready")
	while not FileAccess.file_exists(dir.path_join("start")):await create_timer(.02).timeout
	# Wait until the driver's stopped pose has reached the API before
	# starting the observer session. No old report exists on this client.
	if join and not driver:
		await barrier("parked")
		if data.during:await create_timer(data.during*.05).timeout
	var started:=await post({"action":"start"})
	await post(started.spawn.merged({"action":"presence","mode":"foot"}))
	if driver:
		var own:Dictionary=started.vehicle
		assert(own.vehicle==data.sku and Vector2(own.x,own.z).distance_to(Vector2(shoulder.x,shoulder.z))<.01)
		city.car=Vehicle.new()
		city.add_child(city.car)
		city.car.driver=true
		city.car.yaw=yaw
		var spec:=People.People.find_vehicle(data.sku,false)
		city.car.size=Vector2(spec.length,spec.width)
		city.car.body.half_width=spec.width*.5
		city.car.body.half_length=spec.length*.5
	if not join:await report("away",shoulder if driver else foot)
	elif driver:
		city.player=Vector2(shoulder.x,shoulder.z)
		city.car.center=city.player
		await post(shoulder.merged({"action":"presence","mode":"car","vehicle":data.sku,"speed":0.}))
	else:
		await report("blocked",foot)
		assert(city.peers.others.values()[0].halted)
		print("First presence already blocked")
	var start:float=job.arrival-job.length/job.speed+pool.last-pool.there/path.speed-4.
	var joined:=0 if driver else int(data.get("during",0))
	var clock:=start+3.+joined*.05
	var flow:=city.traffic
	flow.serve(job,clock,.1)
	assert(flow.cars.size()==1)
	var car:Dictionary=flow.cars.values()[0]
	assert(car.crew==job.name and car.point.distance_to(p)<.01)
	# Match the two actual bumper positions. A following car needs room
	# to roll forward, wait behind the carpool, then follow it away.
	var length:float=People.People.find_vehicle(data.sku,false).length
	var stopped:=position_at(p+direction*((length+car.span.x)*.5+.15),yaw)
	var behind:float=fposmod(car.d-9.,path.length)
	var tail:={"id":Vector2i(-1,-2),"path":path,"span":Vector2(4.3,1.85),"d":behind,
		"point":path.sample(behind),"dir":path.heading(behind),"pace":path.speed,"speed":path.speed}
	flow.cars[tail.id]=tail
	if join and driver:
		await post(stopped.merged({"action":"presence","mode":"car","vehicle":data.sku,"speed":0.}))
		await barrier("parked")
	if driver or not join:await report("blocked",stopped if driver else foot)
	var peer:Dictionary=city.peers.others.values()[0]
	for frame in 30:city.peers.advance(peer,.05,Time.get_ticks_msec()*.001)
	# Clear only the scheduled queue behind a stopped car. Never admit
	# a crossing vehicle, a different lane, a tailgate or normal traffic.
	flow.cars.clear()
	assert(flow.clear_spawn(p,car.span,direction))
	assert(not flow.clear_spawn(p,car.span))
	assert(not flow.clear_spawn(p+direction*.10,car.span,direction))
	assert(not flow.clear_spawn(p+side*.6,car.span,direction))
	assert(not flow.clear_spawn(p,car.span,-direction))
	assert(not flow.clear_spawn(p,car.span,side))
	if driver:city.car.speed=.5
	else:peer.halted=false
	assert(not flow.clear_spawn(p,car.span,direction))
	if driver:city.car.speed=0.
	else:peer.halted=true
	flow.cars[car.id]=car
	flow.cars[tail.id]=tail
	var initial:float=car.d
	for frame in range(joined,ceili((pool.there/path.speed+20.)*20.)):
		if frame==30:
			# Leave the vehicle stopped for the same 1.5 s on the server.
			await create_timer(1.5-joined*.05).timeout
			await report("clear",shoulder if driver else foot)
		if missed and frame==30+release_ticks:
			await report("refresh",shoulder if driver else foot)
			peer=city.peers.others.values()[0]
			print("Refreshed after missed clearance")
		if held_report and frame==30+release_ticks:
			city.peers.sync(held_report)
			held_report=[]
			peer=city.peers.others.values()[0]
		if frame%2==0:flow.serve(job,clock,.1)
		if not car.has("crew"):break
		assert(car.crew==job.name)
		# The driver runs at 60 Hz. The observer alternates short
		# and long frames, occasionally losing a whole 50 ms.
		var frames:int=1 if not varied else 3 if driver else [6,4,5,7,1,8,6][frame%7]
		var dt:=.05/float(frames)
		for substep in frames:
			city.peers.advance(peer,dt,Time.get_ticks_msec()*.001)
			flow.reserve()
			flow.advance(car,[],dt)
			flow.advance(tail,[],dt)
			flow.time+=dt
		distance.append(fposmod(car.d-initial,path.length))
		following.append(fposmod(tail.d-behind,path.length))
		if frame<30 or held_report or (not driver and missed and frame<30+release_ticks):assert(car.point.distance_to(p)<.01,"Queue crossed the driver")
		if frame==29:assert(following.back()>.5 and tail.speed<.01,"Following car did not wait behind the carpool")
		clock+=.05
	assert(not car.has("crew") and job.delay>.5,"Passenger left before the end of the queue")
	assert(following.back()>10.,"Following car remained blocked")
	var last:Vector2=car.point
	var curb:=true
	while clock<job.arrival+job.delay:
		var pedestrian:=People.at_time(job,clock)
		assert(pedestrian and last.distance_to(pedestrian.point)<(7.5 if curb else .35),"Worker jumped to host")
		curb=false
		last=pedestrian.point
		clock+=.1
	var door:=People.at_time(job,job.arrival+job.delay)
	assert(not curb and door.point.distance_to(job.path[-1])<.02 and last.distance_to(door.point)<.35)
	assert(not held_report)
	write(role+"-result.json",{"names":names,"worker":job.name,"delay":job.delay,"distance":distance,
		"following":following,"arrival":job.arrival,"speed":path.speed})
	city.queue_free()
	await process_frame
	await process_frame
	quit(0)

extends RefCounted
## Local pedestrian trips use the shared city clock. They never reserve
## a table, occupy a player seat, or generate synthetic server activity.
const Routes=preload("res://scripts/city_walk_routes.gd")
const Residents=preload("res://scripts/city_residents.gd")
const Traffic=preload("res://scripts/city_traffic.gd")
const People=preload("res://scripts/street_players.gd")
const Appearance=preload("res://runtime3d/appearance.gd")
const Retirement=preload("res://scripts/worker_retirement.gd")
const RANGE:float=Routes.RANGE
const INTERVAL:=.1
const UNSET:=Vector2i(-999,-999)

# Each worker gets a private graph and home records. The terrain creates a
# fresh survey per region; its roads, shore and paving are read-only after
# configuration. No street node or live pedestrian is accessed by this job.
class Visits:
	var tile:Vector2i
	var survey:Routes.Terrain.Survey
	var homes:Array[Array]=[]
	var request:Dictionary={}
	var planned:Dictionary={}
	var paths:Dictionary={}
	var task:=-1

	func run() -> void:
		var planner:=Routes.new()
		var center:Vector2=(Vector2(tile)+Vector2.ONE*.5)*Routes.Terrain.PITCH
		if request:planned=planner.solve(survey,request,96)
		if not homes:return
		if not request or center.distance_to(request.door)>125.:
			planner=Routes.new()
			planner.build_network(survey,center,365.)
		for page in homes:
			var visits:=planner.visits(page)
			for id:String in visits:
				paths[id]=planner.visit_journey(id+"/visit",visits[id])

# Only local pedestrians follow a known set of pavement and restaurant
# routes. Networked players can be anywhere, including apartment stairs.
class Pedestrians extends People:
	var check_rear:=false
	var eye:=Vector3.ZERO
	var back:=Vector3.ZERO
	var next_back:=Vector3.ZERO
	var admissions:=0

	func prioritize(at:Vector2,forward:Vector2) -> void:
		# One resident at a time. Give a nearby pedestrian on the walk
		# ahead priority over distant arrivals at the edge of the page.
		# Every fourth start drains the oldest request even on a fast turn.
		if job or queue.size()<2:return
		admissions=(admissions+1)%4
		if not admissions:return
		var chosen:=0
		var best:=INF
		for i in queue.size():
			var person:Dictionary=others.get(queue[i],{})
			if not person:continue
			var delta:Vector2=person.point-at
			var score:=delta.length_squared()
			if score>25. and delta.dot(forward)<0.:score+=625.
			if score<best:
				best=score
				chosen=i
		if chosen:queue.push_front(queue.pop_at(chosen))

	func start(g:Dictionary) -> void:
		super.start(g)
		# Decode the selected outfit in one background task. Installation
		# and rig attachment still advance one slice per rendered frame.
		if job.has("import"):job.import.prefetch(renderer())

	func animate(dt:float) -> void:
		if departed or not is_instance_valid(street):return
		# A cabin can see behind itself in the mirrors. Keep all poses
		# during driving, seat transitions and special camera views.
		check_rear=street.camera and not street.driving() and not street.current_seat() and not street.exit_motion and not street.furniture.active()
		if check_rear:
			var camera:Camera3D=street.camera
			eye=camera.position
			back=camera.basis.z
			# The walking camera updates later in this same frame.
			next_back=Basis.from_euler(Vector3(street.tilt,street.aim,0.)).z
		if not job and queue.size()>1:
			prioritize(street.player,Vector2.UP.rotated(-street.aim) if check_rear else Vector2.ZERO)
		super.animate(dt)

	func foot_surface(point:Vector2,height:float) -> float:
		# Home walks stop outside on the porch. Use the same terrain
		# triangle as floor_at, without testing every apartment stair.
		var district=street.district
		if district.plan.restaurant_bounds.has_point(point):
			return street.surface_at(point,height)
		return district.ground.height_at(point)

	func pose_needed(g:Dictionary,gap:float) -> bool:
		if gap<30. or not check_rear:return true
		# Keep a wide margin for shadows and turns. Never pause motion,
		# stride or the due timer. The first frame back in view writes
		# the pose for the current step, even on an instant about-face.
		var offset:Vector3=g.node.position-eye
		return offset.dot(back)<10. or offset.dot(next_back)<10.

var people:=Pedestrians.new()
var city
var paths:={}
var commutes:Array[Dictionary]=[]
var errands:={}
var pending:Visits
var venue:=""
var building:=0
var block:=UNSET
var clock:=0.
var local_offset:=0.
var next:=0.
var visible:Array[Vector2]=[]

func setup(control) -> void:
	city=control
	city.add_child(people)
	people.watch_frontage(city)
	people.tree_exiting.connect(cancel_visits,CONNECT_ONE_SHOT)

func cancel_visits() -> void:
	if pending:Retirement.submit(pending,pending.task)
	pending=null

func sync(data:Dictionary) -> void:
	if not data.has("serverTime"):return
	var stamp:=float(data.serverTime)*.001
	clock=stamp if absf(stamp-clock)>.75 else lerpf(clock,stamp,.15)
	if data.has("clock"):local_offset=Residents.local_time(data.clock,stamp)-stamp

func obstacles() -> Array[Vector2]:
	return visible

static func journey(id:String,path:PackedVector2Array) -> Dictionary:
	return Routes.journey(id,path)

static func at_time(record:Dictionary,seconds:float) -> Dictionary:
	var path:PackedVector2Array=record.path
	var stops:PackedFloat32Array=record.stops
	var travel:float=record.length/record.speed
	var inbound:bool
	var progress:float
	if record.has("work"):
		var leg:=Residents.progress(record,seconds)
		if not leg:return {}
		inbound=leg.inbound
		progress=leg.seconds
	else:
		var time:=fposmod(seconds+record.offset-record.delay,2.*(travel+record.pause))
		inbound=time<=travel+record.pause
		progress=clampf(time if inbound else 2.*travel+record.pause-time,0.,travel)
	var distance:float=progress*record.speed
	var index:=clampi(stops.bsearch(distance),1,stops.size()-1)
	var a:=path[index-1]
	var b:=path[index]
	var facing:=a.direction_to(b)*(1. if inbound else -1.)
	var p:=a.move_toward(b,maxf(0.,distance-stops[index-1]))
	# Keep right on long sidewalks and zebra crossings. Taper back onto
	# the path centre for the narrower porches, gates and turns.
	if a.distance_to(b)>=12.:
		p-=facing.orthogonal()*.4*smoothstep(0.,1.65,minf(p.distance_to(a),p.distance_to(b)))
	elif record.has("lanes"):
		var lanes:PackedVector2Array=record.lanes
		var portion:=clampf((distance-stops[index-1])/maxf(.001,stops[index]-stops[index-1]),0.,1.)
		p+=lanes[index-1].lerp(lanes[index],portion)*(1. if inbound else -1.)
	return {"point":p,"yaw":-Vector2.UP.angle_to(facing),"inbound":inbound,
		"start":a if inbound else b,"end":b if inbound else a}

func destinations() -> void:
	var street=city.district
	var tile:=Routes.Terrain.tile_at(city.player)
	var request:={}
	if street.trip.restaurantId!=venue or building!=street.dining.get_instance_id():
		cancel_visits()
		building=street.dining.get_instance_id()
		venue=street.trip.restaurantId
		paths.clear()
		commutes.clear()
		block=UNSET
		request=Routes.capture(street)
	neighborhood(street,tile,request)

func _publish_routes(street,planned:Dictionary) -> void:
	# Only install commuters for the current venue. Traffic, including
	# the decision to board a carpool, stays on the live street.
	for key:String in planned:
		if paths.size()>=5:break
		paths[key]=journey(venue+"/"+key,planned[key])
	for resident in Residents.shifts(street.region,venue,street.trip.room,planned):
		var commute:=journey(resident.id,planned[resident.home]).merged(resident)
		if street.trip.room.get("residents") and city.traffic:
			var pool:Dictionary=city.traffic.carpool(commute)
			if pool:commute.pool=pool
		commutes.append(commute)

func neighborhood(street,tile:Vector2i,request:Dictionary={}) -> void:
	# Keep walking the last routes until the entire replacement is ready.
	# Coalesce rapid turns and teleports to one outstanding job. A stale
	# result can never replace the active block, even on a same-frame U-turn.
	if pending:
		if not WorkerThreadPool.is_task_completed(pending.task):return
		WorkerThreadPool.wait_for_task_completion(pending.task)
		# A different venue cancels the full request. Moving to another
		# tile at the same venue invalidates only the local errands.
		if pending.planned:_publish_routes(street,pending.planned)
		if pending.tile==tile:
			var next_errands:={}
			for id:String in pending.paths:
				next_errands[id]=errands[id] if errands.has(id) else pending.paths[id]
			errands=next_errands
			block=tile
		pending=null
	if tile==block:return
	pending=Visits.new()
	pending.tile=tile
	pending.survey=street.ground.survey
	pending.request=request
	for z in range(tile.y-1,tile.y+2):
		for x in range(tile.x-1,tile.x+2):
			var key:=Vector2i(x,z)
			if not street.origins.has(key):continue
			var homes:=[]
			# Home paths use scalar frontage data only. Do not duplicate
			# nested plans or allow changes to a deed during a walk search.
			for lot:Dictionary in street.origins[key]:
				if lot.model!="plot":homes.append(lot.duplicate())
			if homes:pending.homes.append(homes)
	pending.task=WorkerThreadPool.add_task(pending.run,false,"Neighbourhood walks")

func waiting(stop:Dictionary) -> bool:
	var traffic=city.get("traffic")
	if not traffic:return false
	var a:Vector2=stop.start
	var b:Vector2=stop.end
	if a.distance_to(b)<12. or city.district.ground.road_distance((a+b)*.5)>.05:return false
	var curb:Vector2=a.move_toward(b,a.distance_to(b)*.5-6.7)
	return absf((curb-stop.point).dot(a.direction_to(b)))<.24 and traffic.approaching(curb,1.2)

func vehicle_blocks(point:Vector2) -> bool:
	if city.car and city.car.blocks(point):return true
	var peers=city.get("peers")
	if not peers:return false
	# Match the clearance in CityVehicle.blocks for a car seen by a bystander.
	for key in peers.others:
		var peer:Dictionary=peers.others[key]
		if peer.mode!="car" or not peer.has("size"):continue
		var center:=Traffic.obstacle_point(peer)
		if point.distance_squared_to(center)>64.:continue
		var offset:Vector2=(point-center).rotated(Traffic.obstacle_yaw(peer)).abs()
		if offset.x<peer.size.x*.5+.3 and offset.y<peer.size.z*.5+.3:return true
	return false

func update(record:Dictionary,rows:Array,span:float) -> void:
	var worker:=record.has("work")
	var seconds:=clock+local_offset if worker else clock
	var street=city.district
	if worker:
		if street.observer:
			for slot in street.observer.occupants.get("frame",{}).get("dutySlots",[]):
				if slot.get("npc",{}).get("name")==record.name:
					if record.has("pool"):city.traffic.end_service(record)
					return
		if record.has("pool"):
			city.traffic.serve(record,seconds,span)
			# The car carries this identity between the two curb stops.
			var leg:=Residents.commute(record,seconds)
			if leg.phase>=2. and leg.phase<leg.duration+4.:return
	var location:=at_time(record,seconds)
	if not location:
		record.delay=0.
		return
	var p:Vector2=location.point
	if p.distance_squared_to(city.player)>RANGE*RANGE:return
	var near_door:bool=p.distance_squared_to(street.service_door)<2.9
	if near_door and not street.trip.room.layout.has("site"):street.dining.lobby.hold=.42
	var indoors:bool=street.plan.restaurant_bounds.has_point(p)
	var blocked:bool=not indoors and not near_door and not street.clear_at(p,p,.25)
	if waiting(location) or blocked or vehicle_blocks(p):
		record.delay+=span
		if not people.others.has(record.id):return
		location=at_time(record,seconds)
		if not location:return
		p=location.point
	elif record.delay>0. and not record.has("pool"):
		record.delay=maxf(0.,record.delay-span*.12)
	var row:={"id":record.id,"x":p.x,"z":p.y,"y":street.street_level if indoors else street.ground.height_at(p),"yaw":location.yaw}
	if worker:
		row.name=record.name+"   ·   "+(record.workplace if location.inbound else "Heading home")
	if not people.others.has(record.id):
		row.look={"creator":Appearance.employee(record.get("identity",record.id),record.role) if worker else Appearance.visitor(record.id,record.offset%8)}
	rows.append(row)
	visible.append(p)

func step(dt:float) -> void:
	clock+=dt
	next-=dt
	if next<=0.:
		var span:=INTERVAL-next
		next=INTERVAL
		destinations()
		visible.clear()
		var rows:=[]
		for record:Dictionary in paths.values():update(record,rows,span)
		# Routes in a neighbouring page often never approach the player.
		# Skip even the pose lookup for those visits. Worker shifts and
		# traffic continue on the shared clock regardless of distance.
		for record:Dictionary in errands.values():
			if record.reach.has_point(city.player):update(record,rows,span)
		var street=city.district
		if street.trip.room.restaurant.get("isNpc",false) or street.plan.restaurant.get("serving",false):
			for record in commutes:update(record,rows,span)
		people.sync(rows)
		# Identify only a nearby commuter in the player's line of sight.
		# Reuse the depth-tested street label so walls hide the name.
		for record in commutes:
			var g:Dictionary=people.others.get(record.id,{})
			if not g or not g.has("body"):continue
			var delta:Vector2=g.point-city.player
			g.tag.visible=delta.length_squared()<16. and Vector2.UP.rotated(-city.aim).dot(delta.normalized())>.97
	people.animate(dt)

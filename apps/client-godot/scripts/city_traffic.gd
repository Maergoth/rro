extends Node
## Each directed road belongs to one closed circuit. Cars are located by
## server time until they approach us, then yield to live local obstacles.
## Neither the cars nor their model imports are part of saved parking.
const Terrain=preload("res://scripts/city_terrain.gd")
const Vehicle=preload("res://scripts/city_vehicle.gd")
const Activity=preload("res://scripts/commute_activity.gd")
const Residents=preload("res://scripts/city_residents.gd")
const Art=preload("res://scripts/vehicle_art.gd")
const Look=preload("res://runtime3d/look_render.gd")
const ArtImport=Look.ArtImport
const RADIUS:=205.
const LANE:=1.95
const TURN:=5.
# Adjacent turns whose stop and exit zones overlap must be taken together.
const SHARED_TURN:=8.+9.
var gates:=PackedByteArray()
const CATCHMENT:=128. # Density sampling only, independent of lane geometry.
const GAP_RADIUS:=20.
# Four neighbouring cells around the nearest grid corner cover at least
# 24m in every direction, including the exact 20m car_gap boundary.
const TRAFFIC_CELL:=48.
const NEIGHBOURS:=[Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]
var city
var survey:Terrain.Survey
var paths:Array[Circuit]=[]
var starts:=PackedFloat64Array()
var ends:=PackedFloat64Array()
var following:=PackedInt32Array()
var offsets:=PackedFloat32Array()
var households:={}
var venues:={}
var side:=1
var cars:={}
const Junction=preload("res://scripts/city_junction.gd")
var lights:=Vector2(-1.,-1.)
var junctions:={}
var junction_exits:={}
var fleet:Array[Dictionary]=[]
var templates:={}
var imports:=0
var reused:=0
var time:=0.
var refresh:=0.
var pending:ArtImport
var task:=-1
var loading:Dictionary

# Average demand over real route length so a winding road with many
# vertices does not attract more traffic than a straight one.
static func catchments(project:Dictionary) -> Dictionary:
	var demand:={}
	for lot in project.get("ordinary",[]):
		var weight:=3 if lot.get("model")=="studio" else 0 if lot.get("model")=="plot" else 1
		if weight==0:continue
		var key:=Vector2i((Vector2(lot.x,lot.z)/CATCHMENT).floor())
		for corner:Vector2i in [key,key+Vector2i.RIGHT,key+Vector2i.DOWN,key+Vector2i.ONE]:
			demand[corner]=int(demand.get(corner,0))+weight
	return demand

class Circuit:
	var points:=PackedVector2Array()
	var marks:=PackedFloat64Array()
	var length:=0.
	var spacing:float
	var speed:float
	var count:int
	var seed:int
	var population:float
	var workplace:bool
	var peak_spacing:float
	var crossings:=PackedVector2Array()
	var approaches:=PackedFloat64Array()
	var stops:=PackedFloat32Array()
	var controls:=PackedInt32Array()

	func rule(d:float) -> int:
		if not controls:return -1
		var i:int=approaches.bsearch(d)
		return controls[0 if i==approaches.size() else i]

	func stop_line(d:float) -> float:
		if not stops:return 11.
		var i:int=approaches.bsearch(d)
		return stops[0 if i==stops.size() else i]

	func append(p:Vector2,weight:=1.) -> void:
		if points:
			var step:float=points[-1].distance_to(p)
			if step<.0001:return
			length+=step*weight
		points.append(p)
		marks.append(length)

	func next_crossing(d:float) -> Vector2:
		if not approaches:return Vector2.INF
		var i:int=approaches.bsearch(d)
		return crossings[0 if i==approaches.size() else i]

	func share(hour:float,rush:bool) -> float:
		var volume:=Activity.local_density(population,hour).x
		if workplace and rush:volume=mini(12,volume+2)
		return minf(1.,peak_spacing/(120.+(12-volume)*21.))
	func sample(distance:float) -> Vector2:
		var d:=fposmod(distance,length)
		var i:=maxi(1,marks.bsearch(d))
		return points[i-1].lerp(points[i],inverse_lerp(marks[i-1],marks[i],d))

	func heading(distance:float) -> Vector2:
		return sample(distance-.95).direction_to(sample(distance+.95))

func setup(play) -> void:
	city=play
	var region:String=city.district.region
	var stock:=Activity.new()
	stock.rng.seed=hash(region)
	stock.choose_fleet()
	fleet=stock.fleet
	stock.free()
	side=-1 if region.begins_with("gb-") or region.begins_with("jp-") else 1
	survey=city.district.ground.survey
	households=catchments(city.district.project)
	for walk:Dictionary in city.district.project.get("walks",[]):
		if not walk.get("built",true):continue
		var gate:Array=walk.access.driveway
		venues[Vector2i((Vector2(gate[0],gate[1])/CATCHMENT).round())]=true
	var count:=survey.edges.size()*2
	paths.resize(count)
	starts.resize(count)
	ends.resize(count)
	offsets.resize(count)
	gates.resize(survey.nodes.size())
	following.resize(count)
	following.fill(-1)

func sync_time(ms:int) -> void:
	if ms<=0:return
	var server:=float(ms)*.001
	time=server if not time or absf(server-time)>4. else lerpf(time,server,.15)

# A lane is twice its edge ID plus the direction bit. At each intersection
# pair every incoming arm to one outgoing arm, in local driving order.
# Even T junctions, roundabouts, bends and cul-de-sacs form closed routes.
func next_lane(lane:int) -> int:
	if following[lane]!=-1:return following[lane]
	var node:int=survey.edges[lane>>1][1-(lane&1)]
	var arms:Array[Vector2]=[]
	for edge:int in survey.incident[node]:
		var pair:Array=survey.edges[edge]
		var reverse:=int(pair[1]==node)
		var dir:=survey.nodes[pair[1-reverse]]-survey.nodes[node]
		arms.append(Vector2(dir.angle(),edge*2+reverse))
	# At a tight two-arm bend an approaching driver's straight clearance
	# check can see oncoming traffic across the curve. Let one pass first.
	var sharp:=arms.size()==2 and cos(arms[0].x-arms[1].x)>-.6
	gates[node]=int(arms.size()>=3 or sharp)
	arms.sort()
	for i in arms.size():
		following[int(arms[i].y)^1]=int(arms[posmod(i-side,arms.size())].y)
	return following[lane]

func lane_offset(lane:int) -> float:
	if offsets[lane]>0.:return offsets[lane]
	# The two mapped halves of a boulevard can be only six metres
	# apart. Keep the inner lanes clear of each other on those stretches.
	var edge:=lane>>1
	var pair:Array=survey.edges[edge]
	var a:=survey.nodes[pair[0]]
	var b:=survey.nodes[pair[1]]
	var mid:=(a+b)*.5
	var axis:=a.direction_to(b)
	offsets[edge*2]=LANE
	offsets[edge*2+1]=LANE
	for id:int in survey.streets.get(survey.page(mid),[]):
		if id==edge:continue
		var other:Array=survey.edges[id]
		var c:=survey.nodes[other[0]]
		var d:=survey.nodes[other[1]]
		if absf(axis.dot(c.direction_to(d)))<.98:continue
		if axis.dot(c-mid)*axis.dot(d-mid)>0.:continue
		var across:=axis.cross(Geometry2D.get_closest_point_to_segment(mid,c,d)-mid)*side
		var inner:=edge*2+int(across<0.)
		offsets[inner]=clampf((absf(across)-3.2)*.5,1.1,offsets[inner])
	return offsets[lane]

func circuit(lane:int) -> Circuit:
	if paths[lane]:return paths[lane]
	# Canonical starting arm makes the clock phase independent of which
	# street a client approached first. Build only nearby circuits.
	var first:=lane
	var i:=next_lane(lane)
	while i!=lane:
		first=mini(first,i)
		i=next_lane(i)
	var path:=Circuit.new()
	path.seed=hash([city.district.region,first])
	var demand:=0.
	var length:=0.
	i=first
	while not paths[i]:
		paths[i]=path
		starts[i]=path.length
		var pair:Array=survey.edges[i>>1]
		var start:=survey.nodes[pair[i&1]]
		var node:int=pair[1-(i&1)]
		var dest:=survey.nodes[node]
		var forward:=start.direction_to(dest)
		var offset:Vector2=-forward.orthogonal()*side*lane_offset(i)
		var distance:=start.distance_to(dest)
		length+=distance
		var catchment:=Vector2i((start.lerp(dest,.5)/CATCHMENT).round())
		demand+=distance*lerpf(.28,1.,smoothstep(0.,90.,float(households.get(catchment,0))))
		if venues.has(catchment):path.workplace=true
		var trim:=minf(TURN,distance*.32)
		if not path.points:path.append(start+forward*trim+offset)
		var a:=dest-forward*trim+offset
		path.append(a)
		if gates[node]:
			var control:=Junction.approach(survey,i>>1,1-(i&1),side)
			path.controls.append(control.get("group",Junction.FREE))
			path.crossings.append(dest)
			path.approaches.append(path.length)
			# A longer stop line needs enough room behind it to clear the
			# preceding turn. Short junction pairs share the original gate.
			var marks:=survey.markings[i>>1]
			var zebra:=distance-marks.w if (i&1)==0 else marks.z
			path.stops.append(control.get("line",18. if distance>=42. and absf(zebra-13.)<.2 else clampf(distance-9.25,8.,11.)))
		var out:=following[i]
		var target:=survey.nodes[survey.edges[out>>1][1-(out&1)]]
		var next:=dest.direction_to(target)
		var exit_trim:=minf(TURN,dest.distance_to(target)*.32)
		var b:=dest+next*exit_trim-next.orthogonal()*side*lane_offset(out)
		var turn:=absf(forward.angle_to(next))
		if turn<.04:path.append(b)
		else:
			# Leave space for short approaches on either side of a bend.
			# Weighted marks slow the car in turns without changing its phase.
			var reverse:=turn>2.65
			var u:=a+forward*(2.6 if reverse else trim*.84)
			var v:=b-next*(2.6 if reverse else exit_trim*.84)
			var steps:=clampi(ceili(turn*5.),3,12)
			var weight:=lerpf(1.,3.,turn/PI)
			for j in range(1,steps+1):
				path.append(a.bezier_interpolate(u,v,b,float(j)/steps),weight)
		ends[i]=path.length
		i=out
	path.speed=8.+(path.seed%23)*.1
	path.population=demand/length
	var peak:=Activity.local_density(path.population,8.).x
	if path.workplace:peak=mini(12,peak+2)
	path.peak_spacing=120.+(12-peak)*21.
	# A small traffic island shouldn't get a guaranteed car of its own.
	var expected:=length/path.peak_spacing
	path.count=0 if length<48. else floori(expected+float(path.seed%997)/997.)
	if path.count:path.spacing=path.length/path.count
	return path

# Find two points on this worker's real sidewalk route that are served by
# the same directed lane circuit on the pedestrian's side of the street.
# Trim away bends, junctions and marked crossings. The return must be
# possible as well, with no backwards travel or cut across a median.
func carpool(record:Dictionary) -> Dictionary:
	var best:={}
	var saving:=18.
	var seen:={}
	var road:PackedVector2Array=record.path
	for i in range(2,road.size()-1):
		var p:=road[i]
		var near:=survey.nearest_road(p)
		if near.edge<0 or absf(near.distance-8.25)>.12:continue
		var edge:int=near.edge
		var dir:Vector2=near.direction
		var reverse:=int(dir.cross(p-near.pos)*side<0.)
		var lane:=2*edge+reverse
		var pair:Array=survey.edges[edge]
		var a:=survey.nodes[pair[reverse]]
		var b:=survey.nodes[pair[1-reverse]]
		var along:=a.distance_to(near.pos)
		if along<10. or b.distance_to(near.pos)<10.:continue
		var offset:=survey.nodes[pair[0]].distance_to(near.pos)
		var paint:=survey.markings[edge]
		if absf(offset-paint.z)<5. or absf(offset-paint.w)<5.:continue
		var path:=circuit(lane)
		if path.length>1550.:continue
		var mark:=starts[lane]+along-TURN
		if path.sample(mark).distance_to(p)>7.3:continue
		if not seen.has(path):
			seen[path]={"mark":mark,"index":i}
			continue
		var home:Dictionary=seen[path]
		var meters:float=record.stops[i]-record.stops[home.index]
		var there:=fposmod(mark-home.mark,path.length)
		var back:=path.length-there
		if minf(there,back)<35. or meters<60.:continue
		var saved:float=meters/record.speed-maxf(there,back)/path.speed-4.
		if saved<=saving:continue
		saving=saved
		best={"path":path,"home":home.mark,"work":mark,"there":there,"back":back,
			"first":record.stops[home.index]/record.speed,"last":record.stops[i]/record.speed}
	return best

# A passing car picks up and drops at a measured pair of points. Keep the
# same traffic and turn reservations, including delays imposed by a queue.
func serve(record:Dictionary,seconds:float,span:float) -> void:
	var leg:=Residents.commute(record,seconds)
	var phase:float=leg.phase
	var duration:float=leg.duration
	if phase< -24. or phase>=duration+4.:
		end_service(record)
		return
	var path:Circuit=record.pool.path
	var key:=Vector2i(hash(record.identity),-1)
	var car:Dictionary=cars.get(key,{})
	var progress:=clampf(phase-2.,0.,duration) if phase>=0. else phase
	if not car:
		var d:=fposmod(leg.pickup+progress*path.speed,path.length)
		var p:=path.sample(d)
		if p.distance_to(city.player)>RADIUS:return
		var spec:Dictionary=fleet[hash(record.identity)%fleet.size()]
		var size:=Vector2(spec.length,spec.width)
		var pace:=path.speed
		if not clear_spawn(p,size,path.heading(d)):
			# A late observer can see a scheduled position inside the
			# driver. Recover only the unambiguous same-lane queue pose.
			var behind:=queue_offset(p,path.heading(d),size)
			if behind<=0. or behind>progress*path.speed:
				if phase>=0.:record.delay+=span
				return
			d=fposmod(d-behind,path.length)
			p=path.sample(d)
			if not clear_spawn(p,size,path.heading(d)):
				record.delay+=span
				return
			pace=0.
		car={"id":key,"path":path,"spec":spec,"span":size,"d":d,"point":p,
			"dir":path.heading(d),"pace":pace,"speed":pace,"phase":0.,
			"braking":false,"brake_hold":0.}
		cars[key]=car
	if car.path!=path:return
	var boarding:=phase<2.
	var stop:=fposmod(leg.pickup+(0. if boarding else leg.distance),path.length)
	var remaining:=fposmod(stop-car.d,path.length)
	if path.length-remaining<.05:remaining=0.
	car.stop=remaining
	car.assignment=record.id
	car.until=time+span+.34
	if remaining>.05 and (phase>=0. if boarding else phase>=duration+2.):
		record.delay+=span
	car.crew=record.name if not boarding else ""
	if car.crew and car.has("node"):
		if not car.has("tag"):
			var label:=Label3D.new()
			label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			label.font_size=32
			label.fixed_size=true
			label.pixel_size=.0009
			label.outline_size=9
			label.position.y=2.3
			label.modulate=Color("c2f8f0")
			car.node.add_child(label)
			car.tag=label
		car.tag.text=record.name+"   ·   "+(record.workplace if leg.inbound else "Heading home")
		var delta:Vector2=car.point-city.player
		car.tag.visible=delta.length_squared()<100. and Vector2.UP.rotated(-city.aim).dot(delta.normalized())>.965

func end_service(record:Dictionary) -> void:
	var key:=Vector2i(hash(record.identity),-1)
	var car:Dictionary=cars.get(key,{})
	if car.get("assignment")==record.id:release_seat(car)

static func release_seat(car:Dictionary) -> void:
	car.erase("stop")
	car.erase("assignment")
	car.erase("crew")
	if car.has("tag"):car.tag.hide()

func populate(at:Vector2) -> void:
	var clock:Dictionary=city.district.clock
	var hour:=Residents.local_time(clock,time)/3600.
	var rush:bool=clock.get("rush",false)
	for id in cars.keys():
		var car:Dictionary=cars[id]
		if at.distance_to(car.point)<=RADIUS+45.:continue
		if car.has("node"):city.district.retire_visual(car.node)
		cars.erase(id)
	# Only evaluate slots whose current edge can be within the visible
	# neighbourhood. Remote districts have no active agents or timers.
	for edge:int in survey.edges_near(at,RADIUS+TURN+LANE):
		for lane in range(edge*2,edge*2+2):
			var path:=circuit(lane)
			if not path.count:continue
			var phase:=fposmod(time*path.speed+path.seed,path.length)
			var first:=ceili((starts[lane]-phase)/path.spacing)
			for slot in range(first,ceili((ends[lane]-phase)/path.spacing)):
				var id:=Vector2i(path.seed,posmod(slot,path.count))
				if cars.has(id):continue
				# Daily demand admits a stable subset of the peak timetable.
				# Already visible cars keep their position through a rush change.
				if float(hash([id,"demand"])%10000)*.0001>=path.share(hour,rush):continue
				var d:=phase+slot*path.spacing
				var p:=path.sample(d)
				if p.distance_to(at)>RADIUS:continue
				# Cars entering the simulation must join a queue before the
				# stop line. Inserting one inside a reserved turn can put two
				# drivers nose to nose with no way to yield.
				var link:Array=survey.edges[edge]
				if gates[link[lane&1]] and p.distance_squared_to(survey.nodes[link[lane&1]])<100.:continue
				if gates[link[1-(lane&1)]] and p.distance_squared_to(survey.nodes[link[1-(lane&1)]])<324.:continue
				var spec:Dictionary=fleet[hash(id)%fleet.size()]
				var span:=Vector2(spec.length,spec.width)
				if not clear_spawn(p,span):continue
				cars[id]={"id":id,"path":path,"spec":spec,"span":span,"d":d,"point":p,
					"dir":path.heading(d),"pace":path.speed,"speed":path.speed,"phase":0.,
					"braking":false,"brake_hold":0.}

# A parked or stopped driver's reported footprint is final for this
# packet. Using the smoothing tail of their model holds up only the
# bystander's queue after the driver has cleared the lane.
static func obstacle_point(peer:Dictionary) -> Vector2:
	return peer.target if peer.get("halted",false) else peer.point

static func obstacle_yaw(peer:Dictionary) -> float:
	return peer.yaw if peer.get("halted",false) else peer.heading

# A scheduled carpool may already be waiting at the bumper of a
# stopped driver when an observer joins. Only allow that same-lane
# pose if a plane perpendicular to the lane separates both bodies.
# Project both dimensions of the other car in case it is slightly turned.
static func queued_behind(delta:Vector2,heading:Vector2,span:Vector2,other:Vector2,size:Vector2) -> bool:
	var alignment:=heading.dot(other)
	if alignment<.98 or absf(delta.cross(heading))>.45:return false
	var rear:float=(size.x*alignment+size.y*absf(heading.cross(other)))*.5
	return delta.dot(heading)>=span.x*.5+rear+.10

static func rear_offset(delta:Vector2,heading:Vector2,span:Vector2,other:Vector2,size:Vector2) -> float:
	# Full length along an almost parallel lane, with a 15 cm gap.
	if heading.dot(other)<.98 or absf(delta.cross(heading))>.45:return 0.
	var along:=delta.dot(heading)
	var half:=(span.x+size.x)*.5
	if along<0. or along>=half:return 0.
	return half+.15-along

func queue_offset(p:Vector2,heading:Vector2,span:Vector2) -> float:
	if city.car and city.car.driver and absf(city.car.speed)<=.05:
		var offset:=rear_offset(city.car.center-p,heading,span,city.car.direction(),city.car.size)
		if offset>0.:return offset
	for g:Dictionary in city.peers.others.values():
		if g.mode=="car" and g.get("halted",false) and g.has("size"):
			var shift:=rear_offset(obstacle_point(g)-p,heading,span,Vector2.UP.rotated(-obstacle_yaw(g)),Vector2(g.size.z,g.size.x))
			if shift>0.:return shift
	return 0.

func clear_spawn(p:Vector2,span:Vector2,heading:=Vector2.ZERO) -> bool:
	var radius_squared:=(span.x+1.)*(span.x+1.)
	var driver:bool=city.car and city.car.driver
	if (not driver or heading==Vector2.ZERO) and p.distance_squared_to(city.player)<radius_squared:return false
	if city.car and p.distance_squared_to(city.car.center)<radius_squared:
		if not driver or absf(city.car.speed)>.05 or not queued_behind(city.car.center-p,heading,span,city.car.direction(),city.car.size):return false
	# The observer must leave the same gap as the driver when admitting a car.
	var peers=city.get("peers")
	if peers:
		for key in peers.others:
			var peer:Dictionary=peers.others[key]
			if peer.mode not in ["foot","car"]:continue
			var delta:=obstacle_point(peer)-p
			if delta.length_squared()>=radius_squared:continue
			if peer.mode!="car" or not peer.get("halted",false) or not peer.has("size"):return false
			if not queued_behind(delta,heading,span,Vector2.UP.rotated(-obstacle_yaw(peer)),Vector2(peer.size.z,peer.size.x)):return false
	for key in cars:
		if p.distance_squared_to(cars[key].point)<radius_squared:return false
	return true

func build_step() -> void:
	if task<0:
		var nearest:=INF
		for car:Dictionary in cars.values():
			if car.has("node"):continue
			var dist:float=city.player.distance_squared_to(car.point)
			if dist<nearest:
				nearest=dist
				loading=car
		if not loading:return
		var path:=Art.path(loading.spec.code,loading.spec.trim)
		if templates.has(Look.vehicle_key(path,loading.spec.trim)):
			reused+=1
		else:
			pending=ArtImport.new(path)
			task=WorkerThreadPool.add_task(pending.parse,false,"City traffic")
			imports+=1
	if task>=0:
		if not WorkerThreadPool.is_task_completed(task):return
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
	var car:=loading
	loading={}
	if not is_same(cars.get(car.id),car):
		pending=null
		return
	var renderer=city.peers.renderer()
	var root:=Node3D.new()
	var model:=Art.instance(renderer,car.spec.code,car.spec.trim,pending,hash(car.id),templates)
	pending=null
	model.rotation.y=PI*.5
	model.position.y=.027
	root.add_child(model)
	Art.contact(model,car.span,-.011)
	car.node=root
	car.paint=renderer.contours.back()
	car.wheels=model.find_children("wheel*","Node3D",true,false)
	car.radius=car.wheels[0].position.y if car.wheels else .33
	city.peers.tint()
	city.district.add_child(root)
	car.contacts=[Terrain.Contact.new(),Terrain.Contact.new(),Terrain.Contact.new(),Terrain.Contact.new()]
	Vehicle.ground_car(root,city.district.ground,car.point,car.dir,car.span,car.contacts)

func _exit_tree() -> void:
	if task>=0:preload("res://scripts/worker_retirement.gd").submit(pending,task)

func tick(dt:float) -> void:
	time+=dt
	var phase:=Vector2(Junction.phase(time,0),Junction.phase(time,1))
	if phase!=lights:
		lights=phase
		if city.district.get("paint"):city.district.paint.set_shader_parameter("signal_phase",lights)
	refresh-=dt
	if refresh<=0.:
		populate(city.player)
		refresh=.33
	build_step()
	var walkers=city.get("walkers")
	var people:Array=walkers.obstacles().duplicate() if walkers else []
	if not city.car or not city.car.driver:people.append(city.player)
	for g:Dictionary in city.peers.others.values():
		if g.mode=="foot":people.append(g.point)
	reserve()
	var active:=cars.values()
	var cells:=traffic_cells(active)
	for car:Dictionary in active:
		advance(car,people,minf(dt,.12),cells)

static func traffic_cell(point:Vector2) -> Vector2i:
	return Vector2i((point/TRAFFIC_CELL).floor())

static func traffic_cells(active:Array) -> Dictionary:
	var cells:={}
	# Keep the short direct scan for a handful of vehicles on quiet roads.
	if active.size()<8:return cells
	for car:Dictionary in active:
		var cell:=traffic_cell(car.point)
		if not cells.has(cell):cells[cell]=[]
		cells[cell].append(car)
	return cells

func traffic_gap(car:Dictionary,cells:Dictionary) -> float:
	var gap:=INF
	if not cells:
		for id in cars:
			var other:Dictionary=cars[id]
			if other.id!=car.id:gap=minf(gap,car_gap(car,other.point,other.dir,other.span))
		return gap
	var p:Vector2=car.point
	var first:=traffic_cell(p-Vector2.ONE*(TRAFFIC_CELL*.5))
	for offset:Vector2i in NEIGHBOURS:
		var key:=first+offset
		if not cells.has(key):continue
		for other:Dictionary in cells[key]:
			if other.id!=car.id:gap=minf(gap,car_gap(car,other.point,other.dir,other.span))
	return gap

func reserve() -> void:
	# A divided road can have two vertices just a few metres apart in
	# one intersection. Reserve it once or opposing turns can deadlock.
	for center:Vector2 in junctions.keys():
		var car:Dictionary=cars.get(junctions[center],{})
		# Keep both halves of a divided turn until the rear bumper has
		# cleared the final crossing, then release the intersection promptly.
		if car:
			var upcoming:Vector2=car.path.next_crossing(car.d)
			if upcoming.distance_squared_to(center)<SHARED_TURN*SHARED_TURN and car.point.distance_squared_to(upcoming)<(SHARED_TURN+TURN)*(SHARED_TURN+TURN) and car.dir.dot(upcoming-car.point)>0.:
				junction_exits[center]=upcoming
				continue
			var outward:Vector2=car.point-junction_exits.get(center,center)
			if outward.length_squared()<=81. or (outward.length_squared()<=324. and car.dir.dot(outward)<=0.):continue
		junctions.erase(center)
		junction_exits.erase(center)
	var next:={}
	for car:Dictionary in cars.values():
		var p:Vector2=car.point
		var center:Vector2=car.path.next_crossing(car.d)
		if center==Vector2.INF:continue
		var dist:=p.distance_to(center)
		var line:float=car.path.stop_line(car.d)
		if dist>line+7. or (dist>8. and car.dir.dot(center-p)<0.):
			car.erase("approach")
			continue
		# A pedestrian, another vehicle or a carpool stop can hold
		# the head of a queue outside the junction indefinitely.
		if dist>line+.3 and car.get("pace",1.)<.1:continue
		if car.get("approach")!=center:
			car.approach=center
			car.arrival=time
			car.erase("stopped_at")
		if reservation(center)!=Vector2.INF:continue
		var rule:int=car.path.rule(car.d)
		# Do not reserve a signal from a car-length back on the last
		# frame of green. Re-evaluate it as the bumper reaches the line.
		if rule in [0,1] and dist>line+.5:continue
		if Junction.must_wait(rule,time,dist-line,car.get("pace",0.),car):continue
		# At a busy four-way stop each queue stops before the zebra. Sorting those
		# nearly equal floats by distance repeatedly favours one lane. Give
		# the first arrival priority, after anyone inside the intersection.
		var priority:=dist
		if dist>=8. and dist<=line+1.:
			priority=8.+4./(1.+maxf(0.,time-float(car.arrival)))
		if not next.has(center) or priority<next[center].priority:next[center]={"priority":priority,"id":car.id}
	var order:=next.keys()
	order.sort_custom(func(a,b):return next[a].priority<next[b].priority)
	for center:Vector2 in order:
		if reservation(center)==Vector2.INF:junctions[center]=next[center].id

func reservation(center:Vector2) -> Vector2:
	if junctions.has(center):return center
	for held:Vector2 in junctions:
		if center.distance_squared_to(held)<SHARED_TURN*SHARED_TURN:return held
	return Vector2.INF

static func clearance(car:Dictionary,point:Vector2,margin:float) -> float:
	var to:Vector2=point-car.point
	var ahead:float=to.dot(car.dir)
	if ahead<=0. or ahead>19. or absf(to.cross(car.dir))>car.span.y*.5+margin:return INF
	return ahead-car.span.x*.5-margin-.7

func advance(car:Dictionary,people:Array,dt:float,cells:Dictionary={}) -> void:
	var p:Vector2=car.point
	var center:Vector2=car.path.next_crossing(car.d)
	var gap:=INF
	if center!=Vector2.INF and car.dir.dot(center-p)>0.:
		var holder:Variant=junctions.get(reservation(center))
		var line:float=p.distance_to(center)-car.path.stop_line(car.d)
		if holder!=car.id:
			var rule:int=car.path.rule(car.d)
			if holder==null:
				if Junction.must_wait(rule,time,line,car.pace,car):gap=line
			else:
				gap=line
				# A whole green can be lost waiting 18 m back while the
				# previous car clears its exit. Roll up only if it's moving
				# out of the turn. The actual junction stays exclusive.
				if rule in [0,1] and Junction.phase(time,rule)==Junction.GREEN:
					var leaving:Dictionary=cars.get(holder,{})
					if leaving and leaving.pace>1. and leaving.dir.dot(leaving.point-center)>1.:
						gap=maxf(line,p.distance_to(center)-9.)
	for person:Vector2 in people:
		if person.distance_squared_to(p)<=GAP_RADIUS*GAP_RADIUS:gap=minf(gap,clearance(car,person,.5))
	if city.car:gap=minf(gap,car_gap(car,city.car.center,city.car.direction(),city.car.size))
	for id in city.peers.others:
		var g:Dictionary=city.peers.others[id]
		if g.mode=="car" and g.has("size"):
			var point:=obstacle_point(g)
			if point.distance_squared_to(p)>GAP_RADIUS*GAP_RADIUS:continue
			gap=minf(gap,car_gap(car,point,Vector2.UP.rotated(-obstacle_yaw(g)),Vector2(g.size.z,g.size.x)))
	gap=minf(gap,traffic_gap(car,cells))
	var path:Circuit=car.path
	if car.has("stop"):
		if time<=car.until:gap=minf(gap,car.stop)
		else:release_seat(car)
	var target:=minf(path.speed,sqrt(10.*maxf(0.,gap)))
	var braking:bool=car.pace>target+.08
	car.pace=move_toward(car.pace,target,(7. if braking else 3.8)*dt)
	var travel:=minf(maxf(gap,0.),car.pace*dt)
	if car.has("stop"):car.stop=maxf(0.,car.stop-travel)
	car.d=fposmod(car.d+travel,path.length)
	car.point=path.sample(car.d)
	car.dir=path.heading(car.d)
	if cells:
		# Later cars see the new position and heading of earlier cars. A
		# frame-start snapshot alone would miss a car after it changed cells.
		var before:=traffic_cell(p)
		var after:=traffic_cell(car.point)
		if before!=after:
			cells[before].erase(car)
			if not cells.has(after):cells[after]=[]
			cells[after].append(car)
	car.speed=p.distance_to(car.point)/maxf(.0001,dt)
	if car.has("node"):
		if travel>0. or car.contacts[0].revision!=city.district.ground.terrain_revision:
			Vehicle.ground_car(car.node,city.district.ground,car.point,car.dir,car.span,car.contacts)
		Activity.roll(car,braking,p.distance_to(city.player)<85.,dt)

static func car_gap(car:Dictionary,point:Vector2,heading:Vector2,span:Vector2) -> float:
	if point.distance_squared_to(car.point)>GAP_RADIUS*GAP_RADIUS:return INF
	var gap:=INF
	for offset:float in [-.32,0.,.32]:
		gap=minf(gap,clearance(car,point+heading*offset*span.x,span.y*.55))
	return gap

func approaching(point:Vector2,seconds:float) -> bool:
	for car:Dictionary in cars.values():
		var to:Vector2=point-car.point
		if absf(to.cross(car.dir))>9.:continue
		var ahead:float=to.dot(car.dir)
		if ahead>=-car.span.x*.5 and ahead<=car.pace*seconds+car.span.x*.5:return true
		var path:Circuit=car.path
		for i in range(0,ceili(car.pace*seconds)+1,2):
			if path.sample(car.d+i).distance_to(point)<car.span.x*.5+1.8:return true
	return false

func blocks_walk(p:Vector2,previous:Vector2,radius:float) -> bool:
	for car:Dictionary in cars.values():
		if not car.has("node"):continue
		var v:Vector2=p-car.point
		if v.length_squared()>25. or v.length_squared()>previous.distance_squared_to(car.point):continue
		if absf(v.dot(car.dir))<car.span.x*.5+radius and absf(v.cross(car.dir))<car.span.y*.5+radius:return true
	return false

func blocks_car(p:Vector2,heading:Vector2,size:Vector2,previous:Vector2) -> bool:
	for car:Dictionary in cars.values():
		if not car.has("node"):continue
		var v:Vector2=p-car.point
		if v.length_squared()>64. or v.length_squared()>previous.distance_squared_to(car.point):continue
		var clear:=false
		for axis:Vector2 in [heading,heading.orthogonal(),car.dir,car.dir.orthogonal()]:
			var a:=absf(heading.dot(axis))*size.x+absf(heading.cross(axis))*size.y
			var b:float=absf(car.dir.dot(axis))*car.span.x+absf(car.dir.cross(axis))*car.span.y
			if absf(v.dot(axis))>(a+b)*.5+.05:
				clear=true
				break
		if not clear:return true
	return false

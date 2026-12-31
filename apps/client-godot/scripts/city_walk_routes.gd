extends RefCounted
## Route on the actual public sidewalks around the active restaurant.
## A kerb is joined to its opposite only at a painted crossing.
const Terrain=preload("res://scripts/city_terrain.gd")
const WALK:=8.25
const STEP:=4.5
const REACH:=7.5
const SAFE:=6.65
const RANGE:=112.
var graph:=AStar2D.new()
var buckets:={}
var survey:Terrain.Survey

func clear_lane(a:Vector2,b:Vector2) -> bool:
	# Look up the midpoint of these short links. Every lane that could
	# intersect them lies inside the page's 12 m search margin.
	if not survey.inside_road((a+b)*.5):return false
	for id:int in survey.streets.get(survey.page((a+b)*.5),[]):
		var e:Array=survey.edges[id]
		var pair:=Geometry2D.get_closest_points_between_segments(a,b,survey.nodes[e[0]],survey.nodes[e[1]])
		if pair[0].distance_squared_to(pair[1])<SAFE*SAFE:return false
	return true

func vertex(p:Vector2) -> int:
	# All public candidates are generated on a centreline offset. Reject
	# the inside of each intersecting road before joining neighbouring arcs.
	if survey.inside_road(p,SAFE):return -1
	var key:=Vector2i((p/REACH).floor())
	var links:Array[int]=[]
	for z in range(key.y-1,key.y+2):
		for x in range(key.x-1,key.x+2):
			for id:int in buckets.get(Vector2i(x,z),[]):
				var q:=graph.get_point_position(id)
				var gap:=p.distance_squared_to(q)
				if gap<.0001:return id
				if gap<=REACH*REACH and clear_lane(p,q):links.append(id)
	var index:=graph.get_point_count()
	graph.add_point(index,p)
	for neighbor:int in links:graph.connect_points(index,neighbor)
	if not buckets.has(key):buckets[key]=[]
	buckets[key].append(index)
	return index

func network(ground:Terrain,center:Vector2,radius:=330.) -> void:
	build_network(ground.survey,center,radius)

# Only the immutable street survey is required. An individual AStar graph
# and its buckets belong to one planner, never shared between tasks.
func build_network(mapping:Terrain.Survey,center:Vector2,radius:float) -> void:
	survey=mapping
	var joints:={}
	for id:int in survey.edges_near(center,radius):
		var e:Array=survey.edges[id]
		var a:=survey.nodes[e[0]]
		var b:=survey.nodes[e[1]]
		var normal:=a.direction_to(b).orthogonal()*WALK
		var steps:=maxi(1,ceili(a.distance_to(b)/STEP))
		for i in steps+1:
			var p:=a.lerp(b,float(i)/steps)
			if p.distance_squared_to(center)>radius*radius:continue
			vertex(p+normal)
			vertex(p-normal)
		for node:int in [e[0],e[1]]:joints[node]=true
		var paint:=survey.markings[id]
		for offset:float in [paint.z,paint.w]:
			if offset<0.:continue
			var p:=a.move_toward(b,offset)
			if p.distance_squared_to(center)>radius*radius:continue
			var left:=vertex(p+normal)
			var right:=vertex(p-normal)
			if left>=0 and right>=0:graph.connect_points(left,right)
	# Carry both walks around a free end or the outside of a tight bend.
	for id:int in joints:
		var p:=survey.nodes[id]
		if p.distance_squared_to(center)>radius*radius:continue
		var arms:Array=survey.incident[id]
		if arms.size()==2:
			var a:Array=survey.edges[arms[0]]
			var b:Array=survey.edges[arms[1]]
			var u:=p.direction_to(survey.nodes[a[1] if a[0]==id else a[0]])
			var v:=p.direction_to(survey.nodes[b[1] if b[0]==id else b[0]])
			if u.dot(v)<-.7:continue
		for k in 10:vertex(p+Vector2.RIGHT.rotated(k*TAU/10.)*WALK)

func gate(entry:Vector2) -> int:
	# The yard is axis aligned while the nearest street need not be.
	var target:=survey.sidewalk(entry,WALK)
	if target==Vector2.INF:return -1
	if not survey.inside_road(entry):
		var steps:=ceili(entry.distance_to(target))
		for i in steps:
			if survey.water_at(entry.lerp(target,float(i)/steps)):return -1
	return vertex(target)

static func home_path(lot:Dictionary) -> PackedVector2Array:
	return PackedVector2Array([Terrain.Survey.home_porch(lot),Terrain.Survey.home_walk(lot)])

static func inside(street,from:Vector2,to:Vector2) -> bool:
	var steps:=maxi(1,ceili(from.distance_to(to)/.1))
	var previous:Vector2=street.cell(from)
	for i in range(1,steps+1):
		var point:Vector2=street.cell(from.lerp(to,float(i)/steps))
		street.solver.position=previous
		if not street.solver.allowed(point):return false
		previous=point
	return true

static func to_host(street) -> PackedVector2Array:
	var door:Vector2=street.service_door
	var normal:Vector2=street.front
	street.solver.elevation=0.
	var entrance:=door-normal*.42
	var path:=PackedVector2Array([door,entrance])
	var stand:Transform2D=street.host
	# A player can place or move the host stand. Only approach across a
	# clear floor, never by walking through tables, walls or the counter.
	if street.trip.room.layout.has("site"):
		# Use the same entrance flood as seated diners. An L-shaped route
		# through several rooms cannot be guessed with one ninety-degree turn.
		var diners=street.dining.diners
		diners._arrange(street.trip.room.layout)
		var approach:PackedVector2Array=[]
		for waypoint:Vector3 in diners.approach:approach.append(street.flat(street.dining.room.transform*waypoint))
		approach.append(door)
		if stand==Transform2D.IDENTITY:
			approach.append(entrance)
			return approach
		for reach:float in [.94,1.2,1.48]:
			var stop:=stand.origin+stand.y*reach
			var tile:=Vector2i(street.cell(stop).floor())
			if not diners.previous.has(tile):continue
			var leg:PackedVector2Array=[]
			while true:
				var center:Vector3=street.dining.room.transform*diners._center(tile)
				leg.append(street.flat(center))
				if tile==diners.door:break
				tile=diners.previous[tile]
			leg.reverse()
			approach.append_array(leg)
			return approach
		approach.append(entrance)
		return approach
	if stand==Transform2D.IDENTITY:return path
	for reach:float in [.94,1.2,1.48]:
		var goal:=stand.origin+stand.y*reach
		if inside(street,entrance,goal):
			path.append(goal)
			return path
		for bend in [Vector2(goal.x,entrance.y),Vector2(entrance.x,goal.y)]:
			if inside(street,entrance,bend) and inside(street,bend,goal):
				path.append(bend)
				path.append(goal)
				return path
	return path

# Capture the live door and interior approach before handing the street
# search to a worker. The planner never reads a room, lot or solver there.
static func capture(street) -> Dictionary:
	var previous:Vector2=street.solver.position
	var elevation:float=street.solver.elevation
	var host:=to_host(street)
	street.solver.position=previous
	street.solver.elevation=elevation
	var door:Vector2=street.service_door
	var normal:Vector2=street.front
	var court:=PackedVector2Array(street.plan.path)
	court.resize(court.size()-2)
	court.append_array(host)
	var entrance:=door+normal*2.
	if street.trip.room.layout.has("site"):entrance=court[street.plan.path.size()-3]
	var homes:=[]
	var origin:=Terrain.tile_at(door)
	for z in range(origin.y-2,origin.y+3):
		for x in range(origin.x-2,origin.x+3):
			for lot:Dictionary in street.origins.get(Vector2i(x,z),[]):
				if lot.model=="plot":continue
				var route:=home_path(lot)
				if route[-1].distance_to(door)>245.:continue
				homes.append([lot.id,route])
	return {"door":door,"entrance":entrance,"host":host,"court":court,"homes":homes,"unit":street.trip.unit.id}

func plan(street,limit:=4) -> Dictionary:
	return solve(street.ground.survey,capture(street),limit)

func solve(mapping:Terrain.Survey,request:Dictionary,limit:int) -> Dictionary:
	var routes:={"court":request.court}
	build_network(mapping,request.door,330.)
	var destination:=gate(request.entrance)
	if destination<0:return routes
	var available:=[]
	for home:Array in request.homes:
		var route:PackedVector2Array=home[1]
		var index:=gate(route[-1])
		if index<0:continue
		var points:=graph.get_point_path(index,destination)
		if points.is_empty():continue
		var distance:=0.
		for i in range(1,points.size()):distance+=points[i-1].distance_to(points[i])
		if distance>390.:continue
		route.append_array(points)
		route.append(request.entrance)
		route.append_array(request.host)
		available.append([home[0],route,distance])
	var unit:String=request.unit
	available.sort_custom(func(a,b):
		if a[0]==unit or b[0]==unit:return a[0]==unit and b[0]!=unit
		return a[2]<b[2] if a[2]!=b[2] else a[0]<b[0])
	for i in mini(available.size(),limit):routes[available[i][0]]=available[i][1]
	return routes

# The same two visits per 160 m page left even the busiest residential
# streets empty. Count real occupied frontages plus one extra household
# per two upper floors, and bound the number of local trips per page.
static func visit_limit(homes:Array) -> int:
	var weight:=0
	var frontages:=0
	var towers:=0
	for lot:Dictionary in homes:
		if lot.model=="plot":continue
		frontages+=1
		if second_household(lot):towers+=1
		weight+=1+clampi(floori((float(lot.get("stories",1))-1.)*.5),0,9)
	# Keep a spare pair if an address is cut off by an unmarked road.
	# Quiet detached streets retain their previous two-visit minimum.
	return clampi(mini(ceili(weight/12.),((frontages+towers)>>1)-1),2,12+mini(4,towers>>1))

static func second_household(lot:Dictionary) -> bool:
	return lot.get("tower",false) and int(lot.get("stories",1))>=9

static func visit_pairs(points:Array,limit:int) -> Array:
	# Lot IDs follow survey order and often bunch up at one end of a
	# block. Choose origins from busy frontages, spreading them across
	# the remaining street as we go. Never bias routes toward the camera.
	points.sort_custom(func(a,b):return a[0]<b[0])
	var pairs:=[]
	var room:=PackedFloat32Array()
	room.resize(points.size())
	room.fill(1.)
	for i in mini(limit,points.size()>>1):
		var start:=-1
		var best:=-1.
		for j in points.size():
			if room[j]<0.:continue
			var score:float=room[j]*points[j][3]
			if score>best:
				start=j
				best=score
		if start<0:break
		var first:Array=points[start]
		var p:Vector2=first[2][-1]
		var end:=-1
		best=-1.
		for j in points.size():
			if j==start or room[j]<0.:continue
			var candidate:Array=points[j]
			var distance:=p.distance_to(candidate[2][-1])
			if distance<.5:continue
			# A neighbour a few doors along is usually an easier visit
			# than a flat across the nearest pair of junctions.
			var street:=1. if candidate[4]==first[4] else .62
			var score:float=street*sqrt(candidate[3])/(1.+absf(distance-62.)*.024)
			if score>best:
				end=j
				best=score
		if end<0:break
		pairs.append([first,points[end]])
		room[start]=-1.
		room[end]=-1.
		var q:Vector2=points[end][2][-1]
		for j in points.size():
			if room[j]<0.:continue
			var stop:Vector2=points[j][2][-1]
			var clearance:=minf(p.distance_squared_to(stop),q.distance_squared_to(stop))
			room[j]=minf(room[j],.11+.89*smoothstep(0.,3600.,clearance))
	# An isolated street can break a pair. Keep spare candidates to
	# consume only if the first choices lack a marked pedestrian route.
	var extra:=[]
	for j in points.size():
		if room[j]<0.:continue
		extra.append(points[j])
		if extra.size()==2:
			if extra[0][1]!=extra[1][1]:pairs.append(extra)
			extra=[]
	return pairs

static func journey(id:String,path:PackedVector2Array) -> Dictionary:
	var length:=0.
	var stops:=PackedFloat32Array([0.])
	var bounds:=Rect2(path[0],Vector2.ZERO)
	for i in range(1,path.size()):
		bounds=bounds.expand(path[i])
		length+=path[i-1].distance_to(path[i])
		stops.append(length)
	var seed_id:=hash(id)
	return {"id":id,"path":path,"stops":stops,"reach":bounds.grow(RANGE+.5),"length":length,"speed":1.18+(seed_id%47)*.01,
		"offset":seed_id%1799,"pause":3.+seed_id%4,"delay":0.}

func visit_journey(id:String,path:PackedVector2Array) -> Dictionary:
	var trip:=journey(id,path)
	# The survey samples sidewalks every 4.5 m. Move to one side over a
	# continuous run, without weaving back to centre at each sample. Keep
	# thresholds, bends, crossing endpoints and narrow corners clear.
	var lanes:=PackedVector2Array()
	lanes.resize(path.size())
	for i in range(3,path.size()-3):
		var p:=path[i]
		var a:=p-path[i-1]
		var b:=path[i+1]-p
		if minf(a.length_squared(),b.length_squared())<1. or maxf(a.length_squared(),b.length_squared())>REACH*REACH:continue
		if a.normalized().dot(b.normalized())<.98:continue
		if survey.inside_road(p,SAFE+.45):continue
		lanes[i]=-(a+b).normalized().orthogonal()*.38
	trip.lanes=lanes
	return trip

func visits(homes:Array) -> Dictionary:
	# Follow mapped sidewalks for local visits too. Avoid a straight line
	# through gardens or traffic between two unrelated frontage streets.
	var visits_by_home:={}
	var limit:=visit_limit(homes)
	var points:=[]
	for lot:Dictionary in homes:
		if lot.model=="plot":continue
		var path:=home_path(lot)
		var index:=gate(path[-1])
		if index>=0:
			var demand:=1.+minf(2.,.12*float(lot.get("stories",1)))
			points.append([lot.id,index,path,demand,lot.get("streetName","")])
			# A large apartment entry can serve multiple independent
			# households. Keep separate walks, clocks and identities.
			if second_household(lot):
				points.append([lot.id+"/upper",index,path.duplicate(),demand*.83,lot.get("streetName","")])
	for pair:Array in visit_pairs(points,limit):
		var a:Array=pair[0]
		var b:Array=pair[1]
		var walk:=graph.get_point_path(a[1],b[1])
		if walk.is_empty() or walk.size()>48:continue
		var route:PackedVector2Array=a[2]
		var tail:PackedVector2Array=b[2]
		tail.reverse()
		route.append_array(walk)
		route.append_array(tail)
		visits_by_home[a[0]]=route
		if visits_by_home.size()==limit:break
	return visits_by_home

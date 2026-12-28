extends RefCounted
## Route on the actual public sidewalks around the active restaurant.
## A kerb is joined to its opposite only at a painted crossing.
const Terrain=preload("res://scripts/city_terrain.gd")
const Facade=preload("res://scripts/home_facade.gd")
const WALK:=8.25
const STEP:=4.5
const REACH:=7.5
const SAFE:=6.65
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
	survey=ground.survey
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
	var side:float=lot.facing
	var place:={"x":lot.centerX,"facing":side,"residential":true}
	var door:=Vector2(lot.centerX+Facade.entry_offset(place),lot.centerZ+side*Facade.FRONT)
	# Match CityFrontage.approach, including the public stair landing.
	var porch:=door+(Vector2(2.35,.85) if lot.model=="studio" else Vector2(0.,1.5))*side
	return PackedVector2Array([porch,Terrain.Survey.home_walk(lot)])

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

func plan(street,limit:=4) -> Dictionary:
	var host:=to_host(street)
	var door:Vector2=street.service_door
	var normal:Vector2=street.front
	var court:=PackedVector2Array(street.plan.path)
	court.resize(court.size()-2)
	court.append_array(host)
	var routes:={"court":court}
	network(street.ground,door)
	var entrance:=door+normal*2.
	if street.trip.room.layout.has("site"):entrance=court[street.plan.path.size()-3]
	var destination:=gate(entrance)
	if destination<0:return routes
	var available:=[]
	var origin:=Terrain.tile_at(door)
	for z in range(origin.y-2,origin.y+3):
		for x in range(origin.x-2,origin.x+3):
			for lot:Dictionary in street.origins.get(Vector2i(x,z),[]):
				if lot.model=="plot":continue
				var route:=home_path(lot)
				if route[-1].distance_to(door)>245.:continue
				var index:=gate(route[-1])
				if index<0:continue
				var points:=graph.get_point_path(index,destination)
				if points.is_empty():continue
				var distance:=0.
				for i in range(1,points.size()):distance+=points[i-1].distance_to(points[i])
				if distance>390.:continue
				route.append_array(points)
				route.append(entrance)
				route.append_array(host)
				available.append([lot.id,route,distance])
	var unit:String=street.trip.unit.id
	available.sort_custom(func(a,b):
		if a[0]==unit or b[0]==unit:return a[0]==unit and b[0]!=unit
		return a[2]<b[2] if a[2]!=b[2] else a[0]<b[0])
	for i in mini(available.size(),limit):routes[available[i][0]]=available[i][1]
	return routes

func visits(homes:Array) -> Dictionary:
	# Follow mapped sidewalks for local visits too. Avoid a straight line
	# through gardens or traffic between two unrelated frontage streets.
	var visits_by_home:={}
	var points:=[]
	for lot:Dictionary in homes:
		if lot.model=="plot":continue
		var path:=home_path(lot)
		var index:=gate(path[-1])
		if index>=0:points.append([lot.id,index,path])
	points.sort_custom(func(first,second):return first[0]<second[0])
	for i in range(1,points.size(),2):
		var a:Array=points[i-1]
		var b:Array=points[i]
		var walk:=graph.get_point_path(a[1],b[1])
		if walk.is_empty() or walk.size()>48:continue
		var route:PackedVector2Array=a[2]
		var tail:PackedVector2Array=b[2]
		tail.reverse()
		route.append_array(walk)
		route.append_array(tail)
		visits_by_home[a[0]]=route
		if visits_by_home.size()==2:break
	return visits_by_home

extends SceneTree
## Headless only. Read the same anonymous surveys as check-city-terrain.
const Traffic=preload("res://scripts/city_traffic.gd")
const District=preload("res://scripts/city_neighborhood.gd")
const Peers=preload("res://scripts/street_players.gd")
const Look=preload("res://runtime3d/look_render.gd")
const Survey=Traffic.Terrain
const STAMP:=1798100000000
var failures:=PackedStringArray()
var lanes:=0

class Local:
	extends Node
	var player:Vector2
	var district:=District.new()
	var car
	var walkers
	var peers:=Peers.new()
	var paint:=ShaderMaterial.new()
	var vehicle_renderer:Look
	func create_renderer() -> void:
		vehicle_renderer=Look.new()
		add_child(vehicle_renderer)
		vehicle_renderer.shaders(false,false,true)
	func make(project:Dictionary,trip:Dictionary) -> Traffic:
		paint.set_shader_parameter("day",.64)
		add_child(district)
		district.add_child(district.sun)
		district.project=project
		district.region=project.region
		district.ground=Survey.new()
		district.add_child(district.ground)
		district.ground.configure(project,trip,paint)
		player=Vector2(trip.unit.entrance[0],trip.unit.entrance[1])
		add_child(peers)
		peers.watch_frontage(self)
		var traffic:=Traffic.new()
		district.add_child(traffic)
		district.traffic=traffic
		traffic.setup(self)
		traffic.sync_time(STAMP)
		traffic.populate(player)
		return traffic

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	if not ok and failures.size()<16:failures.append(message)

func inspect_stop_lines() -> void:
	# Opposing lanes round to slightly different distances on a large map.
	# Preserve arrival order and keep both halves of a divided turn together.
	var flow:=Traffic.new()
	var path:=Traffic.Circuit.new()
	path.approaches=PackedFloat64Array([20.,30.,90.])
	path.crossings=PackedVector2Array([Vector2.ZERO,Vector2(10.,0.),Vector2(70.,0.)])
	var lead:={"id":Vector2i(0,1),"point":Vector2.ZERO,"dir":Vector2.RIGHT,"d":20.,"path":path}
	var first:={"id":Vector2i(0,2),"point":Vector2(0.,-11.0002),"dir":Vector2.DOWN,"d":9.,"path":path}
	var last:={"id":Vector2i(0,3),"point":Vector2(-10.9998,0.),"dir":Vector2.RIGHT,"d":9.,"path":path}
	flow.cars={lead.id:lead,first.id:first}
	flow.reserve()
	flow.time+=1.
	flow.cars[last.id]=last
	lead.point=Vector2(9.5,0.)
	lead.d=29.5
	flow.reserve()
	check(flow.junctions.get(Vector2.ZERO)==lead.id,"Released inside a divided junction")
	lead.point=Vector2(14.,0.)
	lead.d=34.
	flow.reserve()
	check(flow.junctions.get(Vector2.ZERO)==lead.id,"Released before clearing the second crossing")
	lead.point=Vector2(19.2,0.)
	lead.d=39.2
	flow.reserve()
	check(flow.junctions.get(Vector2.ZERO)==first.id,"Stop-line rounding overrode arrival order")
	flow.free()

func inspect(flow:Traffic,project:Dictionary) -> void:
	var expected:int=project.network.edges.size()*2
	var side:=-1. if project.region.begins_with("gb-") or project.region.begins_with("jp-") else 1.
	check(not flow.cars.is_empty(),project.region+" no traffic by apartment")
	check(flow.paths.count(null)>0,project.region+" loaded every lane at spawn")
	var visited:=PackedByteArray()
	visited.resize(expected)
	for lane in expected:
		var path:=flow.circuit(lane)
		var edge:Array=project.network.edges[lane>>1]
		var a:=flow.survey.nodes[edge[lane&1]]
		var b:=flow.survey.nodes[edge[1-(lane&1)]]
		var distance:=a.distance_to(b)
		var mid:=path.sample(flow.starts[lane]+distance*.5-minf(Traffic.TURN,distance*.32))
		var offset:=a.direction_to(b).cross(mid-a)
		check(offset*side>1.08 and offset*side<Traffic.LANE+.02 and absf(offset-side*flow.offsets[lane])<.02,project.region+" side "+str(mid))
		check(path.points[0].distance_to(path.points[-1])<.005,"Open circuit "+project.region)
		if flow.survey.incident[edge[1-(lane&1)]].size()>=3:
			check(path.next_crossing(flow.starts[lane])==b,"Missed intersection")
		var out:=flow.following[lane]
		check(not visited[out] and flow.paths[out]==path,"Duplicate lane or mismatched successor")
		visited[out]=1
		var c:=flow.survey.nodes[project.network.edges[out>>1][1-(out&1)]]
		for i in range(path.marks.bsearch(flow.starts[lane]),path.marks.bsearch(flow.ends[lane])+1):
			var p:=path.points[i]
			var near:=Geometry2D.get_closest_point_to_segment(p,a,b)
			var next:=Geometry2D.get_closest_point_to_segment(p,b,c)
			if minf(near.distance_to(p),next.distance_to(p))>=3.1:check(false,project.region+" off road "+str(p))
	check(visited.count(1)==expected,project.region+" missed lane")
	lanes+=expected

func inspect_vehicle(flow:Traffic) -> void:
	var peak:=0.
	var quiet:=0.
	for path in flow.paths:
		if path.workplace:
			peak+=path.share(8.,true)
			quiet+=path.share(2.,false)
	check(peak>quiet and quiet>0.,"Service demand and off-hours traffic")
	var other:=Traffic.new()
	other.setup(flow.city)
	other.sync_time(STAMP)
	# Build the same routes from different entry arms on the second client.
	var nearby:=flow.survey.edges_near(flow.city.player,Traffic.RADIUS)
	nearby.reverse()
	for e in nearby:other.circuit(e*2+1)
	other.populate(flow.city.player)
	for car:Dictionary in flow.cars.values():
		check(other.cars.has(car.id) and other.cars[car.id].point==car.point and other.cars[car.id].spec==car.spec,"Clock/paint mismatch")
	other.free()
	var car:Dictionary
	for attempt in 400:
		flow.build_step()
		for entry:Dictionary in flow.cars.values():
			if entry.has("node"):
				car=entry
				break
		if car:break
		await process_frame
	check(car.has("node") and car.wheels.size()>=4,"No road model")
	if not car:return
	flow.cars={car.id:car}
	# A second occurrence of the trim must skip the import and share
	# only static geometry. The wheels and paint belong to each car.
	var twin:={"id":Vector2i(-9,-4),"spec":car.spec,"point":car.point,"dir":car.dir,"span":car.span}
	flow.cars[twin.id]=twin
	flow.build_step()
	check(twin.has("node") and flow.imports==1 and flow.reused==1 and flow.templates.size()==1,"Repeated road model triggered another import")
	if not twin.has("node"):return
	check(car.node!=twin.node and car.paint!=twin.paint,"Cars shared a paint or root")
	check(twin.wheels.size()==car.wheels.size() and car.wheels[0]!=twin.wheels[0],"Wheels shared their pose")
	var original:Array=car.node.find_children("*","MeshInstance3D",true,false)
	var repeat:Array=twin.node.find_children("*","MeshInstance3D",true,false)
	check(original.size()==repeat.size() and original[0].mesh==repeat[0].mesh,"Road geometry was duplicated")
	flow.cars.erase(twin.id)
	twin.node.free()
	# Place the braking obstacle on a measured straight stretch.
	var lane:=-1
	for e in flow.survey.edges_near(flow.city.player,300.):
		var edge:Array=flow.survey.edges[e]
		if flow.survey.nodes[edge[0]].distance_to(flow.survey.nodes[edge[1]])>98. and flow.circuit(e*2).count:
			lane=e*2
			break
	check(lane>=0,"No straight stretch by the apartment")
	if lane<0:return
	car.path=flow.circuit(lane)
	car.d=flow.starts[lane]+12.
	car.point=car.path.sample(car.d)
	car.dir=car.path.heading(car.d)
	var initial:Vector2=car.point
	var normal:Vector2=car.dir.orthogonal()
	var person:Vector2=initial+car.dir*14.
	check(flow.approaching(initial+car.dir*8.+car.dir.orthogonal()*6.7,1.2),"Curb warning")
	check(flow.blocks_walk(initial,initial,.3),"Walk through vehicle")
	check(flow.blocks_car(initial,car.dir,car.span,initial),"Drive through vehicle")
	check(not flow.blocks_car(initial+car.dir.orthogonal()*4.,car.dir,car.span,initial+car.dir.orthogonal()*5.),"Other lane blocked")
	for i in 120:flow.advance(car,[person],.05)
	check(car.point.distance_to(initial)>3. and car.point.distance_to(person)>car.span.x*.5 and car.speed<.05 and car.braking,"Crossing failed")
	for i in 120:flow.advance(car,[],.05)
	check(car.point.distance_to(initial)>30. and not car.braking and absf(car.phase)>.001,"No restart")
	check(absf(car.node.position.y-flow.city.district.ground.height_at(car.point))<.15,"Wrong terrain height")
	# Advance a full neighbourhood together, including arrivals, turns
	# and the one-at-a-time junction rule. No user input or rendering.
	var stopped:={}
	car.node.queue_free()
	flow.cars.clear()
	# Observe from beside the road. An arbitrary offset can put the
	# player standing in a live lane on the surveyed diagonal streets.
	for d:float in [9.,-9.,15.,-15.,22.,-22.]:
		var point:=initial+normal*d
		if flow.survey.nearest_road(point).distance>6. and not flow.survey.water_at(point):
			flow.city.player=point
			break
	check(flow.survey.nearest_road(flow.city.player).distance>6.,"Observer in a traffic lane")
	for step in 600:
		flow.tick(.1)
		for vehicle:Dictionary in flow.cars.values():
			var id:Vector2i=vehicle.id
			stopped[id]=0 if vehicle.speed>.1 else int(stopped.get(id,0))+1
			if stopped[id]==150:check(false,"Standstill at "+str(vehicle.point))
			check(flow.city.district.ground.road_distance(vehicle.point)<3.9,"Turn left the road")
			for peer:Dictionary in flow.cars.values():
				if peer.id!=id:check(peer.point.distance_to(vehicle.point)>1.92,"Intersecting traffic")
		if step%20==0:await process_frame
	var cars:Array[Node3D]=[]
	for old:Dictionary in flow.cars.values():
		if old.has("node"):cars.append(old.node)
	flow.city.player=Vector2(-600.,-600.)
	flow.populate(flow.city.player)
	check(flow.cars.is_empty(),"No retirement")
	check(cars.size()>8 and cars.all(func(n):return not n.visible and not n.is_processing()),"Old traffic still active")
	# Retirement is automatic even after the player stops walking.
	await process_frame
	await process_frame
	check(cars.any(func(n):return is_instance_valid(n)),"One deletion burst")
	for i in 256:
		if flow.city.district.retired_visuals.is_empty():break
		await process_frame
	check(cars.all(func(n):return not is_instance_valid(n)),"Retired traffic retained")
	check(not process_frame.is_connected(flow.city.district._drain_visuals),"Idle street cleanup still active")

func run() -> void:
	inspect_stop_lines()
	var weights:=Traffic.catchments({"ordinary":[{"model":"plot","x":6000,"z":4480},
		{"model":"house","x":161,"z":161},{"model":"studio","x":1,"z":1}]})
	check(weights[Vector2i(1,1)]==4 and weights[Vector2i(0,0)]==3 and weights.size()==7,"Traffic should follow households and skip vacant lots")
	var directory:=ProjectSettings.globalize_path("res://").path_join("../../run/city-elevation/proposals/")
	var files:=DirAccess.get_files_at(directory)
	var surveys:=0
	for name in files:
		if not name.ends_with(".route"):continue
		var project:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory+name.get_basename()+".json"))
		var trip:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory+name))
		var street:=Local.new()
		root.add_child(street)
		var flow:=street.make(project,trip)
		inspect(flow,project)
		if project.region=="us-gulf-coast":await inspect_vehicle(flow)
		street.free()
		surveys+=1
		await process_frame
	check(surveys==13,"Generate all anonymous surveys and routes first.")
	for failure:String in failures:push_error(failure)
	print("Inspected ",lanes," city lanes across ",surveys," surveys. Failures ",failures.size())
	quit(int(not failures.is_empty()))

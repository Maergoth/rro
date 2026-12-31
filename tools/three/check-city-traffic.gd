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
	var homes:=[]
	var parcels:={}
	var district:=District.new()
	var car
	var traffic:Traffic
	var directions:=preload("res://scripts/city_directions.gd").new()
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
		traffic=Traffic.new()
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

func check_neighbours(flow:Traffic) -> void:
	const Crowd=preload("res://scripts/city_walkers.gd")
	var sites:={}
	var pages:={}
	for lot:Dictionary in flow.city.district.project.ordinary:
		if lot.model=="plot":continue
		var page:=Survey.tile_at(Vector2(lot.x,lot.z))
		if not pages.has(page):pages[page]=[]
		pages[page].append(lot)
		if lot.get("address") in ["18 Haruno Crossing Way","6 Takada Station Avenue"]:
			sites[lot.address]=Survey.Survey.home_walk(lot)
	check(sites.size()==2,"Tokyo walk lost a reference address")
	for address:String in sites:
		var at:Vector2=sites[address]
		var planner:=Crowd.Visits.new()
		planner.tile=Survey.tile_at(at)
		planner.survey=flow.survey
		for z in range(-1,2):
			for x in range(-1,2):
				var page:Vector2i=planner.tile+Vector2i(x,z)
				if pages.has(page):planner.homes.append(pages[page])
		planner.run()
		var minimum:=1000
		var total:=0
		for t in 24:
			var count:=0
			for trip:Dictionary in planner.paths.values():
				var loc:=Crowd.at_time(trip,STAMP*.001+t*5.)
				if at.distance_squared_to(loc.point)<60.*60. and Crowd.Animal.variety(trip.id)<0:count+=1
			minimum=mini(minimum,count)
			total+=count
		print(address," real local paths ",planner.paths.size()," scheduled within 60 m minimum ",minimum," mean ",snappedf(total/24.,.1))
		check(minimum>0,"Empty reference walk at "+address)

func check_fittings(flow:Traffic) -> void:
	var layers=preload("res://scripts/city_block_interiors.gd")
	var junction=Traffic.Junction
	var checked_signals:={}
	var centers:={}
	var stops:=0
	var signals:=0
	var hydrants:=0
	var spans:=[]
	var poles:={}
	var street=flow.city.district
	var block={"_boxes":[]}
	# Check both edges of the page seams, including sleeves and
	# neighbouring spans whose far pole belongs to the next page.
	var start:Vector2i=Survey.tile_at(flow.city.player)
	for x in range(-3,4):
		for z in range(-3,4):
			var bounds:=Rect2(Vector2(start+Vector2i(x,z))*160.,Vector2(160.,160.))
			var f:Dictionary=layers.fixtures(street,bounds)
			for post:Vector4 in f.posts:
				centers[Vector2(post.x,post.y)]=true
			for item:Dictionary in f.services:
				var p:Vector2=item.p
				check(bounds.has_point(p),"Fixture owned by wrong page")
				if item.has("group"):
					if item.group==junction.STOP:stops+=1
					else:
						signals+=1
						if not checked_signals.has(item.center):
							checked_signals[item.center]=true
							var pairs:=[0,0]
							for approach_id:int in flow.survey.edges_near(item.center,1.):
								var link:Array=flow.survey.edges[approach_id]
								for end in 2:
									if flow.survey.nodes[link[end]]!=item.center:continue
									var other:=Traffic.Junction.approach(flow.survey,approach_id,end,flow.side)
									if other and other.group<2:pairs[other.group]+=1
							check(pairs==[2,2],"Incomplete signal at "+str(item.center))
					check(item.dir.dot(item.center-p)>9.,"Reversed stop assembly")
					junction.build(block,item,0.,true)
				else:
					if item.has("wire"):spans.append(item)
					elif item.has("mast"):poles[p]=true
					else:hydrants+=1
					layers.Lanterns.utility(block,street.ground,item)
				if item.has("group") or item.has("hydrant"):
					check(f.solids.any(func(r):return r.has_point(p)),"Guard missing at post")
	for item:Dictionary in spans:
		check(poles.has(item.p) and centers.has(item.p),"Wire has no launch mast")
		if Rect2(Vector2(start-Vector2i(3,3))*160.,Vector2(1120.,1120.)).has_point(item.wire):
			check(poles.keys().any(func(p):return p.distance_to(item.wire)<.01),"Wire has no end mast")
	for box in block._boxes:
		check(box[0].is_finite() and box[0].basis.determinant()>0.,"Invalid street prop transform")
	print("Tokyo street fixtures, signals ",signals," stops ",stops," hydrants ",hydrants," spans ",spans.size())
	check(signals>0 and stops>0 and hydrants>0 and spans.size()>0,"Missing street services")
	for t in 160:
		check(junction.phase(t*.1,0)!=junction.GREEN or junction.phase(t*.1,1)!=junction.GREEN,"Conflicting greens")
	var hold:={}
	check(junction.must_wait(junction.STOP,1.,.1,0.,hold) and not junction.must_wait(junction.STOP,1.9,.1,0.,hold),"Stop dwell")
	check(junction.must_wait(0,8.,2.,1.,{}) and not junction.must_wait(0,1.,2.,1.,{}),"Red released or green stopped")

func check_auto(flow:Traffic) -> void:
	var city=flow.city
	var district=city.district
	var nav=city.directions
	nav.ground=district.ground
	nav.streets.setup(district.project.network,flow.survey.nodes)
	var car:=preload("res://scripts/city_vehicle.gd").new()
	district.add_child(car)
	city.car=car
	car.district=district
	car.size=Vector2(4.2,1.8)
	car.body.half_length=2.1
	car.body.half_width=.9
	var driven:=0
	for edge:Array in flow.survey.edges:
		var a:=flow.survey.nodes[edge[0]]
		var b:=flow.survey.nodes[edge[1]]
		if edge[2]>=5 or edge[3] or a.distance_to(b)<110. or a.distance_to(b)>180.:continue
		var axis:=a.direction_to(b)
		var shoulder:=axis.orthogonal()
		var destination:=a.lerp(b,.80)+shoulder*9.
		car.center=a.lerp(b,.18)+shoulder*Traffic.LANE
		car.yaw=-Vector2.UP.angle_to(axis)
		car.steering=0.
		car.speed=0.
		if not car.free_space(car.center,axis):continue
		var pilot:=preload("res://scripts/city_autodrive.gd").new()
		if not pilot.plan(city,{"x":destination.x,"z":destination.y}):continue
		if absf((pilot.points[-1]-a).dot(shoulder)-Survey.Survey.BAY_OFFSET)>.01:continue
		if not driven:
			var light:=preload("res://scripts/city_autodrive.gd").new()
			light.flow=flow
			light.points=PackedVector2Array([car.center,car.center+axis*45.])
			light.controls[1]={"group":0,"line":18.,"center":car.center+axis*18.27}
			var previous_time:=flow.time
			for frame in 400:
				flow.time=8.+frame/60.
				var stop:=light.advance(car,1./60.)
				check(stop.z==1. and stop.y==0. and not light.finish,"Auto released early or timed out at red")
			flow.time=16.1
			check(light.advance(car,1./60.).y<0. and not light.controls,"Auto failed to pull away on green")
			flow.time=previous_time
		# Move a renter in after the route was chosen. Only this side of
		# the road should be lost, and a new plan must find another spot.
		var bay:Vector2=pilot.points[-1]
		var road:=bay-shoulder*Survey.Survey.BAY_OFFSET
		var house:=bay+shoulder*12.
		city.parcels[1]={"x":house.x-6.,"z":house.y-6.,"width":12.,"depth":12.,
			"entrance":[road.x,road.y],"lateral":absf(shoulder.x)>absf(shoulder.y)}
		city.homes=[{"lot":1,"unit":3}]
		check(not pilot.review_parking(city),"Auto kept an occupied bay")
		check(not flow.survey.blocks_frontage(flow.survey.occupied_curbs(city),road-shoulder*Survey.Survey.BAY_OFFSET,-shoulder),"Lost the opposite curb")
		var alternate:=preload("res://scripts/city_autodrive.gd").new()
		if alternate.plan(city,{"x":destination.x,"z":destination.y}):
			check(alternate.review_parking(city) and alternate.points[-1].distance_to(bay)>3.,"Auto returned to the occupied frontage")
		city.homes.clear()
		check(pilot.review_parking(city),"Empty frontage stayed reserved")
		for frame in 1700:
			var action:=pilot.advance(car,1./60.)
			car.drive(Vector2(action.x,action.y),action.z>0.,1./60.)
			if pilot.finish:break
		check(pilot.finish.begins_with("Arrived") and car.center.distance_to(pilot.points[-1])<.9 and is_zero_approx(car.speed),"Auto missed bay "+str([car.center,pilot.points,car.speed,pilot.finish]))
		driven+=1
		if driven==6:break
	check(driven==6,"Could not exercise six Tokyo curb approaches")

func check_districts(flow:Traffic) -> void:
	# The survey predates the server's tower pass. Sample the actual road
	# entrances of 28 Wakaba Park Road and 7 Fujimori View Avenue.
	var origin:Vector2=flow.city.player
	for next:Vector2 in [Vector2(1332.55,2761.45),Vector2(10109.64,3021.23)]:
		flow.city.player=next
		flow.populate(next)
		check(flow.cars.size()>5,"Missing Tokyo traffic at "+str(next))
		check_city_queues(flow)
	flow.city.player=origin

func check_city_queues(flow:Traffic) -> void:
	# Keep simulation and junction arbitration identical but skip building
	# meshes. Run long enough to observe traffic through successive waves of arrivals.
	var wait:={}
	var worst:=0
	for tick in 900:
		flow.time+=.1
		if tick%4==0:flow.populate(flow.city.player)
		flow.reserve()
		var active:=flow.cars.values()
		var cells:=flow.traffic_cells(active)
		for vehicle in active:
			flow.advance(vehicle,[],.1,cells)
			var id:Vector2i=vehicle.id
			wait[id]=0 if vehicle.speed>.1 else int(wait.get(id,0))+1
			worst=maxi(worst,wait[id])
			if wait[id]==150:
				var dest:Vector2=vehicle.path.next_crossing(vehicle.d)
				print("Held ",id," at ",vehicle.point," to ",dest," by ",flow.junctions.get(flow.reservation(dest))," gap ",flow.traffic_gap(vehicle,cells))
				check(false,"Tokyo queue stuck at "+str(vehicle.point)+" towards "+str(vehicle.dir))
	print("Tokyo traffic ",flow.cars.size()," cars, longest stop ",worst*.1," s")

func run() -> void:
	inspect_stop_lines()
	var weights:=Traffic.catchments({"ordinary":[{"model":"plot","x":6000,"z":4480},
		{"model":"house","x":161,"z":161},{"model":"studio","x":1,"z":1}]})
	check(weights[Vector2i(1,1)]==4 and weights[Vector2i(0,0)]==3 and weights.size()==7,"Traffic should follow households and skip vacant lots")
	var directory:=ProjectSettings.globalize_path("res://").path_join("../../run/city-elevation/proposals/")
	# The planning exports predate urban paving. For street fittings use
	# the active server atlas with the same road graph in a private folder.
	var atlas:=OS.get_environment("RRO_TRAFFIC_ATLAS")
	if atlas:directory=atlas+"/"
	var files:=DirAccess.get_files_at(directory)
	var surveys:=0
	for name in files:
		if not name.ends_with(".route"):continue
		var project:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory+name.get_basename()+".json"))
		var trip:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory+name))
		if "--tokyo" in OS.get_cmdline_user_args() and project.region!="jp-kanto":continue
		var street:=Local.new()
		root.add_child(street)
		var flow:=street.make(project,trip)
		inspect(flow,project)
		if project.region=="us-gulf-coast":await inspect_vehicle(flow)
		if project.region=="jp-kanto":
			if atlas:
				check_neighbours(flow)
				check_fittings(flow)
			check_city_queues(flow)
			check_districts(flow)
			check_auto(flow)
		street.free()
		surveys+=1
		await process_frame
	check(surveys==(1 if "--tokyo" in OS.get_cmdline_user_args() else 13),"Generate all anonymous surveys and routes first.")
	for failure:String in failures:push_error(failure)
	print("Inspected ",lanes," city lanes across ",surveys," surveys. Failures ",failures.size())
	quit(int(not failures.is_empty()))

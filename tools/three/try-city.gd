extends SceneTree
## Build the fresh proposals first with node tools/three/city-parcels.mjs.
const Vehicle=preload("res://scripts/city_vehicle.gd")
const Neighborhood=preload("res://scripts/city_neighborhood.gd")
const Venue=preload("res://scripts/city_venue.gd")
const Terrain=preload("res://scripts/city_terrain.gd")
const Sidewalks=preload("res://scripts/city_walk_routes.gd")
const ATLAS:="res://../../run/city-elevation/proposals/"
var district:Neighborhood
var camera:Camera3D
var failed:=false
var player:Vector2
var aim:=0.
var car:Vehicle
var playing:=false
var route:Array[Vector2]=[]
var sidewalk:Array[Vector2]=[]
var next_stop:=0
var manor_stop:=0
var visited_manor:=false
var inbound:=false
var hud:Label
var used:=false
var mouse:=Vector2.ZERO
var tilt:=-.08
var goal:="Host stand"
var note:=""
var message_time:=0.

func capture(label:String,point:Vector2,target:Vector2,height:float) -> void:
	var folder:=OS.get_environment("RRO_CITY_CAPTURES")
	if not folder or DisplayServer.get_name()=="headless":return
	camera.position=Neighborhood.world(point,height+Neighborhood.EYE)
	camera.look_at(Neighborhood.world(target,height+Neighborhood.EYE-.08))
	for i in 8:
		district.tick(point,.025,camera)
		await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(image.save_png(folder.path_join(district.region+"-"+label+".png"))==OK,"Save "+label)

func _initialize() -> void:
	start.call_deferred()

func read_data(filename:String) -> Dictionary:
	var path:=ATLAS+filename
	if not FileAccess.file_exists(path):return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func start() -> void:
	var args:=OS.get_cmdline_user_args()
	var region:="us-mid-atlantic"
	for id in args:
		if not id.begins_with("--") and id.is_valid_filename():region=id
	var project:=read_data(region+".json")
	var trip:=read_data(region+".route")
	var houses:=read_data("houses.catalog")
	if not project or not trip or not houses:
		push_error("Generate the city and its furnished homes first. Missing proposal for "+region)
		quit(1)
		return
	district=Neighborhood.new()
	root.add_child(district)
	camera=Camera3D.new()
	district.add_child(camera)
	camera.near=.035
	camera.far=1300.
	district.configure(project,trip,houses,Terrain.new(),Venue.plan(trip))
	camera.environment=district.exterior
	district.open_restaurant()
	camera.current=true
	var stairs:=district.stairs
	var flat:Neighborhood.Tour=district.tours[trip.unit.id]
	player=flat.door-Vector2(0.,flat.side*.75)
	district.gallery=flat.base
	district.stream(player)
	car=Vehicle.new()
	district.add_child(car)
	car.park(district,camera)
	district.car=car
	build_route()
	if failed:
		district.free()
		quit(1)
		return
	print("City ",region," bay ",district.plan.bay," door ",district.service_door," diners ",district.dining.diners.guests.size()," stairs ",stairs.origin)
	if "--test" in args:
		await capture("flat",player,flat.door,district.gallery)
		await verify()
		if "--journey" in args and not failed:await journey()
		district.free()
		await process_frame
		quit(int(failed))
		return
	root.title="Rush & Revenue   •   "+region+"   •   Street and house tour"
	hud=Label.new()
	root.add_child(hud)
	hud.position=Vector2(24,20)
	hud.add_theme_font_size_override("font_size",18)
	hud.add_theme_color_override("font_outline_color",Color("0b2130"))
	hud.add_theme_constant_override("outline_size",7)
	aim=PI if stairs.facing>0. else 0.
	mouse=root.get_mouse_position()
	playing=true

func check(ok:bool,label:String) -> void:
	if not ok:
		failed=true
		push_error(label)

func leg(goal:Vector2) -> bool:
	var from:=player
	var steps:=ceili(from.distance_to(goal)/.07)
	for i in range(1,steps+1):
		var p:=from.lerp(goal,float(i)/steps)
		var next:=district.walk(player,p-player)
		if not next.is_equal_approx(p) or player==next:
			check(false,"Blocked from %s to %s at %s height %.3f to %.3f, clear %s, car %s, heading %s"%[from,goal,p,district.gallery,district.floor_at(p,district.gallery),district.clear_at(p,player),car.blocks(p),car.direction()])
			return false
		player=next
	return true

func verify() -> void:
	var stair:=district.stairs
	check(district.dining.diners.guests.size()>0,"No active guests")
	for i in 17:district.tick(player,.02,camera)
	if not leg(stair.point(0.,.85)):return
	var turn:=stair.TURN+.62
	for p in [stair.point(.78,.85),stair.point(.78,turn),stair.point(-.78,turn),stair.point(-.78,.85),stair.point(2.35,.85)]:
		if not leg(p):return
	check(absf(district.gallery-district.apartment.position.y)<.01,"Incomplete descent")
	var path:Array=district.plan.path
	for p in sidewalk:
		if not leg(p):return
	for p in [path[1],district.plan.exit]:
		if not leg(p):return
	check(car.near_door(player),"Walk misses driver door")
	await capture("street",path[-3]+district.front*4.,district.service_door,district.street_level)
	district.gallery=district.ground.height_at(player)
	for p:Vector2 in path.slice(1):
		if p.distance_to(district.service_door)<.1:
			for i in 16:district.tick(district.service_door,.02,camera)
		if not leg(p):return
	aim=-Vector2.UP.angle_to(district.host.origin-player)
	check(not district.at_host(player,aim+PI,tilt),"Backwards host prompt")
	check(not district.at_host(district.service_door+district.front*.2,aim,tilt),"Host prompt on street")
	check(district.at_host(player,aim,tilt),"Host stand unreachable")
	await capture("arrival",player,district.host.origin,district.gallery)
	interact()
	check(goal=="Parking","Host check-in failed")
	for p:Vector2 in range_path(path):
		if not leg(p):return
	check(car.near_door(player),"Return misses driver door")
	interact()
	check(car.driver and manor_stop>0,"Could not get in the car or missing road")
	# Follow the actual driveway. A bay perpendicular to the pavement
	# need not point directly at the nearest surveyed street.
	for target:Vector2 in district.plan.departure.slice(1):
		var budget:=ceili((car.center.distance_to(target)+8.)*32.)
		while car.center.distance_to(target)>.18 and budget>0:
			var error:=car.direction().angle_to(target-car.center)
			var throttle:=clampf(car.center.distance_to(target)*.03,.065,.17)
			car.drive(Vector2(clampf(error*3.3,-1.,1.),-throttle),false,.025)
			budget-=1
		if car.center.distance_to(target)>.18:
			check(false,"Driveway blocked at %s approaching %s"%[car.center,target])
			return
	check(car.leave()==Vector2.INF,"Can exit a moving vehicle")
	while car.speed>0.:car.drive(Vector2.ZERO,true,.025)
	check(district.ground.road_distance(car.center)<.4,"Departure misses surveyed street")
	check(car.leave()==Vector2.INF,"Can park in a traffic lane")
	var manor:=district.plant(district.estate)
	check(manor.properties.has(district.estate.id),"Missing manor")
	print("Walked from the apartment to sidewalk, entered from bay, reached host and returned. Manor ",district.estate.id)

func range_path(path:Array) -> Array:
	var back:=path.slice(0,-1)
	back.reverse()
	return back

func build_route() -> void:
	var stair:=district.stairs
	var turn:=stair.TURN+.62
	route=[stair.point(0.,.85),stair.point(.78,.85),stair.point(.78,turn),stair.point(-.78,turn),stair.point(-.78,.85),stair.point(2.35,.85)]
	# The apartment and parking court can face different streets. Trace
	# both legs on the same public sidewalks and crossings the visitors use.
	var gate:=Vector2(route[-1].x,district.trip.unit.road-10.*stair.facing)
	var pavement:Vector2=district.plan.path[-3]
	var walks:=Sidewalks.new()
	walks.network(district.ground,(gate+pavement)*.5)
	var start:=walks.gate(gate)
	var end:=walks.gate(pavement)
	if start<0 or end<0:
		check(false,"Missing public approach between %s (%d) and %s (%d)"%[gate,start,pavement,end])
		return
	var points:=walks.graph.get_point_path(start,end)
	if points.is_empty():
		check(false,"Disconnected public approaches between %s and %s"%[gate,pavement])
		return
	sidewalk=[gate]
	for p:Vector2 in points:
		if sidewalk[-1].distance_to(p)>.01:sidewalk.append(p)
	if sidewalk[-1].distance_to(pavement)>.01:sidewalk.append(pavement)
	route.append_array(sidewalk)
	route.append_array(district.plan.path.slice(-2))
	for i in range(district.plan.path.size()-4,1,-1):sidewalk.append(district.plan.path[i])

func road_trip() -> void:
	inbound=false
	manor_stop=0
	route.clear()
	next_stop=0
	goal="Manor"
	route.append_array(district.plan.departure.slice(1))
	var entrance:=Neighborhood.point(district.estate.entrance)
	for pair in district.trip.route:
		var p:=Neighborhood.point(pair)
		if p!=route[-1]:route.append(p)
		if p==entrance and not manor_stop:
			var court:=district.center+Vector2(0.,16.*district.manor_side)
			route.append(court)
			manor_stop=route.size()-1
			# Arc across the 40 m court to return to the gate facing out.
			route.append(court+Vector2(8.,-4.*district.manor_side))
			route.append(court+Vector2(10.,4.*district.manor_side))
			route.append(court+Vector2(0.,12.*district.manor_side))
			route.append(entrance)

	visited_manor=false
	var along:Vector2=(route[-1]-route[-2]).normalized()
	route.append(route[-1]+along*18.)

func head_home() -> void:
	# Reverse the public route. Remove the private drive and cancel any
	# immediate retracing where the manor sits on a cul-de-sac.
	var coast:=Neighborhood.point(district.trip.route[-1])
	var outward:Vector2=(coast-Neighborhood.point(district.trip.route[-2])).normalized()
	var across:=outward.orthogonal()
	route=[car.center,coast+outward*22.+across*8.,coast+outward*14.+across*10.,coast]
	for i in range(district.trip.route.size()-2,-1,-1):
		var p:=Neighborhood.point(district.trip.route[i])
		if route.size()>=2 and route[-2]==p:route.pop_back()
		else:route.append(p)
	for i in range(district.plan.departure.size()-1,-1,-1):
		var p:Vector2=district.plan.departure[i]
		if p!=route[-1]:route.append(p)
	goal="Public parking"
	inbound=true
	next_stop=1

func notify_driver(text:String) -> void:
	note=text
	message_time=2.5

func interact() -> void:
	if car.driver:
		var p:=car.leave()
		if p==Vector2.INF:
			notify_driver("Stop clear of the traffic lanes with space beside the car.")
			return
		player=p
		district.gallery=district.ground.height_at(p)
		aim=car.yaw
		if inbound and car.center.distance_to(district.plan.bay)<4.:walk_home()
		tilt=-.08
	elif car.near_door(player):
		car.driver=true
		if goal in ["Host stand","Parking","Apartment"]:road_trip()
		elif not inbound and car.center.distance_to(Neighborhood.point(district.trip.route[-1]))<38.:head_home()
	elif district.at_host(player,aim,tilt):
		var path:Array=district.plan.path
		route.assign(range_path(path))
		next_stop=0
		goal="Parking"
		notify_driver("Host stand reached. The car is in the public lot.")

func movement(dt:float) -> void:
	var axes:=Vector2(float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W))).limit_length()
	var held:=Input.is_key_pressed(KEY_E)
	if held and not used:interact()
	used=held
	if car.driver:
		car.drive(axes,Input.is_key_pressed(KEY_SPACE),dt)
		player=car.center
		return
	var step:=axes.rotated(-aim)*dt*(5.8 if Input.is_key_pressed(KEY_SHIFT) else 3.55)
	if step.x:player=district.walk(player,Vector2(step.x,0.))
	if step.y:player=district.walk(player,Vector2(0.,step.y))
	aim+=district.turn_delta
	district.turn_delta=0.

func view(dt:float) -> void:
	var cursor:=root.get_mouse_position()
	var drag:=cursor-mouse if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) else Vector2.ZERO
	mouse=cursor
	var arrow:=Vector2(float(Input.is_key_pressed(KEY_RIGHT))-float(Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_DOWN))-float(Input.is_key_pressed(KEY_UP)))
	if car.driver:
		var head:=car.position+Vector3.UP*1.1
		var back:=head+car.basis.z*6.2+Vector3.UP*2.15
		# Never send the chase camera through the garage or a slope.
		for i in range(1,17):
			var p:=head.lerp(back,i/16.)
			var at:=Neighborhood.flat(p)
			if not district.clear_at(at,at,.15,false) or p.y<district.ground.height_at(at)+.25:
				back=head.lerp(back,(i-1.)/16.)
				if i<6:back=car.position+Vector3.UP*1.7+car.basis.z*.2
				break
		camera.position=back
		camera.look_at(head-car.basis.z*3.)
	else:
		aim=wrapf(aim-arrow.x*dt*1.9-drag.x*.004,-PI,PI)
		tilt=clampf(tilt-arrow.y*dt*1.7-drag.y*.004,-1.34,1.3)
		camera.position=Neighborhood.world(player,district.gallery+Neighborhood.EYE)
		camera.rotation=Vector3(tilt,aim,0.)

func directions() -> String:
	if goal=="Manor" and not inbound and manor_stop>0 and not visited_manor and player.distance_to(route[manor_stop])<30.:
		if car.driver:return "Manor court    ·    Stop and step out to tour the house"
		var tour:Neighborhood.Tour=district.tours[district.estate.id]
		if tour.bounds.has_point(player):
			visited_manor=true
			next_stop=manor_stop+1
			goal="Shore"
		else:return guide("Manor entrance",tour.door)
	if goal=="Shore" and not car.driver and visited_manor and not inbound:return guide("Return to the car",car.center)
	var radius:=(3. if inbound or absi(next_stop-manor_stop)<=3 else 8.) if car.driver else .74
	while next_stop<route.size() and player.distance_to(route[next_stop])<radius:
		if goal=="Manor" and next_stop==manor_stop:goal="Shore"
		next_stop+=1
	if next_stop>=route.size():
		if goal=="Host stand":return "Face the host stand inside the door"
		if goal=="Parking":return guide("Driver door",car.center)
		if goal=="Apartment":
			var flat:Neighborhood.Tour=district.tours[district.trip.unit.id]
			if flat.bounds.has_point(player) and absf(district.gallery-flat.base)<.1:return "Home    ·    Esc    End tour"
			return guide("Apartment entrance",flat.door)
		if inbound:return "Public parking    ·    Step out to return to the apartment"
		return "Coastal path    ·    Water ahead"
	return guide(goal,route[next_stop])

func guide(label:String,point:Vector2) -> String:
	var delta:=point-player
	var angle:=Vector2.UP.rotated(-car.yaw if car.driver else -aim).angle_to(delta)
	var bearing:=posmod(roundi(angle*4./PI),8)
	var arrow:String=["↑","↗","→","↘","↓","↙","←","↖"][bearing]
	return "%s    %s    %.1f m"%[label,arrow,delta.length()]

func _process(delta:float) -> bool:
	if not playing:return false
	if Input.is_key_pressed(KEY_ESCAPE):return true
	if not root.has_focus():return false
	var dt:=minf(delta,.1)
	var steps:=maxi(1,ceili(dt*100.))
	for i in steps:movement(dt/steps)
	district.stream(player)
	view(dt)
	district.tick(player,dt,camera)
	message_time-=dt
	var hint:="WASD    Walk      Arrows or right drag    Look      Shift    Run      Esc    Leave"
	if car.driver:hint="%d km/h      WASD    Drive      Space    Brake      E    Step out"%roundi(absf(car.speed)*3.6)
	elif car.near_door(player):hint="E    Get in the car"
	elif district.at_host(player,aim,tilt):hint="E    Check in at the host stand"
	hud.text=directions()+"\n"+(note if message_time>0. else hint)
	return false

# Exercise the same steering and car footprint as manual driving. Keep
# consecutive samples within a tyre's width. Never relocate the vehicle.
func journey() -> void:
	await drive_route()
	if failed:return
	player=car.center
	interact()
	check(not car.driver,"Cannot leave the car on dry land beyond the coastal path")
	if failed:return
	var dry:=player
	var outward:Vector2=(district.ground.beach-district.ground.turn).normalized()
	var edge:Vector2=dry+outward*(39.-(dry-district.ground.beach).dot(outward))
	if not leg(edge):return
	await capture("shore",edge,edge+outward*6.,district.gallery)
	check(district.ground.water_at(edge+outward*2.),"Outer water missing")
	if not leg(dry):return
	interact()
	if not car.driver or not inbound:
		check(false,"Cannot get back in the car at the shore")
		return
	await drive_route()
	if failed:return
	player=car.center
	interact()
	check(not car.driver,"Blocked parking exit on return")
	if failed:return
	check(goal=="Apartment","Missing directions to the flat")
	if failed:return
	var flat:Neighborhood.Tour=district.tours[district.trip.unit.id]
	for p:Vector2 in route:
		if p==route[-1]:
			for i in 17:district.tick(player,.02,camera)
		if not leg(p):return
	check(flat.bounds.has_point(player) and absf(district.gallery-flat.base)<.02,"Missed the upper flat")
	print("Drove to the manor and coast in ",district.region," and returned to the apartment.")

func drive_route() -> void:
	var last_tile:=Vector2i(-1,-1)
	# verify() has driven to the first public road already.
	for i in range(1 if inbound else district.plan.departure.size()-1,route.size()):
		var dest:=route[i]
		var court:=(i<=3 or i>=route.size()-3) if inbound else absi(i-manor_stop)<=3
		var close:=.94 if i==route.size()-1 else 2.9 if court else 6.
		var budget:=ceili((car.center.distance_to(dest)+50.)*12.)
		while car.center.distance_to(dest)>close:
			budget-=1
			if budget<=0:
				check(false,"Drive blocked at %s on leg %d to %s"%[car.center,i,dest])
				return
			var error:=car.direction().angle_to(dest-car.center)
			var throttle:=.16 if court or absf(error)>.16 or car.center.distance_to(dest)<22. else .43
			car.drive(Vector2(clampf(error*3.3,-1.,1.),-throttle),false,.035)
			var key:=Vector2i((car.center/80.).floor())
			if key!=last_tile:
				last_tile=key
				district.stream(car.center)
				await process_frame
			if car.speed==0.:
				check(false,"Collision at %s on leg %d to %s"%[car.center,i,dest])
				return
		if i==route.size()-1 or (not inbound and i==manor_stop):
			while car.speed>0.:car.drive(Vector2.ZERO,true,.035)
			if i==route.size()-1:return
			player=car.center
			interact()
			check(not car.driver,"Cannot park on the manor court")
			if failed:return
			if not await visit_manor():return
			interact()
			check(car.driver and visited_manor,"Cannot return to car after touring")

func visit_manor() -> bool:
	var house:Neighborhood.Tour=district.tours[district.estate.id]
	var approach:=house.door+Vector2(0.,house.side*.87)
	var start:=player
	var along:=player+car.direction()*3.45
	var foot:=Vector2(approach.x,along.y)
	await capture("estate",player,house.door,district.gallery)
	for p in [along,foot,approach]:
		if not leg(p):return false
	for i in 17:district.tick(player,.02,camera)
	if not leg(house.door-Vector2(0.,house.side*.75)):return false
	directions()
	if not house.bounds.has_point(player):
		check(false,"Stopped at the threshold")
		return false
	for p in [approach,foot,along,start]:
		if not leg(p):return false
	return true

func walk_home() -> void:
	var stair:=district.stairs
	var turn:=stair.TURN+.62
	var porch:=stair.point(2.35,.85)
	# Clear the actual bumper before turning towards the sidewalk.
	var flat:Neighborhood.Tour=district.tours[district.trip.unit.id]
	route=[player-car.direction()*2.95]
	for i in range(sidewalk.size()-1,-1,-1):route.append(sidewalk[i])
	route.append_array([porch,
		stair.point(-.78,.85),stair.point(-.78,turn),stair.point(.78,turn),
		stair.point(.78,.85),stair.point(0.,.85),flat.door-Vector2(0.,flat.side*.75)])
	next_stop=0
	goal="Apartment"

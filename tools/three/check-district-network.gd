extends "check-commute-street.gd"
## Survey coverage, saved curbs, crossings and a Gulf Coast bridge.
const Roads=preload("res://scripts/district_roads.gd")
const SIZE:=Vector2(3000,2240)

func check_corridors(roads:Roads,region:String) -> void:
	var dry:=0
	var served:=0
	var isolated:=0
	for i in roads.base.size():
		var edge:=roads.base[i]
		var x:=i%roads.stride
		var y:=floori(float(i)/roads.stride)
		if edge&16 and not (x and roads.base[i-1]&16 or roads.base[i+1]&16):isolated+=1
		if edge&32 and not (y and roads.base[i-roads.stride]&32 or roads.base[i+roads.stride]&32):isolated+=1
		if x==roads.cells.x or y==roads.cells.y or roads.rows[y][x]!=".":continue
		dry+=2
		served+=(edge&1)+(roads.base[i+roads.stride]&1)
	check(isolated==0,region+" marked a single block as a main road")
	check(served>.85*dry,region+" lost residential street frontage")

func check_traffic(roads:Roads,region:String) -> void:
	var fleet:=preload("res://scripts/commute_activity.gd").new()
	fleet.street={"roads":roads}
	fleet.rng.seed=640
	var seen:=0
	for i in range(0,roads.links.size(),23):
		if not roads.links[i]&3:continue
		var dir:=Vector2.RIGHT if roads.links[i]&1 else Vector2.DOWN
		var p:=roads.graph.get_point_position(i)+dir*20.
		for lane in [1.7,5.6]:
			var actor:={}
			if not fleet.itinerary(actor,p,dir,lane,20.):continue
			var curve:Curve2D=actor.itinerary
			seen+=1
			for j in range(0,int(curve.get_baked_length()),2):
				var at:=curve.sample_baked(j)
				if roads.contains(at,4. if lane<4. else 6.4):continue
				check(false,region+" traffic outside road "+str(at)+" lane "+str(lane))
				fleet.free()
				return
	check(seen>24,region+" traffic did not follow enough roads")
	fleet.free()

func check_network() -> void:
	var total:=0
	var names:=0
	for region in Roads.GRID.REGIONS:
		var roads:=Roads.new()
		var park:={"x":82.8,"z":171.,"kind":"street"}
		roads.setup(region,SIZE,[home,cafe],{"parking":park})
		check_corridors(roads,region)
		roads._build()
		var ids:=roads.graph.get_point_ids()
		var visited:={}
		var todo:=[ids[0]]
		var degree:=0
		var segments:=0
		while todo:
			var n:int=todo.pop_back()
			if visited.has(n):continue
			visited[n]=true
			var next:=roads.graph.get_point_connections(n)
			degree=maxi(degree,next.size())
			segments+=next.size()
			for j in next:
				if not visited.has(j):todo.append(j)
		check(visited.size()==ids.size() and degree<=4,region+" road graph has detached streets or overloaded crossings")
		check(segments<15000 and segments>1000,region+" did not use the sparse network")
		check(roads.chart and roads.terrain and roads.labels,region+" missing regional data")
		check(roads.terrain.get_width()==900 and roads.banks.has(255),region+" missing natural water")
		check(roads.contains(Vector2(82.8,171.),4.),region+" lost a parked vehicle")
		check(roads.contains(Vector2(170.,160.),4.) and roads.contains(Vector2(230.,200.),4.),region+" lost a previous entrance")
		check_traffic(roads,region)
		for n in range(0,ids.size(),50):
			var p:=roads.graph.get_point_position(ids[n])
			var q:=roads.curb_point(p+Vector2(28.,15.))
			check(roads.path(p,q).size()>=2 and roads.contains(q,4.),region+" unreachable dropped pin")
		total+=segments>>1
		names+=roads.labels.size()
		var legacy:=[]
		for i in range(0,roads.links.size(),3):
			if not roads.links[i]&12:continue
			var at:=roads.graph.get_point_position(i)
			legacy.append({"x":at.x+(-10. if roads.links[i]&8 else 10.),"z":at.y+10.,"facing":-1})
		roads.refresh(legacy)
		for edge in roads.arms:
			if edge&48 and edge&15:
				check(false,region+" legacy approach created an acute junction")
				break
	print("Districts ",Roads.GRID.REGIONS.size()," segments ",total," labels ",names)

func drive_bridge() -> void:
	# Stream the 3D bridge and both approaches while driving in the
	# eastbound lane. The pedestrian rails must leave the roadway clear.
	var data:=gulf()
	data.vehicle=fixture(13.).vehicle
	data.resume={"vehicle":data.vehicle,"x":1690.,"z":1441.7,"yaw":-PI*.5}
	var b:=make(data)
	b.activity.set_process(false)
	b.driving=true
	b.speed=12.
	for i in 900:
		b.drive(Vector2.UP,1./90.)
		if i%30==0:
			b.stream()
			b.build_more(100)
			check(b.legal_pose(b.position_2d,b.yaw) and not b.roads.water(b.position_2d),"Bridge lane left the road")
	check(b.position_2d.x>1890. and b.speed>20.,"Manual driving stopped on Gulf bridge "+str(b.position_2d))
	b.free()

func gulf() -> Dictionary:
	var data:=fixture(13.)
	data.regionId="us-gulf-coast"
	data.regionName="Gulf Coast"
	data.vehicle=""
	data.places.clear()
	for where in [[1550,1210,-1,"Cypress Quay"],[1590,1650,-1,"Port Mercy"],[1910,1990,1,"Pelican Yard"],
		[1910,590,1,"New District"],[570,850,-1,"Bayou Red"],[1090,850,-1,"The Night Boat"],[1930,1090,-1,"Brass Lamp"]]:
		var place:=cafe.merged({"id":where[3],"name":where[3],"x":where[0],"z":where[1],"facing":where[2]},true)
		if place.id=="Cypress Quay":place.address="1255 Girod Street"
		data.places.append(place)
	data.origin=home.merged({"x":1530,"z":1450},true)
	data.places.append(data.origin)
	for chunk in data.chunks:
		chunk.x+=10
		chunk.z+=8
		for site in chunk.buildings:
			site.x+=1600
			site.z+=1280
	data.origin.address="5253 Calliope Street"
	return data

func run() -> void:
	if not configure_benchmark():return
	check_network()
	drive_bridge()
	var b:=make(gulf())
	b.activity.set_process(false)
	b.hud.show_map()
	await shot("gulf-overview")
	b.hud.factor=1.05
	b.hud.recenter(Vector2(1430.,1140.))
	b.hud.focus_pin(b.places[0])
	await shot("gulf-streets")
	b.hud.factor=2.15
	b.hud.recenter(Vector2(1700.,1370.))
	await shot("gulf-neighborhood")
	b.hud.close_map()
	b.hud.hide()
	b.position_2d=Vector2(1780.,1441.)
	b.refresh_ring()
	b.build_more(100)
	b.yaw=PI*.63
	b.pitch=-.13
	b.update_camera()
	check(b.legal_pose(b.position_2d,b.yaw),"Bridge closed to traffic")
	check(not b.walkable(Vector2(1780.,1451.)),"Walked into the river")
	await shot("gulf-bridge")
	b.lens.position=Vector3(1775.,44.,1460.)
	b.lens.look_at(Vector3(1818.,0.,1440.))
	await shot("gulf-river")
	b.queue_free()
	await process_frame
	print("District atlas ",errors)
	quit(0 if errors.is_empty() else 1)

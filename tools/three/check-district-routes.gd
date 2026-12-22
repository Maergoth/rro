extends "check-commute-street.gd"
## Exercise the real steering integrator at curb exits, cut-throughs and pins.
const Roads=preload("res://scripts/district_roads.gd")
const Route=preload("res://scripts/commute_route.gd")
var rng:=RandomNumberGenerator.new()
var count:=0
var invalid:=0
var poses:=0
var pins:=0
var diagonal:=0
var elapsed:=0
var peak:=0
var graph_peak:=0
var plans:=[]
var turn_max:=0.
var turn_jump:=""

func random_slot(b:Street) -> Dictionary:
	var pick:=Vector2(rng.randf_range(8.,b.extent.x-8.),rng.randf_range(8.,b.extent.y-8.))
	return b.street_slot(pick,0.)

func pin(slot:Dictionary) -> Dictionary:
	return {"kind":"pin","slot":slot,"name":"Dropped pin","id":"pin","x":slot.x,"z":slot.z,"facing":-1}

func test(b:Street,start:Dictionary,place:Dictionary) -> void:
	count+=1
	b.driving=true
	b.speed=0.
	b.yaw=start.yaw
	b.position_2d=Street.point(start)
	b.destination=place
	var t0:=Time.get_ticks_usec()
	b.plan_route()
	var cost:=Time.get_ticks_usec()-t0
	peak=maxi(peak,cost)
	elapsed+=cost
	plans.append(cost)
	var route:=b.route
	if place.kind=="pin":
		pins+=1
		check(route.slot==place.slot,"Pin parking changed")
	var end:=Route.target(place)
	if place.kind=="home":end.x=route.slot.x
	var valid:=true
	var used:=false
	for i in 15000:
		var before:=b.yaw
		var done:=route.advance(b,1./30.)
		var change:=absf(angle_difference(before,b.yaw))
		if change>turn_max:
			turn_max=change
			turn_jump=str([count,Street.point(start),end,b.position_2d,before,b.yaw])
		poses+=1
		if not used and b.roads.diagonal(b.position_2d):
			var separation:Vector2=(b.position_2d-(b.position_2d/40.).round()*40.).abs()
			used=minf(separation.x,separation.y)>4.
		if valid and not b.legal_pose(b.position_2d,b.yaw):
			valid=false
			invalid+=1
			if invalid<=4:print("Off road ",count," ",Street.point(start)," → ",end," at ",b.position_2d," yaw ",b.yaw)
		if done:break
	if used:diagonal+=1
	check(b.position_2d.distance_to(end)<5.1,"Missed curb from %s to %s"%[Street.point(start),end])

func run() -> void:
	rng.seed=6178
	var data:=fixture(12.)
	var b:=make(data)
	b.car_width=2.11
	b.car_length=5.27
	for actor in b.activity.cars:actor.node.hide()
	# Existing saves and standalone clients without any precomputed roads.
	var legacy:=Route.new()
	# Use the saved curb verbatim. Projecting it onto today's map first
	# would move the legacy stop if that district's cross street moved.
	var old_pin:=pin({"kind":"street","x":42.8,"z":184.,"yaw":0.})
	legacy.plan({"driving":true,"speed":0.,"destination":old_pin,"position_2d":Vector2(157.2,224.),"yaw":0.})
	check(legacy.slot==old_pin.slot and legacy.length>140.,"Legacy view without a road graph")
	b.roads=Roads.new()
	for i in 18:test(b,random_slot(b),pin(random_slot(b)))
	# A cross-district sample along actual regional grids.
	b.extent=Vector2(3000,2240)
	for region in Roads.GRID.REGIONS:
		b.roads.setup(region,b.extent,[cafe,home])
		var begin:=Time.get_ticks_usec()
		b.roads._build()
		graph_peak=maxi(graph_peak,Time.get_ticks_usec()-begin)
		if region=="us-gulf-coast":
			var start:=Vector2(330.,920.)
			var finish:=Vector2(1130.,600.)
			var path:=b.roads.path(start,finish)
			check(path.size()==4,"Earhart trip should need two turns, got "+str(path))
			check(b.roads.path(Vector2(1120.,1440.),Vector2(2100.,1440.)).size()==2,"Gulf crossing needs a detour")
			test(b,b.street_slot(start,-PI*.5),pin(b.street_slot(finish,-PI*.5)))
			check(b.route.turns.size()==2,"Automatic trip took extra turns")
			test(b,b.street_slot(Vector2(1120.,1440.),0.),pin(b.street_slot(Vector2(2100.,1440.),0.)))
			test(b,b.street_slot(start,0.),home)
			var hud_path:=b.hud.route(b.position_2d,home)
			check(hud_path[-1]==Street.point(b.route.slot),"Satnav and driver disagree on the garage")
		elif region=="ca-british-columbia":
			test(b,b.street_slot(Vector2(1550.,40.),0.),pin(b.street_slot(Vector2(1210.,800.),0.)))
		for i in 5:test(b,random_slot(b),pin(random_slot(b)) if i%2 else cafe if i==0 else home)
	# Force the turn combinations that take the short lane out of an angled street.
	b.extent=Vector2(400,400)
	b.roads.setup("test",b.extent,[])
	b.roads.rows=["..........",".XXXXX....","..XYX.Y...",".YXYYXXY..","..YXXXY...",".Y..XX....",".X..YY....","...Y.X...."]
	b.roads.refresh([home,cafe])
	check(b.roads.at(Vector2i(4,4))=="." and b.roads.at(Vector2i(5,4))==".","Addresses retain their regular access road")
	for i in 120:test(b,random_slot(b),pin(random_slot(b)) if i%3 else cafe if i%2 else home)
	for slope in [-1.,1.]:
		var middle:=Vector2(100.,100.) if slope>0. else Vector2(140.,100.)
		var way:=Vector2(1.,slope).normalized()
		for k in [-1.,1.]:
			for u in [-21.,-13.,0.,13.,21.]:
				var from:Vector2=middle+way*u+way.orthogonal()*(Route.LANE*k)
				var point:={"x":from.x,"z":from.y,"yaw":0.}
				check(b.roads.diagonal(from),"Mid-route test starts on a diagonal")
				for i in 8:test(b,point,pin(random_slot(b)) if i<6 else cafe if i==6 else home)
	for i in 8:
		var at:=Vector2(80,80)+Vector2.from_angle(i*PI*.25)*8.2
		for j in 8:
			var stop:=Vector2(80,80)+Vector2.from_angle(j*PI*.25)*8.2
			test(b,b.street_slot(at,0.),pin(b.street_slot(stop,0.)))
	for i in 240:
		var from:=Vector2(rng.randf_range(88.,112.),77.2)
		var stop:=Vector2(from.x+rng.randf_range(-14.,14.),82.8 if i%2 else 77.2)
		test(b,b.street_slot(from,0.),pin(b.street_slot(stop,0.)))
	check(invalid==0,"Off-road trips "+str(invalid))
	check(rad_to_deg(turn_max)<5.5,"Sharp camera pivot "+turn_jump)
	print("Peak steering ",rad_to_deg(turn_max)," degrees in 33 ms ",turn_jump)
	check(diagonal>0,"No diagonal used")
	plans.sort()
	print("Graph peak ",graph_peak*.001," ms  plan p95 ",plans[floori(plans.size()*.95)]*.001," ms")
	print("District autopilot  ",count," routes, ",diagonal," diagonal, ",pins," pins, ",poses," poses, plan avg ",elapsed/float(count)/1000.," ms, peak ",peak*.001," ms")
	b.queue_free()
	await process_frame
	print("Route checks ",errors)
	quit(0 if errors.is_empty() else 1)

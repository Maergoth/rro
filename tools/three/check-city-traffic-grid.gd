extends SceneTree
## Headless comparison with the former all-pairs car scan and uncached terrain.
const Traffic=preload("res://scripts/city_traffic.gd")
const Terrain=preload("res://scripts/city_terrain.gd")

class UncachedTerrain extends Terrain:
	func vertex_height(p:Vector2) -> float:
		return Terrain.Patch.vertex_height(p,pads,elevation)

var rng:=RandomNumberGenerator.new()
var failures:=PackedStringArray()
var comparisons:=0
var finite_gaps:=0

func check(ok:bool,message:String) -> void:
	if not ok and failures.size()<12:failures.append(message)

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	rng.seed=24291
	check_traffic()
	check_grounding()
	for reason:String in failures:push_error(reason)
	if failures.is_empty():print("Exact traffic gaps: %d (%d finite). Terrain heights, wheel poses, eviction and pad invalidation passed."%[comparisons,finite_gaps])
	quit(0 if failures.is_empty() else 1)

func exhaustive(car:Dictionary,active:Array) -> float:
	var gap:=INF
	for other:Dictionary in active:
		if car.id==other.id or car.point.distance_squared_to(other.point)>400.:continue
		for offset:float in [-.32,0.,.32]:
			gap=minf(gap,Traffic.clearance(car,other.point+other.dir*offset*other.span.x,other.span.y*.55))
	return gap

func vehicle(flow:Traffic,p:Vector2,dir:Vector2) -> Dictionary:
	var circuit:=Traffic.Circuit.new()
	circuit.append(p-dir*60.)
	circuit.append(p+dir*60.)
	circuit.speed=18.
	var id:=Vector2i(flow.cars.size(),-1)
	var car:={"id":id,"path":circuit,"d":60.,"pace":12.,"point":p,"dir":dir,"span":Vector2(4.8,2.)}
	flow.cars[id]=car
	return car

func check_traffic() -> void:
	var flow:=Traffic.new()
	flow.city={"car":null,"peers":{"others":{}}}
	var lead:=vehicle(flow,Vector2(47.8,0.),Vector2.RIGHT)
	var oncoming:=vehicle(flow,Vector2(72.1,0.),Vector2.LEFT)
	for i in 6:vehicle(flow,Vector2(1000.,i*11.),Vector2.UP)
	var active:=flow.cars.values()
	var cells:=Traffic.traffic_cells(active)
	check(not cells.is_empty(),"No grid for eight vehicles")
	check(flow.traffic_gap(oncoming,cells)==INF,"Distant vehicle blocked oncoming car")
	# Cross x=48m. The oncoming car no longer searches the lead car's old cell.
	lead.path.speed=75.
	lead.pace=75.
	flow.advance(lead,[],.12,cells)
	var expected:=exhaustive(oncoming,active)
	check(expected<INF and flow.traffic_gap(oncoming,cells)==expected,"Moved vehicle missed by next car")
	for x in [-72.,-24.,24.,72.]:
		lead.point=Vector2(x,0.)
		for d in [19.999,20.,20.001]:
			oncoming.point=lead.point+Vector2.RIGHT*d
			cells=Traffic.traffic_cells(active)
			expected=exhaustive(lead,active)
			check((expected<INF)==(d<=20.) and flow.traffic_gap(lead,cells)==expected,"20m boundary mismatch at %s, %s"%[x,d])
	for count in [1,7,8,16,48,96]:
		for sample in 12:
			flow.cars.clear()
			var origin:=Vector2(11760.,8640.) if sample%2==0 else Vector2(-24.,24.)
			for i in count:
				var p:=origin+Vector2(rng.randf_range(-55.,55.),rng.randf_range(-55.,55.))
				var dir:=Vector2.RIGHT.rotated(rng.randf_range(-PI,PI))
				var car:=vehicle(flow,p,dir)
				car.pace=rng.randf_range(0.,18.)
				car.span=Vector2(rng.randf_range(2.9,6.),rng.randf_range(1.5,2.4))
			active=flow.cars.values()
			for frame in 3:
				cells=Traffic.traffic_cells(active)
				for car:Dictionary in active:
					expected=exhaustive(car,active)
					comparisons+=1
					if expected<INF:finite_gaps+=1
					check(flow.traffic_gap(car,cells)==expected,"Gap mismatch at %s for %s"%[car.point,car.id])
					flow.advance(car,[],.12,cells)
	check(finite_gaps>100,"Random traffic did not exercise enough real braking gaps")
	flow.free()

func check_grounding() -> void:
	var cached:=Terrain.new()
	var raw:=UncachedTerrain.new()
	var car:=Node3D.new()
	var reference:=Node3D.new()
	for ground:Terrain in [cached,raw]:
		ground.elevation.resize(Terrain.STRIDE*(Terrain.CELLS.y+1))
		for i in ground.elevation.size():ground.elevation[i]=(i*7)%531
		ground.add_pad(Rect2(122.5,137.3,25.,20.),12.34)
	var corner:=Vector2(160.,160.)
	var original:=cached.height_at(corner)
	var contacts:=[Terrain.Contact.new(),Terrain.Contact.new(),Terrain.Contact.new(),Terrain.Contact.new()]
	var probe:=Terrain.Contact.new()
	for phase in 2:
		if phase==1:
			for ground:Terrain in [cached,raw]:ground.add_pad(Rect2(153.25,155.75,16.,12.),-8.35)
			check(cached.vertex_cache.is_empty(),"Added pad left stale cached vertices")
			check(cached.height_at(corner)!=original and cached.height_at(corner)==raw.height_at(corner),"Stale four-tile seam after pad placement")
		check(probe.sample(cached,corner+Vector2(.2,.3))==raw.height_at(corner+Vector2(.2,.3)),"Stale contact after pad placement")
		for i in 256:
			var p:=corner+Vector2(rng.randf_range(-40.,25.),rng.randf_range(-25.,25.))
			var dir:=Vector2.RIGHT.rotated(rng.randf_range(-PI,PI))
			check(cached.height_at(p)==raw.height_at(p),"Height mismatch at %s"%p)
			Traffic.Vehicle.ground_car(car,cached,p,dir,Vector2(4.8,2.),contacts)
			Traffic.Vehicle.ground_car(reference,raw,p,dir,Vector2(4.8,2.))
			check(car.transform==reference.transform,"Vehicle pose mismatch at %s"%p)
		for i in range(-860,861):
			var p:=corner+Vector2(i*.0625,7.*sin(i*.026))
			var dir:=Vector2.RIGHT.rotated(.37*cos(i*.026))
			Traffic.Vehicle.ground_car(car,cached,p,dir,Vector2(4.8,2.),contacts)
			Traffic.Vehicle.ground_car(reference,raw,p,dir,Vector2(4.8,2.))
			check(car.transform==reference.transform,"Rolling contact mismatch at %s"%p)
	for i in Terrain.VERTEX_LIMIT+24:
		var p:=Vector2((i%128)*10.,floori(i/128.)*10.)
		check(cached.vertex_height(p)==raw.vertex_height(p),"Vertex mismatch at %s"%p)
	check(cached.vertex_cache.size()==Terrain.VERTEX_LIMIT and cached.vertex_order.size()==Terrain.VERTEX_LIMIT,"Vertex cache exceeded limit or evicted too many entries")
	check(cached.height_at(corner)==raw.height_at(corner),"Wrong height after ring wrap")
	car.free()
	reference.free()
	cached.free()
	raw.free()

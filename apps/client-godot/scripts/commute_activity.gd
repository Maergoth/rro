extends Node
## Passing traffic is scoped to this occupied street. No distant NPCs,
## persistent routes or server ticks. Reuse actors as they leave the fog.
const Route=preload("res://scripts/commute_route.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")
const ScaleGuide=preload("res://scripts/world_scale.gd")
const Actor=preload("res://runtime3d/wardrobe.gd")
const RelayPedestrian=preload("res://scripts/relay_pedestrian.gd")
const Import=preload("res://scripts/guest_meshes.gd").OutfitImport
const Appearance=preload("res://runtime3d/appearance.gd")
const Art=preload("res://scripts/vehicle_art.gd")
const ArtImport=preload("res://runtime3d/look_render.gd").ArtImport
const ROAD:=40.
const RADIUS:=90.
const MAX_CARS:=12
const MAX_WALKERS:=14
const EDGE:=2.69 # 4 m to the kerb less the widest half-body and clearance.
var passing:Dictionary={}
var street
var renderer
var rng:=RandomNumberGenerator.new()
var cars:Array[Dictionary]=[]
var walkers:Array[Dictionary]=[]
# Models in reserve have no route, collision, shadow or spawn time. They
# belong to the district and only join the simulation on a normal spawn.
var ready_cars:Array[Dictionary]=[]
var ready_walkers:Array[Actor]=[]
var fleet:Array[Dictionary]=[]
var pending:ArtImport
var task:=-1
var hour:=0.
var next_density:=0.
var signal_clock:=0.
var background_time:=0.
var shadows:=preload("res://scripts/street_shadows.gd").new()
var customers:=preload("res://scripts/guest_parking.gd").new()
var next_spawn:=0.
var counts:=Vector2i.ZERO
var anchor:=Vector2i(-1,-1)
var tint:Color
var outfit:Import
# Hold the worker-prepared skin and fabric maps until the first local
# rider or pedestrian binds them. Their materials own the pages afterward.
var actor_pages:Texture2DArray
var next_look:Dictionary
var next_walker:Actor
var next_parts:PackedStringArray
var window_scale:=Vector3.ONE
var window_mode:=false

func setup(owner_street,hour_local:float) -> void:
	street=owner_street
	renderer=street.vehicle_renderer
	hour=hour_local
	rng.randomize()
	signal_clock=rng.randf_range(0.,18.)
	tint=Color("747f9e").lerp(Color.WHITE,street.paint.get_shader_parameter("day"))
	street.add_child(self)
	add_to_group("room_lights")
	refresh_density()

func refresh_lighting() -> void:
	# Pausing on the phone suspends advance(), including its lighting update.
	# Refresh the current view without advancing vehicles or pedestrians.
	if street.is_visible_in_tree() or window_mode:
		street.sunlight.update(street,window_mode)

static func density(area:String,time:float) -> Vector2i:
	return local_density({"city":1.,"suburb":.64,"country":.32}[area],time)

static func local_density(population:float,time:float) -> Vector2i:
	var day:=smoothstep(4.,8.,time)*(1.-smoothstep(18.,23.8,time))
	var rush:=maxf(1.-absf(time-8.)/1.5,1.-absf(time-17.)/2.)
	var traffic:=population*clampf(.19+.61*day+maxf(0.,rush)*.24,0.,1.)
	return Vector2i(roundi(MAX_CARS*traffic),roundi(MAX_WALKERS*population*(.09+.91*day)))

func refresh_density() -> void:
	next_density=30.
	anchor=Vector2i((street.position_2d/ROAD).floor())
	var district:Vector2=street.position_2d/street.extent
	var d:=district.distance_to(Vector2(.5,.5))
	counts=density("city" if d<.21 else "suburb" if d<.42 else "country",hour)

func tint_new_meshes() -> void:
	for mat in renderer.contours:mat.set_shader_parameter("outdoor_tint",tint)
	renderer.contours.clear()

func _exit_tree() -> void:
	customers.retire()
	if task>=0:
		preload("res://scripts/worker_retirement.gd").submit(pending,task)
		task=-1
		pending=null

func choose_fleet(stock:Dictionary={}) -> void:
	# Draw without replacement. Everyday models appear in several finishes,
	# with occasional sports cars mixed in. Read the same trims as the lot.
	if not stock:stock=preload("res://scripts/street_preparation.gd").catalogue()
	customers.catalogue(stock)
	var pool:Array[Dictionary]=[]
	for item in stock.items:
		if item.get("bay")!="personal":continue
		var first:=rng.randi_range(0,item.variants.size()-1)
		var copies:=4 if item.recipe in ["mini","woody","trail","comet","rally"] else 1
		for n in mini(copies,item.variants.size()):
			var index:int=(first+n)%item.variants.size()
			var size:Array=item.variants[index].size
			pool.append({"code":item.code,"trim":index,"length":float(size[0]),"width":float(size[1])})
	for n in mini(MAX_CARS,pool.size()):
		var car:Dictionary=pool.pop_at(rng.randi_range(0,pool.size()-1))
		car.paint_seed=rng.randi_range(1,65535)
		fleet.append(car)

func car_ready(reserving:=false) -> bool:
	if ready_cars and not reserving:return true
	# Limit the work in flight to the single body needed next. All file I/O
	# and GLTF decoding run before the frame that attaches the new actor.
	if fleet.is_empty():choose_fleet()
	var index:=cars.size()+ready_cars.size()
	if index>=fleet.size():return false
	if not pending:
		var slot:Dictionary=fleet[index]
		pending=ArtImport.new(Art.path(slot.code,slot.trim))
		task=WorkerThreadPool.add_task(pending.parse,false,"Passing vehicle")
	if task>=0:
		if not WorkerThreadPool.is_task_completed(task):return false
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
	return true

func make_car() -> Dictionary:
	var car:Dictionary=fleet[cars.size()+ready_cars.size()]
	var root:=Node3D.new()
	var model:=Art.instance(renderer,car.code,car.trim,pending,car.paint_seed)
	pending=null
	root.add_child(model)
	model.rotation.y=PI*.5
	Art.contact(model,Vector2(car.length,car.width),-.011)
	car.node=root
	car.paint=renderer.contours.back()
	car.wheels=model.find_children("wheel*","Node3D",true,false)
	car.radius=car.wheels[0].position.y
	car.brake_hold=0.
	car.braking=false
	tint_new_meshes()
	root.hide()
	street.district.add_child(root)
	return car

static func roll(car:Dictionary,decelerating:bool,nearby:bool,dt:float) -> void:
	if decelerating or car.speed<.18:car.brake_hold=.42
	else:car.brake_hold=maxf(0.,car.brake_hold-dt)
	var braking:bool=car.brake_hold>0.
	if car.braking!=braking:
		car.paint.set_shader_parameter("braking",1. if braking else 0.)
		car.braking=braking
	if car.speed<=0.:return
	car.phase=fposmod(car.phase-car.speed*dt/car.radius,TAU)
	if nearby:
		for wheel:Node3D in car.wheels:wheel.rotation.z=car.phase

func stage_body(actor:Actor,parts:PackedStringArray) -> bool:
	# Import decoded the files on a worker. Attaching the skin and material
	# overrides still touches the renderer and can start shader compilations.
	# Split the work into small batches. A partial outfit is always attached
	# to its hidden rig so leaving the street mid-build is safe.
	if not actor.rig:
		actor.setup(renderer.load_art)
		actor_pages=null
		tint_new_meshes()
		return false
	var start:=Time.get_ticks_usec()
	for i in parts.size():
		if actor.active.has(parts[i]):continue
		if not actor.equip(parts.slice(0,i+1)):return false
		tint_new_meshes()
		if Time.get_ticks_usec()-start>=1100:return false
	return true

func wardrobe_ready(reserving:=false) -> bool:
	if ready_walkers and not reserving:return true
	# Both roles require the same base skeleton. Let the driver's import
	# finish first instead of decoding and installing it twice on arrival.
	if street.driver and not window_mode:return false
	var started:=Time.get_ticks_usec()
	if not outfit:
		var index:=walkers.size()+ready_walkers.size()
		if index==0:RelayPedestrian.prepare()
		next_look=Appearance.visitor(street.region+"/pedestrian/"+str(index),index)
		next_parts=Actor.outfit(next_look)
		outfit=Import.new(next_parts)
		if reserving:outfit.prefetch(renderer)
	var done:=outfit.advance(renderer)
	if done:
		if not next_walker:
			next_walker=Actor.new()
			next_walker.hide()
			street.district.add_child(next_walker)
		done=stage_body(next_walker,next_parts)
	Hitches.street_event(street,&"walker_part",started)
	return done

func make_walker() -> Node3D:
	var actor:=next_walker
	next_walker=null
	actor.style(next_look)
	actor.set_meta(&"street_look",next_look)
	outfit=null
	next_look={}
	actor.pose(1,0.)
	tint_new_meshes()
	# Fit once while the rig is still hidden. A recycled walker keeps the
	# same dye, pose and shadow materials anywhere on the street network.
	var detail:=RelayPedestrian.new(actor,actor.get_meta(&"street_look"))
	actor.set_meta(&"relay_tailoring",detail)
	detail.set_area(actor,true,street.sunlight)
	return actor

func pose_walker(body:Actor,phase:float,weight:float) -> void:
	body.pose(1,phase,weight)
	var detail:RelayPedestrian=body.get_meta(&"relay_tailoring")
	detail.walk(body,phase,weight)

# Only prebuild the current local density. Work that misses the loading
# window continues at the same indices even as spawns consume the reserve.
func reserve_needed() -> bool:
	return (cars.size()+ready_cars.size()<mini(counts.x,fleet.size())
		or (not street.driver and walkers.size()+ready_walkers.size()<counts.y))

func reserve_step() -> void:
	if cars.size()+ready_cars.size()<counts.x and car_ready(true):
		ready_cars.append(make_car())
		return
	if walkers.size()+ready_walkers.size()<counts.y and wardrobe_ready(true):
		ready_walkers.append(make_walker())

func add_one(group:Array[Dictionary],pedestrian:bool) -> void:
	var started:=Time.get_ticks_usec()
	var person:Dictionary
	if pedestrian:
		var actor:Actor=ready_walkers.pop_front() if ready_walkers else make_walker()
		# Keep random draws at activation, independent of load speed.
		actor.scale=Vector3.ONE*ScaleGuide.ACTOR*rng.randf_range(.95,1.05)
		person={"node":actor}
	else:person=ready_cars.pop_front() if ready_cars else make_car()
	person.normal_scale=person.node.scale
	person.node.scale=person.normal_scale*window_scale
	person.merge({"point":Vector2.ZERO,"dir":Vector2.RIGHT,"speed":0.,
		"cruise":rng.randf_range(1.1,1.64) if pedestrian else rng.randf_range(7.4,10.6),
		"phase":rng.randf()*TAU,"tick":0.,"fresh":true})
	group.append(person)
	Hitches.street_event(street,&"walker_load" if pedestrian else &"traffic_load",started)

func spawn(person:Dictionary,group:Array[Dictionary],pedestrian:bool) -> void:
	var center:Vector2=street.position_2d
	var lane:float=Route.LANE if not pedestrian else rng.randf_range(5.54,5.76)
	for attempt in 24:
		var dir:Vector2=[Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT][rng.randi_range(0,3)]
		var right:=Vector2(-dir.y,dir.x)
		var line:float=roundf(center.dot(right)/ROAD)*ROAD+lane+rng.randi_range(-1,1)*ROAD
		var distance:=rng.randf_range(12.,58.) if person.fresh else rng.randf_range(64.,74.)
		if window_mode and not person.fresh:distance=rng.randf_range(39.,53.)
		var p:Vector2=right*line+dir*(center.dot(dir)-distance)
		if not Rect2(Vector2.ZERO,street.extent).grow(-.1).has_point(p):continue
		if window_mode and not _in_frontage(p):continue
		if p.distance_squared_to(center)>RADIUS*RADIUS:continue
		if not pedestrian and street.car and not street.driving:
			var parked:=Vector2(street.car.position.x,street.car.position.z)
			if p.distance_squared_to(parked)<100.:continue
		if group.any(func(other):return other.node.visible and p.distance_squared_to(other.point)<(3. if pedestrian else 85.)):continue
		if street.roads and street.roads.base:
			var road_point:=p-lane*right
			var lead:=fposmod(-road_point.dot(dir),ROAD)
			if lead<8. or lead>32. or not street.roads.contains(road_point,.04):continue
			if not itinerary(person,road_point,dir,lane,lead):continue
		person.point=p
		person.dir=dir
		person.lane=line
		person.fresh=false
		person.node.rotation.y=-Vector2.UP.angle_to(dir)+(PI if pedestrian else 0.)
		if not pedestrian:pass_curb(person,0.)
		person.node.show()
		return

# Nearby actors take a short walk through the shared graph. No road
# search per frame, no traffic simulation beyond the existing radius.
func itinerary(actor:Dictionary,from:Vector2,dir:Vector2,lane:float,lead:float) -> bool:
	var roads=street.roads
	if not roads.graph:roads._build()
	var graph:AStar2D=roads.graph
	var cell:=Vector2i(((from+dir*lead)/ROAD).round())
	var node:int=cell.y*roads.stride+cell.x
	var prev:int=node-int(dir.x)-int(dir.y)*roads.stride
	if not graph.has_point(node) or not graph.has_point(prev) or not graph.are_points_connected(node,prev):return false
	# A newly generated through-trip can take another street. Don't keep
	# feeding a blocked approach behind cars that are already passing.
	var avoid:=-1
	var other_end:=-1
	if lane<4. and street.car and not street.driving and street.parking.get("kind")=="street":
		var at:=Vector2(street.car.position.x,street.car.position.z)
		var grid:=(at/ROAD).round()
		var d:=(at-grid*ROAD).abs()
		var horizontal:=d.y<d.x
		var heading:=Vector2.UP.rotated(-street.car.rotation.y)
		if minf(d.x,d.y)<2.55 or absf(heading.y if horizontal else heading.x)>.22:
			var col:=floori(at.x/ROAD) if horizontal else int(grid.x)
			var row:=int(grid.y) if horizontal else floori(at.y/ROAD)
			avoid=row*roads.stride+col
			other_end=avoid+(1 if horizontal else roads.stride)
			if mini(prev,node)==avoid and maxi(prev,node)==other_end:return false
	var chain:=PackedVector2Array([from,graph.get_point_position(node)])
	var crossings:=PackedVector2Array()
	for j in 8:
		var joins:=graph.get_point_connections(node)
		if joins.size()>2:crossings.append(chain[-1])
		if node==avoid or node==other_end:
			var blocked:=other_end if node==avoid else avoid
			if joins.has(blocked):joins.remove_at(joins.find(blocked))
		if joins.size()<2:break
		var straight:=node+(node-prev)
		var pick:=straight
		if not joins.has(straight) or rng.randf()<.19:
			joins.remove_at(joins.find(prev))
			pick=joins[rng.randi_range(0,joins.size()-1)]
		chain.append(graph.get_point_position(pick))
		prev=node
		node=pick
	if chain.size()<3:return false
	var path:=Route.right_lane(chain,lane)
	# Two angled streets can meet at the very tip of a triangular island.
	# Ease walkers toward the junction instead of clipping that island.
	if lane>4.:
		for j in range(1,path.size()):
			var before:=(chain[j]-chain[j-1]).abs()
			var after:=(chain[j+1]-chain[j]).abs() if j+1<chain.size() else Vector2.ZERO
			if minf(before.x,before.y)>0. or minf(after.x,after.y)>0.:
				path[j]=chain[j].lerp(path[j],4.35/lane)
	var curve:=Curve2D.new()
	curve.bake_interval=.45
	curve.add_point(path[0])
	for j in range(1,path.size()-1):
		var before:=path[j]-path[j-1]
		var after:=path[j+1]-path[j]
		if before.normalized().dot(after.normalized())>.99:continue
		# A walker needs a tight inside turn to stay on the pavement.
		# On the outside sweep around the curve at the lane's radius.
		var arc:=4.5
		if lane>4.:arc=1.4 if before.cross(after)>0. else lane
		var radius:=minf(arc,minf(before.length(),after.length())*.43)
		var a:=before.normalized()*radius
		var b:=after.normalized()*radius
		curve.add_point(path[j]-a,Vector2.ZERO,a*.58)
		curve.add_point(path[j]+b,-b*.58)
	curve.add_point(path[-1])
	var signals:=[]
	for point in crossings:signals.append(curve.get_closest_offset(point))
	actor.itinerary=curve
	actor.map_revision=roads.revision
	actor.junctions=signals
	if lane>4.:
		actor.crossings=signals.duplicate()
		actor.returning=false
		actor.turn=0.
	actor.progress=0.
	actor.lateral=0.
	return true

func follow(actor:Dictionary,pedestrian:bool,dt:float) -> void:
	var curve:Curve2D=actor.itinerary
	var length:=curve.get_baked_length()
	if pedestrian and actor.get("turn",0.)>0.:
		actor.turn=maxf(0.,float(actor.turn)-dt)
		actor.node.rotation.y=actor.turn_from+PI*smoothstep(0.,.6,.6-float(actor.turn))
		actor.speed=0.
		return
	actor.progress+=actor.speed*dt
	var offset:float=actor.progress
	if offset>=length-1. and not pedestrian:
		actor.node.hide()
		return
	# A quay or cul-de-sac may be the last connection in a short route.
	# Turn on the same pavement. Reverse the signal distances as well.
	if pedestrian and offset>=length-1.:
		actor.returning=not actor.get("returning",false)
		actor.turn_from=actor.node.rotation.y
		actor.turn=.6
		actor.speed=0.
		actor.dir=-actor.dir
		actor.progress=1.
		actor.junctions=actor.get("crossings",[]).duplicate()
		if actor.returning:
			actor.junctions.reverse()
			for i in actor.junctions.size():actor.junctions[i]=length-actor.junctions[i]
		return
	var reverse:bool=pedestrian and actor.get("returning",false)
	if reverse:offset=length-offset
	var p:=curve.sample_baked(offset)
	var dir:=(curve.sample_baked(offset+(-.48 if reverse else .48))-p).normalized()
	var right:=Vector2(-dir.y,dir.x)
	actor.dir=dir
	actor.lane=p.dot(right)
	actor.point=p+right*float(actor.lateral)
	if pedestrian:actor.node.rotation.y=-Vector2.UP.angle_to(dir)+PI
	else:
		pass_curb(actor,dt)
		actor.lateral=(actor.point-p).dot(right)

# Return the offset from the road centre and whether the gap only fits
# one vehicle. Project the full parked footprint, including angled stops.
func passing_lane(person:Dictionary,at:Vector2) -> Vector2:
	var dir:Vector2=person.dir
	var right:=Vector2(-dir.y,dir.x)
	var offset:float=at.dot(right)-person.lane+Route.LANE
	if absf(offset)>4.:return Vector2(Route.LANE,0.)
	var forward:=Vector2.UP.rotated(-street.car.rotation.y)
	var half:=.5*(float(street.car_width)*absf(forward.dot(dir))+float(street.car_length)*absf(forward.cross(dir)))
	# Both directions can keep their own side around a central obstacle.
	if absf(offset)+half+1.36<=EDGE:return Vector2(EDGE,0.)
	var narrow:=absf(offset)-half-1.36
	return Vector2(clampf(narrow,-EDGE,Route.LANE) if offset>=0. else EDGE,1. if narrow+EDGE<2.56 else 0.)

func pass_curb(person:Dictionary,dt:float) -> void:
	var p:Vector2=person.point
	var dir:Vector2=person.dir
	var right:=Vector2(-dir.y,dir.x)
	var lane:float=person.lane
	var target:=lane
	if street.car and not street.in_garage and (absf(street.speed)<.9 if street.driving else street.parking.get("kind")=="street"):
		var parked:=Vector2(street.car.position.x,street.car.position.z)
		var distance:=absf((parked-p).dot(dir))
		var edge:=absf(parked.dot(right)-lane+Route.LANE)
		# A driver reading the GPS at the curb may be passed. A seated
		# driver in the travel lane is ordinary traffic, even at a light.
		if distance<21. and edge<=4. and (not street.driving or edge>=2.55):
			var pass_by:=passing_lane(person,parked)
			var weight:=1.-smoothstep(6.,21.,distance)
			target+=weight*(pass_by.x-Route.LANE)
	var delta:=target-p.dot(right)
	var travel:=float(person.speed)*dt
	var shift:=clampf(delta,-travel*.42,travel*.42) if dt>0. else delta
	person.point+=shift*right
	if travel>.001:
		var heading:=-Vector2.UP.angle_to(dir)-atan2(shift,travel)
		person.node.rotation.y=lerp_angle(person.node.rotation.y,heading,1.-exp(-10.*dt))

# Don't enter a junction that a queue or a turn on the previous green
# hasn't cleared. Sample the actual exit, including bends at the pier.
func blocked_exit(person:Dictionary,group:Array[Dictionary]) -> bool:
	var curve:Curve2D=person.itinerary
	var at:float=person.junctions[0]
	var junction:=curve.sample_baked(at)
	var exit:=curve.sample_baked(at+6.5)
	var ahead:=curve.sample_baked(at+11.)
	for car in group:
		if is_same(car,person) or not car.node.visible:continue
		var p:Vector2=car.point
		if p.distance_squared_to(junction)<28.:return true
		if p.distance_squared_to(exit)<10. or p.distance_squared_to(ahead)<10.:return true
	return false

# A turn's tangent can run through a queue waiting on the opposite side.
# Only release the turning car if its whole body stays on the same, clear
# side of that lane throughout the remaining bend. Straight routes and
# ordinary moving traffic keep the inexpensive bumper test.
func clears_queue(person:Dictionary,other:Dictionary,offset:Vector2) -> bool:
	if not person.has("itinerary") or absf(person.lateral)>.02:return false
	var lane:Vector2=other.dir
	var side:=signf(offset.cross(lane))
	var path:Curve2D=person.itinerary
	var start:float=person.progress
	var width:=float(other.width)*.5+.13
	var front:=float(person.length)*.5
	var flank:=float(person.width)*.5
	for n in 9:
		var at:=start+float(n)
		var p:=path.sample_baked(at)
		var dir:=(path.sample_baked(at+.48)-p).normalized()
		var gap:float=(other.point-p).cross(lane)*side
		if gap<width+front*absf(dir.cross(lane))+flank*absf(dir.dot(lane)):return false
	return true

# Give each crossing a green phase with clearance for the last car.
# Pedestrians wait at zebra crossings for parallel traffic.
func speed_at(person:Dictionary,group:Array[Dictionary],pedestrian:bool) -> float:
	var p:Vector2=person.point
	var dir:Vector2=person.dir
	var along:=p.dot(dir)
	var to_junction:=fposmod(-along,ROAD)
	if person.has("itinerary"):
		while person.junctions and person.junctions[0]<=person.progress:person.junctions.pop_front()
		to_junction=person.junctions[0]-person.progress if person.junctions else INF
	var phase:=fposmod(signal_clock+(9. if absf(dir.x)<absf(dir.y) else 0.),18.)
	var stop_distance:=5.75 if pedestrian else 6.16+float(person.length)*.5
	var gap:=to_junction-stop_distance
	var target:float=person.cruise
	if gap>=0. and gap<11.:
		if phase>(1. if pedestrian else 6.) or not pedestrian and person.has("itinerary") and blocked_exit(person,group):
			target=minf(target,gap*2.)
	var player:Vector2=street.position_2d-p
	var front:=.37 if pedestrian else float(person.length)*.5
	var side:=.37 if pedestrian else float(person.width)*.5
	var clearance:=.36 if not street.driving else float(street.car_width)*.5
	if not window_mode and player.dot(dir)>0. and absf(player.cross(dir))<side+clearance:
		var spacing:=front+(float(street.car_length)*.5+1.06 if street.driving else .36 if pedestrian else 1.45)
		target=minf(target,maxf(0.,player.dot(dir)-spacing)*2.)
	if not pedestrian and street.car and not street.driving and not street.in_garage and street.parking.get("kind")=="street":
		# Stepping out can leave a car angled or across the entire lane.
		# Queue at its actual bumper if the curb detour won't clear it.
		var parked:=Vector2(street.car.position.x,street.car.position.z)-p
		var ahead:=parked.dot(dir)
		if ahead>0. and ahead<32. and passing_lane(person,p+parked).y>0.:
			# One lane left: retain priority until the first driver is
			# through. Oncoming vehicles wait before the lateral bend.
			if not passing or not passing.node.visible or passing.point.distance_squared_to(p+parked)>32.*32.:
				passing=person
			elif ahead<21. and dir.dot(passing.dir)>.9:passing=person
			elif not is_same(person,passing) and dir.dot(passing.dir)<-.8:
				target=minf(target,maxf(0.,ahead-28.)*2.)
		if ahead>0. and ahead<14.:
			var heading:=Vector2.UP.rotated(-street.car.rotation.y)
			var cosine:=absf(heading.dot(dir))
			var sine:=absf(heading.cross(dir))
			if absf(parked.cross(dir))<side+.5*(street.car_width*cosine+street.car_length*sine)+.047:
				var distance:=front+.5*(float(street.car_length)*cosine+float(street.car_width)*sine)
				target=minf(target,maxf(0.,ahead-distance-.382)*2.)
	for other in group:
		if is_same(other,person) or not other.node.visible:continue
		var offset:Vector2=other.point-p
		var lead:=offset.dot(dir)
		if lead<=0. or lead>16.:continue
		var alignment:=dir.dot(other.dir)
		if pedestrian:
			if alignment>.92 and absf(offset.cross(dir))<.95:target=minf(target,maxf(0.,lead-.74)*1.4)
			continue
		# A sideways queue still occupies the crossing. Project both
		# dimensions instead of ignoring a car as soon as it turns away.
		var cross:=absf(dir.cross(other.dir))
		var across:=.5*(float(other.width)*absf(alignment)+float(other.length)*cross)
		if absf(offset.cross(dir))>=side+across+.09:continue
		var nose:=.5*(float(other.length)*absf(alignment)+float(other.width)*cross)
		if alignment<-.25 and other.speed<.4 and lead<10. and clears_queue(person,other,offset):continue
		target=minf(target,maxf(0.,lead-front-nose-1.02)*1.4)
	return target

func following_limit(origin:Vector2,dir:Vector2,vehicle_length:float,limit:float) -> float:
	# Match the lead vehicle's speed with a bumper gap, easing off in advance.
	for other in cars:
		if not other.node.visible or dir.dot(other.dir)<.92:continue
		var offset:Vector2=other.point-origin
		var ahead:=offset.dot(dir)
		if ahead<=0. or ahead>35. or absf(offset.cross(dir))>1.65:continue
		var gap:=ahead-(vehicle_length+float(other.length))*.5-1.18
		var lead:=maxf(0.,float(other.speed)+minf(0.,gap))
		limit=minf(limit,sqrt(lead*lead+15.*maxf(0.,gap)))
	return limit

func move_group(group:Array[Dictionary],pedestrian:bool,limit:int,dt:float) -> void:
	for index in group.size():
		var person:Dictionary=group[index]
		var body:Node3D=person.node
		var spawned:=false
		var dist:float=street.position_2d.distance_squared_to(person.point)
		# A change on another block shouldn't recycle a visible walker.
		# Their baked sidewalk lasts until they leave the streamed area.
		if not pedestrian and person.has("map_revision") and person.map_revision!=street.roads.revision:body.hide()
		if window_mode and not _in_frontage(person.point):body.hide()
		if body.visible and (dist>RADIUS*RADIUS or not Rect2(Vector2.ZERO,street.extent).has_point(person.point) or (index>=limit and dist>3200.)):
			body.hide()
		if not body.visible:
			if index>=limit:continue
			spawn(person,group,pedestrian)
			if not body.visible:continue
			spawned=true
		var desired:=speed_at(person,group,pedestrian)
		var braking:=desired<float(person.speed)-.025
		person.speed=minf(desired,float(person.speed)+dt*(3. if pedestrian else 4.8))
		if person.has("itinerary"):follow(person,pedestrian,dt)
		else:
			person.point+=person.dir*person.speed*dt
			if not pedestrian:pass_curb(person,dt)
		body.position=Vector3(person.point.x,.008 if pedestrian else .027,person.point.y)
		if window_mode and not _in_frontage(person.point):body.hide()
		if pedestrian:
			person.tick+=dt
			var cadence:=1./60. if dist<225. else 1./24. if dist<900. else 1./12.
			if spawned or person.tick>=cadence:
				person.phase+=person.speed*person.tick*TAU/(Actor.STRIDE*person.normal_scale.y)
				person.tick=fmod(person.tick,cadence)
				pose_walker(body,person.phase,clampf(person.speed/.96,0.,1.))
		else:
			roll(person,braking,dist<42.*42.,dt)

func _process(dt:float) -> void:
	if not street.is_visible_in_tree() or (street.frozen and not street.phone_drive_active()):
		background_time=0.
		return
	advance(dt)

func _in_frontage(p:Vector2) -> bool:
	var key:=Vector2i((p/ROAD).floor())
	return (key-street.last_block).length_squared()<=2 and street.batches.has(key)

func fit_window(ratio:float,inside:bool) -> void:
	# Compensate for a wide house's parcel transform without scaling a
	# pedestrian's height. Restore exact original scales on the way out.
	window_mode=inside
	window_scale=Vector3(ratio,1.,ratio)
	for person in cars+walkers:
		person.node.scale=person.get("normal_scale",Vector3.ONE)*window_scale
		if inside and not _in_frontage(person.point):person.node.hide()

func advance(dt:float,window:=false) -> float:
	window_mode=window
	# Keep the occupied street alive behind other windows. Batch local
	# traffic at 20 Hz when idle, keeping the automatic driver's normal
	# collision cadence and carrying any fraction over on focus return.
	background_time+=dt
	if (window or (not street.focused and not street.automatic)) and background_time<.05:return 0.
	dt=background_time
	background_time=0.
	hour=fposmod(hour+dt/3600.,24.)
	next_density-=dt
	if next_density<=0. or Vector2i((street.position_2d/ROAD).floor())!=anchor:refresh_density()
	signal_clock+=dt
	next_spawn-=dt
	var ready_to_walk:=walkers.size()<counts.y and wardrobe_ready()
	var ready_to_drive:=cars.size()<counts.x and car_ready()
	if next_spawn<=0.:
		if ready_to_drive and (walkers.size()>=cars.size() or walkers.size()>=counts.y):
			add_one(cars,false)
			next_spawn=.16
		elif ready_to_walk:
			add_one(walkers,true)
			next_spawn=.16
	# A throttled window can deliver longer frames. Keep car movement
	# bounded per step without accumulating a backlog after system sleep.
	var remaining:=minf(dt,.48)
	while remaining>0.:
		var step:=minf(remaining,.12)
		var started:=Time.get_ticks_usec()
		move_group(cars,false,counts.x,step)
		Hitches.street_event(street,&"traffic_update",started)
		started=Time.get_ticks_usec()
		move_group(walkers,true,counts.y,step)
		Hitches.street_event(street,&"pedestrian_update",started)
		remaining-=step
	customers.advance(self,dt)
	shadows.update(street,dt,window)
	return minf(dt,.48)

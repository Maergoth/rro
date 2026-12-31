extends RefCounted
## Local pedestrian trips use the shared city clock. They never reserve
## a table, occupy a player seat, or generate synthetic server activity.
const Routes=preload("res://scripts/city_walk_routes.gd")
const Residents=preload("res://scripts/city_residents.gd")
const Traffic=preload("res://scripts/city_traffic.gd")
const People=preload("res://scripts/street_players.gd")
const Appearance=preload("res://runtime3d/appearance.gd")
const Retirement=preload("res://scripts/worker_retirement.gd")
const RANGE:float=Routes.RANGE
const Animal=preload("res://scripts/street_animals.gd")
const Tumble=preload("res://scripts/street_tumble.gd")
const INTERVAL:=.1
const UNSET:=Vector2i(-999,-999)

# Each worker gets a private graph and home records. The terrain creates a
# fresh survey per region; its roads, shore and paving are read-only after
# configuration. No street node or live pedestrian is accessed by this job.
class Visits:
	var tile:Vector2i
	var survey:Routes.Terrain.Survey
	var homes:Array[Array]=[]
	var request:Dictionary={}
	var planned:Dictionary={}
	var paths:Dictionary={}
	var task:=-1

	func run() -> void:
		var planner:=Routes.new()
		var center:Vector2=(Vector2(tile)+Vector2.ONE*.5)*Routes.Terrain.PITCH
		if request:planned=planner.solve(survey,request,96)
		if not homes:return
		if not request or center.distance_to(request.door)>125.:
			planner=Routes.new()
			planner.build_network(survey,center,365.)
		for page in homes:
			var visits:=planner.visits(page)
			for id:String in visits:
				paths[id]=planner.visit_journey(id+"/visit",visits[id])

# Only local pedestrians follow a known set of pavement and restaurant
# routes. Networked players can be anywhere, including apartment stairs.
class Pedestrians extends People:
	var check_rear:=false
	var eye:=Vector3.ZERO
	var back:=Vector3.ZERO
	var next_back:=Vector3.ZERO
	var admissions:=0
	var upcoming:Dictionary={}
	var clothing_trace:Dictionary={}

	func sync_label(g:Dictionary,entry:Dictionary,parked:bool) -> void:
		# Only named workers have an identification prompt on approach.
		if entry.has("name"):super.sync_label(g,entry,parked)

	func prioritize(at:Vector2,forward:Vector2,new_turn:=false) -> void:
		# One resident at a time. Give a nearby pedestrian on the walk
		# ahead priority over distant arrivals at the edge of the page.
		# Every fourth start drains the oldest request even on a fast turn.
		if queue.size()<2:return
		if not new_turn:admissions=(admissions+1)%4
		if not admissions:return
		var chosen:=0
		var best:=INF
		for i in queue.size():
			var person:Dictionary=others.get(queue[i],{})
			if not person:continue
			var delta:Vector2=person.point-at
			var score:=delta.length_squared()
			# Keep the immediate 10 m clear in all directions. Beyond
			# that, admit a full street's depth in the walking view first.
			if score>100. and forward!=Vector2.ZERO and delta.dot(forward)<sqrt(score)*.48:score+=3600.
			if score<best:
				best=score
				chosen=i
		if chosen:queue.push_front(queue.pop_at(chosen))

	func start(g:Dictionary) -> void:
		var coat:=Animal.variety(g.id)
		if coat>=0:
			# Use the same admission, cancellation and departure path as
			# other pedestrians. No scene objects enter the worker.
			job={"id":g.id,"generation":g.generation,"kind":"animal","coat":coat,"pending":{},"task":-1}
			if not Animal.prepared(coat):
				job.task=WorkerThreadPool.add_task(Animal.cut.bind(coat,job.pending),false,"Street animal shapes")
			return
		super.start(g)
		# Decode the selected outfit in one background task. Installation
		# and rig attachment still advance one slice per rendered frame.
		if job.has("import"):
			if upcoming.get("id")==g.id and upcoming.parts==job.parts:job.import=upcoming.outfit
			else:
				job.import.trace=clothing_trace
				job.import.prefetch(renderer(),[],true)
			job.import.install_budget_us=450
		upcoming={}

	func body_step(g:Dictionary) -> void:
		if job.kind!="animal":
			super.body_step(g)
			return
		if job.task>=0:
			if not WorkerThreadPool.is_task_completed(job.task):return
			WorkerThreadPool.wait_for_task_completion(job.task)
			job.task=-1
		var started:=Time.get_ticks_usec()
		for key in job.pending.keys():
			Animal.install(key,job.pending[key])
			job.pending.erase(key)
			if Time.get_ticks_usec()-started>=450:return
		var pet:=Animal.new()
		pet.setup(job.coat)
		g.node.add_child(pet)
		g.pet=pet
		job={}

	func depart() -> void:
		upcoming={}
		super.depart()

	func animate(dt:float) -> void:
		if departed or not is_instance_valid(street):return
		# A cabin can see behind itself in the mirrors. Keep all poses
		# during driving, seat transitions and special camera views.
		check_rear=street.camera and not street.driving() and not street.current_seat() and not street.exit_motion and not street.furniture.active()
		if check_rear:
			var camera:Camera3D=street.camera
			eye=camera.position
			back=camera.basis.z
			# The walking camera updates later in this same frame.
			next_back=Basis.from_euler(Vector3(street.tilt,street.aim,0.)).z
		# While one outfit is being fitted, read the next one. Keep a
		# single lookahead with no actor or scene references. A departure
		# retires the private worker via OutfitImport without waiting.
		if upcoming and not others.has(upcoming.id):upcoming={}
		if queue and not upcoming:
			var forward:=Vector2.UP.rotated(-street.aim) if check_rear else Vector2.ZERO
			prioritize(street.player,forward)
			if job.has("parts") and others.has(queue[0]) and Animal.variety(queue[0])<0:
				var parts:=Actor.outfit(others[queue[0]].style)
				var outfit:=Import.new(parts)
				outfit.trace=clothing_trace
				outfit.prefetch(renderer(),job.parts,true)
				upcoming={"id":queue[0],"parts":parts,"outfit":outfit,"forward":forward,"at":street.player}
		elif upcoming and not job and queue.size()>1:
			# Reconsider the prefetched outfit only at the instant a slot
			# opens. A sharp turn can leave that pedestrian behind us.
			# Never interrupt a rig or consume another fairness slot.
			var forward:=Vector2.UP.rotated(-street.aim) if check_rear else Vector2.ZERO
			if forward.distance_squared_to(upcoming.forward)>.35 or street.player.distance_squared_to(upcoming.at)>64.:
				prioritize(street.player,forward,true)
		super.animate(dt)

	func advance(g:Dictionary,dt:float,now:float) -> void:
		var before:Vector2=g.point
		super.advance(g,dt,now)
		if not g.has("node"):return
		var touch:=0.
		if g.has("reaction"):
			var r:Dictionary=g.reaction
			r.elapsed+=dt
			var t:float=r.elapsed
			if r.has("fall"):
				if t<Tumble.END:
					r.fall.show_pose(g,t)
					return
				g.body.pose(0,0.)
				g.erase("reaction")
			elif t<1.8:
				var turn:=smoothstep(0.,.27,t)*(1.-smoothstep(1.32,1.8,t))
				g.node.rotation.y=lerp_angle(g.node.rotation.y,r.face,turn)
				if g.has("pet"):
					touch=t
					# The first nearby report can be older than the cue.
					# Join a voice already in progress once per reaction.
					if t>=.33 and not r.get("voiced",false):
						r.voiced=true
						var offset:=t-.33 if t-dt>=.33 else 0.
						preload("res://scripts/street_animal_audio.gd").respond(g.pet.head,g.pet.kind<3,offset)
				else:
					g.body.pose(0,0.)
					g.body.react("wave",t-.1)
			else:g.erase("reaction")
		if g.has("pet"):
			g.pet.walk(dt,before.distance_to(g.point),g.pace,touch)
			g.pet.groom(dt,g.point.distance_to(street.player),touch)

	func foot_surface(point:Vector2,height:float) -> float:
		# Home walks stop outside on the porch. Use the same terrain
		# triangle as floor_at, without testing every apartment stair.
		var district=street.district
		if district.plan.restaurant_bounds.has_point(point):
			return street.surface_at(point,height)
		return district.ground.height_at(point)

	func pose_needed(g:Dictionary,gap:float) -> bool:
		if gap<30. or not check_rear:return true
		# Keep a wide margin for shadows and turns. Never pause motion,
		# stride or the due timer. The first frame back in view writes
		# the pose for the current step, even on an instant about-face.
		var offset:Vector3=g.node.position-eye
		return offset.dot(back)<10. or offset.dot(next_back)<10.

var people:=Pedestrians.new()
const Birds=preload("res://scripts/street_birds.gd")
var flock:Birds
const Stroke=preload("res://scripts/street_pet_hand.gd")
var hand:Stroke
var rise:=Vector2.ZERO
var rise_time:=0.
var rise_lean:=Vector3.ZERO
var outbox:Array[Dictionary]=[]
var seen:={}
var cooldowns:={}
var sequence:=0
var city
var paths:={}
var commutes:Array[Dictionary]=[]
var errands:={}
var pending:Visits
var venue:=""
var building:=0
var block:=UNSET
var clock:=0.
var local_offset:=0.
var next:=0.
var visible:Array[Vector2]=[]

func setup(control) -> void:
	city=control
	city.add_child(people)
	flock=Birds.new()
	city.district.add_child(flock)
	people.watch_frontage(city)
	people.tree_exiting.connect(cancel_visits,CONNECT_ONE_SHOT)

func cancel_visits() -> void:
	if pending:Retirement.submit(pending,pending.task)
	pending=null

func sync(data:Dictionary) -> void:
	if not data.has("serverTime"):return
	var stamp:=float(data.serverTime)*.001
	clock=stamp if absf(stamp-clock)>.75 else lerpf(clock,stamp,.15)
	for entry:Dictionary in data.get("players",[]):
		for event:Dictionary in entry.get("streetEvents",[]):
			var token:=str(entry.id)+"/"+str(event.at)+"/"+str(event.seq)
			if seen.has(token):continue
			var g:Dictionary=people.others.get(event.walker,{})
			if not g or not (g.has("body") or g.has("pet")):continue
			if g.point.distance_squared_to(Vector2(event.x,event.z))>16.:continue
			seen[token]=clock+5.
			react(g,event,maxf(0.,stamp-float(event.at)*.001))
	for event:Dictionary in data.get("streetAck",[]):
		for sent in outbox:
			if sent.seq==event.seq:
				if event.get("cost",0.)>0.:city.tell("Pedestrian hit   ·   −%d mental health"%event.cost)
				outbox.erase(sent)
				break
	if data.has("clock"):local_offset=Residents.local_time(data.clock,stamp)-stamp

func attach(report:Dictionary) -> void:
	if outbox:report.streetEvents=outbox.duplicate()

func react(g:Dictionary,event:Dictionary,age:=0.) -> void:
	var towards:=Vector2(event.dx,event.dz)
	if event.speed>0.:
		if not g.has("body") or age>=Tumble.END or cooldowns.has(g.id):return
		var tumble:=Tumble.new()
		tumble.launch(g,towards,event.speed,city.district.ground)
		g.reaction={"elapsed":age,"fall":tumble}
		cooldowns[g.id]=clock+4.
	elif not g.has("reaction") and age<1.8:
		g.reaction={"elapsed":age,"face":atan2(towards.x,towards.y)}

func send(g:Dictionary,towards:Vector2,speed:=0.) -> void:
	sequence+=1
	var event:={"seq":sequence,"walker":g.id,"x":g.point.x,"z":g.point.y,
		"dx":towards.x,"dz":towards.y,"speed":speed}
	react(g,event)
	if outbox.size()<8:outbox.append(event)
	city.elapsed=city.REPORT

func target() -> Dictionary:
	var best:={}
	var score:=INF
	for g:Dictionary in people.others.values():
		var pet:=g.has("pet")
		if not pet and not g.has("body") or g.has("reaction"):continue
		var d:Vector2=g.point-city.player
		if d.is_zero_approx() or d.length_squared()>(Stroke.REACH*Stroke.REACH if pet else 8.41):continue
		var delta:Vector3=g.node.position-city.camera.position
		delta.y+=g.pet.head_height() if pet else 1.26
		var ray:Vector3=-city.camera.basis.z
		var miss:=delta.cross(ray).length()
		if ray.dot(delta)<.05 or miss>(.44 if pet else .56) or miss>=score:continue
		if absf(g.height-city.district.gallery)>(Stroke.MAX_RISE if pet else .66):continue
		var valid:=true
		for i in range(1,ceili(d.length()/.1)):
			var sample:Vector2=city.player+d.normalized()*(i*.1)
			if not city.district.clear_at(sample,sample,.06) or vehicle_blocks(sample):
				valid=false
				break
		if valid:
			score=miss
			best=g
	return best

func greet() -> bool:
	var g:=target()
	if not g:return false
	send(g,g.point.direction_to(city.player))
	if g.has("pet"):
		end_stroke()
		hand=Stroke.new()
		city.district.add_child(hand)
		hand.reach(g.pet,city.game.bootstrap.character,city.player)
		city.tell(Animal.NAMES[g.pet.kind]+"   ·   "+("Purrs" if g.pet.kind<3 else "Wags its tail"),1.8)
	return true

func pet_camera() -> void:
	if hand:
		if hand.update_view(city):return
		end_stroke()
	if rise_time>0.:
		# Ease back to eye height on a turn, a lost target or a step
		# away. Release the forward lean at the same rate as the crouch.
		# The player's position and yaw stay under their control.
		var blend:=smoothstep(0.,.28,rise_time)
		city.camera.position+=(rise_lean-Vector3.UP*rise.x)*blend
		city.camera.rotation.x+=rise.y*blend

func end_stroke() -> void:
	if not is_instance_valid(hand):return
	if is_instance_valid(hand.pet):hand.pet.fur.press(Vector3.ZERO,0.)
	rise=Vector2(hand.lowered,hand.pitch)
	rise_lean=hand.lean
	rise_time=.28
	hand.hide()
	hand.queue_free()
	hand=null

func greeting() -> String:
	var g:=target()
	if not g:return ""
	return "E    Pet "+Animal.NAMES[g.pet.kind].to_lower() if g.has("pet") else "E    Wave hello"

# Sweep the leading bumper (rear when reversing) from last to current
# position. Never turn a stationary overlap or a different floor into a hit.
static func contact(from:Vector2,to:Vector2,heading:Vector2,size:Vector2,p:Vector2) -> bool:
	var distance:=(to-from).dot(heading)
	if distance<=.00001:return false
	var along:=(p-from).dot(heading)-size.x*.5
	return along>=-.24 and along<=distance+.24 and absf((p-from).cross(heading))<=size.y*.5+.17

func bumper(from:Vector2,car) -> void:
	if absf(car.speed)<2. or from==car.center:return
	var heading:Vector2=car.direction()*signf(car.speed)
	for g:Dictionary in people.others.values():
		if not g.has("body") or cooldowns.has(g.id) or absf(g.height-car.position.y)>1.:continue
		if contact(from,car.center,heading,car.size,g.point):send(g,heading,absf(car.speed))

func obstacles() -> Array[Vector2]:
	return visible

static func journey(id:String,path:PackedVector2Array) -> Dictionary:
	return Routes.journey(id,path)

static func at_time(record:Dictionary,seconds:float) -> Dictionary:
	var path:PackedVector2Array=record.path
	var stops:PackedFloat32Array=record.stops
	var travel:float=record.length/record.speed
	var inbound:bool
	var progress:float
	if record.has("work"):
		var leg:=Residents.progress(record,seconds)
		if not leg:return {}
		inbound=leg.inbound
		progress=leg.seconds
	else:
		var time:=fposmod(seconds+record.offset-record.delay,2.*(travel+record.pause))
		inbound=time<=travel+record.pause
		progress=clampf(time if inbound else 2.*travel+record.pause-time,0.,travel)
	var distance:float=progress*record.speed
	var index:=clampi(stops.bsearch(distance),1,stops.size()-1)
	var a:=path[index-1]
	var b:=path[index]
	var facing:=a.direction_to(b)*(1. if inbound else -1.)
	var p:=a.move_toward(b,maxf(0.,distance-stops[index-1]))
	# Keep right on long sidewalks and zebra crossings. Taper back onto
	# the path centre for the narrower porches, gates and turns.
	if a.distance_to(b)>=12.:
		p-=facing.orthogonal()*.4*smoothstep(0.,1.65,minf(p.distance_to(a),p.distance_to(b)))
	elif record.has("lanes"):
		var lanes:PackedVector2Array=record.lanes
		var portion:=clampf((distance-stops[index-1])/maxf(.001,stops[index]-stops[index-1]),0.,1.)
		p+=lanes[index-1].lerp(lanes[index],portion)*(1. if inbound else -1.)
	return {"point":p,"yaw":-Vector2.UP.angle_to(facing),"inbound":inbound,
		"start":a if inbound else b,"end":b if inbound else a}

func destinations() -> void:
	var street=city.district
	var tile:=Routes.Terrain.tile_at(city.player)
	var request:={}
	if street.trip.restaurantId!=venue or building!=street.dining.get_instance_id():
		cancel_visits()
		building=street.dining.get_instance_id()
		venue=street.trip.restaurantId
		paths.clear()
		commutes.clear()
		block=UNSET
		request=Routes.capture(street)
	neighborhood(street,tile,request)

func _publish_routes(street,planned:Dictionary) -> void:
	# Only install commuters for the current venue. Traffic, including
	# the decision to board a carpool, stays on the live street.
	for key:String in planned:
		if paths.size()>=5:break
		paths[key]=journey(venue+"/"+key,planned[key])
	for resident in Residents.shifts(street.region,venue,street.trip.room,planned):
		var commute:=journey(resident.id,planned[resident.home]).merged(resident)
		if street.trip.room.get("residents") and city.traffic:
			var pool:Dictionary=city.traffic.carpool(commute)
			if pool:commute.pool=pool
		commutes.append(commute)

func neighborhood(street,tile:Vector2i,request:Dictionary={}) -> void:
	# Keep walking the last routes until the entire replacement is ready.
	# Coalesce rapid turns and teleports to one outstanding job. A stale
	# result can never replace the active block, even on a same-frame U-turn.
	if pending:
		if not WorkerThreadPool.is_task_completed(pending.task):return
		WorkerThreadPool.wait_for_task_completion(pending.task)
		# A different venue cancels the full request. Moving to another
		# tile at the same venue invalidates only the local errands.
		if pending.planned:_publish_routes(street,pending.planned)
		if pending.tile==tile:
			var next_errands:={}
			for id:String in pending.paths:
				next_errands[id]=errands[id] if errands.has(id) else pending.paths[id]
			errands=next_errands
			block=tile
		pending=null
	if tile==block:return
	pending=Visits.new()
	pending.tile=tile
	pending.survey=street.ground.survey
	pending.request=request
	for z in range(tile.y-1,tile.y+2):
		for x in range(tile.x-1,tile.x+2):
			var key:=Vector2i(x,z)
			if not street.origins.has(key):continue
			var homes:=[]
			# Home paths use scalar frontage data only. Do not duplicate
			# nested plans or allow changes to a deed during a walk search.
			for lot:Dictionary in street.origins[key]:
				if lot.model!="plot":homes.append(lot.duplicate())
			if homes:pending.homes.append(homes)
	pending.task=WorkerThreadPool.add_task(pending.run,false,"Neighbourhood walks")

func waiting(stop:Dictionary) -> bool:
	var traffic=city.get("traffic")
	if not traffic:return false
	var a:Vector2=stop.start
	var b:Vector2=stop.end
	if a.distance_to(b)<12. or city.district.ground.road_distance((a+b)*.5)>.05:return false
	var curb:Vector2=a.move_toward(b,a.distance_to(b)*.5-6.7)
	return absf((curb-stop.point).dot(a.direction_to(b)))<.24 and traffic.approaching(curb,1.2)

func vehicle_blocks(point:Vector2) -> bool:
	if city.car and city.car.blocks(point):return true
	var peers=city.get("peers")
	if not peers:return false
	# Match the clearance in CityVehicle.blocks for a car seen by a bystander.
	for key in peers.others:
		var peer:Dictionary=peers.others[key]
		if peer.mode!="car" or not peer.has("size"):continue
		var center:=Traffic.obstacle_point(peer)
		if point.distance_squared_to(center)>64.:continue
		var offset:Vector2=(point-center).rotated(Traffic.obstacle_yaw(peer)).abs()
		if offset.x<peer.size.x*.5+.3 and offset.y<peer.size.z*.5+.3:return true
	return false

func following(id:String,point:Vector2,yaw:float,span:float) -> bool:
	# Use the last reported positions for everyone. A faster walker must
	# yield before stepping past a slower neighbour on the same line.
	# A person walking the opposite way must always be able to pass.
	var walker:Dictionary=people.others.get(id,{})
	var from:Vector2=walker.get("target",point)
	var spacing:=.64+minf(.45,span*1.7)
	for peer_id:String in people.others:
		if peer_id==id:continue
		var peer:Dictionary=people.others[peer_id]
		var delta:Vector2=peer.target-from
		if delta.length_squared()>spacing*spacing:continue
		var forward:=Vector2.UP.rotated(-yaw)
		var other:=Vector2.UP.rotated(-float(peer.yaw))
		if forward.dot(other)<.75:continue
		# A bend needs one shared axis, or each walker can think the
		# other one is in front.
		var lane:=(forward+other).normalized()
		var along:=lane.dot(delta)
		if absf(lane.cross(delta))>.57:continue
		if along>.001 or (absf(along)<=.001 and id>peer_id):return true
	return false

func update(record:Dictionary,rows:Array,span:float) -> void:
	var worker:=record.has("work")
	var seconds:=clock+local_offset if worker else clock
	var street=city.district
	if worker:
		if street.observer:
			for slot in street.observer.occupants.get("frame",{}).get("dutySlots",[]):
				if slot.get("npc",{}).get("name")==record.name:
					if record.has("pool"):city.traffic.end_service(record)
					return
		if record.has("pool"):
			city.traffic.serve(record,seconds,span)
			# The car carries this identity between the two curb stops.
			var leg:=Residents.commute(record,seconds)
			if leg.phase>=2. and leg.phase<leg.duration+4.:return
	var location:=at_time(record,seconds)
	if not location:
		record.delay=0.
		return
	var p:Vector2=location.point
	if p.distance_squared_to(city.player)>RANGE*RANGE:return
	var near_door:bool=p.distance_squared_to(street.service_door)<2.9
	if near_door and not street.trip.room.layout.has("site"):street.dining.lobby.hold=.42
	var indoors:bool=street.plan.restaurant_bounds.has_point(p)
	var blocked:bool=not indoors and not near_door and not street.clear_at(p,p,.25)
	var reacting:bool=people.others.get(record.id,{}).has("reaction")
	if reacting or waiting(location) or blocked or vehicle_blocks(p) or (not worker and following(record.id,p,location.yaw,span)):
		record.delay+=span
		if not people.others.has(record.id):return
		location=at_time(record,seconds)
		if not location:return
		p=location.point
	elif record.delay>0. and not record.has("pool"):
		record.delay=maxf(0.,record.delay-span*.12)
	var row:={"id":record.id,"x":p.x,"z":p.y,"y":street.street_level if indoors else street.ground.height_at(p),"yaw":location.yaw}
	if worker:
		row.name=record.name+"   ·   "+(record.workplace if location.inbound else "Heading home")
	if not people.others.has(record.id):
		row.look={"creator":Appearance.employee(record.get("identity",record.id),record.role) if worker else Appearance.visitor(record.id,record.offset%8)}
	rows.append(row)
	visible.append(p)

func step(dt:float) -> void:
	clock+=dt
	if flock:flock.fly(clock,city.player,city.district.gallery,city.district)
	if rise_time>0.:rise_time=maxf(0.,rise_time-dt)
	if hand:
		hand.time+=dt
		if hand.time>=1.8 or city.blocked() or city.driving() or city.ride.driver_id or city.furniture.active():
			end_stroke()
	next-=dt
	if next<=0.:
		for cache in [seen,cooldowns]:
			for key in cache.keys():
				if cache[key]<=clock:cache.erase(key)
		var span:=INTERVAL-next
		next=INTERVAL
		destinations()
		visible.clear()
		var rows:=[]
		for record:Dictionary in paths.values():update(record,rows,span)
		# Routes in a neighbouring page often never approach the player.
		# Skip even the pose lookup for those visits. Worker shifts and
		# traffic continue on the shared clock regardless of distance.
		for record:Dictionary in errands.values():
			if record.reach.has_point(city.player):update(record,rows,span)
		var street=city.district
		if street.trip.room.restaurant.get("isNpc",false) or street.plan.restaurant.get("serving",false):
			for record in commutes:update(record,rows,span)
		people.sync(rows)
		# Identify only a nearby commuter in the player's line of sight.
		# Reuse the depth-tested street label so walls hide the name.
		for record in commutes:
			var g:Dictionary=people.others.get(record.id,{})
			if not g or not g.has("body"):continue
			var delta:Vector2=g.point-city.player
			g.tag.visible=delta.length_squared()<16. and Vector2.UP.rotated(-city.aim).dot(delta.normalized())>.97
	people.animate(dt)

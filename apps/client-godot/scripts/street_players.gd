extends Node
## Other players on this street, limited to your 40 m block and the eight
## around it. travel.gd owns this node, so it exists only while you are out on
## the street: it reports your position about once a second and hears back
## about nearby players only. Bodies and vehicles load a piece per frame like
## passing traffic, then glide toward each report along the reported velocity.
## Leaving the street removes you for everyone at once.
const Actor=preload("res://runtime3d/wardrobe.gd")
const RelayPedestrian=preload("res://scripts/relay_pedestrian.gd")
const Appearance=preload("res://runtime3d/appearance.gd")
const Import=preload("res://scripts/guest_meshes.gd").OutfitImport
const Art=preload("res://scripts/vehicle_art.gd")
const ArtImport=preload("res://runtime3d/look_render.gd").ArtImport
const Bicycle=preload("res://scripts/commute_bicycle.gd")
const Refueling=preload("res://scripts/refueling.gd")
const RefuelGrip=preload("res://scripts/street_refuel_grip.gd")
const PATH:="/v1/commute"
const INTERVAL:=1.
const QUIET_AFTER:=6.
# An accepted seat, shower or bath remains reserved for eight seconds
# after its last heartbeat (city-presence.ts). An earlier authoritative
# roster change is applied immediately in sync().
const FIXTURE_QUIET_AFTER:=8.
const SNAP:=30.
const ACTOR_SCALE:float=preload("res://scripts/world_scale.gd").ACTOR
const CATALOG:="res://runtime3d/data/vehicles.bin"
static var catalog:Dictionary={}
var trip
var street
var others:={}
var queue:Array[String]=[]
var job:Dictionary={}
var clock:=0.
var waiting:=false
var departed:=false
var observing:=false
var last_point:=Vector2.INF
var last_height:=0.
var last_report:=0.
var next_parking:=0.
var last_on_foot:=false
var last_vehicle:=""
var last_stopped:=false
signal position_reported

func setup(owner_trip) -> void:
	trip=owner_trip
	street=trip.street
	trip.add_child(self)

# A home visitor receives a public roster with their ordinary visit sync.
# The indoor viewer has no travel controller, outgoing reports or ride input.
func watch_frontage(outside) -> void:
	street=outside
	observing=true
	set_process(false)

func _exit_tree() -> void:
	depart()

## Remove every remote player and tell the server this client left the street.
func depart() -> void:
	if departed:return
	departed=true
	if job.has("task") and int(job.task)>=0:
		preload("res://scripts/worker_retirement.gd").submit(job.pending,int(job.task))
	job={}
	for id:String in others.keys():remove(id)
	if trip and trip.game:
		trip.game.api.request_json(PATH,HTTPClient.METHOD_POST,{"action":"presence","leave":true},Callable(),true)

func _process(dt:float) -> void:
	if departed or observing or not is_instance_valid(street):return
	clock-=dt
	if last_on_foot and street.driving and street.parking.has("towAt"):clock=0.
	if clock<=0. and not waiting and not trip.leaving and not trip.loading and not street.pending_exit:
		clock=INTERVAL
		report()
	animate(dt)

func animate(dt:float) -> void:
	if departed or not is_instance_valid(street):return
	build_step()
	var now:=Time.get_ticks_msec()*.001
	var expired:=false
	for id:String in others.keys():
		var g:Dictionary=others[id]
		var age:=now-float(g.heard)
		if age>QUIET_AFTER and (age>FIXTURE_QUIET_AFTER or not g.has("home_pose") or g.home_pose.kind not in ["sit","bath","shower"]):
			remove(id)
			expired=true
		else:advance(g,dt,now)
	if expired:update_occupancy()

## A player can reach a counter or bank in less than a presence interval.
## Finish an in-flight report before moving the next one forward.
func confirm_walk() -> void:
	if waiting:await position_reported
	if departed or not is_instance_valid(street) or street.driving:return
	if last_on_foot and last_point.is_equal_approx(street.position_2d) and is_equal_approx(last_height,street.ground_height()) and Time.get_ticks_msec()*.001-last_report<INTERVAL:return
	clock=INTERVAL
	report()
	if waiting:await position_reported

# Towing needs a recent nearby driver. The repair bay needs the exact stop.
# Finish any previous report before advancing the ordinary cadence.
func confirm_driver(service:=false) -> void:
	if waiting:await position_reported
	if departed or not is_instance_valid(street) or not (service or street.recovering):return
	if last_vehicle==street.vehicle_id and Time.get_ticks_msec()*.001-last_report<2.:
		if service and last_stopped and last_point==street.position_2d:return
		if not service and last_point.distance_squared_to(street.position_2d)<80.*80.:return
	clock=INTERVAL
	report()
	if waiting:await position_reported

func report() -> void:
	var now:=Time.get_ticks_msec()*.001
	# Perimeter lanes run past the district edge; the server serves only the inside.
	var point:Vector2=street.position_2d.clamp(Vector2.ZERO,street.extent)
	var velocity:=Vector2.ZERO
	if last_point.is_finite() and now-last_report<3.:velocity=(point-last_point)/maxf(.05,now-last_report)
	last_point=point
	last_report=now
	var mode:="foot"
	if street.driving:mode="bike" if street.bicycle else "car"
	# A stopped vehicle must stop at the curb for observers too. Its
	# one-second average displacement can still include a fast approach.
	if street.driving and absf(street.speed)<=.05:velocity=Vector2.ZERO
	var heading:float=street.yaw
	# A walker faces where they are going, not where they are looking.
	if mode=="foot" and velocity.length()>.4:heading=-Vector2.UP.angle_to(velocity)
	if mode=="foot" and street.get("seated"):
		velocity=Vector2.ZERO
		heading=-Vector2.UP.angle_to(Vector2(street.seated.z,0.))
	# A passenger sits in the driver's car, so they watch without appearing.
	var passenger:bool=street.ride!=null and street.ride.rider
	last_on_foot=mode=="foot" and not passenger
	last_height=street.ground_height() if last_on_foot else 0.
	last_vehicle=street.vehicle_sku if mode=="car" and not passenger and not (street.dealer and street.dealer.seated) else ""
	last_stopped=not last_vehicle.is_empty() and not street.recovering and not street.automatic and not street.arrival and absf(street.speed)<=.05
	waiting=true
	var payload:={"action":"presence","regionId":trip.region,
		"x":point.x,"z":point.y,"yaw":heading,"vx":velocity.x,"vz":velocity.y,"mode":mode,
		"vehicle":"" if mode=="foot" else str(street.vehicle_sku),"known":others.keys().filter(func(id):return not id.ends_with("/park")),"watch":passenger,
		"passenger":passenger,"outside":true,"access":true,"seat":street.ride!=null and not street.ride.get("token"),
		"stopped":last_stopped}
	if last_height>0.:payload.y=last_height
	if last_on_foot and street.get("refuel") and street.refuel.site and street.parking.get("kind")=="street":
		payload.forecourt=street.refuel.site.id
		payload.connected=street.refuel.connected
		payload.trigger=street.refuel.trigger
	if now>=next_parking:
		payload.parkingCheck=true
		next_parking=now+3.
	if is_instance_valid(street.get("dining")) and street.dining.near_room():
		payload.frontRoom=street.dining.place.id
	if mode=="car" and street.dealer and street.dealer.seated:
		payload.previewPaint=street.exterior_model.get_meta("paint_seed",0)
	var original:=saved_vehicle()
	var slot:Dictionary=original.get("parking",street.parking)
	if slot.has("towAt") and (street.driving and not original or Time.get_ticks_msec()>=int(slot.towClock)):
		payload.towAt=slot.towAt
		payload.parkedSku=street.vehicle_id
	if not original and street.driving and slot.get("kind")=="lot" and street.position_2d.distance_to(street.point(slot))>4.:
		payload.leavingLot=true
	if street.position_2d!=point:
		payload.laneX=street.position_2d.x
		payload.laneZ=street.position_2d.y
	if street.angling:
		if mode=="foot" and not passenger and street.angling.at_pier():payload.quay=true
		else:street.angling.sync_chests([])
	trip.game.api.request_json(PATH,HTTPClient.METHOD_POST,payload,received,true)

func saved_vehicle() -> Dictionary:
	if street.dealer and street.dealer.seated:return street.dealer.original
	if street.ride and street.ride.rider and street.ride.get("original"):return street.ride.original
	return {}

func parking_update(data:Dictionary) -> void:
	var original:=saved_vehicle()
	var slot:Dictionary=original.get("parking",street.parking)
	if not original and street.driving:
		if data.has("fallback") and (slot.has("towAt") or slot.get("kind")=="lot"):
			street.parking=data.fallback
			if trip.game.get("car_context"):trip.game.car_context.parking=data.fallback
		return
	if not slot.has("towAt") or data.get("parking",{}).get("towedAt")!=slot.towAt:return
	var moved:Dictionary=data.parking
	if original:
		original.parking=moved
		original.car.position=Vector3(moved.x,0.,moved.z)
		original.car.rotation.y=moved.yaw
	else:
		street.cancel_boarding()
		street.parking=moved
		street.park_model(moved)
		street.nearest()
	if trip.game.get("car_context"):trip.game.car_context={}
	street.tow_message(moved)
	street.hud.refresh(1.)

func received(ok:bool,data:Dictionary,_code:int) -> void:
	waiting=false
	if not ok:
		last_on_foot=false
		last_vehicle=""
	position_reported.emit()
	if departed or not ok or not is_instance_valid(street):return
	if data.has("guestParking"):street.activity.customers.sync(street,data.guestParking,false)
	if data.has("frontRoom") and is_instance_valid(street.get("dining")):
		street.dining.activity(data.frontRoom,int(data.serverTime))
	if data.has("parking") or data.has("fallback"):parking_update(data)
	if street.angling:street.angling.sync_chests(data.get("chests",[]))
	if street.ride and street.ride.has_method("notice") and not street.ride.token:street.ride.notice(data.get("ride",{}))
	if data.has("keys"):
		var homes:Array=street.places.filter(func(p):return p.kind=="home" and not p.mine and p.accessible).map(func(p):return p.id)
		if homes!=data["keys"]:trip.refresh_places()
	var list:Variant=data.get("players",[])
	if list is Array:sync(list)

# Leave the existing car in place, including any in-flight model import.
# The owner's pedestrian still has their normal player id and nameplate.
func rekey_car(from:String,to:String) -> void:
	var car:Dictionary=others[from]
	others.erase(from)
	others[to]=car
	car.id=to
	var index:=queue.find(from)
	if index>=0:queue[index]=to
	if job.get("id")==from:job.id=to

func with_parked_cars(list:Array) -> Array:
	var entries:=list.duplicate()
	for entry:Variant in list:
		if not entry is Dictionary or not entry.get("id") is String:continue
		var id:String=entry.id
		var parked:=id+"/park"
		var car:Dictionary=entry.get("forecourt",{})
		if car and entry.get("mode")=="foot":
			if not others.has(parked) and others.get(id,{}).get("mode")=="car":rekey_car(id,parked)
			entries.append(car.merged({"id":parked,"mode":"car","ageMs":entry.get("ageMs",0.)}))
		elif others.has(parked) and entry.get("mode")=="car":
			remove(id)
			rekey_car(parked,id)
	return entries

func sync(list:Array) -> void:
	if departed:return
	var now:=Time.get_ticks_msec()*.001
	var seen:={}
	for entry:Variant in with_parked_cars(list):
		if not entry is Dictionary or not entry.get("id") is String:continue
		var id:String=entry.id
		if not observing and street.ride and street.ride.rider and street.ride.get("driver_id")==id:
			# The passenger shares the local cockpit. Update it in place from
			# normal presence, including a repair while both seats are occupied.
			Art.damage(street.exterior_model,int(entry.get("damage",0)))
			continue
		var g:Dictionary=others.get(id,{})
		var parked:=id.ends_with("/park")
		if g.is_empty():
			# The server sends an outfit the first time a viewer meets someone.
			var style:Dictionary=others.get(id+"/park",{}).get("style",{})
			if not parked and not style and not entry.get("look") is Dictionary:continue
			g={"id":id,"style":style,"point":Vector2(float(entry.x),float(entry.z)),"heading":float(entry.yaw),"mode":"","vehicle":"",
				"generation":0,"stride":0.,"spin":0.,"crank":0.,"tick":0.,"pace":0.}
			others[id]=g
		seen[id]=true
		# A wardrobe can change a walker in place, with no mode transition.
		var changed_outfit:=false
		if entry.get("look") is Dictionary:
			if street.has_method("vehicle_elevation"):g.appearance=entry.look
			var next_style:=Appearance.account(entry.look)
			changed_outfit=g.mode=="foot" and g.style!=next_style
			g.style=next_style
		g.target=Vector2(float(entry.x),float(entry.z))
		g.velocity=Vector2(float(entry.get("vx",0.)),float(entry.get("vz",0.)))
		g.yaw=float(entry.yaw)
		if entry.has("speed"):g.speed=entry.speed
		g.stopped=entry.get("stopped",false)
		g.halted=g.stopped or entry.get("occupied",false)
		g.heard=now-float(entry.get("ageMs",0.))*.001
		var shown:Vector2=g.point
		var mode:String=str(entry.get("mode","foot"))
		if mode=="foot" and entry.get("homePose") is Dictionary and street.get("furniture"):
			g.home_pose=entry.homePose
		else:
			g.erase("home_pose")
			g.erase("fitting_time")
		g.target_height=float(entry.get("y",0.)) if mode=="foot" else 0.
		if parked or shown.distance_to(g.target)>SNAP or g.mode!=mode:
			g.point=g.target
			g.height=g.target_height
		if parked:g.heading=g.yaw
		var vehicle:String=str(entry.get("vehicle",""))
		var paint_seed:=int(entry.get("paintSeed",0))
		if changed_outfit or mode!=str(g.mode) or vehicle!=str(g.vehicle) or g.get("paint_seed",0)!=paint_seed:
			g.paint_seed=paint_seed
			rebuild(g,mode,vehicle)
		if mode=="car":
			g.prediction=1.5
			# Regional presence carries signed road speed and heading. The
			# commute view already supplies the two velocity components.
			if not parked and not g.halted and entry.has("speed") and not entry.has("vx") and not entry.has("vz"):
				g.velocity=Vector2.UP.rotated(-float(g.yaw))*float(g.speed)
				g.prediction=coast_time(g)
		var damage:=int(entry.get("damage",0))
		if damage!=int(g.get("damage",0)):
			g.damage=damage
			if mode=="car" and g.has("model"):Art.damage(g.model,damage)
		sync_label(g,entry,parked)
		if parked:
			g.style=others.get(id.trim_suffix("/park"),{}).get("style",g.style)
			place(g)
		elif entry.has("forecourt") or g.has("handle"):sync_handle(g,entry.get("forecourt",{}))
	for id:String in others.keys():
		if not seen.has(id):remove(id)
	update_occupancy()

# Bound a moving car to one regional report plus a little latency. On
# shore approaches clip the leading bumper at the bank once per report,
# instead of sampling water for every car every frame.
func coast_time(g:Dictionary) -> float:
	var high:=.68
	var velocity:Vector2=g.velocity
	if velocity.is_zero_approx() or not g.has("size") or not street.has_method("align_vehicle"):return high
	var nose:Vector2=g.target+velocity.normalized()*(g.size.z*.5)
	var ground=street.district.ground
	if not ground.water_at(nose+velocity*high):return high
	var low:=0.
	for i in 5:
		var mid:=(low+high)*.5
		if ground.water_at(nose+velocity*mid):high=mid
		else:low=mid
	return low

func update_occupancy() -> void:
	if observing or not street.has_method("update_pumps"):return
	var stopped:Array[Vector2]=[]
	for g:Dictionary in others.values():
		if g.mode=="car" and (g.stopped or g.velocity.length_squared()<.25):stopped.append(g.target)
	street.update_pumps(stopped)

func release_handle(g:Dictionary) -> void:
	var h=g.get("handle")
	if is_instance_valid(h) and h.held_by==g.id:
		h.held_by=""
		h.port(false)
		h.return_to_hook()
	g.erase("handle")

func sync_handle(g:Dictionary,car:Dictionary) -> void:
	var state:Dictionary=car.get("handle",{})
	var held=null
	if state:
		var stops=street.get("stops") if observing else null
		var district=stops if stops else street
		for site:Dictionary in district.places:
			if site.id!=state.station:continue
			var block=district.batches.get(district.Preparation.cell(site))
			if not block or not block.station:break
			for h in block.station.handles:
				if h.lane==state.lane and h.electric==state.electric and district.refuel.active!=h:
					held=h
					break
			break
	if g.get("handle")!=held:release_handle(g)
	if not held:return
	if held.returning:
		held.returning.kill()
		held.returning=null
	if not g.has("refuel_grip") and (g.get("handle")!=held or held.socket_open!=state.connected):
		g.refuel_grip=RefuelGrip.new()
	g.handle=held
	held.held_by=g.id
	var size:=find_vehicle(car.vehicle,false)
	if size.is_empty():return
	var parked:=Transform3D(Basis(Vector3.UP,car.yaw),Vector3(car.x,0.,car.z))
	var port:=Refueling.port_transform(parked,size.width,size.length,held)
	held.port(true,port,state.connected)
	if state.connected:
		held.move(port,state.pumping)
		g.velocity=Vector2.ZERO
	else:carry_handle(g)

func carry_handle(g:Dictionary) -> void:
	var h=g.handle
	if not is_instance_valid(h) or h.held_by!=g.id or h.socket_open:return
	var walker:=Transform3D(Basis(Vector3.UP,g.heading),Vector3(g.point.x,1.27,g.point.y))
	h.move(walker*Transform3D(Basis(Vector3.UP,.22),Vector3(.24,0.,-.53)))

func driver_at_reticle() -> String:
	var selected:=""
	var best:=5.5
	for id:String in others:
		var g:Dictionary=others[id]
		if g.mode!="car" or not g.stopped or not g.has("model") or street.position_2d.distance_squared_to(g.point)>36.:continue
		var origin:Vector3=g.node.to_local(street.lens.global_position)
		var aim:Vector3=g.node.global_basis.inverse()*-street.lens.global_basis.z
		var size:Vector3=g.size
		var box:=AABB(Vector3(-.5*size.x,0.,-.5*size.z),size)
		var hit:Variant=box.intersects_ray(origin,aim)
		if hit==null or origin.distance_to(hit)>=best:continue
		best=origin.distance_to(hit)
		selected=id
	return selected

func remove(id:String) -> void:
	var g:Dictionary=others.get(id,{})
	if g.has("handle"):release_handle(g)
	if job.get("id")==id:job.generation=-1
	others.erase(id)
	queue.erase(id)
	if g.has("node") and is_instance_valid(g.node):
		if observing and not departed and street.get("district") is Node and street.district.has_method("retire_visual"):
			street.district.retire_visual(g.node)
		else:
			g.node.hide()
			g.node.queue_free()

func renderer():
	if not street.vehicle_renderer:street.create_renderer()
	return street.vehicle_renderer

func tint() -> void:
	var render=renderer()
	var shade:=Color("747f9e").lerp(Color.WHITE,float(street.paint.get_shader_parameter("day")))
	for material in render.contours:material.set_shader_parameter("outdoor_tint",shade)
	render.contours.clear()

static func find_vehicle(sku:String,cycle:bool) -> Dictionary:
	if catalog.is_empty() and FileAccess.file_exists(CATALOG):
		var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
		if parsed is Dictionary:catalog=parsed
	var fallback:Dictionary={}
	for item:Dictionary in catalog.get("items",[]):
		var bike:bool=item.recipe=="bike"
		if bike!=cycle:continue
		for i in item.variants.size():
			var variant:Dictionary=item.variants[i]
			var size:Array=variant.size
			var found:={"code":item.code,"index":i,"length":float(size[0]),"width":float(size[1])}
			if fallback.is_empty() and (bike or item.recipe=="hatch"):fallback=found
			if variant.key==sku or str(variant.key).begins_with(sku+"-") or (bike and sku.contains("bike")):return found
	return fallback

func rebuild(g:Dictionary,mode:String,vehicle:String) -> void:
	g.mode=mode
	g.vehicle=vehicle
	g.generation=int(g.generation)+1
	if g.has("node") and is_instance_valid(g.node):g.node.queue_free()
	for key:String in ["body","model","wheels","washing","size","car_spec","refuel_grip","tag"]:g.erase(key)
	# Give approaching traffic and walkers the vehicle footprint on the
	# first presence update, even if another mesh is still loading.
	if mode=="car":
		var spec:=find_vehicle(vehicle,false)
		if spec:
			g.car_spec=spec
			g.size=Vector3(spec.width,spec.get("height",1.45),spec.length)
	var root:=Node3D.new()
	street.district.add_child(root)
	g.node=root
	place(g)
	if mode=="bike":
		var found:=find_vehicle(vehicle,true)
		var model:Node3D=Bicycle.new().setup(int(found.get("index",0)),float(street.paint.get_shader_parameter("day")))
		model.riding(true)
		model.rotation.y=PI*.5 # Supply models face local +X.
		model.position.y=.027
		root.add_child(model)
		Art.contact(model,Vector2(float(found.get("length",1.8)),maxf(.64,float(found.get("width",.6)))),-.011,true)
		g.model=model
	if not queue.has(str(g.id)):queue.append(str(g.id))

func sync_label(g:Dictionary,entry:Dictionary,parked:bool) -> void:
	var tag:Label3D=g.get("tag")
	if not tag:
		tag=Label3D.new()
		tag.font_size=32
		tag.pixel_size=.0009
		tag.fixed_size=true
		tag.outline_size=9
		tag.modulate=Color("c2f8f0")
		tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		# A floating street label must never be readable through interior walls.
		tag.no_depth_test=not observing
		tag.position.y=2.05 if g.mode=="foot" else 2.3
		g.node.add_child(tag)
		g.tag=tag
	tag.visible=not parked and not observing
	tag.text=str(entry.get("name","Player"))

func place(g:Dictionary) -> void:
	var root:Node3D=g.node
	if observing:root.scale=street.activity.window_scale
	var point:Vector2=g.point
	if g.mode=="car" and g.has("size") and street.has_method("align_vehicle"):
		street.align_vehicle(root,point,float(g.heading),Vector2(g.size.z,g.size.x))
		return
	var lift:=float(g.height)+.008 if g.mode=="foot" else .027 if g.mode=="car" else 0.
	if g.mode!="foot" and street.has_method("vehicle_elevation"):
		lift+=street.vehicle_elevation(point)
	root.position=Vector3(point.x,lift,point.y)
	# Vehicles face -Z in their root; a standing body faces +Z.
	if g.mode=="foot":root.rotation=Vector3(0.,float(g.heading)+PI,0.)
	else:root.rotation.y=float(g.heading)

# One body or vehicle loads at a time. All file I/O and decoding happen off
# the main thread; attaching the pieces is split into small batches.
func build_step() -> void:
	if job.is_empty():
		while queue and job.is_empty():
			var next:String=queue.pop_front()
			if others.has(next):start(others[next])
		if job.is_empty():return
	var g:Dictionary=others.get(str(job.id),{})
	if g.is_empty() or int(g.generation)!=int(job.generation):
		# The player left or changed vehicle. Let a running decode finish, then drop it.
		if job.has("task") and int(job.task)>=0 and not WorkerThreadPool.is_task_completed(int(job.task)):return
		if job.has("task") and int(job.task)>=0:WorkerThreadPool.wait_for_task_completion(int(job.task))
		job={}
		return
	if job.kind=="car":car_step(g)
	else:body_step(g)

func start(g:Dictionary) -> void:
	job={"id":g.id,"generation":g.generation,"kind":"car" if g.mode=="car" else "body"}
	if g.mode=="car":
		var found:Dictionary=g.get("car_spec",{})
		if found.is_empty():
			job={}
			return
		job.found=found
		job.pending=ArtImport.new(Art.path(str(found.code),int(found.index)))
		job.task=WorkerThreadPool.add_task(job.pending.parse,false,"Street player vehicle")
	else:
		job.parts=Actor.outfit(g.style)
		job.import=Import.new(job.parts)

func car_step(g:Dictionary) -> void:
	var task:int=job.task
	if task>=0:
		if not WorkerThreadPool.is_task_completed(task):return
		WorkerThreadPool.wait_for_task_completion(task)
		job.task=-1
	var found:Dictionary=job.found
	var model:=Art.instance(renderer(),str(found.code),int(found.index),job.pending,int(g.get("paint_seed",0)))
	model.rotation.y=PI*.5 # Supply models face local +X.
	Art.damage(model,int(g.get("damage",0)))
	Art.identify(model,g.id.trim_suffix("/park"))
	Art.contact(model,Vector2(float(found.length),float(found.width)),-.011)
	var root:Node3D=g.node
	root.add_child(model)
	tint()
	var wheels:Array=model.find_children("wheel*","Node3D",true,false)
	g.model=model
	g.wheels=wheels
	g.radius=(wheels[0] as Node3D).position.y if wheels else .33
	place(g)
	job={}

# A ride or outfit change can remove an actor between clothing cuts.
# Before style() owns the surface materials, release the instance's mesh
# while its overrides are still alive. Only the interrupted actor is
# touched, even if its ID already belongs to a new job.
static func discard_partial(actor:Actor) -> void:
	for piece:MeshInstance3D in actor.find_children("*","MeshInstance3D",true,false):
		piece.mesh=null

func body_step(g:Dictionary) -> void:
	var render=renderer()
	var started:=Time.get_ticks_usec()
	if not job.has("actor"):
		if not job.import.advance(render):return
		var fresh:=Actor.new()
		fresh.hide()
		fresh.tree_exiting.connect(discard_partial.bind(fresh),CONNECT_ONE_SHOT)
		var root:Node3D=g.node
		root.add_child(fresh)
		job.actor=fresh
	var actor:Actor=job.actor
	if not actor.rig:
		actor.setup(render.load_art)
		tint()
		return
	var parts:PackedStringArray=job.parts
	for i in parts.size():
		if actor.active.has(parts[i]):continue
		if not actor.equip(parts.slice(0,i+1)):return
		tint()
		if Time.get_ticks_usec()-started>=1100:return
	actor.style(g.style)
	actor.scale=Vector3.ONE*ACTOR_SCALE
	tint()
	RelayPedestrian.dress(actor,g.style,true,street.sunlight)
	if g.mode=="bike":
		# Sit on the saddle, facing the handlebars.
		actor.position=Vector3(0.,0.,Bicycle.SEAT.z)
		actor.rotation.y=PI
		sit(actor,Bicycle.SEAT.y+.066)
	else:actor.pose(1,0.,0.)
	actor.tree_exiting.disconnect(discard_partial.bind(actor))
	actor.show()
	g.body=actor
	job={}

## Seat the rig with its pelvis on a surface, knees level, shins upright.
static func sit(actor,surface:float) -> void:
	actor.pose(0,0.)
	var rest:Vector3=actor.rests.Pelvis.origin
	var pelvis:=rest
	pelvis.y=surface/ACTOR_SCALE+preload("res://scripts/world_scale.gd").PELVIS_GAP
	actor.rig.set_bone_pose_position(actor.bind.Pelvis[0],pelvis)
	for side:String in ["_L","_R"]:
		var shin:Transform3D=actor.rests["Shin"+side]
		var hip:Transform3D=actor.rests["Thigh"+side]
		var thigh:Vector3=shin.origin-hip.origin
		var knee_y:float=thigh.y+rest.y-pelvis.y
		var knee_z:=sqrt(maxf(0.,thigh.y*thigh.y+thigh.z*thigh.z-knee_y*knee_y))
		actor.orient("Thigh"+side,Basis(Vector3.RIGHT,atan2(thigh.y,thigh.z)-atan2(knee_y,knee_z)))
		actor.orient("Shin"+side,Basis.IDENTITY)
		actor.orient("Foot"+side,Basis.IDENTITY)

func foot_surface(point:Vector2,height:float) -> float:
	return street.surface_at(point,height) if street.has_method("surface_at") else height

func pose_needed(_g:Dictionary,_gap:float) -> bool:
	return true

func advance(g:Dictionary,dt:float,now:float) -> void:
	# Extrapolate along the reported velocity for up to 1.5 s, then ease there.
	var lead:=clampf(now-float(g.heard),0.,1.5)
	if g.mode=="car":lead=minf(lead,float(g.get("prediction",1.5)))
	var target:Vector2=g.target
	var velocity:Vector2=g.velocity
	var before:Vector2=g.point
	var blend:=1.-exp(-6.*dt)
	# On switchbacks a second of prediction would send the walker straight
	# through a rail. Follow the same surface as local feet where it is loaded.
	var stairs:bool=absf(g.height)>.001 or not is_zero_approx(g.target_height)
	var point:=before.lerp(target if stairs else target+velocity*lead,blend)
	if stairs:
		var height:=lerpf(g.height,g.target_height,blend)
		var tread:=foot_surface(point,height)
		if is_finite(tread) and absf(tread-height)<.24:height=tread
		g.height=height
	g.point=point
	g.heading=lerp_angle(float(g.heading),float(g.yaw),1.-exp(-8.*dt))
	if not g.has("node") or not is_instance_valid(g.node):return
	place(g)
	var moved:=point.distance_to(before)
	g.pace=lerpf(float(g.pace),moved/maxf(dt,.001),1.-exp(-6.*dt))
	match str(g.mode):
		"car":
			if g.has("wheels"):
				g.spin=fposmod(float(g.spin)-moved/maxf(.1,float(g.radius)),TAU)
				for wheel:Node3D in g.wheels:wheel.rotation.z=float(g.spin)
		"bike":
			g.crank=fposmod(float(g.crank)+moved/.35,TAU)
			g.model.move(moved,float(g.crank),0.,0.)
		_:
			if g.has("handle"):carry_handle(g)
			if not g.has("body"):return
			if g.has("home_pose") and street.furniture.show_peer(g,dt):
				g.from_fixture=g.node.global_transform
				g.rising=0.
				return
			if g.has("washing"):street.furniture.end_wash(g)
			if g.has("from_fixture"):
				var standing:Transform3D=g.node.global_transform
				g.rising+=dt
				if g.rising>=street.furniture.RISE_TIME or g.from_fixture.origin.distance_to(standing.origin)>5.:
					g.erase("from_fixture")
					g.erase("rising")
				else:
					g.node.global_transform=g.from_fixture.interpolate_with(standing,smoothstep(0.,street.furniture.RISE_TIME,g.rising))
			g.stride=fposmod(float(g.stride)+moved/(Actor.STRIDE*ACTOR_SCALE),1.)
			g.tick=float(g.tick)+dt
			var gap:=point.distance_to(street.position_2d)
			var cadence:=1./60. if gap<15. else 1./24. if gap<30. else 1./12.
			if float(g.tick)>=cadence and pose_needed(g,gap):
				var elapsed:=float(g.tick)
				g.tick=0.
				var body:Actor=g.body
				# Walking cannot occupy the inside of a bench. The reported
				# seat location already identifies this pose for nearby peers.
				if velocity==Vector2.ZERO and point.distance_squared_to(target)<.012 and street.has_method("bench_at") and street.bench_at(target):
					sit(body,.477)
					return
				body.pose(1,float(g.stride)*TAU,clampf(float(g.pace)/1.2,0.,1.))
				if g.has("refuel_grip"):
					var h=g.get("handle")
					if not g.refuel_grip.animate(body,h if gap<=54. and is_instance_valid(h) else null,elapsed):
						g.erase("refuel_grip")

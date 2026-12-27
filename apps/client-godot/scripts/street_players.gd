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
const PATH:="/v1/commute"
const INTERVAL:=1.
const QUIET_AFTER:=6.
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
	for id:String in others.keys():
		var g:Dictionary=others[id]
		if now-float(g.heard)>QUIET_AFTER:remove(id)
		else:advance(g,dt,now)

## A player can reach a counter or bank in less than a presence interval.
## Finish an in-flight report before moving the next one forward.
func confirm_walk() -> void:
	if waiting:await position_reported
	if departed or not is_instance_valid(street) or street.driving:return
	if last_on_foot and last_point.is_equal_approx(street.position_2d) and Time.get_ticks_msec()*.001-last_report<INTERVAL:return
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
	last_vehicle=street.vehicle_sku if mode=="car" and not passenger and not (street.dealer and street.dealer.seated) else ""
	last_stopped=not last_vehicle.is_empty() and not street.recovering and not street.automatic and not street.arrival and absf(street.speed)<=.05
	waiting=true
	var payload:={"action":"presence","regionId":trip.region,
		"x":point.x,"z":point.y,"yaw":heading,"vx":velocity.x,"vz":velocity.y,"mode":mode,
		"vehicle":"" if mode=="foot" else str(street.vehicle_sku),"known":others.keys(),"watch":passenger,
		"passenger":passenger,"outside":true,"access":true,"seat":street.ride!=null and not street.ride.get("token"),
		"stopped":last_stopped}
	if now>=next_parking:
		payload.parkingCheck=true
		next_parking=now+3.
	if last_on_foot and is_instance_valid(street.get("dining")) and street.dining.near_room():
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

func sync(list:Array) -> void:
	if departed:return
	var now:=Time.get_ticks_msec()*.001
	var seen:={}
	var stopped:Array[Vector2]=[]
	for entry:Variant in list:
		if not entry is Dictionary or not entry.get("id") is String:continue
		var id:String=entry.id
		if not observing and street.ride and street.ride.rider and street.ride.get("driver_id")==id:
			# The passenger shares the local cockpit. Update it in place from
			# normal presence, including a repair while both seats are occupied.
			Art.damage(street.exterior_model,int(entry.get("damage",0)))
			continue
		var g:Dictionary=others.get(id,{})
		if g.is_empty():
			# The server sends an outfit the first time a viewer meets someone.
			if not entry.get("look") is Dictionary:continue
			g={"id":id,"point":Vector2(float(entry.x),float(entry.z)),"heading":float(entry.yaw),"mode":"","vehicle":"",
				"generation":0,"stride":0.,"spin":0.,"crank":0.,"tick":0.,"pace":0.}
			others[id]=g
		seen[id]=true
		if entry.get("look") is Dictionary:g.style=Appearance.account(entry.look)
		g.target=Vector2(float(entry.x),float(entry.z))
		g.velocity=Vector2(float(entry.get("vx",0.)),float(entry.get("vz",0.)))
		g.yaw=float(entry.yaw)
		g.stopped=entry.get("stopped",false)
		g.heard=now-float(entry.get("ageMs",0.))*.001
		var shown:Vector2=g.point
		if shown.distance_to(g.target)>SNAP:g.point=g.target
		var mode:String=str(entry.get("mode","foot"))
		if mode=="car" and (g.stopped or g.velocity.length_squared()<.25):stopped.append(g.target)
		var vehicle:String=str(entry.get("vehicle",""))
		var paint_seed:=int(entry.get("paintSeed",0))
		if mode!=str(g.mode) or vehicle!=str(g.vehicle) or g.get("paint_seed",0)!=paint_seed:
			g.paint_seed=paint_seed
			rebuild(g,mode,vehicle)
		var damage:=int(entry.get("damage",0))
		if damage!=int(g.get("damage",0)):
			g.damage=damage
			if mode=="car" and g.has("model"):Art.damage(g.model,damage)
		var tag:Label3D=g.tag
		tag.text=str(entry.get("name","Player"))
	for id:String in others.keys():
		if not seen.has(id):remove(id)
	if not observing and street.has_method("update_pumps"):street.update_pumps(stopped)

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
	others.erase(id)
	queue.erase(id)
	if g.has("node") and is_instance_valid(g.node):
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
	for key:String in ["body","model","wheels"]:g.erase(key)
	var root:=Node3D.new()
	street.district.add_child(root)
	var tag:=Label3D.new()
	tag.font_size=32
	tag.pixel_size=.0009
	tag.fixed_size=true
	tag.outline_size=9
	tag.modulate=Color("c2f8f0")
	tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	# A floating street label must never be readable through interior walls.
	tag.no_depth_test=not observing
	tag.visible=not observing
	tag.position.y=2.05 if mode=="foot" else 2.3
	root.add_child(tag)
	g.node=root
	g.tag=tag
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

func place(g:Dictionary) -> void:
	var root:Node3D=g.node
	if observing:root.scale=street.activity.window_scale
	var point:Vector2=g.point
	var lift:=.008 if g.mode=="foot" else .027 if g.mode=="car" else 0.
	root.position=Vector3(point.x,lift,point.y)
	# Vehicles face -Z in their root; a standing body faces +Z.
	root.rotation.y=float(g.heading)+(PI if g.mode=="foot" else 0.)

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
		var found:=find_vehicle(str(g.vehicle),false)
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
	Art.identify(model,g.id)
	Art.contact(model,Vector2(float(found.length),float(found.width)),-.011)
	var root:Node3D=g.node
	root.add_child(model)
	tint()
	var wheels:Array=model.find_children("wheel*","Node3D",true,false)
	g.model=model
	g.wheels=wheels
	g.size=Vector3(float(found.width),float(found.get("height",1.45)),float(found.length))
	g.radius=(wheels[0] as Node3D).position.y if wheels else .33
	job={}

func body_step(g:Dictionary) -> void:
	var render=renderer()
	var started:=Time.get_ticks_usec()
	if not job.has("actor"):
		if not job.import.advance(render):return
		var fresh:=Actor.new()
		fresh.hide()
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
	RelayPedestrian.dress(actor,g.style,street.near_relay(g.point),street.sunlight)
	if g.mode=="bike":
		# Sit on the saddle, facing the handlebars.
		actor.position=Vector3(0.,0.,Bicycle.SEAT.z)
		actor.rotation.y=PI
		sit(actor,Bicycle.SEAT.y+.066)
	else:actor.pose(1,0.,0.)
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

func advance(g:Dictionary,dt:float,now:float) -> void:
	# Extrapolate along the reported velocity for up to 1.5 s, then ease there.
	var lead:=clampf(now-float(g.heard),0.,1.5)
	var target:Vector2=g.target
	var velocity:Vector2=g.velocity
	var before:Vector2=g.point
	var point:=before.lerp(target+velocity*lead,1.-exp(-6.*dt))
	g.point=point
	g.heading=lerp_angle(float(g.heading),float(g.yaw),1.-exp(-8.*dt))
	if not g.has("node") or not is_instance_valid(g.node):return
	place(g)
	var moved:=point.distance_to(before)
	g.pace=lerpf(float(g.pace),moved/maxf(dt,.001),1.-exp(-6.*dt))
	if g.has("body") and point.distance_squared_to(street.position_2d)>24.*24.:
		RelayPedestrian.dress(g.body,g.style,street.near_relay(point),street.sunlight)
	match str(g.mode):
		"car":
			if g.has("wheels"):
				g.spin=fposmod(float(g.spin)-moved/maxf(.1,float(g.radius)),TAU)
				for wheel:Node3D in g.wheels:wheel.rotation.z=float(g.spin)
		"bike":
			g.crank=fposmod(float(g.crank)+moved/.35,TAU)
			g.model.move(moved,float(g.crank),0.,0.)
		_:
			if not g.has("body"):return
			g.stride=fposmod(float(g.stride)+moved/(Actor.STRIDE*ACTOR_SCALE),1.)
			g.tick=float(g.tick)+dt
			var gap:=point.distance_to(street.position_2d)
			var cadence:=1./60. if gap<15. else 1./24. if gap<30. else 1./12.
			if float(g.tick)>=cadence:
				g.tick=0.
				var body:Actor=g.body
				# Walking cannot occupy the inside of a bench. The reported
				# seat location already identifies this pose for nearby peers.
				if velocity==Vector2.ZERO and point.distance_squared_to(target)<.012 and street.has_method("bench_at") and street.bench_at(target):
					sit(body,.477)
					return
				body.pose(1,float(g.stride)*TAU,clampf(float(g.pace)/1.2,0.,1.))

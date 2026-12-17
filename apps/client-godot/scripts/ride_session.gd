extends Node
## A shared front seat. The driver sends motion, never the passenger's
## location or parking. Both clients reconstruct the cabin and occupants.
const ENDPOINT:="/v1/commute"
const Dealer=preload("res://scripts/car_dealer.gd")
var trip
var street
var token:=""
var rider:=false
var peer:=""
var original:={}
var revision:=-1
var pending:={}
var next_ms:=0
var last_rx:=0
var sequence:=0
var busy:=false
var packet:={}
var previous:={}
var sampled:=0
var lag:=0.

func setup(host) -> void:
	trip=host
	street=trip.street
	street.ride=self
	set_process(false)

func can_offer() -> bool:
	return street.driving and not street.bicycle and not street.arrival and absf(street.speed)<=.05 and not (street.dealer and street.dealer.seated)

func pose() -> Dictionary:
	var car:Node3D=street.car
	return {"x":car.position.x,"z":car.position.z,"yaw":car.rotation.y,
		"speed":street.speed,"steer":street.cockpit.angle,"locked":street.automatic or street.arrival!=null}

func send(operation:String,body:Dictionary,reply:Callable) -> void:
	body.merge({"action":"ride","operation":operation,"regionId":trip.region,"token":token})
	trip.game.api.post_json(ENDPOINT,body,reply)

func at_curb() -> void:
	if not busy and not token and not street.driving and not street.choosing:trip.choose_destination(true)

func location() -> Dictionary:
	return {"x":street.position_2d.x,"z":street.position_2d.y}

func nearby() -> void:
	if busy or token or not street.choosing:return
	sequence+=1
	busy=true
	trip.choice.joining()
	send("nearby",location(),offers.bind(sequence))

func offers(ok:bool,data:Dictionary,_status:int,stamp:int) -> void:
	if stamp!=sequence or not street.choosing:return
	busy=false
	trip.choice.seats(data.get("rides",[]),"" if ok else data.get("error",{}).get("message","Couldn’t look for rides."))

func request(driver_id:="") -> void:
	if busy or token or not street.choosing:return
	sequence+=1
	busy=true
	trip.choice.joining()
	if driver_id.is_empty():
		var cabin=street.cockpit.cabin_view
		if street.doors_open():cabin.latch()
		send("offer",{"vehicle":street.vehicle_id,"pose":pose(),"controls":cabin.snapshot()},admitted.bind(sequence))
	else:send("join",location().merged({"driverId":driver_id}),admitted.bind(sequence))

func admitted(ok:bool,data:Dictionary,_status:int,stamp:int) -> void:
	if stamp!=sequence or not street.choosing:
		if ok:send("leave",{"token":data.token},Callable())
		return
	busy=false
	if not ok:
		trip.choice.seats([],data.get("error",{}).get("message","Could not connect."))
		return
	token=data.token
	last_rx=Time.get_ticks_msec()
	set_process(true)
	if data.get("waiting",false):
		next_ms=last_rx+550
		trip.choice.invitation()
	else:
		join(data)
		next_ms=last_rx+100

func join(data:Dictionary) -> void:
	peer=data.peer.name
	rider=true
	street.manual()
	for field in Dealer.VEHICLE_FIELDS:original[field]=street.get(field)
	# Keep the original, correctly parked vehicle in the world. Its mirrors,
	# audio and driver suspend while travelling in somebody else's car.
	if street.car:
		street.driving=false
		street.update_camera()
	street.lamps=null
	street.driver=null
	street.building_cabin=false
	street.in_garage=false
	street.free_roam=true
	street.destination={}
	street.nearby={}
	street.garage={}
	street.parking={"kind":"street","x":data.pose.x,"z":data.pose.z,"yaw":data.pose.yaw}
	street.spawn_vehicle(data.vehicle,data.peer.appearance)
	street.board(true)
	street.cockpit.seat_passenger(street.vehicle_renderer,street.character_style)
	street.activity.tint_new_meshes()
	trip.close_choices(true)
	receive(data)
	street.stream()
	street.hud.tell("Riding with "+peer)

func control(name:String,value:int) -> void:
	if token.is_empty() or peer.is_empty():return
	pending[name]=value
	next_ms=0

func _process(_delta:float) -> void:
	if not is_instance_valid(street) or not street.driving or trip.leaving:
		stop()
		return
	var now:=Time.get_ticks_msec()
	if now-last_rx>8500:
		stop("Ride disconnected")
		return
	if busy or now<next_ms:return
	var body:={"revision":revision}
	if peer.is_empty():
		body.needPeer=true
		body.pose=pose()
	elif rider:body.lastPose=packet.at
	else:
		var sample:=pose()
		if sample!=previous:
			previous=sample
			body.pose=sample
	if pending:
		body.controls=pending
		pending={}
	busy=true
	var travelling:bool=absf(street.speed)>.05 or street.arrival or (rider and packet.get("locked",false))
	next_ms=now+(700 if peer.is_empty() else 105 if travelling else 360)
	send("sync",body,synced.bind(sequence,body.get("controls",{})))

func synced(ok:bool,data:Dictionary,status:int,stamp:int,changes:Dictionary) -> void:
	if stamp!=sequence:return
	busy=false
	if not ok and (status==0 or status>=500):
		pending.merge(changes)
		previous={}
		next_ms=Time.get_ticks_msec()+480
		return
	last_rx=Time.get_ticks_msec()
	if not ok or data.get("ended"):
		if rider and data.has("pose"):street.park_model(data.pose)
		stop("Ride ended" if peer else "Invitation expired",false)
		return
	if data.has("peer"):
		peer=data.peer.name
		street.cockpit.seat_passenger(street.vehicle_renderer,data.peer.appearance)
		street.activity.tint_new_meshes()
		if street.choosing:trip.choice.destinations()
		street.hud.tell(peer+" joined you")
	if not data.get("waiting"):receive(data)

func receive(data:Dictionary) -> void:
	if data.has("pose"):
		packet=data.pose
		sampled=Time.get_ticks_msec()
		lag=0.
	if data.has("controls"):
		revision=int(data.revision)
		var state:Dictionary=data.controls.merged(pending,true)
		if not rider and (street.automatic or street.arrival or absf(street.speed)>.05):
			state.door0=0
			state.door1=0
		street.cockpit.cabin_view.restore(state)

func follow(dt:float) -> void:
	if packet.is_empty():return
	var car:Node3D=street.car
	# Gentle corrections conceal jitter without extrapolating a lost packet
	# through a corner. Stale samples coast for at most a fifth of a second.
	lag=minf(.20,(Time.get_ticks_msec()-sampled)*.001)
	var forward:Vector2=street.forward(packet.yaw)
	var target:Vector2=street.point(packet)+forward*packet.speed*lag
	var weight:=1.-exp(-dt*14.)
	var pos:Vector2=street.position_2d
	pos=target if pos.distance_squared_to(target)>144. else pos.lerp(target,weight)
	street.position_2d=pos
	street.yaw=lerp_angle(street.yaw,packet.yaw,weight)
	street.speed=packet.speed
	street.steering=packet.steer
	car.position=Vector3(pos.x,0,pos.y)
	car.rotation.y=street.yaw
	var cab=street.cockpit.cabin_view
	if not packet.locked and absf(street.speed)<=.05 and cab.open[1] and cab.swing[1]>.78 and street.focused:
		var move:=Input.get_vector("move_left","move_right","move_up","move_down")
		if move.x>.5 or move.rotated(-street.orbit).x>.55:
			stop("Stepped out")
			return
	street.update_camera(dt)
	street.hud.refresh(dt)

func return_to_street() -> void:
	rider=false
	var car:Node3D=street.car
	var spot:=Vector2(car.position.x,car.position.z)
	var forward:Vector2=street.forward(car.rotation.y)
	var out:=Vector2(-forward.y,forward.x)
	var gap:float=street.car_width*.5+.65
	street.driving=false
	street.speed=0.
	street.steering=0.
	street.in_garage=false
	street.camera_cut()
	car.hide()
	car.queue_free()
	street.lamps.hide()
	street.lamps.queue_free()
	for field in Dealer.VEHICLE_FIELDS:street.set(field,original[field])
	original.clear()
	street.destination={}
	var step:=spot+out*gap
	for offset:Vector2 in [Vector2.ZERO,forward,-forward,forward*2.,-forward*2.,-out*gap*2.]:
		if street.walkable(step+offset):
			step+=offset
			break
	street.position_2d=step.clamp(Vector2.ONE*.1,street.extent-Vector2.ONE*.1)
	street.yaw=-Vector2.UP.angle_to(out)
	street.orbit=0.
	street.pitch=-.15
	street.stream()
	street.nearest()
	street.update_camera()
	street.hud.refresh(1.)
	street.capture()

func stop(message:="",notify:=true) -> void:
	if notify and token:
		var body:={}
		if not rider and peer and street.car:body.pose=pose()
		send("leave",body,Callable())
	sequence+=1
	busy=false
	token=""
	set_process(false)
	if rider:return_to_street()
	elif peer and street.cockpit:
		street.cockpit.empty_seat()
		street.cockpit.cabin_view.open[1]=false
	rider=false
	peer=""
	packet={}
	previous={}
	pending={}
	revision=-1
	if street.choosing and is_instance_valid(trip.choice):
		if message:trip.choice.seats([],message)
		elif street.driving:trip.choice.destinations()
		else:trip.close_choices()
	elif message:street.hud.tell(message)

func _exit_tree() -> void:
	if token and is_instance_valid(trip.game.api):send("leave",{},Callable())
	if is_instance_valid(street) and street.ride==self:street.ride=null

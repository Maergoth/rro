extends Node
## A shared front seat. The driver sends motion, never the passenger's
## location or parking. Both clients reconstruct the cabin and occupants.
const ENDPOINT:="/v1/commute"
const Dealer=preload("res://scripts/car_dealer.gd")
const UI=preload("res://scripts/atlas_ui.gd")
var driver_id:=""
var invitation:=""
var waiting_for_driver:=false
var prompt:Control
var prompt_text:Label
var answering:=false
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
var samples:Array[Dictionary]=[]
var playback:=0.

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

func ask_at_reticle() -> bool:
	if not trip.get("players") or rider or token:return false
	var id:String=trip.players.driver_at_reticle()
	if not id:return false
	if invitation or answering or busy:
		street.hud.tell("A ride request is already pending")
		return true
	answering=true
	send("request",{"driverId":id},answer_received)
	return true

func clear_request() -> void:
	if is_instance_valid(prompt):prompt.queue_free()
	prompt=null
	invitation=""
	waiting_for_driver=false

func _input(event:InputEvent) -> void:
	if not invitation or answering or street.frozen or street.editing_text():return
	if not event is InputEventKey or not event.pressed or event.echo:return
	if event.keycode==KEY_N:answer(false)
	elif event.keycode==KEY_Y and not waiting_for_driver:answer(true)
	else:return
	get_viewport().set_input_as_handled()

func answer(yes:bool) -> void:
	if answering or not invitation:return
	var operation:="cancel" if waiting_for_driver else "accept" if yes and can_offer() and not street.automatic else "decline"
	var body:={"request":invitation}
	if operation=="accept":
		body.pose=pose()
		body.controls=street.cockpit.cabin_view.snapshot()
	answering=true
	send(operation,body,answer_received)

func answer_received(ok:bool,data:Dictionary,_status:int) -> void:
	answering=false
	if not is_instance_valid(street) or trip.leaving:return
	clear_request()
	if ok:notice(data)
	else:street.hud.tell(data.get("error",{}).get("message","Seat unavailable"))

func notice(data:Dictionary) -> void:
	if token or answering or trip.leaving:return
	if data.has("token"):
		clear_request()
		token=data.token
		last_rx=Time.get_ticks_msec()
		set_process(true)
		if data.driver:
			peer=data.peer.name
			street.cockpit.seat_passenger(street.vehicle_renderer,data.peer.appearance)
			street.activity.tint_new_meshes()
			if street.choosing:trip.choice.destinations()
			street.hud.tell(peer+" joined you")
			receive(data)
		else:
			if street.hud.map_open:street.hud.close_map()
			join(data)
		return
	if not data.has("request") or data.has("error"):
		clear_request()
		if data.get("error"):street.hud.tell(data.error)
		return
	if invitation!=data.request:
		clear_request()
		invitation=data.request
		waiting_for_driver=data.get("waiting",false)
		prompt=Control.new()
		trip.add_child(prompt)
		prompt.z_index=90
		prompt.set_anchors_preset(Control.PRESET_CENTER_TOP)
		prompt.position+=Vector2(-322,24)
		prompt.size=Vector2(644,73)
		UI.block(prompt,Rect2(0,0,644,73),Color("092638f0"))
		prompt_text=UI.text(prompt,Rect2(18,8,356,55),"",19,Color("f9f7e5"),680)
		prompt_text.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		if not waiting_for_driver:UI.button(prompt,Rect2(380,13,114,47),"Y   Accept",answer.bind(true),18)
		UI.button(prompt,Rect2(500,13,129,47),"N   Cancel" if waiting_for_driver else "N   Decline",answer.bind(false),18)
	prompt_text.text="Waiting for the driver…" if waiting_for_driver else "%s asks for a ride   ·   %ds"%[data.name,data.seconds]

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
	driver_id=data.get("driverId","")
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
	street.spawn_vehicle(data.vehicle,data.peer.appearance,null,int(data.get("paintSeed",0)))
	street.board(true)
	street.cockpit.seat_passenger(street.vehicle_renderer,street.character_style)
	street.activity.tint_new_meshes()
	if street.choosing:trip.close_choices(true)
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
	# check-ride-timing.gd compares 80 ms against 105 ms. Buffering at
	# the existing cadence keeps turns smooth with fewer requests per car.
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

func receive(data:Dictionary,now_ms:=Time.get_ticks_msec()) -> void:
	if data.has("pose"):
		packet=data.pose
		if samples and (packet.at-samples[-1].at>650 or street.point(packet).distance_to(street.point(samples[-1]))>14.):samples.clear()
		if samples.is_empty():playback=float(packet.at)-115.
		if samples.is_empty() or packet.at>samples[-1].at:samples.append(packet)
		if samples.size()>6:samples.pop_front()
		sampled=now_ms
		lag=0.
	if data.has("controls"):
		revision=int(data.revision)
		var state:Dictionary=data.controls.merged(pending,true)
		if not rider and (street.automatic or street.arrival or absf(street.speed)>.05):
			state.door0=0
			state.door1=0
		street.cockpit.cabin_view.restore(state)

func follow(dt:float,now_ms:=Time.get_ticks_msec()) -> void:
	if packet.is_empty():return
	var car:Node3D=street.car
	# Interpolate in server time with one report of headroom. Correct clock
	# drift without rewinding after delayed packets. Stop predicting at a
	# missed update, never through a door or past a confirmed stop.
	var gap:=clampf((now_ms-sampled)*.001,0.,.16)
	var desired:=float(packet.at)+gap*1000.-115.
	playback=clampf(playback+dt*clampf(1000.+(desired-playback)*3.,850.,1180.),desired-120.,float(packet.at)+90.)
	while samples.size()>1 and samples[1].at<=playback:samples.pop_front()
	var first:Dictionary=samples[0]
	var last:Dictionary=samples[1] if samples.size()>1 else first
	var t:=clampf((playback-first.at)/maxf(1.,last.at-first.at),0.,1.)
	var heading:=lerp_angle(first.yaw,last.yaw,t)
	var forward:Vector2=street.forward(heading)
	lag=clampf((playback-last.at)*.001,0.,.09) if not packet.locked else 0.
	var target:Vector2=street.point(first).lerp(street.point(last),t)+forward*last.speed*lag
	var weight:=1.-exp(-dt*28.)
	var pos:Vector2=street.position_2d
	pos=target if pos.distance_squared_to(target)>144. else pos.lerp(target,weight)
	street.position_2d=pos
	street.yaw=lerp_angle(street.yaw,heading,weight)
	street.speed=packet.speed
	street.steering=lerpf(first.steer,last.steer,t)
	car.position=Vector3(pos.x,0,pos.y)
	car.rotation.y=street.yaw
	var cab=street.cockpit.cabin_view
	if not packet.locked and absf(street.speed)<=.05 and cab.open[1] and cab.swing[1]>.78 and street.focused and not street.frozen and not street.hud.map_open:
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
	var garage:bool=street.places.any(func(p):return p.kind=="home" and street.point(street.garage_slot(p)).distance_squared_to(spot)<1.)
	street.pending_exit={"point":spot,"angle":car.rotation.y,"width":street.car_width,"length":street.car_length,"garage":garage}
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
	street.position_2d=spot
	street.yaw=-Vector2.UP.angle_to(out)
	street.orbit=0.
	street.pitch=-.15
	street.stream()
	if not street.finish_exit():
		street.veil.show()
		street.veil.modulate.a=1.
		street.hud.tell("Finding a clear spot to step out…")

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
	driver_id=""
	samples.clear()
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

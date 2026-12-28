extends RefCounted
## Consent travels with existing regional reports. Follow the same interpolated
## peer car the street sees, leaving the rider's own parked model untouched.
const Bindings=preload("res://scripts/control_bindings.gd")
var driver_id:=""
var companion:=""
var request:=""
var applicant:=""
var waiting:=false
var queued:Dictionary={}
var ack:=0
const Seat=preload("res://scripts/city_trial_seat.gd")
var seat:Seat
var stopped:=false

func target(city) -> String:
	if waiting or request or companion or city.driving() or city.furniture.active() or city.stops.refuel.busy_hands():return ""
	return city.peers.driver_at_reticle()

func interact(city) -> bool:
	if driver_id:
		if stopped:send(city,{"operation":"leave"})
		else:city.tell("Wait for the driver to stop.")
		return true
	if waiting:
		send(city,{"operation":"cancel","request":request})
		return true
	var driver:=target(city)
	if not driver:return false
	send(city,{"operation":"request","driverId":driver})
	return true

func answer(city,key:int) -> bool:
	if not applicant or key not in [KEY_Y,KEY_N]:return false
	send(city,{"operation":"accept" if key==KEY_Y else "decline","request":request})
	return true

func send(city,action:Dictionary) -> void:
	if queued:return
	queued=action
	city.elapsed=city.REPORT

func attach(body:Dictionary) -> void:
	if driver_id:body.mode="passenger"
	if ack:body.rideAck=ack
	if queued:
		body.ride=queued
		queued={}

func sync(city,data:Dictionary) -> void:
	var state:Dictionary=data.get("ride",{})
	var previous:=companion
	request=state.get("request","")
	waiting=state.get("waiting",false)
	applicant=state.get("name","") if request else ""
	companion=state.get("name","") if state.has("driver") else ""
	driver_id=state.driverId if state.get("driver",true)==false else ""
	if seat and not data.has("rideExit") and (not driver_id or seat.peer.get("id")!=driver_id):
		seat.leave()
		seat=null
	if data.has("rideExit"):
		var exit:Dictionary=data.rideExit
		if ack==int(exit.at):return
		ack=int(exit.at)
		city.player=Vector2(exit.x,exit.z)
		city.aim=exit.yaw
		city.tilt=-.08
		city.district.gallery=exit.y
		if exit.reason in ["flooded","disconnected"]:
			if seat:seat.leave()
			city.district.stream(city.player,false,true)
			city.stops.stream()
		else:
			city.alight(seat,true)
		seat=null
		city.update_camera()
		match exit.reason:
			"flooded":city.tell("Car flooded  ·  You and the driver were taken to Relay.")
			"disconnected":city.tell("Ride disconnected  ·  Back at your pickup point.")
			_:city.tell("Stepped out")
		return
	if state.has("error"):
		city.tell(state.error)
	elif companion and not previous:
		city.tell("Riding with "+companion if driver_id else companion+" joined you.")
	# A tow ends the ride for both players. Keep the driver's recovery
	# destination and repair estimate from impact_result on screen.
	elif previous and not companion and not data.get("recovery"):
		city.tell(previous+" left the car.")

func look(relative:Vector2) -> void:
	if seat:seat.look(relative)

func follow(city,dt:float) -> void:
	var g:Dictionary=city.peers.others.get(driver_id,{})
	if g.is_empty() or g.mode!="car":
		stopped=false
		city.hint.text="Waiting for the driver's connection…"
		return
	city.player=g.point
	city.aim=g.heading
	city.district.stream(city.player,true)
	city.district.gallery=city.vehicle_elevation(city.player)
	city.stops.stream()
	stopped=g.get("halted",false)
	if seat and (not is_instance_valid(seat.car) or seat.car!=g.get("node") or not is_instance_valid(seat.exterior_model)):
		seat.leave()
		seat=null
	if not seat and is_instance_valid(g.get("model")) and g.has("size") and g.has("appearance"):
		var prep=preload("res://scripts/street_preparation.gd")
		var spec:Dictionary=prep.select_model(prep.catalogue().items,g.vehicle)
		seat=Seat.new()
		seat.setup(city,spec.item,spec.item.variants[spec.index],false,g)
	if seat:
		seat.update(dt)
	else:
		city.camera.position=Vector3(city.player.x,city.district.gallery+1.22,city.player.y)
		city.camera.rotation=Vector3(-.12,city.aim,0.)
	city.district.tick(city.player,minf(dt,.1),city.camera)
	city.update_hud(dt)

func hint(city) -> String:
	if applicant:return applicant+" wants a ride    ·    Y   Accept     N   Decline"
	if waiting:return Bindings.hint("Waiting for driver    ·    E    Cancel request")
	if driver_id:
		if seat and is_instance_valid(seat.cockpit):
			var cab=seat.cockpit.cabin_view
			if cab.focus=="door1":return Bindings.hint("E    Get out") if stopped else "Wait for the driver to stop."
			if cab.hint:return cab.hint
		return "Riding with "+companion+(Bindings.hint("    ·    E    Get out") if stopped else "    ·    Wait for a stop")
	if target(city):return Bindings.hint("E    Ask for a ride")
	return ""

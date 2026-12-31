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
const Outfit=preload("res://scripts/guest_meshes.gd").OutfitImport
var fitting:Fitting
var preview:=""
var focus_time:=0.
var looking_away:=0.
var seat:Seat
var stopped:=false

# Prepare the requested passenger seat during the invitation. All scene
# work stays on the main thread and out of the street. A quick acceptance
# takes just the completed work and finishes the seat normally.
class Fitting:
	var imports:Outfit
	var parts:Array[PackedStringArray]=[]
	var bodies:Array[Node3D]=[]
	var index:=0
	var driver:String
	var prepared:Seat
	var look:Dictionary
	var local_look:Dictionary
	var damage:int

	func _init(city,who:String,other:Dictionary) -> void:
		driver=who
		look=other.duplicate(true)
		parts.append(Seat.Cockpit.parts_for(Seat.Cockpit.visible_outfit(other,false),false))
		parts.append(Seat.Cockpit.parts_for(Seat.Cockpit.visible_outfit(city.game.bootstrap.character,true),true))
		imports=Outfit.new(parts[0]+parts[1])
		imports.prefetch(city.vehicle_renderer)

	func _notification(what:int) -> void:
		if what==NOTIFICATION_PREDELETE:
			for body in bodies:
				preload("res://scripts/street_players.gd").discard_partial(body)
				body.free()
			if prepared:prepared.discard_fitting()

	func matches(g:Dictionary) -> bool:
		return prepared and is_instance_valid(prepared.car) and is_instance_valid(prepared.exterior_model) \
			and prepared.car==g.node and prepared.exterior_model==g.model \
			and damage==int(g.get("damage",0)) and look==g.appearance

	static func seat_for(city,g:Dictionary,fitted:Array) -> Seat:
		var prep=preload("res://scripts/street_preparation.gd")
		var spec:Dictionary=prep.select_model(prep.catalogue().items,g.vehicle)
		var result:=Seat.new()
		result.fit(city,spec.item,spec.item.variants[spec.index],false,g,fitted)
		return result

	func stage(city,g:Dictionary) -> void:
		if index<parts.size():
			advance(city.vehicle_renderer)
		elif not prepared:
			look=g.appearance.duplicate(true)
			local_look=Seat.Cockpit.visible_outfit(city.game.bootstrap.character,true)
			damage=int(g.get("damage",0))
			prepared=seat_for(city,g,take(driver))
		elif prepared.cockpit.cabin_view.build_step<8:
			# Mirrors, audio and live instruments need a mounted cockpit.
			prepared.cockpit.cabin_view.build_next(prepared)

	func advance(renderer) -> void:
		if index>=parts.size() or not imports.advance(renderer):return
		# Street tinting consumes the newly loaded car or pedestrian.
		# Cabin paints belong to the fitted actors, including on cancel.
		var start:int=renderer.contours.size()
		if bodies.size()<=index:
			# Leave the rig unparented until the requested trim is ready.
			var actor:=Seat.Cockpit.Wardrobe.new()
			actor.setup(renderer.load_art)
			renderer.contours.resize(start)
			bodies.append(actor)
			return
		var body=bodies[index]
		var ids:=parts[index]
		for i in ids.size():
			if body.active.has(ids[i]):continue
			if not body.equip(ids.slice(0,i+1)):index=parts.size()
			renderer.contours.resize(start)
			return
		index+=1

	func take(who:String) -> Array:
		if who!=driver:return []
		var fitted:=bodies
		bodies=[]
		return fitted

func cancel_fitting() -> void:
	fitting=null
	preview=""
	focus_time=0.
	looking_away=0.

# Use the same reticle hit as the invitation hint. Only the two outfits
# are read ahead. No second cabin, seat reservation or network traffic.
func anticipate(city,who:String,dt:float) -> void:
	if (fitting and not preview) or waiting or queued or request or driver_id:return
	if not who:
		if preview:
			looking_away+=dt
			if looking_away>.55:cancel_fitting()
		return
	if who!=preview:
		cancel_fitting()
		preview=who
	looking_away=0.
	focus_time+=minf(dt,.08)
	if fitting or focus_time<.18:return
	var g:Dictionary=city.peers.others.get(who,{})
	if g.has("appearance"):fitting=Fitting.new(city,who,g.appearance)

func prepare_step(city) -> void:
	var g:Dictionary=city.peers.others.get(fitting.driver,{})
	if driver_id:return
	if preview and (city.blocked(false) or city.driving() or city.furniture.active() or g.get("appearance")!=fitting.look):
		cancel_fitting()
		return
	if g.get("mode")!="car" or not g.get("stopped") or not is_instance_valid(g.get("model")) \
			or city.player.distance_squared_to(g.point)>36. or (fitting.prepared and not fitting.matches(g)):
		cancel_fitting()
		return
	if preview:
		if looking_away<=.05 and fitting.index<fitting.parts.size():fitting.advance(city.vehicle_renderer)
	else:fitting.stage(city,g)

func target(city) -> String:
	if waiting or request or companion or city.driving() or city.furniture.active() or city.stops.refuel.busy_hands():return ""
	return city.peers.driver_at_reticle()

func interact(city) -> bool:
	if driver_id:
		if stopped:send(city,{"operation":"leave"})
		else:city.tell("Wait for the driver to stop.")
		return true
	if waiting:
		cancel_fitting()
		send(city,{"operation":"cancel","request":request})
		return true
	var driver:=target(city)
	if not driver:return false
	send(city,{"operation":"request","driverId":driver})
	# Only the two invited outfits need decoding. The scene still fits
	# the latest driver and passenger at acceptance, even if interrupted.
	var other:Dictionary=city.peers.others.get(driver,{})
	if fitting and (fitting.driver!=driver or other.get("appearance")!=fitting.look):cancel_fitting()
	preview=""
	if other.has("appearance") and not fitting:
		fitting=Fitting.new(city,driver,other.appearance)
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
	if fitting and not preview and not waiting and not queued and not driver_id:cancel_fitting()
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
			city.restore_street()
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
		if fitting and fitting.driver==driver_id and fitting.matches(g) \
				and fitting.local_look==Seat.Cockpit.visible_outfit(city.game.bootstrap.character,true):
			seat=fitting.prepared
			fitting.prepared=null
		else:
			seat=Fitting.seat_for(city,g,fitting.take(driver_id) if fitting else [])
		cancel_fitting()
		seat.board()
	if seat:
		seat.update(dt)
	else:
		city.camera.position=Vector3(city.player.x,city.district.gallery+1.22,city.player.y)
		city.camera.rotation=Vector3(-.12,city.aim,0.)
	city.district.tick(city.player,minf(dt,.1),city.camera)
	city.update_hud(dt)

func hint(city,dt:=0.) -> String:
	if applicant:return applicant+" wants a ride    ·    Y   Accept     N   Decline"
	if waiting:return Bindings.hint("Waiting for driver    ·    E    Cancel request")
	if driver_id:
		if seat and is_instance_valid(seat.cockpit):
			var cab=seat.cockpit.cabin_view
			if cab.focus=="door1":return Bindings.hint("E    Get out") if stopped else "Wait for the driver to stop."
			if cab.hint:return cab.hint
		return "Riding with "+companion+(Bindings.hint("    ·    E    Get out") if stopped else "    ·    Wait for a stop")
	var who:=target(city)
	if dt>0.:anticipate(city,who if not city.blocked(false) else "",dt)
	if who:return Bindings.hint("E    Ask for a ride")
	return ""

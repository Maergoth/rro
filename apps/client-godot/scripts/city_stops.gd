extends Node3D
## The same forecourt, staff, hose and gauge as the street. A single city
## presence stream confirms all interactions, including the player's feet
## and facing at a counter. The player's camera never leaves the district.
const Preparation=preload("res://scripts/street_preparation.gd")
const Energy=preload("res://scripts/vehicle_energy.gd")
const Health=preload("res://scripts/health_strip.gd")
const UI=preload("res://scripts/atlas_ui.gd")
var city
var places:Array
var batches:={}
var energy:=Energy.new()
var refuel:=preload("res://scripts/refueling.gd").new()
var angling=preload("res://scripts/city_fishing.gd").new()
const Dealer=preload("res://scripts/city_dealer.gd")
const WALK_RADIUS=preload("res://scripts/city_neighborhood.gd").WALK_RADIUS
var dealers:Array=[]
var dealer:Dealer
var focused:bool:
	get:return city.focused
var activity:=preload("res://scripts/commute_activity.gd").new()
var counter:Dictionary
var quote:Dictionary
var item:=0
var hint:=""

# Shared street equipment expects a view, a control for receipts and a
# source of confirmed walking positions. Here they use the same controller.
var street:Node:
	get:return self
var hud:Node:
	get:return self
var players:Node:
	get:return self
var game:Node:
	get:return city.game
var region:String:
	get:return city.region
var leaving:bool:
	get:return not city.connected
var waiting:bool:
	get:return city.pending
var frozen:bool:
	get:return city.busy
var position_2d:Vector2:
	get:return city.player
	set(value):city.player=value
var paint:ShaderMaterial:
	get:return city.district.paint
var vehicle_id:String:
	get:return city.vehicle.get("vehicle","")
var pitch:float:
	get:return city.tilt
var yaw:float:
	get:return city.aim
var sunlight:RefCounted:
	get:return city.sunlight
var lens:Camera3D:
	get:return city.camera
var vehicle_renderer:Node:
	get:return city.vehicle_renderer
var car:Node3D:
	get:return city.car
var driving:bool:
	get:return city.driving()
var driver:bool:
	get:return driving
var parking:Dictionary:
	get:return {"x":car.center.x,"z":car.center.y} if car and not driving else {}
var car_width:float:
	get:return car.size.y
var car_length:float:
	get:return car.size.x
var seated:=false
var automatic:=false
var bicycle:=false
var fuel_station:Dictionary
var has_phone:=true
var timer:float:
	set(value):city.remaining=value

func can_board() -> bool:
	return car and car.near_door(position_2d)

func forward(angle:float) -> Vector2:
	return Vector2.UP.rotated(-angle)

func walkable(p:Vector2) -> bool:
	return city.district.clear_at(p,position_2d)

func tell(message:String) -> void:
	city.tell(message)

func meters(distance:float) -> String:
	return city.directions.distance(distance)

func setup(host,data:Dictionary) -> void:
	city=host
	places=data.project.get("services",[])
	dealers=data.project.get("dealers",[])
	for place:Dictionary in dealers:
		city.district.ground.add_pad(Rect2(place.x-24.,place.z-6.,48.,32.),place.level,6.)
	for place:Dictionary in places:
		var footprint:=Rect2(place.x-14.,place.z-4.,28.,28.)
		city.district.ground.add_pad(footprint,place.level,6.)
	# The clerk uses the existing staged outfit loader, without starting
	# a second pedestrian or traffic simulation.
	add_child(activity)
	activity.set_process(false)
	refuel.trip=self
	angling.setup(self)
	if data.get("energy"):
		var state:Dictionary=data.energy
		energy=Energy.new(self,state.sku,state.kind,true)
		energy.apply(state)

func stream() -> void:
	angling.stream()
	if dealer and dealer.distant():
		dealer.unload()
		dealer=null
	if not dealer:
		for site:Dictionary in dealers:
			if position_2d.distance_squared_to(Vector2(site.x,site.z))<255.*255.:
				dealer=Dealer.new(self,site,Callable())
				dealer.build()
				break
	if dealer:dealer.stream()
	var district=city.district
	var lighting=district.ground.lighting
	for site:Dictionary in places:
		var d:=position_2d.distance_squared_to(Vector2(site.x,site.z))
		var key:=Preparation.cell(site)
		if batches.has(key):
			if d>310.*310.:
				var block=batches[key]
				lighting.surfaces.erase(block._paint)
				batches.erase(key)
				district.buildings.erase(block)
				block.queue_free()
			continue
		if d>255.*255.:continue
		if not vehicle_renderer:city.create_renderer()
		activity.renderer=vehicle_renderer
		var block=district.make_block(site.level,site.id)
		block.build(Vector2(site.x,site.z),[site],district.paint,region)
		block.station.street=self
		block._paint.set_shader_parameter("service_level",site.level)
		lighting.surfaces.append(block._paint)
		district.ground.register_block(block)
		batches[key]=block
	if batches:activity.tint=Color("747f9e").lerp(Color.WHITE,district.daylight.daylight)

func confirm_walk() -> void:
	if city.reporting:await city.received
	if leaving or driving:return
	city.report()
	await city.received

func save_meter() -> void:
	energy.sending=true
	game.api.request_json(Energy.PATH,HTTPClient.METHOD_POST,energy.request_body("consume",region),_meter_saved,true)

func _meter_saved(ok:bool,data:Dictionary,_status:int) -> void:
	energy.sending=false
	if ok:energy.apply(data.energy)

func at_counter(site:Dictionary) -> bool:
	var clinic:bool=site.kind=="clinic"
	var gap:float=site.z+(.94 if clinic else 13.48)-position_2d.y
	var forward:=-cos(yaw)
	if absf(city.district.gallery-site.level)>.6 or gap<=0. or forward<=0. or gap>forward*2.6:return false
	var half:=2.8 if clinic else 2.7
	var eye:float=city.district.EYE+tan(pitch)*gap/forward
	var dx:float=position_2d.x-site.x
	return eye>=.4 and eye<=2.25 and absf(dx)<=half and absf(dx-sin(yaw)*gap/forward)<=half

func refresh() -> void:
	hint=""
	var desk:Dictionary
	fuel_station={}
	if not driving:
		for site:Dictionary in places:
			if not batches.has(Preparation.cell(site)):continue
			if site.kind=="fuel" and position_2d.distance_squared_to(Vector2(site.x,site.z))<17.*17.:fuel_station=site
			if at_counter(site):desk=site
	if desk!=counter:
		quote={}
		item=0
		counter=desk
	refuel.refresh(self,fuel_station)
	if refuel.busy_hands() or refuel.target:
		hint=refuel.hint
	elif dealer:
		hint=dealer.prompt()
	elif not driving and angling.structures:
		var prompt:String=angling.prompt()
		if prompt:hint="E    "+prompt
	elif counter:
		var clinic:bool=counter.kind=="clinic"
		if not quote:
			hint="E    Ask about treatment" if clinic else "E    Ask about snacks"
		elif clinic:
			if quote.physical>=quote.physicalMax and quote.mental>=quote.mentalMax:
				hint="You're in good health"
			else:hint="E    Restore body and mind   ·   "+UI.money(quote.doctorCents)
		elif quote.get("snack"):hint=quote.snack.name+" packed for your next shift"
		else:
			var snack:Dictionary=quote.snacks[item]
			hint="Scroll    Choose snack     E    %s  ·  +%d XP  ·  %s"%[snack.name,snack.xp,UI.money(snack.priceCents)]

func cycle(index:int) -> bool:
	if not quote.get("snacks") or quote.get("snack"):return false
	item=posmod(item+index,quote.snacks.size())
	refresh()
	return true

func interact(pointer:bool) -> bool:
	refresh()
	if refuel.interact(self,pointer):return true
	if dealer and dealer.interact():return true
	if angling.prompt():
		angling.open_box()
		return true
	if not counter:return false
	var clinic:bool=counter.kind=="clinic"
	if quote:
		if clinic and quote.physical>=quote.physicalMax and quote.mental>=quote.mentalMax:return true
		if not clinic and quote.get("snack"):return true
	city.pending=true
	if quote:purchase()
	elif clinic:game.api.request_json(Health.PATH,HTTPClient.METHOD_GET,{},receipt.bind(true),true)
	else:game.api.request_json(Energy.PATH,HTTPClient.METHOD_POST,{"action":"view"},receipt.bind(false),true)
	return true

func purchase() -> void:
	await confirm_walk()
	if leaving:return
	if not counter or not at_counter(counter):
		city.pending=false
		return
	var body:={"regionId":region,"x":position_2d.x,"z":position_2d.y}
	var clinic:bool=counter.kind=="clinic"
	if clinic:
		body.merge({"action":"doctor","clinicId":counter.id,"priceCents":quote.doctorCents})
	else:
		var snack:Dictionary=quote.snacks[item]
		body.merge({"action":"snack","stationId":counter.id,"sku":quote.sku,"snackId":snack.id,"priceCents":snack.priceCents})
	game.api.request_json(Health.PATH if clinic else Energy.PATH,HTTPClient.METHOD_POST,body,receipt.bind(clinic),true)

func receipt(ok:bool,data:Dictionary,_code:int,clinic:bool) -> void:
	if leaving:return
	city.pending=false
	if not ok:
		quote={}
		tell(data.get("error",{}).get("message","Check your balance before trying again."))
		return
	quote=data.vitals if clinic else data.energy
	Energy.sync_cash(game,data if clinic else quote)
	if clinic:Health.sync(game,data)
	else:energy.apply(quote)
	if data.get("paidCents"):
		tell(("Health restored" if clinic else "Snack packed")+"   ·   Paid "+UI.money(data.paidCents))
	elif clinic:tell("Physical %d / %d    Mental %d / %d"%[quote.physical,quote.physicalMax,quote.mental,quote.mentalMax])
	else:tell("Your first task next shift earns bonus XP.")

func tow(data:Dictionary,guide:=true) -> void:
	var slot:Dictionary=data.cityParking
	car.center=Vector2(slot.x,slot.z)
	car.yaw=slot.yaw
	car.align()
	if guide or not city.destination or city.destination.get("kind")=="car":
		city.destination={"id":"car","kind":"car","name":"My car","x":slot.x,"z":slot.z}
	city.car_relocated.emit()

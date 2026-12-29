extends "res://scripts/car_dealer.gd"
## Keep the rotating delivery, vehicle finishes, finance and trade ledger
## shared with the first-car showroom. Both the twelve displays and the
## handover bays stand on a single level pad in the live neighborhood.
const Vehicle=preload("res://scripts/city_vehicle.gd")
const Energy=preload("res://scripts/vehicle_energy.gd")
const Surfaces=preload("res://scripts/outdoor_surfaces.gd")
const Tag=Surfaces.Tag
var building
var city
var yard_view:Lot
var collision_start:=0
const Seat=preload("res://scripts/city_trial_seat.gd")
var cabin:Seat
var held:={}

func build() -> void:
	city=street.city
	send=submit
	building=city.district.make_block(shop.level,shop.id)
	# Restrict the display lights to this showroom, even on sloping streets.
	building._paint=city.district.paint.duplicate() as ShaderMaterial
	Surfaces.bind(building._paint)
	building._paint.set_shader_parameter("showroom",Vector3(entrance.x,entrance.y,1.))
	building._paint.set_shader_parameter("service_level",shop.level)
	city.district.ground.lighting.surfaces.append(building._paint)
	yard_view=Lot.new()
	building.add_child(yard_view)
	yard_view.build(building,entrance,branch_name())
	if not street.vehicle_renderer:city.create_renderer()
	var x:=entrance.x
	var z:=entrance.y
	# The directory is a walk-up terminal just inside the entrance.
	var post:=x+3.55
	building._box(post,.105,z+6.91,.64,.21,.48,"688493"+Tag.METAL)
	building._box(post,.61,z+6.91,.238,.84,.243,Lot.DARK+Tag.ENAMEL)
	building._box(post,1.39,z+6.91,1.03,.745,.107,Lot.DARK+Tag.ENAMEL)
	building._box(post,1.38,z+6.849,.954,.649,.026,"1c525e"+Tag.ENAMEL)
	building._box(post,1.683,z+6.829,.946,.045,.027,Lot.AQUA+Tag.LAMP)
	Lot.label_3d(building,Vector3(post,1.475,z+6.83),PI,"DIRECTORY",Lot.MILK,.135,.84)
	Lot.label_3d(building,Vector3(post,1.255,z+6.83),PI,"Sales   /   Keys",Lot.AQUA,.118,.84)
	building.solids.append(Rect2(post-.354,z+6.618,.708,.576))
	for side:float in [-1.,1.]:
		var bay:=x+side*18.
		building._box(bay,.007,z+12.25,7.,.014,14.,Lot.TARMAC)
		for i in 5:
			building._box(bay,.022,z+5.25+i*3.5,6.88,.015,.105,Lot.MILK)
		for i in 4:
			building._box(bay-side*3.14,.087,z+7.+i*3.5,.22,.171,1.91,Lot.GOLD+Tag.ENAMEL)
		building._box(bay,.87,z+19.66,.123,1.74,.123,Lot.DARK+Tag.METAL)
		building._box(bay,1.823,z+19.66,3.,.67,.144,Lot.DARK+Tag.ENAMEL)
		building._box(bay,2.178,z+19.66,3.08,.058,.187,Lot.AQUA+Tag.LAMP)
		Lot.label_3d(building,Vector3(bay,1.83,z+19.577),PI,"KEY PICKUP",Lot.MILK,.41,2.73)
		building.solids.append(Rect2(bay-.09,z+19.57,.18,.18))
	building._bake(building)
	collision_start=building.solids.size()
	for i in yard_view.bounds:building.solids.append(yard_view.bounds[i])
	city.district.ground.register_block(building)

func distant() -> bool:
	return not seated and not menu_open() and not pending and entrance.distance_squared_to(city.player)>310.*310.

func unload() -> void:
	city.district.ground.lighting.surfaces.erase(building._paint)
	city.district.buildings.erase(building)
	building.queue_free()
	yard_view=null

func lot() -> Lot:
	return yard_view

func stream() -> void:
	var p:Vector2=street.position_2d
	if seated:return
	if p.distance_squared_to(entrance+Vector2(0.,20.))>155.*155.:return
	load_stock()
	if city.connected and not pending and not menu_open() and Time.get_ticks_msec()>=stock_due:request("view")
	if offers:stream_displays(yard_view,p)
	yard_view.guide_driver(p,street.car.yaw if street.driving else street.yaw,street.driving,at_lift())

func show_car(i:int) -> void:
	super.show_car(i)
	update_display(i)

func update_display(i:int) -> void:
	var removed:=held.has(i) or seated and i==chosen
	building.solids[collision_start+i]=Rect2() if removed else yard_view.bounds[i]
	if yard_view.bodies.has(i):yard_view.bodies[i].visible=not removed
	yard_view.tags[i].visible=not removed

func sync_displays(players:Array,away:Array) -> void:
	var used:={}
	for display:Dictionary in away:
		if display.get("shop")==shop.id:used[int(display.bay)]=true
	for row:Dictionary in players:
		var display:Dictionary=row.get("display",{})
		if display.get("shop")==shop.id:used[int(display.bay)]=true
	if held==used:return
	held=used
	for i:int in yard_view.bounds:update_display(i)

func near() -> int:
	var index:=super.near()
	return -1 if held.has(index) else index

func within_reach(i:int) -> bool:
	return not held.has(i) and super.within_reach(i)

func parked_here() -> bool:
	return not street.driving and street.car and street.car.center.distance_to(Vector2(shop.x,shop.z))<=36.

func at_lift() -> bool:
	return not seated and street.driving and absf(street.car.speed)<=.05 and yard_view.in_bay(city.player,street.car.yaw)

func open_service() -> bool:
	if not at_lift() or menu_open():return false
	street.car.speed=0.
	error=""
	open_sheet(false,true)
	request("view")
	return true

func kiosk() -> bool:
	if not at_shop():return false
	var to:Vector2=entrance+Vector2(3.55,6.91)-city.player
	return to.y>0. and to.length()<2.1 and to.normalized().dot(street.forward(street.yaw))>.53

func prompt() -> String:
	if seated:
		if not testing:return "W / S    Start test drive        E    Step out"
		if yard_view.contains(city.player):return "E    Return keys"
		return "Return to "+branch_name()+"    ·    "+street.meters(city.player.distance_to(entrance))
	if street.driving:return "R    Service lift" if at_lift() else ""
	if kiosk():return "E    "+branch_name()+"   ·   Sales and keys"
	var i:=near()
	if i>=0 and yard_view.built.has(i):return "E    Inspect   ·   "+stock[i].name
	return ""

func interact() -> bool:
	if kiosk():
		browse()
		return true
	var i:=near()
	if i<0 or not yard_view.built.has(i):return false
	browse(i)
	return true

func sit(drive_now:=false) -> void:
	if pending or seated or not menu_open() or not within_reach(chosen):return
	pending="trial"
	sheet.redraw()
	city.pending=true
	await street.confirm_walk()
	if not is_instance_valid(city) or not city.connected:return
	var body:Dictionary=city.pose("foot")
	body.merge({"pickupShop":shop.id,"sku":offer(chosen).key,"delivery":ledger.revision})
	body.action="trial"
	key_request(body,boarded.bind(drive_now))

func key_request(body:Dictionary,done:Callable) -> void:
	# Keep the same receipt token if the connection dropped just as the
	# keys changed hands. A rejected action always goes straight to the HUD.
	body.keyToken=str(Time.get_ticks_usec())
	city.game.api.request_json(city.PATH,HTTPClient.METHOD_POST,body,func(ok:bool,data:Dictionary,status:int):
		if not is_instance_valid(city) or not city.connected:return
		if not ok and (status==0 or status>=500):
			city.game.api.request_json(city.PATH,HTTPClient.METHOD_POST,body,done,true)
		else:done.call(ok,data,status)
	,true)

func boarded(ok:bool,data:Dictionary,_status:int,drive_now:bool) -> void:
	if not is_instance_valid(city) or not city.connected:return
	pending=""
	city.pending=false
	if not ok:
		error=data.get("error",{}).get("message","The dealer couldn’t release the keys.")
		if menu_open():sheet.redraw()
		return
	var state:Dictionary=data.display
	original={"car":city.car,"vehicle":city.vehicle,"energy":street.energy,"destination":city.destination}
	# The owned car remains where it was parked and still blocks the loaner.
	if city.car:
		var parked=city.district.make_block(0.,"trial_parked")
		parked.transform=city.car.transform
		var span:Vector2=Vector2(city.car.size.y,city.car.size.x)
		parked.solids.append(Rect2(-span*.5,span))
		original.body=parked
	seated=true
	update_display(chosen)
	city.vehicle=state.merged({"id":"display-"+str(chosen)})
	city.car=Vehicle.new()
	city.district.add_child(city.car)
	city.car.park(city.district,city.camera,city.vehicle)
	city.car.preview=true
	city.district.car=city.car
	city.car.driver=true
	city.player=city.car.center
	street.energy=Energy.new(street,state.vehicle,stock[chosen].recipe)
	city.destination={}
	cabin=Seat.new()
	cabin.setup(city,stock[chosen],offer(chosen))
	if drive_now:launch()
	close()
	city.apply_reply(data)
	city.update_hud(0.)

func launch() -> void:
	if not seated or testing:return
	testing=true
	cabin.dealer.testing=true
	city.destination={"id":shop.id,"name":branch_name(),"kind":"dealer","x":entrance.x,"z":entrance.y+7.}
	city.tell("Test drive   ·   Return the car here when you’re done.")

func finish() -> void:
	if not seated or pending:return
	if not yard_view.contains(city.player):
		city.destination={"id":shop.id,"name":branch_name(),"kind":"dealer","x":entrance.x,"z":entrance.y+7.}
		city.tell("Drive back to "+branch_name()+" to return the keys.")
		return
	var exit:Vector2=city.car.leave()
	if not exit.is_finite():
		city.tell("Stop inside the lot and leave space by the door.")
		return
	city.car.driver=true
	city.pending=true
	pending="returnTrial"
	if city.reporting:await city.received
	if not city.connected:return
	var body:Dictionary=city.pose("car")
	body.action="returnTrial"
	body.exit={"x":exit.x,"z":exit.y,"y":city.vehicle_elevation(exit),"yaw":wrapf(city.car.yaw,-PI,PI)}
	key_request(body,returned.bind(exit))

func returned(ok:bool,data:Dictionary,_status:int,exit:Vector2) -> void:
	if not is_instance_valid(city) or not city.connected:return
	city.pending=false
	pending=""
	if not ok:
		city.tell(data.get("error",{}).get("message","The dealer couldn't confirm the return. Try again."))
		return
	seated=false
	testing=false
	city.player=exit
	city.aim=-Vector2.UP.angle_to(city.car.center-exit)
	city.tilt=-.19
	city.district.gallery=city.vehicle_elevation(exit)
	city.car.driver=false
	city.alight(cabin,false,true)
	cabin=null
	if original.has("body"):
		city.district.buildings.erase(original.body)
		original.body.queue_free()
	city.car=original.car
	city.vehicle=original.vehicle
	city.district.car=city.car
	street.energy=original.energy
	city.destination=original.destination
	original.clear()
	city.apply_reply(data)
	city.update_camera()
	city.tell("Keys returned   ·   "+stock[chosen].name)

func face(p:Vector2,pitch:float) -> void:
	city.aim=-Vector2.UP.angle_to(p-city.player)
	city.tilt=pitch
	city.update_camera()

func open_sheet(inspect:bool,drive_in:bool) -> void:
	city.busy=true
	city.release()
	for label in [city.hint,city.guide,city.notice,city.marker]:label.hide()
	sheet=Menu.new()
	city.add_child(sheet)
	sheet.setup(self,inspect,drive_in)

func close() -> void:
	if committing():return
	if menu_open():
		sheet.hide()
		sheet.queue_free()
		sheet=null
	city.busy=false
	city.update_camera()
	for label in [city.hint,city.guide,city.notice,city.marker]:label.show()
	city.capture()

func submit(body:Dictionary) -> void:
	if body.action!="view":
		body.city=true
		if city.reporting:await city.received
		if not city.connected:return
		city.report()
		await city.received
	if city.connected:city.game.api.request_json("/v1/character/garage",HTTPClient.METHOD_POST,body,reply.bind(body),true)

func reply(ok:bool,result:Dictionary,_code:int,body:Dictionary) -> void:
	if not is_instance_valid(city) or not city.connected:return
	pending=""
	if not ok or not apply_stock(result):
		error=result.get("error",{}).get("message","Couldn’t update the lot. Refresh the quote.")
		ledger={}
		stock_due=Time.get_ticks_msec()+30000
		if menu_open():sheet.reset()
	else:
		Energy.sync_cash(city.game,{"cashCents":result.cash})
		if body.action in ["buy","select"]:
			collect(body.sku,result.pickup)
			var state:Dictionary=result.energy
			street.energy=Energy.new(street,state.sku,state.kind,true)
			street.energy.apply(state)
			return
		if body.action in ["service","repair"]:
			Lot.Art.damage(city.car.exterior,0)
			city.vehicle.damage=0
			close()
			city.tell("Repaired   ·   "+money(body.repairCents)+" paid")
			return
	if menu_open():sheet.redraw()

func collect(key:String,slot:Dictionary) -> void:
	close()
	guide(-1)
	if city.car:city.car.queue_free()
	var item:=owned(key)
	city.vehicle={"id":city.game.bootstrap.character.id,"vehicle":key,"paintSeed":item.paintSeed,
		"damage":item.damage,"x":slot.x,"z":slot.z,"yaw":slot.yaw}
	city.car=Vehicle.new()
	city.district.add_child(city.car)
	city.car.park(city.district,city.camera,city.vehicle)
	city.district.car=city.car
	city.destination={"id":"car","kind":"car","name":"My car","x":slot.x,"z":slot.z}
	city.tell("Keys collected   ·   "+catalog[key].name+" is in the marked pickup row.")

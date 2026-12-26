extends "check-car-cabin.gd"
## Launch with check-shared-ride.mjs for an isolated local server.
const Trip=preload("res://scripts/travel.gd")
class TestGame extends Node:
	var api:=preload("res://scripts/api_client.gd").new()
	var bootstrap={"character":{"homeRegionId":"us-mid-atlantic","phone":true}}
	var activity_window
	var trip:=Trip.new()
	var directory_view
	var directory_channel:=""
	var directory_resume:Callable
	var phone_input:Callable
	func read_local(channel:String,resume:Callable,_employer:={},_lens=null,camera_controls:=Callable()) -> void:
		directory_channel=channel
		directory_resume=resume
		phone_input=camera_controls

func client(driver:bool) -> TestGame:
	var game:=TestGame.new()
	root.add_child(game)
	game.add_child(game.api)
	game.api.session_token=OS.get_environment("RIDE_A" if driver else "RIDE_B")
	game.api.server_url="http://127.0.0.1:"+OS.get_environment("RIDE_PORT")
	var trip=game.trip
	game.add_child(trip)
	trip.game=game
	trip.region="us-mid-atlantic"
	trip.size=Vector2(1600,900)
	var b:=Offline.new()
	trip.attach(b)
	var data:=fixture(14.)
	data.places[1].merge({"roleId":"","serving":true,"isNpc":true})
	data.vehicle="puddlejumper-city-car-00" if driver else "bike"
	if driver:data.paintSeed=int(OS.get_environment("RIDE_PAINT"))
	data.boarded=true
	data.inCrew=true
	data.parking={"x":170. if driver else 188.,"z":162.8,"kind":"street","yaw":-PI*.5}
	b.setup(data)
	b.set_process(false)
	if b.blend:b.blend.kill()
	b.veil.hide()
	b.build_more(100)
	if driver:
		b.has_phone=false
		trip.choose_destination()
		check(b.driving and b.free_roam and not b.choosing and not trip.choice,"drivers without a device keep control")
		press(b,KEY_V)
		check(b.shopping_homes and not b.choosing,"for-sale signs work without GPS")
		press(b,KEY_V)
		b.has_phone=true
	trip.choose_destination()
	return game

func until(condition:Callable,label:String) -> bool:
	var end:=Time.get_ticks_msec()+6500
	while not condition.call():
		if Time.get_ticks_msec()>end:
			check(false,label)
			return false
		await process_frame
	return true

func push(trip,key:String) -> void:
	trip.choice.buttons[key].pressed.emit()

func check_fit(trip) -> void:
	var panel:Rect2=trip.choice.pad.get_global_rect()
	check(Rect2(Vector2.ZERO,trip.street.hud.device.pixels).encloses(panel),"GPS panel fits "+str(trip.size))
	var occupied:Array[Rect2]=[]
	for button:Button in trip.choice.buttons.values():
		var area:=button.get_global_rect()
		check(button.is_visible_in_tree() and panel.grow(.1).encloses(area),"GPS button fits "+button.tooltip_text)
		check(not occupied.any(func(other):return area.intersects(other)),"GPS buttons do not overlap")
		occupied.append(area)

func choices(trip) -> void:
	var street:Street=trip.street
	var saved:=street.places
	street.places=[home,home.merged({"id":"friend","mine":false},true),cafe,cafe.merged({"id":"job","mine":true},true),
		cafe.merged({"id":"cars","kind":"dealer"},true),cafe.merged({"id":"pier","kind":"fishing"},true)]
	trip.choice.destinations()
	for key in ["jobs","work","home","homes","friends","dine","dealer","fishing"]:
		check(trip.choice.buttons.has(key),"GPS category "+key)
	check(trip.choice.buttons.size()==9,"Only destinations and close")
	check_fit(trip)
	var stops:=[]
	for i in 73:
		stops.append(cafe.merged({"id":"shop-%d"%i,"name":"Restaurant %d"%i,"x":230.+i},true))
	for dimensions:Vector2 in [Vector2(1280,720),Vector2(1024,768),Vector2(2560,1080)]:
		trip.size=dimensions
		for size in [10,14,30,31,70,73]:
			trip.choice.directory("Dine out",stops.slice(0,size),"guest")
			check_fit(trip)
			var seen:={}
			while true:
				for key in trip.choice.buttons:
					if key.begins_with("shop-"):seen[key]=true
				if trip.choice.buttons.next.disabled:break
				push(trip,"next")
				check_fit(trip)
			check(seen.size()==size,"Every stop is reachable in the Maps drawer")
	check_fit(trip)
	push(trip,"shop-72")
	push(trip,"back")
	check(trip.choice.buttons.has("shop-72"),"Back retains the same directory page")
	while not trip.choice.buttons.prior.disabled:push(trip,"prior")
	check(trip.choice.buttons.has("shop-0"),"Previous directory page")
	trip.size=Vector2(1600,900)
	street.places=saved
	trip.choice.destinations()

func departure(trip) -> void:
	var street:Street=trip.street
	street.disembark()
	if street.exit_motion:street.arrival.custom_step(2.)
	var slot:=Street.garage_slot(home)
	street.parking=slot
	street.park_model(slot)
	street.take_seat()
	check(street.in_garage and not street.choosing and not street.hud.map_open,"Driver starts in garage without an overlay")
	press(street,KEY_V)
	check(street.choosing and street.hud.map_open,"V opens Maps on demand")
	push(trip,"back")
	check(not street.choosing and street.driving and street.in_garage and not street.arrival,"Closing a map keeps the car parked")
	street.drive(Vector2.ZERO,.016)
	check(street.in_garage and street.position_2d==Street.point(slot),"Idle in the saved bay")
	street.drive(Vector2.UP,.016)
	check(not street.in_garage and street.arrival!=null,"Accelerating starts garage exit")
	await until(func():return not street.arrival,"pull out")
	check(not street.destination and street.free_roam and street.parking==slot and street.position_2d!=Street.point(slot),"Free drive leaves parking intact")
	street.set_destination(cafe)
	press(street,KEY_V)
	push(trip,"back")
	check(street.driving and street.destination==cafe,"Closing a reopened GPS keeps its route")

func report(trip) -> void:
	await until(func():return not trip.players.waiting,"presence ready")
	trip.players.report()
	await until(func():return not trip.players.waiting,"presence returned")

func post(game:TestGame,path:String,body:Dictionary) -> Dictionary:
	var result:=[]
	game.api.post_json(path,body,func(ok:bool,data:Dictionary,_code:int):
		check(ok,"HTTP "+path)
		result.append(data))
	if not await until(func():return not result.is_empty(),"HTTP response"):return {}
	return result[0]

func direct_ride(host:TestGame,visitor:TestGame) -> void:
	var a=host.trip
	var b=visitor.trip
	var car:Street=a.street
	var foot:Street=b.street
	var personal:Dictionary=foot.parking.duplicate()
	car.position_2d=Vector2(170.,162.8)
	car.car.position=Vector3(170.,0.,162.8)
	foot.position_2d=Vector2(170.,165.3)
	await report(a)
	await report(b)
	if not await until(func():return b.players.others and b.players.others.values()[0].has("model"),"shared car model"):return
	var driver_id:String=b.players.others.keys()[0]
	var paint_seed:=int(car.exterior_model.get_meta("paint_seed",0))
	check(paint_seed>0 and b.players.others[driver_id].model.get_meta("paint_seed",0)==paint_seed,"pedestrian sees the driver's paint")
	check(b.players.others[driver_id].model.get_meta("damage",0)==11,"pedestrian sees damaged body")
	check(b.players.others[driver_id].model.get_meta("plate_id","")==driver_id.trim_prefix("character_").replace("-","").left(12).to_upper(),"pedestrian sees the driver's public plate ID")
	# The previous shared trip ended six metres away. Wait for the visible
	# model to settle at this curb before aiming at the driver's actual car.
	if not await until(func():return b.players.others.has(driver_id) and b.players.others[driver_id].point.distance_to(car.position_2d)<.08,"parked car settles"):return
	foot.update_camera()
	foot.lens.look_at(b.players.others[driver_id].node.global_position+Vector3.UP*.84)
	check(b.ride.ask_at_reticle(),"click occupied vehicle")
	if not await until(func():return a.ride.invitation!="","driver receives request"):return
	a.ride.answer(false)
	if not await until(func():return not a.ride.invitation and not b.ride.invitation,"decline"):return
	check(not foot.driving and not a.ride.peer,"declining leaves the seat free")
	await report(a)
	await report(b)
	foot.lens.look_at(b.players.others[driver_id].node.global_position+Vector3.UP*.84)
	check(b.ride.ask_at_reticle(),"ask again")
	if not await until(func():return a.ride.invitation!="","second driver request"):return
	a.ride.answer(true)
	if not await until(func():return b.ride.rider and a.ride.peer,"accept"):return
	check(foot.exterior_model.get_meta("paint_seed",0)==paint_seed,"passenger keeps the same body color")
	check(foot.exterior_model.get_meta("damage",0)==11,"passenger boards damaged vehicle")
	check(b.ride.driver_id==driver_id and b.players.others.is_empty(),"no duplicate driver mesh")
	foot.has_phone=true
	visitor.bootstrap.character.phone=true
	car.speed=10.
	car.position_2d=Vector2(160.,-.95)
	car.car.position=Vector3(160.,0.,-.95)
	if not await until(func():return b.ride.packet.speed==10.,"moving seat"):return
	press(foot,KEY_P)
	check(visitor.directory_channel=="phone" and foot.frozen,"passenger phone")
	var orbit:=foot.orbit
	visitor.phone_input.call(Vector2(35.,6.),Vector2.UP,.1)
	check(foot.orbit<orbit and foot.driving and b.ride.rider,"phone can turn without stepping out")
	foot._process(.25)
	check(foot.position_2d.y<0.,"phone follows the moving car")
	visitor.directory_resume.call()
	press(foot,KEY_M)
	check(foot.hud.map_open,"moving passenger map")
	for edge:Vector2 in [Vector2(-1.2,670.),Vector2(3001.2,670.),Vector2(1580.,2241.2),Vector2(168.,-1.2)]:
		car.position_2d=edge
		car.car.position=Vector3(edge.x,0.,edge.y)
		await until(func():return foot.point(b.ride.packet).distance_to(edge)<.01,"perimeter pose")
		foot._process(.25)
		foot.stream()
		var chunk:=Vector2i((edge.clamp(Vector2.ZERO,foot.extent-Vector2.ONE*.01)/foot.CHUNK).floor())
		await until(func():return foot.map_blocks.has(chunk*4),"perimeter chunks")
		check(b.ride.rider and foot.hud.map_open and not foot.hud.toast.contains("Reconnecting"),"area changes keep the seat")
	press(foot,KEY_M)
	var bay:=Street.garage_slot(home)
	car.speed=0.
	car.park_model(bay)
	car.position_2d=Street.point(bay)
	car.yaw=bay.yaw
	press(car,KEY_N)
	await until(func():return not b.ride.rider,"end at garage")
	for i in 90:
		foot._process(.016)
		if not foot.pending_exit:break
		await process_frame
	check(not foot.pending_exit and foot.walkable(foot.position_2d),"unobstructed garage exit")
	check(foot.parking==personal,"ride never overwrites the passenger’s parking")
	press(foot,KEY_P)
	var start:=foot.position_2d
	var yaw:=foot.yaw
	for direction:Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		visitor.phone_input.call(Vector2(24.,8.),direction,.08)
		if start.distance_to(foot.position_2d)>.08:break
	check(start!=foot.position_2d and foot.walkable(foot.position_2d) and foot.yaw!=yaw,"on foot camera walk")
	visitor.directory_resume.call()

func district(host:TestGame,visitor:TestGame) -> void:
	var a=host.trip
	var b=visitor.trip
	a.players.set_process(false)
	b.players.set_process(false)
	var car:Street=a.street
	var walker:Street=b.street
	car.position_2d=Vector2(170.,162.8)
	await report(a)
	for x in [-1,0,1]:
		for y in [-1,0,1]:
			walker.position_2d=car.position_2d+Vector2(x,y)*40.
			await report(b)
			check(b.players.others.size()==1,"current and adjacent block")
	walker.position_2d=car.position_2d+Vector2(80.,0.)
	await report(b)
	check(not b.players.others,"outside streamed neighbours")
	walker.position_2d=car.position_2d+Vector2(2.,0.)
	await report(b)
	var id:String=b.players.others.keys()[0]
	var visit:=await post(host,"/v1/housing/visits",{"action":"enter","ownerId":id})
	await report(a)
	await report(b)
	check(not b.players.others,"home visitor removed from street")
	await post(host,"/v1/housing/visits",{"action":"leave","ownerId":id,"visitId":visit.visitId})
	await report(a)
	await report(b)
	check(b.players.others.has(id),"front door return restores visibility")

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	if OS.get_environment("RIDE_A").is_empty():
		push_error("Run this test using check-shared-ride.mjs")
		quit(1)
		return
	var host:=client(true)
	var music:=preload("res://scripts/sound.gd").new()
	host.add_child(music)
	var a=host.trip
	var driver:Street=a.street
	await until(func():return not a.places_pending,"GPS ready")
	choices(a)
	var visitor:=client(false)
	var b=visitor.trip
	var rider:Street=b.street
	var parked:=rider.parking.duplicate()
	b.close_choices()
	check(rider.driving and rider.bicycle and not rider.destination,"Closing keeps a cyclist riding")
	rider.disembark()
	await report(a)
	await report(b)
	if not await until(func():return b.players.others and b.players.others.values()[0].has("model"),"driver visible"):quit(1);return
	var other:Dictionary=b.players.others.values()[0]
	rider.lens.look_at(other.node.global_position+Vector3.UP*.84)
	check(not b.ride.ask_at_reticle(),"distant car out of reach")
	rider.position_2d=driver.position_2d+Vector2(0,2.5)
	rider.update_camera()
	rider.lens.look_at(other.node.global_position+Vector3.UP*.84)
	rider.hud.timer=0.
	rider.hud.refresh(1.)
	check(rider.hud.action.text.contains("Ask for a ride"),"pedestrian boarding prompt")
	press(rider,KEY_E)
	if not await until(func():return a.ride.invitation!="","direct crew request"):quit(1);return
	check(not rider.driving and b.ride.waiting_for_driver and driver.choosing,"No boarding before consent")
	await shot("invitation")
	var accept:=InputEventKey.new()
	accept.keycode=KEY_Y
	accept.pressed=true
	a.ride._input(accept)
	if not await until(func():return b.ride.rider and a.ride.peer!="","peer sync"):
		quit(1)
		return
	check(a.ride.peer=="Jules" and b.ride.peer=="Rory","both names")
	driver.garage_request.emit({"action":"impact","sku":driver.vehicle_id,"mph":40})
	if not await until(func():return driver.exterior_model.get_meta("damage",0)==11,"impact dents driver car"):quit(1);return
	await report(b)
	if not await until(func():return rider.exterior_model.get_meta("damage",0)==11,"same dent visible to passenger"):quit(1);return
	check(rider.car!=driver.car and rider.vehicle_sku==driver.vehicle_sku,"matching local vehicle models")
	check(rider.cockpit.passenger!=null and driver.cockpit.passenger!=null,"second body")
	check(rider.cockpit.from_right and not driver.cockpit.from_right,"right-hand view")
	check(driver.choosing and not a.choice.buttons.has("ride"),"Accepting retains GPS without a ride menu")
	push(a,"back")
	check(driver.driving and not driver.destination and not driver.automatic,"Closing starts free drive with passenger")
	var stopped:=driver.position_2d
	a.read_directory("phone")
	host.phone_input.call(Vector2(10.,8.),Vector2.UP,.1)
	check(driver.position_2d==stopped and driver.speed==0.,"camera input never drives a parked car")
	host.directory_resume.call()
	for view in [rider,driver]:
		if view.blend:view.blend.kill()
		view.veil.hide()
		view.hud.timer=0.
	look(rider,1.45,-.12)
	await shot("passenger-left")
	look(rider,.15,-1.04)
	await shot("passenger-lap")
	var cab=rider.cockpit.cabin_view
	for key in ["cooler","fan","radio","station","next"]:
		var pt:Vector2=cab.media.controls[key].get_center()
		point_at(rider,cab.media.to_global(Vector3(pt.x,pt.y,.008)),key)
		click(rider)
	rider.update_camera(.2)
	await shot("passenger-radio")
	check(cab.media.station==1 and cab.media.song.playing,"radio on")
	check(cab.media.fan==2 and cab.media.heat==1 and cab.media.air.playing,"cooler fan")
	var door:Node3D=cab.doors[1]
	point_at(rider,door.to_global(Vector3(-.05,.7,.29)),"glass1")
	click(rider)
	rider.update_camera(1.)
	check(cab.windows[1].position.y<.64,"local glass")
	if not await until(func():return driver.cockpit.cabin_view.lowered[1],"shared window"):
		quit(1)
		return
	var controls=driver.cockpit.cabin_view
	check(controls.media.station==1 and controls.media.fan==2 and controls.media.cue==cab.media.cue,"radio, fan and seek synced")
	var key_point:Vector2=cab.media.controls.station.get_center()
	point_at(rider,cab.media.to_global(Vector3(key_point.x,key_point.y,.008)),"station")
	for band in [2,3,4,5,6,8,9,10,11,7,1]:
		click(rider)
		check(cab.media.station==band and cab.media.song.playing,"station "+str(band))
		if band==11:
			await until(func():return controls.media.station==11,"shared folk station")
			await shot("passenger-folk")
		if band==4:await shot("passenger-synth")
	await until(func():return controls.media.station==1,"station wrapped")
	b.hide()
	look(driver,-1.49,-.22)
	await shot("driver-right")
	for key in controls.media.controls:
		var pt:Vector2=controls.media.controls[key].get_center()
		point_at(driver,controls.media.to_global(Vector3(pt.x,pt.y,.008)),key)
	look(driver,-.84,-.75)
	await shot("driver-radio")
	b.show()
	press(rider,KEY_F)
	press(rider,KEY_SPACE)
	press(rider,KEY_M)
	check(not rider.automatic and rider.hud.map_open and rider.driving and not rider.hud.route_allowed(),"read-only passenger map")
	press(rider,KEY_M)
	driver.energy.consume(driver.energy.range_meters*.25)
	driver.speed=9.
	driver.car.position.x+=6.
	driver.position_2d.x+=6.
	await until(func():return b.ride.packet.speed==9.,"remote motion")
	b.ride.follow(.4)
	check(rider.speed==9. and rider.position_2d.x>175.,"interpolated passenger")
	check(not rider.energy.owned and rider.energy.percent==75 and cab.cluster.energy_label.text=="75%","Passenger sees driver's gauge")
	point_at(rider,door.to_global(Vector3(-.08,.711,.449)),"door1")
	click(rider)
	check(not rider.doors_open(),"moving door locked")
	driver.speed=0.
	await until(func():return b.ride.packet.speed==0.,"remote stop")
	b.ride.follow(.4)
	click(rider)
	await until(func():return controls.open[1],"passenger door shared")
	b.ride.follow(.5)
	check(rider.doors_open(),"stopped passenger door")
	check(not rider.exterior_model.visible and rider.cockpit.visible and cab.doors[1].rotation.y>.9,"Single passenger interior with door open")
	rider.hud.timer=0.
	look(rider,-1.34,-.33)
	await shot("passenger-door")
	Input.action_press("move_up")
	b.ride.follow(.02)
	Input.action_release("move_up")
	check(not rider.driving and not b.ride.rider and rider.parking==parked and rider.bicycle,"walk out with personal parking intact")
	check(rider.exit_motion!=null and not rider.veil.visible,"passenger steps through open door")
	if rider.exit_motion:rider.arrival.custom_step(2.)
	check(not rider.arrival and rider.parking==parked,"standing back at own controls")
	await until(func():return not a.ride.peer,"seat released")
	check(driver.cockpit.passenger==null,"passenger body released")
	await direct_ride(host,visitor)
	await district(host,visitor)
	await departure(a)
	host.free()
	visitor.free()
	for i in 12:await process_frame
	print("Shared ride checks ",errors)
	quit(1 if errors else 0)

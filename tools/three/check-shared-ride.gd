extends "check-car-cabin.gd"
## Launch with check-shared-ride.mjs for an isolated local server.
const Trip=preload("res://scripts/travel.gd")
class TestGame extends Node:
	var api:=preload("res://scripts/api_client.gd").new()
	var bootstrap={"character":{"homeRegionId":"us-mid-atlantic"}}
	var activity_window
	var trip:=Trip.new()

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
	data.boarded=true
	data.inCrew=true
	data.parking={"x":170. if driver else 188.,"z":162.8,"kind":"street","yaw":-PI*.5}
	b.setup(data)
	b.set_process(false)
	if b.blend:b.blend.kill()
	b.veil.hide()
	b.build_more(100)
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
	push(a,"ride")
	if not await until(func():return a.choice.buttons.has("offer"),"crew seat listing"):
		quit(1)
		return
	push(a,"offer")
	if not await until(func():return a.choice.buttons.has("close_seat"),"open front seat"):
		quit(1)
		return
	check(not a.choice.buttons.has("code"),"no code entry")
	await shot("invitation")
	var visitor:=client(false)
	var b=visitor.trip
	var rider:Street=b.street
	var parked:=rider.parking.duplicate()
	push(b,"ride")
	if not await until(func():return b.choice.buttons.has("refresh"),"curb search"):quit(1);return
	check(b.choice.buttons.size()==2,"no far-away offers")
	push(b,"back")
	b.close_choices()
	rider.position_2d=Vector2(174.,162.8)
	b.ride.at_curb()
	if not await until(func():return b.choice.buttons.has("refresh"),"nearby ride search"):quit(1);return
	var nearby=b.choice.buttons.keys().filter(func(key):return key not in ["back","refresh"])
	check(nearby.size()==1,"only available crew cars")
	if not nearby:quit(1);return
	await shot("nearby")
	push(b,nearby[0])
	if not await until(func():return b.ride.rider and a.ride.peer!="","peer sync"):
		quit(1)
		return
	check(a.ride.peer=="Jules" and b.ride.peer=="Rory","both names")
	check(rider.car!=driver.car and rider.vehicle_sku==driver.vehicle_sku,"matching local vehicle models")
	check(rider.cockpit.passenger!=null and driver.cockpit.passenger!=null,"second body")
	check(rider.cockpit.from_right and not driver.cockpit.from_right,"right-hand view")
	push(a,"drive")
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
	check(not rider.automatic and not rider.hud.map_open and rider.driving,"passenger cannot route")
	driver.speed=9.
	driver.car.position.x+=6.
	driver.position_2d.x+=6.
	await until(func():return b.ride.packet.speed==9.,"remote motion")
	b.ride.follow(.4)
	check(rider.speed==9. and rider.position_2d.x>175.,"interpolated passenger")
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
	rider.hud.timer=0.
	look(rider,-1.34,-.33)
	await shot("passenger-door")
	Input.action_press("move_up")
	b.ride.follow(.02)
	Input.action_release("move_up")
	check(not rider.driving and not b.ride.rider and rider.parking==parked and rider.bicycle,"walk out with personal parking intact")
	await until(func():return not a.ride.peer,"seat released")
	check(driver.cockpit.passenger==null,"passenger body released")
	host.free()
	visitor.free()
	for i in 12:await process_frame
	print("Shared ride checks ",errors)
	quit(1 if errors else 0)

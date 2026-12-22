extends "check-commute-street.gd"
## Exercise the actual asynchronous fleet and the occupied vehicle's mixer
## without touching an account, keyboard, listening device or server.
const Mixer=preload("res://scripts/sound.gd")
class Game extends Node:
	var activity_window:Node

func listen(b:Street,mixer:Mixer) -> void:
	b.board()
	b.sound_drive.set_process(false)
	var sound=b.sound_drive
	var peak:=0
	var ramp:=240 if not b.bicycle else 100
	for i in ramp:
		b.speed=(1.-absf(2.*i/ramp-1.))*(8. if b.bicycle else 24.)
		b.update_camera(1./60.)
		var start:=Time.get_ticks_usec()
		sound._process(1./60.)
		peak=maxi(peak,Time.get_ticks_usec()-start)
		if i==ramp/2:
			check(sound.layers[sound.MOTOR].playing,"Motor or bike chain under load")
			check(sound.layers[sound.TIRES].playing and sound.layers[sound.WIND].playing,"Tires and airflow")
			if not b.bicycle:
				var dials=b.cockpit.cabin_view.cluster
				check(absf(sound.layers[sound.MOTOR].pitch_scale-dials.engine_rpm/2400.)<.01,"Engine follows tachometer")
		if i==ramp-16:
			check(sound.layers[sound.BRAKE].playing,"Brake under deceleration")
			if b.bicycle:check(sound.layers[sound.LOAD].playing,"Freewheel ticks")
		if DisplayServer.get_name()!="headless":await process_frame
	sound.impact(.75)
	check(sound.hit.playing,"Impact sounds on contact")
	var hit_at:int=sound.impact_at
	sound.impact(.3)
	check(hit_at==sound.impact_at,"Impact debounce")
	mixer.settings.muted=true
	sound._process(.1)
	check(sound.hit.volume_db<=-79.,"Mute applies mid-impact")
	mixer.settings.muted=false
	print("Drive sound ",b.vehicle_recipe," peak us ",peak," clips ",sound.clips.keys())
	b.hide()
	check(not sound.hit.playing and not sound.running,"Hide clears audio immediately")
	b.show()
	b.driving=false
	sound._process(.06)
	check(not sound.running,"Parked car silent")

func run() -> void:
	var game:=Game.new()
	root.add_child(game)
	var mixer:=Mixer.new()
	game.add_child(mixer)
	var data:=fixture(8.)
	var b:=make(data)
	var activity:=b.activity
	activity.set_process(false)
	activity.rng.seed=128
	activity.counts=Vector2i(12,0)
	var peak:=0
	for i in 360:
		var start:=Time.get_ticks_usec()
		activity._process(.033)
		peak=maxi(peak,Time.get_ticks_usec()-start)
		await process_frame
		if activity.cars.size()==12:break
	check(activity.cars.size()==12,"Full traffic pool")
	var models:={}
	var paints:={}
	for car in activity.cars:
		check(car.paint_seed>0 and car.paint.get_shader_parameter("paint_reference").w>0.,"Painted traffic")
		paints[car.paint.get_shader_parameter("body_rgb")]=true
		models[car.code]=true
		check(car.wheels.size()==4 and car.radius>.28,"Actual wheel pivots")
		check(car.length>=3.1 and car.width>=1.5,"Real vehicle bounds")
		var old:=float(car.wheels[0].rotation.z)
		car.speed=5.
		activity.roll(car,true,true,.1)
		check(absf(car.wheels[0].rotation.z-old)>.05,"Rolling wheels")
		check(car.paint.get_shader_parameter("braking")==1.,"Braking lamps")
		activity.roll(car,false,true,.5)
		check(car.paint.get_shader_parameter("braking")==0.,"Lamps release")
		car.node.hide()
	check(paints.size()>1,"Varied traffic colors")
	check(models.size()>=5,"Varied silhouettes")
	print("Traffic checks models ",models.keys()," peak us ",peak)
	if activity.cars:
		b.hud.hide()
		var center:=Vector3(170.,.029,161.7)
		var test:Dictionary=activity.cars[0]
		test.dir=Vector2.RIGHT
		test.lane=center.z
		test.point=Vector2(150.,center.z)
		test.node.hide()
		var lane:Array[Dictionary]=[test]
		activity.signal_clock=0.
		var closest:=100.
		for i in 400:
			test.speed=activity.speed_at(test,lane,false)
			test.point+=test.dir*test.speed/60.
			activity.pass_curb(test,1./60.)
			if absf(test.point.x-b.car.position.x)<(b.car_length+test.length)*.5:
				closest=minf(closest,absf(test.point.y-b.car.position.z)-(test.width+b.car_width)*.5)
		check(closest>.05 and closest<1. and test.point.x>186.,"Traffic moves through while clearing parked car")
		print("Minimum passing clearance ",closest)
		var parked:=b.car.position
		b.car.position.z=center.z
		test.point=Vector2(170.-(test.length+b.car_length)*.5-.2,center.z)
		check(activity.speed_at(test,lane,false)==0.,"Yield to a stopped car in the travel lane")
		b.car.position=parked
		for i in 3:
			var car:Dictionary=activity.cars[i]
			car.point=Vector2(center.x+i*6.1,center.z)
			car.lane=center.z
			car.dir=Vector2.RIGHT
			activity.pass_curb(car,0.)
			car.node.position=Vector3(car.point.x,.027,car.point.y)
			car.node.rotation.y=-PI*.5
			car.node.show()
			activity.roll(car,i==0,true,.022)
			if i==0:
				check(absf(car.point.y-b.car.position.z)>(car.width+b.car_width)*.5,"Clear parked vehicle")
		b.lens.look_at_from_position(center+Vector3(-4.56,1.62,3.31),center+Vector3(1.,.74,0.))
		await shot("passing-cars")
		await listen(b,mixer)
	b.free()
	data.vehicle="bike"
	b=make(data)
	b.activity.set_process(false)
	await listen(b,mixer)
	b.free()
	await create_timer(.45).timeout
	game.free()
	await process_frame
	print("Drive audio checks ",errors)
	quit(0 if errors.is_empty() else 1)

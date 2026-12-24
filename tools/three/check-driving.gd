extends "check-commute-street.gd"
## Real input bindings and the live contact, driver and camera code.
const Bindings=preload("res://scripts/control_bindings.gd")
const DT:=1./90.

func key(code:Key,down:bool) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func straight(b:Street,mps:=16.) -> void:
	b.handling.reset()
	b.focused=true
	b.wait_for_neutral=false
	b.position_2d=Vector2(148.,161.7)
	b.speed=mps
	b.yaw=-PI*.5
	b.steering=0.
	b.car.position=Vector3(b.position_2d.x,0.,b.position_2d.y)
	b.car.rotation.y=b.yaw
	b.hud.timer=0.
	b.update_camera(DT)

func slide(b:Street) -> void:
	straight(b)
	var start:=b.position_2d
	for i in 24:b.drive(Vector2.RIGHT,DT)
	var normal:=b.position_2d
	var grip:=b.handling.slip
	straight(b)
	key(KEY_SPACE,true)
	for i in 24:
		b.drive(Vector2.RIGHT,DT)
		b.update_camera(DT)
	var slide_angle:=rad_to_deg(b.handling.slip)
	check(b.handling.handbrake and b.speed<14. and b.speed>11.,"Holding Space must brake progressively")
	check(slide_angle>10. and b.handling.slip>grip*3. and b.handling.slip<=b.handling.MAX_SLIP,"Rear tyre breakaway")
	check(start.distance_to(b.position_2d)>3. and normal.distance_to(b.position_2d)>.18,"Braking changes the actual trajectory")
	check(b.cockpit.rotation.x<-.01 and b.cockpit.rotation.z>.01,"Brake dive and outer suspension compression")
	check(absf(b.lens.rotation.z)>.003 and absf(b.lens.rotation.z)<absf(b.cockpit.rotation.z),"Driver head follows part of the roll")
	b.hud.refresh(.5)
	check(b.hud.action.text.contains("Handbrake"),"Driver feedback")
	key(KEY_SPACE,false)
	for i in 27:
		b.drive(Vector2.ZERO,DT)
		b.update_camera(DT)
	check(not b.handling.handbrake and absf(b.handling.slip)<.01,"Rear tyres regain grip")
	print("Mid-corner drift angle ",slide_angle," degrees, recovered to ",rad_to_deg(b.handling.slip))
	straight(b,4.)
	key(KEY_SPACE,true)
	for i in 90:b.drive(Vector2.UP,DT)
	check(b.speed==0. and b.handling.slip==0.,"Brake overrides throttle at rest")
	key(KEY_SPACE,false)
	for i in 20:
		b.drive(Vector2.UP,DT)
		b.update_camera(DT)
	check(b.speed>1. and b.cockpit.rotation.x>.008,"Acceleration transfers weight to rear")
	straight(b,-4.)
	key(KEY_SPACE,true)
	for i in 55:b.drive(Vector2.DOWN,DT)
	key(KEY_SPACE,false)
	check(b.speed==0. and b.position_2d.x<148.,"Brake stops reverse without rolling forward")
	var mapping:=Bindings.defaults()
	mapping[KEY_SPACE]=KEY_F2
	Bindings.apply(mapping)
	key(KEY_SPACE,true)
	b.drive(Vector2.UP,DT)
	key(KEY_SPACE,false)
	check(not b.handling.handbrake and b.speed>0.,"Former key no longer brakes")
	key(KEY_F2,true)
	b.drive(Vector2.UP,DT)
	key(KEY_F2,false)
	check(b.handling.handbrake and b.speed==0.,"Reassigned handbrake reaches the car")
	Bindings.apply(Bindings.defaults())

func alt_tab(b:Street) -> void:
	straight(b,10.)
	var park:=b.parking.duplicate()
	var before:=b.position_2d
	key(KEY_W,true)
	key(KEY_D,true)
	key(KEY_SPACE,true)
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	for i in 24:b._process(1./60.)
	check(b.speed>8. and b.speed<9.5 and b.position_2d.x>before.x+3.,"Car coasts on focus loss")
	check(b.steering==0. and not b.handling.handbrake and b.parking==park and b.driving,"No input or new parking while unfocused")
	var speed:=b.speed
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	b._process(.1)
	check(b.speed<speed and b.steering==0. and not b.handling.handbrake,"Held controls ignored on refocus")
	for code in [KEY_W,KEY_D,KEY_SPACE]:key(code,false)
	b._process(.03)
	key(KEY_W,true)
	b._process(.1)
	key(KEY_W,false)
	check(b.speed>speed,"Fresh acceleration after focus returns")
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	for i in 70:b._process(.1)
	check(is_zero_approx(b.speed) and absf(b.handling.chassis.x)<.001 and b.parking==park,"Natural stop and spring settling")
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	straight(b,9.)
	var block=b.batches[Vector2i(3,4)]
	block.solids.append(Rect2(155.,159.,1.,6.))
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	for i in 16:b._process(.1)
	check(is_zero_approx(b.speed) and b.position_2d.x>149. and b.position_2d.x<155.-b.car_length*.46,"Normal contacts still stop a coasting car")
	block.solids.pop_back()
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)

func run() -> void:
	Bindings.apply(Bindings.defaults())
	var b:=make(fixture(13.))
	b.activity.set_process(false)
	b.board()
	slide(b)
	alt_tab(b)
	straight(b,6.)
	var flat:=b.handling.wheel_heights(b)
	b.position_2d.y=163.85
	var edge:=b.handling.wheel_heights(b)
	check(flat==Vector3.ZERO and edge.y>0. and absf(edge.z)>.01,"Individual tyres detect the pavement")
	b.free()
	var cycle:=fixture(13.)
	cycle.vehicle="bike"
	b=make(cycle)
	b.board()
	straight(b,4.)
	key(KEY_SPACE,true)
	b.drive(Vector2.UP,DT)
	key(KEY_SPACE,false)
	check(b.bicycle and b.speed>4. and not b.handling.handbrake,"Bike pedals and steering independent of car brake")
	b.free()
	await process_frame
	print("Driving checks ",errors)
	quit(int(not errors.is_empty()))

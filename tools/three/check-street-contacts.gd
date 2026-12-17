extends "res://../../tools/three/check-commute-street.gd"

func run() -> void:
	var data:=fixture(12.)
	data.boarded=true
	var b:=make(data)
	var claims:=[]
	b.garage_request.connect(func(body):claims.append(body))
	var pos:=Vector2(168.,162.)
	var face:=-PI*.5
	var block=b.batches[Vector2i(4,4)]
	block.solids.append(Rect2(176.,161.,.12,2.))
	b.position_2d=pos
	b.yaw=face
	b.speed=35.75
	for i in 36:b.drive(Vector2.UP,1./90.)
	check(b.position_2d.x<176.-b.car_length*.46,"No tunneling at 80 mph")
	check(claims.size()==1 and claims[0].action=="impact" and claims[0].mph>=75,"Continuous contact damages once")
	var stopped:=b.position_2d
	for i in 20:b.drive(Vector2.DOWN,1./90.)
	check(b.position_2d.x<stopped.x,"Can reverse away")
	block.solids.pop_back()
	var body:=Node3D.new()
	b.add_child(body)
	var actor:={"node":body,"point":pos+Vector2(4.,0.),"speed":0.,"dir":Vector2.LEFT,"length":4.1,"width":2.1}
	b.activity.cars.append(actor)
	b.position_2d=pos-Vector2(1.,0.)
	check(b.contacts.contact(b,pos+Vector2(1.,0.),face)=="Vehicle","Bumper sees oncoming traffic")
	b.activity.cars.pop_back()
	b.activity.walkers.append(actor)
	check(b.contacts.contact(b,pos+Vector2(2.8,0.),face)=="Pedestrian","Pedestrians are solid")
	body.hide()
	check(b.contacts.contact(b,pos+Vector2(2.8,0.),face)=="","Culled pedestrians are skipped")
	b.contacts.last_hit=-2000
	b.bicycle=true
	b.speed=7.
	b.contacts.stop(b,"Obstacle")
	check(claims.size()==1 and b.speed==0.,"Bike cannot damage parked car")
	b.free()
	print("Street impacts ",errors)
	quit(int(not errors.is_empty()))

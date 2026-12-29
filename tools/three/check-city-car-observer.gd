extends SceneTree
## Exercise the observer's actual street interpolation without starting
## a session, rendering a car or modifying the network packet format.
const Players=preload("res://scripts/street_players.gd")

class Viewer extends Node3D:
	var district=self
	var ground=self
	var ride
	var bank:=INF
	func water_at(p:Vector2) -> bool:return p.x>bank
	func align_vehicle(node:Node3D,p:Vector2,_yaw:float,_span:Vector2) -> void:
		node.position=Vector3(p.x,0.,p.y)

var failures:=PackedStringArray()

func check(ok:bool,message:String) -> void:
	if not ok:failures.append(message)

func _initialize() -> void:
	var viewer:=Viewer.new()
	var peers:=Players.new()
	peers.street=viewer
	var driver:={"id":"A","mode":"car","vehicle":"boardwalk-surf-wagon-00","look":{},
		"x":50.,"z":40.,"yaw":-PI*.5,"speed":12.}
	peers.sync([driver])
	var car:Dictionary=peers.others.A
	for i in 60:peers.advance(car,1./120.,car.heard+i/120.)
	check(car.point.x>53.8 and car.point.x<=56. and is_equal_approx(car.point.y,40.),"eastbound motion")
	for i in 200:peers.advance(car,.01,car.heard+1.+i*.01)
	check(car.point.x<59.,"stale packet")
	driver.speed=-5.
	driver.yaw=0.
	driver.x=55.
	peers.sync([driver])
	for i in 60:peers.advance(car,.01,car.heard+i*.01)
	check(car.point.y>41.9 and car.point.y<43.1,"reverse gear")
	driver.stopped=true
	driver.speed=0.
	driver.z=42.
	peers.sync([driver])
	for i in 150:peers.advance(car,.01,car.heard+i*.01)
	check(car.point.distance_to(Vector2(55.,42.))<.01,"stopped")
	driver.stopped=false
	driver.speed=15.
	driver.yaw=-PI*.5
	viewer.bank=62.
	peers.sync([driver])
	for i in 150:peers.advance(car,.01,car.heard+i*.01)
	check(car.point.x>58. and car.point.x+car.size.z*.5<=viewer.bank+.01,"projected past bank")
	driver.vx=0.
	driver.vz=-2.
	peers.sync([driver])
	check(car.velocity==Vector2(0.,-2.),"explicit street velocity")
	peers.sync([])
	check(not peers.others,"removed vehicle")
	peers.free()
	viewer.free()
	print("Checked car prediction, reverse, stop, stale report, bank, supplied velocity and removal ",failures)
	quit(int(not failures.is_empty()))

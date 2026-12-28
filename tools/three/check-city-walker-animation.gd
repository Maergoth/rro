extends SceneTree
## Compare the same walk with a network peer through a camera reversal,
## a mirror view and the transition from sloping pavement into a venue.
const Walkers=preload("res://scripts/city_walkers.gd")
const People=Walkers.People
const Actor=People.Actor

class Rig extends Actor:
	var writes:=0
	var phase:=0.
	func pose(_action:int,t:float,_weight:=1.,_breath:=0.) -> void:
		writes+=1
		phase=t

class Ground:
	func height_at(p:Vector2) -> float:return 3.+p.x*.01

class Street extends Node:
	var camera:=Camera3D.new()
	var player:=Vector2.ZERO
	var position_2d:=Vector2.ZERO
	var aim:=0.
	var tilt:=0.
	var activity:={"window_scale":Vector3.ONE}
	var district:={"plan":{"restaurant_bounds":Rect2(6.,-4.,4.,8.)},"ground":Ground.new()}
	var furniture=self
	var exit_motion
	var mirrors:=false
	var passenger:=false
	var special:=false
	var surface_calls:=0
	func active() -> bool:return special
	func driving() -> bool:return mirrors
	func current_seat():return self if passenger else null
	func surface_at(p:Vector2,_height:float) -> float:
		surface_calls+=1
		return district.ground.height_at(p)+(.1 if district.plan.restaurant_bounds.has_point(p) else 0.)

func walker(people:People,z:float) -> Dictionary:
	var body:=Rig.new()
	var model:=Node3D.new()
	model.add_child(body)
	people.street.add_child(model)
	var g:={"point":Vector2(0.,z),"target":Vector2(3.,z),"height":3.,"target_height":3.03,
		"velocity":Vector2.ZERO,"heading":0.,"yaw":.3,"pace":0.,"mode":"foot","node":model,
		"body":body,"tick":0.,"stride":0.,"heard":Time.get_ticks_msec()*.001}
	people.others[str(z)]=g
	return g

func _initialize() -> void:
	create_timer(8.).timeout.connect(quit.bind(1))
	run.call_deferred()

func run() -> void:
	var city:=Street.new()
	root.add_child(city)
	city.add_child(city.camera)
	var local:=Walkers.Pedestrians.new()
	var peers:=People.new()
	for group in [local,peers]:
		city.add_child(group)
		group.watch_frontage(city)
	var near:=walker(local,6.)
	var reference:=walker(peers,6.)
	var far:=walker(local,50.)
	var visible:=walker(local,-50.)
	for step in 24:
		local.animate(.01)
		assert(city.surface_calls==step)
		peers.animate(.01)
		assert(near.body.writes==reference.body.writes and near.body.phase==reference.body.phase)
		assert(near.node.transform.is_equal_approx(reference.node.transform))
		assert(far.stride==near.stride and far.point.x==near.point.x and far.pace==near.pace)
	assert(near.body.writes==12 and far.body.writes==0 and visible.body.writes==2)
	# Mouse input changes aim before the camera transform is refreshed.
	city.aim=PI
	local.animate(.001)
	assert(far.body.writes==1 and is_equal_approx(far.body.phase,far.stride*TAU))
	city.aim=0.
	for mode:String in ["mirrors","passenger","special"]:
		var before:int=far.body.writes
		city.set(mode,true)
		local.animate(.09)
		assert(far.body.writes==before+1)
		city.set(mode,false)
	near.point=Vector2(7.,0.)
	near.target=near.point
	local.animate(.01)
	assert(city.surface_calls==25 and is_equal_approx(near.height,3.17))
	city.free()
	print("City pedestrian cadence, terrain, stair sampling, instant turns and mirror views passed")
	quit()

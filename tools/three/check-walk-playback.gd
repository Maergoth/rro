extends SceneTree

const Walk=preload("res://scripts/movement.gd")
const Equipment=preload("res://scripts/floor_equipment.gd")

func _initialize() -> void:
	var body:=Node3D.new()
	var actor:={"actor":body,"goal":Vector3.ZERO,"path":[],"yaw":0.}
	Walk.track_player(actor,{"x":0,"y":0,"moveSeq":0},1000,false)
	Walk.track_player(actor,{"x":2,"y":0,"moveSeq":60},2000,false)
	for frame in 124:
		Walk.advance_walk(actor,1./120.)
		assert(actor.travelled>.007)
	assert(body.position.x<1.)
	var packet:={"x":3,"y":1,"moveSeq":120,"movePath":[[30,.5,0],[90,3,0]]}
	Walk.track_player(actor,packet,3033,false)
	Walk.track_player(actor,packet,3033,false)
	assert(actor.path.size()==3)
	for frame in 120:
		Walk.advance_walk(actor,1./120.)
		assert(actor.travelled>.007)
		assert(body.position.z==0. or is_equal_approx(body.position.x,1.5))
	Walk.advance_walk(actor,.25)
	assert(actor.path.is_empty() and body.position==Vector3(1.5,0,.5))

	var motion:=Walk.new()
	var map:={"width":12,"height":8,"speed":2,"cells":[],"boxes":[]}
	map.cells.resize(96)
	map.cells.fill(0)
	motion.reconcile(map,{"x":3,"y":3})
	var cart:=Equipment.new()
	cart.models.mop=Node3D.new()
	cart.held.mop="me"
	var view:={"lens":Camera3D.new(),"eye_view":true,"actors":{"me":actor}}
	var last:=motion.position
	for frame in 240:
		if frame%2==0:motion.sample(Vector2.RIGHT)
		var point:=motion.eye_point((1+frame%2)/120.,1./120.)
		assert(absf(point.x-last.x-2./120.)<.00001)
		last=point
		view.lens.position=Vector3(point.x*.5,1.31,point.y*.5)
		view.lens.rotation.y=frame*.03
		cart.update(view,"me")
		var local:Vector3=(cart.models.mop.position-view.lens.position).rotated(Vector3.UP,-view.lens.rotation.y)
		assert(local.is_equal_approx(Vector3(-.35,-1.31,-.26)))
	motion.reconcile(map,{"x":6.92,"y":3,"moveSeq":120})
	assert(motion.eye_point(1./60.,0.).is_equal_approx(last))
	assert(motion.eye_point(1./60.,.25).distance_to(motion.position)<.001)
	cart.models.mop.free()
	view.lens.free()
	body.free()
	print("Verified continuous 120 Hz movement through two 1 Hz packets, turns, camera correction and stable bucket.")
	quit()

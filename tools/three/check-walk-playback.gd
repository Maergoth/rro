extends SceneTree

const EYE:=preload("res://scripts/world_scale.gd").EYE
const Walk=preload("res://scripts/movement.gd")
const Equipment=preload("res://scripts/floor_equipment.gd")

func _table_corner(round_top:bool) -> void:
	var motion:=Walk.new()
	var cells:=[]
	cells.resize(256)
	cells.fill(0)
	# Replay the host's eight-top descriptor through a delayed acknowledgment.
	var box:=[4.8,4.8,10.2,10.2,-1.52 if round_top else 1.52,2.5]
	var groups:=8 if round_top else 4
	for i in groups:
		var axis:=Vector2.RIGHT.rotated(i*TAU/groups)
		box.append_array([axis.x,axis.y,.371 if round_top else .881])
	var map:={"width":16,"height":16,"speed":2,"cells":cells,"boxes":[box]}
	var actor:={"x":10.5,"y":10.5,"moveSeq":0}
	motion.reconcile(map,actor)
	for frame in 72:motion.sample(-Vector2.ONE.normalized())
	var stop:=motion.position
	var distance:=stop.distance_to(Vector2(7.5,7.5))
	var limit:=2.7 if round_top else 1.52*sqrt(2.)+.4
	assert(distance>=limit-.0005 and distance<limit+2./60.)
	motion.reconcile(map,actor)
	assert(motion.position.is_equal_approx(stop))
	motion.sample(Vector2.RIGHT)
	assert(motion.position.x>stop.x)

func _bench_stop() -> void:
	var cells:=[]
	cells.resize(256)
	cells.fill(0)
	# The layout is five by two tiles, with a .46-cell stop at each rail.
	for axis in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		var box:=[3.54,3.8,6.46,9.2,.2] if axis.x else [3.8,3.54,9.2,6.46,.2]
		var center:=Vector2(5,6.5) if axis.x else Vector2(6.5,5)
		var map:={"width":16,"height":16,"speed":2,"cells":cells,"boxes":[box]}
		var start:Vector2=center+axis*2.
		var actor:={"x":start.x,"y":start.y,"moveSeq":0}
		var motion:=Walk.new()
		motion.reconcile(map,actor)
		for frame in 40:motion.sample(-axis,true)
		var stop:=motion.position
		assert(stop.distance_to(center)>=1.459 and stop.distance_to(center)<1.512)
		motion.reconcile(map,actor)
		assert(motion.position.is_equal_approx(stop))
		motion.correction=-axis*.25
		assert(motion.eye_point(.008,.008).distance_to(center)>=1.459)
		motion.sample(axis.orthogonal())
		assert(not motion.position.is_equal_approx(stop))
		# The open part of the rounded end is passable, the rail is solid.
		var corner:=Vector2(box[0],box[1])
		motion.position=corner-Vector2.ONE
		assert(motion.allowed(corner+Vector2.ONE*.04))
		assert(not motion.allowed(corner+Vector2.ONE*.1))

func _steady_motion(fps:int) -> void:
	var walk:=Walk.new()
	var cells:=[]
	cells.resize(256)
	cells.fill(0)
	var grid:={"width":16,"height":16,"speed":2.,"cells":cells,"boxes":[]}
	walk.reconcile(grid,{"x":3.,"y":3.,"moveSeq":0})
	var step:=1./fps
	var remainder:=0.
	var last:=3.
	var worst:=0.
	for frame in 3*fps:
		remainder+=step
		while remainder>=1./Walk.HZ:
			remainder-=1./Walk.HZ
			walk.sample(Vector2.RIGHT)
		var eye:=walk.eye_point(remainder,step)
		# Mouse yaw moves every frame. After the interpolation buffer fills,
		# translation must have the same cadence even at non-integer ratios.
		if frame>fps/4.:worst=maxf(worst,absf(eye.x-last-2.*step))
		last=eye.x
		if frame==fps:
			walk.reconcile(grid,{"x":4.,"y":3.,"moveSeq":30})
			var ack:=walk.position
			walk.reconcile(grid,{"x":3.,"y":3.,"moveSeq":0})
			assert(walk.position==ack)
	assert(worst<.00005)
	print("Walk vs steady yaw at ",fps," Hz. Maximum step error (mm) ",snappedf(worst*500.,.00001))

func _rejected_walk() -> void:
	var walk:=Walk.new()
	var cells:=[]
	cells.resize(256)
	cells.fill(0)
	var grid:={"width":16,"height":16,"speed":2.,"cells":cells,"boxes":[]}
	var actor:={"x":3.,"y":3.,"moveSeq":27}
	walk.reconcile(grid,actor)
	for i in Walk.MAX_PENDING:walk.sample(Vector2.RIGHT,true)
	assert(walk.fast and walk.pending.size()==Walk.MAX_PENDING)
	walk.correction=Vector2.LEFT*.15
	walk.resyncing=true
	walk.reconcile(grid,actor)
	assert(walk.pending.is_empty() and not walk.resyncing and not walk.fast)
	assert(walk.sequence==27 and walk.confirmed==27 and walk.position==Vector2(3,3))
	assert(walk.frame_offset==Vector2.ZERO and walk.correction==Vector2.ZERO)
	walk.sample(Vector2.UP)
	assert(walk.sequence==28 and walk.position.y<3.)

func _stair_playback(fps:int) -> void:
	var flights:=[{"x":4,"y":21,"level":0},{"x":26,"y":21,"level":0},{"x":26,"y":21,"level":1}]
	var body:=Node3D.new()
	for base:float in [0.,3.]:
		body.position=Vector3(13.75,base,14.25)
		var actor:={"actor":body,"goal":body.position,"path":[],"yaw":0.}
		# An observer on the street receives sparse poses without movePath.
		# Walk up through the two landing transitions, then down in one packet.
		var stamp:=0
		for z:float in [27.07,25.,22.16,21.5,28.5]:
			stamp+=1000
			var packet:={"x":27.5,"y":z,"elevation":base+clampf((28.-z)*.5,0.,3.)}
			Walk.track_player(actor,packet,stamp,false,flights)
			for frame in 3*fps:
				Walk.advance_walk(actor,1./fps)
				var height:=base+clampf(14.-body.position.z,0.,3.)
				assert(absf(body.position.y-height)<.001,"Remote walker left the ramp.")
				if not actor.path:break
			assert(not actor.path and body.position.is_equal_approx(actor.goal))
		# A crew member receives explicit intermediate waypoints. Keep
		# the server turn at mid-flight and both threshold heights.
		var packet:={"x":27.5,"y":21.5,"elevation":base+3.,"moveSeq":60,"movePath":[[30,27.5,25.,base+1.5]]}
		Walk.track_player(actor,packet,stamp+1000,false,flights)
		assert(actor.path.size()==4 and actor.path[1]==Vector3(13.75,base+1.5,12.5))
		# A diagonal crossing changes columns as well as storeys. The
		# two landing bends must retain their interpolated X positions.
		body.position=Vector3(13.35,base,14.25)
		var across:={"actor":body,"goal":body.position,"path":[],"yaw":0.}
		for last in [Vector3(14.15,base+3.,10.75),Vector3(13.35,base,14.25)]:
			stamp+=1000
			Walk.track_player(across,{"x":last.x*2.,"y":last.z*2.,"elevation":last.y},stamp,false,flights)
			assert(across.path.size()==3)
			for frame in 3*fps:
				Walk.advance_walk(across,1./fps)
				var fraction:=(14.25-body.position.z)/3.5
				assert(absf(body.position.x-lerpf(13.35,14.15,fraction))<.001,"Lost diagonal landing turn")
				assert(absf(body.position.y-base-clampf(14.-body.position.z,0.,3.))<.001,"Crossed a landing vertically")
				if not across.path:break
			assert(not across.path and body.position.is_equal_approx(last))
	# A flat room can sit above the stairs. Do not attach an actor
	# crossing it to the flight beneath the floor.
	body.position=Vector3(13.75,9.,14.25)
	var upper:={"actor":body,"goal":body.position,"path":[],"yaw":0.}
	Walk.track_player(upper,{"x":27.5,"y":21.5,"elevation":9.},1000,false,flights)
	assert(upper.path.size()==1 and upper.path[0].y==9.)
	body.free()

func _initialize() -> void:
	for fps in [30,120,240]:_stair_playback(fps)
	_rejected_walk()
	for fps in [30,60,90,120,144,165,240]:_steady_motion(fps)
	_table_corner(false)
	_table_corner(true)
	_bench_stop()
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
	cart.bays.mop={}
	cart.held.mop="me"
	var view:={"lens":Camera3D.new(),"eye_view":true,"actors":{"me":actor}}
	var last:=motion.position
	for frame in 240:
		if frame%2==0:motion.sample(Vector2.RIGHT)
		var point:=motion.eye_point((1+frame%2)/120.,1./120.)
		assert(absf(point.x-last.x-2./120.)<.00001)
		last=point
		view.lens.position=Vector3(point.x*.5,EYE,point.y*.5)
		view.lens.rotation.y=frame*.03
		cart.update(view,"me")
		var local:Vector3=(cart.models.mop.position-view.lens.position).rotated(Vector3.UP,-view.lens.rotation.y)
		assert(local.is_equal_approx(Vector3(-.35,-EYE,-.26)))
	motion.reconcile(map,{"x":6.92,"y":3,"moveSeq":120})
	assert(motion.eye_point(1./60.,0.).is_equal_approx(last))
	assert(motion.eye_point(1./60.,.25).distance_to(motion.position)<.001)
	# A fast approach at high FPS must also keep the interpolated eye
	# behind the stop, even if an in-flight correction points into the wall.
	map.cells[2*12+8]=8
	map.cells[4*12+7]=2
	motion.reconcile(map,{"x":6.5,"y":2.5,"moveSeq":120})
	for frame in 90:
		motion.sample(Vector2.RIGHT,true)
		assert(motion.eye_point(.008,.008).x<=7.601)
	assert(motion.position.x>7.54)
	motion.correction=Vector2(.25,0)
	assert(motion.eye_point(.008,.008).x<=7.601)
	motion.reconcile(map,{"x":6.5,"y":3.5,"moveSeq":210})
	for frame in 60:motion.sample(Vector2.RIGHT,true)
	assert(motion.position.x>9.)
	motion.reconcile(map,{"x":9.5,"y":4.5,"moveSeq":270})
	for frame in 60:motion.sample(Vector2.LEFT,true)
	assert(motion.position.x>=8.399)
	cart.models.mop.free()
	view.lens.free()
	body.free()
	print("Verified remote stair landings, booth and eight-top prediction, continuous 120 Hz movement, turns, camera correction and stable bucket.")
	quit()

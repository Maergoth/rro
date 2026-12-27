extends "check-commute-street.gd"
## Keep the fleet and spawn schedule identical across the cold and staged
## paths. Pass an output folder only for an explicitly requested render.
class SeededTraffic extends "res://scripts/commute_activity.gd":
	func choose_fleet(stock:Dictionary={}) -> void:
		rng.seed=193
		super.choose_fleet(stock)

func run() -> void:
	if not configure_benchmark():return
	var data:=fixture(8.)
	data.width=400
	data.depth=400
	var b:=Offline.new()
	b.activity.free()
	b.activity=SeededTraffic.new()
	root.add_child(b)
	if not await b.load_download(data):
		quit(1)
		return
	b.set_process(false)
	var traffic:=b.activity
	traffic.set_process(false)
	traffic.rng.seed=194
	traffic.signal_clock=3.
	check(traffic.walkers.is_empty() and traffic.cars.is_empty(),"Unrequested traffic at start")
	for i in 600:
		if not b.driver and not b.building_cabin and not b.pending:break
		b.prepare_driver()
		b.stream()
		await process_frame
	check(not b.driver and not b.building_cabin and not b.pending,"Opening load stalled")
	check(not b.driving and not b.cockpit.visible and b.exterior_model.visible,"Street did not restore parked view")
	# Model loading is allowed different durations but never gets a tick.
	# Fixed spawn order keeps the same actors, lane choices and speeds.
	var initial_clock:=traffic.hour
	var target:=traffic.counts
	for i in maxi(target.x,target.y):
		if i<target.x:
			while not traffic.car_ready():await process_frame
			traffic.add_one(traffic.cars,false)
		if i<target.y:
			while not traffic.wardrobe_ready():await process_frame
			traffic.add_one(traffic.walkers,true)
	check(traffic.hour==initial_clock and traffic.signal_clock==3.,"Loading advanced the clock")
	var ids:={}
	for entity in traffic.cars+traffic.walkers:
		check(not entity.node.visible,"Actor rendered before spawning")
		ids[entity.node.get_instance_id()]=true
	check(ids.size()==target.x+target.y,"Duplicate active nodes")
	for n in traffic.cars.size():check(is_same(traffic.cars[n],traffic.fleet[n]),"Car and slot diverged")
	for i in 120:traffic.advance(1./60.)
	var state:=[]
	for item in traffic.cars+traffic.walkers:state.append([item.node.visible,item.point,item.speed])
	print("Local fleet ",target," after 120 steps ",hash(state))
	b.update_camera()
	await shot("parked")
	b.board()
	# Sample after the real-time fade. A fixed number of uncapped frames
	# would capture different opacities on a warm versus a cold device.
	if b.blend:b.blend.kill()
	b.veil.hide()
	b.position_2d=Vector2(170.,161.7)
	b.yaw=-PI*.5
	b.car.position=Vector3(170.,0.,161.7)
	b.car.rotation.y=b.yaw
	# The test relocates the car in one step. Make the rate-limited map
	# sample that exact position on both renderers.
	b.cockpit.cabin_view.navigation.next_ms=0
	for i in 24:
		b.update_camera(1./60.)
		await process_frame
	check(b.driving and b.cockpit.visible and not b.exterior_model.visible,"Boarding did not restore the cabin")
	await shot("cockpit")
	b.free()
	await process_frame
	print("Street reserve checks ",errors)
	quit(0 if errors.is_empty() else 1)

extends "check-city-client.gd"
## check-city-client.mjs --approach=left|right [--wet]
## Drive the selected car on a local test account. Only the weather and
## initial bay are fixtures. Steering, braking and parking use city inputs.
var approach:=OS.get_environment("RRO_APPROACH")
var wet:=not OS.get_environment("RRO_TEST_RAIN").is_empty()
var held_keys:={}

func press(code:int,on:bool) -> void:
	if held_keys.get(code,false)==on:return
	held_keys[code]=on
	var event:=InputEventKey.new()
	event.physical_keycode=code as Key
	event.pressed=on
	Input.parse_input_event(event)

func light(city) -> void:
	var district=city.district
	var clock:={"localTime":"18:18" if wet else "15:30","weather":{"cloud":.85 if wet else .27,"rain":.78 if wet else 0.}}
	if district.clock==clock:return
	district.clock=clock
	district.daylight._sample(clock)
	district.ground.lighting.sync_sun()
	district.dining.weather.update(district.dining,clock)
	district.dining.interiors.service({"shift":{"service":clock,"lightLevel":district.dining.light_level}})

func round_turns(route:PackedVector2Array) -> PackedVector2Array:
	# The map displays square corners. The steering target needs a turning
	# circle in each aisle so that the front overhang clears the planters.
	var result:=PackedVector2Array([route[0]])
	for i in range(1,route.size()-1):
		var before:=route[i-1].direction_to(route[i])
		var after:=route[i].direction_to(route[i+1])
		var theta:=before.angle_to(after)
		var radius:=5.4 if i==1 else 4.35
		var begin:=route[i]-before*radius*tan(absf(theta)*.5)
		var center:=begin+Vector2(-before.y,before.x)*radius*signf(theta)
		for j in 9:result.append(center+(begin-center).rotated(theta*j/8.))
	result.append(route[-1])
	return result

func oncoming(traffic,axis:Vector2,crossing:Vector2) -> bool:
	# Yield to the opposite lane while there is still room to stop.
	for other:Dictionary in traffic.cars.values():
		if other.dir.dot(axis)>-.6:continue
		var delta:Vector2=crossing-other.point
		if absf(delta.cross(other.dir))>3.:continue
		var ahead:float=delta.dot(other.dir)
		if ahead>=-4. and ahead<other.pace*3.8+4.:return true
	return false

func check_ride(city) -> void:
	Engine.max_fps=60
	var car=city.car
	var site:Dictionary=city.stops.places.filter(func(p):return p.id=="fuel-0")[0]
	var island:=Vector2(site.x,site.z)
	var survey=city.district.ground.survey
	var path:PackedVector2Array=survey.service_gates[island].drive.duplicate()
	var lane:=Vector2(path[-1].x,island.y)
	var turn:=path[0]
	var axis:Vector2=survey.nearest_road(turn).direction
	if (axis.x>0.)!=(approach=="right"):axis=-axis
	var normal:=Vector2(-axis.y,axis.x)
	var start:Vector2=car.center
	var lead:=turn+axis*(start-turn).dot(axis)+normal*2.05
	path[0]=turn+normal*2.05
	path.insert(0,lead)
	var incoming:=lead.distance_to(path[1])
	path[-1]=lane
	print("Relay ",approach," wet=",wet," bay ",start," island ",island," road ",turn," route ",path)
	path=round_turns(path)
	assert(car.near_door(city.player),str([city.player,city.district.gallery,car.position]))
	city.interact()
	while city.pending:await process_frame
	assert(city.driving() and city.driver_seat,city.notice.text)
	var seat=city.driver_seat
	# Apply after the asynchronous city clock update as well as during the
	# drive. A capture mustn't contain a single frame of today's live weather.
	var condition:=light.bind(city)
	if capture_path:RenderingServer.frame_pre_draw.connect(condition)
	light(city)
	var cab=seat.cockpit.cabin_view
	var headlights:=InputEventKey.new()
	headlights.keycode=KEY_L
	headlights.pressed=true
	for i in 2:
		if cab.lights==wet and not cab.high_beams:break
		city._unhandled_key_input(headlights)
	await cabin_frame(city,"bay",18)
	await process_frame
	await process_frame
	assert(seat.lamps.visible==wet and not cab.high_beams)
	var trim:float=cab.material.get_shader_parameter("day")
	var hood:ShaderMaterial=seat.exterior_model.get_meta("hood_material")
	var paint:Color=hood.get_shader_parameter("outdoor_tint")
	var length:=0.
	for i in range(1,path.size()):length+=path[i-1].distance_to(path[i])
	var part:=0
	var prev:=start
	var travelled:=0.
	var sample:=0
	var frames:=0
	var paused:=0.
	var committed:=approach=="right"
	var names:=["approach","crossing","turn","curb","forecourt","bend","aisle","canopy"]
	var distances:=[-23.,-12.,-5.,1.,8.,16.,21.,length-incoming-3.]
	while frames<2100:
		frames+=1
		light(city)
		var at:Vector2=car.center
		var speed:float=car.speed
		travelled+=prev.distance_to(at)
		prev=at
		assert(city.driving() and car.driver and city.vehicle.damage==0,str([at,car.direction(),city.notice.text]))
		var a:=path[part]
		var b:=path[part+1]
		var along:=a.direction_to(b)
		if part+2<path.size() and (b-at).dot(along)<.5:
			part+=1
			a=b
			b=path[part+1]
			along=a.direction_to(b)
		var remaining:=lane.y-at.y
		if remaining<.75 and speed<.1:break
		var look:=clampf(1.8+speed*.35,2.55,4.)
		var target:=Geometry2D.get_closest_point_to_segment(at,a,b)
		for i in range(part+1,path.size()):
			var edge:=path[i]
			var step_length:=target.distance_to(edge)
			if step_length>look or i==path.size()-1:
				target+=target.direction_to(edge)*look
				break
			look-=step_length
			target=edge
		var delta:=target-at
		var bend:float=car.direction().cross(delta)*7.8/maxf(.1,delta.length_squared())
		var steering:float=bend-car.steering
		var limit:=5.4 if travelled<incoming-14. else 3.25
		var stop:=remaining<speed*speed/26.+.38
		var yielding:=false
		if not committed and travelled>incoming-7.:
			yielding=oncoming(city.district.traffic,axis,turn-normal*2.05)
			committed=not yielding
			stop=yielding
		press(KEY_A,steering<-.04)
		press(KEY_D,steering>.04)
		press(KEY_W,speed<limit and not stop)
		press(KEY_SPACE,stop)
		paused=paused+city.get_process_delta_time() if speed<.1 and not yielding else 0.
		assert(paused<2.,str(["Stopped ",at,city.notice.text,city.blocked(),car.steering]))
		if sample<names.size() and travelled>incoming+distances[sample]:
			print(names[sample]," ",at," direction ",car.direction()," speed ",snappedf(speed,.1))
			await cabin_frame(city,names[sample],0)
			sample+=1
		await process_frame
	for code:int in held_keys:press(code,false)
	assert(car.center.distance_to(lane)<.85 and car.direction().y>.95,str([car.center,lane,car.direction()]))
	await cabin_frame(city,"stopped")
	var covered:float=cab.material.get_shader_parameter("day")
	assert(covered==cab.mirrors.trim.get_shader_parameter("day"))
	assert((covered-trim>.05 if wet else trim-covered>.1),str([trim,covered]))
	assert(paint!=hood.get_shader_parameter("outdoor_tint"))
	print("Exposure ",trim," to ",covered," hood ",paint," to ",hood.get_shader_parameter("outdoor_tint"))
	seat.orbit=signf(island.x-lane.x)*1.36
	seat.pitch=-.12
	seat.update(.016)
	await cabin_frame(city,"pump")
	if capture_path:RenderingServer.frame_pre_draw.disconnect(condition)
	city.interact()
	while city.pending or city.exit_motion:await process_frame
	assert(not city.driving(),city.notice.text)
	print("Relay lane complete ",approach," travelled ",snappedf(travelled,.01)," m of ",snappedf(length,.01)," m route, stop error ",snappedf(car.center.distance_to(lane),.01)," m")
	await finish()

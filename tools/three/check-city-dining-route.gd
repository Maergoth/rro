extends "check-city-dining.gd"
## Drive the actual walking camera in a disposable city. The two distant
## venues are reached by a direct relocation, measured separately from
## the street walk. Readbacks and settling frames never enter the timings.
const Video=preload("res://scripts/video_settings.gd")
const Output=Vector2i(3840,2160)
var rendered:=OS.get_environment("RRO_DINING_RENDER")=="1"
var out:=OS.get_environment("RRO_DINING_OUT")
var frames:=[]
var coverage:={}
var data:Dictionary
var packet:Dictionary
var target:Vector2
var phase:=""
var dt:=.01
var elapsed:=0.
var before_draw:=0
var after_draw:=0

func _initialize() -> void:
	root.unfocusable=true
	root.gui_disable_input=true
	if rendered:
		RenderingServer.frame_pre_draw.connect(func():before_draw=Time.get_ticks_usec())
		RenderingServer.frame_post_draw.connect(func():after_draw=Time.get_ticks_usec())
		root.position=Vector2i(-25000,-25000)
		if DisplayServer.get_name()=="headless" or not root.unfocusable or root.position.x>-10000 or RenderingServer.get_current_rendering_driver_name()!="vulkan":
			quit(1)
			return
	elif DisplayServer.get_name()!="headless":
		quit(1)
		return
	create_timer(150.).timeout.connect(quit.bind(1))
	run.call_deferred()

func turn_to(p:Vector2) -> void:
	var back:=city.player-p
	city.aim=atan2(back.x,back.y)
	city.tilt=atan2(city.district.street_level-city.district.gallery-.29,maxf(1.,back.length()))
	city.update_camera()

func tick() -> void:
	var start:=Time.get_ticks_usec()
	Hitches.stages.clear()
	Hitches.calls.clear()
	var pipes:=Hitches._pipelines() if rendered else 0
	assert(not rendered or (root.unfocusable and root.position.x<-10000 and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED))
	var d=city.district
	var svc=city.service
	var before:int=d.dining.diners.guests.size()+d.dining.coworkers.crew.size()
	elapsed+=dt
	if packet and elapsed>=.14:
		svc.observer.activity(packet,Time.get_ticks_msec())
		elapsed=0.
	var building:Dictionary=svc.preparing.prepared_room if svc.preparing else {}
	var cursor:int=building.get("cursor",-1)
	var action:="ready"
	if building:
		var fixtures:Array=building.plan.objects
		if building.has("walls"):action="walls"
		elif cursor<fixtures.size():action=fixtures[cursor].definitionId
		elif building.phase==0:action="fitting-"+str(building.get("fitting",0))
		else:action="stage-"+str(building.phase)
	if svc.next_walk:svc.prepare_step()
	var step:=Time.get_ticks_usec()
	city.peers.animate(dt)
	city.walkers.step(dt)
	city.traffic.tick(dt)
	var traffic:=Time.get_ticks_usec()
	d.stream(city.player,false,true)
	city.stops.stream()
	turn_to(target)
	var street:=Time.get_ticks_usec()
	d.tick(city.player,dt,city.camera)
	var end:=Time.get_ticks_usec()
	var people:int=d.dining.diners.guests.size()+d.dining.coworkers.crew.size()
	assert(people<=before+1)
	var stages:=Hitches.stages.duplicate()
	await process_frame
	var us:=Time.get_ticks_usec()-start
	dt=clampf(us*.000001,.001,.05) if rendered else .025
	if phase:
		var sample:={"phase":phase,"us":us,"service_us":step-start,"traffic_us":traffic-step,
			"stream_us":street-traffic,"tick_us":end-street,"stages":stages,"actors":people,
			"traffic":city.traffic.cars.size(),"walkers":city.walkers.people.others.size()}
		if rendered:
			if svc.next_walk or cursor>=0:sample.action=action
			sample.pipelines=Hitches._pipelines()-pipes
			sample.before_draw_us=before_draw-start
			sample.draw_us=after_draw-before_draw
			sample.after_draw_us=start+us-after_draw
			sample.gpu_ms=RenderingServer.viewport_get_measured_render_time_gpu(city.view.get_viewport_rid())
			sample.cpu_ms=RenderingServer.viewport_get_measured_render_time_cpu(city.view.get_viewport_rid())
		frames.append(sample)

func settle(n:int) -> void:
	phase=""
	for i in n:await tick()

func load_cast(label:String) -> void:
	phase=label
	packet=roster(city.district.trip.restaurantId)
	city.service.observer.activity(packet,Time.get_ticks_msec())
	var i:=0
	while city.service.observer.occupants.dirty:
		await tick()
		i+=1
		assert(i<1700,"Cast stalled")
	var room=city.district.dining
	assert(room.diners.guests.size()>=32 and room.coworkers.crew.size()==1)
	for g in room.diners.guests.values():assert(g.plate.visible)
	for j in 25:await tick()
	print(label," loaded ",room.diners.guests.size()," in ",i," steps")

func photo(label:String,compare:=false) -> void:
	if not rendered:return
	await settle(10)
	await RenderingServer.frame_post_draw
	var img:=city.view.get_texture().get_image()
	assert(img.get_size()==Output and img.save_png(out.path_join(label+".png"))==OK)
	if compare:
		# Compare actual pixel coverage to the same frozen camera with
		# diners hidden. Keep walkers, plates, window frames and cars.
		var room=city.district.dining
		for g in room.diners.guests.values():g.actor.hide()
		for i in 3:await RenderingServer.frame_post_draw
		var empty:=city.view.get_texture().get_image()
		for g in room.diners.guests.values():g.actor.show()
		var region:=Rect2i(Output/2-Vector2i(400,150),Vector2i(800,300))
		var changes:=0
		for x in range(region.position.x,region.end.x):
			for y in range(region.position.y,region.end.y):
				var c:=img.get_pixel(x,y)-empty.get_pixel(x,y)
				if maxf(absf(c.r),maxf(absf(c.g),absf(c.b)))>.08:changes+=1
		print(label," changed pixels in central 800 by 300 area: ",changes)
		coverage[label]=changes
		assert(changes>0,"No diner pixels in the window")
		assert(empty.save_png(out.path_join(label+"-empty.png"))==OK)
	await settle(12)

func walk_to(goal:Vector2,label:String) -> void:
	phase=label
	var wait:=0.
	while city.player.distance_to(goal)>.01:
		var p:=city.player
		var wanted:=p.move_toward(goal,3.55*dt)
		city.player=city.district.walk(p,wanted-p)
		wait=wait+dt if city.player==p else 0.
		if wait>4.:
			print("Walking blocked at ",p," to ",goal)
			quit(1)
			return
		await tick()

func change(walk:Dictionary,reply:Dictionary,label:String,cancel:=false) -> void:
	phase=label
	var original:=city.player
	var old_target:=target
	var old=city.district.dining
	var side:=Vector2(walk.access.doorNormal[0],walk.access.doorNormal[1])
	target=city.district.point(walk.access.path[-1])-side*2.
	city.player=target+side*27.
	city.district.gallery=city.vehicle_elevation(city.player)
	var svc=city.service
	svc.sync({})
	game.reply("/v1/restaurants/%s/front-room"%walk.restaurantId,reply)
	assert(svc.next_walk)
	packet={}
	var n:=0
	while svc.next_walk:
		if cancel and n==4:
			city.player=original
			target=old_target
			city.district.gallery=city.vehicle_elevation(original)
		await tick()
		n+=1
		assert(n<1400,"Handoff stalled")
	print(label," completed in ",n," frames")
	if cancel:
		assert(city.district.dining==old and not svc.pending)
		packet=roster(city.district.trip.restaurantId)
		return
	assert(city.district.trip.restaurantId==walk.restaurantId)
	await load_cast(label+"-cast")

func run() -> void:
	if rendered:
		root.size=Output
		root.content_scale_size=Output
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		Video.read_preferences(ConfigFile.new(),root)
		Video.reset_appearance()
		Video.preset("High")
		Video.values.merge({"fps":240,"vsync":false,"rim":0,"scale":100,"dlss":0,"fsr":0,"frame_gen":false},true)
		Video.apply_quality(root)
		root.position=Vector2i(-25000,-25000)
		root.unfocusable=true
		root.gui_disable_input=true
	data=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RRO_CITY_ACCESS")))
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.add_child(city)
	city.set_process(false)
	city.set_process_unhandled_input(false)
	var gate:Array=data.trip.access.path[-1]
	data.revision=data.project.revision
	data.spawn={"x":gate[0],"z":gate[1],"y":data.trip.access.padCm*.01,"yaw":0.}
	city.setup(game,data.project.region)
	game.reply(city.PATH,data)
	assert(city.connected)
	var d=city.district
	var door:Vector2=d.service_door
	var front:Vector2=d.front
	target=door-front.orthogonal()*2.3
	var eye:=target+front*7.
	var pavement:=door+front*27.3
	var corner:=pavement-front.orthogonal()*35.
	var far:=door+(front-front.orthogonal()*1.10).normalized()*64.
	city.player=eye
	city.district.gallery=city.vehicle_elevation(eye)
	Hitches.owner_id=city.get_instance_id()
	if rendered:
		RenderingServer.viewport_set_measure_render_time(city.view.get_viewport_rid(),true)
		print(RenderingServer.get_video_adapter_name()," ",city.view.size," ",city.view.scaling_3d_scale," ",Engine.max_fps)
		assert(city.view.size==Output and is_equal_approx(city.view.scaling_3d_scale,1.) and Engine.max_fps==240)
	await settle(160 if rendered else 15)
	await load_cast("first")
	var guest=d.dining.diners.guests.values().front().actor
	var host=d.dining.coworkers.crew.values().front().actor
	await photo("door")
	await walk_to(pavement,"pavement")
	await photo("pavement",true)
	await walk_to(corner,"walk-64")
	await walk_to(far,"walk-64")
	assert(absf(city.player.distance_to(door)-64.)<.02 and city.service.observer.near_room())
	assert(is_instance_valid(guest) and guest.is_visible_in_tree() and is_instance_valid(host) and host.is_visible_in_tree())
	await photo("at-64m",true)
	await walk_to(corner,"walk-back")
	await walk_to(pavement,"walk-back")
	await walk_to(eye,"return-door")
	assert(guest==d.dining.diners.guests.values().front().actor and host==d.dining.coworkers.crew.values().front().actor)
	await change(data.second,data.other,"cancel",true)
	assert(guest==d.dining.diners.guests.values().front().actor)
	await settle(45)
	await change(data.second,data.other,"second")
	await settle(70)
	await photo("second")
	var first:Dictionary=data.project.walks.filter(func(w):return w.restaurantId==data.trip.restaurantId).front()
	await change(first,data.trip.room,"return")
	await settle(70)
	await photo("return")
	assert(city.traffic.cars.size()>0)
	var file:=FileAccess.open(out.path_join("frames.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(frames))
	file.close()
	if rendered:
		var check:=FileAccess.open(out.path_join("windows.json"),FileAccess.WRITE)
		check.store_string(JSON.stringify(coverage))
		check.close()
	Hitches.owner_id=0
	if rendered:RenderingServer.viewport_set_measure_render_time(city.view.get_viewport_rid(),false)
	city.connected=false
	game.free()
	await process_frame
	print("City dining route passed")
	quit()

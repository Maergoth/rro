extends "check-city-dining.gd"
## Drive the actual walking camera in a disposable city. Keep the direct
## relocation stress case separate from the optional continuous trip.
## Readbacks and settling frames never enter the timings.
const Video=preload("res://scripts/video_settings.gd")
const Routes=preload("res://scripts/city_walk_routes.gd")
const Output=Vector2i(3840,2160)
var rendered:=OS.get_environment("RRO_DINING_RENDER")=="1"
var walking:=OS.get_environment("RRO_DINING_WALK")=="1"
var out:=OS.get_environment("RRO_DINING_OUT")
var frames:=[]
var coverage:={}
var visibility:={}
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
	create_timer(2500. if walking else 150.).timeout.connect(quit.bind(1))
	run.call_deferred()

func turn_to(p:Vector2,sidewalk:=false) -> void:
	var back:=city.player-p
	city.aim=atan2(back.x,back.y)
	var height:float=city.district.ground.height_at(p) if sidewalk else city.district.street_level
	city.tilt=atan2(height-city.district.gallery-.29,maxf(1.,back.length()))
	city.update_camera()

func tick(goal:=Vector2.INF) -> void:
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
	var action:="stage" if svc.awaiting_stage else "ready"
	if building:
		var fixtures:Array=building.plan.objects
		if building.has("walls"):action="walls"
		elif cursor<fixtures.size():action=fixtures[cursor].definitionId
		elif building.phase==0:action="fitting-"+str(building.get("fitting",0))
		else:action="stage-"+str(building.phase)
	var first_detail:int=building.get("interior",{}).get("index",0)
	if svc.next_walk:svc.prepare_step()
	if action=="fitting-4" and building.get("interior",{}).has("index"):
		var last_detail:int=building.interior.index
		var added:=PackedStringArray()
		for index in range(first_detail,last_detail):
			added.append(building.plan.objects[index].definitionId)
		if added:action="detail-"+",".join(added)
		else:action="mount-"+str(building.interior.mounts.size())
	var step:=Time.get_ticks_usec()
	city.peers.animate(dt)
	var walkers_start:=Hitches.record(&"street_peers",step)
	city.walkers.step(dt)
	var traffic_start:=Hitches.record(&"street_walkers",walkers_start)
	city.traffic.tick(dt)
	Hitches.record(&"street_traffic",traffic_start)
	var traffic:=Time.get_ticks_usec()
	# Match the walking controller's 120 Hz axis collision checks at
	# a deterministic 50 ms cadence. Never reset feet or height here.
	if goal.is_finite():
		var count:=ceili(120.*dt)
		var movement:=(city.player.move_toward(goal,3.55*dt)-city.player)/count
		for i in count:
			if movement.x:city.player=d.walk(city.player,Vector2(movement.x,0.))
			if movement.y:city.player=d.walk(city.player,Vector2(0.,movement.y))
	var moved:=Time.get_ticks_usec()
	d.stream(city.player,false,true)
	city.stops.stream()
	turn_to(target,goal.is_finite())
	var street:=Time.get_ticks_usec()
	d.tick(city.player,dt,city.camera)
	var end:=Time.get_ticks_usec()
	var people:int=d.dining.diners.guests.size()+d.dining.coworkers.crew.size()
	assert(people<=before+1)
	# Deletions requested during stream and traffic drain after this
	# thread yields. Keep the node delta separate from actual drawing.
	var nodes:=get_node_count()
	var retiring:int=d.retired_visuals.size()
	var stages:=Hitches.stages.duplicate()
	await process_frame
	var us:=Time.get_ticks_usec()-start
	dt=.05 if walking else (clampf(us*.000001,.001,.05) if rendered else .025)
	if phase:
		var sample:={"phase":phase,"us":us,"service_us":step-start,"traffic_us":traffic-step,
			"walk_us":moved-traffic,"stream_us":street-moved,"tick_us":end-street,"stages":stages,"actors":people,
			"traffic":city.traffic.cars.size(),"walkers":city.walkers.people.others.size()}
		if goal.is_finite():
			sample.position=[city.player.x,d.gallery,city.player.y]
			sample.venue=d.trip.restaurantId
		if rendered:
			if svc.next_walk or cursor>=0:sample.action=action
			sample.node_loss=nodes-get_node_count()
			sample.nodes=nodes
			sample.retiring=retiring
			sample.pipelines=Hitches._pipelines()-pipes
			sample.before_draw_us=before_draw-start
			sample.draw_us=after_draw-before_draw
			sample.after_draw_us=start+us-after_draw
			sample.gpu_ms=RenderingServer.viewport_get_measured_render_time_gpu(city.view.get_viewport_rid())
			sample.cpu_ms=RenderingServer.viewport_get_measured_render_time_cpu(city.view.get_viewport_rid())
			sample.setup_ms=RenderingServer.get_frame_setup_time_cpu()
			sample.draws=city.view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			sample.triangles=city.view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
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

func compare_culling(label:String) -> void:
	# Freeze the controller and test the same room and people both ways.
	# Exclude warm-up, toggles and image readbacks from the route traces.
	var prior:bool=city.view.use_occlusion_culling
	var samples:=[]
	for enabled:bool in [false,true,true,false]:
		city.view.use_occlusion_culling=enabled
		for i in 12:await RenderingServer.frame_post_draw
		var draw:=0
		var gpu:=0.
		for i in 30:
			await RenderingServer.frame_post_draw
			draw+=after_draw-before_draw
			gpu+=RenderingServer.viewport_get_measured_render_time_gpu(city.view.get_viewport_rid())
		var n:=city.view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var entry:={"cull":enabled,"calls":n,"draw_us":draw/30.,"gpu_ms":gpu/30.}
		if samples.size()<2:
			var suffix:="culled" if enabled else "all"
			var save:=city.view.get_texture().get_image().save_png(out.path_join(label+"-"+suffix+".png"))
			assert(save==OK)
		samples.append(entry)
	city.view.use_occlusion_culling=prior
	visibility[label]=samples
	print(label," visibility ",samples)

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
	if OS.get_environment("RRO_COMPARE_CULLING")=="1":await compare_culling(label)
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

func sidewalk_trip(first:Dictionary) -> PackedVector2Array:
	var d:=city.district
	var start:=d.point(first.access.path[-1])
	var finish:=d.point(data.second.access.path[-1])
	var network:=Routes.new()
	network.network(d.ground,(start+finish)*.5,start.distance_to(finish)*.5+305.)
	var a:=network.gate(start)
	var b:=network.gate(finish)
	assert(a>=0 and b>=0,"Missing venue sidewalk")
	var points:=network.graph.get_point_path(a,b)
	assert(points.size()>2,"No connected pedestrian route")
	var distance:=0.
	var crossings:=0
	for i in range(1,points.size()):
		var length:=points[i-1].distance_to(points[i])
		distance+=length
		if length>Routes.REACH:crossings+=1
	assert(crossings and distance>=start.distance_to(finish))
	print("Surveyed ",points.size()," sidewalk points, ",crossings," crossings, ",distance," m between walks, ",start.distance_to(finish)," m direct")
	points.insert(0,start)
	points.append(finish)
	return points

func follow(points:PackedVector2Array,walk:Dictionary,reply:Dictionary,label:String,reverse_once:=false) -> void:
	var d:=city.district
	var svc=city.service
	var old:=d.trip.restaurantId as String
	var report:=0.
	var distance:=0.
	var wait:=0.
	var steps:=0
	var n:=0
	var direction:=1
	var aborted:=false
	var turn:=Vector2.ZERO
	var abandoned:WeakRef
	var first_host:=-1.
	var first_plate:=-1.
	var ready:=-1.
	var first_frame:=frames.size()
	phase=label
	while n<points.size():
		assert(n>=0)
		var p:=city.player
		var goal:=points[n]
		var ahead:=n
		while ahead>=0 and ahead<points.size() and p.distance_to(points[ahead])<3.:ahead+=direction
		target=points[ahead] if ahead>=0 and ahead<points.size() else d.service_door
		# Only the response is local. The game requests a venue by proximity,
		# cancels it on retreat and chooses when to publish the room.
		if game.requests:game.reply("/v1/restaurants/%s/front-room"%walk.restaurantId,reply)
		report+=dt
		if report>=city.REPORT:
			report-=city.REPORT
			svc.sync({})
		await tick(goal)
		var moved:=city.player.distance_to(p)
		assert(moved<=3.55*dt+.01)
		distance+=moved
		wait=wait+dt if moved<.001 else 0.
		if wait>10.:
			var next:=p.move_toward(goal,3.55*dt)
			print("Blocked ",label," at ",p," toward ",goal," height ",d.gallery," next ",d.floor_at(next,d.gallery)," traffic ",city.traffic.blocks_walk(next,p,d.WALK_RADIUS))
			quit(1)
			return
		if city.player.distance_to(goal)<.01:n+=direction
		if svc.preparing:
			steps+=1
			if reverse_once and not aborted and steps==4:
				abandoned=weakref(svc.preparing)
				turn=city.player
				phase="retreat"
				direction=-1
				n-=1
		if direction<0:
			assert(d.trip.restaurantId==old)
			if not svc.pending and city.player.distance_to(turn)>10.:
				assert(not svc.preparing and not svc.next_walk and not abandoned.get_ref())
				aborted=true
				direction=1
				n+=1
				phase=label
				print("Cancelled partly furnished venue on foot after ",steps," steps")
		if d.trip.restaurantId==old:continue
		assert(d.trip.restaurantId==walk.restaurantId)
		if packet.id!=svc.observer.place.id:
			packet=roster(walk.restaurantId)
			print(label," published at ",city.player.distance_to(d.service_door)," m")
		var room:=d.dining
		var gap:=city.player.distance_to(d.service_door)
		if first_host<0. and room.coworkers.crew:first_host=gap
		if first_plate<0. and room.diners.guests:
			if room.diners.guests.values().front().plate.visible:first_plate=gap
		if ready<0. and room.diners.guests and not svc.observer.occupants.dirty:
			ready=gap
			for guest in room.diners.guests.values():assert(guest.plate.visible)
		if gap<=64.:assert(ready>=64.,"Cast missing on actual 64 m approach")
	assert(aborted==reverse_once and not svc.pending and not game.requests)
	assert(d.trip.restaurantId==walk.restaurantId and ready>=64. and first_host>=ready and first_plate>=ready)
	assert(d.dining.diners.guests.size()>=32 and d.dining.coworkers.crew.size()==1)
	print(label," walked ",distance," m in ",frames.size()-first_frame," ticks, ",d.dining.diners.guests.size(),
		" diners. Metres from entrance at first host ",first_host,", first plate ",first_plate,", full room ",ready)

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
	var first:Dictionary=data.project.walks.filter(func(w):return w.restaurantId==data.trip.restaurantId).front()
	var path:=PackedVector2Array()
	if walking:
		path=sidewalk_trip(first)
		await follow(path,data.second,data.other,"outward",true)
		target=d.service_door
	else:
		await change(data.second,data.other,"cancel",true)
		assert(guest==d.dining.diners.guests.values().front().actor)
		await settle(45)
		await change(data.second,data.other,"second")
	await settle(70)
	await photo("second")
	if walking:
		path.reverse()
		await follow(path,first,data.trip.room,"homeward")
		target=d.service_door
		print("Continuous sidewalk round trip passed")
	else:
		await change(first,data.trip.room,"return")
	await settle(70)
	await photo("return")
	assert(city.traffic.cars.size()>0)
	var file:=FileAccess.open(out.path_join("frames.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(frames))
	file.close()
	if rendered:
		if visibility:
			var report:=FileAccess.open(out.path_join("visibility.json"),FileAccess.WRITE)
			report.store_string(JSON.stringify(visibility))
			report.close()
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

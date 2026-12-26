extends "check-commute-street.gd"
const Frontage=preload("res://scripts/home_frontage.gd")
const Loading=preload("res://scripts/room_loading.gd")

class Inside extends Control:
	const WALL_HEIGHT:=2.65
	var eye_view:=true
	var room:=Node3D.new()
	var canopy:=Node3D.new()
	var lens:=Camera3D.new()
	var map_size:=Vector2i(18,16)
	var yaw:=0.
	var pitch:=0.
	var street_sight=self
	var conditions:Dictionary
	func outdoor_light(service:Dictionary) -> void:conditions=service
	func can_see(_camera,_size,_height)->bool:return false
	func _ready() -> void:
		add_child(room)
		add_child(canopy)
		add_child(lens)
		lens.environment=Environment.new()

func enter_and_leave(interrupt:bool) -> void:
	var data:=fixture(12.)
	var shell:=snapshot()
	data.frontages={home.id:shell}
	data.parking=Street.garage_slot(home,true)
	var view:=Inside.new()
	root.add_child(view)
	var bridge:=Frontage.new()
	view.add_child(bridge)
	bridge.set_process(false)
	bridge.builder={"group_state":{},"draft":{"state":{"home":{"siteId":home.id},"snapshot":shell},"level":0,"limit":{"size":view.map_size}},
		"game":{"bootstrap":{"character":{"id":"character_430f2baa-029a-4d63-8b77-20b9b2198f40"}}},"stage":view,"view":view,"interactions":{},"newer":{}}
	var start:=Time.get_ticks_usec()
	var pipelines:=Loading.pipeline_count()
	await bridge.received(true,data,200)
	var b:=bridge.street
	check(b.exterior_model.get_meta("plate_id","")=="430F2BAA029A","Home window keeps the player plate on the parked car")
	check(is_same(view.conditions,b.sky_conditions),"The home receives the current street lighting on arrival")
	print("Parked preview %.2f ms, %d new pipelines"%[(Time.get_ticks_usec()-start)*.001,Loading.pipeline_count()-pipelines])
	var peak:=0.
	for frame in 180:
		if not bridge.is_processing() or (interrupt and b.cockpit.actor.rig):break
		var t:=Time.get_ticks_usec()
		await process_frame
		peak=maxf(peak,(Time.get_ticks_usec()-t)*.001)
	check(b.activity.cars.is_empty() and b.activity.walkers.is_empty(),"No traffic sim inside")
	check(b.stage.render_target_update_mode==SubViewport.UPDATE_DISABLED,"Parked preparation releases viewport")
	if not interrupt:check(not b.nearby_cabin() and not bridge.is_processing(),"Parked preparation finishes")
	var cached:Street.Block=b.batches[Street.Preparation.cell(home)]
	check(is_instance_valid(cached) and not locate(b).get_node("GroundProxy").visible,"The block stays resident without a second interior")
	var anchor:=Vector3(home.x+Street.Block.door_offset(home),Street.Block.Facade.FLOOR,home.z+Street.Block.Facade.FRONT*home.facing)
	check(b.district.basis.get_scale().is_equal_approx(Vector3.ONE),"Terrace streets are full size through the windows")
	check(Street.Block.Facade.parcel_scale(18,16,[{"x":0,"y":-5}])<1.,"Retain clearance around an existing plant beside an older home")
	check(Street.Block.Facade.parcel_scale(18,16,[{"x":0,"y":2}])==1.,"A plant in the front yard must not shrink a home")
	check((b.district.transform*anchor).distance_to(Vector3(4.75,0.,8.))<.001,"Outside door frame sits on the interior threshold")
	bridge.builder.draft.limit.size=Vector2i(24,20)
	bridge.builder.draft.level=1
	bridge.sync_view()
	check(b.car.global_basis.get_scale().is_equal_approx(Vector3.ONE),"The estate window enlarged a parked vehicle")
	check(is_equal_approx(b.district.basis.y.length(),1.) and is_zero_approx((b.district.transform*(anchor+Vector3.UP*view.WALL_HEIGHT)).y),"Second storey keeps the real-world horizon")
	bridge.builder.draft.limit.size=view.map_size
	bridge.builder.draft.level=0
	bridge.sync_view()
	if interrupt:
		bridge.builder.newer={"snapshot":shell.duplicate(true)}
		bridge.builder.newer.snapshot.levels[0].windows[2]=[]
	else:
		var old_x:float=b.parking.x
		bridge.update_exterior({"garageSide":"right","objects":[]})
		check(not is_instance_valid(cached) and b.parking.x<old_x,"Relocation must replace stale exterior and parked pose")
		check(b.position_2d.is_equal_approx(Street.door(home)) and b.parking==Street.garage_slot(home),"Driveway, garage and door stay aligned")
		cached=b.batches[Street.Preparation.cell(home)]
	var leave:=Time.get_ticks_usec()
	pipelines=Loading.pipeline_count()
	b=bridge.depart()
	root.add_child(b)
	b.set_process(false)
	b.show()
	b.focused=true
	b.update_camera()
	var exit_us:=Time.get_ticks_usec()-leave
	var actual=b.batches[Street.Preparation.cell(home)]
	check(b.car.scale.is_equal_approx(Vector3.ONE),"Street car did not recover physical scale")
	check((actual==cached)!=interrupt and actual.visible,"Reuse an unchanged block and discard a stale shell")
	check(locate(b).get_meta("apertures")== (21 if interrupt else 27),"Door uses the last saved window layout")
	var stamps:=[]
	for i in 3:
		var now:=Time.get_ticks_usec()
		await process_frame
		stamps.append((Time.get_ticks_usec()-now)*.001)
	print("Exit scripts %.2f ms, draw intervals %s, new pipelines %d"%[exit_us*.001,stamps,Loading.pipeline_count()-pipelines])
	b.position_2d=b.boarding_point()
	b.nearest()
	var passengers:=[]
	b.boarded.connect(func():passengers.append(true))
	if interrupt:
		press(b,KEY_E)
		var deadline:int=b.boarding_deadline
		press(b,KEY_E)
		check(deadline>0 and deadline==b.boarding_deadline and not b.driving,"Early entry is queued exactly once")
		press(b,KEY_ESCAPE)
		check(not b.boarding_deadline and not b.driving and not b.frozen,"Escape returns to walking")
		press(b,KEY_E)
		b._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		check(not b.boarding_deadline and not b.driving and not passengers,"Losing focus cancels boarding")
		b.focused=true
	var step:=Time.get_ticks_usec()
	press(b,KEY_E)
	var input_us:=Time.get_ticks_usec()-step
	if not interrupt:check(b.driving,"Ready vehicle boards immediately")
	var frame_us:=await finish_boarding(b)
	check(not passengers and not b.choosing,"Boarding leaves the driver in control")
	print("Board input %.3f ms, peak boarding frame work %.3f ms"%[input_us*.001,frame_us*.001])
	check(b.driving and b.in_garage and b.cockpit.hands and b.cockpit.cabin_view.cluster,"Prepared car can be boarded after walk-out")
	check(b.cockpit.actor.find_children("*","Skeleton3D",true,false).size()==1,"No double-spawned driver")
	print("Home warmup total %.1f ms, peak %.1f ms, exit + 3 frames %.1f ms, board %.2f ms, interrupted %s"%[(leave-start)*.001,peak,(step-leave)*.001,(Time.get_ticks_usec()-step)*.001,interrupt])
	b.free()
	view.free()
	await process_frame

func snapshot() -> Dictionary:
	var levels:=[]
	for n in 2:
		var stripes:=[]
		for z in 16:stripes.append([0,z,18,"walnut-plank" if n else "oak-plank"])
		levels.append({"windows":[[2,3,8,9,14,15],[3,10],[2,3,4,13,14,15] if n==0 else [9],[3,10]],
			"steps":[10,11],"controls":[252],"lining":[[0,0,18,"sage-plaster"]],
			"walls":[[5,7,0,1],[5,8,0,1,"oak-panel"]],"stripes":stripes,"pieces":[]})
	levels[0].pieces=[["floor-lamp",4.5,14.5,0,1,1],["sofa",2.5,12,0,4,2],["dresser",1,9.5,0,2,1],
		["bookcase",2.5,8.5,0,2,1],["plants",9.5,11.5,0,3,1],["table-two",14.5,13,0,2,2],
		["chair",16.5,13,90,1,1],["chair",12.5,13,270,1,1],["coffee-table",3,13.5,0,2,1],
		["nightstand",1.5,1.5,0,1,1],["bed",3.5,2,0,3,4],["wardrobe",6,1.5,0,2,1],
		["desk",12,1,0,3,2],["tv",14,6.5,0,3,1],["fridge",2,6,0,2,2],["range",9.5,1,0,3,2],
		["shower",17,1,0,2,2],["washer",17,4,90,2,2],["sink",7,4,0,2,2],["toilet",14.5,1,0,1,2],
		["armchair",9,8,90,2,2]]
	return {"width":18,"height":16,"levels":levels}

func locate(b:Street):
	var key:=Vector2i((Street.point(home)/40.).floor())
	for node in b.batches[key].get_children():
		if node.has_meta("footprint"):return node
	return null

func check_garage(position:Vector2,facing:int,width:int) -> void:
	home.x=position.x
	home.z=position.y
	home.facing=facing
	var shell:=snapshot()
	shell.width=width
	if width==24:
		shell.height=20
		for level in shell.levels:
			level.windows[2]=[2,3,4,18,19,20] if level.pieces else [2,3,4,8,9,14,15,18,19,20]
			level.stripes=[]
			for i in 20:level.stripes.append([0,i,24,"oak-plank"])
	var data:=fixture(12.)
	data.frontages={home.id:shell}
	data.parking=Street.garage_slot(home,true)
	var b:=make(data)
	await process_frame
	var rect:Rect2=locate(b).get_meta("footprint")
	var ratio:=Street.Block.Facade.parcel_scale(width,shell.height,[],home)
	var extra:=Street.Block.Facade.expansion(home)
	var door:=Vector3(home.x+Street.Block.door_offset(home),0,home.z+facing*Street.Block.Facade.FRONT)
	check(is_equal_approx(rect.size.x/(width*.5),rect.size.y/(shell.height*.5)),"Floor plan aspect ratio")
	check(rect.size.y<=8.001+extra.y,"Keep a passage behind deep floor plans")
	if width==18:check(rect.size.is_equal_approx(Vector2(9.,8.)),"Family and terrace plans need their full footprint")
	var facade=locate(b)
	check(is_equal_approx(facade.get_node("WindowInterior").basis.y.length(),1.),"Furnishings retain full height even on large plots")
	check(b.garage_position(b.parking,true)==data.parking,"Server parking address unchanged")
	var garage_side:String=home.exterior.get("garageSide","")
	var midpoint:=door.x-Street.Block.Facade.ENTRY_SHIFT*facing
	var distance:float=(b.parking.x-midpoint)*facing
	if garage_side:
		check(is_equal_approx(distance,(Street.Block.Facade.DRIVE+extra.x)*(1. if garage_side=="right" else -1.)),"Garage side from the street")
	var inward:=1. if fposmod(home.x,40.)<20. else -1.
	var center:float=home.x+inward*(3.+extra.x)
	var half:=Street.Block.Facade.GARAGE_HALF
	check(absf(b.parking.x-center)+half<7.+extra.x and absf(midpoint-center)+rect.size.x*.5<6.71+extra.x,"House and bay stay within the property")
	check(absf(b.parking.x-midpoint)-half-rect.size.x*.5>.8,"Walkable side passage between garage and house")
	check(b.car.position.distance_to(Vector3(Street.garage_slot(home).x,0,home.z-5.*facing))<.001,"Car centred in the garage")
	check(b.walkable(b.boarding_point()),"Walkable garage apron")
	check(not b.walkable(Vector2(b.parking.x+Street.Block.Facade.GARAGE_POST,b.parking.z)),"Solid garage wall")
	check(2.*(half-Street.Block.Facade.GARAGE_WALL)>=3.4,"Clear garage opening")
	b.car_length=5.27
	b.car_width=2.38
	b.activity.set_process(false)
	for actor in b.activity.cars+b.activity.walkers:actor.node.hide()
	for dx in [-.47,0.,.47]:
		for step in 31:
			var at:=Street.point(b.parking)+Vector2(dx,step*.5*facing)
			check(b.contacts.contact(b,at,b.parking.yaw,true)=="","Clear driveway for wide car "+str([position,dx,step,garage_side]))
	b.hud.hide()
	b.lens.look_at_from_position(door+Vector3(5.,2.5,11.*facing),door+Vector3(0,2.32,0))
	await shot("home-%d-%d-%d-%s"%[width,position.x,position.y,garage_side])
	var saved:=[]
	b.parked.connect(func(slot):saved.append(slot))
	b.position_2d=b.boarding_point()
	b.board(true)
	b.leave_garage()
	b.arrival.custom_step(2.)
	b.nearest()
	check(not b.garage.is_empty(),"Garage entrance recognised for return")
	if b.garage:
		b.position_2d=Street.point(b.garage)+Vector2(.18,0.)
		b.yaw=b.garage.yaw+PI
		b.car.position=Vector3(b.position_2d.x,0.,b.position_2d.y)
		b.car.rotation.y=b.yaw
		b.nearest()
		press(b,KEY_E)
		b.update_camera(.55)
		b.drive(Vector2.LEFT,.01)
		if b.exit_motion:b.arrival.custom_step(2.)
		check(saved==[data.parking] and b.can_board(),"Exiting inside the garage keeps the original saved address and apron")
	b.replace_front(home,home.id)
	# MultiMesh transform readback requires a real renderer.
	if DisplayServer.get_name()=="headless":
		b.free()
		return
	var art=locate(b)
	var entry:=floorf(width*.5)*.5+.25
	var frame:=Transform3D(Basis(Vector3.UP,PI if facing<0 else 0.).scaled(Vector3(ratio,1.,ratio)),door)
	var interior:=AABB(Vector3(-entry,.12,.04-shell.height*.5),Vector3(width*.5,4.8,shell.height*.5-.08))
	var hits:=0
	for batch in art.get_children():
		if batch is MultiMeshInstance3D:
			for i in batch.multimesh.instance_count:
				var pose:Transform3D=frame.affine_inverse()*batch.global_transform*batch.multimesh.get_instance_transform(i)
				if absf(pose.origin.x)>2. and interior.intersects(pose*batch.multimesh.mesh.get_aabb()):hits+=1
	check(hits==0,"Garage intersects room at "+str(position)+" with "+str(hits)+" parts")
	b.free()

func check_floor_strips(art:Node) -> void:
	# The headless backend discards MultiMesh buffers. Exercise the same
	# encoder there and also check the upload on a real renderer.
	var sample:=preload("res://scripts/exterior_art.gd").new()
	var facade:=Street.Block.Facade.new()
	facade.kit=sample
	facade.flooring(0,18,0,"oak-plank")
	sample.pivot=Transform3D(Basis.from_scale(Vector3(-1,1,1)),Vector3.ZERO)
	facade.flooring(4,18,1,"walnut-plank")
	var rows:Array=sample.rows.floor_strip
	check(rows[0][2]==Color(4.5,.25,9.,1.) and rows[1][2]==Color(5.5,.75,-7.,2.),"Cut and mirrored boards retain their saved coordinates and pitches")
	sample.free()
	var courses:={}
	var strips:=0
	for node in art.find_children("*","MultiMeshInstance3D",true,false):
		if node.multimesh.use_custom_data:
			strips+=node.multimesh.instance_count
			if DisplayServer.get_name()=="headless":continue
			for i in node.multimesh.instance_count:
				var stripe:Color=node.multimesh.get_instance_custom_data(i)
				courses[roundi(stripe.a)]=true
				check(absf(stripe.b)>.49 and stripe.g>0.,"Floor strips keep local width and row origin")
	check(strips>0,"Saved home includes batched flooring")
	if DisplayServer.get_name()!="headless":
		check(courses.has(1) and courses.has(2),"Oak and walnut window views retain their distinct board pitches")

func run() -> void:
	if not configure_benchmark():return
	home.residential=true
	await enter_and_leave(false)
	await enter_and_leave(true)
	var shell:Dictionary=JSON.parse_string(JSON.stringify(snapshot()))
	var data:=fixture(13.)
	data.frontages={home.id:shell}
	data.vehicle=""
	var b:=make(data)
	await process_frame
	b.hud.hide()
	var art=locate(b)
	check(art!=null and art.get_meta("apertures")==27,"All windows on both floors")
	check(art.has_node("Glazing"),"Transparent resident glazing")
	check_floor_strips(art)
	var contents:=art.get_node("WindowInterior") as Street.Block.Facade.Contents
	for frame in 240:
		if not contents.pending:break
		await process_frame
	check(contents.near and not contents.pending and contents.loaded.has("$spiral") and contents.loaded.has("$landing"),"Spiral and upper guard stream with the visible furniture")
	if contents.loaded.has("$spiral"):
		check(contents.poses["$spiral"][0].origin.is_equal_approx(Vector3(5.5,0.,6.)) and contents.poses["$landing"][0].origin.is_equal_approx(Vector3(5.5,2.65,6.)),"Aligned stair opening on both floors")
	check(b.walkable(Street.door(home)) and not b.walkable(Street.door(home)+Vector2.DOWN*2.),"Walkable door and solid home")
	check(b.walkable(Vector2(Street.garage_slot(home).x,170)),"Garage still open to owner")
	b.lens.look_at_from_position(Vector3(166,2.1,157),Vector3(172,2.25,168))
	await shot("street-facade")
	# Previous relocation checks can reverse the bay. Frame the actual
	# model-space panes, spiral and threshold on either side of the road.
	var frame:=contents.global_transform
	var eye:=Street.Walking.EYE-Street.Block.Facade.FLOOR
	b.lens.look_at_from_position(frame*Vector3(6.94,eye,8.61),frame*Vector3(5.5,1.44,6.))
	await shot("street-pane")
	b.lens.look_at_from_position(frame*Vector3(4.58,eye,9.55),frame*Vector3(5.13,1.24,6.15))
	await shot("street-threshold")
	b.lens.look_at_from_position(frame*Vector3(4.75,eye,.26+8.),frame*Vector3(5.48,1.34,6.1))
	await shot("street-entrance")
	var rect:Rect2=art.get_meta("footprint")
	print("Snapshot area ",rect,"  meshes ",art.get_child_count())
	b.replace_front(home,home.id)
	check(locate(b)==art and not art.get_node("Shell").visible,"Room uses the same lot with exterior proxy hidden")
	shell.levels[0].windows[2]=[]
	b.replace_front(home,"",shell)
	check(locate(b).get_meta("apertures")==21,"Last save applied on walk-out")
	b.lens.look_at_from_position(Vector3(166,2.1,157),Vector3(172,2.25,168))
	await shot("street-saved")
	var timings:=[]
	for i in 24:
		var then:=Time.get_ticks_usec()
		b.replace_front(home,"",shell)
		timings.append(Time.get_ticks_usec()-then)
	timings.sort()
	print("Whole street block with saved layout, median %.3f ms p95 %.3f ms"%[timings[12]*.001,timings[22]*.001])
	var tower:=shell.duplicate(true)
	for i in 18:
		tower.levels.append(tower.levels[1].duplicate(true))
	# Open-sided slabs still need their stairs and floor finish.
	tower.levels[7].windows=[[],[],[],[]]
	tower.levels[7].gaps=[[0,0,18],[1,0,16],[2,0,18],[3,0,16]]
	var build_start:=Time.get_ticks_usec()
	b.replace_front(home,"",tower)
	print("20-floor street silhouette and window shell %.2f ms"%[(Time.get_ticks_usec()-build_start)*.001])
	var stacked:=locate(b).get_node("WindowInterior") as Street.Block.Facade.Contents
	check(stacked.floors.size()==20 and stacked.poses.get("$spiral",[]).size()==19 and stacked.poses.get("$landing",[]).size()==1,"Intermediate floors must extend the spiral without duplicate guards")
	if stacked.poses.has("$landing"):
		check(stacked.poses["$landing"][0].origin.is_equal_approx(Vector3(5.5,19.*2.65,6.)),"Top landing height drifted from the playable level")
	stacked.show_ground(true)
	check(stacked.poses.get("$spiral",[]).size()==18,"A live threshold should replace only the lowest flight")
	stacked.set_near(false)
	check(stacked.poses.is_empty() and not stacked.get_child_count(),"Remote tower retained its detailed contents")
	for level in shell.levels:
		level.erase("walls")
		level.erase("stripes")
		level.erase("pieces")
	b.replace_front(home,"",shell)
	check(not locate(b).has_node("Glazing"),"Private home never instantiates exposed contents")
	b.free()
	for shape in ["single","wide","block"]:
		home.parcelShape=shape
		for side in ["","left","right"]:
			home.exterior={"garageSide":side} if side else {}
			for p in [Vector2(170,170),Vector2(190,170),Vector2(170,190),Vector2(190,190)]:
				await check_garage(p,-1 if p.y==170. else 1,18 if p.y==170. else 24)
	await process_frame
	print("Home facade checks ",errors)
	quit(0 if not errors else 1)

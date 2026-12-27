extends "check-home-doors.gd"
## The actual home camera, street tree and visitor sync share one region.
var posts:=0

func post_json(path:String,body:Dictionary,_callback:Callable) -> void:
	check(path=="/v1/housing/visits" and body.action=="sync","Unexpected network request from a window")
	posts+=1
	requested=body

func run() -> void:
	if not configure_benchmark():return
	create_timer(25.).timeout.connect(quit.bind(1))
	var data:=owned_studio()
	home.id=data.home.siteId
	var street:=make(street_data(data.snapshot,-1,"left"))
	var builder:=Builder.new()
	root.add_child(builder)
	builder.setup(self,data,false)
	builder.set_process(false)
	var session:=Builder.Session.new()
	builder.session=session
	builder.add_child(session)
	var join:={"visitId":"visit","ownerId":"host","version":data.version,"people":[],"access":"owner","canMove":true}
	session.setup(builder,join)
	session.set_process(false)
	var bridge:=Frontage.new()
	builder.add_child(bridge)
	bridge.setup(builder,street)
	var view:=builder.view
	view.motion.position=Vector2(5.,5.)
	view.yaw=PI
	view.pitch=0.
	view.eye_camera()
	bridge.sync_view()
	check(bridge.looking_out() and bridge.is_processing(),"Street visible through a real opening")
	var players:=bridge.observers
	check(is_instance_valid(players) and not players.is_processing() and not players.trip,"Read-only observer")
	var traffic:=street.activity
	var anchor:float=traffic.signal_clock
	bridge._process(.02)
	check(is_equal_approx(traffic.signal_clock,anchor),"First window tick waits")
	bridge._process(.03)
	check(is_equal_approx(traffic.signal_clock,anchor+.05),"20 Hz traffic")
	session._process(.25)
	check(posts==1 and requested.get("streetKnown")==[],"Street included on first ordinary pose")
	var look:={"accessories":[],"creator":null,"outfit":"classic","primaryColor":"#2f6f8f","secondaryColor":"#f2e7c9",
		"skinTone":"#b98b6b","hairStyle":"short","hairColor":"#3b2a20"}
	var nearby:=[{"id":"walker","name":"June","look":look,"x":170.,"z":165.5,"yaw":0.,"mode":"foot"},
		{"id":"driver","name":"Sam","look":look,"x":179.,"z":161.7,"yaw":0.,"mode":"car","vehicle":"vesper-wedge-supercar-00"},
		{"id":"rider","name":"Lee","look":look,"x":167.,"z":160.,"yaw":0.,"mode":"bike","vehicle":"bike"}]
	session.synced(true,join.merged({"streetPlayers":nearby}),200)
	check(players.others.size()==3 and street.frozen,"Passengers, drivers and walkers use the dormant street")
	session._process(.25)
	check(posts==2 and not requested.has("streetKnown"),"Limit street hints to once per second")
	session.synced(true,join,200)
	traffic.rng.seed=73
	for i in 500:
		bridge._process(.05)
		if traffic.cars and traffic.walkers and players.others.walker.has("body") and players.others.driver.has("model") and players.others.rider.has("body"):break
		await process_frame
	check(traffic.cars and traffic.walkers,"Ambient actors loaded")
	check(players.others.walker.has("body") and players.others.driver.has("model") and players.others.rider.has("body"),"Full models for all three travel modes")
	for p in players.others.values():
		check(not p.tag.visible and p.node.get_parent()==street.district,"No through-wall labels or detached models")
	var active:=0
	for actor in traffic.cars+traffic.walkers:
		check(actor.node.get_parent()==street.district,"Ambient actors must follow the parcel transform")
		if not actor.node.visible:continue
		active+=1
		check(traffic._in_frontage(actor.point),"Local traffic stays within the retained area")
		var expected:Vector3=street.district.to_global(Vector3(actor.point.x,.008 if actor in traffic.walkers else .027,actor.point.y))
		check(actor.node.global_position.is_equal_approx(expected),"No floating exterior actor")
	check(active>0,"At least one visible ambient actor")
	session.next_street_ms=0
	session._process(.25)
	check(posts==3 and requested.streetKnown.size()==3,"Reuse all three cached looks")
	var old_body:Node3D=players.others.walker.body
	nearby[0].erase("look")
	nearby[0].x+=2.
	session.synced(true,join.merged({"streetPlayers":nearby.slice(0,1)}),200)
	bridge._process(.1)
	check(players.others.size()==1 and players.others.walker.body==old_body and players.others.walker.point.x>170.,"Smooth updates and departures")
	view.pitch=-PI*.48
	view.eye_camera()
	bridge.sync_view()
	check(not bridge.looking_out() and not street.district.visible,"The floor hides the outside world")
	var stopped:float=traffic.signal_clock
	bridge._process(.3)
	check(traffic.signal_clock==stopped,"No traffic advancement while occluded")
	session.next_street_ms=0
	session._process(.25)
	check(posts==4 and not requested.has("streetKnown"),"No roster request behind a wall")
	session.synced(true,join.merged({"streetPlayers":[]}),200)
	check(players.others.size()==1,"Ignore late, hidden responses")
	check(view.room.visible and view.viewport_3d.get_camera_3d()==view.lens,"The visible home and active camera must stay independent of the district")
	view.mirrors.active=true
	bridge.refresh_exterior()
	check(street.district.visible,"An active mirror may face a different opening")
	view.mirrors.active=false
	view.open_site=true
	bridge.refresh_exterior()
	check(street.district.visible,"Keep unsealed exteriors visible")
	view.open_site=false
	view.set_meta("loading_phase","shaders")
	bridge.refresh_exterior()
	check(street.district.visible,"Keep prewarm draws")
	view.remove_meta("loading_phase")
	bridge.exit_path.append(Vector3.ZERO)
	bridge.refresh_exterior()
	check(street.district.visible,"Always restore the district for an exit")
	bridge.exit_path.clear()
	bridge.refresh_exterior()
	check(not street.district.visible,"Resume culling after the last secondary view closes")
	view.pitch=0.
	view.eye_camera()
	bridge.refresh_exterior()
	check(street.district.visible,"Lens motion alone must restore the exterior before drawing")
	view.eye_view=false
	bridge.sync_view()
	check(not bridge.is_processing() and not bridge.looking_out(),"No observation in build view")
	view.eye_view=true
	view.pitch=0.
	view.eye_camera()
	bridge.sync_view()
	check(bridge.looking_out(),"Looking outside restores activity")
	players.others.walker.heard-=10.
	bridge._process(.1)
	check(players.others.is_empty(),"Stale observers removed on wake")
	players.sync(nearby.slice(1))
	var observer_model:Node3D=players.others.driver.node
	var outside:=bridge.depart()
	check(session.frontage==null and players.departed and not players.others and not observer_model.visible,"Clear observers before street handoff")
	check(posts==4 and not traffic.window_mode and outside.district.visible,"No second street request and normal cadence restored")
	session.visit_id=""
	root.add_child(outside)
	outside.free()
	builder.free()
	await process_frame
	print("Window street checks ",errors)
	quit(0 if errors.is_empty() else 1)

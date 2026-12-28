extends SceneTree
## Run Godot with --headless --path apps/client-godot --script ../../tools/three/check-commute-street.gd
## A graphical run can supply a screenshot directory after --.
const Street=preload("res://scripts/commute_street.gd")
var errors:Array=[]
var output:=""
var home:={"id":"home","kind":"home","name":"My home","accessible":true,"style":0,"mine":true,"stories":1,"lit":true,"x":170,"z":170,"facing":-1}
var cafe:={"id":"cafe","kind":"restaurant","name":"Harbor Lantern","accessible":true,"style":2,"mine":false,"stories":1,"lit":true,"x":230,"z":190,"facing":1}
var events:=[]
class Offline extends Street:
	func capture() -> void:pass
	func release() -> void:pass
# Street presence answers immediately from a canned reply.
class FakeApi:
	var sent:Array=[]
	var reply:Dictionary={"players":[]}
	func request_json(_path:String,_method:int,payload:Dictionary,callback:Callable,_quiet:=false) -> void:
		sent.append(payload)
		if callback.is_valid():callback.call(true,reply.duplicate(true),200)
class FakeGame:
	var api:=FakeApi.new()
class FakeTrip extends Node:
	var street
	var region:="us-mid-atlantic"
	var leaving:=false
	var loading:=false
	var game:=FakeGame.new()
class FakeRide:
	var rider:=true
	var peer:="Morgan"
class ObservedFront:
	var place:={"id":"restaurant"}
	var nearby:=true
	var observed:={}
	func near_room() -> bool:return nearby
	func activity(frame:Dictionary,_stamp:int) -> void:observed=frame
const StreetPlayers=preload("res://scripts/street_players.gd")

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args and not args[0].begins_with("--"):output=args[0]
	root.unfocusable=true
	run.call_deferred()

func configure_benchmark() -> bool:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	if "--settings" in OS.get_cmdline_user_args():
		root.content_scale_size=root.size
		var prefs:=ConfigFile.new()
		if prefs.load("user://display.cfg")!=OK:
			push_error("No display.cfg in the benchmark profile")
			quit(1)
			return false
		Street.Screen.Video.read_preferences(prefs,root)
		Street.Screen.Video.apply_quality(root)
		print("Street profile cap ",Engine.max_fps," · MSAA ",Street.Screen.Video.antialiasing()," · scale ",Street.Screen.Video.render_scale())
		print("Saved profile ",Street.Screen.Video.current_preset()," at ",root.size,", DLSS ",Street.Screen.Video.values.dlss)
	return true

func check(ok:bool,label:String) -> void:
	if not ok:
		errors.append(label)
		push_error(label)

func fixture(hour:float) -> Dictionary:
	var chunks:=[]
	for cx in 3:
		for cz in 3:
			var buildings:=[]
			for i in 8:
				for j in 8:
					var x:=cx*160+i*20+10
					var z:=cz*160+j*20+10
					if (x==home.x and z==home.z) or (x==cafe.x and z==cafe.z):continue
					if (i*3+j)%7==0:continue
					buildings.append({"id":"plot%d"%i,"name":"","kind":"scenery","area":"city",
						"x":x,"z":z,"facing":-1 if j%2==0 else 1,"style":(j*3+i)%10,"stories":1+(j+i)%4,"lit":hour>18. and i%3!=2})
			chunks.append({"x":cx,"z":cz,"buildings":buildings})
	return {"regionName":"Mid-Atlantic","regionId":"us-mid-atlantic","width":3000,"depth":2240,
		"hour":hour,"origin":home,"destination":{},"vehicle":"vesper-wedge-supercar-00","parking":{},
		"places":[home,cafe],"chunks":chunks}

func shot(title:String) -> void:
	if output.is_empty() or DisplayServer.get_name()=="headless":return
	for i in 8:await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(title+".png"))==OK,"Capture failed")

func press(b:Street,key:Key) -> void:
	b.focused=true # This synthetic keystroke is directed at the hidden game.
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	b._input(event)

func stop_in_space(b:Street,space:Dictionary,offset:=Vector2.ZERO,angle:=0.) -> void:
	b.position_2d=Street.point(space)+offset
	b.yaw=space.yaw+angle
	b.speed=0.
	b.in_garage=false
	b.car.position=Vector3(b.position_2d.x,0.,b.position_2d.y)
	b.car.rotation.y=b.yaw
	b.nearest()
	b.update_camera()

func exit_driver_door(b:Street) -> void:
	press(b,KEY_E)
	b.update_camera(.55)
	b.drive(Vector2.LEFT,.01)

# Offline fixtures disable processing for deterministic driving. Advance
# only until the actual manual-boarding transition has run to completion.
func finish_boarding(b:Street) -> int:
	var peak:=0
	while b.boarding_deadline:
		await process_frame
		b.focused=true
		var start:=Time.get_ticks_usec()
		b._process(.016)
		peak=maxi(peak,Time.get_ticks_usec()-start)
	return peak

func make(data:Dictionary) -> Street:
	var b:=Offline.new()
	root.add_child(b)
	b.setup(data)
	b.build_more(100)
	b.enter.connect(func(place):events.append(place.id))
	b.moved.connect(func(x,z):events.append(Vector2(x,z)))
	b.parked.connect(func(p):events.append(p.kind))
	b.set_process(false)
	b.nearest()
	b.hud.refresh(1.)
	return b

# Players within a block appear with their outfit, vehicle and name, glide
# toward each report, and disappear when they leave the area or the street.
func check_street_players() -> void:
	var b:=make(fixture(13.))
	var trip:=FakeTrip.new()
	trip.street=b
	root.add_child(trip)
	var api:FakeApi=trip.game.api
	var players=StreetPlayers.new()
	players.setup(trip)
	var at:Vector2=b.position_2d
	var look:={"accessories":[],"creator":null,"outfit":"classic","primaryColor":"#2f6f8f","secondaryColor":"#f2e7c9",
		"skinTone":"#b98b6b","hairStyle":"short","hairColor":"#3b2a20"}
	api.reply={"players":[
		{"id":"walker","name":"June","look":look,"x":at.x+4.,"z":at.y,"yaw":0.,"vx":0.,"vz":0.,"mode":"foot","vehicle":"","ageMs":0},
		{"id":"driver","name":"Remy","look":look,"x":at.x+12.,"z":at.y+6.,"yaw":PI*.5,"vx":0.,"vz":0.,"mode":"car","vehicle":b.vehicle_sku,"ageMs":0},
		{"id":"rider","name":"Sky","look":look,"x":at.x-6.,"z":at.y,"yaw":0.,"vx":0.,"vz":0.,"mode":"bike","vehicle":"bike","ageMs":0}]}
	players.report()
	var sent:Dictionary=api.sent[-1]
	check(sent.action=="presence" and sent.mode=="foot" and not sent.watch and sent.known.is_empty(),"Report on foot")
	check(players.others.size()==3,"Three nearby players appear")
	for i in 1200:
		await process_frame
		players._process(.016)
		var loaded:Dictionary=players.others
		if loaded.walker.has("body") and loaded.driver.has("wheels") and loaded.rider.has("body"):break
	var o:Dictionary=players.others
	check(o.walker.has("body"),"Walker's body loads")
	check(o.driver.has("model") and o.driver.has("wheels"),"Driver's car loads")
	check(o.rider.has("model") and o.rider.has("body"),"Cyclist and bike load")
	check(o.walker.tag.text=="June" and o.driver.tag.text=="Remy","Name tags")
	check((o.driver.node as Node3D).position.distance_to(Vector3(at.x+12.,.027,at.y+6.))<.5,"Car stands at its report")
	# Glide toward the next report instead of jumping.
	api.reply.players[0].x=at.x+9.
	players.report()
	check(api.sent[-1].known.size()==3,"Known players are listed so outfits are sent once")
	var start:Vector2=o.walker.point
	for i in 20:players._process(.016)
	var walked:Vector2=o.walker.point
	check(walked.x>start.x+.5 and walked.x<at.x+9.01,"Walker glides toward the new report")
	b.stair_height=1.4
	api.reply.players[0].y=2.8
	api.reply.players[0].vx=4.
	players.report()
	check(api.sent[-1].get("y")==1.4,"A landing reports its height in metres")
	players._process(.08)
	check(o.walker.node.position.y>.05 and o.walker.node.position.y<2.8,"A climbing walker eases onto the next floor")
	for i in 70:players._process(.016)
	check(absf(o.walker.node.position.y-2.808)<.02 and o.walker.point.x<=at.x+9.01,"Walkers settle at the landing without extrapolating past the rail")
	b.stair_height=0.
	api.reply.players[0].erase("y")
	api.reply.players[0].vx=0.
	players.report()
	for i in 70:players._process(.016)
	check(not api.sent[-1].has("y") and o.walker.node.position.y<.02,"Returning to the pavement clears the stair height")
	# Someone who leaves the area disappears.
	api.reply.players.remove_at(1)
	players.report()
	check(not players.others.has("driver") and players.others.size()==2,"A departed driver is removed")
	# A passenger watches without appearing; a car on the outer lane reports inside the district.
	b.ride=FakeRide.new()
	var window:=ObservedFront.new()
	b.dining=window
	api.reply.frontRoom={"id":window.place.id,"crew":[{"id":"server-1"}]}
	api.reply.serverTime=1010
	players.report()
	check(api.sent[-1].watch and api.sent[-1].passenger and api.sent[-1].get("frontRoom")==window.place.id,
		"A passenger watches the restaurant without appearing on the street")
	check(window.observed==api.reply.frontRoom,"Passenger did not receive the public crew")
	api.reply.erase("frontRoom")
	window.nearby=false
	players.report()
	check(not api.sent[-1].has("frontRoom"),"A passenger kept a distant floor subscribed")
	b.dining=null
	b.ride=null
	b.driving=true
	b.position_2d=Vector2(-2.,500.)
	players.report()
	sent=api.sent[-1]
	check(sent.mode=="car" and sent.x==0. and sent.vehicle==b.vehicle_sku,"A driver reports the car inside the district")
	b.driving=false
	# Leaving the street tells the server and clears every remote body.
	var nodes:Array=players.others.values().map(func(g):return g.node)
	trip.free()
	check(api.sent[-1].get("leave")==true,"Leaving the street tells the server")
	await process_frame
	check(nodes.all(func(n):return not is_instance_valid(n)),"Remote players are removed with the trip")
	b.free()

func play_route(b:Street,manual_bike:=false) -> void:
	if manual_bike:
		check(b.bicycle and not b.automatic and not b.can_auto(),"A bicycle cannot auto-drive")
		b.board()
		b.plan_route()
	if b.arrival:b.arrival.custom_step(2.)
	var invalid:=false
	for i in 1600:
		if not b.automatic and not manual_bike:break
		if b.route.advance(b,.025):
			b.finish_route()
			break
		if b.driving and not invalid and not b.legal_pose(b.position_2d,b.yaw):
			invalid=true
			print("Off street ",b.position_2d,b.yaw,b.destination)
	check(not invalid,"Auto follows the streets without entering a building")
	check(not b.automatic,"Auto reaches the curb")
	if b.arrival:b.arrival.custom_step(2.)
	if b.exit_motion:b.arrival.custom_step(2.)

func check_facades() -> void:
	for side in [-1.,1.]:
		for inward in [-1.,1.]:
			var block:=Street.Block.new()
			block.garage(5.*inward,0.,side,inward,"111111","008844",false)
			var fascia:Transform3D=block._boxes[2][0]
			var size:=fascia.basis.get_scale()
			check(is_equal_approx(absf(fascia.origin.x)-.5*size.x,3.50) and size.z>6.8,"Garage trim ends at the house corner and clears both wall planes")
			block.free()

func check_shoreline() -> void:
	var roads:=preload("res://scripts/district_roads.gd").new()
	roads.cells=Vector2i(2,1)
	roads.banks.resize(2*roads.SAMPLES*roads.SAMPLES)
	roads.banks.fill(255)
	roads.protected[Vector2i(1,0)]=true
	var field:=roads.terrain_field()
	for y in roads.SAMPLES:
		check(field.get_pixel(roads.SAMPLES-1,y).r>.99 and field.get_pixel(roads.SAMPLES,y).r<.01,"Mask developed ground before filtering, preserve adjacent water")
	check(roads.banks[roads.SAMPLES]==255,"The dry edge must not overwrite the district survey")

func check_ink_range() -> void:
	var look:=preload("res://runtime3d/look_render.gd").new()
	look.shaders()
	var program:String=look.strokes.shader.code
	check(program.contains("px*8./max(8.,edge_z)") and program.contains("float line=smoothstep(") and program.contains("float highlight=visibility*"),"Only rim light fades while perspective ink gets thinner")
	look.free()
	# Evaluate reverse-Z view depth for an edge seen against sky and
	# against a more distant building, at both clip-space conventions.
	for width in [1.,2.]:
		for far in [100.,132.,2048.]:
			var near:=.03
			var last:=5.
			for distance in [1.,8.,12.,18.,25.,32.,44.,57.,65.,70.,90.]:
				var depth:float=(far/distance-1.)/(far/near-1.)
				for bg in [0.,depth*.8]:
					var z:float=(bg-1.)*width+1.
					var gain:float=(1./near-1./far)/width
					var h:float=(z+width-1.)*gain+1./far
					var front:float=1./h/(1.+(depth-bg)*gain*width/h)
					var ink:=maxf(1.,5.*8./maxf(8.,front))
					check(absf(front-distance)<.0001 and ink<=last+.0001,"Ink follows the foreground even on a sky pixel")
					if distance<=8.:check(is_equal_approx(ink,5.),"Keep close ink")
					elif distance>=40.:check(is_equal_approx(ink,1.),"Keep one opaque pixel in the distance")
					else:check(ink>1. and ink<5.,"Narrow the silhouette with distance")
					last=ink

func run() -> void:
	check_facades()
	check_shoreline()
	check_ink_range()
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var b:=make(fixture(13.))
	await process_frame
	var traffic:=b.activity
	var before:=b.position_2d
	var hour:=traffic.hour
	var clock:=traffic.signal_clock
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	for frame in 12:
		b._process(1./60.)
		traffic._process(1./60.)
	check(not b.focused and b.position_2d==before,"Unfocused walker moved")
	check(is_equal_approx(traffic.signal_clock,clock+.2) and traffic.hour>hour,"Street clock and signals froze in the background")
	clock=traffic.signal_clock
	b.hide()
	traffic._process(.25)
	b.show()
	b.frozen=true
	traffic._process(.25)
	b.frozen=false
	check(traffic.signal_clock==clock,"A hidden or suspended street kept simulating")
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	traffic._process(.016)
	check(is_equal_approx(traffic.signal_clock,clock+.016),"Focus return caught up a suspended street")
	check(b.walkable(b.position_2d) and not b.walkable(Street.point(home)),"Walkable spawn and solid facade")
	check(b.batches.size()<=49 and b.map_blocks.size()<=144,"Bounded district")
	check(b.can_board(),"Start close enough to board")
	for p in [Vector2(0.,10.),Vector2(3000.,10.),Vector2(22.,2240.),Vector2(22.,0.)]:
		var slot:=b.street_slot(p,0.)
		check(Rect2(Vector2.ZERO,b.extent).has_point(Street.point(slot)),"Stay inside district at outer curb")
	await shot("start")
	b.has_phone=true
	var bindings=preload("res://scripts/control_bindings.gd")
	var custom:Dictionary=bindings.defaults()
	custom[KEY_M]=KEY_U
	custom[KEY_E]=KEY_J
	check(bindings.valid(custom),"Rebound map and interaction use free keys")
	bindings.apply(custom)
	press(b,KEY_M)
	check(not b.hud.map_open,"Old map shortcut still works after rebinding")
	press(b,KEY_U)
	await shot("map")
	check(b.hud.map_open,"Open map")
	b.hud.select(cafe)
	check(b.destination==cafe and not b.hud.map_open,"Select destination")
	b.hud.refresh(1.)
	check(b.hud.action.text.begins_with("J "),"Boarding prompt still shows old key")
	press(b,KEY_E)
	check(not b.boarding_deadline and not b.driving,"Old interact shortcut still boards")
	press(b,KEY_J)
	await finish_boarding(b)
	bindings.apply(bindings.defaults())
	check(b.driving,"Drive")
	b.nearest()
	b.update_camera()
	b.hud.refresh(1.)
	check(not b.exterior_model.visible and b.cockpit.visible and b.lens.position.distance_to(b.car.position)<2.,"Drive from the front seat")
	await shot("drive")
	b.pitch=-.58
	b.update_camera()
	await shot("wheel")
	b.pitch=-.14
	var start:=b.position_2d
	for i in 88:b.drive(Vector2.UP,1./90.)
	check(b.position_2d.x>start.x+1. and b.speed>3.,"Accelerate along road")
	var road_position:=b.position_2d
	var road_speed:=b.speed
	b.steering=.2
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	b._process(.15)
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(b.position_2d.x>road_position.x and b.speed>0. and b.speed<road_speed and not b.steering,"Unfocused driver must coast without throttle or steering")
	for i in 48:b.drive(Vector2.DOWN if b.speed>0. else Vector2.ZERO,1./90.)
	b.nearest()
	press(b,KEY_G)
	check(b.driving and not b.arrival,"Passing a driveway cannot park the car")
	stop_in_space(b,Street.garage_slot(home))
	exit_driver_door(b)
	check(b.exit_motion!=null,"Garage arrival has a physical exit")
	if b.exit_motion:b.arrival.custom_step(2.)
	check(not b.driving and b.parking.kind=="garage" and events.has("garage"),"Park at own garage")
	b.nearest()
	b.hud.refresh(1.)
	await shot("garage")
	press(b,KEY_E)
	check(b.driving and b.in_garage and not b.arrival,"Stay parked for the destination choice")
	b.drive(Vector2.ZERO,.1)
	check(b.in_garage and not b.arrival,"Closing the map or waiting should keep the car parked")
	b.drive(Vector2.UP,.01)
	check(not b.in_garage and b.arrival,"The accelerator starts departure")
	if b.arrival:b.arrival.custom_step(2.)
	check(b.driving and b.legal_pose(b.position_2d,b.yaw),"Leave garage")
	press(b,KEY_E)
	b.update_camera(.55)
	var stopped:=b.position_2d
	b.drive(Vector2.LEFT,.01)
	if b.exit_motion:b.arrival.custom_step(2.)
	check(b.point(b.parking)==stopped,"Driver exits without moving the car")
	check(not b.driving and b.parking.kind=="street" and events.has("street"),"Park at curb")
	b.position_2d=Street.door(cafe)
	b.nearest()
	press(b,KEY_F)
	check(not b.automatic and not b.driving and b.position_2d==Street.door(cafe),"Do not teleport back to car")
	press(b,KEY_E)
	check(events.back()=="cafe","Enter the chosen restaurant")
	b.resume_trip("Closed")
	check(not b.frozen,"Can resume after restaurant closes")
	b.position_2d=Vector2(330.,160.)
	b.stream()
	check(events.back()==b.position_2d,"Request nearby chunks on crossing")
	b.free()
	var saved:=fixture(17.)
	saved.parking={"x":202.8,"z":171.,"kind":"street","yaw":0.}
	saved.origin={"x":210,"z":170,"facing":-1,"kind":"start"}
	b=make(saved)
	check(b.can_board() and b.walkable(b.position_2d),"Resume beside saved vehicle")
	var previous:=b.parking.duplicate()
	b.board()
	b.park(b.street_slot(Vector2(250.,160.),0.))
	b.arrival.custom_step(2.)
	b.park_result(false)
	if b.exit_motion:b.arrival.custom_step(2.)
	check(b.parking==previous,"Rejected save restores last parking spot")
	b.free()
	var night:=fixture(21.)
	night.destination=cafe
	b=make(night)
	b.position_2d=Vector2(235.,201.5)
	b.yaw=.46
	b.pitch=.06
	b.nearest()
	b.update_camera()
	b.hud.refresh(1.)
	await shot("night")
	var initial_position:=b.position_2d
	var initial_parking:=b.parking.duplicate()
	press(b,KEY_SPACE)
	check(initial_position==b.position_2d and initial_parking==b.parking and not b.frozen,"No Space skip from the sidewalk")
	b.board(true)
	b.destination={"id":"car-shop","kind":"dealer","name":"Car shop","x":10,"z":10,"facing":-1}
	press(b,KEY_SPACE)
	check(b.driving and not b.frozen,"A dealer marker cannot move the driver")
	b.set_destination({})
	press(b,KEY_SPACE)
	check(b.driving and not b.frozen,"Roaming cannot skip")
	b.set_destination({"kind":"pin","name":"Pin","x":14,"z":25,"facing":1})
	var seated_at:=b.position_2d
	press(b,KEY_SPACE)
	check(b.position_2d==seated_at,"Cannot skip to a navigation pin")
	b.set_destination(cafe)
	b.hud.show_map()
	check(b.destination==cafe and b.hud.map_open,"Active trip selected")
	var count:=events.size()
	press(b,KEY_SPACE)
	check(events.size()==count and b.hud.map_open and b.driving and b.position_2d==seated_at,"Space leaves the driver and map in place")
	b.hud.close_map()
	press(b,KEY_SPACE)
	check(events.size()==count and b.driving and b.position_2d==seated_at,"Space cannot jump to a named stop")
	var held:WeakRef=weakref(b.stage)
	b.free()
	await process_frame
	check(held.get_ref()==null,"Release viewport on exit")
	var data:=fixture(17.)
	data.automatic=true
	data.destination=cafe
	b=make(data)
	check(b.automatic and b.driving,"Automatic starts at the wheel")
	var lane:=b.route.right_lane(PackedVector2Array([Vector2(8,40),Vector2(40,40),Vector2(40,80),Vector2(12,80)]))
	check(lane[0].y>40. and lane[1].x<40. and lane[2].x<40. and lane[3].y<80.,"Automatic keeps right on both axes")
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	b._process(.25)
	check(b.route.distance>.1,"Automatic keeps moving when unfocused")
	b.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	press(b,KEY_F)
	check(not b.automatic and b.driving,"Manual takeover")
	press(b,KEY_F)
	for i in 140:b.route.advance(b,.025)
	b.update_camera()
	b.hud.refresh(1.)
	await shot("auto")
	play_route(b)
	check(events.slice(-2)==["lot","cafe"] and b.parking==Street.Parking.slot(cafe,0),"Park off the street before entering destination")
	b.free()
	data.destination=home
	data.origin=cafe
	b=make(data)
	play_route(b)
	check(events.back()=="garage" and not b.driving and not b.frozen and b.free_roam and not b.destination,"Arrive on foot at own garage without entering")
	b.position_2d=Street.door(home)
	b.yaw=PI
	b.nearest()
	press(b,KEY_E)
	check(events.back()=="home","Enter only after interacting at home")
	b.free()
	var guest_home:=home.merged({"mine":false,"name":"Friend’s home","ownerId":"friend"},true)
	data.places=[guest_home,cafe]
	data.destination=guest_home
	data.vehicle="bike"
	b=make(data)
	play_route(b,true)
	check(events.back()=="street" and not b.frozen and not b.driving and b.free_roam,"Leave a friend's invitation unused after parking")
	b.free()
	data.vehicle=""
	b=make(data)
	count=events.size()
	play_route(b)
	check(events.size()==count and not b.frozen and b.position_2d.distance_to(Street.door(guest_home))<.1,"An automatic walk stops at the friend's front door")
	b.update_places([guest_home.merged({"accessible":false},true),cafe])
	press(b,KEY_E)
	check(events.size()==count,"Revoked key after arrival prevents entry")
	b.update_places([guest_home,cafe])
	press(b,KEY_E)
	check(events.back()=="home","Enter a friend's house by interaction")
	b.free()
	data.places=[home,cafe]
	data.vehicle="vesper-wedge-supercar-00"
	data.parking=Street.garage_slot(home)
	data.origin=home
	data.destination={}
	b=make(data)
	check(not b.automatic and b.destination.is_empty(),"Free driving never invents a destination")
	b.start_auto()
	press(b,KEY_SPACE)
	check(not b.automatic and not b.frozen and not b.driving,"No auto or skip without a destination")
	b.free()
	data.parking={}
	data.vehicle=""
	data.destination=cafe
	b=make(data)
	play_route(b)
	check(events.back()=="cafe" and b.position_2d.distance_to(Street.door(cafe))<.1,"Walk when no vehicle is selected")
	b.free()
	data.vehicle="bike"
	data.boarded=true
	data.automatic=false
	b=make(data)
	check(b.bicycle and b.driving,"Skip into bike from parking")
	b.update_camera()
	check(b.cockpit.visible and b.exterior_model.visible and b.lens.position.distance_to(b.car.position)<2.,"Bike viewed from saddle")
	await shot("bike")
	b.pitch=-.94
	b.steering=.7
	b.speed=3.
	b.update_camera(.34)
	check(b.cockpit.pedals[0].position.z!=b.cockpit.pedals[1].position.z and b.cockpit.controls.rotation.y<0.,"Pedal and turn")
	check(b.cockpit.wheels.size()==2 and b.cockpit.wheels[1].rotation.y<0. and b.cockpit.wheels[0].rotation.z!=0.,"Front wheel follows handlebars")
	await shot("pedal")
	b.free()
	data.vehicle="cargo-bicycle-01"
	b=make(data)
	check(b.cockpit.wheels.size()==2 and b.cockpit.controls.position.y>1.17,"Handlebar height follows the selected frame")
	b.free()
	home.exterior={"wallColorId":"sage","roof":{"styleId":"hip","colorId":"ocean"},"cells":[],"objects":[]}
	cafe.exterior={"wallColorId":"sand","roof":{"styleId":"mansard","colorId":"berry"},"cells":[],"objects":[]}
	for pair in [[home,["maple","bench","lamp","lantern","planter","fence"]],[cafe,["roses","bistro","lamp","cypress","topiary","lavender"]]]:
		for i in 6:
			pair[0].exterior.objects.append({"x":[0,2,4,7,8,1][i],"y":[2,3,4,4,2,4][i],"definitionId":pair[1][i],"rotation":0,"colorId":"chestnut"})
	data=fixture(10.)
	data.parking=Street.garage_slot(home)
	b=make(data)
	for lot in [home,cafe]:
		check(b.walkable(Street.door(lot)) and not b.walkable(Street.point(lot)),"Yard path clear at "+lot.name)
		b.position_2d=Street.point(lot)+Vector2(3.,lot.facing*11.3)
		b.lens.look_at_from_position(Vector3(b.position_2d.x,2.25,b.position_2d.y),Vector3(lot.x,1.98,lot.z))
		b.nearest()
		b.hud.refresh(1.)
		await shot("yard-"+str(lot.kind))
	b.free()
	# Perimeter lanes run half a lane past the district edge. Streaming asks
	# for the nearest chunk inside the district, never a rejected position.
	b=make(fixture(13.))
	var streamed:=[]
	b.moved.connect(func(x:float,z:float):streamed.append(Vector2(x,z)))
	b.position_2d=Vector2(-2.,500.)
	b.stream()
	check(streamed.size()==1 and Rect2(Vector2.ZERO,b.extent).has_point(streamed[-1]),"West perimeter lane streams inside the district")
	b.position_2d=Vector2(-1.,520.)
	b.stream()
	check(streamed.size()==1,"The outer lane stays in the same edge chunk")
	b.position_2d=Vector2(b.extent.x+2.,900.)
	b.stream()
	check(streamed.size()==2 and Rect2(Vector2.ZERO,b.extent).has_point(streamed[-1]),"East perimeter lane streams inside the district")
	b.free()
	# A key granted mid-drive reaches the door prompt without a new trip.
	var friend:={"id":"friend","kind":"home","name":"Morgan’s home","accessible":false,"style":3,"mine":false,"stories":1,
		"lit":true,"x":290,"z":170,"facing":-1,"ownerId":"","residential":true}
	data=fixture(13.)
	data.places=[home,cafe,friend]
	b=make(data)
	b.position_2d=Street.door(friend)
	b.nearest()
	check(b.nearby.is_empty(),"A stranger's door offers no entry")
	var keyed:Dictionary=friend.duplicate()
	keyed.accessible=true
	keyed.ownerId="morgan"
	b.hud.show_map()
	var markers:=b.hud.stop_list.get_child_count()
	b.hud.magnify(2.,b.hud.origin)
	var zoom:=b.hud.factor
	b.update_places([home,cafe,keyed])
	check(b.hud.stop_list.get_child_count()==markers+1 and b.hud.factor==zoom,"grant refreshes the open map in place")
	check(b.nearby.is_empty(),"No synthetic entry at an address before its actual doorway streams")
	var street_block=b.batches[Street.Preparation.cell(friend)]
	b.position_2d=Street.point(friend)+Vector2(0.,-6.)
	street_block.house_doors.friend={Vector2i(2,5):Transform2D(Vector2.RIGHT,Vector2.UP,b.position_2d+Vector2.DOWN)}
	b.yaw=PI
	b.nearest()
	check(b.nearby.get("id","")=="friend","A refreshed key offers entry at the friend's door")
	b.hud.timer=0.
	b.hud.refresh(1.)
	check(b.hud.action.text.contains("Morgan’s home"),"The door prompt names the friend's home")
	b.update_places([home,cafe,friend])
	check(b.hud.stop_list.get_child_count()==markers and b.hud.map_open,"revoke updates open map")
	b.hud.close_map()
	check(b.nearby.is_empty(),"A revoked key removes the door prompt")
	b.free()
	for driving in [false,true]:
		data=fixture(13.)
		data.parking={"x":195.,"z":162.8,"yaw":PI*.5,"kind":"street"}
		data.resume={"x":238.,"z":161.5,"yaw":-PI*.5,"vehicle":data.vehicle if driving else ""}
		b=make(data)
		check(b.position_2d.distance_to(Vector2(238.,161.5))<.01 and b.driving==driving,"return on foot or behind wheel")
		check(b.parking==data.parking,"reconnect retains legal parking")
		b.free()
	await check_street_players()
	for i in 3:await process_frame
	print("Checked street controls, streaming, collision, garage and curb parking and explicit entry. Errors ",errors)
	quit(1 if errors else 0)

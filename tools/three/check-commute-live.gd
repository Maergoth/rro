extends SceneTree
class Client:
	extends "res://scripts/main.gd"
	var received_payment:=false
	func open_address(region:String,id:String,crossing:Dictionary={}) -> void:
		if crossing and crossing.street.entering_door.x>=0:
			assert(crossing.view and crossing.view.eye_view,"Even fast arrivals prepare the room before the door opens")
			if is_instance_valid(crossing.view.front_leaf) and crossing.street.entering_door.x==2:
				assert(crossing.view.front_leaf.angle>=.62,"Only cross when the door swings clear")
		var start:=Time.get_ticks_usec()
		super.open_address(region,id,crossing)
		if crossing:print("Prepared room activation ",(Time.get_ticks_usec()-start)*.001," ms")

	func on_realtime_snapshot(snapshot:Dictionary) -> void:
		super.on_realtime_snapshot(snapshot)
		if not received_payment and dining_done(snapshot):
			received_payment=true
			super.on_realtime_snapshot(snapshot)
			assert(leaving_shift and not guest_orders.visible)

	func _ready() -> void:
		api=RroApiClient.new()
		api.server_url=OS.get_environment("RRO_TEST_URL")
		api.session_token=OS.get_environment("RRO_TEST_TOKEN")
		api.request_failed.connect(func(reason:String):print("Commute request failed: ",reason))
		add_child(api)
		var health:=preload("res://scripts/health_strip.gd").new()
		api.add_child(health)
		health.setup(self)
		phone_services=preload("res://scripts/phone_services.gd").new()
		api.add_child(phone_services)
		phone_services.setup(self)
		phone_comms=preload("res://scripts/phone_comms.gd").new()
		api.add_child(phone_comms)
		phone_comms.setup(self)
		realtime=RroRealtimeClient.new()
		add_child(realtime)
		realtime.snapshot_received.connect(on_realtime_snapshot)
		sound.library.clear()
		theme=make_theme()
		load_bootstrap()
var game:=Client.new()

func _initialize() -> void:
	if not OS.get_environment("RRO_TEST_URL").begins_with("http://127.0.0.1:"):
		quit(1)
		return
	create_timer(45.0).timeout.connect(quit.bind(1))
	run.call_deferred()

func shot(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 7:await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(label+".png"))==OK)

func escape() -> void:
	var event:=InputEventKey.new()
	event.keycode=KEY_ESCAPE
	event.pressed=true
	root.push_input(event,true)
	event=event.duplicate()
	event.pressed=false
	root.push_input(event,true)

func street_menu(street,driving:bool) -> void:
	var point:Vector2=street.position_2d
	var keys:Dictionary=street.parking.duplicate()
	assert(not street.frozen and not street.choosing and not is_instance_valid(game.game_menu))
	street.focused=true
	escape()
	await process_frame
	var phone=game.directory_view
	assert(is_instance_valid(phone) and street.frozen and phone.visible and not street.owns_cursor)
	assert(phone.launcher.basic and phone.launcher.current=="home")
	phone.launcher.open_app("utilities")
	phone.launcher.open_app("main")
	assert(game.game_menu.confirm=="title" and not phone.visible)
	escape()
	await process_frame
	assert(not is_instance_valid(game.game_menu) and phone.visible and street.frozen)
	assert(phone.launcher.current=="utilities")
	escape()
	await process_frame
	assert(phone.launcher.current=="home" and street.frozen)
	escape()
	await process_frame
	assert(not is_instance_valid(game.directory_view) and not street.frozen and not street.choosing)
	assert(game.travel.street==street and street.driving==driving and street.parking==keys and street.position_2d==point)
	print("Escape resumed ","driving" if driving else "the curb")

func check_full_room(entry) -> void:
	# Same venue and tables, two completely different rounds of guests.
	# Isolate the frame scheduler from real presence replies for this part.
	var players=game.travel.players
	players.set_process(false)
	while players.waiting:await process_frame
	entry.set_process(false)
	entry.clear_activity()
	var floor=entry.staged
	var stamp:=Time.get_ticks_msec()
	var peak_us:=0
	var total:=0
	var steps:=0
	for round_id in ["first","second"]:
		var people:={"id":entry.place.id,"serving":true,"accepting":true,"shiftId":"public","canDine":false,"parties":[],"crew":[]}
		var seats:=0
		for id in floor.diners.tables:
			var count:int=floor.diners.tables[id].entry.seats.size()
			if count<1:continue
			people.parties.append({"id":round_id+str(id),"size":count,"state":"dining","tableObjectId":id,"servicePhase":"entree","platesOnTable":count})
			seats+=count
			if seats>=32:break
		assert(seats>4)
		entry.activity(people,stamp)
		var built:=0
		while entry.occupants.dirty:
			await process_frame
			var before:=Time.get_ticks_usec()
			entry.animate_room(.005)
			entry.animate_room(.005)
			peak_us=maxi(peak_us,Time.get_ticks_usec()-before)
			var now:=0
			for id in floor.diners.guests:
				if id.begins_with(round_id):now+=1
			assert(now-built<=1,"Spawned a crowd in one frame")
			built=now
			steps+=1
			assert(Time.get_ticks_msec()-stamp<8500,"Wardrobe worker stalled")
		assert(built==seats)
		total+=built
	print("Public dining turnover ",total," arrivals over ",steps," frames, maximum 1 per frame, peak update us ",peak_us)
	entry.clear_activity()
	entry.set_process(true)
	players.set_process(true)

func check_front(street,venue:Dictionary) -> void:
	var entry=game.travel.dining
	var deadline:=Time.get_ticks_msec()+4500
	while not entry.ready_room and Time.get_ticks_msec()<deadline:await process_frame
	assert(entry.ready_room and entry.matches(venue.id),"Window never showed the dining room")
	assert(not game.travel.threshold.staged and not game.current_shift_id)
	var front=entry.visible_shop
	assert(not front.shell.visible and entry.staged.room.is_visible_in_tree())
	assert(entry.staged.viewport_3d.world_3d==street.stage.world_3d and not entry.staged.placed.is_empty())
	assert(entry.staged.room.transform==front.placement and entry.staged.room.transform.basis.y==Vector3.UP)
	assert(street.lens.environment==entry.staged.lens.environment)
	assert(not game.realtime.subscribed_shift_id and not game.current_shift_id)
	for id in entry.staged.actors:assert(not id.begins_with("character_"))
	var key:Vector2i=street.Preparation.cell(venue)
	assert(street.horizon.mask.get_pixelv(key).r>.9 and street.lens.far>1000.)
	var first:WeakRef=weakref(entry.staged)
	var saved:Vector2=street.position_2d
	if OS.get_environment("RRO_TEST_TABLE")==venue.id:await check_full_room(entry)
	# The same furnishings must survive crossing the road. Only a real
	# departure beyond the retention band should restore the shell.
	street.position_2d=saved+Vector2(0,venue.facing*24.)
	entry._process(.5)
	assert(entry.staged==first.get_ref() and entry.near_room() and not front.shell.visible)
	street.position_2d=saved+Vector2(0,venue.facing*117.)
	entry._process(.5)
	assert(not entry.matches(venue.id) and front.shell.visible)
	street.position_2d=saved
	await process_frame
	assert(not first.get_ref())
	print("Restaurant windows reveal real fixtures, one active interior, then unload")
	if OS.get_environment("RRO_TEST_TABLE")==venue.id:
		await check_return(entry,venue.id)

func check_return(entry,venue_id:String) -> void:
	# Resume actual HTTP street reports after the synthetic turnover test.
	# Re-enter the same street position after both room and cast were freed.
	var start:=Time.get_ticks_msec()
	var previous:=0
	var frames:=0
	while Time.get_ticks_msec()-start<9500:
		await process_frame
		frames+=1
		if not entry.ready_room or not entry.matches(venue_id):continue
		var view=entry.staged
		var count:int=view.actors.size()+view.diners.guests.size()+view.coworkers.crew.size()
		assert(count-previous<=1,"A cold return built several residents at once")
		previous=count
		if not view.actors or not view.diners.guests or not view.coworkers.crew or entry.occupants.get("dirty",true):continue
		assert(view.room.is_visible_in_tree() and not game.realtime.subscribed_shift_id)
		assert(view.actors.size()==1 and view.actors.values().front().actor.is_visible_in_tree())
		print("After eviction, restored ",count," people in ",frames," frames, maximum 1 per frame")
		retain_materials(view)
		return
	assert(false,"A cold return did not restore the seated player, crew and guests")

func check_lot(street,restaurant:Dictionary) -> void:
	var park:Dictionary=street.parking
	assert(park.kind=="lot" and park.placeId==restaurant.id)
	var slot:=preload("res://scripts/public_parking.gd").slot(restaurant,int(park.bay))
	assert(street.point(park).distance_to(street.point(slot))<.02 and is_equal_approx(float(park.yaw),float(slot.yaw)))

func board() -> void:
	while not is_instance_valid(game.travel.street):await process_frame
	var street=game.travel.street
	assert(street.free_roam and not street.driving)
	if street.parking.kind=="lot" and not street.can_board():
		# Walk around the building to the bay along its side street.
		var car:Vector2=street.point(street.parking)
		var side:=roundf(car.x/40.)*40.
		var walk_x:=side+signf(car.x-side)*5.94
		for point:Vector2 in [Vector2(walk_x,street.position_2d.y),Vector2(walk_x,car.y),car]:
			for i in 480:
				var step:=point-Vector2(street.position_2d)
				if step.length()<.09 or street.can_board():break
				street.walk(step.normalized().rotated(street.yaw),.025)
			assert(street.position_2d.distance_to(point)<.1 or street.can_board(),"Blocked on the way to the public lot at %s"%street.position_2d)
	for i in 120:
		street.nearest()
		if street.can_board() and not street.nearby:break
		street.walk(Vector2.UP,.02)
	assert(street.can_board() and not street.nearby)
	street.interact()
	while street.boarding_deadline:await process_frame
	assert(game.travel.street==street and not street.choosing and street.driving)
	game.travel.choose_destination()
	assert(street.choosing and street.hud.map_open)
	assert(game.travel.choice.page_title=="Explore" and not game.travel.choice.buttons.has("automatic"))
	assert(not game.travel.choice.buttons.has("drive") and not game.travel.choice.buttons.has("ride"))
	await process_frame

func arrive_home() -> void:
	while game.bootstrap.is_empty():await process_frame
	var dashboard=game.career_view
	assert(not dashboard.controls.has("destinations"))
	while not is_instance_valid(dashboard.housing_window.builder):await process_frame
	var room=dashboard.housing_window.builder
	assert(not room.building and room.view.eye_view)
	while room.pending:await process_frame
	room.looking=true
	escape()
	await process_frame
	assert(is_instance_valid(game.directory_view) and not room.looking)
	assert(game.directory_view.launcher.basic and game.directory_view.launcher.current=="home")
	escape()
	await process_frame
	assert(not is_instance_valid(game.directory_view) and room==dashboard.housing_window.builder and not room.building)
	if DisplayServer.get_name()=="headless":assert(room.looking)
	print("Escape resumed home")
	if room.family:
		assert(room.view.parents.size()==2 and room.view.actors.size()==2)
		room.start_build()
		assert(not room.building and not room.can_move)
		await shot("family")
	else:
		room.start_build()
		assert(room.building)
		room.toggle_view()
		assert(not room.view.eye_view)
		room.save()
		assert(not room.building and room.view.eye_view)
	while not dashboard.housing_window.frontage.street:await process_frame
	var warm=dashboard.housing_window.frontage.street
	assert(warm.lens.environment.sky and room.view.lens.environment.sky==warm.lens.environment.sky)
	assert(warm.district.get_parent()==warm.stage and not warm.is_visible_in_tree())
	assert(warm.stage.find_world_3d()==room.view.viewport_3d.find_world_3d())
	var home_block=warm.batches[warm.last_block]
	var residence=room.view
	var family_home:bool=room.family
	assert(warm.frozen and warm.process_mode==Node.PROCESS_MODE_DISABLED)
	var front:Array=room.draft.state.snapshot.levels[0].windows[2]
	assert(PackedInt32Array(front)==PackedInt32Array([2,3,14,15]),str(front))
	var spawn:Vector2=room.view.motion.position
	var tilt:float=room.view.pitch
	room.view.motion.position=Vector2(15.,14.5)
	room.view.yaw=PI
	room.view.pitch=-.09
	room.view.eye_camera()
	dashboard.housing_window.frontage.sync_view()
	assert(warm.district.visible)
	var exterior=dashboard.housing_window.frontage
	assert(exterior.looking_out() and exterior.is_processing())
	var tick:float=warm.activity.signal_clock
	for i in 240:
		exterior._process(.05)
		if (warm.activity.cars or not warm.activity.counts.x) and (warm.activity.walkers or not warm.activity.counts.y):break
		await process_frame
	assert(warm.activity.signal_clock>tick)
	assert((warm.activity.cars or not warm.activity.counts.x) and (warm.activity.walkers or not warm.activity.counts.y))
	for person in warm.activity.cars+warm.activity.walkers:
		assert(person.node.get_parent()==warm.district)
		if person.node.visible:
			assert(warm.activity._in_frontage(person.point))
			assert(person.node.global_position.is_equal_approx(warm.district.to_global(person.node.position)))
	await shot("family-window" if room.family else "terrace-window")
	room.view.motion.position=spawn
	room.view.pitch=tilt
	room.view.yaw=PI
	room.view.eye_camera()
	room.looking=true
	Input.action_press("move_up")
	room._process(.1)
	Input.action_release("move_up")
	var eye_before:Vector3=residence.lens.global_position
	var elapsed:=0
	while not game.travel and elapsed<180:
		await process_frame
		if game.travel:break
		assert(residence.room.get_world_3d()==warm.district.get_world_3d())
		assert(eye_before.distance_to(residence.lens.global_position)<.46,"Exit skipped a step")
		eye_before=residence.lens.global_position
		elapsed+=1
	assert(eye_before.distance_to(warm.lens.global_position)<.46,"Door did not join the pavement")
	assert(game.travel and game.travel.street==warm and warm.district.get_parent()==warm.stage)
	var lot=warm.places.filter(func(p):return p.kind=="home" and p.mine).front()
	var visit_key:=Vector2i((warm.point(lot)/warm.BLOCK).floor())
	var address:Dictionary=warm.map_blocks[visit_key].filter(func(p):return p.id==lot.id).front()
	assert(warm.batches[visit_key]==home_block and game.travel.threshold.staged==residence)
	assert(warm.lens.environment==residence.lens.environment)
	assert(residence.room.get_world_3d()==warm.district.get_world_3d() and residence.room.is_visible_in_tree())
	assert(address.snapshot.levels[0].windows[2]==front)
	assert(address.snapshot.levels[0].pieces.size()==residence.draft.state.home.layout.objects.size())
	var expected:=0
	for level in address.snapshot.levels:
		for panes in level.windows:expected+=panes.size()
	var rendered:=0
	for asset in warm.batches[visit_key].get_children():
		if asset.has_meta("apertures") and asset.address.id==lot.id:
			rendered=asset.get_meta("apertures")
			# The live floor replaces the ground proxy and its panes. Only
			# the upstairs glazing stays in the street model while we walk out.
			var pane:=asset.get_node("GroundGlass") as MeshInstance3D
			assert(pane and pane.mesh and not pane.visible)
			if address.snapshot.levels.size()>1:
				var upper:=asset.get_node("Glazing") as MeshInstance3D
				assert(upper and upper.mesh and upper.is_visible_in_tree())
	assert(rendered==expected and rendered>0,"Only %d of %d panes"%[rendered,expected])
	if DisplayServer.get_name()!="headless":
		warm.set_process(false)
		var aim:=Vector3(lot.x+warm.Block.door_offset(lot),1.5,lot.z+lot.facing*2.67)
		warm.lens.look_at_from_position(aim+Vector3(1.94,1.04,5.7*lot.facing),aim)
		warm.hud.hide()
		await shot("family-front" if family_home else "terrace-front")
		warm.hud.show()
		warm.update_camera()
		warm.set_process(true)
	# The doorstep and the car are close enough to use from the same spot.
	var heading:float=warm.yaw
	var paper:Vector2=Vector2(warm.doorstep.position.x,warm.doorstep.position.z)-warm.position_2d
	warm.yaw=-Vector2.UP.angle_to(paper)
	warm.pitch=-atan2(1.505,paper.length())
	warm.nearest()
	assert(warm.reading_distance)
	warm.interact()
	assert(warm.frozen and game.directory_view.channel=="paper")
	while game.directory_view.busy:await process_frame
	assert(game.directory_view.listings and game.directory_view.supplies)
	await shot("newspaper")
	game.directory_view.close()
	assert(not warm.frozen and not warm.driving)
	warm.pitch=-.36
	warm.yaw=heading
	warm.nearest()
	assert(not warm.reading_distance)
	await board()
	# A dashboard opened while parked at home must leave the player on
	# the street as well, without reopening the room or consuming a key.
	assert(game.travel.choice.parked_at(lot))
	game.travel.choice.buttons.home.pressed.emit()
	await process_frame
	while warm.exit_motion:await process_frame
	assert(game.travel.street==warm and not warm.choosing and not warm.driving and warm.can_board())
	await board()

func visit_dealer(trip,street) -> void:
	print("Shopping at branch three")
	var dealer=street.dealer
	trip.choice.buttons.dealer.pressed.emit()
	assert(trip.choice.page_title=="Car shops")
	trip.choice.buttons["car-shop-3"].pressed.emit()
	assert(not trip.choice.buttons.has("skip"))
	preload("board-trip.gd").select_mode(trip.choice)
	await preload("board-trip.gd").follow_route(street)
	while not dealer.menu_open() or dealer.pending or not dealer.lot():await process_frame
	assert(dealer.shop.id=="car-shop-3")
	var prior:Dictionary=street.parking
	var starting_cash:int=dealer.ledger.cash
	assert(not street.driving and dealer.stock.size()==12 and trip.vehicle=="boardwalk-surf-wagon-00")
	while dealer.lot().built.size()<12:await process_frame
	await shot("shop-directory")
	dealer.sheet.buttons.bay0.pressed.emit()
	dealer.sheet.buttons.locate.pressed.emit()
	assert(dealer.target==0 and not dealer.menu_open())
	assert(prior.kind=="lot" and prior.placeId==dealer.shop.id and street.can_board())
	# Leave the driver's side, follow the curb, then cross into the
	# showroom. Opening the directory never brings the driver to the aisle.
	var curb:=preload("res://scripts/public_parking.gd").entrance(prior)
	var walk:Vector2=curb.lerp(street.point(prior),.48)
	for point:Vector2 in [Vector2(walk.x,street.position_2d.y),Vector2(walk.x,dealer.entrance.y),dealer.entrance,street.door(dealer.shop)]:
		dealer.face(point,-.1)
		for step in 1800:
			if street.position_2d.distance_to(point)<.075:break
			street.walk(Vector2.UP,.015)
		assert(street.position_2d.distance_to(point)<.08,"Dealer walk obstructed at "+str(street.position_2d))
	assert(dealer.at_shop())
	await shot("shop-entrance")
	var p:Vector2=dealer.entrance+dealer.Lot.location(0)
	# Walk the aisle, then turn toward the driver-side headlight.
	street.yaw=PI
	for n in 110:street.walk(Vector2.UP,.01)
	dealer.face(p,-.16)
	for n in 119:street.walk(Vector2.UP,.01)
	street.nearest()
	assert(dealer.near()==0)
	street.interact()
	while dealer.pending:await process_frame
	assert(dealer.sheet.inspecting)
	var sku:String=dealer.offer(0).key
	assert(not dealer.sheet.buttons.has("trim1") and dealer.offers.has(sku))
	assert(dealer.lot().built[0]==dealer.trims[0])
	var price:int=dealer.offers[sku].priceCents
	await shot("shop-inspect")
	dealer.sheet.buttons.seat.pressed.emit()
	assert(dealer.seated and not dealer.testing)
	assert(street.vehicle_sku==dealer.offer(0).key and street.vehicle_id==trip.vehicle)
	var parked:Vector2=street.position_2d
	street.drive(Vector2.UP,.2)
	assert(street.position_2d==parked)
	street.update_camera(1.)
	await create_timer(.3).timeout
	await shot("shop-cabin")
	var blocker:=Node3D.new()
	var occupied:Vector2=dealer.entrance+Vector2(8.,-street.Route.LANE)
	street.activity.cars.append({"node":blocker,"point":occupied,"dir":Vector2.LEFT,"length":4.4,"width":1.9,"speed":5.})
	dealer.launch()
	street.activity.cars.pop_back()
	blocker.free()
	assert(dealer.testing and street.driving)
	assert(street.position_2d.distance_to(occupied)>5.)
	street.drive(Vector2.UP,.15)
	assert(street.speed>0.)
	street.interact()
	assert(street.driving and not street.doors_open())
	var esc:=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	street.focused=true # Rendered fixtures are placed outside the desktop.
	street._input(esc)
	while dealer.pending:await process_frame
	assert(not street.driving and street.vehicle_sku==trip.vehicle and street.parking==prior)
	assert(dealer.ledger.cash==starting_cash and not trip.waiting)
	assert(dealer.offer(0).key==sku)
	var quoted_paint:int=dealer.display_seed(0)
	assert(quoted_paint>0 and dealer.lot().bodies[0].get_meta("paint_seed",0)==quoted_paint)
	dealer.sheet.buttons.buy.pressed.emit()
	assert(dealer.sheet.confirming and not dealer.pending)
	dealer.sheet.buttons.loan.pressed.emit()
	assert(dealer.sheet.loan)
	dealer.sheet.buttons.cash.pressed.emit()
	assert(not dealer.sheet.loan and not dealer.sheet.trade)
	await shot("shop-checkout")
	dealer.sheet.buttons.cancel.pressed.emit()
	assert(not dealer.sheet.confirming)
	dealer.sheet.buttons.buy.pressed.emit()
	dealer.sheet.buttons.confirm.pressed.emit()
	while dealer.pending:await process_frame
	assert(not dealer.menu_open() and street.vehicle_id==sku and trip.vehicle==sku)
	assert(street.vehicle_sku==sku and dealer.ledger.cash==starting_cash-price)
	assert(street.exterior_model.get_meta("paint_seed",0)==quoted_paint)
	assert(street.parking.x==dealer.shop.x+6)
	await shot("shop-keys")
	# Approach through the open forecourt, then board the purchased car.
	var to_curb:Vector2=dealer.entrance+Vector2(1.,5.4)
	dealer.face(to_curb,-.14)
	for n in 150:
		if street.position_2d.distance_to(to_curb)<.12:break
		street.walk(Vector2.UP,.013)
	dealer.face(street.boarding_point(),-.14)
	await board()
	assert(street.vehicle_sku==sku and not dealer.seated)
	print("Bought and boarded ",sku)

func finish_home_route(street,walk_in:=false) -> void:
	var home:Dictionary=street.destination
	assert(home.kind=="home")
	await preload("board-trip.gd").follow_route(street)
	while game.travel.waiting or not street.house_entrances(home):await process_frame
	assert(game.travel.street==street and not street.frozen and street.free_roam)
	assert(not street.driving and not street.destination)
	var step:Vector2=street.door(home)
	street.yaw=-Vector2.UP.angle_to(step-street.position_2d)
	for i in 200:
		if street.position_2d.distance_to(step)<.1:break
		street.walk(Vector2.UP,.02)
	street.yaw=PI if home.facing<0 else 0.
	street.nearest()
	assert(street.nearby.get("id")==home.id,"Walk to the door from %s toward %s"%[street.position_2d,step])
	if walk_in:
		var trip=game.travel
		var threshold=trip.threshold
		var original:Dictionary=game.bootstrap.character.get("webEffects",{})
		game.bootstrap.character.webEffects={"speed":10.}
		trip.set_profile(street)
		assert(is_equal_approx(street.walk_scale,1.1))
		# Simulate a key vanishing at the moment of entry. Keep the street,
		# prevent held movement from resubmitting and allow a fresh attempt.
		street.frozen=true
		trip.loading=true
		trip.admitted(false,{"error":{"message":"Access changed."}},403)
		assert(not street.frozen and not trip.loading and not street.walk_through_door(Vector2.UP))
		street.walk_through_door(Vector2.ZERO)
		while not threshold.staged:await process_frame
		assert(not threshold.staged.can_process() and not threshold.staged.visible)
		assert(threshold.staged.viewport_3d.render_target_update_mode==SubViewport.UPDATE_DISABLED)
		assert(threshold.staged.actors.is_empty() and threshold.staged.draft.floors.size()==1)
		var old:WeakRef=weakref(threshold.staged)
		var pos:Vector2=street.position_2d
		street.position_2d+=Vector2(90.,0.)
		threshold._process(.3)
		assert(not threshold.staged)
		street.position_2d=pos
		await process_frame
		assert(not old.get_ref())
		while not threshold.staged or threshold.cursor>=0:await process_frame
		var prepared=threshold.staged
		assert(prepared.room.get_world_3d()==street.district.get_world_3d() and prepared.room.is_visible_in_tree())
		assert(street.lens.environment==prepared.lens.environment)
		var street_block=street.batches[street.Preparation.cell(home)]
		var door:Vector2i=street.nearby_door
		var yaw:float=street.yaw
		var frame:Transform2D=street.house_entrances(home)[door]
		assert(not street.walk_through_door(Vector2.RIGHT) and not street.frozen)
		street.position_2d=frame.origin+frame.y*.94
		street.update_camera()
		threshold._process(.08)
		assert(prepared.front_leaf.angle==0. and not trip.loading,"Standing beside the handle must not open a door")
		street.focused=true
		street.capture()
		Input.action_press("move_up")
		for i in 100:
			street._process(.016)
			if street.frozen:break
		Input.action_release("move_up")
		assert(street.frozen and trip.loading and street.is_visible_in_tree() and street.entering_door==door)
		assert((street.position_2d-frame.origin).dot(frame.y)>.6,"Open the door before reaching the sill")
		threshold.step(.24)
		assert(prepared.front_leaf.angle==0. and threshold.unlocked.is_empty(),"A pending door must stay shut")
		while not threshold.unlocked:await process_frame
		var opened:String=threshold.unlocked.visitId
		var on_street:Transform3D=prepared.room.global_transform
		while game.travel:await process_frame
		var market=game.career_view.housing_window
		assert(not game.career_view.controls.has("outside") and market.builder.session.visit_id==opened,"Cross using the same open visit without building the dashboard")
		assert(not market.loading and not market.page and market.builder.view==prepared)
		assert(is_instance_valid(prepared.front_leaf) and prepared.front_leaf.angle>0.,"Crossing the sill should keep the entrance open")
		assert(street.batches[street.Preparation.cell(home)]==street_block)
		assert(prepared.room.get_world_3d()==street.district.get_world_3d())
		assert(on_street.is_equal_approx(prepared.room.global_transform),"The same room must not change size or move on entry")
		assert(Vector2(prepared.lens.global_position.x,prepared.lens.global_position.z).distance_to(street.position_2d)<.01,"Indoor eye reset at the door")
		assert(is_equal_approx(prepared.motion.map.speed,4.8*1.1))
		game.bootstrap.character.webEffects=original
		assert(prepared.can_process() and prepared.is_visible_in_tree() and prepared.draft.floors.size()==2)
		assert(is_equal_approx(cos(prepared.yaw+(PI if home.facing<0 else 0.)-yaw),1.))
		assert(market.builder.session and not market.builder.touring and market.builder.interactions)
		print("Walk-in reused dormant floor, live session and street")
	else:street.interact()
	print("Entered home at the door")

func walk_from_street(id:String) -> void:
	while not game.bootstrap:await process_frame
	game.step_outside(id,game.bootstrap.character.homeRegionId)
	while not game.travel or not is_instance_valid(game.travel.street):await process_frame
	var street=game.travel.street
	var venue:Dictionary=street.places.filter(func(p):return p.id==id).front()
	assert(street.position_2d.distance_to(street.door(venue))<.05)
	street.set_destination(venue)
	street.arrive()
	assert(not street.frozen and not game.current_shift_id)
	await preload("board-trip.gd").walk_in(street,venue,false)

func delayed_sign_in() -> void:
	# Establish TCP and WebSocket, then miss the server's 5s login window
	# exactly as a long render stall can. Never send a second HTTP join.
	var link:=RroRealtimeClient.new()
	root.add_child(link)
	link.connect_world(game.api.server_url,game.api.session_token)
	link.subscribe(game.current_shift_id)
	link.set_process(false)
	while link.socket.get_ready_state()==WebSocketPeer.STATE_CONNECTING:
		link.socket.poll()
		await process_frame
	assert(link.socket.get_ready_state()==WebSocketPeer.STATE_OPEN)
	await create_timer(5.35).timeout
	link.set_process(true)
	var deadline:=Time.get_ticks_msec()+5000
	while link.awaiting_baseline and Time.get_ticks_msec()<deadline:await process_frame
	assert(link.retried_auth and link.authenticated and not link.awaiting_baseline and link.clock_offset)
	assert(link.subscribed_shift_id==game.current_shift_id and link.last_layout)
	link.close()
	assert(not link.retried_auth and not link.connection_started and not link.subscribed_shift_id)
	link.queue_free()
	print("Recovered initial 4401 timeout and received the live floor")

var retained_overrides:=[]
var leaving_room:WeakRef
func hold_materials(node:Node) -> void:
	if not (node is MeshInstance3D and node.mesh):return
	var floor=leaving_room.get_ref()
	if not is_instance_valid(floor) or not floor.is_ancestor_of(node):return
	retained_overrides.append_array([node.mesh,node.material_overlay,node.material_override])
	for j in node.mesh.get_surface_count():retained_overrides.append(node.get_surface_override_material(j))

func retain_materials(room):
	# Godot's dummy renderer asks for material parameters during mesh
	# teardown. Hold the assigned resources through that final query.
	if DisplayServer.get_name()!="headless":return
	# Arrivals can finish after the leave request while the server replies.
	# Also hold those new overrides on removal, including reparenting.
	leaving_room=weakref(room)
	if not node_removed.is_connected(hold_materials):node_removed.connect(hold_materials)
	for mesh in room.find_children("*","MeshInstance3D",true,false):hold_materials(mesh)

func walk_check() -> void:
	await walk_from_street(OS.get_environment("RRO_TEST_WALK"))
	var street=game.travel.street
	var at:Vector2=street.position_2d
	var room=street.dining.staged
	var street_clock:float=street.activity.signal_clock
	await create_timer(.25).timeout
	assert(street.activity.signal_clock!=street_clock)
	street.interact()
	while game.travel:await process_frame
	var team=game.career_view.team_room
	assert(team.arrived and not game.current_shift_id)
	while team.pending:await process_frame
	team.close()
	while not game.travel or not is_instance_valid(game.travel.street):await process_frame
	assert(street==game.travel.street and street.position_2d==at and room==street.dining.staged)
	print("Cancelling duty kept the same walking position and dining room")
	street.interact()
	while game.travel:await process_frame
	team=game.career_view.team_room
	while not is_instance_valid(team.open_button) or team.open_button.disabled:await process_frame
	team.open_button.pressed.emit()
	while not game.current_shift_id or not game.realtime.authenticated:await process_frame
	assert(game.current_floor.iso==room and game.restaurant_block.street==street and game.presence_kind=="employee")
	assert(room.street_canopy==game.restaurant_block.visible_shop.canopy and room.street_canopy.visible)
	await delayed_sign_in()
	street_clock=street.activity.signal_clock
	await create_timer(.25).timeout
	assert(street.activity.signal_clock!=street_clock)
	retain_materials(room)
	game.request_leave_shift()
	while not game.travel or not is_instance_valid(game.travel.report):await process_frame
	assert(game.travel.street==street and not game.current_shift_id)
	assert(street.dining.staged==room and street.dining.ready_room and not street.dining.inside())
	assert(room.actors.is_empty())
	for g in room.coworkers.crew.values():assert(room.coworkers.crew.has(g.street_slot))
	for g in room.diners.guests.values():assert(g.identity.begins_with("front-"))
	assert(room.room.transform==street.dining.visible_shop.placement)
	assert(room.street_canopy==street.dining.visible_shop.canopy and room.street_canopy.visible)
	print("Clock-in reused the furnished room, traffic kept moving, clock-out returned to the same block")
	game.queue_free()
	await process_frame
	OS.set_environment("RRO_TEST_TOKEN",OS.get_environment("RRO_TEST_DINER"))
	game=Client.new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await walk_from_street(OS.get_environment("RRO_TEST_TABLE"))
	street=game.travel.street
	room=street.dining.staged
	var deadline:=Time.get_ticks_msec()+5000
	while (not room.coworkers.crew or not room.diners.guests) and Time.get_ticks_msec()<deadline:await process_frame
	assert(room.coworkers.crew and room.diners.guests and not game.current_shift_id and not game.realtime.subscribed_shift_id)
	var door=street.dining
	while door.occupants.get("dirty",false) and Time.get_ticks_msec()<deadline:await process_frame
	assert(door.occupants and not door.occupants.dirty)
	assert(room.actors.size()==1 and door.occupants.frame.presences.size()==1)
	var observer:Dictionary=door.occupants.frame.presences[0]
	assert(observer.characterId.begins_with("front-") and observer.name=="" and observer.primaryColor=="94332d")
	var patron=room.actors[observer.characterId].actor
	assert(patron.is_visible_in_tree())
	var original:Vector2=street.position_2d
	var guest=room.diners.guests.values().front().actor
	var worker=room.coworkers.crew.values().front().actor
	for distance in [12.,24.,37.,64.,42.,25.,10.]:
		street.position_2d=door.opening+Vector2(0.,distance*door.place.facing)
		door._process(.31)
		assert(door.staged==room and door.near_room() and room.room.is_visible_in_tree())
		door.activity(door.occupants.data,door.occupants.frame.serverTime+1000)
		assert(guest==room.diners.guests.values().front().actor and guest.is_visible_in_tree())
		assert(worker==room.coworkers.crew.values().front().actor and worker.is_visible_in_tree())
		assert(room.actors[observer.characterId].actor==patron)
	street.position_2d=original
	door._process(.31)
	print("Same guest and worker rigs through the windows out to 64 m and back")
	var box:Array=door.solver.map.boxes[0]
	var obstacle:Vector3=room.room.transform*(Vector3(box[0]+box[2],0.,box[1]+box[3])*.25)
	assert(not street.walkable(Vector2(obstacle.x,obstacle.z)))
	# Closing during a visit must let a walker exit but prevent reentry.
	door.place.accepting=false
	street.interact()
	assert(not street.frozen and not door.can_interact(door.place))
	street.yaw=PI if door.place.facing<0 else 0.
	for i in 60:
		door._process(1./90.)
		street.walk(Vector2.DOWN,1./90.)
	assert(not door.inside() and street.position_2d.distance_to(door.opening)>1.)
	for i in 60:
		door._process(1./90.)
		street.walk(Vector2.UP,1./90.)
	assert(not door.inside())
	door.place.accepting=true
	for i in 80:
		door._process(1./90.)
		street.walk(Vector2.UP,1./90.)
		if (street.position_2d-door.opening).y*door.place.facing<-.32:break
	assert(door.inside() and street.dining==door,"Door at %s blocked approach from %s, angle %s"%[door.opening,street.position_2d,door.visible_shop.leaf.rotation.y])
	preload("board-trip.gd").face_host(street)
	print("Public room shows active staff and diners before a guest asks for service")
	var first_guest:Dictionary=room.diners.guests.values().front()
	var window_key:String=first_guest.identity
	var clothing:Dictionary=first_guest.style.duplicate(true)
	assert(window_key.begins_with("front-"))
	street.interact()
	while not game.current_shift_id or not game.realtime.authenticated:await process_frame
	assert(game.current_floor.iso==room and game.restaurant_block.street==street and game.presence_kind=="guest")
	assert(room.actors.size()==2)
	assert(room.actors.values().any(func(g):return g.actor==patron))
	assert(is_instance_valid(guest) and room.diners.guests.has(first_guest.identity) and room.diners.guests[first_guest.identity].actor==guest)
	assert(first_guest.identity!=window_key and room.appearance.visitor(first_guest.identity,int(first_guest.identity.get_file()))==clothing)
	assert(is_instance_valid(worker) and room.coworkers.crew.values().any(func(g):return g.actor==worker))
	var panel=game.guest_orders
	while not panel.available or panel.lift<.95:await process_frame
	assert(panel.visit.takingOrder)
	retain_materials(room)
	panel.find_child("ViewCheck",true,false).pressed.emit()
	await process_frame
	panel.find_child("AskCheck",true,false).pressed.emit()
	while not game.travel or not is_instance_valid(game.travel.street):await process_frame
	assert(game.received_payment and street==game.travel.street and not street.frozen)
	assert(street.dining.staged==room and not street.dining.inside())
	assert(room.diners.guests.has(window_key) and room.diners.guests[window_key].actor==guest)
	assert(room.actors.size()==1 and room.actors[observer.characterId].actor==patron)
	assert(is_instance_valid(worker) and room.coworkers.crew.values().any(func(g):return g.actor==worker))
	print("Street, table service and checkout kept the same guest, outfit and coworker")
	await check_front(street,street.places.filter(func(p):return p.id==OS.get_environment("RRO_TEST_TABLE")).front())
	game.queue_free()
	await create_timer(.18).timeout
	print("Restaurant walk-in complete")
	quit()

func run() -> void:
	# The offscreen check sends all its own commands. Keep unrelated keyboard
	# input from accepting focused destinations during screenshot delays.
	root.unfocusable=true
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if OS.get_environment("RRO_TEST_WALK"):
		await walk_check()
		return
	await arrive_home()
	await create_timer(.38).timeout
	print("Choosing in the vehicle")
	await shot("destinations")
	var trip=game.travel
	var street=trip.street
	var curb:Dictionary=street.parking
	assert(street.horizon.structures>100 and street.horizon.groves>100 and street.batches.size()<100)
	assert(is_instance_valid(game.api.get_node("HealthStrip")) and game.api.get_node("HealthStrip").visible)
	print("Horizon structures ",street.horizon.structures," groves ",street.horizon.groves," detailed blocks ",street.batches.size()," worker ",street.load_times.get("worker_us",0)," us")
	escape()
	assert(street.driving and street.free_roam and not street.automatic and not street.destination and not street.choosing)
	assert(street.position_2d==street.point(curb))
	await street_menu(street,true)
	var destinations:=InputEventKey.new()
	destinations.keycode=KEY_V
	destinations.pressed=true
	street._input(destinations)
	await process_frame
	assert(street.choosing and trip.choice.page_title=="Explore")
	trip.choice.buttons.back.pressed.emit()
	assert(street.driving and not street.choosing and not street.automatic)
	street.interact()
	street.update_camera(.55)
	assert(street.driving and street.doors_open())
	street.drive(Vector2.LEFT,.02)
	while street.arrival or trip.waiting:await process_frame
	assert(not street.driving and street.can_board())
	await board()
	await visit_dealer(trip,street)
	trip.choice.buttons.work.pressed.emit()
	assert(trip.choice.buttons.has("automatic")==street.can_auto())
	await shot("choices")
	trip.choice.buttons.back.pressed.emit()
	assert(trip.choice.page_title=="Explore")
	trip.choice.buttons.work.pressed.emit()
	preload("board-trip.gd").select_mode(trip.choice)
	assert(street.automatic==street.can_auto() and street.driving and not game.current_shift_id)
	assert(not game.career_view and street.size==Vector2(1600,900))
	await create_timer(.15).timeout
	await shot("drive")
	var work:Dictionary=street.destination
	await preload("board-trip.gd").follow_route(street)
	await preload("board-trip.gd").walk_in(street,work)
	while game.travel:await process_frame
	var team=game.career_view.team_room
	assert(team.arrived and not game.current_shift_id)
	while not is_instance_valid(team.open_button) or team.open_button.disabled:await process_frame
	print("Arrived at work without clocking in")
	var address:String=team.arrived
	var saved_car=game.restaurant_curb
	assert(saved_car.paint_seed>0 and saved_car.bay>=0)
	team.open_button.pressed.emit()
	while not game.current_shift_id:await process_frame
	while not game.realtime.authenticated:await process_frame
	await process_frame
	assert(game.restaurant_block and game.restaurant_block.street==street)
	assert(game.current_floor.iso==game.restaurant_block.staged)
	assert(game.current_floor.iso.interiors.kit and game.latest_snapshot.vitals.firstAid)
	assert(game.restaurant_block.street.exterior_model.get_meta("paint_seed",0)==saved_car.paint_seed)
	print("Clocked in at ",address)
	retain_materials(game.current_floor.iso)
	game.request_leave_shift()
	while not game.travel or not is_instance_valid(game.travel.report):await process_frame
	street=game.travel.street
	assert(game.travel.origin_id==address and street.frozen and not street.driving and not street.destination)
	assert(game.travel.report==game.career_view and not game.career_view.controls.has("outside"))
	var venue_stop:Dictionary=street.places.filter(func(p):return p.id==address).front()
	assert(street.position_2d.distance_to(street.door(venue_stop))<.2)
	check_lot(street,venue_stop)
	assert(street.parking.bay==saved_car.bay)
	assert(saved_car.sku==street.vehicle_id and street.exterior_model.get_meta("paint_seed",0)==saved_car.paint_seed)
	await shot("shift-curb-report")
	var close:=InputEventKey.new()
	close.keycode=KEY_ESCAPE
	close.pressed=true
	root.push_input(close,true)
	await process_frame
	await process_frame
	assert(not is_instance_valid(game.career_view) and not street.frozen and not street.choosing and street.hud.visible)
	print("Clocked out at the door with the car in its original bay")
	await street_menu(street,false)
	var parked:Dictionary=street.parking.duplicate()
	var sidewalk:Vector2=street.position_2d
	var space:=InputEventKey.new()
	space.keycode=KEY_SPACE
	space.pressed=true
	street._input(space)
	assert(street.position_2d==sidewalk and not street.driving)
	# Drop all client state. The saved curb and vehicle must both come from the host.
	var previous:WeakRef=weakref(street)
	game.queue_free()
	await process_frame
	game=Client.new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	while game.bootstrap.is_empty():await process_frame
	assert(game.bootstrap.returnLocation.kind in ["street","restaurant"] and not game.bootstrap.returnLocation.has("shiftId"))
	while not game.travel or not is_instance_valid(game.travel.street):await process_frame
	street=game.travel.street
	assert(not previous.get_ref() and not street.driving and street.free_roam)
	assert(street.vehicle_id==saved_car.sku and street.point(street.parking).distance_to(street.point(parked))<.05)
	assert(street.position_2d.distance_to(sidewalk)<.2,"%s expected %s"%[street.position_2d,sidewalk])
	assert(street.position_2d.distance_to(street.door(venue_stop))<.3)
	assert(street.exterior_model.get_meta("paint_seed",0)==saved_car.paint_seed)
	print("Restored street, owned vehicle paint and parking on a fresh client")
	await board()
	game.travel.choice.buttons.home.pressed.emit()
	game.travel.choice.buttons.manual.pressed.emit()
	street.hud.show_map()
	assert(street.hud.map_open and not street.automatic)
	var origin:Vector2=street.position_2d
	street.focused=true
	street._input(space)
	assert(street.hud.map_open and street.driving and street.position_2d==origin)
	street.hud.close_map()
	if street.can_auto():street.start_auto()
	await finish_home_route(street,true)
	while game.travel:await process_frame
	while not is_instance_valid(game.career_view.housing_window.builder):await process_frame
	var room=game.career_view.housing_window.builder
	await process_frame
	assert(room.owner_id==game.bootstrap.character.id)
	assert(street==game.career_view.housing_window.frontage.street)
	assert(room.view.lens.environment.sky==street.lens.environment.sky)
	assert(street.frozen and street.batches.size()<=9 and not street.can_process())
	assert(street.stage.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	var ref:WeakRef=weakref(room)
	room.exit_to_street()
	await process_frame
	assert(not ref.get_ref() and game.travel.street==street)
	assert(street.free_roam and not street.frozen)
	game.travel.cancel()
	# Leaving a street with no previous screen requests a fresh bootstrap.
	# Wait for its navigation before opening another real studio.
	while not is_instance_valid(game.career_view):await process_frame
	game.navigate_to(game.show_my_restaurant)
	print("Restaurant exterior")
	var button=game.find_child("RestaurantExterior",true,false)
	while game.current_site.plan.is_empty():await process_frame
	button.pressed.emit()
	var editor=game.exterior_window
	while editor.busy:await process_frame
	assert(not editor.state.rental)
	print("Restaurant exterior loaded")
	editor.roof("hip")
	await shot("restaurant-exterior")
	editor.save()
	while editor.busy:await process_frame
	assert(editor.state.exterior.roof.styleId=="hip")
	print("Restaurant roof saved")
	editor.back()
	await process_frame
	assert(not is_instance_valid(game.exterior_window) and button.has_focus())
	print("Restaurant editor returned to its caller")
	game.queue_free()
	await process_frame
	print("Street walk-in")
	OS.set_environment("RRO_TEST_TOKEN",OS.get_environment("RRO_TEST_DINER"))
	game=Client.new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await arrive_home()
	var outside=game.travel.street
	var prior_street:WeakRef=weakref(outside)
	var stops:Array=outside.places.filter(func(p):return p.kind=="restaurant" and p.isNpc and p.accessible and not p.roleId)
	var venue:Dictionary=stops[0]
	var picker=game.travel.choice
	picker.buttons.dine.pressed.emit()
	# The server's first eligible venue can be several pages away in
	# Maps, which sorts the directory by distance from the parked car.
	for page in outside.places.size():
		if picker.buttons.has(venue.id) or not picker.buttons.has("next") or picker.buttons.next.disabled:break
		picker.buttons.next.pressed.emit()
	assert(picker.buttons.has(venue.id),"Accessible dining destination missing from Maps")
	picker.buttons[venue.id].pressed.emit()
	preload("board-trip.gd").select_mode(picker)
	await preload("board-trip.gd").follow_route(outside)
	await preload("board-trip.gd").walk_in(outside,venue)
	while not game.current_shift_id:await process_frame
	assert(game.presence_kind=="guest" and game.current_restaurant_id==venue.id)
	while not game.realtime.authenticated:await process_frame
	await process_frame
	assert(prior_street.get_ref()==game.restaurant_block.street and outside.frozen)
	var block=game.restaurant_block
	assert(block.ready_room and block.matches(venue.id) and not block.visible_shop.shell.visible)
	assert(game.current_floor.iso==block.staged and block.staged.viewport_3d.world_3d==outside.stage.world_3d)
	assert(block.staged.room.transform==Transform3D.IDENTITY and not outside.district.transform.is_equal_approx(Transform3D.IDENTITY))
	var parked_car:WeakRef=weakref(outside.car)
	assert(game.restaurant_curb and game.restaurant_curb.id==venue.id and game.restaurant_curb.bay>=0)
	print("Dining room shares the block and parked car ",game.restaurant_curb.sku)
	var floor_ref:WeakRef=weakref(game.current_floor)
	print("Guest departure on final payment")
	retain_materials(game.current_floor.iso)
	var panel=game.guest_orders
	while not panel.available or panel.lift<.95:await process_frame
	assert(panel.visit.takingOrder)
	assert(game.current_floor.get_global_rect()==game.get_global_rect())
	panel.find_child("ViewCheck",true,false).pressed.emit()
	await process_frame
	await shot("guest-check")
	panel.find_child("AskCheck",true,false).pressed.emit()
	while not game.travel or not is_instance_valid(game.travel.street):await process_frame
	assert(game.received_payment)
	assert(not floor_ref.get_ref() and not game.realtime.subscribed_shift_id)
	assert(game.recap.restaurantId==venue.id)
	outside=game.travel.street
	assert(not outside.driving and not outside.choosing and not game.guest_orders)
	assert(outside==prior_street.get_ref() and outside.car==parked_car.get_ref())
	assert(outside.district.transform==Transform3D.IDENTITY and not outside.frozen)
	assert(outside.position_2d.distance_to(outside.door(venue))<.2)
	check_lot(outside,venue)
	await check_front(outside,venue)
	await board()
	assert(game.travel.street==outside and game.travel.choice.buttons.has("home"))
	game.travel.choice.buttons.home.pressed.emit()
	preload("board-trip.gd").select_mode(game.travel.choice)
	await finish_home_route(outside)
	while game.travel:await process_frame
	while not is_instance_valid(game.career_view.housing_window.builder):await process_frame
	assert(game.career_view.housing_window.builder.owner_id==game.bootstrap.character.id)
	game.career_view.housing_window.builder.close()
	await process_frame
	await process_frame
	assert(game.career_view.controls.has("outside"))
	game.queue_free()
	await create_timer(.18).timeout
	print("Commute round trip complete")
	quit()

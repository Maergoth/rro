extends SceneTree
class Client:
	extends "res://scripts/main.gd"
	var received_payment:=false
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
		add_child(api)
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
	assert(root.get_texture().get_image().save_png("res://../../run/commute-live/"+label+".png")==OK)

func board() -> void:
	while not is_instance_valid(game.travel.street):await process_frame
	var street=game.travel.street
	assert(street.free_roam and not street.driving)
	for i in 120:
		street.nearest()
		if street.can_board() and not street.nearby:break
		street.walk(Vector2.UP,.02)
	assert(street.can_board() and not street.nearby)
	street.interact()
	while street.boarding_deadline:await process_frame
	assert(game.travel.street==street and street.choosing and street.driving)
	assert(game.travel.choice.buttons.has("drive") and not game.travel.choice.buttons.has("automatic"))
	await process_frame

func arrive_home() -> void:
	while game.bootstrap.is_empty():await process_frame
	var dashboard=game.career_view
	assert(not dashboard.controls.has("destinations"))
	while not is_instance_valid(dashboard.housing_window.builder):await process_frame
	var room=dashboard.housing_window.builder
	assert(not room.building and room.view.eye_view)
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
	assert(warm.district.get_parent()==room.view.room and not warm.is_visible_in_tree())
	assert(warm.activity.cars.is_empty() and warm.activity.walkers.is_empty())
	room.view.yaw=PI
	room.view.eye_camera()
	room.looking=true
	Input.action_press("move_up")
	room._process(.1)
	Input.action_release("move_up")
	assert(game.travel and game.travel.street==warm and warm.district.get_parent()==warm.stage)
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

func visit_dealer(trip,street) -> void:
	print("Shopping on Motor Row")
	var dealer=street.dealer
	trip.choice.buttons.dealer.pressed.emit()
	trip.choice.buttons.skip.pressed.emit()
	while not dealer.menu_open() or dealer.pending or not dealer.lot():await process_frame
	var prior:Dictionary=street.parking
	var starting_cash:int=dealer.ledger.cash
	assert(not street.driving and dealer.stock.size()==12 and trip.vehicle=="boardwalk-surf-wagon-00")
	while dealer.lot().built.size()<12:await process_frame
	await shot("shop-directory")
	dealer.sheet.buttons.bay0.pressed.emit()
	dealer.sheet.buttons.locate.pressed.emit()
	assert(dealer.target==0 and not dealer.menu_open())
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
	dealer.launch()
	assert(dealer.testing and street.driving)
	street.drive(Vector2.UP,.15)
	assert(street.speed>0.)
	street.interact()
	assert(street.driving and not street.doors_open())
	var esc:=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	street._input(esc)
	while dealer.pending:await process_frame
	assert(not street.driving and street.vehicle_sku==trip.vehicle and street.parking==prior)
	assert(dealer.ledger.cash==starting_cash and not trip.waiting)
	assert(dealer.offer(0).key==sku)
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

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await arrive_home()
	await create_timer(.38).timeout
	print("Choosing in the vehicle")
	await shot("destinations")
	var trip=game.travel
	var street=trip.street
	var curb:Dictionary=street.parking
	trip.choice.go_back()
	assert(not street.choosing and not street.driving and street.can_board() and not street.arrival)
	await board()
	trip.choice.buttons.drive.pressed.emit()
	assert(street.driving and not street.automatic and not street.destination and not street.choosing)
	assert(street.position_2d==street.point(curb))
	street.interact()
	street.update_camera(.55)
	assert(street.driving and street.doors_open())
	street.drive(Vector2.LEFT,.02)
	while street.arrival or trip.waiting:await process_frame
	assert(not street.driving and street.can_board())
	await board()
	await visit_dealer(trip,street)
	trip.choice.buttons.work.pressed.emit()
	assert(trip.choice.buttons.has("automatic"))
	await shot("choices")
	trip.choice.buttons.back.pressed.emit()
	assert(trip.choice.buttons.has("drive"))
	trip.choice.buttons.work.pressed.emit()
	trip.choice.buttons.automatic.pressed.emit()
	assert(street.automatic and street.driving and not game.current_shift_id)
	assert(not game.career_view and street.size==Vector2(1600,900))
	await create_timer(.15).timeout
	await shot("drive")
	for i in 6400:
		if not street.automatic:break
		street._process(.11)
		if i%60==0:await process_frame
	while game.travel:await process_frame
	var team=game.career_view.team_room
	assert(team.arrived and not game.current_shift_id)
	while not is_instance_valid(team.open_button) or team.open_button.disabled:await process_frame
	print("Arrived at work without clocking in")
	var address:String=team.arrived
	game.step_outside(address,"us-mid-atlantic")
	while not is_instance_valid(game.travel.street):await process_frame
	street=game.travel.street
	await board()
	game.travel.choice.buttons.home.pressed.emit()
	game.travel.choice.buttons.skip.pressed.emit()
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
	picker.buttons[venue.id].pressed.emit()
	picker.buttons.skip.pressed.emit()
	while not game.current_shift_id:await process_frame
	assert(game.presence_kind=="guest" and game.current_restaurant_id==venue.id)
	while not game.realtime.authenticated:await process_frame
	await process_frame
	assert(not prior_street.get_ref())
	var street_view=game.current_floor.iso.scenery
	assert(game.restaurant_curb and street_view.curb_view and street_view.curb_view.id==venue.id)
	assert(street_view._traffic.is_empty() and street_view._walkers.is_empty())
	assert(street_view.has_node("CurbVehicle"))
	print("Curb snapshot ",street_view.curb_view.sku,", ",street_view.curb_view.row.size()," facing addresses")
	var floor_ref:WeakRef=weakref(game.current_floor)
	print("Guest departure on final payment")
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
	assert(outside.position_2d.distance_to(outside.door(venue))<.2)
	assert(outside.point(outside.parking).distance_to(outside.door(venue))<6.)
	await board()
	assert(game.travel.street==outside and game.travel.choice.buttons.has("home"))
	game.travel.choice.buttons.home.pressed.emit()
	game.travel.choice.buttons.skip.pressed.emit()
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

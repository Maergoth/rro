extends "check-housing-live.gd"
## Detached family move via the live street. Use the same controls as a player
## for the sign, tour, purchase, editor and car doors.
const Street=preload("res://scripts/commute_street.gd")
var street:Street
var home_id:String
var lot:int

func boot() -> void:
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.api.request_failed.connect(func(reason:String):print("Street request failed ",reason))
	game.api.get_json("/v1/bootstrap",func(ok:bool,result:Dictionary,_code:int):
		assert(ok)
		game.bootstrap=result)
	while not game.bootstrap:await process_frame

func walk(p:Vector2) -> void:
	var start:=street.position_2d
	var count:=ceili(p.distance_to(start)/.07)
	for i in range(1,count+1):
		var target:=start.lerp(p,float(i)/count)
		var step:=target-street.position_2d
		street.walk_axis(Vector2(step.x,0.))
		street.walk_axis(Vector2(0.,step.y))
		assert(street.position_2d.distance_to(target)<.005,"Blocked walking from %s to %s at %s"%[start,p,street.position_2d])
	street.nearest()
	street.update_camera()

func key(code:Key) -> void:
	street.focused=true
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	street._input(event)

func read_sign(sign_point:Vector2) -> void:
	street.yaw=-Vector2.UP.angle_to(sign_point-street.position_2d)
	street.pitch=-.27
	street.update_camera()
	street.nearest()
	assert(street.realty.target.get("lot")==lot)
	key(KEY_E)
	while not game.directory_view or not game.directory_view.market or game.directory_view.market.loading:await process_frame
	var page=game.directory_view.market
	assert(page.parcel.lot==lot and page.parcel.shape=="wide" and page.selected=="cottage")

func buy_house() -> void:
	game.show_home()
	game.career_view.controls.Homes.pressed.emit()
	var market=game.career_view.housing_window
	while market.loading:await process_frame
	if market.area!="suburb":
		market.controls.areas.suburb.pressed.emit()
		while market.loading:await process_frame
	market.rows.cottage.pressed.emit()
	market.controls.parcel.pressed.emit()
	var picker=market.picker
	picker.choices.wide.pressed.emit()
	while picker.controls.confirm.disabled:await process_frame
	assert(lot in picker.data.vacant)
	picker.select(lot)
	var address:String=picker.address.text
	picker.controls.confirm.pressed.emit()
	var trip=game.travel
	while not is_instance_valid(trip.street):await process_frame
	street=trip.street
	var sign_point:Vector2=street.realty.selected.point
	var foot:=sign_point-Vector2.DOWN*1.12
	assert(street.walkable(foot))
	# The fixture starts with the family wagon on this address's curb.
	assert(street.position_2d.distance_to(foot)<12.,"Not beside the saved vehicle "+str(street.position_2d))
	walk(Vector2(foot.x,street.position_2d.y))
	walk(foot)
	while not street.realty.shown:await process_frame
	await read_sign(sign_point)
	print("Read Garden Cottage sign at ",address)
	game.directory_view.market.controls.tour.pressed.emit()
	while game.directory_view:await process_frame
	var tour=trip.tour
	assert(tour and street.tour_place.address==address and not street.tour_place.mine)
	var entry:=Vector2i(2,trip.threshold.staged.draft.entry.x)
	var gate:Transform2D=street.house_entrances(street.tour_place)[entry]
	walk(Vector2(gate.origin.x,foot.y))
	walk(gate.origin+gate.y*.62)
	street.yaw=-Vector2.UP.angle_to(-gate.y)
	street.pitch=0.
	street.update_camera()
	street.nearest()
	assert(street.nearby==street.tour_place)
	key(KEY_E)
	while not tour.builder:await process_frame
	assert(tour.builder.touring and not tour.builder.can_move and not tour.builder.session)
	tour.builder.view.exit_door=entry
	tour.builder.exit_to_street()
	while tour.builder:await process_frame
	assert(street.visible and not street.frozen and trip.street==street)
	walk(Vector2(gate.origin.x,foot.y))
	walk(foot)
	await read_sign(sign_point)
	var sale=game.directory_view.market
	assert(sale.parcel.address==address and not sale.controls.buy.disabled)
	sale.controls.buy.pressed.emit()
	sale.controls.confirm.pressed.emit()
	while game.directory_view:await process_frame
	assert(not street.tour_place and game.bootstrap.housing.address==address)
	home_id=game.bootstrap.housing.siteId
	# The successful sale closes the directory before the street refresh arrives.
	var block:=Vector2i((foot/Street.BLOCK).floor())
	while not street.places.any(func(s):return s.id==home_id) or not street.batches.has(block):await process_frame
	street.nearest()
	assert(not street.build_site,"Sidewalk must remain public")
	walk(foot+Vector2.UP)
	assert(street.build_site.get("id")==home_id,"Missing purchased parcel at %s, looking for %s"%[street.position_2d,home_id])
	print("Bought toured address ",address)

func stroke(room,a:Vector2,b:Vector2) -> void:
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		event.position=room.pixel(a if down else b)
		room.stage_input(event)
		assert(not room.issue,"Build rejected %s to %s, %s"%[a,b,room.issue])

func editor():
	key(KEY_B)
	while not is_instance_valid(game.travel.lot_editor) or not game.travel.lot_editor.builder:await process_frame
	await process_frame
	var room=game.travel.lot_editor.builder
	assert(room.building and room.from_ground and not room.session)
	room.catalog.tabs.Build.pressed.emit()
	room.catalog.categories.Walls.pressed.emit()
	return room

func commit(room) -> void:
	assert(room.draft.dirty() and not room.access,room.access)
	room.nav.save.pressed.emit()
	while is_instance_valid(room) and room.pending:await process_frame
	await process_frame
	if is_instance_valid(room):assert(false,room.notice)
	assert(street.visible and not street.frozen and street.walkable(street.position_2d))

func build() -> void:
	var room=await editor()
	var original:=Vector2i(room.draft.limit.size)
	assert(original==Vector2i(16,14))
	room.catalog.cards.expand.pressed.emit()
	assert(not room.pending)
	room.catalog.cards.expand.pressed.emit()
	while room.pending:await process_frame
	assert(room.draft.plan.get("buildSite") and room.draft.limit.size==Vector2i(44,18),room.notice)
	print("Expanded cottage to full deed")
	room.catalog.cards.erase.pressed.emit()
	stroke(room,Vector2(14,2),Vector2(14,16))
	room.catalog.cards.solid.pressed.emit()
	stroke(room,Vector2(13,2),Vector2(13,16))
	for y in [2,16]:stroke(room,Vector2(13,y),Vector2(14,y))
	room.catalog.categories.Floors.pressed.emit()
	room.catalog.cards["oak-plank"].pressed.emit()
	stroke(room,Vector2(13.5,2.5),Vector2(13.5,15.5))
	room.catalog.categories.Walls.pressed.emit()
	room.catalog.cards.solid.pressed.emit()
	stroke(room,Vector2(1,2),Vector2(9,2))
	for x in [1,9]:stroke(room,Vector2(x,2),Vector2(x,16))
	room.catalog.cards.garage.pressed.emit()
	stroke(room,Vector2(5,16),Vector2(5,16))
	assert(room.draft.plan.garage.x==1 and room.draft.plan.garage.y==16)
	await commit(room)
	while street.build_site.get("garage",{}).get("y")!=16:await process_frame
	print("Saved extension and first garage door")
	room=await editor()
	assert(room.draft.plan.garage.y==16 and room.draft.plan.cells[4*44+13].surfaceId=="oak-plank")
	room.catalog.cards.solid.pressed.emit()
	for x in [1,9]:stroke(room,Vector2(x,16),Vector2(x,17))
	room.catalog.cards.garage.pressed.emit()
	stroke(room,Vector2(5,17),Vector2(5,17))
	assert(room.draft.plan.garage.y==17)
	await commit(room)
	while street.build_site.get("garage",{}).get("y")!=17:await process_frame
	print("Moved and saved garage door")

func park_car() -> void:
	var home:=street.build_site
	var bay:=Street.garage_slot(home)
	assert(bay.kind=="garage" and street.parking_space(Street.point(bay))==bay)
	var wagon:=Street.point(street.parking)
	walk(Vector2(wagon.x,wagon.y-1.85))
	street.yaw=PI
	street.nearest()
	assert(street.can_board())
	key(KEY_E)
	while street.boarding_deadline:await process_frame
	assert(street.driving and not street.choosing)
	# Begin the backing manoeuvre square to the drive. Check every vehicle
	# step and the actual door/driver exit, including the server response.
	var p:=Street.point(bay)
	var ahead:=Street.forward(bay.yaw)
	street.position_2d=p+ahead*Street.garage_to_road(p,bay.yaw)
	street.yaw=bay.yaw
	street.focused=true
	street.wait_for_neutral=false
	for i in 860:
		var distance:float=(street.position_2d-p).dot(ahead)
		if distance<.05 and absf(street.speed)<.16:
			street.drive(Vector2.ZERO,.1)
			break
		var brake:=street.speed*street.speed/28.
		street.drive(Vector2.UP if distance<=brake+.022 else Vector2.DOWN if absf(street.speed)<2.6 else Vector2.ZERO,.01)
	assert(street.position_2d.distance_to(p)<.08 and absf(street.speed)<.05,"Blocked reversing into home at %s, bay %s"%[street.position_2d,p])
	key(KEY_E)
	street.update_camera(.55)
	street.drive(Vector2.LEFT,.01)
	while street.arrival or street.exit_motion or game.travel.waiting:await process_frame
	assert(not street.driving and street.parking==bay and street.walkable(street.position_2d))
	print("Backed into the garage and stepped out")
	game.queue_free()
	await process_frame
	game=Client.new()
	await boot()
	game.step_outside(home_id,game.bootstrap.character.homeRegionId)
	while not is_instance_valid(game.travel.street):await process_frame
	street=game.travel.street
	assert(street.parking.kind=="garage" and street.parking.placeId==home_id)
	assert(Street.point(street.parking).distance_to(p)<.01)
	var site:Dictionary=street.places.filter(func(s):return s.id==home_id).front()
	assert(site.garage.y==17 and Street.garage_slot(site)==bay)
	print("Reconnected to the exact garage and address")

func revisit() -> void:
	var threshold=game.travel.threshold
	while not threshold.staged or threshold.cursor>=0:await process_frame
	var room=threshold.staged
	assert(room.draft.plan.garage.y==17)
	assert(room.draft.plan.cells[4*44+13].surfaceId=="oak-plank")
	# Expanding moved the original opening two tiles from the deed edge.
	var door:=Vector2i(2,-1-15*44-22)
	assert(room.exits.has(door))
	var gate:Transform2D=street.house_entrances(threshold.candidate)[door]
	var ground:=street.district.get_world_3d()
	var frame:Transform3D=room.room.global_transform
	walk(gate.origin+gate.y*.88)
	street.yaw=-Vector2.UP.angle_to(-gate.y)
	street.pitch=0.
	street.update_camera()
	street.nearest()
	assert(street.nearby.get("id")==home_id and street.walk_through_door(Vector2.UP))
	while game.travel:await process_frame
	var builder=game.career_view.housing_window.builder
	assert(builder.owner_id==game.bootstrap.character.id and builder.session and not builder.touring)
	assert(builder.view==room and room.room.global_transform.is_equal_approx(frame))
	assert(room.room.get_world_3d()==ground)
	assert(room.motion.position.distance_to(Vector2(22.5,15.5))<.02,str(room.motion.position))
	for i in 10:
		if room.advance(.016,Vector2.DOWN):break
	assert(room.exit_door==door)
	builder.exit_to_street()
	while not game.travel:await process_frame
	assert(game.travel.street==street and not street.frozen and street.walkable(street.position_2d))
	assert(street.position_2d.distance_to(gate.origin)<1. and street.parking.kind=="garage")
	print("Revisited the expanded home through the same doorway")

func run() -> void:
	assert(DisplayServer.get_name()=="headless")
	root.unfocusable=true
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	create_timer(55.).timeout.connect(quit.bind(1))
	lot=int(OS.get_environment("RRO_HOUSE_LOT"))
	await boot()
	await buy_house()
	await build()
	await park_car()
	await revisit()
	game.queue_free()
	await create_timer(.18).timeout
	print("Detached house route complete")
	quit()

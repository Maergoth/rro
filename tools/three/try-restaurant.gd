extends SceneTree

class TemporarySession:
	extends RroSessionStore
	func load_token() -> String:return OS.get_environment("RRO_DEMO_TOKEN")
	func save_token(_value: String) -> void:pass
	func clear() -> void:pass

class Demo:
	extends "res://scripts/main.gd"
	func load_server_url() -> String:return OS.get_cmdline_user_args()[0]
	func start_client() -> void:
		api.session_token=store.load_token()
		try_connect()
	func _ready() -> void:
		store=TemporarySession.new()
		super._ready()
		get_window().title="Rush & Revenue   •   Practice restaurant   •   Resets on close"

func _initialize() -> void:
	open_lot.call_deferred()

func open_lot() -> void:
	var game:=Demo.new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var deadline:=Time.get_ticks_msec()+12000
	while game.bootstrap.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	if game.bootstrap.is_empty():
		push_error("Practice server unavailable")
		quit(1)
		return
	if "--market" in OS.get_cmdline_user_args():
		game.get_window().title="Rush & Revenue   •   Property Practice   •   Resets on close"
		game.navigate_to(game.show_found_restaurant)
		game.show_status("Practice only    ·    Try a district, buy a parcel and build    ·    Closing resets this restaurant")
		print("Property practice ready")
		if "--test" in OS.get_cmdline_user_args():await test_market(game)
		return
	game.navigate_to(game.show_my_restaurant)
	while game.current_builder.layout.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	if game.current_builder.layout.is_empty():
		quit(1)
		return
	game.current_site.frame()
	await process_frame
	var iso=game.current_site.iso
	if not iso or not iso.parked.has("fleet"):
		push_error("Practice lot failed to load")
		quit(1)
		return
	game.show_status("Practice funds    ·    Closing resets this restaurant")
	print("Practice restaurant ready")
	if "--test" in OS.get_cmdline_user_args():
		if "--design" in OS.get_cmdline_user_args():
			if not await test_design(game):return
		game.free()
		await process_frame
		quit(0)

func shot(name: String) -> void:
	await process_frame
	await process_frame
	if "--render" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var out:=ProjectSettings.globalize_path("res://").path_join("../../run/models/"+name+".png")
		if root.get_texture().get_image().save_png(out)!=OK:push_error("Could not save property preview")

func test_market(game: Demo) -> void:
	var ui=game.property_market
	var deadline:=Time.get_ticks_msec()+18000
	if not ui or ui.session.plots.size()!=9:fail("Missing plot choices");return
	for b in ui.district.get_children():
		b.button_pressed=true
		b.pressed.emit()
		await process_frame
		if ui.venues.size()!=3 or not ui.buy.disabled:fail("Incorrect district or consent");return
	ui.district.get_child(1).button_pressed=true
	ui.area("Suburbs")
	ui.finance.button_pressed=true
	ui.consent.button_pressed=true
	if ui.buy.disabled:fail("Unable to purchase");return
	ui.site_button.pressed.emit()
	await process_frame
	var dialog=ui.picker
	var locations=dialog.get_child(0)
	if not dialog.visible or not locations.buying:fail("Location picker unavailable");return
	var target:=-1
	for point in locations.town.cells.values():
		if point.forSale and int(point.cell)!=ui.site_index and locations.tiles.has(int(point.cell)):
			target=int(point.cell)
			break
	if target<0:fail("No alternate listed address");return
	locations.tiles[target].pressed.emit()
	await process_frame
	if locations.chosen!=target or locations.opponents.size()!=3 or locations.owner_choice.disabled:fail("No address preview");return
	locations.owner_choice.pressed.emit()
	await process_frame
	if ui.site_index!=target or not ui.buy.disabled:fail("Address must reset consent");return
	ui.consent.button_pressed=true
	var borrowed:int=ui.current.priceCents-ceili(ui.current.priceCents/5.)
	var count:int=ui.current.obstacles.size()
	await shot("market")
	ui.buy.pressed.emit()
	while (not is_instance_valid(game.current_builder) or game.current_builder.layout.is_empty()) and Time.get_ticks_msec()<deadline:await process_frame
	if not is_instance_valid(game.current_site):fail("Did not load owner studio");return
	var site=game.current_site
	await shot("plot")
	if site.plan.is_empty() or site.plan.debtCents!=borrowed or not game.owner_shift.disabled:fail("Wrong owner debt or vacant state");return
	for slot in ["clear","build"]:
		site.rebuild_pins()
		var matches=site.pins.filter(func(hit):return hit.slot==slot)
		if matches.is_empty():fail("Missing "+slot);return
		site.place_ring(matches[0])
		if site.choices[0].locked:fail("Blocked "+slot);return
		site.action_choice(site.choices[0])
		while site.pending and Time.get_ticks_msec()<deadline:await process_frame
		await process_frame
	if site.plan.lot.obstacles.size()!=count-1 or site.plan.width!=8 or game.owner_shift.disabled:fail("Clear or build failed");return
	await shot("plot-built")
	game.owner_shift.pressed.emit()
	while not is_instance_valid(game.travel.street) and Time.get_ticks_msec()<deadline:await process_frame
	if not is_instance_valid(game.travel.street):fail("Could not start work commute");return
	await preload("board-trip.gd").drive(game.travel)
	while is_instance_valid(game.travel) and Time.get_ticks_msec()<deadline:await process_frame
	if not is_instance_valid(game.career_view.team_room):fail("Did not arrive at work");return
	var crew=game.career_view.team_room
	while (not is_instance_valid(crew.open_button) or crew.open_button.disabled) and Time.get_ticks_msec()<deadline:await process_frame
	if not crew.titleholder or not crew.duty_buttons.has("cook") or crew.duty_buttons.has("owner"):fail("Missing cook duty");return
	crew.duty_buttons.cook.pressed.emit()
	crew.open_button.pressed.emit()
	while game.current_shift_id.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	if game.current_shift_id.is_empty() or game.current_role_id!="cook":fail("Owner failed to join");return
	await process_frame
	var board:=preload("res://scripts/crew_board.gd").new()
	game.add_child(board)
	board.open_board(game.api,game.current_restaurant_id)
	while board.busy and Time.get_ticks_msec()<deadline:await process_frame
	while board.pending and Time.get_ticks_msec()<deadline:await process_frame
	if board.grid.get_child_count()<33 or not board.grid.get_child(8).get_children().any(func(b):return b.tooltip_text.contains("River")):fail("Crew or rival missing");return
	await shot("crew")
	if not board.goal.visible or board.position.y+board.size.y>root.get_visible_rect().size.y:
		fail("Crew goal or back button out of view")
		return
	board.hide()
	print("9 plots, affirmative consent, financing, paid clearing, first room, opening service and crew board passed")
	game.realtime.close()
	game.free()
	await process_frame
	quit(0)

func click(site,pos: Vector2,down: bool) -> void:
	var button:=InputEventMouseButton.new()
	button.position=pos
	button.button_index=MOUSE_BUTTON_LEFT
	button.pressed=down
	site._gui_input(button)

func move(site,pos: Vector2) -> void:
	var ev:=InputEventMouseMotion.new()
	ev.position=pos
	site._gui_input(ev)

func pointer(pos: Vector2,stage: String,previous:=Vector2.ZERO) -> void:
	var ev: InputEventMouse
	if stage in ["press","release"]:
		var click_event:=InputEventMouseButton.new()
		click_event.button_index=MOUSE_BUTTON_LEFT
		click_event.pressed=stage=="press"
		ev=click_event
	else:
		var motion:=InputEventMouseMotion.new()
		motion.relative=pos-previous
		ev=motion
	ev.position=pos
	ev.global_position=pos
	ev.button_mask=MOUSE_BUTTON_MASK_LEFT if stage in ["press","drag"] else 0
	root.push_input(ev,true)
	await process_frame

func test_design(game: Demo) -> bool:
	var site=game.current_site
	var catalog=game.current_builder
	var original: int=site.plan.treasuryCents
	site.rebuild_pins()
	await shot("studio")
	if site.pins.any(func(p):return p.slot in ["front","side"]):fail("Unneeded parking fittings");return false
	var bay=site.pins.filter(func(p):return p.slot=="space" and p.ref==2)[0]
	click(site,bay.point,true)
	click(site,bay.point,false)
	await shot("studio-parking")
	if site.choices.size()!=2:fail("Unmarked bay should offer exactly two choices");return false
	site.action_choice(site.choices[1])
	while site.pending:await process_frame
	if site.plan.parking[2].space!="accessible-parking-bay-00":fail("Accessible parking");return false
	if site.plan.treasuryCents!=original-8500:fail("Parking price");return false
	for axis in ["east","south"]:
		site.rebuild_pins()
		var start: Vector2=site.pins.filter(func(p):return p.slot==axis)[0].point
		var delta:=Vector2(3,0) if axis=="east" else Vector2(0,2)
		var finish: Vector2=start+site.grid_pixel(delta)-site.grid_pixel(Vector2.ZERO)
		var funds: int=site.plan.treasuryCents
		click(site,start,true)
		move(site,finish)
		if not site.ok or site.brush!=axis or site.pending or funds!=site.plan.treasuryCents:fail("Local wall preview");return false
		var expected: int=site.price
		await shot("studio-"+axis)
		click(site,finish,false)
		while site.pending:await process_frame
		if funds-site.plan.treasuryCents!=expected:fail("Expansion price");return false
		site.iso.key_input(KEY_E)
		site.frame()
	if site.plan.width!=27 or site.plan.height!=18 or site.plan.connections.size()!=2:fail("Expanded footprint or connecting doors");return false
	site.iso.key_input(KEY_HOME)
	site.frame()
	var funds: int=site.plan.treasuryCents
	site.rebuild_pins()
	var south: Vector2=site.pins.filter(func(p):return p.slot=="south")[0].point
	var end: Vector2=south+site.grid_pixel(Vector2(0,8))-site.grid_pixel(Vector2.ZERO)
	click(site,south,true)
	move(site,end)
	if site.ok or not site.reason.contains("parking"):fail("Blocked expansion should name a bay");return false
	click(site,end,false)
	if site.pending or site.plan.treasuryCents!=funds:fail("Charged for blocked room");return false
	catalog.choose_group("Floors")
	catalog.tiles["floor/quarry-tile"].pressed.emit()
	var a: Vector2=site.grid_pixel(Vector2(2.5,1.5))
	var b: Vector2=site.grid_pixel(Vector2(8.5,3.5))
	click(site,a,true)
	move(site,b)
	await shot("studio-floor")
	click(site,b,false)
	while site.pending:await process_frame
	if site.plan.cells.filter(func(cell):return cell.surfaceId=="quarry-tile").size()!=21:fail("Rectangle flooring");return false
	catalog.choose_group("Walls")
	catalog.tiles["wall/exposed-brick"].pressed.emit()
	a=site.grid_pixel(Vector2(5.5,.01))
	b=site.grid_pixel(Vector2(8.5,.01))
	click(site,a,true)
	move(site,b)
	await shot("studio-wall")
	click(site,b,false)
	while site.pending:await process_frame
	if site.plan.walls.filter(func(w):return w.wallStyleId=="exposed-brick").size()!=4:fail("Wall stroke");return false
	var count: int=site.plan.objects.size()
	catalog.search.text="two-top"
	catalog.refresh()
	catalog.tiles["object/table-two"].pressed.emit()
	a=site.grid_pixel(Vector2(7,2))
	move(site,a)
	await shot("studio-place")
	click(site,a,true)
	while site.pending:await process_frame
	if site.plan.objects.size()!=count+1:fail("Furniture placement");return false
	await process_frame
	var tile: Button=catalog.tiles["object/table-two"]
	var from:=tile.get_global_rect().get_center()
	var to: Vector2=site.global_position+site.grid_pixel(Vector2(7,5))
	await pointer(from,"hover")
	await pointer(from,"press")
	await pointer(from+Vector2(30,0),"drag",from)
	await pointer(to,"drag",from+Vector2(30,0))
	await pointer(to,"release")
	while site.pending:await process_frame
	if site.plan.objects.size()!=count+2:fail("Native catalog drag and drop");return false
	print("3D studio passed: bay, 2-axis drag, doors, blocked expansion, floor rectangle, wall stroke, search, click and drag placement.")
	return true

func fail(message: String) -> void:
	push_error(message)
	quit(1)

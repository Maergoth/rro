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
	if not iso or not iso.parked.has("driver0") or not iso.parked.has("fleet"):
		push_error("Practice lot failed to load")
		quit(1)
		return
	game.show_status("Practice funds    ·    Back for Personal garage or Restaurant supply    ·    Closing resets this restaurant")
	print("Practice restaurant ready")
	if "--test" in OS.get_cmdline_user_args():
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
	var dialog=ui.get_child(-1)
	var locations=dialog.get_child(0)
	if not dialog.visible or not locations.buying:fail("Location picker unavailable");return
	locations.tiles[69].pressed.emit()
	await process_frame
	if locations.chosen!=69 or locations.opponents.size()!=3:fail("No address preview");return
	locations.owner_choice.pressed.emit()
	await process_frame
	if ui.site_index!=69 or not ui.buy.disabled:fail("Address must reset consent");return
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
	while game.current_shift_id.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	if game.current_shift_id.is_empty() or game.current_role_id!="owner":fail("Owner failed to join");return
	await process_frame
	var board:=preload("res://scripts/crew_board.gd").new()
	game.add_child(board)
	board.open_board(game.api,game.current_restaurant_id)
	while board.busy and Time.get_ticks_msec()<deadline:await process_frame
	if board.grid.get_child_count()<33 or not board.grid.get_child(8).text.contains("River"):fail("Crew or rival missing");return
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

func fail(message: String) -> void:
	push_error(message)
	quit(1)

extends SceneTree
## Exercise the paper menu against a local server.
class TestSession:
	extends RroSessionStore
	func load_server_url() -> String:return OS.get_environment("RRO_CAREER_URL")
	func load_token() -> String:return OS.get_environment("RRO_CAREER_TOKEN")
	func save_server_url(_url: String) -> void:pass
	func save_token(_token: String) -> void:pass
	func clear() -> void:pass

class Fixture:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		store=TestSession.new()
		super._ready()
	func load_server_url() -> String:return store.load_server_url()
	func start_client() -> void:
		api.get_json("/v1/bootstrap",func(ok: bool,data: Dictionary,_code: int) -> void:
			if not ok:return
			bootstrap=data
			join_shift(OS.get_cmdline_user_args()[0],"guest","",1))

var screen := Fixture.new()
var stage := "joining the visiting table"
var receipt: Dictionary = {}

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("Guest fixture failed while "+stage+" — "+reason)
	quit(1)

func capture(file: String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join(file))!=OK:
		fail("Could not save "+file)

func click_at(local:Vector2) -> void:
	var pos:Vector2=screen.current_floor.get_global_transform_with_canvas()*local
	var hover:=InputEventMouseMotion.new()
	hover.position=pos
	hover.global_position=pos
	root.push_input(hover,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=pos
		event.global_position=pos
		event.pressed=down
		event.button_index=MOUSE_BUTTON_LEFT
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event,true)

func escape() -> void:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=KEY_ESCAPE
		event.pressed=down
		root.push_input(event,true)
	await process_frame

func push(id:String) -> void:
	stage="choosing "+id
	var menu=screen.guest_orders
	var button:Button=menu.find_child(id,true,false)
	if id.begins_with("Dish_") and not button:
		for i in menu.spreads.size():
			if menu.spreads[i].course!=menu.page:continue
			if not menu.spreads[i].items.any(func(row):return id=="Dish_"+row.id):continue
			menu.step_page(i-menu.spread)
			button=menu.find_child(id,true,false)
			break
	if not is_instance_valid(button) or button.disabled:
		fail("Missing or disabled button "+id)
		return
	while menu.fold_time<1. or menu.lift<.95:await process_frame
	for i in 3:await process_frame
	if menu.scroll.is_ancestor_of(button):
		menu.scroll.ensure_control_visible(button)
		await process_frame
	var index:int=menu.surfaces.find(button.get_viewport())
	var center:=button.get_global_rect().get_center()
	var unit:Vector2=center/Vector2(menu.PAGE_SIZE)-Vector2(.5,.5)
	var world:Vector3=menu.leaves[index].to_global(Vector3(unit.x*menu.LEAF.x,-unit.y*menu.LEAF.y,0.))
	var pos:Vector2=menu.camera.unproject_position(world)/Vector2(menu.camera.get_viewport().size)*menu.size
	if center.distance_to(menu._hit(pos,index))>1.:
		fail("Projected input missed "+id)
		return
	click_at(pos)
	for i in 2:await process_frame

func run() -> void:
	create_timer(56.).timeout.connect(fail.bind("timeout"))
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.api.request_failed.connect(fail)
	screen.realtime.realtime_error.connect(fail)
	while not is_instance_valid(screen.guest_orders) or not screen.realtime.authenticated:await process_frame
	var panel=screen.guest_orders
	await create_timer(1.2).timeout
	var room=screen.current_floor
	var options=screen.guest_controls
	if room.get_global_rect()!=screen.get_global_rect() or options.card.visible:
		return fail("Dining room should fill the window with controls folded away")
	var was_open:bool=panel.raised and panel.available
	if was_open:
		await escape()
		if panel.raised or is_instance_valid(screen.directory_view):return fail("Esc should first lower the book")
	await escape()
	if not is_instance_valid(screen.directory_view) or not room.visits_blocked:return fail("Esc should open the phone")
	var modal=screen.directory_view
	while modal.busy:await process_frame
	await capture("dining-game-menu.png")
	modal.launcher.open_app("options")
	await process_frame
	if not is_instance_valid(screen.video_panel):return fail("Options didn't open")
	await escape()
	if not modal.visible or not room.visits_blocked:return fail("Options must return to the phone")
	for app in ["main","quit"]:
		modal.launcher.open_app(app)
		await process_frame
		if not is_instance_valid(screen.game_menu) or not screen.game_menu.confirm:return fail("Missing leave confirmation")
		await escape()
		if not modal.visible or is_instance_valid(screen.game_menu) or not room.visits_blocked:return fail("Cancel didn't return to the phone")
	modal.close()
	await process_frame
	if is_instance_valid(screen.directory_view) or room.visits_blocked:return fail("Closing the phone should resume dining")
	for button in [options.bar.inventory_button,options.bar.character_button]:
		click_at(button.get_global_rect().get_center())
		await process_frame
		if not is_instance_valid(options.sheet) or not room.visits_blocked:return fail("Guest header did not open "+button.text)
		if button==options.bar.inventory_button:
			while options.sheet.busy:await process_frame
			if not options.sheet.data.has("catalog"):return fail("Guest fishing inventory unavailable")
			options.sheet.page("Fishing")
			await capture("guest-fishing.png")
		elif options.sheet.on_duty:return fail("Guest received shift controls")
		await escape()
		if is_instance_valid(options.sheet) or room.visits_blocked:return fail("Guest input blocked after "+button.text)
	if was_open and not panel.raised:panel.toggle_book()
	click_at(options.trigger.get_global_rect().get_center())
	await process_frame
	if not options.card.visible or not screen.social.people.is_visible_in_tree() or not room.visits_blocked:
		return fail("Missing table controls")
	await capture("dining-options.png")
	if room.get_global_rect()!=screen.get_global_rect():return fail("Controls resized the room")
	await escape()
	if options.card.visible or room.visits_blocked:return fail("Esc should return to dinner")
	click_at(options.trigger.get_global_rect().get_center())
	await process_frame
	if not options.card.visible:return fail("Corner button unavailable")
	click_at(screen.social.people.get_global_rect().get_center())
	await process_frame
	if options.card.visible or not screen.social.visible:return fail("People did not open")
	await escape()
	if screen.social.visible or options.card.visible:return fail("Esc should close People")
	if room.visits_blocked:return fail("Table input still blocked")
	if room.guest_view.key_input(KEY_V) or not room.guest_view.seated:
		fail("Guest should stay at their seat")
		return
	room.iso.refresh_camera()
	if room.iso.lens.projection!=Camera3D.PROJECTION_PERSPECTIVE or room.guest_view.actor.visible:
		fail("Expected a first-person view of the table")
		return
	if not panel.visit.has("serverPresent") or guest_mesh_count(room)!=4:
		fail("Expected server presence, glass, plate, sip hand and sleeve")
		return
	var guest=room.guest_view
	var replace_menu:bool=panel.raised and panel.available
	if replace_menu:panel.toggle_book()
	var phone_key:=InputEventKey.new()
	phone_key.keycode=KEY_P
	phone_key.pressed=true
	root.push_input(phone_key,true)
	await process_frame
	if not is_instance_valid(screen.directory_view):return fail("Phone unavailable at the table (owned %s, menu %s, dialog %s)"%[screen.bootstrap.character.phone,panel.raised,screen.floor_dialog_open()])
	var phone=screen.directory_view
	while phone.busy:await process_frame
	phone.apps.open("camera")
	var seq:int=room.motion.sequence
	var yaw:float=guest.yaw
	phone.apps.turn=Vector2(36,0)
	Input.action_press("move_up")
	await create_timer(.12).timeout
	Input.action_release("move_up")
	if guest.yaw>=yaw or room.motion.sequence!=seq or not guest.seated:return fail("Seated camera must turn in place")
	phone.close()
	guest.key_input(KEY_HOME)
	await process_frame
	if replace_menu and not panel.raised:panel.toggle_book()
	guest.key_input(KEY_R)
	if not guest.attention.wheel.visible:return fail("Call wheel did not open")
	await capture("dining-wave.png")
	await escape()
	if options.card.visible or guest.attention.wheel.visible:return fail("Esc should close just the wheel")
	var rest:Vector3=guest.glass.position
	guest._deliver(guest.glass)
	if guest.glass.position.distance_to(rest)>.08:
		fail("A drink without a carrier should settle in place")
		return
	guest._finish_handoff()
	if guest.glass.position!=rest or guest.handoff:
		fail("Finishing a delivery should restore its table position")
		return
	while not panel.visit.get("takingOrder",false):
		if panel.available or panel.book_key(KEY_M):return fail("Menu opened before the server arrived")
		await process_frame
	if guest.reply.speaker.text!=panel.visit.serverName:return fail("Missing server greeting")
	while panel.lift<.95:await process_frame
	await capture("dining-drinks.png")
	if panel.surfaces.size()!=2 or not panel.binding.visible:return fail("Missing handheld book")
	await push("NextPage")
	if panel.spread!=1 or not panel.turning.visible:return fail("Page did not flip")
	await push("PreviousPage")
	if panel.spread!=0:return fail("Previous page did not return")
	await push("ViewCheck")
	if not panel.find_child("AskCheck",true,false):return fail("Drink check missing direct payment option")
	await push("Page_drink")
	var cash:=int(screen.bootstrap.character.cashCents)
	if "automatic" in OS.get_cmdline_user_args():
		FileAccess.open(OS.get_environment("RRO_GUEST_MARKER")+".expire",FileAccess.WRITE).close()
	else:
		await push("Dish_soda")
		await push("PlaceOrder")
	while panel.pending or panel.visit.stage!="waiting":await process_frame
	if screen.bootstrap.character.cashCents!=panel.visit.balance or cash-panel.visit.lines[0].priceCents!=panel.visit.balance:
		return fail("Order did not debit the wallet exactly once")
	if panel.raised or panel.available or panel.book_key(KEY_M):return fail("Menu reopened during service")
	if not guest.reply.words.text.contains(panel.visit.lines[0].label):return fail("Missing server readback")
	await create_timer(.3).timeout
	await capture("dining-lowered.png")
	if panel.visit.lines[0].delivered:fail("Drink appeared without service")
	FileAccess.open(OS.get_environment("RRO_GUEST_MARKER"),FileAccess.WRITE).close()
	while panel.visit.stage=="waiting":await process_frame
	stage="drinking from the table"
	await create_timer(.75).timeout
	if panel.raised:return fail("Delivery hidden behind menu")
	await capture("dining-glass.png")
	var lens:Camera3D=room.iso.lens
	var center:Vector3=guest.glass.to_global(guest.glass.get_aabb().get_center())
	var pixel:Vector2=lens.unproject_position(center)*room.size/Vector2(lens.get_viewport().size)
	if not Rect2(Vector2.ZERO,room.size).has_point(pixel):return fail("Drink offscreen")
	if not room.guest_sip.hover(pixel):return fail("Cannot reach delivered glass")
	for i in 3:
		click_at(pixel)
		while room.guest_sip.state.get("sips",0)<=i:await process_frame
		if i==0:
			await create_timer(.49).timeout
			await capture("dining-sip.png")
		while room.guest_sip.elapsed>=0.:await process_frame
	if room.guest_sip.frozen_until<=Time.get_ticks_msec() or room.guest_sip.click(pixel):
		return fail("Missing brain freeze or glass still clickable")
	await capture("dining-freeze.png")
	while not panel.available:await process_frame
	panel.book_key(KEY_M)
	await create_timer(.3).timeout
	if panel.visit.stage=="starter":
		await capture("dining-starters.png")
		await push("ViewCheck")
		if not panel.find_child("AskCheck",true,false):return fail("Starter check missing direct payment option")
		await push("Page_starter")
		await push("SkipStarter")
	while panel.visit.stage!="main" or panel.pending or not panel.available:await process_frame
	if not panel.raised:panel.book_key(KEY_M)
	while panel.lift<.95:await process_frame
	if panel._can_order("starter") or panel._can_order("dessert"):return fail("Wrong course available for selection")
	await push("ViewCheck")
	if not panel.find_child("AskCheck",true,false):return fail("Main check forced another menu selection")
	await push("Page_main")
	await capture("dining-entrees.png")
	await push("Dish_special")
	await push("Temp_medium-rare")
	await push("Extra_garlic-butter")
	await push("Side_fries")
	await push("Side_potatoes")
	await push("SideExtra_chives")
	await create_timer(.65).timeout
	await capture("dining-steak.png")
	if room.get_global_rect()!=screen.get_global_rect():return fail("Book resized the room")
	if "automatic" in OS.get_cmdline_user_args():
		panel.deadline=Time.get_ticks_msec()+1400
	else:await push("PlaceOrder")
	while panel.pending or panel.visit.stage!="waiting":await process_frame
	await capture("dining-check.png")
	# Exercise the separate lowered check tab without simulating the stove.
	var receipt_snapshot:Dictionary=screen.latest_snapshot.visit
	screen.latest_snapshot.visit=receipt_snapshot.merged({"stage":"eating","revision":receipt_snapshot.revision+1},true)
	panel.refresh()
	if not panel.book_key(KEY_M) or panel.page!="bill" or not panel.find_child("AskCheck",true,false):
		return fail("Dinner check missing payment option")
	screen.latest_snapshot.visit=receipt_snapshot
	panel._lock()
	stage="taking a bite"
	FileAccess.open(OS.get_environment("RRO_GUEST_MARKER")+".plate",FileAccess.WRITE).close()
	while not room.guest_bite.state:await process_frame
	while guest.handoff:await process_frame
	if panel.raised:panel.toggle_book()
	await create_timer(.55).timeout
	guest._turn(-guest.yaw,-.36)
	await capture("dining-plate.png")
	var at:Vector3=guest.plate.to_global(guest.plate.get_aabb().get_center())
	var plate_px:Vector2=lens.unproject_position(at)*room.size/Vector2(lens.get_viewport().size)
	if not room.guest_bite.hover(plate_px):return fail("Cannot reach dinner")
	click_at(plate_px)
	while room.guest_bite.state.bites<1:await process_frame
	if room.guest_bite.click(plate_px):return fail("Second bite without waiting")
	await create_timer(.51).timeout
	await capture("dining-bite.png")
	await create_timer(1.22).timeout
	stage="walking away"
	guest.key_input(KEY_F)
	while not guest.walking:await process_frame
	if panel.available or guest.seated or room.guest_bite.state:return fail("Seated actions stayed enabled")
	await capture("dining-walk.png")
	stage="returning to the chair"
	while Time.get_ticks_msec()<guest.next_request:await process_frame
	guest.key_input(KEY_F)
	while not guest.seated:await process_frame
	if room.guest_bite.state.bites!=1:return fail("Portion changed on return")
	stage="leaving from the phone"
	var file:=OS.get_environment("RRO_GUEST_MARKER")
	FileAccess.open(file+".leave",FileAccess.WRITE).close()
	while not FileAccess.file_exists(file+".saved"):await process_frame
	if panel.raised and panel.available:await escape()
	await escape()
	if not is_instance_valid(screen.directory_view):return fail("Missing phone")
	while screen.directory_view.busy:await process_frame
	screen.directory_view.launcher.open_app("quit" if "automatic" in OS.get_cmdline_user_args() else "main")
	await process_frame
	var leaving=screen.game_menu
	if not is_instance_valid(leaving) or not leaving.confirm:return fail("Leaving requires confirmation")
	print("Verified delivered drink, starter skip, steak, bite, stand, return and check")
	click_at(leaving.buttons[1].get_global_rect().get_center())
	if "automatic" in OS.get_cmdline_user_args():return
	while not is_instance_valid(screen.title_screen):await process_frame
	if screen.current_shift_id or screen.bootstrap:return fail("Live session leaked into title")
	print("Verified confirmed main menu exit")
	# Release active Ogg packets before shutting down the headless audio driver.
	for player in screen.sound.decks+screen.sound.voices:
		player.stop()
		player.stream=null
	screen.queue_free()
	await process_frame
	await create_timer(.25).timeout
	quit(0)

func guest_mesh_count(room) -> int:
	return room.guest_view.setting.find_children("*","MeshInstance3D",false,false).size()

extends Control
const Bindings=preload("res://scripts/control_bindings.gd")

const CLIENT_VERSION := "0.3.0-alpha.3"
const TapService=preload("res://scripts/tap_service.gd")
const Feedback=preload("res://scripts/player_feedback.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")
const UI=preload("res://scripts/atlas_ui.gd")

var api: RroApiClient
var realtime: RroRealtimeClient
var store := RroSessionStore.new()
var bootstrap: Dictionary = {}
var refreshing_employer:=false
var character_draft
var directory_view
var phone_services
var phone_comms
var roster
var other_names: Array=[]
var sound:=preload("res://scripts/sound.gd").new()
const NowPlaying=preload("res://scripts/now_playing.gd")
var ticker:NowPlaying
var song_revision:=0
var current_shift_id := ""
var current_restaurant_id := ""
var current_role_id := ""
var presence_kind := ""
var guest_restriction := ""
var timed_shift := false
var shift_uses: Dictionary={}
var desktop_career := false
var career_view
var travel
var exterior_window
var title_screen
var game_menu
var video_panel
var notebook: Control
var notepad_store
var server_notices
var quit_waiting_for_notes:=false
var quitting:=false

var latest_snapshot: Dictionary = {}
const RoomLoading=preload("res://scripts/room_loading.gd")
var shift_loading:RoomLoading
var joining_shift:=false
var staff_hub
var current_floor: RestaurantFloor
var current_task_panel: TaskPanel
var prep_strip
var cleanup_marks
var portion_button: Button
var portion_board
var activity_window
var bar_work
var care_window
var menu_window
var guest_orders
var parlor:Control
const GuestControls=preload("res://scripts/guest_controls.gd")
var guest_controls:GuestControls
var social
var visit_note
var wallet_label: Label
var current_builder: BuilderPalette
var treasury_label: Label
var current_site
var plan_bar
var studio_overlay:PanelContainer
var studio_return:Callable
var studio_name:=""
var studio_actions:HBoxContainer
var repay: Button
var owner_shift: Button
var open_new_site:=false
var current_inventory_panel: InventoryPanel
var pending_inventory_catalog: Dictionary = {}
var status_label: Label
var screen_root: Control
var shift_tasks_completed := 0
var shift_start_cash := 0
var shift_start_xp := 0
var car_xp: Dictionary={}
var shift_label: Label
const ShiftBar=preload("res://scripts/shift_bar.gd")
var shift_bar:ShiftBar
var crew_board:AcceptDialog
var door_control:Button
var close_control:Button
var recap: Dictionary={}
var debug_console: Control
var debug_log: RichTextLabel
var debug_visible := false
var fps_counter:Label
const FrameBudget=preload("res://scripts/frame_budget.gd")
var fps_details:FrameBudget
var admin_check_busy:=false
var admin_respawn_ack:=""

func _enter_tree() -> void:
	if not sound.get_parent():add_child(sound)
	if not sound.track_changed.is_connected(track_changed):sound.track_changed.connect(track_changed)

func track_changed(title:String,genre:String) -> void:
	song_revision+=1
	var version:=song_revision
	if is_instance_valid(ticker):ticker.stop()
	if title.is_empty():return
	# The first cue may arrive during room loading, before the HUD exists.
	await get_tree().process_frame
	while is_instance_valid(shift_loading) and version==song_revision:
		await get_tree().process_frame
	if version!=song_revision or is_queued_for_deletion():return
	var header:Label
	if is_instance_valid(shift_bar):
		header=shift_bar.title
	elif is_instance_valid(travel) and is_instance_valid(travel.street):
		header=travel.street.hud.header
	if not is_instance_valid(header) and not is_instance_valid(guest_controls):return
	ticker=NowPlaying.new()
	ticker.display(self,header,title,genre)

func quit_game(code:=0,discard_notes:=false) -> void:
	if is_queued_for_deletion() or quitting or quit_waiting_for_notes:return
	get_tree().call_group("rro_notepads","close")
	if not discard_notes and notepad_store.has_pending():
		quit_waiting_for_notes=true
		var deadline:=Time.get_ticks_msec()+600
		while notepad_store.has_pending() and Time.get_ticks_msec()<deadline:
			await get_tree().create_timer(.1,true,false,true).timeout
		if notepad_store.has_pending():
			var confirm:=ConfirmationDialog.new()
			confirm.title="Notes still unsaved"
			confirm.dialog_text="The server hasn't saved your notes. Keep playing and retry, or quit without the unsaved changes."
			confirm.ok_button_text="Quit without saving"
			confirm.cancel_button_text="Keep playing"
			add_child(confirm)
			confirm.confirmed.connect(func():
				quit_waiting_for_notes=false
				confirm.queue_free()
				quit_game(code,true))
			confirm.canceled.connect(func():
				quit_waiting_for_notes=false
				confirm.queue_free())
			confirm.popup_centered()
			return
		quit_waiting_for_notes=false
	quitting=true
	if code==0 and current_shift_id and not leaving_shift:
		await _clock_out_on_quit()
	# Release the scene first. The mixer needs a few buffers to retire
	# active streams before Godot shuts down the audio server.
	var tree:=get_tree()
	tree.create_timer(.18,true,false,true).timeout.connect(tree.quit.bind(code))
	queue_free()

# The desktop exit is local. Allow one input tick and a short HTTP round
# trip for normal settlement, even if the socket died before clock-in.
func _clock_out_on_quit() -> void:
	var shift:=current_shift_id
	leaving_shift=true
	if is_instance_valid(current_floor):current_floor.set_process(false)
	var start:=Time.get_ticks_msec()
	while realtime.authenticated and realtime.has_inputs() and Time.get_ticks_msec()-start<1200:
		await get_tree().process_frame
	if shift!=current_shift_id:return
	var leave:={"done":false}
	api.request_json("/v1/shifts/%s/leave"%shift,HTTPClient.METHOD_POST,{},func(_ok:bool,_data:Dictionary,_code:int):
		leave.done=true,true)
	while not leave.done and Time.get_ticks_msec()-start<2000:
		await get_tree().process_frame
	if not leave.done:print("Shift clock-out unanswered at desktop exit")

func _ready() -> void:
	Bindings.load_saved()
	get_tree().auto_accept_quit=false
	get_window().close_requested.connect(quit_game)
	get_window().title = "Rush & Revenue Online"
	preload("res://scripts/video_settings.gd").load_display(get_window())
	api = RroApiClient.new()
	api.recover_missing=missing_employer
	api.request_failed.connect(func(_msg: String):sound.play_effect("miss"))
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
	notepad_store=preload("res://scripts/notepad_store.gd").new()
	server_notices=preload("res://scripts/server_notice_overlay.gd").new()
	notepad_store.setup(self)
	api.add_child(notepad_store)
	api.add_child(server_notices)
	server_notices.restart_complete.connect(server_restarted)
	var check_in:=Timer.new()
	check_in.wait_time=10.0
	check_in.autostart=true
	api.add_child(check_in)
	check_in.timeout.connect(admin_check_in)
	api.request_failed.connect(show_status)
	realtime = RroRealtimeClient.new()
	realtime.command_rejected.connect(func(_id: String,_message: String):
		if not RroRealtimeClient.claim_race(_id,_message) and not Feedback.quiet(_id,_message):sound.play_effect("miss"))
	add_child(realtime)
	realtime.snapshot_received.connect(on_realtime_snapshot)
	realtime.command_acknowledged.connect(on_command_ack)
	realtime.command_rejected.connect(func(id: String,msg: String):
		if id.begins_with("move-"):_recover_movement(msg)
		if is_instance_valid(care_window) and care_window.command==id:care_window.reject_offer(msg)
		if is_instance_valid(guest_orders) and guest_orders.pending==id:
			if latest_snapshot.has("visit"):guest_orders.failed(msg)
			else:guest_orders.failed()
		if is_instance_valid(activity_window):activity_window.reject_input(id)
		if not Feedback.quiet(id,msg) and not has_node("ActionBar") and not RroRealtimeClient.claim_race(id,msg):show_status(msg))
	realtime.realtime_error.connect(func(msg: String):
		# An entire batch can be refused without individual command IDs.
		if realtime.connection_started:_recover_movement(msg)
		elif current_shift_id:_shift_link_lost.call_deferred(current_shift_id)
		if is_instance_valid(care_window):care_window.close()
		if is_instance_valid(guest_orders):guest_orders.failed()
		if is_instance_valid(activity_window) and not activity_window.finished:activity_window.close()
		if not has_node("ActionBar"):show_status(msg))
	realtime.shift_closed.connect(shift_ended)
	realtime.account_revoked.connect(admin_sign_out)
	realtime.world_notices.connect(server_notices.receive)
	theme = make_theme()
	api.server_url = load_server_url()
	api.session_token = store.load_token() if store.load_server_url()==api.server_url else ""
	desktop_career = OS.has_environment("RRO_CAREER_TOKEN")
	if desktop_career:
		api.server_url = OS.get_environment("RRO_CAREER_URL")
		api.session_token = OS.get_environment("RRO_CAREER_TOKEN")
	build_debug_console()
	build_fps_counter()
	log_debug("Client v%s started" % CLIENT_VERSION)
	start_client()

func start_client() -> void:
	show_title()

func admin_check_in() -> void:
	if admin_check_busy or api.session_token.is_empty() or is_instance_valid(title_screen):return
	var token:String=api.session_token
	var id:=str(bootstrap.get("character",{}).get("id",""))
	if id.is_empty():
		admin_check_busy=true
		api.request_json("/v1/world/notices",HTTPClient.METHOD_GET,{},func(ok:bool,data:Dictionary,code:int):
			admin_check_busy=false
			if api.session_token!=token:return
			if code in [401,403]:admin_sign_out(str(data.get("error",{}).get("message","Your session ended.")))
			elif ok:server_notices.receive(data),true)
		return
	var location:="Character menus"
	if current_shift_id:location="Restaurant"
	elif is_instance_valid(city):location="Region · "+str(preload("res://scripts/neighborhood.gd").CITIES.get(city.region,city.region))
	elif is_instance_valid(travel):location="District · "+str(travel.region)
	elif car_context:location="Vehicle · "+str(car_context.get("regionId",""))
	elif current_home_id:location="Home"
	admin_check_busy=true
	api.request_json("/v1/character/check-in",HTTPClient.METHOD_POST,{"location":location,"respawnAck":admin_respawn_ack},func(ok:bool,data:Dictionary,code:int):
		admin_check_busy=false
		if api.session_token!=token:return
		if code in [401,403]:
			admin_sign_out(str(data.get("error",{}).get("message","Your session ended. Sign in again.")))
			return
		if not ok or not bootstrap.get("character") or str(bootstrap.character.id)!=id:return
		server_notices.receive(data.get("notices",{}))
		bootstrap.character.cashCents=data.get("cashCents",bootstrap.character.cashCents)
		bootstrap.character.sharedCents=data.get("sharedCents",bootstrap.character.get("sharedCents",0))
		bootstrap.character.skillPoints=data.get("skillPoints",bootstrap.character.skillPoints)
		if not data.get("respawn"):return
		admin_respawn_ack=str(data.respawn)
		force_residence=true
		realtime.close()
		current_shift_id=""
		current_restaurant_id=""
		current_home_id=""
		car_context={}
		recap={}
		latest_snapshot={}
		leaving_shift=false
		clear_screen()
		entering_career=true
		load_bootstrap(),true)

func admin_sign_out(message:String) -> void:
	if api.session_token.is_empty():return
	realtime.close()
	store.clear()
	api.session_token=""
	server_notices.clear()
	bootstrap={}
	current_shift_id=""
	current_restaurant_id=""
	current_home_id=""
	car_context={}
	recap={}
	latest_snapshot={}
	leaving_shift=false
	show_login()
	show_status(message)

func _shift_link_lost(shift:String) -> void:
	if quitting or leaving_shift or current_shift_id!=shift or realtime.connection_started:return
	# Keep the saved login. Play reloads the authoritative return location
	# and resumes the shift if the server still has our place.
	finish_session("title")
	title_screen.retry("Lost the shift connection. Press Play to reconnect.")

func server_restarted() -> void:
	if current_shift_id.is_empty():return
	var outside={"restaurantId":current_restaurant_id,"regionId":latest_snapshot.get("restaurant",{}).get("regionId",bootstrap.character.homeRegionId)}
	realtime.close()
	current_shift_id=""
	current_restaurant_id=""
	latest_snapshot={}
	car_context={}
	current_home_id=""
	recap={}
	leaving_shift=false
	load_bootstrap(false,{},"",outside)

func open_game_menu(restore:=Callable()) -> void:
	if is_instance_valid(game_menu) or is_instance_valid(directory_view) or is_instance_valid(video_panel) or leaving_shift or is_instance_valid(shift_loading):return
	if is_instance_valid(current_floor):
		send_movement(Vector2.ZERO)
		current_floor.visits_blocked=true
		if is_instance_valid(current_floor.floor_hud):current_floor.floor_hud._unlock()
		read_local("phone",func():
			_put_phone_away()
			if restore.is_valid():restore.call(),{},current_floor.iso.lens,_phone_movement)
	elif is_instance_valid(city):
		read_local("phone",restore,{},city.camera)
	elif is_instance_valid(travel) and is_instance_valid(travel.street):
		read_local("phone",restore,{},travel.street.lens,travel.street.photo_input)
	else:read_local("phone",restore)

func system_confirmation(destination:String,restore:Callable) -> void:
	if is_instance_valid(game_menu):return
	game_menu=preload("res://scripts/game_menu.gd").new()
	add_child(game_menu)
	game_menu.setup(self,restore,destination)

func finish_session(destination:String) -> void:
	return_city={}
	city_region=""
	realtime.close()
	current_shift_id=""
	current_restaurant_id=""
	current_role_id=""
	current_home_id=""
	release_block()
	restaurant_curb=null
	recap={}
	car_context={}
	latest_snapshot={}
	sound.set_playlist("")
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	if destination=="quit":quit_game()
	else:show_title()

func show_graphics() -> void:
	if is_instance_valid(video_panel):return
	video_panel = preload("res://scripts/graphics_panel.gd").new()
	add_child(video_panel)
	if is_instance_valid(current_floor):current_floor.visits_blocked=true
	video_panel.dismissed.connect(func():
		video_panel.queue_free()
		video_panel = null
		if is_instance_valid(current_floor):current_floor.visits_blocked=_blocking_panel_open())
	# The title screen owns the sample scene. In play, preserve the camera
	# under the phone, shift or editor so each change is visible in place.
	video_panel.open(false)

func show_title() -> void:
	sound.music("awning")
	clear_screen()
	character_draft=null
	shop_return={}
	other_names=[]
	nav_stack.clear()
	bootstrap = {}
	title_screen = preload("res://scripts/title_screen.gd").new()
	add_child(title_screen)
	title_screen.play_requested.connect(try_connect)
	title_screen.quit_requested.connect(quit_game)
	title_screen.setup(CLIENT_VERSION)
	log_debug("Title menu ready")

func _unhandled_input(event: InputEvent) -> void:
	if OS.has_environment("RRO_DEBUG") and event is InputEventKey and event.pressed and event.keycode == KEY_F12:
		debug_visible = not debug_visible
		debug_console.visible = debug_visible
		get_viewport().set_input_as_handled()

func build_fps_counter() -> void:
	fps_counter=Label.new()
	fps_counter.name="FpsCounter"
	fps_counter.mouse_filter=Control.MOUSE_FILTER_IGNORE
	fps_counter.z_index=110
	fps_counter.add_theme_font_size_override("font_size",14)
	fps_counter.add_theme_color_override("font_color",Color("ebfff2"))
	var skin:=StyleBoxFlat.new()
	skin.bg_color=Color("092736df")
	skin.set_corner_radius_all(7)
	skin.set_content_margin_all(5)
	fps_counter.add_theme_stylebox_override("normal",skin)
	add_child(fps_counter)
	var timer:=Timer.new()
	timer.wait_time=.35
	timer.timeout.connect(refresh_fps)
	fps_counter.add_child(timer)
	timer.start()
	refresh_fps()

func refresh_fps() -> void:
	var settings:Dictionary=preload("res://scripts/video_settings.gd").values
	var mode:Variant=settings.get("show_fps",false)
	var advanced:bool=mode is String and mode=="advanced"
	if advanced and not fps_details:
		fps_details=preload("res://scripts/frame_budget.gd").new()
		fps_counter.add_child(fps_details)
	elif not advanced and fps_details:
		fps_details.free()
		fps_details=null
	fps_counter.visible=advanced or (mode is bool and mode)
	if not fps_counter.visible:return
	var source:SubViewport=preload("res://scripts/video_settings.gd").generation.source
	var generating:bool=is_instance_valid(source) and source.call("get_frame_generation")
	var title:=(" %d rendered FPS " if generating else " %d FPS ")%roundi(Engine.get_frames_per_second())
	if advanced:title+=fps_details.report(self,settings)
	fps_counter.text=title
	fps_counter.reset_size()
	# Menus reserve the upper left for Back.
	fps_counter.position=Vector2(12,57) if is_instance_valid(shift_bar) else Vector2((size.x-fps_counter.size.x)*.5,2)

func build_debug_console() -> void:
	debug_console = PanelContainer.new()
	debug_console.visible = false
	debug_console.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	debug_console.offset_top = -280
	debug_console.z_index = 100
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.88)
	style.set_border_width_all(1)
	style.border_color = Color("3d585c")
	debug_console.add_theme_stylebox_override("panel", style)
	debug_log = RichTextLabel.new()
	debug_log.bbcode_enabled = true
	debug_log.scroll_following = true
	debug_log.selection_enabled = true
	debug_log.add_theme_font_size_override("normal_font_size", 12)
	debug_console.add_child(debug_log)
	add_child(debug_console)

func log_debug(message: String) -> void:
	var timestamp := Time.get_time_string_from_system()
	var line := "[color=#7a8a8c]%s[/color]  %s" % [timestamp, message]
	if is_instance_valid(debug_log):
		debug_log.append_text(line + "\n")
	print(message)

func try_connect() -> void:
	log_debug("Checking server health...")
	var http := HTTPRequest.new()
	add_child(http)
	http.timeout = 3.0
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		http.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			log_debug("[color=#75c5a7]Server online[/color] — protocol rro.v1")
			if api.session_token.is_empty():
				show_login()
			elif is_instance_valid(title_screen):
				show_roster()
			else:
				load_bootstrap()
		else:
			Feedback.record("HTTP health",code,{},result)
			connection_failed()
	)
	var start_error:=http.request(api.server_url.trim_suffix("/") + "/health")
	if start_error != OK:
		Feedback.record("HTTP health",0,{},start_error)
		http.queue_free()
		connection_failed()

func connection_failed() -> void:
	if is_instance_valid(title_screen):
		title_screen.retry("World unavailable. Press Play to retry.")
	else:
		show_login()
		show_status("Server offline — start the server and try again")

func load_server_url() -> String:
	if OS.has_environment("RRO_REMOTE_WORLD"):return OS.get_environment("RRO_REMOTE_WORLD")
	# Check for server.cfg next to the executable (one line: host or host:port)
	var cfg_path := OS.get_executable_path().get_base_dir().path_join("server.cfg")
	if FileAccess.file_exists(cfg_path):
		var line := FileAccess.get_file_as_string(cfg_path).strip_edges()
		if not line.is_empty():
			if not line.begins_with("http"):
				line = "http://" + line
			if line.count(":") < 2:
				line = line + ":8788"
			return line
	# Check command-line --server=address
	for arg in OS.get_cmdline_args():
		if arg.begins_with("--server="):
			var addr := arg.substr(9).strip_edges()
			if not addr.begins_with("http"):
				addr = "http://" + addr
			if addr.count(":") < 2:
				addr = addr + ":8788"
			return addr
	return "http://127.0.0.1:8788"

func make_theme() -> Theme:
	var result := Theme.new()
	result.default_font_size = 15
	result.default_font=preload("res://scripts/atlas_ui.gd").font(610)
	result.set_color("font_color", "Label", Color("e7e5d5"))
	result.set_color("font_color", "Button", Color("e7e5d5"))
	result.set_color("font_hover_color", "Button", Color("ffffff"))
	result.set_color("font_pressed_color", "Button", Color("182024"))
	result.set_color("font_color", "LineEdit", Color("f4f1df"))
	result.set_color("font_color", "OptionButton", Color("f4f1df"))
	result.set_color("font_color", "TabBar", Color("d5d7cb"))
	result.set_constant("outline_size", "Label", 0)
	result.set_constant("separation", "HBoxContainer", 9)
	result.set_constant("separation", "VBoxContainer", 9)
	var button := StyleBoxFlat.new(); button.bg_color = Color("1a5574"); button.border_color = Color("4486a3"); button.set_border_width_all(1); button.set_corner_radius_all(23); button.content_margin_left = 13; button.content_margin_right = 13; button.content_margin_top = 9; button.content_margin_bottom = 9
	var hover := button.duplicate(); hover.bg_color = Color("186e92"); hover.border_color = Color("84e9da")
	var pressed := button.duplicate(); pressed.bg_color = Color("beef69"); pressed.border_color = Color("c8f272")
	result.set_stylebox("normal", "Button", button); result.set_stylebox("hover", "Button", hover); result.set_stylebox("pressed", "Button", pressed); result.set_stylebox("focus", "Button", hover)
	var input := StyleBoxFlat.new(); input.bg_color = Color("103854"); input.border_color = Color("479cb1"); input.set_border_width_all(1); input.set_corner_radius_all(19); input.content_margin_left = 11; input.content_margin_right = 11; input.content_margin_top = 9; input.content_margin_bottom = 9
	result.set_stylebox("normal", "LineEdit", input); result.set_stylebox("focus", "LineEdit", hover)
	for state in ["normal","hover","pressed","focus"]:
		result.set_stylebox(state,"OptionButton",result.get_stylebox(state,"Button"))
	var panel := StyleBoxFlat.new(); panel.bg_color = Color("0f3a59"); panel.border_color = Color("4088ac"); panel.set_border_width_all(1); panel.set_corner_radius_all(27); panel.content_margin_left = 14; panel.content_margin_right = 14; panel.content_margin_top = 14; panel.content_margin_bottom = 14
	result.set_stylebox("panel", "PanelContainer", panel)
	return result

func clear_screen(keep_district:=false) -> void:
	delivery_receipt={}
	restroom_job=""
	game_menu=null
	video_panel=null
	parlor=null
	directory_view=null
	if is_instance_valid(notebook):notebook.close()
	notebook=null
	if not keep_district:retained_city=null
	for child in get_children():
		if child==retained_city:continue
		if child != api and child != realtime and child != debug_console and child != fps_counter and child != sound: child.queue_free()
	screen_root = null
	title_screen = null
	roster=null
	career_view=null
	city=null
	travel=null
	exterior_window=null
	current_editor=null
	car_picker=null
	home_picker=null
	status_label = null
	staff_hub = null
	current_floor = null
	shift_bar=null
	crew_board=null
	social=null
	current_task_panel = null
	prep_strip = null
	cleanup_marks = null
	portion_button = null
	portion_board = null
	activity_window=null
	care_window=null
	menu_window=null
	guest_orders=null
	guest_controls=null
	visit_note=null
	current_builder = null
	current_site=null
	plan_bar=null
	studio_overlay=null
	studio_return=Callable()
	current_inventory_panel = null

func add_background() -> void:
	var background:=preload("res://scripts/career_sky.gd").new()
	background.soft=true
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(background,0)

func show_login() -> void:
	clear_screen(); add_background()
	var composition := Control.new(); composition.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(composition)
	UI.back_button(composition,Rect2(43,24,185,50),show_title,"Back to title")
	var title := Label.new(); title.text = "RUSH & REVENUE\nONLINE"; title.position = Vector2(90, 90); title.add_theme_font_size_override("font_size", 50); title.add_theme_color_override("font_color", Color("efbc54")); composition.add_child(title)
	var subtitle := Label.new(); subtitle.text = "A persistent hospitality world\nCrew a live restaurant. Own every decision."; subtitle.position = Vector2(95, 230); subtitle.add_theme_font_size_override("font_size", 20); subtitle.add_theme_color_override("font_color", Color("80ceb2")); composition.add_child(subtitle)
	var feature := Label.new(); feature.text = "NATIVE V1  ·  SHARED SHIFTS  ·  REAL CALENDAR\n196 ROLE SKILLS  ·  89 MULTI-PHASE ACTIVITIES"; feature.position = Vector2(95, 335); feature.add_theme_font_size_override("font_size", 13); feature.add_theme_color_override("font_color", Color("87999a")); composition.add_child(feature)
	var panel := PanelContainer.new(); panel.custom_minimum_size = Vector2(470, 610); panel.position = Vector2(size.x - 560, 90); panel.set_anchors_preset(Control.PRESET_TOP_RIGHT); panel.offset_left = -560; panel.offset_right = -90; panel.offset_top = 90; panel.offset_bottom = 790; composition.add_child(panel)
	var form := VBoxContainer.new(); panel.add_child(form)
	var heading := Label.new(); heading.text = "Log in"; heading.add_theme_font_size_override("font_size", 26); form.add_child(heading)
	var username := make_field("Username or email", "", false); form.add_child(username)
	var password := make_field("Password", "", true); form.add_child(password)
	var login_button := Button.new(); login_button.text = "Log in"; login_button.custom_minimum_size.y = 48; form.add_child(login_button)
	form.add_child(labeled_rule("NEW PLAYER"))
	var signup_username := make_field("New username", "", false); form.add_child(signup_username)
	var email := make_field("Email", "", false); form.add_child(email)
	var signup_password := make_field("Password (6+ characters)", "", true); form.add_child(signup_password)
	var signup_button := Button.new(); signup_button.text = "Create account"; signup_button.custom_minimum_size.y = 48; form.add_child(signup_button)
	status_label = Label.new(); status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; status_label.add_theme_color_override("font_color", Color("e68472")); form.add_child(status_label)
	var build := Label.new(); build.text = "v%s · rro.v1" % CLIENT_VERSION; build.add_theme_color_override("font_color", Color("687b7d")); form.add_child(build)
	var do_login := func() -> void:
		show_status("Connecting…")
		var credentials:={"login":username.text,"password":password.text}
		password.clear()
		api.post_json("/v1/auth/login", credentials, func(ok: bool, data: Dictionary, _code: int) -> void:
			if ok: accept_session(data)
		)
	var do_signup := func() -> void:
		show_status("Creating account…")
		var credentials:={"username":signup_username.text,"email":email.text,"password":signup_password.text}
		signup_password.clear()
		api.post_json("/v1/auth/signup", credentials, func(ok: bool, data: Dictionary, _code: int) -> void:
			if ok:
				first_character=true
				accept_session(data)
		)
	login_button.pressed.connect(do_login)
	username.text_submitted.connect(func(_t: String) -> void: do_login.call())
	password.text_submitted.connect(func(_t: String) -> void: do_login.call())
	signup_button.pressed.connect(do_signup)
	signup_password.text_submitted.connect(func(_t: String) -> void: do_signup.call())

func make_field(placeholder: String, value: String, secret: bool) -> LineEdit:
	var field := LineEdit.new(); field.placeholder_text = placeholder; field.text = value; field.secret = secret; field.custom_minimum_size.y = 44; return field

func labeled_rule(label: String) -> HBoxContainer:
	var row := HBoxContainer.new(); var left := HSeparator.new(); left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(left); var text := Label.new(); text.text = label; text.add_theme_font_size_override("font_size", 11); text.add_theme_color_override("font_color", Color("819193")); row.add_child(text); var right := HSeparator.new(); right.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(right); return row

func accept_session(data: Dictionary) -> void:
	api.session_token = str(data.get("sessionToken", "")); store.save_server_url(api.server_url); store.save_token(api.session_token); show_roster()

var nav_stack: Array[Callable] = []
var first_character:=false
var current_editor
var car_picker
var home_picker
var open_team_after_home:=false
var entering_career:=true
var force_residence:=false
var car_context:Dictionary={}
var restaurant_curb:RefCounted
var restaurant_block
var current_home_id:=""
var shop_return: Dictionary={}
const SUPPLY_PATH="res://runtime3d/supplier.gd"
const OfficeTerminal=preload("res://scripts/office_terminal.gd")
const CREATOR_PATH="res://runtime3d/fitting.gd"

func release_block() -> void:
	if is_instance_valid(restaurant_block):restaurant_block.queue_free()
	restaurant_block=null

func show_roster() -> void:
	release_block()
	restaurant_curb=null
	entering_career=true
	car_context={}
	current_home_id=""
	api.get_json("/v1/characters",func(ok: bool,listing: Dictionary,code: int):
		if not ok:
			if code in [401,403]:
				store.clear()
				api.session_token=""
				show_login()
			elif is_instance_valid(title_screen):title_screen.retry("Couldn’t load characters. Press Play to retry.")
			else:show_status("Couldn’t load characters.")
			return
		other_names=[]
		if listing.characters.all(func(p):return p.starter and not p.appearance.get("creator")):
			first_character=true
			load_bootstrap()
			return
		clear_screen()
		nav_stack.clear()
		bootstrap={}
		roster=preload("res://scripts/character_list.gd").new()
		add_child(roster)
		roster.setup(self,listing))

func missing_employer(path:String) -> bool:
	var job=bootstrap.get("employment")
	if not job or current_shift_id:return false
	var base:="/v1/restaurants/%s/"%job.restaurantId
	if path not in [base+"wages",base+"shifts",base+"crew"]:return false
	refresh_employer()
	return true

func refresh_employer() -> void:
	if refreshing_employer:return
	refreshing_employer=true
	if is_instance_valid(crew_board):crew_board.hide()
	if is_instance_valid(career_view) and is_instance_valid(career_view.team_room):
		career_view.dismiss()
	load_bootstrap()

func load_bootstrap(new_character:=false, gear: Dictionary={}, world_region:="", outside:Dictionary={}) -> void:
	api.get_json("/v1/bootstrap", func(ok: bool, data: Dictionary, code: int) -> void:
		refreshing_employer=false
		if not ok:
			if code in [401, 403]:
				store.clear(); api.session_token = ""; show_login(); show_status("Session expired. Log in again.")
			elif is_instance_valid(title_screen):
				title_screen.retry("Couldn’t load your career. Press Play to retry.")
			else:
				show_login(); show_status("Could not load the game right now. Your saved session was kept; retry when the server is available.")
			return
		bootstrap = data
		preload("res://scripts/fixture_shadow_store.gd").authorize(data)
		character_draft=preload("res://scripts/character_draft.gd").new(self)
		if new_character:
			if int(data.character.cashCents)<int(data.character.newCharacterFeeCents):
				show_roster()
				return
			character_draft.start_new()
		var character: Dictionary = bootstrap.get("character", {})
		if (first_character or (character.training.starter and not character.appearance.creator)) and ResourceLoader.exists(CREATOR_PATH):
			first_character=false
			show_creator()
		elif character.get("startingCar",{}).get("pending",false) or character.get("movingIn",false):
			choose_starting_car()
		elif character.training.starter or character.chooseTeam:
			show_start_steps()
		elif open_new_site:
			open_new_site=false
			show_home()
			navigate_to(show_my_restaurant)
		elif not character.get("homeRegionId"):
			show_region_select()
		elif outside:
			recap={}
			var arrival:={"restaurantId":outside.restaurantId}
			if outside.get("role") and outside.role!="guest":arrival.report=outside
			open_city(outside.regionId,arrival)
		elif world_region:
			# A home transaction changes the shared wallet, draft and attributes.
			# Return to the same map selection once they have refreshed together.
			show_market_screen()
			for country in data.world.countries:
				for region in country.regions:
					if region.id==world_region:
						career_view.show_nation(country)
						career_view.choose(region)
						return
		elif entering_career:
			entering_career=false
			var location:Dictionary=data.get("returnLocation",{})
			if force_residence and not location.get("bed",false):location={}
			force_residence=false
			if location.get("shiftId"):
				return_city={"region":location.regionId,"restaurantId":location.siteId}
				join_shift(location.shiftId,location.role,str(location.roleId) if location.roleId else "",1,0,
					func(_error):open_city(location.regionId,{"restaurantId":location.siteId}),true)
			elif location.get("kind")=="restaurant":open_city(location.regionId,{"restaurantId":location.siteId})
			elif location.get("bed") and location.get("regionId"):open_city(location.regionId,{"bed":true})
			elif location.get("kind")=="home" and location.get("ownerId")==character.id:enter_residence()
			elif location.get("regionId"):open_city(location.regionId)
			else:enter_residence()
		else:
			show_home()
			if gear and gear.character==character.id:
				navigate_to(show_inventory)
				if is_instance_valid(current_editor) and is_instance_valid(current_editor.guide.loadout):
					current_editor.guide.loadout.reveal_item(gear.role,gear.item)
	)

func choose_starting_car() -> void:
	clear_screen()
	car_picker=preload("res://scripts/starting_car.gd").new()
	add_child(car_picker)
	car_picker.setup(self)

func choose_starting_home() -> void:
	if is_instance_valid(home_picker):return
	home_picker=preload("res://scripts/starting_home.gd").new()
	car_picker.add_child(home_picker)
	home_picker.setup(self)

func show_start_steps() -> void:
	clear_screen()
	career_view=preload("res://scripts/career_view.gd").new()
	add_child(career_view)
	career_view.start_steps(self)

func navigate_to(screen: Callable) -> void:
	nav_stack.push_back(screen)
	screen.call()

func navigate_back() -> void:
	if is_instance_valid(current_site):
		if current_site.pending:
			plan_bar.warn("Wait for the current request to finish.")
			return
		if current_site.plan and current_site.draft.dirty():
			plan_bar.warn("Save or discard your changes before leaving.")
			return
	if is_instance_valid(studio_overlay):
		current_site.suspend()
		studio_overlay.queue_free()
		studio_overlay=null
		current_builder=null
		current_site=null
		plan_bar=null
		current_restaurant_id=""
		var resume:=studio_return
		studio_return=Callable()
		if resume.is_valid():resume.call()
		return
	if nav_stack.size() > 1:
		nav_stack.pop_back()
		nav_stack.back().call()
	else:
		show_home()

func open_notes() -> void:
	if is_instance_valid(notebook):
		notebook.close()
		return
	if is_instance_valid(activity_window) and activity_window.toggle_order_notes():return
	# Keep the paper above full-screen panels.
	var layer:=CanvasLayer.new()
	layer.layer=4
	add_child(layer)
	notebook=preload("res://scripts/server_notepad.gd").new()
	layer.add_child(notebook)
	notebook.setup(self)
	if is_instance_valid(activity_window):activity_window.arrange_notes(notebook)
	if is_instance_valid(current_floor):
		send_movement(Vector2.ZERO)
		current_floor.visits_blocked=true
		if is_instance_valid(current_floor.floor_hud):current_floor.floor_hud._unlock()
	notebook.tree_exiting.connect(func():
		if not layer.is_queued_for_deletion():layer.queue_free()
		if notebook!=null and notebook.get_parent()==layer:
			notebook=null
			if is_instance_valid(current_floor):current_floor.visits_blocked=_blocking_panel_open())

func _input(event: InputEvent) -> void:
	# Handle the shortcut before a focused menu or list can consume it.
	if not (event is InputEventKey and event.pressed and not event.echo and Bindings.code(event) in [KEY_N,KEY_P]):return
	if is_instance_valid(directory_view) or is_instance_valid(video_panel):return
	if is_instance_valid(game_menu) or is_instance_valid(parlor) or not current_shift_id or leaving_shift or is_instance_valid(shift_loading):return
	if presence_kind!="employee" and (Bindings.code(event)!=KEY_P or presence_kind!="guest"):return
	if is_instance_valid(guest_orders) and guest_orders.get("raised"):return
	if event.get_modifiers_mask():return
	var focus:=get_viewport().gui_get_focus_owner()
	if (focus is TextEdit or focus is LineEdit) and focus.editable:return
	if Bindings.code(event)==KEY_P:
		if not floor_dialog_open() and is_instance_valid(current_floor):
			get_viewport().set_input_as_handled()
			shift_phone()
		return
	get_viewport().set_input_as_handled()
	open_notes()

func _unhandled_key_input(event: InputEvent) -> void:
	# Nested screens consume cancel before it reaches this fallback. A held
	# Escape must never dismiss the screen just uncovered by the first press.
	if not event.is_action_pressed("ui_cancel"):return
	if is_instance_valid(travel) or is_instance_valid(exterior_window) or is_instance_valid(directory_view):return
	if is_instance_valid(social) and social.mode:return
	if is_instance_valid(video_panel) or is_instance_valid(title_screen):return
	if is_instance_valid(notebook):
		notebook.close()
	elif has_node("GuestRequests"):
		$GuestRequests.queue_free()
	elif is_instance_valid(portion_board):
		portion_board.close()
	elif is_instance_valid(staff_hub):
		staff_hub.go_back()
	elif is_instance_valid(home_picker):
		home_picker.back()
	elif is_instance_valid(car_picker):
		car_picker.leave()
	elif is_instance_valid(menu_window):
		menu_window.close()
	elif is_instance_valid(care_window):
		care_window.close()
	elif is_instance_valid(bar_work):
		bar_work.close()
	elif is_instance_valid(activity_window):
		activity_window.go_back()
	elif is_instance_valid(prep_strip) and prep_strip.asking:
		prep_strip._cancel()
	elif is_instance_valid(roster):
		roster.leave()
	elif is_instance_valid(current_editor) and current_editor.get("guide"):
		current_editor.guide.back()
	elif is_instance_valid(guest_controls) and not is_instance_valid(shift_loading) and not leaving_shift:
		if guest_controls.card.visible:guest_controls.close()
		elif is_instance_valid(guest_orders) and guest_orders.available and guest_orders.raised:guest_orders.toggle_book()
		else:open_game_menu()
	elif not current_shift_id.is_empty():return
	elif bootstrap.is_empty():
		show_title()
	elif is_instance_valid(current_editor) and bootstrap.character.training.starter:return
	elif is_instance_valid(career_view) and (career_view.sheet or career_view.must_train or career_view.controls.has("back")):
		career_view.back(true)
	elif is_instance_valid(studio_overlay) or nav_stack.size()>1:
		navigate_back()
	else:return
	get_viewport().set_input_as_handled()

func show_region_select() -> void:
	show_market_screen(true)

func show_market_screen(first_home:=false) -> void:
	sound.music("awning")
	clear_screen()
	career_view=preload("res://scripts/career_view.gd").new()
	add_child(career_view)
	career_view.setup(self,"home_region" if first_home else "world")

func set_home_region(region_id: String) -> void:
	api.post_json("/v1/character/set-region", {"regionId": region_id}, func(ok: bool, _data: Dictionary, _code: int) -> void:
		if ok: load_bootstrap()
	)

func enter_residence() -> void:
	var home=bootstrap.get("housing")
	if home and home.get("cityLot"):
		open_city(home.regionId,{"home":true})
	else:open_city(bootstrap.character.homeRegionId,{"home":true})

func leave_residence() -> void:
	open_city(city_region if city_region else bootstrap.character.homeRegionId)

func board_vehicle(region:String,origin:String,slot:Dictionary,vehicle:String) -> void:
	car_context={"regionId":region,"originId":origin,"parking":slot,"vehicle":vehicle}
	show_home()

func show_home(arriving:=false,doorway:=false) -> void:
	sound.music("awning")
	if not bootstrap.character.homeRegionId:
		show_region_select()
		return
	nav_stack.clear()
	nav_stack.push_back(show_home)
	clear_screen(arriving)
	career_view=preload("res://scripts/career_view.gd").new()
	add_child(career_view)
	career_view.setup(self,"home",arriving,doorway)
	if arriving:return
	if shop_return:
		var room:=shop_return
		shop_return={}
		if not room.house or (bootstrap.employment and bootstrap.employment.restaurantId==room.house) or bootstrap.ownedRestaurants.any(func(h):return h.id==room.house):
			career_view.open_team(room.house,room.role,room.hours,room.get("arrived",room.house))
			career_view.team_room.returning_from_shop=true
	elif open_team_after_home:
		open_team_after_home=false
		career_view.open_team()
	if not recap.is_empty():
		if not bootstrap.career.notice:career_view.show_recap(recap)
		recap={}

func crew_button(restaurant_id: String) -> Button:
	var button:=Button.new()
	button.text="Crew & guests"
	button.pressed.connect(func():
		crew_board=preload("res://scripts/crew_board.gd").new()
		add_child(crew_board)
		crew_board.open_board(api,restaurant_id))
	return button

var city
var retained_city
var return_city:Dictionary={}
var city_region:=""

func _process(delta:float) -> void:
	if is_instance_valid(retained_city):retained_city.service.advance(minf(delta,.1),latest_snapshot)

func open_city(region:String,arrival:Dictionary={}) -> void:
	if current_shift_id or not region:return
	city_region=region
	release_block()
	if is_instance_valid(travel):travel.finish(Callable())
	car_context={}
	current_home_id=""
	return_city={}
	var resume:bool=is_instance_valid(retained_city) and retained_city.service.matches(region,arrival.get("restaurantId",""))
	if resume:retained_city.service.return_room()
	clear_screen(resume)
	if resume:
		city=retained_city
		retained_city=null
		city.arrival=arrival
		city.begin()
		return
	city=preload("res://scripts/city_play.gd").new()
	add_child(city)
	city.setup(self,region,arrival)

func choose_trip(destination:Dictionary,_direct:Callable) -> void:
	if current_shift_id:return
	if destination.get("id") and not (bootstrap.character.get("phone",false) or bootstrap.character.get("workTablet",false)):
		show_status("Set routes with a phone or tablet.")
		return
	var arrival:Dictionary={}
	if destination.get("id"):arrival={"destination":destination}
	if is_instance_valid(city) and city.connected and city.region==destination.regionId:
		if arrival:city.route_to(destination)
		return
	open_city(destination.regionId,arrival)

func leave_vehicle() -> void:
	if not car_context:return
	step_outside(car_context.originId,car_context.regionId,car_context.parking)

func step_outside(address:String,region:String,_parked:={},outside=null,_resume:=false,_exit_door:={}) -> void:
	if current_shift_id:return
	if is_instance_valid(outside):outside.queue_free()
	if address and return_city.get("restaurantId")==address and return_city.get("region")==region:
		open_city(region,{"restaurantId":address})
	else:open_city(region)

func exit_home_to_street(_owner_id:String,region_id:String,site_id:="",outside=null,exit_door:={}) -> void:
	step_outside(site_id,region_id,{},outside,false,exit_door)

func exit_restaurant_to_street() -> void:
	if current_shift_id.is_empty() or leaving_shift:return
	request_leave_shift()

func travel_to_work(restaurant_id:String,job_role:String,crew_house:Dictionary={}) -> void:
	if not restaurant_id or is_instance_valid(travel) or current_shift_id:return
	var job=bootstrap.get("employment")
	var destination:Dictionary
	if crew_house and crew_house.id==restaurant_id:
		destination=crew_house
	elif job and job.restaurantId==restaurant_id:
		destination={"name":job.restaurantName,"regionId":job.regionId}
	else:
		for business in bootstrap.ownedRestaurants:
			if business.id==restaurant_id:destination=business
	if not destination:
		refresh_employer()
		return
	# A route sets a destination. Only the host stand can start a shift.
	if not (bootstrap.character.get("phone",false) or bootstrap.character.get("workTablet",false)):
		show_status("Set routes with a phone or tablet.")
		return
	var plan:={"work":restaurant_id,"role":job_role,"crew":not crew_house.is_empty()}
	if is_instance_valid(city) and city.connected and city.region==destination.regionId:
		city.route_to_work(restaurant_id,plan)
	else:open_city(destination.regionId,plan)

func work_at_door(restaurant_id:String,role_id:String,with_crew:=false) -> void:
	car_context={}
	if is_instance_valid(city) and city.service.matches(city.region,restaurant_id):city.service.retain()
	show_home(true)
	career_view.open_team("" if with_crew else restaurant_id,role_id,1,restaurant_id)

func open_address(region:String,id:String,_crossing:Dictionary={}) -> void:
	if id==bootstrap.character.id:enter_residence()
	else:open_city(region,{"destination":{"kind":"home","ownerId":id}})

func clock_in_to_job(employment: Dictionary) -> void:
	travel_to_work(employment.restaurantId,employment.roleId)

func make_shell(section_title: String) -> VBoxContainer:
	clear_screen(); add_background()
	var margin := MarginContainer.new(); margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); margin.add_theme_constant_override("margin_left", 24); margin.add_theme_constant_override("margin_right", 24); margin.add_theme_constant_override("margin_top", 18); margin.add_theme_constant_override("margin_bottom", 18); add_child(margin)
	var root := VBoxContainer.new(); root.size_flags_horizontal = Control.SIZE_EXPAND_FILL; root.size_flags_vertical = Control.SIZE_EXPAND_FILL; margin.add_child(root)
	var top := HBoxContainer.new(); root.add_child(top)
	var back := UI.back_button(top, Rect2(0,0,120,46), navigate_back)
	back.visible = current_shift_id.is_empty()
	var logo := Label.new(); logo.text = "R&R  /  %s" % section_title.to_upper(); logo.add_theme_font_size_override("font_size", 23); logo.add_theme_color_override("font_color", Color("efbc54")); logo.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(logo)
	var character: Dictionary = bootstrap.get("character", {})
	var identity := Label.new(); identity.text = "%s  ·  LV %d  ·  $%.2f" % [character.get("name", "Operator"), int(character.get("level", 1)), float(character.get("cashCents", 0))/100.0]; identity.add_theme_color_override("font_color", Color("83cdb2")); top.add_child(identity)
	wallet_label=identity
	if section_title in ["Restaurant studio","Become an owner"] and can_open_work_shop():
		var store_button:=Button.new()
		store_button.text="Gear shop"
		store_button.tooltip_text="Shop for personal work gear with your own cash"
		store_button.pressed.connect(open_work_shop)
		top.add_child(store_button)
	status_label = Label.new(); status_label.custom_minimum_size.y = 22; status_label.add_theme_color_override("font_color", Color("e78874")); root.add_child(status_label)
	root.add_child(HSeparator.new())
	return root

func show_find_work() -> void:
	if not bootstrap.character.homeRegionId:
		show_region_select()
		return
	if not is_instance_valid(career_view):show_home()
	career_view.open_district(career_view.home,"Back to dashboard")



func join_shift(shift_id: String, kind: String, role_id: String, party_size:=2, expected_hourly_cents:=0, on_rejection:=Callable(), resume:=false) -> void:
	if joining_shift or is_instance_valid(shift_loading):return
	if not RestaurantFloor.IsoRoom.available():
		var message:="The 3D restaurant files are missing. Repair the installation before entering."
		show_status(message)
		if on_rejection.is_valid():on_rejection.call({"error":{"message":message}})
		return
	show_status("Joining...")
	var character: Dictionary = bootstrap.get("character", {})
	shift_start_cash = int(character.get("cashCents", 0))
	shift_start_xp = int(character.get("xp", 0))
	shift_tasks_completed = 0
	var request:={"kind": kind, "roleId": role_id, "partySize": party_size}
	if resume:request.resume=true
	if kind=="employee" and expected_hourly_cents>0:request.expectedHourlyCents=expected_hourly_cents
	joining_shift=true
	api.post_json("/v1/shifts/%s/join" % shift_id, request, func(ok: bool, data: Dictionary, _code: int) -> void:
		joining_shift=false
		if not ok:
			if on_rejection.is_valid():on_rejection.call(data)
			return
		guest_restriction = data.get("guestRestriction","")
		car_context={}
		current_home_id=""
		timed_shift = data.get("timedService",false)
		shift_uses=data.get("uses",{})
		car_xp=data.carXp if data.get("carXp") else {}
		current_shift_id = shift_id; current_restaurant_id = str(data.get("restaurantId", "")); presence_kind = kind; current_role_id = "" if kind=="guest" else str(data.get("roleId",role_id)); latest_snapshot = data.get("snapshot", {})
		_enter_shift(shift_id)
	)

func _enter_shift(shift_id:String) -> void:
	preload("res://scripts/health_strip.gd").sync(self,latest_snapshot)
	if dining_done(latest_snapshot):
		exit_restaurant_to_street()
		return
	if is_instance_valid(travel) and is_instance_valid(travel.dining) and travel.dining.waiting_at_door:
		travel.dining.retain(self)
	if is_instance_valid(city) and city.service.matches(city.region,current_restaurant_id):city.service.retain()
	if is_instance_valid(retained_city) and not retained_city.service.accepts(latest_snapshot):
		retained_city.queue_free()
		retained_city=null
	if is_instance_valid(restaurant_block) and not restaurant_block.matches(current_restaurant_id):release_block()
	if DisplayServer.get_name()=="headless":
		realtime.connect_world(api.server_url,api.session_token)
		realtime.subscribe(shift_id)
		show_shift()
		return
	# The join response includes a complete first room. Keep the cover
	# outside clear_screen() and present it before building any 3D nodes.
	var cover:=RoomLoading.new()
	shift_loading=cover
	get_window().add_child(cover)
	tree_exiting.connect(cover.queue_free,CONNECT_ONE_SHOT)
	# A retained street can still incur an expensive first draw when the
	# room takes over the camera. Settle that view before opening a socket.
	var walk_in:=is_instance_valid(restaurant_block) or is_instance_valid(retained_city)
	if not walk_in:
		cover.display(latest_snapshot.get("restaurant",{}).get("name","Restaurant"))
		for i in 2:await RenderingServer.frame_post_draw
		await get_tree().process_frame
	if shift_id==current_shift_id:
		show_shift()
		var floor_view:=current_floor
		floor_view.visits_blocked=true
		if is_instance_valid(floor_view.iso):await cover.warm(floor_view.iso,walk_in)
		# Wait until polling can resume before authenticating the socket.
		if current_shift_id==shift_id and is_instance_valid(floor_view) and floor_view==current_floor:
			realtime.connect_world(api.server_url,api.session_token)
			realtime.subscribe(shift_id)
			while current_shift_id==shift_id and realtime.connection_started and realtime.awaiting_baseline:
				await get_tree().process_frame
			# Draw the synchronized state before the first playable frame.
			for i in 2:await RenderingServer.frame_post_draw
	shift_loading=null
	cover.hide()
	cover.queue_free()
	if current_shift_id==shift_id and is_instance_valid(current_floor):
		if is_instance_valid(current_floor.iso):current_floor.iso.remove_meta("loading_phase")
		current_floor.visits_blocked=_blocking_panel_open()

func open_kitchen_stock() -> void:
	if not is_instance_valid(current_floor) or current_floor.visits_blocked or is_instance_valid(menu_window):return
	send_movement(Vector2.ZERO)
	current_floor.visits_blocked=true
	menu_window=preload("res://scripts/protein_orders.gd").new()
	add_child(menu_window)
	menu_window.setup(self,current_restaurant_id)
	menu_window.dismissed.connect(func():
		if is_instance_valid(current_floor):current_floor.visits_blocked=false)

func open_menu(house: String) -> void:
	if is_instance_valid(menu_window) or is_instance_valid(activity_window) or is_instance_valid(care_window):return
	var token:=screen_root
	var shift:=current_shift_id
	api.get_json("/v1/restaurants/"+house+"/menu",func(ok: bool, data: Dictionary, _code: int):
		if not ok or shift!=current_shift_id or screen_root!=token or is_instance_valid(menu_window):return
		if is_instance_valid(activity_window) or is_instance_valid(care_window) or is_instance_valid(title_screen):return
		menu_window=load("res://scripts/menu_editor.gd").new()
		add_child(menu_window)
		menu_window.setup(self,house,data))

func show_service_standards() -> void:
	if is_instance_valid(menu_window) or is_instance_valid(activity_window) or is_instance_valid(care_window):return
	if is_instance_valid(current_floor) and current_floor.visits_blocked:return
	menu_window=preload("res://scripts/service_standards.gd").new()
	add_child(menu_window)
	menu_window.setup(self)

func show_guest_care() -> void:
	if current_role_id!="manager" or is_instance_valid(care_window) or is_instance_valid(activity_window):return
	care_window=preload("res://scripts/guest_care.gd").new()
	add_child(care_window)
	care_window.setup(self)

func open_bar(well_id:String) -> void:
	if not is_instance_valid(current_floor) or _blocking_panel_open() or not latest_snapshot.get("bar"):return
	bar_work=preload("res://scripts/bar_work.gd").new()
	add_child(bar_work)
	current_floor.visits_blocked=true
	bar_work.tree_exited.connect(func():
		bar_work=null
		if is_instance_valid(current_floor):current_floor.visits_blocked=_blocking_panel_open(),CONNECT_ONE_SHOT)
	bar_work.setup(self,well_id)

func begin_activity(ticket: Dictionary) -> void:
	if is_instance_valid(bar_work):return
	if is_instance_valid(current_floor) and is_instance_valid(current_floor.floor_hud):
		if not current_floor.floor_hud.can_start(ticket):return
	var packed_glasses:bool=ticket.context.get("drinkOnly",false) and not ticket.context.get("drinkCarried") and (not ticket.context.get("drinkTray") or ticket.phaseIndex>0)
	if latest_snapshot.get("layout",{}).get("walkToWork") and (packed_glasses or (ticket.context.get("cleanLoad") and not ticket.context.get("cleanCarried")) or ticket.context.get("trashBag")):
		realtime.send_command("floor.pickup",current_shift_id,{"taskId":ticket.id})
		return
	if ticket.context.get("panActive"):
		if ticket.claimedByCharacterId!=bootstrap.character.id:
			if is_instance_valid(current_floor.floor_hud):_open_station(ticket)
			return
		if ticket.context.get("panAttended"):
			# A disconnected activity window may leave the stove attended.
			realtime.send_command("kitchen.leave",current_shift_id,{"taskId":ticket.id,"phase":ticket.phaseIndex})
		else:current_floor.request_visit("kitchen")
		return
	if ticket.get("challengeKind")=="sear" and not ticket.claimedByCharacterId and not latest_snapshot.get("kitchen",{}).get("available"):
		show_status("No free burners. Check the kitchen or choose another task.")
		return
	_open_station(ticket)

func reopen_grill(task_id: String,step: int) -> void:
	if current_shift_id.is_empty() or not is_instance_valid(current_floor) or current_floor.visits_blocked:return
	for t in latest_snapshot.get("tasks",[]):
		if t.id!=task_id or int(t.phaseIndex)!=step:continue
		if not t.context.get("panActive"):break
		if is_instance_valid(current_floor.floor_hud) and not current_floor.floor_hud.can_start(t):return
		_open_station(t)
		return
	show_status("That pan is off the heat. Check the kitchen again.")

func open_grill(appliance_id:String) -> void:
	if not is_instance_valid(current_floor) or not is_instance_valid(current_floor.floor_hud):return
	var hud=current_floor.floor_hud
	if hud.stove_in_reach(appliance_id).is_empty():return
	if not hud.can_start({"context":{},"challengeKind":"sear"}):return
	_open_station({"id":"","challengeKind":"sear","ownerRoleId":"cook","label":"Grill","context":{},"applianceId":appliance_id})

func _open_station(ticket: Dictionary) -> void:
	if is_instance_valid(care_window) or is_instance_valid(activity_window) or current_shift_id.is_empty():return
	var started:=Time.get_ticks_usec()
	activity_window=preload("res://scripts/activity_round.gd").new()
	add_child(activity_window)
	var setup_started:=Hitches.record(&"station_mount",started)
	activity_window.setup(self,ticket)
	Hitches.record(&"station_setup",setup_started)
	Hitches.record(&"open_station",started)
	if not is_instance_valid(activity_window):return
	current_floor.visits_blocked=true
	if is_instance_valid(visit_note):visit_note.hide()



var training_button: Button

func open_portions() -> void:
	if not is_instance_valid(current_floor) or current_floor.visits_blocked or not is_instance_valid(portion_button):return
	if latest_snapshot.shift.state!="open" or latest_snapshot.shift.get("closedTraining",false):return
	if not is_instance_valid(current_floor.floor_hud) or not current_floor.floor_hud.station_in_reach("prep"):return
	send_movement(Vector2.ZERO)
	current_floor.visits_blocked=true
	portion_board=preload("res://scripts/portion_board.gd").new()
	add_child(portion_board)
	portion_board.setup(self)

func refresh_portions(snapshot: Dictionary) -> void:
	if not is_instance_valid(portion_button):return
	var units:=0
	for row in snapshot.get("wholeStock",[]):units+=int(row.units)
	for row in snapshot.get("pantry",[]):units+=int(row.whole)
	portion_button.visible=snapshot.shift.state=="open" and not snapshot.shift.get("closedTraining",false) \
		and is_instance_valid(current_floor) and is_instance_valid(current_floor.floor_hud) and current_floor.floor_hud.station_in_reach("prep")
	portion_button.text="Prep ahead  ·  %d"%units if units else "Prep ahead"
	if is_instance_valid(portion_board):portion_board.refresh(snapshot)

func can_train(snapshot:Dictionary) -> bool:
	return snapshot.get("shift",{}).get("state")=="open" and snapshot.get("trainingTables",[]).any(func(t):return t.characterId==bootstrap.character.id)

func open_staff(training: bool) -> void:
	if presence_kind!="employee" or current_shift_id=="" or is_instance_valid(staff_hub) or is_instance_valid(activity_window):return
	if training and not can_train(latest_snapshot):
		show_status(Bindings.hint("Sit at an empty dining table, then press T to practice.") if latest_snapshot.shift.state=="open" else "Training is over for this shift.")
		return
	send_movement(Vector2.ZERO)
	current_floor.set_process(false)
	staff_hub=preload("res://scripts/shift_hub.gd").new()
	add_child(staff_hub)
	staff_hub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	staff_hub.start_hub(self,training)

var local_service: Label
const ServiceClock=preload("res://scripts/regional_clock.gd")

func refresh_service_clock() -> void:
	if not is_instance_valid(local_service):return
	var shift: Dictionary=latest_snapshot.get("shift",{})
	var service: Dictionary=shift.get("service",{})
	local_service.visible=not service.is_empty() and shift.get("state")!="closing" and not shift.get("closedTraining",false)
	if not local_service.visible:return
	ShiftBar.set_time(local_service,ServiceClock.headline(service))
	local_service.tooltip_text=""
	local_service.add_theme_color_override("font_color",Color("ffcc79") if service.rush else Color("a4e7d7"))

func play_parlor(object_id:String,sku:String) -> void:
	if _blocking_panel_open() or not is_instance_valid(current_floor):return
	var floor_view=current_floor
	if floor_view.last_sent_direction!=Vector2.ZERO:send_movement(Vector2.ZERO)
	floor_view.visits_blocked=true
	if is_instance_valid(floor_view.floor_hud):floor_view.floor_hud._unlock()
	parlor=preload("res://scripts/parlor.gd").new()
	add_child(parlor)
	parlor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parlor.closed.connect(func():
		parlor=null
		if is_instance_valid(floor_view) and current_floor==floor_view:
			floor_view.visits_blocked=_blocking_panel_open()
			if is_instance_valid(floor_view.floor_hud) and not floor_view.visits_blocked:floor_view.floor_hud._capture())
	parlor.enter(self,{"shiftId":current_shift_id,"objectId":object_id,"sku":sku})

func _blocking_panel_open(ignore_directory:=false) -> bool:
	if not ignore_directory and is_instance_valid(directory_view):return true
	if is_instance_valid(game_menu) or is_instance_valid(parlor):return true
	if is_instance_valid(shift_loading):return true
	if is_instance_valid(guest_controls) and (is_instance_valid(guest_controls.sheet) or (guest_controls.dining and guest_controls.card.visible)):return true
	if is_instance_valid(bar_work):return true
	return is_instance_valid(notebook) or is_instance_valid(video_panel) or is_instance_valid(staff_hub) or is_instance_valid(activity_window) \
		or is_instance_valid(menu_window) or is_instance_valid(care_window) or is_instance_valid(portion_board) \
		or (is_instance_valid(social) and social.mode!="")

func floor_dialog_open() -> bool:
	if has_node("GuestRequests"):return true
	# These can open between snapshots, before visits_blocked is refreshed.
	return _blocking_panel_open() \
		or (is_instance_valid(crew_board) and crew_board.visible)

func show_shift() -> void:
	sound.set_playlist(str(latest_snapshot.get("restaurant",{}).get("playlist","mix")),realtime.clock_offset if realtime.authenticated else 0)
	sound.music("service")
	sound.play_effect("door_leaf")
	var title := str(latest_snapshot.get("restaurant", {}).get("name", "Live restaurant"))
	var compact:=presence_kind=="employee"
	var dining:=presence_kind=="guest" and latest_snapshot.has("visit")
	var root:VBoxContainer
	var top:Container
	var strip:Container
	clear_screen(true)
	if compact:
		shift_bar=ShiftBar.new()
		add_child(shift_bar)
		shift_bar.setup(self,title)
		root=shift_bar.drawer
		top=shift_bar.row
		strip=shift_bar.actions
		shift_label=shift_bar.clock
		status_label=shift_bar.notice
		local_service=shift_bar.regional
		wallet_label=null
	else:
		guest_controls=GuestControls.new()
		add_child(guest_controls)
		guest_controls.setup(self,title,dining)
		top=guest_controls.actions
		strip=top
		local_service=guest_controls.regional
		wallet_label=guest_controls.wallet
		status_label=guest_controls.notice
		shift_label=null
	refresh_service_clock()
	var action_bar:=preload("res://scripts/action_bar.gd").new()
	add_child(action_bar)
	action_bar.setup(realtime)
	if compact:
		door_control=Button.new()
		door_control.name="ShiftDoor"
		door_control.pressed.connect(func():
			realtime.send_command("shift.door",current_shift_id,{"locked":not latest_snapshot.shift.get("doorLocked",false)}))
		strip.add_child(door_control)
		close_control=Button.new()
		close_control.name="CloseStore"
		close_control.text="Close store"
		close_control.pressed.connect(func():
			realtime.send_command("shift.close",current_shift_id,{}))
		strip.add_child(close_control)
		refresh_door()
	if presence_kind=="employee" and (current_role_id in ["chef","manager"] or latest_snapshot.restaurant.ownerCharacterId==bootstrap.character.id):
		var menu:=Button.new()
		menu.text="Edit menu"
		menu.pressed.connect(open_menu.bind(current_restaurant_id))
		strip.add_child(menu)
	if presence_kind=="employee" and latest_snapshot.restaurant.get("ownerCharacterId")==bootstrap.character.id:
		var terminal:=Button.new()
		terminal.name="OfficeComputer"
		terminal.text="Computer"
		terminal.tooltip_text="Company computer"
		terminal.pressed.connect(func():preload("res://scripts/company_computer.gd").open(self,""))
		strip.add_child(terminal)
	if presence_kind=="employee":
		portion_button=Button.new()
		portion_button.name="PortionMeat"
		portion_button.tooltip_text="See daily prep targets, portion proteins and slice ingredients."
		portion_button.pressed.connect(open_portions)
		strip.add_child(portion_button)
		var guide:=Button.new()
		guide.name="ServiceStandards"
		guide.text="Guide"
		guide.tooltip_text="Service standards and table timings"
		guide.pressed.connect(show_service_standards)
		strip.add_child(guide)
		for label in ["Closet","Training"]:
			var staff_button:=Button.new()
			staff_button.text=label
			staff_button.name=label
			if label=="Training":
				training_button=staff_button
				training_button.visible=can_train(latest_snapshot)
			staff_button.pressed.connect(open_staff.bind(label=="Training"))
			strip.add_child(staff_button)
		strip.add_child(crew_button(current_restaurant_id))
	if presence_kind!="employee" and not dining:
		var leave:=Button.new()
		leave.text="Leave"
		leave.pressed.connect(request_leave_shift)
		strip.add_child(leave)
	if presence_kind=="employee":
		prep_strip=preload("res://scripts/prep_strip.gd").new()
		root.add_child(prep_strip)
		prep_strip.setup(self,latest_snapshot)
	current_floor = RestaurantFloor.new()
	current_floor.visits_blocked=is_instance_valid(shift_loading)
	current_floor.local_id=str(bootstrap.character.id)
	current_floor.set_content(bootstrap.get("content", {}))
	current_floor.set_snapshot(latest_snapshot)
	current_floor.movement_input.connect(send_movement)
	var panel:PanelContainer
	if compact:
		var split:=HSplitContainer.new()
		add_child(split)
		move_child(split,shift_bar.get_index())
		split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		current_floor.custom_minimum_size=Vector2(600,480)
		current_floor.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		split.add_child(current_floor)
		panel=PanelContainer.new()
		panel.custom_minimum_size.x=390
		split.add_child(panel)
	else:
		add_child(current_floor)
		move_child(current_floor,guest_controls.get_index())
		current_floor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var prepared=null
	if is_instance_valid(retained_city):
		prepared=retained_city.service.take(latest_snapshot)
	elif is_instance_valid(restaurant_block) and restaurant_block.matches(current_restaurant_id):
		prepared=restaurant_block.take(latest_snapshot)
	if current_floor.enable_3d(restaurant_curb if restaurant_curb and restaurant_curb.id==current_restaurant_id else null,prepared):
		current_floor.look_input.connect(realtime.send_look)
		realtime.look_received.connect(current_floor.iso.set_look)
	if presence_kind == "employee":
		current_floor.enable_visits(str(bootstrap.character.id))
		cleanup_marks=preload("res://scripts/sanitation.gd").new()
		current_floor.add_child(cleanup_marks)
		cleanup_marks.setup(current_floor,latest_snapshot)
		current_floor.visit_requested.connect(func(spot_id: String):
			if not current_shift_id.is_empty() and not current_floor.visits_blocked:
				realtime.send_command("floor.check",current_shift_id,{"spotId":spot_id}))
		visit_note=preload("res://scripts/visit_note.gd").new()
		current_floor.add_child(visit_note)
		visit_note.setup(self)
		current_task_panel = TaskPanel.new()
		current_task_panel.visual=true
		current_task_panel.activity_started.connect(begin_activity)
		current_task_panel.open_staff_tools.connect(open_staff)
		current_floor.event_selected.connect(func(ticket: String):
			if is_instance_valid(current_floor.floor_hud) and current_floor.floor_hud.open_ticket(ticket):return
			for task in current_task_panel.all_tasks:
				if task.id==ticket and (not task.claimedByCharacterId or task.claimedByCharacterId==bootstrap.character.id):
					current_task_panel.preview_from_floor(task)
					return)
		current_task_panel.care_requested.connect(show_guest_care)
		current_task_panel.cover_requested.connect(func(ticket: String,cancel: bool):
			realtime.send_command("manager.call",current_shift_id,{"taskId":ticket,"cancel":cancel}))
		current_task_panel.bar_skills=preload("res://scripts/bar_tickets.gd").skills(bootstrap.character)
		for ability in bootstrap.character.training.roles:current_task_panel.cover_costs[ability.id]=ability.cover
		current_task_panel.uses=shift_uses
		for node in bootstrap.character.web:
			current_task_panel.primaries[node.key]=node
		current_task_panel.perk_requested.connect(func(ticket: String,perk: String):
			realtime.send_command("task.perk",current_shift_id,{"taskId":ticket,"perk":perk}))
		current_task_panel.rehearsal=true
		panel.add_child(current_task_panel)
		current_task_panel.set_state(latest_snapshot, str(bootstrap.character.id), current_role_id)
		if is_instance_valid(current_floor.iso):
			var hud=preload("res://scripts/floor_hud.gd").new()
			current_floor.floor_hud=hud
			current_floor.add_child(hud)
			hud.shift_toggle=top.get_node("ShiftMenu")
			hud.shift_strip=strip
			hud.setup(self,current_floor,panel)
			refresh_portions(latest_snapshot)
	else:
		current_floor.enable_guest_view()
		if dining:
			current_floor.guest_view.play_requested.connect(play_parlor)
			current_floor.guest_view.attention.requested.connect(func(level:int):
				realtime.send_command("guest.call",current_shift_id,{"partyId":latest_snapshot.visit.partyId,"level":level}))
			current_floor.guest_view.seat_requested.connect(func(payload:Dictionary):
				realtime.send_command("guest.seat",current_shift_id,payload))
			current_floor.bite_requested.connect(func(payload:Dictionary):
				realtime.send_command("guest.bite",current_shift_id,payload))
			current_floor.sip_requested.connect(func(payload:Dictionary):
				realtime.send_command("guest.sip",current_shift_id,payload))
			guest_orders=preload("res://scripts/dining_menu.gd").new()
			current_floor.guest_menu=guest_orders
			current_floor.add_child(guest_orders)
		else:
			guest_orders=preload("res://scripts/guest_orders.gd").new()
			guest_controls.orders_panel().add_child(guest_orders)
		guest_orders.setup(self)
	social=preload("res://scripts/social_panel.gd").new()
	add_child(social)
	social.setup(self,top,Callable() if compact else guest_controls.close)
	if compact:shift_bar.finish(current_floor.floor_hud,social.people)
	else:guest_controls.finish(social.people)
	current_floor.player_selected.connect(social.player_menu)



func duty_clock() -> String:
	var duty:="Guest" if presence_kind!="employee" else current_role_id.capitalize()
	return duty+"    ·    "+shift_clock()

func refresh_door() -> void:
	if not is_instance_valid(door_control):return
	var shift:Dictionary=latest_snapshot.get("shift",{})
	var locked:bool=shift.get("doorLocked",false)
	door_control.visible=shift.get("manualClose",false) and shift.get("canClose",false) and shift.get("state")=="open"
	door_control.text="Unlock door" if locked else "Lock door"
	close_control.visible=door_control.visible and locked

func shift_clock() -> String:
	var shift:Dictionary=latest_snapshot.get("shift",{})
	var now:int=Time.get_ticks_msec()+realtime.clock_offset if realtime.authenticated else int(latest_snapshot.get("serverTime",0))
	var elapsed:=maxi(0,floori((now-int(shift.get("openedAt",now)))/1000.0))
	var clock:="%02d:%02d:%02d"%[floori(elapsed/3600.),floori(elapsed/60.)%60,elapsed%60]
	if is_instance_valid(shift_bar):return clock
	if shift.get("state")=="closing":return clock+"    ·    Closing"
	if shift.get("doorLocked"):return clock+"    ·    Door locked"
	return clock

func _recover_movement(reason:String) -> void:
	if current_shift_id.is_empty() or not is_instance_valid(current_floor):return
	var motion:RestaurantFloor.Movement=current_floor.motion
	if motion.resyncing or motion.pending.is_empty():return
	realtime.discard_motion(current_shift_id)
	motion.resyncing=true
	current_floor.last_sent_direction=Vector2.ZERO
	# Keep raw server text, positions and account IDs out of the log.
	var cause:="batch"
	match reason:
		"Movement sequence out of sync.":cause="sequence"
		"Stand up before returning to live work.":cause="training"
		"You’re at your table.":cause="seated"
	print("Movement resync cause=%s pending=%d confirmed=%d"%[cause,motion.pending.size(),motion.confirmed])

func send_movement(direction: Vector2) -> void:
	if latest_snapshot.has("visit") and not latest_snapshot.visit.get("awayFromTable",false):return
	if current_shift_id.is_empty() or not is_instance_valid(current_floor) or not realtime.connection_started:return
	var motion=current_floor.motion
	if motion.resyncing or motion.pending.size()>=motion.MAX_PENDING:return
	if direction==Vector2.ZERO and current_floor.last_sent_direction==Vector2.ZERO:return
	motion.sample(direction,presence_kind=="employee" and Bindings.held(KEY_SHIFT))
	realtime.queue_motion(current_shift_id,direction,motion.sequence,motion.fast)
	if direction==Vector2.ZERO:current_floor.last_sent_direction=Vector2.ZERO

var delivery_receipt:={}
var restroom_job:=""

func _open_restroom_job() -> void:
	for job in latest_snapshot.get("tasks",[]):
		if job.id!=restroom_job or job.get("claimedByCharacterId")!=bootstrap.character.id or not job.get("challenge"):continue
		restroom_job=""
		_open_station(job)
		return

func _open_delivery() -> void:
	if delivery_receipt.is_empty():return
	for t in latest_snapshot.get("tasks",[]):
		if t.id!=delivery_receipt.taskId:continue
		if t.get("claimedByCharacterId")!=bootstrap.character.id:continue
		if delivery_receipt.get("partyId") and t.get("partyId")!=delivery_receipt.partyId:continue
		var ctx:Dictionary=t.get("context",{})
		if not t.get("partyId"):
			# Brew at the station first. A delivery can also have a challenge
			# before its table arrives, but must wait for the matching party.
			if not delivery_receipt.get("openDrink") or t.get("activityId")!="server-beverage-discovery":continue
			if not ctx.get("freePour") or ctx.get("dispenserId") or not t.get("challenge") or t.challenge.get("kind")!="pour":continue
		if delivery_receipt.get("openMeal") and t.get("phaseIndex")!=1:continue
		# Direct hand pickups skip tray packing. ActivityRound requests their
		# first visual challenge once the server confirms the destination.
		if not t.get("challenge"):
			if not delivery_receipt.get("openDrink") or t.get("phaseIndex")!=1:continue
			if not ctx.get("freePour") or not ctx.get("drinkCarried"):continue
		delivery_receipt={}
		_open_station(t)
		return

func dining_done(snapshot:Dictionary) -> bool:
	return presence_kind=="guest" and snapshot.get("visit",{}).get("stage","") in ["paid","closed"]

func on_realtime_snapshot(snapshot: Dictionary) -> void:
	if str(snapshot.get("shift", {}).get("id", "")) != current_shift_id: return
	var sample:=Time.get_ticks_usec()
	latest_snapshot = snapshot
	preload("res://scripts/health_strip.gd").sync(self,snapshot)
	sound.set_playlist(str(snapshot.get("restaurant",{}).get("playlist","mix")),realtime.clock_offset if realtime.authenticated else 0)
	# Leave from the last seated view. A final party removal would otherwise
	# put the camera back at the lobby while the check was already paid.
	if dining_done(snapshot):
		if is_instance_valid(guest_orders):
			guest_orders.refresh()
			guest_orders.hide()
		exit_restaurant_to_street()
		return
	if is_instance_valid(social):social.sync(snapshot)
	if is_instance_valid(prep_strip):prep_strip.refresh(snapshot)
	if is_instance_valid(cleanup_marks):cleanup_marks.refresh(snapshot)
	if is_instance_valid(training_button):training_button.visible=can_train(snapshot)
	if snapshot.shift.state!="open" and is_instance_valid(menu_window) and menu_window is OfficeTerminal:
		menu_window.close()
	if is_instance_valid(staff_hub) and staff_hub.training_shift and not can_train(snapshot):
		staff_hub.finish_close()
	if presence_kind=="employee":sound.warnings(snapshot,bootstrap.character.id)
	refresh_service_clock()
	if is_instance_valid(shift_label):
		if is_instance_valid(shift_bar):shift_bar.refresh()
		else:shift_label.text=duty_clock()
		refresh_door()
		if snapshot.shift.state=="closing":
			var people: Array=[]
			for p in snapshot.presences:
				if p.kind=="employee":people.append(p.name+" ("+str(p.roleId).capitalize()+")")
			shift_label.add_theme_color_override("font_color",Color("f6c572"))
			shift_label.tooltip_text="Still on duty\n"+"\n".join(people)+"\n$%.2f/min including wages."%[snapshot.cleanup.perMinuteCents/100.]
			var relief: Dictionary=snapshot.cleanup.get("relief",{})
			if relief:
				shift_label.tooltip_text+="\nIf everyone clocks out now\n%d loads   ·   $%.2f for relief + $%.2f for the restaurant."%[relief.batches,relief.crewCents/100.,(relief.extraCents-relief.crewCents)/100.]
	sample=Hitches.record(&"shift_controls",sample)
	var panels_start:=sample
	if is_instance_valid(current_floor):
		current_floor.visits_blocked=_blocking_panel_open()
		current_floor.set_snapshot(snapshot)
		sample=Hitches.record(&"floor_snapshot",sample)
		if is_instance_valid(current_floor.floor_hud):current_floor.floor_hud.refresh(snapshot)
		sample=Hitches.record(&"hud_snapshot",sample)
		panels_start=sample
		refresh_portions(snapshot)
		sample=Hitches.record(&"portion_panel",sample)
		if is_instance_valid(visit_note):
			visit_note.update_state(snapshot)
			sample=Hitches.record(&"visit_note",sample)
	if is_instance_valid(current_task_panel):
		current_task_panel.set_state(snapshot, str(bootstrap.get("character", {}).get("id", "")), current_role_id)
		sample=Hitches.record(&"task_panel",sample)
	if delivery_receipt:_open_delivery()
	if restroom_job:_open_restroom_job()
	if is_instance_valid(activity_window):
		activity_window.snapshot(snapshot.get("tasks",[]))
		sample=Hitches.record(&"activity_window",sample)
	if is_instance_valid(bar_work):
		bar_work.refresh(snapshot)
		sample=Hitches.record(&"bar_panel",sample)
	if is_instance_valid(care_window):
		care_window.refresh()
		sample=Hitches.record(&"care_panel",sample)
	if is_instance_valid(guest_orders):
		# The dining receipt is authoritative for manual orders, automatic
		# choices, and refunds, even when the command acknowledgement lags.
		if snapshot.has("visit") and snapshot.visit.has("balance"):
			var person:Dictionary=bootstrap.character
			if int(person.cashCents)!=int(snapshot.visit.balance):
				person.cashCents=int(snapshot.visit.balance)
				if is_instance_valid(wallet_label):
					wallet_label.text="%s  ·  LV %d  ·  $%.2f"%[person.name,person.level,person.cashCents/100.]
		guest_orders.refresh()
		if is_instance_valid(guest_controls):guest_controls.sync_table(snapshot.get("visit",{}))
		Hitches.record(&"guest_orders",sample)
	Hitches.record(&"activity_panels",panels_start)

func on_command_ack(command_id: String, result: Dictionary) -> void:
	if result.has("recookChoices") and is_instance_valid(current_floor) and is_instance_valid(current_floor.floor_hud):
		current_floor.floor_hud.recook_choices(command_id,result)
	if result.get("keptOnTray"):
		show_status(str(result.message))
	if result.get("tapStarted"):
		var hud=current_floor.floor_hud if is_instance_valid(current_floor) else null
		var taps=hud.picker if is_instance_valid(hud) else null
		if not taps is TapService or (taps.request!=command_id and taps.task!=str(result.taskId)):
			# Escape, focus loss or a quick retry can precede the start receipt.
			realtime.send_command("task.release",current_shift_id,{"taskId":result.taskId})
	if result.get("openDrink") or result.get("openMeal"):
		delivery_receipt=result
		_open_delivery()
	if result.get("restroomService"):
		restroom_job=result.taskId
		_open_restroom_job()
	if result.get("refill") is Dictionary and result.refill.has("paper"):
		show_status("Restocked   ·   Soap +%d   Towels +%d   Paper +%d"%[result.refill.soap,result.refill.towels,result.refill.paper])
	if result.get("released") or result.has("walkingTo") or result.has("checked"):show_status("")
	if result.get("checkedIn"):preload("res://scripts/guest_reply.gd").present(self,result)
	if result.get("discarded") and result.get("canId"):show_status(result.get("message","Tray cleared."))
	if result.get("redirected") or result.get("resolved"):show_status(str(result.message))
	if result.get("cleanCarried"):show_status(result.get("message","Carry the clean dishes to the shelf at the pass."))
	if result.get("bagCarried"):show_status("Take the bag outside to the dumpster.")
	if result.get("bagRemoved"):show_status("Trash taken out.")
	sound.receipt(result)
	if result.has("impact"):
		if is_instance_valid(current_floor):
			current_floor.down_until=maxi(current_floor.down_until,int(result.impact.until)-int(realtime.clock_offset))
	if result.get("drinkCarried") and is_instance_valid(current_task_panel):
		for t in latest_snapshot.tasks:
			if t.id==result.taskId:
				if not t.context.get("freePour"):show_status("Take drinks to "+str(t.context.get("ticketLabel",current_task_panel.table_names.get(t.partyId,"the table")))+".")
				break
	if result.has("calling"):show_status("Cover requested for 20 seconds." if result.calling else "Cover request cleared.")
	if is_instance_valid(care_window) and care_window.command==command_id:care_window.acknowledge(result)
	if is_instance_valid(guest_orders):
		if not latest_snapshot.has("visit") and command_id==guest_orders.pending and result.has("costCents"):
			var person: Dictionary=bootstrap.character
			person.cashCents-=result.costCents
			wallet_label.text="%s  ·  LV %d  ·  $%.2f"%[person.name,person.level,person.cashCents/100.]
		guest_orders.acknowledge(command_id,result)
	if result.has("guestMistake") and is_instance_valid(current_floor):
		var cut:=preload("res://scripts/guest_reaction.gd").new()
		add_child(cut)
		cut.present(self,result.guestMistake)
		if is_instance_valid(activity_window) and activity_window.task_id==result.taskId:activity_window.reaction=cut
	var practicing:bool=is_instance_valid(activity_window) and activity_window.task_id==result.get("taskId") and activity_window.last_seen.get("context",{}).get("practice",false)
	if is_instance_valid(activity_window):activity_window.acknowledge(command_id,result)
	if result.get("growth") and bootstrap.get("character"):
		for key in ["growth","additionalGrowth"]:
			if result.get(key):preload("res://scripts/shift_growth.gd").apply_receipt(bootstrap.character,result[key])
	if result.has("runId") and result.has("growth") and is_instance_valid(current_task_panel):
		var discarded:=int(result.get("discarded",0))
		show_status("%d portions added"%result.get("portions",5-discarded)+("   ·   %d discarded"%discarded if discarded else ""))
	if result.has("uses") and is_instance_valid(current_task_panel):
		current_task_panel.uses=result.uses
		current_task_panel.last_detail=""
		if not current_task_panel.selected_task.is_empty():current_task_panel.select_task(current_task_panel.selected_task)
	if result.has("score"):
		var score := int(result.get("score", 0))
		if result.get("traySpilled"):pass # Tray crash already played on the receipt.
		elif result.has("guestMistake"):sound.play_effect("miss")
		elif result.get("growth",{}).get("rankUp"):sound.play_effect("rank")
		elif practicing and score<55:sound.play_effect("miss")
		elif result.get("completed"):sound.play_effect("complete")
		var grade := "S" if score >= 95 else ("A" if score >= 85 else ("B" if score >= 70 else ("C" if score >= 55 else "F")))
		if bool(result.get("completed", false)): shift_tasks_completed += 1
		log_debug("[TASK] Score %d (%s) — %s" % [score, grade, result.get("outcome", "")])
	elif result.has("message"): show_status(str(result.message))
	elif result.has("error"):show_status(Feedback.record("WS action",500,result.error))

var leaving_shift:=false

func request_leave_shift(destination:="") -> void:
	if destination=="quit":
		quit_game()
		return
	if leaving_shift:return
	if current_shift_id.is_empty():return
	# A final action cannot race the HTTP leave and lose the player's payout.
	var leaving:=current_shift_id
	leaving_shift=true
	if is_instance_valid(current_floor):current_floor.set_process(false)
	var until:=Time.get_ticks_msec()+4000
	while realtime.has_inputs() and Time.get_ticks_msec()<until:
		await get_tree().process_frame
	if leaving!=current_shift_id:
		leaving_shift=false
		return
	api.post_json("/v1/shifts/%s/leave" % current_shift_id, {}, func(ok: bool, data: Dictionary, _code: int) -> void:
		leaving_shift=false
		if leaving!=current_shift_id:return
		if is_instance_valid(current_floor):current_floor.set_process(true)
		if ok:
			if destination:finish_session(destination)
			else:show_shift_summary(false,data.pay if data.get("pay") is Dictionary else {})
		else:
			var reason:String=data.get("error",{}).get("message","Couldn’t leave. Try again.")
			if destination and is_instance_valid(game_menu):game_menu.failed(reason)
			elif is_instance_valid(guest_controls) and guest_controls.dining:guest_controls.checkout_failed(reason)
			else:show_status(reason)
	)

func show_shift_summary(finished:=false,pay: Dictionary={}) -> void:
	if current_shift_id.is_empty():return
	sound.play_effect("credit")
	var shift: Dictionary=latest_snapshot.get("shift",{})
	var review: Dictionary={}
	if presence_kind=="guest" and is_instance_valid(guest_orders):
		for item in latest_snapshot.get("visitorReviews",[]):
			if item.partyId==guest_orders.party_id:review=item
	recap={"shiftId":current_shift_id,"finished":finished,"role":current_role_id if current_role_id!="" else presence_kind,
		"restaurantId":shift.get("restaurantId",current_restaurant_id),"restaurant":latest_snapshot.get("restaurant",{}).get("name","Restaurant"),
		"regionId":latest_snapshot.get("restaurant",{}).get("regionId",bootstrap.character.homeRegionId),
		"closing":shift.get("state")=="closing","cleanup":latest_snapshot.get("cleanup",{}),
		"training":shift.get("closedTraining",false),"review":review,"progress":latest_snapshot.get("rewardProgress",{}),
		"average":latest_snapshot.get("scorecard",{}).get("average"),
		"tasks":shift_tasks_completed,"cash":shift_start_cash,"xp":shift_start_xp,"pay":pay}
	leave_shift_ui()

func shift_ended(id: String) -> void:
	if current_shift_id==id:show_shift_summary(true,realtime.final_pay)

func leave_shift_ui() -> void:
	sound.music("awning")
	sound.set_playlist("")
	realtime.close()
	current_shift_id=""
	current_restaurant_id=""
	latest_snapshot={}
	if recap.get("restaurantId"):
		# Door, clock-out and server-initiated closing all return to the same
		# curb. The district restores the selected vehicle's saved position.
		load_bootstrap(false,{},"",recap)
	else:
		load_bootstrap()

func show_my_restaurant() -> void:
	sound.music("blueprint")
	var owned: Array = bootstrap.get("ownedRestaurants", [])
	if owned.is_empty(): show_found_restaurant(); return
	var restaurant: Dictionary = owned[0]; current_restaurant_id = str(restaurant.get("id", ""))
	setup_studio(make_shell("Restaurant studio"),restaurant)

# Launch the same studio over the current block. The CityPlay instance owns
# the player's position and resumes observing the edited site on close.
func open_city_studio(id:String,on_closed:Callable) -> void:
	var list:Array=bootstrap.get("ownedRestaurants",[]).filter(func(r):return r.id==id)
	if not list or is_instance_valid(studio_overlay):
		on_closed.call()
		return
	current_restaurant_id=id
	studio_return=on_closed
	studio_overlay=PanelContainer.new()
	studio_overlay.name="StreetConstruction"
	add_child(studio_overlay)
	studio_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var skin:=StyleBoxFlat.new()
	skin.bg_color=Color("0c202f")
	skin.set_content_margin_all(14.)
	studio_overlay.add_theme_stylebox_override("panel",skin)
	var root:=VBoxContainer.new()
	studio_overlay.add_child(root)
	var top:=HBoxContainer.new()
	root.add_child(top)
	UI.back_button(top,Rect2(0,0,120,46),navigate_back)
	var title:=Label.new()
	title.text="Restaurant studio"
	title.add_theme_font_size_override("font_size",22)
	top.add_child(title)
	setup_studio(root,list[0])

func setup_studio(root:VBoxContainer,restaurant:Dictionary) -> void:
	studio_name=restaurant.name
	var finances := Label.new(); finances.text = "%s  ·  ★ %.2f  ·  sanitation %d  ·  treasury $%.2f" % [restaurant.get("name", "My restaurant"), float(restaurant.get("rating", 0)), int(restaurant.get("sanitation", 0)), float(restaurant.get("treasuryCents", 0))/100.0]; finances.add_theme_color_override("font_color", Color("80cdb1")); root.add_child(finances)
	treasury_label=finances
	var service_actions := HBoxContainer.new(); root.add_child(service_actions)
	studio_actions=service_actions
	service_actions.visible=not is_instance_valid(studio_overlay)
	owner_shift = Button.new(); owner_shift.text = "Go to work"; owner_shift.custom_minimum_size.y = 48
	owner_shift.pressed.connect(func() -> void:
		if not is_instance_valid(career_view):
			career_view=preload("res://scripts/career_view.gd").new()
			career_view.game=self
			career_view.data=bootstrap
			career_view.home={"id":restaurant.get("regionId",bootstrap.character.homeRegionId)}
			add_child(career_view)
			career_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			career_view.mouse_filter=Control.MOUSE_FILTER_IGNORE
		travel_to_work(current_restaurant_id,"")
	)
	service_actions.add_child(owner_shift)
	service_actions.add_child(crew_button(current_restaurant_id))
	var office:=Button.new()
	office.text="Computer"
	office.pressed.connect(func():preload("res://scripts/company_computer.gd").open(self,""))
	service_actions.add_child(office)
	var exterior_button:=Button.new()
	exterior_button.name="RestaurantExterior"
	exterior_button.text="Exterior"
	exterior_button.tooltip_text="Roof, facade and landscaping"
	exterior_button.pressed.connect(func():
		if is_instance_valid(exterior_window) or floor_dialog_open():return
		exterior_window=preload("res://scripts/exterior_editor.gd").new()
		root.process_mode=Node.PROCESS_MODE_DISABLED
		root.hide()
		add_child(exterior_window)
		exterior_window.closed.connect(func():
			exterior_window=null
			root.process_mode=Node.PROCESS_MODE_INHERIT
			root.show()
			exterior_button.grab_focus())
		exterior_window.setup(self,"restaurant",current_restaurant_id))
	service_actions.add_child(exterior_button)
	if restaurant.get("supplierAvailable",false):
		var setup_stock:=Button.new()
		setup_stock.name="OpeningSupply"
		setup_stock.text="Opening supplies"
		setup_stock.tooltip_text="Purchases arrive immediately before your first shift."
		setup_stock.pressed.connect(open_supplier.bind(true))
		service_actions.add_child(setup_stock)
	var studio:=HBoxContainer.new()
	studio.size_flags_vertical=Control.SIZE_EXPAND_FILL
	studio.add_theme_constant_override("separation",10)
	root.add_child(studio)
	var palette:=PanelContainer.new()
	studio.add_child(palette)
	current_site=preload("res://scripts/site_editor.gd").new()
	if is_instance_valid(city) and city.studio_site:current_site.ground_city=city
	current_site.venue_name=restaurant.name
	current_site.blocked=func():return floor_dialog_open() or is_instance_valid(travel) or (is_instance_valid(career_view) and is_instance_valid(career_view.sheet))
	current_site.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	current_site.custom_minimum_size=Vector2(670,420)
	current_site.edit.connect(handle_build_action)
	current_site.reload_requested.connect(refresh_builder_shop)
	plan_bar=preload("res://scripts/restaurant_plan_bar.gd").new()
	root.add_child(plan_bar)
	plan_bar.setup(current_site)
	current_site.plan_changed.connect(project_plan)
	studio.add_child(current_site)
	current_builder=BuilderPalette.new()
	current_builder.content=bootstrap.content
	current_builder.site=current_site
	current_builder.tool_selected.connect(current_site.pick_tool)
	current_builder.open_supplies.connect(func():
		if current_site.pending or current_site.draft.dirty():plan_bar.warn("Save or discard before ordering supplies.")
		else:open_supplier(true))
	current_builder.refresh_shop.connect(refresh_builder_shop)
	palette.add_child(current_builder)
	var borrow:=Button.new()
	borrow.text="Borrow $1,000   ·   %.1f%% APR"%(bootstrap.career.aprBps/100.)
	borrow.pressed.connect(func():current_site.apply_edit("lot",{"action":"borrow"}))
	service_actions.add_child(borrow)
	repay=Button.new()
	repay.pressed.connect(func():current_site.apply_edit("lot",{"action":"repay"}))
	service_actions.add_child(repay)
	refresh_builder_shop()

func refresh_builder_shop() -> void:
	var studio=current_site
	if not is_instance_valid(studio) or studio.pending or (studio.plan and studio.draft.dirty()):return
	studio.pending=true
	studio.plan_changed.emit()
	api.get_json("/v1/restaurants/%s/layout" % current_restaurant_id, func(ok: bool, data: Dictionary, _code: int) -> void:
		if not is_instance_valid(studio) or current_site!=studio:return
		if ok:update_plan(data)
		else:
			studio.pending=false
			studio.plan_changed.emit()
			plan_bar.warn(data.get("error",{}).get("message","Could not load the plan. Reopen the studio to retry."))
	)

var property_market

func show_found_restaurant() -> void:
	# Browse on the district map. The transaction lives at the street sign.
	show_market_screen()

func handle_build_action(action: String, payload: Dictionary) -> void:
	if current_restaurant_id.is_empty(): return
	match action:
		"draft","parking","lot","expand":api.post_json("/v1/restaurants/%s/layout/%s"%[current_restaurant_id,action],payload,build_response)
		"fitting":api.post_json("/v1/restaurants/%s/layout/objects/%s/fitting"%[current_restaurant_id,payload.id],payload,build_response)
		"sell":api.delete_json("/v1/restaurants/%s/layout/objects/%s"%[current_restaurant_id,payload.id],build_response)
		"repair":repair_selected_builder_object(payload.id)
		_:build_response(false,{"error":{"message":"Update the server to save construction plans."}},409)

func update_plan(data: Dictionary) -> void:
	if not is_instance_valid(current_builder) or not is_instance_valid(current_site):return
	if not current_site.pending and current_site.plan and current_site.draft.dirty():return
	current_site.apply_layout(data,bootstrap.content.furniture,bootstrap.content.construction)

func project_plan() -> void:
	if not is_instance_valid(current_site):return
	var data:Dictionary=current_site.plan
	var locked:bool=current_site.pending or not data or current_site.draft.dirty()
	for control in studio_actions.get_children():
		if control is BaseButton:control.disabled=locked
	if data:
		if not is_same(current_builder.layout,data):current_builder.set_layout(data)
		var ready_for_service:bool=data.width>0 and (not data.has("site") or not data.cells.is_empty()) and data.get("openingChecklist",{}).get("ready",true)
		var closed:bool=bootstrap.opening!=null and not bootstrap.opening.open
		owner_shift.disabled=locked or not ready_for_service or closed
		owner_shift.text="Closed today" if closed else "Go to work" if ready_for_service else "Setup needed"
		owner_shift.tooltip_text="" if ready_for_service else "See Opening checklist"
		repay.disabled=locked or data.debtCents==0
		repay.text="Repay $%.2f"%(minf(100000.,data.debtCents)/100.)
		treasury_label.text="%s    ·    %s    ·    Form %d    Function %d    ·    Treasury $%.2f    ·    Owner debt $%.2f"%[studio_name,data.lot.area,data.lot.form,data.lot.function,data.treasuryCents/100.,data.debtCents/100.]

func build_response(ok: bool, data: Dictionary, _code: int) -> void:
	if ok:sound.play_effect("build")
	if ok and is_instance_valid(current_site):
		update_plan(data.get("layout", data))
		var total: int=data.get("costCents",-data.get("refundCents",0))
		var summary: String="Treasury   ·   −"+current_site.cash(total) if total>0 else "Treasury   ·   +"+current_site.cash(-total) if total<0 else "Layout saved"
		current_site.say(summary)
		plan_bar.message.text=summary
		if not is_instance_valid(studio_overlay):show_status("")
	elif not ok:
		var msg: String=data.get("error",{}).get("message","Could not save layout.")
		if not is_instance_valid(studio_overlay):show_status(msg)
		if is_instance_valid(current_site):
			current_site.pending=false
			current_site.plan_changed.emit()
			plan_bar.warn(msg)
			current_site.say(msg)

func repair_selected_builder_object(id: String) -> void:
	api.post_json("/v1/restaurants/%s/layout/objects/%s/repair" % [current_restaurant_id, id], {}, build_response)

func show_creator() -> void:
	open_studio(CREATOR_PATH)

func open_supplier(initial: bool) -> void:
	if is_instance_valid(menu_window) or is_instance_valid(staff_hub) or is_instance_valid(activity_window):return
	if not initial:
		if not is_instance_valid(current_floor) or current_floor.visits_blocked or latest_snapshot.shift.state!="open":return
		send_movement(Vector2.ZERO)
		current_floor.visits_blocked=true
	menu_window=OfficeTerminal.new()
	add_child(menu_window)
	menu_window.setup(self,current_restaurant_id,initial)

func open_studio(path: String, garage:=false, loadout:=false) -> void:
	sound.music("blueprint")
	clear_screen()
	mount_studio(self,path,garage,loadout)

func shift_phone() -> void:
	if not is_instance_valid(current_floor) or leaving_shift or floor_dialog_open():return
	if not bootstrap.character.get("phone",false):
		show_status("Buy a phone or tablet through the newspaper at home.")
		return
	send_movement(Vector2.ZERO)
	current_floor.visits_blocked=true
	if is_instance_valid(current_floor.floor_hud):current_floor.floor_hud._unlock()
	read_local("phone",_put_phone_away,{},current_floor.iso.lens,_phone_movement)

func _phone_movement(turn:Vector2,walk:Vector2,dt:float) -> void:
	if not is_instance_valid(current_floor) or leaving_shift:return
	if _blocking_panel_open(true) or has_node("GuestRequests"):current_floor.stop_walking()
	else:current_floor.photo_input(turn,walk,dt)

func _put_phone_away() -> void:
	if is_instance_valid(current_floor):current_floor.visits_blocked=_blocking_panel_open()

func read_local(channel:String,resume:Callable,employer:Dictionary={},lens:Camera3D=null,camera_controls:=Callable()) -> void:
	if is_instance_valid(directory_view):return
	if channel=="phone":
		get_viewport().gui_release_focus()
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	directory_view=preload("res://scripts/local_directory.gd").new()
	directory_view.camera_controls=camera_controls
	add_child(directory_view)
	directory_view.setup(self,channel,resume,employer,lens)

func mount_studio(parent:Node,path:String,garage:bool,loadout:bool) -> void:
	var canvas:=preload("res://scripts/studio_canvas.gd").new()
	parent.add_child(canvas)
	var view:=SubViewport.new()
	view.own_world_3d=true
	view.gui_embed_subwindows=true
	canvas.mount(view)
	var editor=load(path).new()
	current_editor=editor
	if path==CREATOR_PATH:
		editor.first_setup=bootstrap.character.training.starter
		editor.guide=preload("res://scripts/creator.gd").new()
		editor.guide.checkout=character_draft
		editor.guide.inventory_entry=loadout
		editor.guide.leave.connect(show_title if parent==self else directory_view.end_shop)
		editor.guide.graphics_requested.connect(show_graphics)
		view.transparent_bg=true
		var sky:=preload("res://scripts/career_sky.gd").new()
		sky.fitting=true
		editor.guide.sky=sky
		parent.add_child(sky)
		sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		parent.move_child(sky,canvas.get_index())
	if garage:editor.garage=true
	editor.api=api
	editor.session=bootstrap
	editor.finished.connect(load_bootstrap if parent==self else directory_view.end_shop)
	view.add_child(editor)

func can_open_work_shop() -> bool:
	var person: Dictionary=bootstrap.get("character",{})
	return current_shift_id.is_empty() and not bootstrap.get("inventory",{}).get("clockedIn",false) \
		and not person.get("training",{}).get("starter",true) and not person.get("styleShop",{}).get("pending",false)

func open_work_shop(room: Dictionary={}) -> void:
	if not can_open_work_shop():return
	shop_return=room
	navigate_to(show_inventory)
	if is_instance_valid(current_editor) and is_instance_valid(current_editor.guide.loadout):
		var gear=current_editor.guide.loadout
		if room:gear.reveal_item(room.role,"")
		else:gear.open_gear("")

func show_inventory() -> void:
	if bootstrap.character.has("styleShop") and ResourceLoader.exists(CREATOR_PATH):
		open_studio(CREATOR_PATH,false,true)
		return
	var root := make_shell("Role Inventory")
	current_inventory_panel = InventoryPanel.new()
	current_inventory_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	current_inventory_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	current_inventory_panel.action_requested.connect(handle_inventory_action)
	root.add_child(current_inventory_panel)
	refresh_inventory_screen()

func refresh_inventory_screen() -> void:
	if not is_instance_valid(current_inventory_panel): return
	show_status("Loading persistent inventory…")
	api.get_json("/v1/character/inventory/catalog", accept_inventory_catalog)

func accept_inventory_catalog(ok: bool, data: Dictionary, _code: int) -> void:
	if not ok: return
	pending_inventory_catalog = data
	api.get_json("/v1/character/inventory", accept_inventory_state)

func accept_inventory_state(ok: bool, data: Dictionary, _code: int) -> void:
	if not ok or not is_instance_valid(current_inventory_panel): return
	bootstrap["inventory"] = data
	bootstrap.character.cashCents=data.cashCents
	var preferred_role: String = current_inventory_panel.selected_role_id
	if preferred_role.is_empty(): preferred_role = str(bootstrap.get("character", {}).get("activeRoleId", "host-busser"))
	current_inventory_panel.set_data(pending_inventory_catalog, data, preferred_role)
	show_status("")

func handle_inventory_action(action: String, payload: Dictionary) -> void:
	var endpoints := {
		"purchase": "/v1/character/inventory/purchase",
		"equip": "/v1/character/inventory/equip",
		"unequip": "/v1/character/inventory/unequip",
		"use": "/v1/character/inventory/use"
	}
	var endpoint := str(endpoints.get(action, ""))
	if endpoint.is_empty(): return
	show_status("Updating inventory…")
	api.post_json(endpoint, payload, accept_inventory_action)

func accept_inventory_action(ok: bool, _data: Dictionary, _code: int) -> void:
	if ok:show_status("Inventory updated.")
	if ok or _code==409:refresh_inventory_screen()

func show_character() -> void:
	show_creator()

func show_skills() -> void:
	if is_instance_valid(career_view):career_view.open_training()

func log_out() -> void:
	api.post_json("/v1/auth/logout", {}, func(_ok: bool, _data: Dictionary, _code: int) -> void:
		realtime.close(); store.clear(); api.session_token = ""; bootstrap = {}; server_notices.clear(); show_login()
	)

func show_status(message: String) -> void:
	if is_instance_valid(status_label):
		status_label.text=message
		if is_instance_valid(shift_label) and presence_kind=="employee":
			var notice:=status_label
			notice.visible=not message.is_empty()
			var stamp:=Time.get_ticks_usec()
			notice.set_meta("stamp",stamp)
			# Leaving the shift also destroys the notice and its pending timeout.
			var timer:=notice.create_tween()
			timer.tween_interval(3.)
			timer.tween_callback(func():
				if notice.get_meta("stamp")==stamp:notice.hide())
	if is_instance_valid(career_view) and is_instance_valid(career_view.team_room) and is_instance_valid(career_view.team_room.feedback):
		career_view.team_room.feedback.text=message

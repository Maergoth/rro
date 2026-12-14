extends Control

const CLIENT_VERSION := "1.0.0-alpha.2"

var api: RroApiClient
var realtime: RroRealtimeClient
var store := RroSessionStore.new()
var bootstrap: Dictionary = {}
var character_draft
var roster
var other_names: Array=[]
var sound:=preload("res://scripts/sound.gd").new()
var current_shift_id := ""
var current_restaurant_id := ""
var current_role_id := ""
var presence_kind := ""
var guest_restriction := ""
var timed_shift := false
var shift_uses: Dictionary={}
var desktop_career := false
var career_view
var title_screen
var video_panel

var latest_snapshot: Dictionary = {}
var staff_hub
var current_floor: RestaurantFloor
var current_task_panel: TaskPanel
var prep_strip
var sanitation_button
var portion_button: Button
var portion_board
var egg_timer
var activity_window
var care_window
var menu_window
var guest_orders
var social
var visit_note
var wallet_label: Label
var current_builder: BuilderPalette
var treasury_label: Label
var current_site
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
var fps_counter: Label

func _enter_tree() -> void:
	if not sound.get_parent():add_child(sound)

func _ready() -> void:
	get_window().title = "Rush & Revenue Online"
	preload("res://scripts/video_settings.gd").load_display(get_window())
	api = RroApiClient.new()
	api.request_failed.connect(func(_msg: String):sound.play_effect("miss"))
	add_child(api)
	api.request_failed.connect(func(msg: String) -> void: show_status(msg); log_debug("[API] " + msg))
	realtime = RroRealtimeClient.new()
	realtime.command_rejected.connect(func(_id: String,_message: String):
		if not RroRealtimeClient.claim_race(_id,_message) and _message!="Regain your footing first.":sound.play_effect("miss"))
	add_child(realtime)
	realtime.snapshot_received.connect(on_realtime_snapshot)
	realtime.command_acknowledged.connect(on_command_ack)
	realtime.command_rejected.connect(func(id: String,msg: String):
		if is_instance_valid(care_window) and care_window.command==id:care_window.reject_offer(msg)
		if is_instance_valid(guest_orders) and guest_orders.pending==id:
			if latest_snapshot.has("visit"):guest_orders.failed(msg)
			else:guest_orders.failed()
		if is_instance_valid(activity_window):activity_window.reject_input(id)
		if not RroRealtimeClient.claim_race(id,msg):show_status(msg)
		log_debug("[WS] "+msg))
	realtime.realtime_error.connect(func(msg: String):
		if is_instance_valid(care_window):care_window.close()
		if is_instance_valid(guest_orders):guest_orders.failed()
		if is_instance_valid(activity_window) and not activity_window.finished:activity_window.close()
		show_status(msg)
		log_debug("[WS] " + msg))
	realtime.shift_closed.connect(shift_ended)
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
	log_debug("Server: %s" % api.server_url)
	start_client()

func start_client() -> void:
	show_title()

func show_graphics() -> void:
	if is_instance_valid(video_panel):return
	video_panel = preload("res://scripts/graphics_panel.gd").new()
	add_child(video_panel)
	if is_instance_valid(current_floor):current_floor.visits_blocked=true
	video_panel.dismissed.connect(func():
		video_panel.queue_free()
		video_panel = null
		if is_instance_valid(current_floor):current_floor.visits_blocked=_blocking_panel_open())
	# Use the live restaurant as the preview while on duty.
	video_panel.open(not is_instance_valid(current_editor) and not is_instance_valid(current_floor))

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
	title_screen.setup(CLIENT_VERSION)
	log_debug("Title menu ready")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F12:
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
	fps_counter.visible=preload("res://scripts/video_settings.gd").values.get("show_fps",false)
	if not fps_counter.visible:return
	fps_counter.position=Vector2(12,57 if is_instance_valid(shift_bar) else 8)
	fps_counter.text=" %d FPS "%roundi(Engine.get_frames_per_second())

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
			var err := "result=%d code=%d" % [result, code]
			log_debug("[color=#e68472]Server unreachable[/color] (%s)" % err)
			connection_failed()
	)
	if http.request(api.server_url.trim_suffix("/") + "/health") != OK:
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

func clear_screen() -> void:
	for child in get_children():
		if child != api and child != realtime and child != debug_console and child != fps_counter and child != sound: child.queue_free()
	screen_root = null
	title_screen = null
	roster=null
	career_view=null
	current_editor=null
	car_picker=null
	status_label = null
	staff_hub = null
	current_floor = null
	shift_bar=null
	crew_board=null
	social=null
	current_task_panel = null
	prep_strip = null
	sanitation_button = null
	portion_button = null
	portion_board = null
	egg_timer = null
	activity_window=null
	care_window=null
	menu_window=null
	guest_orders=null
	visit_note=null
	current_builder = null
	current_site=null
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
	var display_name := make_field("Character name", "", false); form.add_child(display_name)
	var signup_password := make_field("Password (6+ characters)", "", true); form.add_child(signup_password)
	var signup_button := Button.new(); signup_button.text = "Create account and character"; signup_button.custom_minimum_size.y = 48; form.add_child(signup_button)
	status_label = Label.new(); status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; status_label.add_theme_color_override("font_color", Color("e68472")); form.add_child(status_label)
	var build := Label.new(); build.text = "v%s · rro.v1" % CLIENT_VERSION; build.add_theme_color_override("font_color", Color("687b7d")); form.add_child(build)
	var do_login := func() -> void:
		show_status("Connecting…")
		api.post_json("/v1/auth/login", {"login": username.text, "password": password.text}, func(ok: bool, data: Dictionary, _code: int) -> void:
			if ok: accept_session(data)
		)
	var do_signup := func() -> void:
		show_status("Creating account…")
		api.post_json("/v1/auth/signup", {"username": signup_username.text, "email": email.text, "displayName": display_name.text, "password": signup_password.text}, func(ok: bool, data: Dictionary, _code: int) -> void:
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
var open_team_after_home:=false
var shop_return: Dictionary={}
const SUPPLY_PATH="res://runtime3d/supplier.gd"
const OfficeTerminal=preload("res://scripts/office_terminal.gd")
const CREATOR_PATH="res://runtime3d/fitting.gd"

func show_roster() -> void:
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
		if listing.characters.size()==1 and listing.characters[0].starter and not listing.characters[0].appearance.get("creator"):
			load_bootstrap()
			return
		clear_screen()
		nav_stack.clear()
		bootstrap={}
		roster=preload("res://scripts/character_list.gd").new()
		add_child(roster)
		roster.setup(self,listing))

func load_bootstrap(new_character:=false, gear: Dictionary={}) -> void:
	api.get_json("/v1/bootstrap", func(ok: bool, data: Dictionary, code: int) -> void:
		if not ok:
			if code in [401, 403]:
				store.clear(); api.session_token = ""; show_login(); show_status("Session expired. Log in again.")
			elif is_instance_valid(title_screen):
				title_screen.retry("Couldn’t load your career. Press Play to retry.")
			else:
				show_login(); show_status("Could not load the game right now. Your saved session was kept; retry when the server is available.")
			return
		bootstrap = data
		character_draft=preload("res://scripts/character_draft.gd").new(self)
		if new_character:character_draft.start_new()
		var character: Dictionary = bootstrap.get("character", {})
		if (first_character or (character.training.starter and not character.appearance.creator)) and ResourceLoader.exists(CREATOR_PATH):
			first_character=false
			show_creator()
		elif character.get("startingCar",{}).get("pending",false):
			choose_starting_car()
		elif character.get("styleShop",{}).get("pending",false) and not character.training.starter:
			open_studio(CREATOR_PATH,false,true)
		elif character.training.starter or character.chooseTeam:
			show_start_steps()
		elif open_new_site:
			open_new_site=false
			show_home()
			navigate_to(show_my_restaurant)
		elif not character.get("homeRegionId"):
			show_region_select()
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

func show_start_steps() -> void:
	clear_screen()
	career_view=preload("res://scripts/career_view.gd").new()
	add_child(career_view)
	career_view.start_steps(self)

func navigate_to(screen: Callable) -> void:
	nav_stack.push_back(screen)
	screen.call()

func navigate_back() -> void:
	if nav_stack.size() > 1:
		nav_stack.pop_back()
		nav_stack.back().call()
	else:
		show_home()

func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(social) and social.mode:return
	if is_instance_valid(portion_board):
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			portion_board.close()
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(staff_hub):
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			staff_hub.go_back()
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(video_panel):return
	if is_instance_valid(title_screen) or is_instance_valid(car_picker):return
	if is_instance_valid(menu_window):
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			menu_window.close()
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(care_window):
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			care_window.close()
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(activity_window):
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			activity_window.return_ticket()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if is_instance_valid(prep_strip) and prep_strip.asking:
			prep_strip._cancel()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(roster):
			roster.leave()
			get_viewport().set_input_as_handled()
			return
		if bootstrap.is_empty():
			show_title()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(current_editor) and current_editor.get("guide"):
			current_editor.guide.back()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(current_editor) and bootstrap.character.training.starter:return
		if not current_shift_id.is_empty(): return
		if is_instance_valid(career_view) and is_instance_valid(career_view.sheet):
			if career_view.must_train:return
			career_view.dismiss()
			get_viewport().set_input_as_handled()
			return
		navigate_back()
		get_viewport().set_input_as_handled()

func show_region_select() -> void:
	show_market_screen(true)

func show_market_screen(first_home: bool) -> void:
	sound.music("awning")
	clear_screen()
	career_view=preload("res://scripts/career_view.gd").new()
	add_child(career_view)
	career_view.setup(self,"home_region" if first_home else "work")

func set_home_region(region_id: String) -> void:
	api.post_json("/v1/character/set-region", {"regionId": region_id}, func(ok: bool, _data: Dictionary, _code: int) -> void:
		if ok: load_bootstrap()
	)

func show_home() -> void:
	sound.music("awning")
	if not bootstrap.character.homeRegionId:
		show_region_select()
		return
	nav_stack.clear()
	nav_stack.push_back(show_home)
	clear_screen()
	career_view=preload("res://scripts/career_view.gd").new()
	add_child(career_view)
	career_view.setup(self,"home")
	if shop_return:
		var room:=shop_return
		shop_return={}
		career_view.open_team(room.house,room.role,room.hours)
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

func clock_in_to_job(employment: Dictionary) -> void:
	career_view.open_team(employment.restaurantId,employment.roleId)

func make_shell(section_title: String) -> VBoxContainer:
	clear_screen(); add_background()
	var margin := MarginContainer.new(); margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); margin.add_theme_constant_override("margin_left", 24); margin.add_theme_constant_override("margin_right", 24); margin.add_theme_constant_override("margin_top", 18); margin.add_theme_constant_override("margin_bottom", 18); add_child(margin)
	var root := VBoxContainer.new(); root.size_flags_horizontal = Control.SIZE_EXPAND_FILL; root.size_flags_vertical = Control.SIZE_EXPAND_FILL; margin.add_child(root)
	var top := HBoxContainer.new(); root.add_child(top)
	var back := Button.new(); back.text = "← Back"; back.pressed.connect(navigate_back); top.add_child(back)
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
	show_market_screen(false)



func join_shift(shift_id: String, kind: String, role_id: String, party_size:=2, expected_hourly_cents:=0, on_rejection:=Callable()) -> void:
	show_status("Joining...")
	var character: Dictionary = bootstrap.get("character", {})
	shift_start_cash = int(character.get("cashCents", 0))
	shift_start_xp = int(character.get("xp", 0))
	shift_tasks_completed = 0
	var request:={"kind": kind, "roleId": role_id, "partySize": party_size}
	if kind=="employee" and expected_hourly_cents>0:request.expectedHourlyCents=expected_hourly_cents
	api.post_json("/v1/shifts/%s/join" % shift_id, request, func(ok: bool, data: Dictionary, _code: int) -> void:
		if not ok:
			if on_rejection.is_valid():on_rejection.call(data)
			return
		guest_restriction = data.get("guestRestriction","")
		timed_shift = data.get("timedService",false)
		shift_uses=data.get("uses",{})
		car_xp=data.carXp if data.get("carXp") else {}
		current_shift_id = shift_id; current_restaurant_id = str(data.get("restaurantId", "")); presence_kind = kind; current_role_id = "" if kind=="guest" else str(data.get("roleId",role_id)); latest_snapshot = data.get("snapshot", {})
		realtime.connect_world(api.server_url, api.session_token); realtime.subscribe(shift_id); show_shift()
	)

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

func begin_activity(ticket: Dictionary) -> void:
	if is_instance_valid(current_floor) and is_instance_valid(current_floor.floor_hud):
		if not current_floor.floor_hud.can_start(ticket):return
	if latest_snapshot.get("layout",{}).get("walkToWork") and ((ticket.context.get("drinkOnly") and not ticket.context.get("drinkCarried") ) or (ticket.context.get("cleanLoad") and not ticket.context.get("cleanCarried")) or ticket.context.get("trashBag")):
		realtime.send_command("floor.pickup",current_shift_id,{"taskId":ticket.id})
		return
	if ticket.context.get("panActive"):
		if ticket.claimedByCharacterId!=bootstrap.character.id:return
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
		if t.claimedByCharacterId!=bootstrap.character.id or not t.context.get("panActive"):break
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
	activity_window=preload("res://scripts/activity_round.gd").new()
	add_child(activity_window)
	activity_window.setup(self,ticket)
	if not is_instance_valid(activity_window):return
	current_floor.visits_blocked=true
	if is_instance_valid(visit_note):visit_note.hide()



var training_button: Button

func open_portions() -> void:
	if not is_instance_valid(current_floor) or current_floor.visits_blocked or not portion_button.visible:return
	if latest_snapshot.shift.state!="open" or latest_snapshot.shift.get("closedTraining",false):return
	if is_instance_valid(current_floor.floor_hud) and not current_floor.floor_hud.station_in_reach("prep"):
		show_status("Walk to the prep counter.")
		return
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
	portion_button.visible=snapshot.shift.state=="open" and not snapshot.shift.get("closedTraining",false)
	portion_button.text="Prep ahead  ·  %d"%units if units else "Prep ahead"
	if is_instance_valid(portion_board):portion_board.refresh(snapshot)

func open_staff(training: bool) -> void:
	if training and latest_snapshot.get("shift",{}).get("state")!="open":return
	if presence_kind!="employee" or current_shift_id=="" or is_instance_valid(staff_hub) or is_instance_valid(activity_window):return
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
	local_service.text=ServiceClock.headline(service)
	local_service.tooltip_text=""
	local_service.add_theme_color_override("font_color",Color("ffcc79") if service.rush else Color("a4e7d7"))

func _blocking_panel_open() -> bool:
	return is_instance_valid(video_panel) or is_instance_valid(staff_hub) or is_instance_valid(activity_window) \
		or is_instance_valid(menu_window) or is_instance_valid(care_window) or is_instance_valid(portion_board) \
		or (is_instance_valid(social) and social.mode!="")

func floor_dialog_open() -> bool:
	# These can open between snapshots, before visits_blocked is refreshed.
	return _blocking_panel_open() \
		or (is_instance_valid(crew_board) and crew_board.visible) or (is_instance_valid(sanitation_button) and is_instance_valid(sanitation_button.card))

func show_shift() -> void:
	sound.music("service")
	sound.play_effect("door_leaf")
	var title := str(latest_snapshot.get("restaurant", {}).get("name", "Live restaurant"))
	var compact:=timed_shift and presence_kind=="employee"
	var root:VBoxContainer
	var top:Container
	var strip:Container
	if compact:
		clear_screen()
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
		root=make_shell(title)
		local_service=Label.new()
		local_service.name="RegionalClock"
		local_service.mouse_filter=Control.MOUSE_FILTER_STOP
		top=wallet_label.get_parent()
		top.add_child(local_service)
		top.move_child(local_service,wallet_label.get_index())
		strip=HBoxContainer.new()
		strip.name="ServiceStrip"
		root.add_child(strip)
		shift_label=Label.new()
		shift_label.name="Clock"
		shift_label.text=duty_clock()
		shift_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		shift_label.add_theme_color_override("font_color",Color("80cdb1"))
		shift_label.clip_text=true
		shift_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		strip.add_child(shift_label)
	refresh_service_clock()
	var action_bar:=preload("res://scripts/action_bar.gd").new()
	add_child(action_bar)
	action_bar.setup(realtime)
	var dining:=presence_kind=="guest" and latest_snapshot.has("visit")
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
	if presence_kind=="employee" and not latest_snapshot.restaurant.get("isNpc",true) and (current_role_id=="manager" or latest_snapshot.restaurant.ownerCharacterId==bootstrap.character.id):
		var terminal:=Button.new()
		terminal.name="OfficeComputer"
		terminal.text="Computer"
		terminal.tooltip_text="Order restaurant supplies"
		terminal.pressed.connect(open_supplier.bind(false))
		strip.add_child(terminal)
	if presence_kind=="employee":
		sanitation_button=preload("res://scripts/sanitation.gd").new()
		strip.add_child(sanitation_button)
		sanitation_button.setup(self,latest_snapshot)
		if compact:
			sanitation_button.hide()
			var inspect:=Button.new()
			inspect.text="Look around"
			inspect.pressed.connect(sanitation_button.toggle)
			strip.add_child(inspect)
		portion_button=Button.new()
		portion_button.name="PortionMeat"
		portion_button.tooltip_text="Slice meat and ingredients before the rush. Check remaining packs and freshness."
		portion_button.pressed.connect(open_portions)
		strip.add_child(portion_button)
		refresh_portions(latest_snapshot)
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
				training_button.disabled=latest_snapshot.shift.state!="open"
			staff_button.pressed.connect(open_staff.bind(label=="Training"))
			strip.add_child(staff_button)
		strip.add_child(crew_button(current_restaurant_id))
		if compact:
			var settings:=Button.new()
			settings.name="ShiftSettings"
			settings.text="Settings"
			settings.pressed.connect(show_graphics)
			strip.add_child(settings)
	var leave := Button.new(); leave.text = "Clock out" if presence_kind=="employee" else "Leave"; leave.pressed.connect(request_leave_shift)
	if dining:top.add_child(leave)
	else:strip.add_child(leave)
	if dining:
		strip.hide()
		wallet_label.hide()
		status_label.hide()
		root.get_child(2).hide()
		top.get_child(1).text=title
		top.get_child(1).add_theme_font_override("font",preload("res://scripts/atlas_ui.gd").font(690,true))
		leave.text="Leave table"
	if presence_kind=="employee":
		prep_strip=preload("res://scripts/prep_strip.gd").new()
		root.add_child(prep_strip)
		prep_strip.setup(self,latest_snapshot)
	var split:=HSplitContainer.new()
	if compact:
		add_child(split)
		move_child(split,shift_bar.get_index())
		split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		split.size_flags_vertical=Control.SIZE_EXPAND_FILL
		root.add_child(split)
	current_floor = RestaurantFloor.new()
	current_floor.local_id=str(bootstrap.character.id)
	current_floor.custom_minimum_size = Vector2(600, 480)
	current_floor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	current_floor.set_content(bootstrap.get("content", {}))
	current_floor.set_snapshot(latest_snapshot)
	current_floor.movement_input.connect(send_movement)
	split.add_child(current_floor)
	if RestaurantFloor.IsoRoom.available():current_floor.toggle_iso()
	var panel := PanelContainer.new(); panel.custom_minimum_size.x = 390; split.add_child(panel)
	if presence_kind == "employee":
		current_floor.enable_visits(str(bootstrap.character.id))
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
		for ability in bootstrap.character.training.roles:current_task_panel.cover_costs[ability.id]=ability.cover
		current_task_panel.uses=shift_uses
		for node in bootstrap.character.web:
			current_task_panel.primaries[node.key]=node
		current_task_panel.perk_requested.connect(func(ticket: String,perk: String):
			realtime.send_command("task.perk",current_shift_id,{"taskId":ticket,"perk":perk}))
		current_task_panel.rehearsal=true
		panel.add_child(current_task_panel)
		current_task_panel.set_state(latest_snapshot, str(bootstrap.character.id), current_role_id)
		if timed_shift and is_instance_valid(current_floor.iso):
			var hud=preload("res://scripts/floor_hud.gd").new()
			current_floor.floor_hud=hud
			current_floor.add_child(hud)
			hud.shift_toggle=top.get_node("ShiftMenu")
			hud.shift_strip=strip
			hud.setup(self,current_floor,panel)
		var clock_layer:=CanvasLayer.new()
		clock_layer.layer=3
		add_child(clock_layer)
		egg_timer=preload("res://scripts/egg_timer.gd").new()
		clock_layer.add_child(egg_timer)
		egg_timer.setup(self)
	else:
		if dining:
			panel.custom_minimum_size.x=524
			current_floor.enable_guest_view()
			guest_orders=preload("res://scripts/dining_menu.gd").new()
		else:
			guest_orders=preload("res://scripts/guest_orders.gd").new()
		panel.add_child(guest_orders)
		guest_orders.setup(self)
	social=preload("res://scripts/social_panel.gd").new()
	add_child(social)
	social.setup(self,top)
	if compact:shift_bar.finish(current_floor.floor_hud,social.people)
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

func send_movement(direction: Vector2) -> void:
	if latest_snapshot.has("visit"):return
	if current_shift_id.is_empty() or not is_instance_valid(current_floor) or not realtime.connection_started:return
	var motion=current_floor.motion
	if motion.pending.size()>=180:return
	if direction==Vector2.ZERO and current_floor.last_sent_direction==Vector2.ZERO:return
	motion.sample(direction,presence_kind=="employee" and Input.is_key_pressed(KEY_SHIFT))
	realtime.queue_motion(current_shift_id,direction,motion.sequence,motion.fast)
	if direction==Vector2.ZERO:current_floor.last_sent_direction=Vector2.ZERO

func on_realtime_snapshot(snapshot: Dictionary) -> void:
	if str(snapshot.get("shift", {}).get("id", "")) != current_shift_id: return
	latest_snapshot = snapshot
	refresh_portions(snapshot)
	if is_instance_valid(social):social.sync(snapshot)
	if is_instance_valid(prep_strip):prep_strip.refresh(snapshot)
	if is_instance_valid(sanitation_button):sanitation_button.refresh(snapshot)
	if is_instance_valid(egg_timer):egg_timer.refresh(snapshot)
	if is_instance_valid(training_button):training_button.disabled=snapshot.shift.state!="open"
	if snapshot.shift.state!="open" and is_instance_valid(menu_window) and menu_window is OfficeTerminal:
		menu_window.close()
	if snapshot.shift.state!="open" and is_instance_valid(staff_hub) and staff_hub.training_shift:
		staff_hub.finish_close()
	if presence_kind=="employee":sound.warnings(snapshot,bootstrap.character.id)
	if is_instance_valid(shift_label):
		if is_instance_valid(shift_bar):shift_bar.refresh()
		else:shift_label.text=duty_clock()
		refresh_door()
		refresh_service_clock()
		if snapshot.shift.state=="closing":
			var people: Array=[]
			for p in snapshot.presences:
				if p.kind=="employee":people.append(p.name+" ("+str(p.roleId).capitalize()+")")
			shift_label.add_theme_color_override("font_color",Color("f6c572"))
			shift_label.tooltip_text="Still on duty\n"+"\n".join(people)+"\n$%.2f/min including wages."%[snapshot.cleanup.perMinuteCents/100.]
			var relief: Dictionary=snapshot.cleanup.get("relief",{})
			if relief:
				shift_label.tooltip_text+="\nIf everyone clocks out now\n%d loads   ·   $%.2f for relief + $%.2f for the restaurant."%[relief.batches,relief.crewCents/100.,(relief.extraCents-relief.crewCents)/100.]
	if is_instance_valid(current_floor):
		current_floor.visits_blocked=_blocking_panel_open()
		current_floor.set_snapshot(snapshot)
		if is_instance_valid(current_floor.floor_hud):current_floor.floor_hud.refresh(snapshot)
		if is_instance_valid(visit_note):visit_note.update_state(snapshot)
	if is_instance_valid(current_task_panel): current_task_panel.set_state(snapshot, str(bootstrap.get("character", {}).get("id", "")), current_role_id)
	if is_instance_valid(activity_window):activity_window.snapshot(snapshot.get("tasks",[]))
	if is_instance_valid(care_window):care_window.refresh()
	if is_instance_valid(guest_orders):guest_orders.refresh()

func on_command_ack(command_id: String, result: Dictionary) -> void:
	if result.get("released") or result.has("walkingTo") or result.has("checked"):show_status("")
	if result.get("checkedIn"):show_status(result.get("message","Guests appreciated the check-in."))
	if result.get("cleanCarried"):show_status(result.get("message","Carry the clean dishes to the shelf at the pass."))
	if result.get("bagCarried"):show_status("Take the bag to an outside door.")
	if result.get("bagRemoved"):show_status("Trash taken out.")
	sound.receipt(result)
	if result.has("impact"):
		if is_instance_valid(current_floor):
			current_floor.down_until=maxi(current_floor.down_until,int(result.impact.until)-int(realtime.clock_offset))
	if result.get("drinkCarried") and is_instance_valid(current_task_panel):
		for t in latest_snapshot.tasks:
			if t.id==result.taskId:
				show_status("Take drinks to "+str(current_task_panel.table_names.get(t.partyId,"the table"))+".")
				break
	if result.has("calling"):show_status("Cover requested for 20 seconds." if result.calling else "Cover request cleared.")
	if is_instance_valid(care_window) and care_window.command==command_id:care_window.acknowledge(result)
	if is_instance_valid(guest_orders):
		if command_id==guest_orders.pending and result.has("costCents"):
			var person: Dictionary=bootstrap.character
			person.cashCents-=result.costCents
			wallet_label.text="%s  ·  LV %d  ·  $%.2f"%[person.name,person.level,person.cashCents/100.]
		guest_orders.acknowledge(command_id,result)
	if result.has("guestMistake") and is_instance_valid(current_floor):
		var cut:=preload("res://scripts/guest_reaction.gd").new()
		add_child(cut)
		cut.present(self,result.guestMistake)
		if is_instance_valid(activity_window) and activity_window.task_id==result.taskId:activity_window.reaction=cut
	if is_instance_valid(activity_window):activity_window.acknowledge(command_id,result)
	if result.has("runId") and result.has("growth") and is_instance_valid(current_task_panel):
		var growth: Dictionary=result.growth
		var skill: Dictionary=current_task_panel.primaries.get(growth.node,{})
		if skill:
			for key in ["xp","points","rank"]:skill[key]=growth[key]
		show_status("%d portions added"%result.get("portions",5))
	if result.has("uses") and is_instance_valid(current_task_panel):
		current_task_panel.uses=result.uses
		current_task_panel.last_detail=""
		if not current_task_panel.selected_task.is_empty():current_task_panel.select_task(current_task_panel.selected_task)
	if result.has("score"):
		var score := int(result.get("score", 0))
		if result.get("traySpilled"):pass # Tray crash already played on the receipt.
		elif result.has("guestMistake"):sound.play_effect("miss")
		elif result.get("growth",{}).get("rankUp"):sound.play_effect("rank")
		elif score<55:sound.play_effect("miss")
		elif result.get("completed"):sound.play_effect("complete")
		var grade := "S" if score >= 95 else ("A" if score >= 85 else ("B" if score >= 70 else ("C" if score >= 55 else "F")))
		if bool(result.get("completed", false)): shift_tasks_completed += 1
		if result.has("growth") and is_instance_valid(current_task_panel):
			var g: Dictionary=result.growth
			var node: Dictionary=current_task_panel.primaries.get(g.node,{})
			if not node.is_empty():
				node.xp=g.xp
				node.points=g.points
				node.rank=g.rank
		log_debug("[TASK] Score %d (%s) — %s" % [score, grade, result.get("outcome", "")])
	elif result.has("message"): show_status(str(result.message))
	elif result.has("error"): show_status(str(result.get("error", {}).get("message", "Error")))

var leaving_shift:=false

func request_leave_shift() -> void:
	if leaving_shift:return
	if current_shift_id.is_empty(): leave_shift_ui(); return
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
		if ok: show_shift_summary(false,data.pay if data.get("pay") is Dictionary else {})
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
		"restaurantId":current_restaurant_id,"restaurant":latest_snapshot.get("restaurant",{}).get("name","Restaurant"),
		"closing":shift.get("state")=="closing","cleanup":latest_snapshot.get("cleanup",{}),
		"training":shift.get("closedTraining",false),"review":review,"progress":latest_snapshot.get("rewardProgress",{}),
		"average":latest_snapshot.get("scorecard",{}).get("average"),
		"tasks":shift_tasks_completed,"cash":shift_start_cash,"xp":shift_start_xp,"pay":pay}
	leave_shift_ui()

func shift_ended(id: String) -> void:
	if current_shift_id==id:show_shift_summary(true,realtime.final_pay)

func leave_shift_ui() -> void:
	realtime.close(); current_shift_id = ""; current_restaurant_id = ""; latest_snapshot = {}; load_bootstrap()

func show_my_restaurant() -> void:
	sound.music("blueprint")
	var owned: Array = bootstrap.get("ownedRestaurants", [])
	if owned.is_empty(): show_found_restaurant(); return
	var restaurant: Dictionary = owned[0]; current_restaurant_id = str(restaurant.get("id", ""))
	var root := make_shell("Restaurant studio")
	var finances := Label.new(); finances.text = "%s  ·  ★ %.2f  ·  sanitation %d  ·  treasury $%.2f" % [restaurant.get("name", "My restaurant"), float(restaurant.get("rating", 0)), int(restaurant.get("sanitation", 0)), float(restaurant.get("treasuryCents", 0))/100.0]; finances.add_theme_color_override("font_color", Color("80cdb1")); root.add_child(finances)
	treasury_label=finances
	var service_actions := HBoxContainer.new(); root.add_child(service_actions)
	owner_shift = Button.new(); owner_shift.text = "Choose duty"; owner_shift.custom_minimum_size.y = 48
	owner_shift.pressed.connect(func() -> void:
		if not is_instance_valid(career_view):
			career_view=preload("res://scripts/career_view.gd").new()
			career_view.game=self
			career_view.data=bootstrap
			add_child(career_view)
			career_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			career_view.mouse_filter=Control.MOUSE_FILTER_IGNORE
		career_view.open_team(current_restaurant_id,"")
	)
	service_actions.add_child(owner_shift)
	service_actions.add_child(crew_button(current_restaurant_id))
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
	current_site.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	current_site.custom_minimum_size=Vector2(670,420)
	current_site.edit.connect(handle_build_action)
	studio.add_child(current_site)
	current_builder=BuilderPalette.new()
	current_builder.content=bootstrap.content
	current_builder.site=current_site
	current_builder.tool_selected.connect(current_site.pick_tool)
	palette.add_child(current_builder)
	var borrow:=Button.new()
	borrow.text="Borrow $1,000   ·   %.1f%% APR"%(bootstrap.career.aprBps/100.)
	borrow.pressed.connect(func():current_site.apply_edit("lot",{"action":"borrow"}))
	service_actions.add_child(borrow)
	repay=Button.new()
	repay.pressed.connect(func():current_site.apply_edit("lot",{"action":"repay"}))
	service_actions.add_child(repay)
	api.get_json("/v1/restaurants/%s/layout" % current_restaurant_id, func(ok: bool, data: Dictionary, _code: int) -> void:
		if ok and is_instance_valid(current_site): update_plan(data)
	)

var property_market

func show_found_restaurant() -> void:
	var root:=make_shell("Become an owner")
	property_market=preload("res://scripts/property_market.gd").new()
	property_market.http=api
	property_market.size_flags_vertical=Control.SIZE_EXPAND_FILL
	root.add_child(property_market)
	property_market.prepare(bootstrap)
	property_market.purchase.connect(func(payload: Dictionary):
		api.post_json("/v1/restaurants",payload,func(ok: bool,_data: Dictionary,_code: int):
			if ok:
				open_new_site=true
				load_bootstrap()
			elif is_instance_valid(property_market):property_market.quote()))

func handle_build_action(action: String, payload: Dictionary) -> void:
	if current_restaurant_id.is_empty(): return
	match action:
		"parking","lot","expand":api.post_json("/v1/restaurants/%s/layout/%s"%[current_restaurant_id,action],payload,build_response)
		"fitting":api.post_json("/v1/restaurants/%s/layout/objects/%s/fitting"%[current_restaurant_id,payload.id],payload,build_response)
		"sell":api.delete_json("/v1/restaurants/%s/layout/objects/%s"%[current_restaurant_id,payload.id],build_response)
		"repair":repair_selected_builder_object(payload.id)
		"floor": api.patch_json("/v1/restaurants/%s/layout/floor" % current_restaurant_id, payload, build_response)
		"wall": api.put_json("/v1/restaurants/%s/layout/walls" % current_restaurant_id, payload, build_response)
		"place": api.post_json("/v1/restaurants/%s/layout/objects" % current_restaurant_id, payload, build_response)
		"move":
			var id := str(payload.get("id", "")); payload.erase("id"); api.patch_json("/v1/restaurants/%s/layout/objects/%s" % [current_restaurant_id, id], payload, build_response)

func update_plan(data: Dictionary) -> void:
	if not is_instance_valid(current_builder):return
	current_builder.set_layout(data)
	if is_instance_valid(current_site):
		current_site.apply_layout(data,bootstrap.content.furniture,bootstrap.content.construction)
		owner_shift.disabled=data.width==0 or (bootstrap.opening!=null and not bootstrap.opening.open)
		if bootstrap.opening and not bootstrap.opening.open:owner_shift.text="Closed today"
		repay.disabled=data.debtCents==0
		repay.text="Repay $%.2f"%(minf(100000.,data.debtCents)/100.)
		treasury_label.text="%s    ·    %s    ·    Form %d    Function %d    ·    Treasury $%.2f    ·    Owner debt $%.2f"%[bootstrap.ownedRestaurants[0].name,data.lot.area,data.lot.form,data.lot.function,data.treasuryCents/100.,data.debtCents/100.]

func build_response(ok: bool, data: Dictionary, _code: int) -> void:
	if ok:sound.play_effect("build")
	if ok and is_instance_valid(current_site):
		update_plan(data.get("layout", data))
		var total: int=data.get("costCents",-data.get("refundCents",0))
		var summary: String="Treasury   ·   −"+current_site.cash(total) if total>0 else "Treasury   ·   +"+current_site.cash(-total) if total<0 else "Layout saved"
		current_site.say(summary)
		show_status("")
	elif not ok:
		var msg: String=data.get("error",{}).get("message","Could not save layout.")
		show_status(msg)
		if is_instance_valid(current_site):
			current_site.pending=false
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
	var canvas:=preload("res://scripts/studio_canvas.gd").new()
	add_child(canvas)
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
		editor.guide.leave.connect(show_title)
		editor.guide.graphics_requested.connect(show_graphics)
		view.transparent_bg=true
		var sky:=preload("res://scripts/career_sky.gd").new()
		sky.fitting=true
		editor.guide.sky=sky
		add_child(sky)
		sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		move_child(sky,canvas.get_index())
	if garage:editor.garage=true
	editor.api=api
	editor.session=bootstrap
	editor.finished.connect(load_bootstrap)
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
	if ok:
		show_status("Inventory updated.")
		refresh_inventory_screen()

func show_character() -> void:
	show_creator()

func show_skills() -> void:
	if is_instance_valid(career_view):career_view.open_training()

func log_out() -> void:
	api.post_json("/v1/auth/logout", {}, func(_ok: bool, _data: Dictionary, _code: int) -> void:
		realtime.close(); store.clear(); api.session_token = ""; bootstrap = {}; show_login()
	)

func show_status(message: String) -> void:
	if is_instance_valid(status_label):
		status_label.text=message
		if is_instance_valid(shift_label) and timed_shift and presence_kind=="employee":
			var notice:=status_label
			notice.visible=not message.is_empty()
			var stamp:=Time.get_ticks_usec()
			notice.set_meta("stamp",stamp)
			get_tree().create_timer(3.0).timeout.connect(func():
				if is_instance_valid(notice) and notice.get_meta("stamp")==stamp:notice.hide())
	if is_instance_valid(career_view) and is_instance_valid(career_view.team_room) and is_instance_valid(career_view.team_room.feedback):
		career_view.team_room.feedback.text=message

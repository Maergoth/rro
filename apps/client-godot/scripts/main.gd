extends Control

const CLIENT_VERSION := "1.0.0-alpha.2"

var api: RroApiClient
var realtime: RroRealtimeClient
var store := RroSessionStore.new()
var bootstrap: Dictionary = {}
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

var latest_snapshot: Dictionary = {}
var current_floor: RestaurantFloor
var current_task_panel: TaskPanel
var current_builder: BuilderPalette
var treasury_label: Label
var current_site
var grid_toggle: Button
var repay: Button
var owner_shift: Button
var open_new_site:=false
var current_inventory_panel: InventoryPanel
var pending_inventory_catalog: Dictionary = {}
var selected_builder_object: Dictionary = {}
var status_label: Label
var screen_root: Control
var shift_tasks_completed := 0
var shift_start_cash := 0
var shift_start_xp := 0
var shift_label: Label
var recap: Dictionary={}
var debug_console: Control
var debug_log: RichTextLabel
var debug_visible := false

func _ready() -> void:
	get_window().title = "Rush & Revenue Online"
	api = RroApiClient.new()
	add_child(api)
	api.request_failed.connect(func(msg: String) -> void: show_status(msg); log_debug("[API] " + msg))
	realtime = RroRealtimeClient.new()
	add_child(realtime)
	realtime.snapshot_received.connect(on_realtime_snapshot)
	realtime.command_acknowledged.connect(on_command_ack)
	realtime.realtime_error.connect(func(msg: String) -> void: show_status(msg); log_debug("[WS] " + msg))
	realtime.shift_closed.connect(shift_ended)
	theme = make_theme()
	api.server_url = load_server_url()
	api.session_token = store.load_token() if store.load_server_url()==api.server_url else ""
	desktop_career = OS.has_environment("RRO_CAREER_TOKEN")
	if desktop_career:
		api.server_url = OS.get_environment("RRO_CAREER_URL")
		api.session_token = OS.get_environment("RRO_CAREER_TOKEN")
	build_debug_console()
	log_debug("Client v%s started" % CLIENT_VERSION)
	log_debug("Server: %s" % api.server_url)
	start_client()

func start_client() -> void:
	show_title()

func show_title() -> void:
	clear_screen()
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
		if child != api and child != realtime and child != debug_console: child.queue_free()
	screen_root = null
	title_screen = null
	career_view=null
	current_editor=null
	status_label = null
	current_floor = null
	current_task_panel = null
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
	api.session_token = str(data.get("sessionToken", "")); store.save_server_url(api.server_url); store.save_token(api.session_token); load_bootstrap()

var nav_stack: Array[Callable] = []
var first_character:=false
var current_editor
var open_team_after_home:=false
const SUPPLY_PATH="res://runtime3d/supplier.gd"
const CREATOR_PATH="res://runtime3d/fitting.gd"

func load_bootstrap() -> void:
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
		var character: Dictionary = bootstrap.get("character", {})
		if (first_character or (character.training.starter and not character.appearance.creator)) and ResourceLoader.exists(CREATOR_PATH):
			first_character=false
			show_creator()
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
	)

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
	if is_instance_valid(title_screen):return
	if event is InputEventKey and event.pressed and not event.echo and timed_shift and is_instance_valid(current_task_panel) and event.keycode in [KEY_TAB,KEY_SPACE]:
		current_task_panel.play_key(event.keycode)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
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
	clear_screen()
	career_view=preload("res://scripts/career_view.gd").new()
	add_child(career_view)
	career_view.setup(self,"home_region" if first_home else "work")

func set_home_region(region_id: String) -> void:
	api.post_json("/v1/character/set-region", {"regionId": region_id}, func(ok: bool, _data: Dictionary, _code: int) -> void:
		if ok: load_bootstrap()
	)

func show_home() -> void:
	if not bootstrap.character.homeRegionId:
		show_region_select()
		return
	nav_stack.clear()
	nav_stack.push_back(show_home)
	clear_screen()
	career_view=preload("res://scripts/career_view.gd").new()
	add_child(career_view)
	career_view.setup(self,"home")
	if open_team_after_home:
		open_team_after_home=false
		career_view.open_team()
	if not recap.is_empty():
		if not bootstrap.career.notice:career_view.show_recap(recap)
		recap={}

func crew_button(restaurant_id: String) -> Button:
	var button:=Button.new()
	button.text="Crew & guests"
	button.pressed.connect(func():
		var board:=preload("res://scripts/crew_board.gd").new()
		add_child(board)
		board.open_board(api,restaurant_id))
	return button

func clock_in_to_job(employment: Dictionary) -> void:
	career_view.open_team(employment.restaurantId,employment.roleId,false)

func make_shell(section_title: String) -> VBoxContainer:
	clear_screen(); add_background()
	var margin := MarginContainer.new(); margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); margin.add_theme_constant_override("margin_left", 24); margin.add_theme_constant_override("margin_right", 24); margin.add_theme_constant_override("margin_top", 18); margin.add_theme_constant_override("margin_bottom", 18); add_child(margin)
	var root := VBoxContainer.new(); root.size_flags_horizontal = Control.SIZE_EXPAND_FILL; root.size_flags_vertical = Control.SIZE_EXPAND_FILL; margin.add_child(root)
	var top := HBoxContainer.new(); root.add_child(top)
	var back := Button.new(); back.text = "← Back"; back.pressed.connect(navigate_back); top.add_child(back)
	var logo := Label.new(); logo.text = "R&R  /  %s" % section_title.to_upper(); logo.add_theme_font_size_override("font_size", 23); logo.add_theme_color_override("font_color", Color("efbc54")); logo.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(logo)
	var character: Dictionary = bootstrap.get("character", {})
	var identity := Label.new(); identity.text = "%s  ·  LV %d  ·  $%.2f" % [character.get("name", "Operator"), int(character.get("level", 1)), float(character.get("cashCents", 0))/100.0]; identity.add_theme_color_override("font_color", Color("83cdb2")); top.add_child(identity)
	status_label = Label.new(); status_label.custom_minimum_size.y = 22; status_label.add_theme_color_override("font_color", Color("e78874")); root.add_child(status_label)
	root.add_child(HSeparator.new())
	return root

func show_find_work() -> void:
	show_market_screen(false)

func open_region(region: Dictionary) -> void:
	navigate_to(show_region_restaurants.bind(region.duplicate(true)))

func show_region_restaurants(region: Dictionary) -> void:
	var root := make_shell(str(region.get("name", "Region")))
	var heading := Label.new(); heading.text = "REGIONAL SUPPLY  ·  %s" % format_resources(region.get("resources", {})); heading.add_theme_color_override("font_color", Color("80cdb1")); root.add_child(heading)
	var scroll := ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; root.add_child(scroll)
	var list := VBoxContainer.new(); list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(list)
	api.get_json("/v1/regions/%s/restaurants" % region.get("id", ""), func(ok: bool, data: Dictionary, _code: int) -> void:
		if not ok: return
		for restaurant in data.get("restaurants", []): add_restaurant_card(list, restaurant)
	)

func add_restaurant_card(parent: VBoxContainer, restaurant: Dictionary) -> void:
	var panel := PanelContainer.new(); panel.custom_minimum_size.y = 120; parent.add_child(panel)
	var row := HBoxContainer.new(); panel.add_child(row)
	var info := VBoxContainer.new(); info.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(info)
	var restaurant_name := Label.new(); restaurant_name.text = str(restaurant.get("name", "Restaurant")); restaurant_name.add_theme_font_size_override("font_size", 22); restaurant_name.add_theme_color_override("font_color", Color("efbc54")); info.add_child(restaurant_name)
	var details := Label.new(); details.text = "%s  ·  %s  ·  ★ %.2f  ·  sanitation %d" % [restaurant.get("concept", ""), restaurant.get("style", ""), float(restaurant.get("rating", 0)), int(restaurant.get("sanitation", 0))]; info.add_child(details)
	var permanence := Label.new(); permanence.text = "NPC business" if restaurant.get("isNpc", false) else "Player-owned"; permanence.add_theme_color_override("font_color", Color("8e9e9f")); info.add_child(permanence)
	if restaurant.has("market"):
		var share:=Label.new()
		share.text="%d of %d regional guests left   ·   %d here   ·   %.1f%% draw"%[restaurant.market.remaining,restaurant.market.budget,restaurant.market.covers,restaurant.market.share]
		share.add_theme_color_override("font_color",Color("87ddb7"))
		info.add_child(share)
	var controls := VBoxContainer.new(); controls.custom_minimum_size.x = 300; row.add_child(controls)
	var role := OptionButton.new(); populate_roles(role, false); controls.add_child(role)
	var apply_btn := Button.new(); apply_btn.text = "Accept this job"; apply_btn.tooltip_text = "Alpha hiring is immediate; quitting is required before accepting another job."; apply_btn.custom_minimum_size.y = 44
	apply_btn.pressed.connect(func() -> void:
		var role_id := str(role.get_item_metadata(role.selected))
		show_status("Applying...")
		api.post_json("/v1/restaurants/%s/apply" % restaurant.get("id", ""), {"roleId": role_id}, func(ok: bool, _data: Dictionary, _code: int) -> void:
			if ok:
				show_status("Hired! Returning home...")
				load_bootstrap()
		)
	)
	controls.add_child(apply_btn)
	var live_shift: Dictionary = restaurant.get("liveShift", {}) if restaurant.get("liveShift", null) is Dictionary else {}
	if not live_shift.is_empty():
		var visit := Button.new(); visit.text = "Visit live shift as a guest"; visit.custom_minimum_size.y = 40
		visit.pressed.connect(join_shift.bind(str(live_shift.get("id", "")), "guest", ""))
		controls.add_child(visit)

func format_resources(resources: Dictionary) -> String:
	var parts: Array[String] = []
	for key in resources.keys(): parts.append("%s %s" % [str(key).capitalize(), resources[key]])
	return "  ·  ".join(parts)

func populate_roles(option: OptionButton, include_owner: bool) -> void:
	for role in bootstrap.get("content", {}).get("roles", []):
		if str(role.get("kind", "base")) != "base": continue
		if not include_owner and str(role.get("id", "")) == "owner": continue
		option.add_item("%s  %s" % [role.get("icon", ""), role.get("label", "Role")]); option.set_item_metadata(option.item_count - 1, role.get("id", ""))
	var active := str(bootstrap.get("character", {}).get("activeRoleId", ""))
	for index in range(option.item_count):
		if str(option.get_item_metadata(index)) == active: option.select(index)

func join_shift(shift_id: String, kind: String, role_id: String) -> void:
	show_status("Joining...")
	var character: Dictionary = bootstrap.get("character", {})
	shift_start_cash = int(character.get("cashCents", 0))
	shift_start_xp = int(character.get("xp", 0))
	shift_tasks_completed = 0
	api.post_json("/v1/shifts/%s/join" % shift_id, {"kind": kind, "roleId": role_id, "partySize": 2}, func(ok: bool, data: Dictionary, _code: int) -> void:
		if not ok: return
		guest_restriction = data.get("guestRestriction","")
		timed_shift = data.get("timedService",false)
		shift_uses=data.get("uses",{})
		current_shift_id = shift_id; current_restaurant_id = str(data.get("restaurantId", "")); presence_kind = kind; current_role_id = str(data.get("roleId", role_id)); latest_snapshot = data.get("snapshot", {})
		realtime.connect_world(api.server_url, api.session_token); realtime.subscribe(shift_id); show_shift()
	)

func task_input(task_id: String,action: String) -> void:
	var payload: Dictionary={"taskId":task_id,"action":action}
	if current_task_panel.rehearsal:payload.phase=current_task_panel.selected_task.phaseIndex
	realtime.send_command("task.action",current_shift_id,payload)

func show_shift() -> void:
	var title := str(latest_snapshot.get("restaurant", {}).get("name", "Live restaurant"))
	var root := make_shell(title)
	var strip := HBoxContainer.new(); strip.name="ServiceStrip"; root.add_child(strip)
	var state := Label.new(); state.name="Clock"; state.text = "%s  ·  %s  ·  %s" % [presence_kind.to_upper(), current_role_id.to_upper(), shift_clock()]; state.size_flags_horizontal = Control.SIZE_EXPAND_FILL; state.add_theme_color_override("font_color", Color("80cdb1")); strip.add_child(state)
	shift_label=state
	if RestaurantFloor.IsoRoom.available():
		var switch_view:=Button.new()
		switch_view.text="Overhead floor"
		switch_view.pressed.connect(func() -> void:
			switch_view.text="Overhead floor" if current_floor.toggle_iso() else "3D floor")
		strip.add_child(switch_view)
	if presence_kind=="employee":strip.add_child(crew_button(current_restaurant_id))
	var leave := Button.new(); leave.text = "Leave shift"; leave.pressed.connect(request_leave_shift); strip.add_child(leave)
	var split := HSplitContainer.new(); split.size_flags_vertical = Control.SIZE_EXPAND_FILL; root.add_child(split)
	current_floor = RestaurantFloor.new(); current_floor.custom_minimum_size = Vector2(600, 480); current_floor.size_flags_horizontal = Control.SIZE_EXPAND_FILL; current_floor.set_content(bootstrap.get("content", {})); current_floor.set_snapshot(latest_snapshot); current_floor.movement_input.connect(send_movement); split.add_child(current_floor)
	if RestaurantFloor.IsoRoom.available():current_floor.toggle_iso()
	var panel := PanelContainer.new(); panel.custom_minimum_size.x = 390; split.add_child(panel)
	if presence_kind == "employee":
		current_task_panel = TaskPanel.new()
		for ability in bootstrap.character.training.roles:current_task_panel.cover_costs[ability.id]=ability.cover
		current_task_panel.uses=shift_uses
		for node in bootstrap.character.web:
			current_task_panel.primaries[node.key]=node
		current_task_panel.perk_requested.connect(func(ticket: String,perk: String):
			realtime.send_command("task.perk",current_shift_id,{"taskId":ticket,"perk":perk}))
		current_task_panel.rehearsal=timed_shift; current_task_panel.task_claim_requested.connect(func(task_id: String) -> void: realtime.send_command("task.claim", current_shift_id, {"taskId": task_id})); current_task_panel.task_action_requested.connect(task_input); panel.add_child(current_task_panel); current_task_panel.set_state(latest_snapshot, str(bootstrap.get("character", {}).get("id", "")), current_role_id)
	else:
		panel.add_child(make_guest_panel())

func make_guest_panel() -> VBoxContainer:
	var box := VBoxContainer.new(); var title := Label.new(); title.text = "GUEST INFLUENCE"; title.add_theme_font_size_override("font_size", 20); title.add_theme_color_override("font_color", Color("efbc54")); box.add_child(title)
	var copy := Label.new()
	copy.text = guest_restriction if guest_restriction else "Raise the difficulty of an untouched task or add a request to your table. The crew can earn a bonus for beating it."
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(copy)
	if guest_restriction:return box
	var challenge_option := OptionButton.new()
	var challenges := [["allergy-declaration", "$5  ·  allergy protocol"], ["special-request", "$8  ·  off-menu preference"], ["split-check", "$12  ·  complex split"], ["impatient-pace", "$18  ·  accelerated pacing"], ["tasting-menu", "$25  ·  chef-guided tasting"]]
	for option in challenges:
		challenge_option.add_item(str(option[1]))
		challenge_option.set_item_metadata(challenge_option.item_count - 1, str(option[0]))
	box.add_child(challenge_option)

	var target_option := OptionButton.new()
	target_option.add_item("Create a new request for my party")
	target_option.set_item_metadata(0, "")
	var guest_party_id := ""
	var character_id := str(bootstrap.get("character", {}).get("id", ""))
	for party_value in latest_snapshot.get("parties", []):
		var party: Dictionary = party_value
		if str(party.get("guestCharacterId", "")) == character_id:
			guest_party_id = str(party.get("id", ""))
			break
	for task_value in latest_snapshot.get("tasks", []):
		var task: Dictionary = task_value
		if str(task.get("partyId", "")) != guest_party_id or int(task.get("actionCount", 0)) > 0 or task.get("rivalry", null) != null: continue
		target_option.add_item("Target: %s  ·  %s" % [str(task.get("label", "Service task")), str(task.get("ownerRoleId", "crew")).replace("-", " ").capitalize()])
		target_option.set_item_metadata(target_option.item_count - 1, str(task.get("id", "")))
	box.add_child(target_option)

	var dimension_option := OptionButton.new()
	var dimensions := [["timing-window", "Timing window"], ["precision", "Precision"], ["memory-order", "Memory & order"], ["coordination-handoff", "Coordination & handoff"], ["interruptions", "Interruptions"]]
	for option in dimensions:
		dimension_option.add_item(str(option[1]))
		dimension_option.set_item_metadata(dimension_option.item_count - 1, str(option[0]))
	box.add_child(dimension_option)

	var intensity_option := OptionButton.new()
	for option in [["light", "Light  ·  1× cost"], ["focused", "Focused  ·  1.6× cost"], ["expert", "Expert  ·  2.4× cost"]]:
		intensity_option.add_item(str(option[1]))
		intensity_option.set_item_metadata(intensity_option.item_count - 1, str(option[0]))
	box.add_child(intensity_option)

	var apply := Button.new()
	var quote_challenge := func(_choice: int):
		var dollars: int = [5,8,12,18,25][challenge_option.selected]
		var rate: float = [1.0,1.6,2.4][intensity_option.selected]
		apply.text = "Spend $%.2f on challenge"%(roundf(dollars*rate*2.0)/2.0)
	challenge_option.item_selected.connect(quote_challenge)
	intensity_option.item_selected.connect(quote_challenge)
	quote_challenge.call(0)
	apply.custom_minimum_size.y = 48
	apply.pressed.connect(send_guest_challenge.bind(challenge_option, target_option, dimension_option, intensity_option))
	box.add_child(apply)
	var evidence := Label.new()
	evidence.text = "Your party’s satisfaction and patience affect its review."
	evidence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	evidence.add_theme_color_override("font_color", Color("8fa1a1"))
	box.add_child(evidence)
	return box

func send_guest_challenge(challenge_option: OptionButton, target_option: OptionButton, dimension_option: OptionButton, intensity_option: OptionButton) -> void:
	var payload := {
		"challenge": str(challenge_option.get_item_metadata(challenge_option.selected)),
		"dimension": str(dimension_option.get_item_metadata(dimension_option.selected)),
		"intensity": str(intensity_option.get_item_metadata(intensity_option.selected))
	}
	var target_task_id := str(target_option.get_item_metadata(target_option.selected))
	if not target_task_id.is_empty(): payload["targetTaskId"] = target_task_id
	realtime.send_command("guest.challenge", current_shift_id, payload)

func shift_clock() -> String:
	var closes:=int(latest_snapshot.get("shift",{}).get("closesAt",0))
	var left:=maxi(0,ceili((closes-Time.get_unix_time_from_system()*1000.0)/1000.0))
	return "%02d:%02d:%02d remaining"%[floori(left/3600.),floori(left/60.)%60,left%60]

func send_movement(direction: Vector2) -> void:
	if not current_shift_id.is_empty(): realtime.send_command("move", current_shift_id, {"x": direction.x, "y": direction.y})

func on_realtime_snapshot(snapshot: Dictionary) -> void:
	if str(snapshot.get("shift", {}).get("id", "")) != current_shift_id: return
	latest_snapshot = snapshot
	if is_instance_valid(shift_label):
		shift_label.text="%s  ·  %s  ·  %s"%[presence_kind.capitalize(),current_role_id.capitalize(),shift_clock()]
	if is_instance_valid(current_floor): current_floor.set_snapshot(snapshot)
	if is_instance_valid(current_task_panel): current_task_panel.set_state(snapshot, str(bootstrap.get("character", {}).get("id", "")), current_role_id)

func on_command_ack(_command_id: String, result: Dictionary) -> void:
	if result.has("uses") and is_instance_valid(current_task_panel):
		current_task_panel.uses=result.uses
		current_task_panel.last_detail=""
		if not current_task_panel.selected_task.is_empty():current_task_panel.select_task(current_task_panel.selected_task)
	if result.has("score"):
		var score := int(result.get("score", 0))
		var grade := "S" if score >= 95 else ("A" if score >= 85 else ("B" if score >= 70 else ("C" if score >= 55 else "F")))
		if bool(result.get("completed", false)): shift_tasks_completed += 1
		var progress:=""
		if result.has("growth") and is_instance_valid(current_task_panel):
			var g: Dictionary=result.growth
			var node: Dictionary=current_task_panel.primaries.get(g.node,{})
			if not node.is_empty():
				node.xp=g.xp
				node.points=g.points
				node.rank=g.rank
				progress="    ·    +%d %s XP    ·    %d / 100"%[g.amount,node.label,int(g.xp)%100]
				if g.rankUp:progress+="    ·    Rank up! +1 point"
		show_status("%s  %d/100   ·   %s"%[grade,score,result.get("outcome","resolved")]+progress)
		log_debug("[TASK] Score %d (%s) — %s" % [score, grade, result.get("outcome", "")])
	elif result.has("message"): show_status(str(result.message))
	elif result.has("error"): show_status(str(result.get("error", {}).get("message", "Error")))

func request_leave_shift() -> void:
	if current_shift_id.is_empty(): leave_shift_ui(); return
	api.post_json("/v1/shifts/%s/leave" % current_shift_id, {}, func(ok: bool, _data: Dictionary, _code: int) -> void:
		if ok: show_shift_summary()
	)

func show_shift_summary(finished:=false) -> void:
	if current_shift_id.is_empty():return
	recap={"finished":finished,"role":current_role_id if current_role_id!="" else presence_kind,
		"restaurant":latest_snapshot.get("restaurant",{}).get("name","Restaurant"),
		"tasks":shift_tasks_completed,"cash":shift_start_cash,"xp":shift_start_xp}
	leave_shift_ui()

func shift_ended(id: String) -> void:
	if current_shift_id==id:show_shift_summary(true)

func leave_shift_ui() -> void:
	realtime.close(); current_shift_id = ""; current_restaurant_id = ""; latest_snapshot = {}; load_bootstrap()

func show_my_restaurant() -> void:
	var owned: Array = bootstrap.get("ownedRestaurants", [])
	if owned.is_empty(): show_found_restaurant(); return
	var restaurant: Dictionary = owned[0]; current_restaurant_id = str(restaurant.get("id", ""))
	var root := make_shell("Restaurant studio")
	var finances := Label.new(); finances.text = "%s  ·  ★ %.2f  ·  sanitation %d  ·  treasury $%.2f" % [restaurant.get("name", "My restaurant"), float(restaurant.get("rating", 0)), int(restaurant.get("sanitation", 0)), float(restaurant.get("treasuryCents", 0))/100.0]; finances.add_theme_color_override("font_color", Color("80cdb1")); root.add_child(finances)
	treasury_label=finances
	var service_actions := HBoxContainer.new(); root.add_child(service_actions)
	var hours:=SpinBox.new()
	hours.min_value=1
	hours.max_value=24
	hours.step=1
	hours.suffix="h"
	hours.tooltip_text="Length of the next shift in whole hours. An open shift keeps its original closing time."
	service_actions.add_child(hours)
	owner_shift = Button.new(); owner_shift.text = "Choose duty"; owner_shift.custom_minimum_size.y = 48
	owner_shift.pressed.connect(func() -> void:
		if not is_instance_valid(career_view):
			career_view=preload("res://scripts/career_view.gd").new()
			career_view.game=self
			career_view.data=bootstrap
			add_child(career_view)
			career_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			career_view.mouse_filter=Control.MOUSE_FILTER_IGNORE
		career_view.open_team(current_restaurant_id,"owner",true,int(hours.value))
	)
	service_actions.add_child(owner_shift)
	service_actions.add_child(crew_button(current_restaurant_id))
	var split := HSplitContainer.new(); split.size_flags_vertical = Control.SIZE_EXPAND_FILL; root.add_child(split)
	current_floor = RestaurantFloor.new(); current_floor.custom_minimum_size = Vector2(580, 440); current_floor.size_flags_horizontal = Control.SIZE_EXPAND_FILL; current_floor.set_content(bootstrap.get("content", {})); current_floor.set_build_mode(true); current_floor.build_action_requested.connect(handle_build_action)
	current_floor.object_selected.connect(func(object: Dictionary) -> void:
		selected_builder_object = object
		if is_instance_valid(current_builder): current_builder.set_selected_object(object)
	)
	split.add_child(current_floor)
	var panel := PanelContainer.new(); panel.custom_minimum_size.x = 390; split.add_child(panel); current_builder = BuilderPalette.new(); current_builder.set_content(bootstrap.get("content", {})); current_builder.tool_selected.connect(func(tool: String, id: String) -> void: current_floor.select_tool(tool, id)); current_builder.repair_selected_requested.connect(repair_selected_builder_object); current_builder.sell_selected_requested.connect(sell_selected_builder_object); current_builder.expand_requested.connect(expand_builder); panel.add_child(current_builder)
	current_site=preload("res://scripts/site_editor.gd").new()
	current_site.size_flags_vertical=Control.SIZE_EXPAND_FILL
	current_site.custom_minimum_size=Vector2(670,420)
	current_site.edit.connect(handle_build_action)
	root.add_child(current_site)
	split.visible=false
	grid_toggle=Button.new()
	grid_toggle.text="Floor plan & furniture"
	grid_toggle.pressed.connect(func():
		current_site.visible=not current_site.visible
		split.visible=not current_site.visible
		grid_toggle.text="Floor plan & furniture" if current_site.visible else "3D property"
		if current_site.visible:current_site.frame.call_deferred())
	service_actions.add_child(grid_toggle)
	var borrow:=Button.new()
	borrow.text="Borrow $1,000   ·   %.1f%% APR"%(bootstrap.career.aprBps/100.)
	borrow.pressed.connect(func():current_site.apply_edit("lot",{"action":"borrow"}))
	service_actions.add_child(borrow)
	repay=Button.new()
	repay.pressed.connect(func():current_site.apply_edit("lot",{"action":"repay"}))
	service_actions.add_child(repay)
	api.get_json("/v1/restaurants/%s/layout" % current_restaurant_id, func(ok: bool, data: Dictionary, _code: int) -> void:
		if ok and is_instance_valid(current_floor): update_plan(data)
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
		"floor": api.patch_json("/v1/restaurants/%s/layout/floor" % current_restaurant_id, payload, build_response)
		"wall": api.put_json("/v1/restaurants/%s/layout/walls" % current_restaurant_id, payload, build_response)
		"place": api.post_json("/v1/restaurants/%s/layout/objects" % current_restaurant_id, payload, build_response)
		"move":
			var id := str(payload.get("id", "")); payload.erase("id"); api.patch_json("/v1/restaurants/%s/layout/objects/%s" % [current_restaurant_id, id], payload, build_response)

func update_plan(data: Dictionary) -> void:
	if not is_instance_valid(current_builder):return
	current_floor.set_layout(data)
	current_builder.set_layout(data)
	if is_instance_valid(current_site):
		current_site.apply_layout(data,bootstrap.content.furniture)
		owner_shift.disabled=data.width==0 or (bootstrap.opening!=null and not bootstrap.opening.open)
		if bootstrap.opening and not bootstrap.opening.open:owner_shift.text="Closed today"
		grid_toggle.disabled=data.width==0
		repay.disabled=data.debtCents==0
		repay.text="Repay $%.2f"%(minf(100000.,data.debtCents)/100.)
		treasury_label.text="%s    ·    %s    ·    Form %d    Function %d    ·    Treasury $%.2f    ·    Owner debt $%.2f"%[bootstrap.ownedRestaurants[0].name,data.lot.area,data.lot.form,data.lot.function,data.treasuryCents/100.,data.debtCents/100.]

func build_response(ok: bool, data: Dictionary, _code: int) -> void:
	if ok and is_instance_valid(current_floor):
		update_plan(data.get("layout", data))
		show_status("Layout saved.")
	elif not ok:
		var msg: String=data.get("error",{}).get("message","Could not save layout.")
		show_status(msg)
		if is_instance_valid(current_site):
			current_site.pending=false
			current_site.say(msg)

func sell_selected_builder_object() -> void:
	if selected_builder_object.is_empty(): show_status("Select a placed object first."); return
	api.delete_json("/v1/restaurants/%s/layout/objects/%s" % [current_restaurant_id, selected_builder_object.get("id", "")], func(ok: bool, data: Dictionary, _code: int) -> void:
		if ok: selected_builder_object = {}; update_plan(data.get("layout", {})); show_status("Object sold back at its wear-adjusted recovery value.")
	)

func repair_selected_builder_object() -> void:
	if selected_builder_object.is_empty(): show_status("Select a worn or broken object first."); return
	api.post_json("/v1/restaurants/%s/layout/objects/%s/repair" % [current_restaurant_id, selected_builder_object.get("id", "")], {}, func(ok: bool, data: Dictionary, _code: int) -> void:
		if ok:
			selected_builder_object = {}
			update_plan(data.get("layout", {}))
			show_status("Furniture restored for $%.2f from restaurant treasury." % (float(data.get("costCents", 0)) / 100.0))
	)

func expand_builder(add_width: int, add_height: int) -> void:
	api.post_json("/v1/restaurants/%s/layout/expand" % current_restaurant_id, {"addWidth": add_width, "addHeight": add_height}, build_response)

func show_creator() -> void:
	open_studio(CREATOR_PATH)

func show_supplier() -> void:
	open_studio(SUPPLY_PATH)

func open_studio(path: String, garage:=false) -> void:
	clear_screen()
	var canvas:=SubViewportContainer.new()
	canvas.stretch=true
	add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var view:=SubViewport.new()
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_4X
	view.gui_embed_subwindows=true
	canvas.add_child(view)
	var editor=load(path).new()
	current_editor=editor
	if path==CREATOR_PATH:
		editor.first_setup=bootstrap.character.training.starter
		editor.guide=preload("res://scripts/creator.gd").new()
		editor.guide.leave.connect(show_title)
		view.transparent_bg=true
		var sky:=preload("res://scripts/career_sky.gd").new()
		sky.fitting=true
		add_child(sky)
		sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		move_child(sky,canvas.get_index())
	if garage:editor.garage=true
	editor.api=api
	editor.session=bootstrap
	editor.finished.connect(load_bootstrap)
	view.add_child(editor)

func show_inventory() -> void:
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
	if is_instance_valid(status_label): status_label.text = message
	if is_instance_valid(career_view) and is_instance_valid(career_view.team_room) and is_instance_valid(career_view.team_room.feedback):
		career_view.team_room.feedback.text=message

extends SceneTree

class TemporarySession:
	extends RroSessionStore
	func load_token() -> String:return OS.get_environment("RRO_DEMO_TOKEN")
	func save_token(_value: String) -> void:pass
	func clear() -> void:pass

class Game:
	extends "res://scripts/main.gd"
	const SERVICE_BG := Color("0c1928")
	const ROLES={
		"server":["Server","Read orders and match seats"],
		"cook":["Cook","Control the heat and pickup"],
		"chef":["Chef","Inspect each plate at the pass"],
		"host-busser":["Host / Busser","Seat parties and reset tables"],
		"dishwasher":["Dishwasher","Keep clean ware moving"],
		"manager":["Manager","Control queues and recover"],
		"owner":["Owner","Balance cash and upkeep"],
		"guest":["Rival guest","Spend cash on harder service"]}
	var state: Dictionary={}
	var screen:="boot"
	var wait:=0.
	var busy:=false
	const UI = preload("res://scripts/atlas_ui.gd")
	const Atlas = preload("res://scripts/market_atlas.gd")
	var atlas: Atlas
	var role_buttons: Dictionary = {}
	var confirm: Button
	var start: Button
	var objective: Label
	var market_title: Label
	var market_info: Label
	var opponent: Label
	var goals: Label
	var market_flag: UI.Flag
	var alpha_roster_button: Button
	var roster_list: Label
	var popup: Control
	var regions: Control
	var region_buttons: Dictionary = {}
	var district_name := ""
	var service_clock: Label
	var retry: Button
	var reports:=0

	func load_server_url() -> String:return OS.get_cmdline_user_args()[0]
	func start_client() -> void:
		api.session_token=store.load_token()
		try_connect()
	func _ready() -> void:
		store=TemporarySession.new()
		super._ready()
		get_window().title="Rush & Revenue   /   Dinner rush   /   Local alpha"

	func _input(event: InputEvent) -> void:
		if not event is InputEventKey or event.echo or not event.pressed:return
		if screen=="lobby" and is_instance_valid(popup) and event.keycode==KEY_ESCAPE:
			close_guide()
			get_viewport().set_input_as_handled()
			return
		if screen=="service" and is_instance_valid(current_task_panel) and event.keycode in [KEY_SPACE,KEY_TAB]:
			for child in get_children():
				if child is AcceptDialog and child.visible:return
			current_task_panel.play_key(event.keycode)
			get_viewport().set_input_as_handled()

	func _unhandled_key_input(event: InputEvent) -> void:
		if event is InputEventKey and event.keycode==KEY_ESCAPE and screen=="creator":load_bootstrap()

	func _process(dt: float) -> void:
		if screen in ["boot","joining"]:return
		wait-=dt
		if wait<=0 and not busy:poll()
		if screen=="service" and is_instance_valid(service_clock):
			service_clock.text=ROLES[state.role][0].to_upper()+"   /   "+shift_clock()

	func poll(action:="state",values: Dictionary={}) -> void:
		if busy:
			if action!="state":
				await get_tree().create_timer(.12).timeout
				if is_inside_tree():poll(action,values)
			return
		busy=true
		wait=1.2 if screen!="creator" else 12.
		values.action=action
		api.post_json("/v1/rehearsal",values,func(ok: bool,data: Dictionary,_code: int):
			busy=false
			if not ok:return
			state=data
			if screen=="creator":return
			match data.phase:
				"lobby":
					if screen!="lobby":
						if screen=="results":
							screen="boot"
							load_bootstrap()
							return
						build_lobby()
					update_lobby()
				"service":
					if current_shift_id.is_empty() and screen!="joining":
						screen="joining"
						join_shift(state.shift,"guest" if state.role=="guest" else "employee",state.role)
						get_tree().create_timer(6.).timeout.connect(recover_join,CONNECT_ONE_SHOT)
					elif screen=="service":live_progress()
				"results":
					if screen!="results":show_report()
		)

	func recover_join() -> void:
		if screen=="joining" and current_shift_id.is_empty():screen="waiting";wait=.4

	func show_home() -> void:
		screen="waiting"
		wait=0

	# The base client still owns the floor, orders, visits and network messages.
	func make_shell(section_title: String) -> VBoxContainer:
		if current_shift_id.is_empty():return super.make_shell(section_title)
		clear_screen()
		UI.block(self,Rect2(0,0,1600,900),SERVICE_BG)
		var root := VBoxContainer.new()
		UI.place(self,root,Rect2(28,15,1544,863))
		var service_theme := make_theme()
		service_theme.default_font = UI.font(560)
		service_theme.set_font("font","Button",UI.font(670))
		service_theme.set_stylebox("normal","Button",UI.box(UI.TILE,UI.RULE))
		service_theme.set_stylebox("hover","Button",UI.box(Color("304359"),UI.GOLD))
		service_theme.set_stylebox("focus","Button",UI.box(UI.CLEAR,UI.GOLD))
		var plate := UI.box(Color("102233"),UI.RULE,12)
		plate.set_content_margin_all(16)
		service_theme.set_stylebox("panel","PanelContainer",plate)
		root.theme = service_theme
		var header := Control.new()
		header.custom_minimum_size.y = 52
		root.add_child(header)
		UI.mark(header,"logo",0,3,43)
		UI.text(header,Rect2(60,0,275,52),section_title,34,UI.PAPER,700,HORIZONTAL_ALIGNMENT_LEFT,true)
		UI.text(header,Rect2(344,0,378,52),district_name.to_upper(),14,UI.GOLD,700,HORIZONTAL_ALIGNMENT_LEFT,false,2)
		status_label = UI.text(header,Rect2(705,0,835,52),"",16,UI.DIM,570,HORIZONTAL_ALIGNMENT_RIGHT)
		UI.block(root,Rect2(0,0,1544,1),UI.RULE).custom_minimum_size.y = 1
		return root

	func open_atlas(report := false) -> void:
		clear_screen()
		atlas = Atlas.new()
		add_child(atlas)
		var player := str(bootstrap.character.name)
		if state.captain:player += "    ·    Captain"
		atlas.build(bootstrap.world.countries,state.region,player,get_tree().quit,customize if not report else Callable(),true,report)
		status_label = atlas.status

	func customize() -> void:
		if state.ready:poll("ready",{"ready":false})
		screen = "creator"
		show_creator()

	func build_lobby() -> void:
		screen = "lobby"
		open_atlas()
		var side := atlas.side
		UI.text(side,Rect2(44,19,400,66),"Dinner Rush",43,UI.PAPER,700,HORIZONTAL_ALIGNMENT_LEFT,true)
		UI.mark(side,"clock",510,41,22,UI.GOLD)
		UI.text(side,Rect2(541,31,72,42),"3 min",19,UI.GOLD,700)
		var rules := UI.button(side,Rect2(611,30,44,44),"",open_guide.bind(false))
		UI.skin(rules,UI.CLEAR,UI.CLEAR,UI.TILE)
		UI.mark(rules,"info",10,10,24,UI.DIM)
		rules.tooltip_text = "How to play"
		market_flag = UI.flag(side,"us",46,101,33)
		market_title = UI.text(side,Rect2(93,88,295,45),"",23,UI.PAPER,680)
		market_info = UI.text(side,Rect2(378,89,276,44),"",17,UI.MINT,600,HORIZONTAL_ALIGNMENT_RIGHT)
		for col in [["REGION",66,230],["DEMAND",302,125],["COST",429,102],["NPCs",541,96]]:
			UI.text(side,Rect2(col[1],134,col[2],26),col[0],13,UI.DIM,720,HORIZONTAL_ALIGNMENT_LEFT if col[0]=="REGION" else HORIZONTAL_ALIGNMENT_CENTER,false,2)
		regions = Control.new()
		UI.place(side,regions,Rect2(45,167,610,147))
		opponent = UI.text(side,Rect2(46,314,610,34),"",17,UI.GOLD,670)
		UI.block(side,Rect2(45,356,610,1),UI.RULE)
		UI.text(side,Rect2(45,367,360,53),"Role",25,UI.PAPER,720)
		alpha_roster_button = UI.button(side,Rect2(433,372,222,42),"",open_guide.bind(true),17)
		UI.skin(alpha_roster_button,UI.CLEAR,UI.CLEAR,UI.TILE)
		UI.mark(alpha_roster_button,"crew",8,9,24,UI.MINT)
		UI.mark(alpha_roster_button,"right",202,12,17,UI.DIM)
		alpha_roster_button.tooltip_text = "View crew and invite instructions"
		role_buttons = {}
		var i := 0
		for role in ROLES:
			var btn := UI.button(side,Rect2(45+311*(i%2),429+61*floori(i/2.0),299,52),"",request_role.bind(role))
			UI.mark(btn,role,17,13,26,UI.DIM)
			UI.text(btn,Rect2(56,4,174,44),ROLES[role][0],18,UI.PAPER,660)
			UI.text(btn,Rect2(228,4,52,44),"",16,UI.DIM,600,HORIZONTAL_ALIGNMENT_RIGHT)
			btn.tooltip_text = ROLES[role][1]
			role_buttons[role] = btn
			i += 1
		goals = UI.text(side,Rect2(46,674,607,36),"",17,UI.DIM,580)
		confirm = UI.button(side,Rect2(45,724,610,62),"Ready up",func():poll("ready",{"ready":not state.ready}),21)
		start = UI.button(side,Rect2(267,724,388,62),"Start service",func():poll("start"),21)
		UI.primary(start)
		atlas.pick_country.connect(pick_country)
		atlas.pick_region.connect(select_market)
		atlas.district.selected.connect(func(cell: int):poll("site",{"region":state.region,"site":cell}))
		pick_country(atlas.country)
		print("Crew lobby ready")

	func request_role(id: String) -> void:
		if state.role!=id:poll("role",{"role":id})

	func select_market(entry: Dictionary) -> void:
		if entry.id==state.region:return
		if state.captain:poll("region",{"region":entry.id})
		else:show_status("The captain selects the market for this crew.")

	func pick_country(country: Dictionary) -> void:
		market_flag.code = country.id
		market_flag.queue_redraw()
		market_title.text = country.name
		for n in regions.get_children():
			regions.remove_child(n)
			n.queue_free()
		region_buttons = {}
		var i := 0
		for entry in country.regions:
			var b := UI.button(regions,Rect2(0,i*49,610,45),"",select_market.bind(entry))
			b.disabled = not state.captain
			b.tooltip_text = "Higher demand attracts guests. Lower costs help your margin. Rivals compete for the same diners."
			UI.text(b,Rect2(20,0,222,45),entry.name,18,UI.PAPER,680)
			var count: int = entry.sites.filter(func(h):return h.npc).size()
			for col in [[entry.demand,257,125],[entry.costIndex,384,102],[count,496,96]]:
				UI.text(b,Rect2(col[1],0,col[2],45),str(int(col[0])),18,UI.PAPER,600,HORIZONTAL_ALIGNMENT_CENTER)
			region_buttons[entry.id] = b
			i += 1
		update_lobby()

	func update_lobby() -> void:
		if atlas.active_region!=state.region:
			atlas.locate(state.region)
			return
		for country in bootstrap.world.countries:
			for entry in country.regions:
				if entry.id==state.region:district_name=entry.name
		var preview := not region_buttons.has(state.region)
		market_info.text = ("Pick a region to switch" if state.captain else "Captain selects the market") if preview else "%d / %d guests available"%[state.remaining,state.budget]
		for key in region_buttons:
			var row: Button = region_buttons[key]
			var chosen: bool = key==state.region
			UI.skin(row,Color("41372c") if chosen else UI.CLEAR,UI.GOLD if chosen else UI.CLEAR,Color("4c4131") if chosen else UI.TILE,7)
			for lbl in row.get_children():lbl.add_theme_color_override("font_color",UI.GOLD if chosen else UI.PAPER)
		var count := 0
		var lines: Array[String] = []
		for person in state.team:
			lines.append(person.name+"    ·    "+ROLES[person.role][0]+"    ·    "+("Ready" if person.ready else "Choosing"))
			if person.ready:count += 1
		alpha_roster_button.text = "  %d of %d ready"%[count,state.team.size()]
		if is_instance_valid(roster_list):roster_list.text = "\n".join(lines)
		for key in ROLES:
			var b: Button = role_buttons[key]
			var used: int = state.team.filter(func(p):return p.role==key).size()
			var chosen: bool = key==state.role
			b.disabled = used>=state.seats[key] and not chosen
			b.get_child(2).text = "%d / %d"%[used,state.seats[key]]
			var tint: Color = UI.GOLD if chosen else (Color("76899b") if b.disabled else UI.DIM)
			b.get_child(0).tint = tint
			b.get_child(0).queue_redraw()
			b.get_child(1).add_theme_color_override("font_color",tint if b.disabled or chosen else UI.PAPER)
			b.get_child(2).add_theme_color_override("font_color",tint)
			UI.skin(b,Color("41372c") if chosen else UI.TILE,UI.GOLD if chosen else UI.RULE,Color("4c4131") if chosen else Color("253d53"))
		var focus: Dictionary = atlas.country.regions[0]
		for r in atlas.country.regions:
			if r.id==state.region:focus=r
		if not preview:focus.sites=state.sites
		atlas.show_district(focus,{} if preview else state.plan)
		var target: Dictionary = state.plan.target if state.plan.target else {}
		if preview:
			opponent.text = "Preview only    ·    Crew stays in "+district_name
		elif target:
			opponent.text = "Rival   %s    ·    %d+ quality    ·    %d / %d cleared"%[target.name,target.quality,state.plan.wins,state.plan.total]
		else:opponent.text = "All local rivals beaten"
		goals.text = "Shift goal    ·    3 tickets per worker    /    70+ quality    /    1 review"
		if state.role=="guest":goals.text="Land one paid request before your party leaves."
		confirm.text = "Undo ready" if state.ready else ("Ready up in "+district_name if preview else "Ready up")
		confirm.size.x = 206 if state.ready else 610
		if state.ready:UI.skin(confirm,UI.TILE,UI.RULE,Color("31465a"))
		else:UI.primary(confirm)
		for mode in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			confirm.add_theme_color_override(mode,UI.PAPER if state.ready else UI.INK)
		start.visible = state.ready
		start.disabled = count!=state.team.size() or not state.captain
		start.text = ("Waiting for crew" if start.disabled else "Start service") if state.captain else "Waiting for captain"

	func close_guide() -> void:
		if is_instance_valid(popup):popup.queue_free()
		popup = null

	func open_guide(crew: bool) -> void:
		if is_instance_valid(popup):return
		popup = UI.block(atlas,Rect2(0,0,1600,900),Color("060f1adc"))
		popup.mouse_filter = Control.MOUSE_FILTER_STOP
		var box := UI.block(popup,Rect2(424,94,752,712),Color("142739"))
		UI.block(box,Rect2(0,0,752,4),UI.GOLD)
		UI.text(box,Rect2(45,30,614,60),"Your crew" if crew else "How to play",38,UI.PAPER,700,HORIZONTAL_ALIGNMENT_LEFT,true)
		var close := UI.button(box,Rect2(658,35,48,48),"",close_guide)
		UI.mark(close,"close",12,12,24)
		var body := UI.text(box,Rect2(46,115,656,492),"",19,UI.PAPER)
		body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_theme_constant_override("line_spacing",7)
		if crew:
			roster_list = body
			body.position.y = 230
			body.size.y = 406
			update_lobby()
			var note := UI.text(box,Rect2(46,100,655,117),"Play solo with NPCs or open Join alpha.cmd on this computer for each teammate. The captain can start when everyone is ready.",18,UI.MINT)
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		else:
			body.text = "Choose a country and a region. Demand attracts guests. High costs eat into profit. Rivals compete for the same diners.\n\nPick a role, ready up and start service. Your crew has three minutes to finish three tickets per worker in total, reach 70 average quality and complete one table review.\n\nTab changes tickets. Space claims one. Press Space in the marked zone for each step. Prioritize numbered tables to earn a review.\n\nRival guests pay to make service harder. The crew can defend the review by handling their request."
		UI.text(box,Rect2(46,643,670,42),"Local practice ends when the host quits. Career saves stay separate.",17,UI.DIM)
		close.grab_focus()

	func show_shift() -> void:
		super.show_shift()
		screen="service"
		var strip:=find_child("ServiceStrip",true,false)
		service_clock = strip.get_node("Clock")
		service_clock.add_theme_font_size_override("font_size",17)
		service_clock.add_theme_font_override("font",UI.font(720))
		var leave: Button = strip.get_child(-1)
		leave.visible = state.captain
		leave.text = "End round"
		leave.add_theme_color_override("font_color",Color("ffb18b"))
		if is_instance_valid(current_floor.iso):
			current_floor.iso.lens.environment.background_color = Color("102233")
		for btn in strip.get_children():
			if btn is Button:btn.custom_minimum_size = Vector2(148,40)
		if is_instance_valid(current_task_panel):
			current_task_panel.get_parent().custom_minimum_size.x = 424
			current_task_panel.rehearsal = true
			current_task_panel.last_queue = ""
			current_task_panel.title_label.add_theme_font_override("font",UI.font(700,true))
			current_task_panel.title_label.add_theme_font_size_override("font_size",24)
			current_task_panel.title_label.add_theme_color_override("font_color",UI.PAPER)
			current_task_panel.set_state(latest_snapshot,bootstrap.character.id,current_role_id)
		show_status("Tab to change tickets    ·    Space to claim, then hit the target three times" if state.role!="guest" else "Pay for a challenge before your party leaves.")
		objective = UI.text(strip,Rect2(),"",16,UI.GOLD,600)
		objective.custom_minimum_size.x = 748
		strip.move_child(objective,1)
		live_progress()
		print("Dinner service ready")

	func live_progress() -> void:
		var s: Dictionary=state.score
		var rival_goal: int = state.challenge.record.quality if state.challenge.record else 70
		objective.text="%d/%d jobs   ·   Quality %d   ·   Rival %d+   ·   %d reviews   ·   %.1f%% draw   ·   %d guests left"%[s.jobs,s.needed,s.quality,rival_goal,s.reviews,state.draw,state.remaining]
		if state.role=="guest":objective.text="%d landed   ·   %d defended    /    Spent $%.2f"%[s.landed,s.defended,-state.earnings/100.]

	func request_leave_shift() -> void:
		if state.captain:poll("finish")
	func shift_ended(_id: String) -> void:
		wait=0.

	func show_report() -> void:
		realtime.close()
		current_shift_id=""
		current_restaurant_id=""
		screen="results"
		reports+=1
		open_atlas(true)
		var side := atlas.side
		var score: Dictionary = state.score
		var visiting: bool = state.role=="guest"
		var won: bool = score.landed>0 if visiting else score.won
		var heading := ("Challenge landed" if won else "No challenge landed") if visiting else ("Service passed" if won else "Service fell short")
		UI.text(side,Rect2(45,38,610,36),"OLIVE & OAK    /    ROUND %02d"%state.round,16,UI.GOLD,720,HORIZONTAL_ALIGNMENT_LEFT,false,2)
		UI.text(side,Rect2(45,85,610,74),heading,45,UI.PAPER,680,HORIZONTAL_ALIGNMENT_LEFT,true)
		var msg: Array[String] = []
		if score.jobs<score.needed:msg.append("Complete %d more tickets."%(score.needed-score.jobs))
		if score.quality<70:msg.append("Aim for the center to reach 70 quality.")
		if score.reviews==0:msg.append("Finish a table through cleanup to earn a review.")
		var feedback := " ".join(msg)
		if visiting:
			feedback = "Your request lowered a party's score." if won else "Try another request on an untouched ticket next round."
		elif won:
			feedback = "All shift goals met."
			if state.challenge.record and not state.challenge.record.won:
				feedback += " Raise quality to %d to beat %s."%[state.challenge.record.quality,state.challenge.record.name]
			elif state.plan.target:
				feedback += " Next up, %s at %d+ quality."%[state.plan.target.name,state.plan.target.quality]
		var note := UI.text(side,Rect2(45,169,610,80),feedback,19,UI.MINT if won else UI.GOLD)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var rows := [
			["Crew tickets","%d / %d"%[score.jobs,score.needed]],
			["Average quality","%d / 100"%score.quality],
			["Reviewed tables",int(score.reviews)],
			["House rating","%.2f   →   %.2f"%[score.prior,score.rating]],
			["Rival requests","%d landed    /    %d defended"%[score.landed,score.defended]],
			["Personal cash change","$%.2f"%(state.earnings/100.)]]
		for i in rows.size():
			var y := 264+i*60
			UI.block(side,Rect2(45,y,610,1),UI.RULE)
			UI.text(side,Rect2(46,y,300,60),rows[i][0],19,UI.DIM)
			UI.text(side,Rect2(345,y,310,60),str(rows[i][1]),20,UI.MINT if i==5 else UI.PAPER,700,HORIZONTAL_ALIGNMENT_RIGHT)
		var summary := "Regional arrivals reset every five minutes."
		if state.challenge.record and not visiting:
			var result: Dictionary = state.challenge.record
			var outcome := "Beaten" if result.won else "Rematch"
			summary = "%s   ·   %s   ·   %d / %d rivals beaten"%[result.name,outcome,state.challenge.wins,state.plan.total]
		var detail := UI.text(side,Rect2(46,637,608,64),summary,17,UI.DIM)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		retry = UI.button(side,Rect2(45,724,610,62),"Return crew to lobby" if state.captain else "Waiting for the captain",func():poll("retry"),21)
		UI.primary(retry)
		retry.disabled = not state.captain
		print("Dinner rush results")

var game: Game
var deadline: int
func tap_space() -> void:
	var e:=InputEventKey.new()
	e.keycode=KEY_SPACE
	e.pressed=true
	root.push_input(e)
	e.pressed=false
	root.push_input(e)

func _initialize() -> void:
	launch.call_deferred()

func until(condition: Callable) -> bool:
	while not condition.call() and Time.get_ticks_msec()<deadline:await process_frame
	if condition.call():return true
	push_error("Timeout on "+game.screen+"   /   "+str(game.shift_tasks_completed)+" tasks completed")
	quit(1)
	return false

func shot(title: String) -> void:
	await process_frame
	await process_frame
	if not "--render" in OS.get_cmdline_user_args():return
	await RenderingServer.frame_post_draw
	var path:=ProjectSettings.globalize_path("res://").path_join("../../run/models/"+title+".png")
	if root.get_texture().get_image().save_png(path)!=OK:push_error("Screenshot failed")

func launch() -> void:
	game=Game.new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not "--test" in OS.get_cmdline_user_args():return
	deadline=Time.get_ticks_msec()+24000
	if not await until(func():return game.screen=="lobby"):return
	if "--atlas" in OS.get_cmdline_user_args():
		await check_atlas()
		return
	game.confirm.pressed.emit()
	if "--full" in OS.get_cmdline_user_args():
		await run_match()
		return
	if not await until(func():return not game.start.disabled):return
	await shot("alpha-lobby")
	game.start.pressed.emit()
	if not await until(func():return game.screen=="service" and game.realtime.authenticated):return
	var board=game.current_task_panel
	if not await until(func():return not board.tasks.is_empty()):return
	board.play_key(KEY_TAB)
	tap_space()
	if not await until(func():return not board.stage.band.is_empty()):return
	await shot("alpha-live")
	for phase in 3:
		if not await until(func():return not board.stage.band.is_empty() and board.selected_task.phaseIndex==phase and absf(board.stage.marker()-float(board.stage.band.center))<.04):return
		tap_space()
	if not await until(func():return game.shift_tasks_completed>0):return
	game.request_leave_shift()
	if not await until(func():return game.screen=="results"):return
	await shot("alpha-result")
	if game.state.score.jobs!=1 or game.state.score.quality<70 or game.state.score.won:
		push_error("Wrong score "+str(game.state.score))
		quit(1)
		return
	game.retry.pressed.emit()
	if not await until(func():return game.screen=="lobby" and not game.state.ready):return
	game.role_buttons.cook.pressed.emit()
	if not await until(func():return game.state.role=="cook"):return
	game.confirm.pressed.emit()
	if not await until(func():return not game.start.disabled):return
	game.start.pressed.emit()
	if not await until(func():return game.current_role_id=="cook" and game.realtime.authenticated):return
	print("Rehearsal passed, crew check, timed ticket, failed shift, debrief and retry as cook")
	game.realtime.close()
	game.free()
	await process_frame
	quit(0)

func run_match() -> void:
	var guest: bool="--peer" in OS.get_cmdline_user_args()
	if not guest:
		if not await until(func():return not game.start.disabled and game.state.team.size()==2):return
		game.start.pressed.emit()
	if not await until(func():return game.screen=="service" and game.realtime.authenticated):return
	deadline=Time.get_ticks_msec()+203000
	if guest:
		game.realtime.send_command("guest.challenge",game.current_shift_id,{"challenge":"split-check","dimension":"timing-window","intensity":"focused"})
	else:
		while game.screen=="service" and Time.get_ticks_msec()<deadline:
			var panel=game.current_task_panel
			if panel.selected_task.is_empty() and panel.tasks:panel.play_key(KEY_TAB)
			var ticket: Dictionary=panel.selected_task
			if ticket and ticket.ownerRoleId=="server":
				if ticket.claimedByCharacterId==null or (panel.stage.band and absf(panel.stage.marker()-float(panel.stage.band.center))<.07):
					tap_space()
					await create_timer(.17).timeout
			elif panel.tasks:panel.select_task(panel.tasks[0])
			if game.state.score.reviews>=1 and game.state.score.jobs>=4:break
			await process_frame
	if not await until(func():return game.screen=="results"):return
	print("Full round result ",game.state.score,"  Guest ",guest,"  Cash ",game.state.earnings)
	var passed: bool=game.state.score.won and game.state.challenge.wins==1 and game.state.challenge.record.won==1 and game.state.score.defended+game.state.score.landed==1 and (game.state.earnings<0 if guest else game.state.earnings>0)
	game.free()
	await process_frame
	quit(0 if passed else 1)

func click_at(point: Vector2, key := MOUSE_BUTTON_LEFT) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = key
		event.pressed = down
		root.push_input(event,true)

func check_atlas() -> void:
	var globe := game.atlas.globe
	var land := {"us":[-100,38],"ca":[-111,55],"mx":[-102,21],"gb":[-2,52],"fr":[3,47],"jp":[138,36]}
	var n := 0
	await shot("atlas-start")
	var locked := globe.project(-55,-10)
	if locked.z<=0 or globe.country_at(Vector2(locked.x,locked.y))!="":
		push_error("Unavailable land should not be selectable")
		quit(1)
		return
	click_at(game.atlas.toggle.get_global_rect().get_center())
	await shot("atlas-district")
	var board = game.atlas.district
	if not board.placing:
		push_error("Expected the captain to have a choice of starting sites")
		quit(1)
		return
	if not board.visible or board.town.cells.size()!=int(board.data.capacity) or board.opponents.size()!=3:
		push_error("District did not display all locations and three local opponents")
		quit(1)
		return
	var target:=-1
	for point in board.town.cells.values():
		var cell:=int(point.cell)
		if board.tiles.has(cell)!=(point.forSale or board.occupied.has(cell)):
			push_error("District marker does not match availability")
			quit(1)
			return
		if point.forSale and cell!=board.chosen:target=cell
	if target<0:
		push_error("No alternate site for sale")
		quit(1)
		return
	board.tiles[target].grab_focus()
	await process_frame
	click_at(board.tiles[target].get_global_rect().get_center())
	if not await until(func():return game.state.plan.site==target and board.chosen==target):return
	if board.opponents!=game.state.plan.nearby.map(func(r):return int(r.cell)):
		push_error("Wrong rivals for selected site")
		quit(1)
		return
	click_at(game.atlas.toggle.get_global_rect().get_center())
	await process_frame
	for key in land:
		var tab: Button = game.atlas.tabs[key]
		click_at(tab.get_global_rect().get_center())
		if game.atlas.country.id!=key:
			push_error("Country shortcut failed for "+key)
			quit(1)
			return
		if not await until(func():return absf(wrapf(globe.angles.x-globe.target.x,-180,180))<0.05 and absf(globe.angles.y-globe.target.y)<0.05):return
		var sample := globe.project(land[key][0],land[key][1])
		if globe.country_at(Vector2(sample.x,sample.y))!=key:
			push_error("Geographic picking failed for "+key)
			quit(1)
			return
		await process_frame
		for region in game.atlas.country.regions:
			if not globe.labels.has(region.id):
				push_error("Missing region on the visible hemisphere "+region.id)
				quit(1)
				return
			var hit: Vector2 = globe.labels[region.id].get_center()+globe.global_position
			click_at(hit)
			if not await until(func():return game.state.region==region.id and globe.region_id==region.id):return
			n += 1
		await shot("atlas-"+key)
	if globe.labels.has("us-mid-atlantic") or globe.project_hub("us-mid-atlantic").z>=0.0:
		push_error("Markers must be hidden behind the Earth")
		quit(1)
		return
	var point := globe.get_global_rect().get_center()
	click_at(point,MOUSE_BUTTON_WHEEL_UP)
	if not await until(func():return globe.zoom>1.1):return
	var press := InputEventMouseButton.new()
	press.position = point
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	root.push_input(press,true)
	var drag := InputEventMouseMotion.new()
	drag.position = point+Vector2(128,50)
	drag.relative = Vector2(128,50)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag,true)
	press.position = drag.position
	press.pressed = false
	root.push_input(press,true)
	if absf(globe.angles.x-globe.target.x)>0.01 or absf(globe.angles.y-35)<4:
		push_error("Drag failed")
		quit(1)
		return
	click_at(point,MOUSE_BUTTON_RIGHT)
	if not await until(func():return absf(globe.zoom-1.0)<0.002 and absf(globe.angles.y-35)<.05):return
	game.open_guide(false)
	await shot("atlas-rules")
	game.close_guide()
	game.screen = "boot"
	game.show_find_work()
	await shot("atlas-jobs")
	game.show_region_select()
	await shot("atlas-home")
	print("Checked ",n," region labels via mouse, locked land, J7 placement, 3 rivals, six country codes, far side, zoom, drag, reset and career screens")
	game.free()
	await process_frame
	quit(0 if n==13 else 1)

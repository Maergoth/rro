extends SceneTree

class TemporarySession:
	extends RroSessionStore
	func load_token() -> String:return OS.get_environment("RRO_DEMO_TOKEN")
	func save_token(_value: String) -> void:pass
	func clear() -> void:pass

class Game:
	extends "res://scripts/main.gd"
	const MINT=Color("81d9b8")
	const GOLD=Color("ffcc71")
	const WARM=Color("f5eedc")
	const MUTED=Color("a2bbb9")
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
	var regions: VBoxContainer
	var role_buttons: Dictionary={}
	var market: Label
	var line_up: Label
	var confirm: Button
	var start: Button
	var objective: Label
	var globe: WorldGlobe
	var region_buttons: Dictionary={}
	var service_clock: Label
	var last_country: Dictionary={}
	var retry: Button
	var reports:=0

	func load_server_url() -> String:return OS.get_cmdline_user_args()[0]
	func _ready() -> void:
		store=TemporarySession.new()
		super._ready()
		get_window().title="Rush & Revenue   /   Dinner rush   /   Local alpha"

	func _input(event: InputEvent) -> void:
		if not event is InputEventKey or event.echo or not event.pressed:return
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

	func label(parent: Control,value: String,pt:=17,tone:=WARM) -> Label:
		var out:=Label.new()
		out.text=value
		out.add_theme_font_size_override("font_size",pt)
		out.add_theme_color_override("font_color",tone)
		parent.add_child(out)
		return out

	func button(parent: Control,title: String,fn: Callable) -> Button:
		var b:=Button.new()
		b.text=title
		b.focus_mode=Control.FOCUS_NONE
		b.custom_minimum_size.y=44
		b.pressed.connect(fn)
		parent.add_child(b)
		return b

	func column(parent: Control) -> VBoxContainer:
		var box:=VBoxContainer.new()
		box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation",13)
		parent.add_child(box)
		return box

	func frame() -> VBoxContainer:
		clear_screen()
		add_background()
		var bounds:=MarginContainer.new()
		bounds.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in ["left","right","top","bottom"]:bounds.add_theme_constant_override("margin_"+side,32)
		add_child(bounds)
		var stack:=column(bounds)
		var header:=HBoxContainer.new()
		stack.add_child(header)
		var logo:=label(header,"RUSH & REVENUE     /     DINNER RUSH",26,GOLD)
		logo.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		label(header,"LOCAL ALPHA    ·    "+str(bootstrap.character.name)+"    /    3 MIN",16,MINT)
		button(header,"Exit",func():get_tree().quit())
		stack.add_child(HSeparator.new())
		return stack

	func build_lobby() -> void:
		screen="lobby"
		var stack:=frame()
		var columns:=HBoxContainer.new()
		columns.add_theme_constant_override("separation",36)
		columns.size_flags_vertical=Control.SIZE_EXPAND_FILL
		stack.add_child(columns)
		var left:=column(columns)
		var right:=column(columns)
		right.size_flags_stretch_ratio=1.21
		label(left,"01    Choose the market",23,WARM)
		var countries:=HBoxContainer.new()
		left.add_child(countries)
		globe=WorldGlobe.new()
		globe.set_countries(bootstrap.world.countries)
		globe.size_flags_vertical=Control.SIZE_EXPAND_FILL
		globe.country_selected.connect(pick_country)
		for country in bootstrap.world.countries:
			var b:=button(countries,country.code,pick_country.bind(country))
			b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			b.tooltip_text=country.name
			for region in country.regions:
				if region.id==state.region:last_country=country
		left.add_child(globe)
		market=label(left,"",16,MINT)
		regions=VBoxContainer.new()
		left.add_child(regions)
		pick_country(last_country)
		var top:=HBoxContainer.new()
		right.add_child(top)
		label(top,"02    Choose your duty",23,WARM).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button(top,"Customize & shop",func():
			if state.ready:poll("ready",{"ready":false})
			screen="creator"
			show_creator())
		var grid:=GridContainer.new()
		grid.columns=2
		grid.add_theme_constant_override("h_separation",10)
		grid.add_theme_constant_override("v_separation",10)
		right.add_child(grid)
		role_buttons={}
		for role in ROLES:
			var b:=button(grid,ROLES[role][0],poll.bind("role",{"role":role}))
			b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			b.custom_minimum_size=Vector2(256,76)
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			b.toggle_mode=true
			b.add_theme_font_size_override("font_size",16)
			role_buttons[role]=b
		label(right,"03    Get the crew ready",22,WARM)
		line_up=label(right,"",16,MINT)
		line_up.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		line_up.custom_minimum_size.y=44
		var help:=label(right,"Play solo with NPCs, or open Join alpha on this PC for each teammate. The captain starts once everyone is ready.",16,MUTED)
		help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		objective=label(right,"",17,GOLD)
		objective.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		objective.custom_minimum_size.y=66
		var actions:=HBoxContainer.new()
		right.add_child(actions)
		confirm=button(actions,"Ready",func():poll("ready",{"ready":not state.ready}))
		start=button(actions,"Start service",func():poll("start"))
		for b in [confirm,start]:
			b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			b.custom_minimum_size.y=54
			b.add_theme_font_size_override("font_size",19)
		status_label=label(stack,"Practice progress lasts until the host closes.   ·   The regular game and saved characters are separate.",15,MUTED)
		print("Crew lobby ready")

	func pick_country(country: Dictionary) -> void:
		last_country=country
		globe.selected_id=country.id
		globe.queue_redraw()
		for n in regions.get_children():regions.remove_child(n);n.queue_free()
		region_buttons={}
		for entry in country.regions:
			var b:=button(regions,"%s     /     Demand %d    ·    Cost %d    ·    %d rivals"%[entry.name,entry.demand,entry.costIndex,entry.restaurantCount],poll.bind("region",{"region":entry.id}))
			b.disabled=not state.captain
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			b.toggle_mode=true
			b.button_pressed=state.region==entry.id
			region_buttons[entry.id]=b

	func update_lobby() -> void:
		var district:=""
		for country in bootstrap.world.countries:
			for entry in country.regions:
				if entry.id==state.region:district=entry.name
		market.text="%s    ·    %d / %d guests left    ·    %s"%[district,state.remaining,state.budget,"Captain selects" if not state.captain else "Select a region below"]
		for key in region_buttons:region_buttons[key].button_pressed=state.region==key
		var all_ready:=true
		var names: Array[String]=[]
		for person in state.team:
			names.append(person.name+"   /   "+ROLES[person.role][0]+("   ✓" if person.ready else "   …"))
			if not person.ready:all_ready=false
		line_up.text="      ·      ".join(names)
		for key in ROLES:
			var b: Button=role_buttons[key]
			var used: int=state.team.filter(func(p):return p.role==key).size()
			b.text="%s     %d / %d\n%s"%[ROLES[key][0],used,state.seats[key],ROLES[key][1]]
			b.button_pressed=state.role==key
			b.disabled=used>=state.seats[key] and key!=state.role
		confirm.text="Ready   ✓   /   Undo" if state.ready else "Ready up"
		start.disabled=not all_ready or not state.captain
		start.text="Start service" if state.captain else "Waiting for captain"
		objective.text="Finish 3 tickets per worker as a team, average 70+ and complete a table. Space claims work and plays the timing game. Tab changes tickets."
		if state.role=="guest":objective.text="Make a paid request before your table leaves. Try to land a challenge. The crew can earn a better review by overcoming it."

	func show_shift() -> void:
		super.show_shift()
		screen="service"
		var strip:=find_child("ServiceStrip",true,false)
		strip.get_parent().get_child(0).get_child(0).hide()
		service_clock=strip.get_node("Clock")
		var leave: Button=strip.get_child(-1)
		leave.visible=state.captain
		leave.text="End round"
		if is_instance_valid(current_task_panel):
			current_task_panel.rehearsal=true
			current_task_panel.last_queue=""
			current_task_panel.set_state(latest_snapshot,bootstrap.character.id,current_role_id)
		show_status("Click a ticket or press Tab. Space claims it. Press Space inside the box for each step." if state.role!="guest" else "Choose a request and pay for the challenge before your party leaves.")
		objective=label(strip,"",15,GOLD)
		strip.move_child(objective,1)
		live_progress()
		print("Dinner service ready")

	func live_progress() -> void:
		var s: Dictionary=state.score
		objective.text="%d/%d jobs   ·   %d/70 quality   ·   %d reviews   ·   %.1f%% draw   ·   %d regional guests left"%[s.jobs,s.needed,s.quality,s.reviews,state.draw,state.remaining]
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
		var stack:=frame()
		var s: Dictionary=state.score
		var visiting: bool=state.role=="guest"
		var won: bool=s.landed>0 if visiting else s.won
		label(stack,"ROUND %02d    /    OLIVE & OAK"%state.round,18,MINT)
		label(stack,("Pressure landed" if won else "Request defended or unresolved") if visiting else ("Service passed" if won else "Service fell short"),42,GOLD)
		var msg: Array[String]=[]
		if s.jobs<s.needed:msg.append("Complete %d more tickets."%(s.needed-s.jobs))
		if s.quality<70:msg.append("Aim for the center of the box to reach 70 quality.")
		if s.reviews==0:msg.append("Finish one party through reset.")
		label(stack," ".join(msg) if msg and not visiting else "Review the outcome with your crew.",18,WARM)
		stack.add_child(HSeparator.new())
		for row in [["Completed tickets","%d / %d"%[s.jobs,s.needed]],["Average quality","%d / 100"%s.quality],["Reviewed tables",int(s.reviews)],["House rating","%.2f   →   %.2f"%[s.prior,s.rating]],["Rival requests","%d landed    /    %d defended"%[s.landed,s.defended]],["Personal cash change","$%.2f"%(state.earnings/100.)]]:
			var line:=HBoxContainer.new()
			stack.add_child(line)
			label(line,row[0],20,MUTED).custom_minimum_size.x=340
			label(line,str(row[1]),22,MINT)
		retry=button(stack,"Return crew to lobby" if state.captain else "Waiting for the captain",func():poll("retry"))
		retry.custom_minimum_size.y=64
		retry.disabled=not state.captain
		status_label=label(stack,"New service, same crew and balances. Regional arrivals reset on the shared five-minute clock.",16,MUTED)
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
	game.confirm.pressed.emit()
	if "--full" in OS.get_cmdline_user_args():
		await run_match()
		return
	if not await until(func():return not game.start.disabled):return
	await shot("alpha-lobby")
	game.start.pressed.emit()
	if not await until(func():return game.screen=="service" and game.realtime.authenticated):return
	var board=game.current_task_panel
	if not await until(func():return not board.selected_task.is_empty()):return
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
	var passed: bool=game.state.score.won and game.state.score.defended+game.state.score.landed==1 and (game.state.earnings<0 if guest else game.state.earnings>0)
	game.free()
	await process_frame
	quit(0 if passed else 1)

extends Control
## Created exclusively by Start activity. A snapshot may update a round the
## player already opened, but can never create one or change the ticket ID.
const UI=preload("res://scripts/atlas_ui.gd")
const Scores=preload("res://scripts/work_scores.gd")
const Target=preload("res://scripts/recipe_target.gd")
const INK=Color("103e5d")
const MINT=Color("9af1d2")
const WHITE=Color("fbfeff")
const SEA=Color("007c84")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const URGENCY={
	"Glancing around":1,"Looking for service":2,"Waving":3,"Still waiting":4,
	"Coming up":1,"Due now":2,"Behind":3
}
const TITLES={
	"seat":"Find a table","reset":"Clear the table","order":"Take the order","tray":"Load the tray",
	"pour":"Make a drink","scrub":"Wash the dishes","rack":"Wash and sort","prep":"Prep the order",
	"sear":"Work the grill","inspect":"Plate the order","staff":"Lineup drill","dispatch":"Direct the rush",
	"spill":"Mop a spill","maintenance":"Maintenance","trash":"Sort the trash","restock":"Refill dispensers"
}
var game
var task_id: String
var panel: Panel
var step_label: Label
var help: Label
var effect: Label
var result: Label
var countdown: Label
var deadline_ms:=0
var release: Button
var risk: Button
var pan_tip: Label
var cue: Label
var pan_active:=false
var stepping_away:=false
var workspace
var reaction: Control
var waiting:=false
var risky:=false
var phase:=-1
var phase_actions: Array=[]
var command:=""
var last_seen: Dictionary
var finished:=false
var continue_button:Button
var received:=false
var pending_inputs: Dictionary={}
var claim_pending:=""
var seating_version:=-1
var focused_ticket: Dictionary={}
var order_title: Label
var table_clock: Label
var activity_title:Label
var reply: Label
var grill_queue
const HostEscort=preload("res://scripts/host_escort.gd")
var stove_id:=""
var camera:=preload("res://scripts/grill_camera.gd").new()
const StoveControls=preload("res://scripts/stove_controls.gd")
var drawer
var between_orders:=false
var await_queue:=false
var last_receipt:=""
var pick_panel: Panel
var notes_button: Button
var notebook: Control

static func make_station(kind: String) -> Control:
	var file: String="floor_games"
	if kind in ["scrub","spill"]:file="wash_station"
	elif kind in ["inspect","tray"]:file="pass_station"
	elif kind=="pour":file="service_games"
	elif kind in ["prep","sear","rack"]:file="kitchen_games"
	elif kind in ["trash","maintenance","restock"]:file="cleanup_games"
	return load("res://scripts/"+file+".gd").new()

static func is_conversation(task: Dictionary) -> bool:
	if task.context.get("practice"):return false
	var trial=task.get("challenge")
	return task.context.get("conversation",false) or (trial is Dictionary and trial.has("conversation"))

static func station_title(task: Dictionary) -> String:
	if task.context.get("cleanLoad"):return "Store clean dishes"
	if task.context.get("separateStorage") and task.get("challengeKind")=="rack":return "Wash a rack"
	if task.context.get("surface"):return str(task.context.get("event","Clean the station"))
	if task.context.get("seating"):return "Seat the party"
	if task.context.get("turnover"):
		if task.context.turnover.get("prebus"):return "Clear empty places"
		if task.context.turnover.spotless:return "Lay a fresh runner"
		return "Bus and wipe" if task.context.turnover.covers else "Wipe the table"
	if task.get("activityId")=="server-contextual-greeting" and not task.context.get("practice"):
		return "Take the drink order" if task.get("phaseIndex",0)>0 else "Greet the table"
	if is_conversation(task):
		return {"starter":"Take the appetizer order","refill":"Take a refill request",
			"dessert":"Take the dessert order"}.get(task.context.get("part",""),"Take the order")
	if task.context.get("partySize"):
		match task.activityId:
			"server-two-bite-check":return "Two-bite check"
			"server-dessert-check-read":return "Clear or box the meal"
			"server-split-payment":return "Settle the check"
	return TITLES.get(task.get("challengeKind",""),task.label)

func ticket_title(task: Dictionary) -> String:
	var tray: String=" · Dinner %d/%d"%[task.context.dinnerTray,task.context.dinnerTrays] if task.context.has("dinnerTray") else ""
	if is_conversation(task):return str(game.current_task_panel.table_names.get(task.partyId,"Table"))+tray
	if task.context.get("turnover"):
		var table: Dictionary=task.context.turnover
		if table.get("prebus"):return "%s    /    %d finished    ·    Guests still seated"%[table.table,table.covers]
		return "%s    /    Party of %d    ·    Prepare for the next guests"%[table.table,table.guests]
	var subtitle: String=task.ownerRoleId.capitalize()+"    /    "+str(task.label)
	if task.context.get("menuId") or task.context.get("extra") or task.context.get("drinkOnly") or (task.get("challengeKind")=="pour" and task.context.get("drinkId")):
		var table: String=game.current_task_panel.table_names.get(task.partyId,"House")
		var drink_only: bool=task.get("challengeKind")=="pour" or task.context.get("drinkOnly",false)
		var dish: String=game.current_task_panel.drink_name(task.context) if drink_only else game.current_task_panel.order_label(task.context)
		var drink: String="" if drink_only else game.current_task_panel.ticket_drink(task.context)
		subtitle=("Remake  ·  " if task.context.get("recook") else "")+table+tray+"    /    "+dish
		if drink:subtitle+=(" + drink" if task.context.get("targetSeconds") else "    +    "+drink)
	if task.context.get("orderCents"):subtitle+="   ·   $%.2f"%(task.context.orderCents/100.)
	return subtitle

func show_target(task: Dictionary) -> void:
	var ctx: Dictionary=task.context
	order_title.text=ticket_title(task)
	order_title.tooltip_text=order_title.text
	order_title.mouse_filter=Control.MOUSE_FILTER_PASS
	if not is_conversation(task) and ctx.get("targetSeconds") and ctx.get("includeDrink"):
		order_title.tooltip_text=order_title.text.replace(" + drink"," + "+game.current_task_panel.drink_name(ctx))
	table_clock.text=Target.live(ctx,int(game.latest_snapshot.get("serverTime",0)))
	table_clock.visible=not table_clock.text.is_empty()
	table_clock.tooltip_text=Target.hint(ctx)
	order_title.size.x=387 if table_clock.visible else 622
	order_title.add_theme_color_override("font_color",Color("a64423") if ctx.get("recook") else SEA)

func setup(host,task: Dictionary) -> void:
	game=host
	task_id=task.id
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if task.get("challengeKind")=="sear" and is_instance_valid(game.current_floor.get("floor_hud")):
		var requested:String=task.get("applianceId","")
		for pan in game.latest_snapshot.get("kitchen",{}).get("burners",[]):
			if pan.taskId==task_id:requested=pan.applianceId
		stove_id=game.current_floor.floor_hud.stove_in_reach(requested)
		if not stove_id or not camera.begin(game.current_floor,stove_id,_stove_frame()):
			game.show_status("Stand by the stove you're working on.")
			close()
			return
		game.current_floor.set_meta("overhead_grill",true)
	if not stove_id and not task.context.get("escortRequired"):UI.block(self,Rect2(0,0,1600,900),Color("092639b4"))
	cue=UI.text(self,Rect2(400,6,800,39),"",18,MINT,800,CENTER)
	cue.add_theme_stylebox_override("normal",UI.box(INK,SEA,19,2))
	cue.hide()
	panel=Panel.new()
	panel.add_theme_stylebox_override("panel",UI.box(WHITE,Color.TRANSPARENT,43))
	UI.place(self,panel,Rect2(278,51,1044,798))
	UI.mark(panel,task.ownerRoleId,39,36,51,SEA)
	var heading:=station_title(task)
	activity_title=UI.text(panel,Rect2(111,20,620,53),heading,35,INK,850)
	order_title=UI.text(panel,Rect2(113,69,622,35),"",18,SEA,720)
	table_clock=UI.text(panel,Rect2(502,69,254,35),"",16,INK,800,HORIZONTAL_ALIGNMENT_RIGHT)
	table_clock.mouse_filter=Control.MOUSE_FILTER_PASS
	show_target(task)
	countdown=UI.text(panel,Rect2(548,19,208,56),"",22,SEA,850,CENTER)
	release=UI.button(panel,Rect2(773,34,231,56),"Step away",return_ticket,18)
	UI.skin(release,INK,INK,Color("225c79"),27)
	release.tooltip_text="Give the unfinished ticket back to the crew. Completed steps stay on the ticket."
	step_label=UI.text(panel,Rect2(42,112,136,52),"",18,SEA,850)
	help=UI.text(panel,Rect2(176,103,827,69),"Waiting for the ticket…",21,INK,730)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	pan_tip=UI.text(panel,Rect2(176,137,827,34),"",18,SEA,720)
	pan_tip.hide()
	var footer:=Panel.new()
	UI.place(panel,footer,Rect2(26,648,992,123))
	footer.add_theme_stylebox_override("panel",UI.box(INK,Color.TRANSPARENT,26))
	result=UI.text(footer,Rect2(26,7,730,52),"",18,MINT,780)
	effect=UI.text(footer,Rect2(26,56,724,59),"",17,WHITE,600)
	effect.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	risk=UI.button(footer,Rect2(761,32,205,57),"Controlled",toggle_risk,18)
	style_risk()
	if is_conversation(task):
		risk.hide()
		notes_button=UI.button(panel,Rect2(591,34,159,56),"N   Notepad",toggle_notes,18)
		UI.skin(notes_button,SEA,SEA,Color("009693"),27)
		reply=UI.text(panel,Rect2(42,323,960,146),"Joining the table…",29,INK,780,CENTER)
	game.send_movement(Vector2.ZERO)
	game.current_floor.set_process(false)
	if task.get("challengeKind")=="sear":
		drawer=preload("res://scripts/protein_drawer.gd").new()
		UI.place(self,drawer,Rect2(16,51,248,600))
		drawer.changed.connect(update_burners)
		grill_queue=preload("res://scripts/grill_queue.gd").new()
		UI.place(self,grill_queue,Rect2(1336,51,248,798))
		grill_queue.selected.connect(select_grill_food)
		if stove_id:
			_style_stove(footer)
			if not task_id:
				workspace=StoveControls.new()
				_mount_stove()
				workspace.setup({"kind":"sear","seed":0,"variant":0},0)
				workspace.bind_surface(game.current_floor,camera,stove_id)
				_browse_grill()
				return
	if task.context.get("escortRequired"):panel.hide()
	if task.context.get("panActive"):
		_focus_pan(task,false)
	elif task.claimedByCharacterId==game.bootstrap.character.id and task.get("challenge"):
		snapshot([task])
	else:
		_claim(task)
	watch_other_tickets(game.latest_snapshot.get("tasks",[]))

func _stove_frame() -> Rect2:
	var to_floor:Transform2D=game.current_floor.get_global_transform_with_canvas().affine_inverse()*get_global_transform_with_canvas()
	return to_floor*Rect2(296,182,1008,498)

func _style_stove(footer:Panel) -> void:
	# The two small rails leave the range and room visible between them.
	panel.position=Vector2(278,78)
	panel.size.y=98
	panel.add_theme_stylebox_override("panel",UI.box(Color("f6fbfbf5"),Color("85bfbf"),23,1))
	activity_title.position.y=6
	activity_title.size.x=404
	activity_title.add_theme_font_size_override("font_size",27)
	order_title.position.y=52
	table_clock.position.y=52
	step_label.position=Vector2(367,7)
	step_label.add_theme_font_size_override("font_size",16)
	release.position.y=21
	footer.position=Vector2(0,690)
	footer.size=Vector2(1044,114)
	footer.add_theme_stylebox_override("panel",UI.box(Color("0e2d42f5"),Color("467083"),22,1))
	var rail:=Panel.new()
	rail.add_theme_stylebox_override("panel",UI.box(Color("102f43f4"),Color("467083"),22,1))
	UI.place(panel,rail,Rect2(0,612,1044,70))
	rail.mouse_filter=Control.MOUSE_FILTER_IGNORE
	help.move_to_front()
	help.position=Vector2(21,613)
	help.size=Vector2(586,35)
	help.add_theme_font_size_override("font_size",17)
	help.add_theme_color_override("font_color",WHITE)
	pan_tip.move_to_front()
	pan_tip.position=Vector2(21,644)
	pan_tip.size=Vector2(591,34)
	pan_tip.add_theme_font_size_override("font_size",15)
	pan_tip.add_theme_color_override("font_color",MINT)
	drawer.position.y=78
	grill_queue.position.y=78
	grill_queue.appliance_id=stove_id
	var more:=UI.button(self,Rect2(18,812,244,55),"Station actions",_station_actions,17)
	UI.skin(more,INK,Color("68b7b5"),SEA,26)

func _station_actions() -> void:
	if finished or waiting or claim_pending:return
	var hud=game.current_floor.floor_hud
	return_ticket()
	if finished:hud.stove_actions(stove_id)

func _mount_stove() -> void:
	UI.place(panel,workspace,Rect2(0,96,1044,580))
	workspace.live_grill=true
	workspace.pan_pressed.connect(cook_pan)
	workspace.food_selected.connect(select_grill_food)

func _exit_tree() -> void:
	_leave_stove()

func _leave_stove() -> void:
	if not stove_id:return
	camera.finish()
	if is_instance_valid(workspace):workspace.clear_cut()
	if is_instance_valid(game) and is_instance_valid(game.current_floor):
		game.current_floor.remove_meta("overhead_grill")
	stove_id=""

func toggle_notes() -> void:
	if is_instance_valid(notebook):
		notebook.close()
		return
	notebook=preload("res://scripts/server_notepad.gd").new()
	add_child(notebook)
	notebook.setup(game)
	panel.position.x=85
	notebook.position.x=1155
	notes_button.text="N   Hide notes"
	notebook.tree_exiting.connect(func():
		if is_instance_valid(panel):panel.position.x=278
		if is_instance_valid(notes_button):notes_button.text="N   Notepad")

func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(continue_button) and not is_instance_valid(notebook) and is_visible_in_tree():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_E,KEY_ENTER,KEY_KP_ENTER]:
			get_viewport().set_input_as_handled()
			dismiss_result()
		return
	if stove_id and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_UP,KEY_DOWN,KEY_E]:
			var choices:Array=[]
			if not between_orders and is_instance_valid(workspace):choices.append(workspace.buttons[0])
			for b in grill_queue.list.get_children():choices.append(b)
			game.current_floor.floor_hud._menu_key(event,choices)
			return
	if not is_instance_valid(notes_button) or not is_visible_in_tree():return
	if event is InputEventKey and event.keycode==KEY_N and event.pressed and not event.echo:
		toggle_notes()
		get_viewport().set_input_as_handled()

func _claim(task: Dictionary) -> void:
	var request:={"taskId":task_id,"visual":true}
	if task.has("dishMethod"):request.dishMethod=task.dishMethod
	command=game.realtime.send_command("task.claim",game.current_shift_id,request)
	claim_pending=command
	last_seen=task
	# Seating options can change while this click is in flight. Don't play
	# the guest's line or accept menu placements before we own this party.
	if task.context.get("seating") or task.context.get("cleanup")=="dishes":
		help.text="Checking available tables…" if task.context.get("seating") else "Taking the next dish…"
		risk.hide()
		return
	if not is_conversation(task) and task.get("steps") and task.steps[int(task.phaseIndex)]:
		show_local_step(int(task.phaseIndex))
		update_burners()

# Only include a pan if its cook passed the sense check. A burn is a result
# rather than a prediction and is always reported to the affected worker.
static func pan_messages(snapshot: Dictionary,worker: String,except: String="") -> Array[String]:
	var lines: Array[String]=[]
	for ticket in snapshot.get("tasks",[]):
		if ticket.id==except or ticket.claimedByCharacterId!=worker:continue
		if ticket.context.get("panCue"):
			lines.append(ticket.context.panLabel+"  ·  "+ticket.context.panCue)
	for notice in snapshot.get("panNotices",[]):
		lines.append(notice.message)
	return lines

static func pan_summary(lines: Array[String]) -> String:
	if lines.size()<=4:return "    /    ".join(lines)
	var by_state: Dictionary={}
	for text in lines:
		var parts:=text.split("·")
		var state:=parts[-1].strip_edges()
		if not by_state.has(state):by_state[state]=[]
		by_state[state].append(parts[0].trim_prefix("Pan ").strip_edges())
	var groups: Array[String]=[]
	for state in by_state:
		groups.append(state+"   "+", ".join(by_state[state]))
	return "    /    ".join(groups)

# Only display information the server has already revealed to this worker.
func watch_other_tickets(tasks: Array) -> void:
	var best:=0
	var message:=""
	for ticket in tasks:
		var context: Dictionary=ticket.context
		if ticket.id==task_id:continue
		var level:=0
		var source:=""
		var reading:=""
		if not ticket.claimedByCharacterId and context.get("sense"):
			level=20
			source="Server call"
			reading=context.sense
		elif context.get("kitchenSense"):
			level=10
			source="Kitchen"
			reading=context.kitchenSense
		else:continue
		level+=int(URGENCY.get(reading,0))
		if level<=best:continue
		best=level
		var table: String=game.current_task_panel.table_names.get(ticket.partyId,"")
		message=source+("    ·    "+table if table else "")+"    ·    "+reading
	var pans:=pan_messages(game.latest_snapshot,game.bootstrap.character.id,task_id)
	if pans:message=pan_summary(pans)
	cue.visible=not message.is_empty()
	cue.text=message
	if cue.visible:
		cue.add_theme_color_override("font_color",UI.GOLD if game.latest_snapshot.get("panNotice") else MINT)
		var width:=clampf(cue.get_theme_font("font").get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+72.,280.,1536.)
		cue.size.x=width
		cue.position.x=roundf(800.-width*.5)

func send_pan(operation: String) -> void:
	if finished or waiting or phase!=int(last_seen.phaseIndex):return
	waiting=true
	release.disabled=true
	risk.disabled=true
	workspace.buttons[0].disabled=true
	workspace.queue_redraw()
	var payload:={"taskId":task_id,"phase":phase}
	if operation=="start" and stove_id:
		payload.applianceId=stove_id
		payload.position=workspace.chosen
	if pan_active:payload.rotation=roundi(absf(workspace.turn_degrees))
	if operation=="turn":payload.action=phase_actions[int(risky)]
	stepping_away=operation=="leave"
	if operation=="start":
		if drawer.protein:payload.thicknessPct=drawer.chosen
		help.text="Starting your pan…"
		sync_grill()
	if operation=="turn":help.text="Turning the food…"
	command=game.realtime.send_command("kitchen."+operation,game.current_shift_id,payload)
	if stepping_away:close()

func cook_pan() -> void:
	if between_orders:return
	if stove_id and (not camera.settled or workspace.grill_focus<0):return
	if not pan_active and (not game.latest_snapshot.get("kitchen",{}).get("available") or not drawer.available()):return
	send_pan("turn" if pan_active else "start")

func sync_grill() -> void:
	if not is_instance_valid(grill_queue):return
	grill_queue.refresh(game,task_id,waiting or not claim_pending.is_empty())
	var meal: Dictionary=last_seen.get("challenge",{}).get("recipe",{}) if not between_orders else {}
	drawer.refresh(game.latest_snapshot.get("proteinDrawer",[]),task_id,meal,waiting or pan_active or between_orders)
	if stove_id:drawer.visible=not between_orders and not pan_active and not drawer.protein.is_empty()
	if not is_instance_valid(workspace):return
	workspace.sync_grill(game.latest_snapshot.get("kitchen",{}),game.latest_snapshot.get("tasks",[]),
		game.bootstrap.character.id,task_id,game.current_task_panel.table_names)
	if stove_id and between_orders:
		help.text="Choose a grill order or select your pan." if grill_queue.tickets else "No grill orders yet."
		pan_tip.text="Select a pan to check it. Step away to keep cooking." if grill_queue.tickets else ""

func _focus_pan(ticket: Dictionary,from_current: bool) -> void:
	var payload:={"taskId":ticket.id,"phase":ticket.phaseIndex}
	if from_current:
		payload.merge({"from":task_id,"fromPhase":phase,"rotation":roundi(absf(workspace.turn_degrees))})
	waiting=true
	release.disabled=true
	risk.disabled=true
	focused_ticket=ticket.duplicate()
	help.text="Switching to "+game.current_task_panel.order_label(ticket.context)+"…"
	command=game.realtime.send_command("kitchen.focus",game.current_shift_id,payload)
	sync_grill()

func _change_ticket(ticket: Dictionary) -> void:
	if is_instance_valid(pick_panel):pick_panel.hide()
	between_orders=false
	task_id=ticket.id
	last_seen=ticket.duplicate()
	phase=-1
	deadline_ms=0
	received=false
	waiting=false
	pan_active=false
	result.text=""
	effect.text=""
	effect.tooltip_text=""
	countdown.text=""
	show_target(ticket)
	_release_style()

func _release_style() -> void:
	release.disabled=false
	release.show()
	release.text="Step away"
	release.tooltip_text="Give the unfinished ticket back to the crew. Completed steps stay on the ticket."
	UI.skin(release,INK,INK,Color("225c79"),27)

func select_grill_food(ticket: Dictionary) -> void:
	if finished or waiting or claim_pending or ticket.id==task_id:return
	if stove_id and not game.current_floor.floor_hud.can_start(ticket):return
	if ticket.context.get("panActive"):
		if ticket.claimedByCharacterId!=game.bootstrap.character.id:return
		_focus_pan(ticket,not between_orders)
		return
	if ticket.get("claimedByCharacterId") or not game.latest_snapshot.get("kitchen",{}).get("available"):return
	# These commands share the normal ordered batch. Changing the active
	# recipe does not close the grill, start heat or occupy another burner.
	if pan_active:
		game.realtime.send_command("kitchen.leave",game.current_shift_id,{
			"taskId":task_id,"phase":phase,"rotation":roundi(absf(workspace.turn_degrees))})
	elif not between_orders:
		game.realtime.send_command("task.release",game.current_shift_id,{"taskId":task_id})
	_change_ticket(ticket)
	_claim(ticket)

func update_burners() -> void:
	if between_orders or waiting or pan_active or not pan_tip.visible or not is_instance_valid(workspace):return
	var kitchen: Dictionary=game.latest_snapshot.get("kitchen",{})
	var capacity:=int(kitchen.get("capacity",0))
	var available:=int(kitchen.get("available",0))
	if stove_id:
		capacity=workspace.grill.size()
		available=capacity-kitchen.get("burners",[]).filter(func(p):return p.applianceId==stove_id).size()
	var blocked:=""
	if not capacity:
		pan_tip.text="The owner needs to install or repair a range before this can cook."
		blocked="No working burners"
	elif not available:
		pan_tip.text="Every burner here is in use."
		blocked="All burners in use"
	elif drawer.protein and not drawer.available():
		pan_tip.text="No cuts left at this thickness. Choose another pile or ask the chef to restock."
		blocked="Pick another cut"
	elif drawer.protein:
		pan_tip.text=drawer.select_label()+"   ·   Click a free burner to move the cut."
	else:
		pan_tip.text="%d of %d shared burners free. Your pan keeps cooking if you step away."%[available,capacity]
	workspace.burner_status(blocked)
	risk.disabled=not blocked.is_empty()

func toggle_risk() -> void:
	if waiting or finished:return
	risky=not risky
	style_risk()

func style_risk() -> void:
	risk.text="Risky" if risky else "Controlled"
	risk.tooltip_text="Choose how you handle this step. Risky actions earn less base score and may cause incidents."
	UI.skin(risk,Color("924031") if risky else SEA,Color("8de1cf"),Color("35748b"),26)

func snapshot(tasks: Array) -> void:
	if await_queue and _continue_station(tasks):return
	if finished:return
	var version:=int(game.latest_snapshot.get("version",0))
	if version<seating_version:return
	if is_instance_valid(workspace) and workspace.has_method("set_orders"):workspace.set_orders(game.latest_snapshot.get("pass",[]),task_id,int(game.latest_snapshot.get("serverTime",0)))
	watch_other_tickets(tasks)
	sync_grill()
	if between_orders:return
	for task in tasks:
		if task.id!=task_id:continue
		# A snapshot can be older than receipts for steps in the preceding
		# packet. Do not rewind a locally advanced recipe while it catches up.
		if int(task.phaseIndex)<phase and (pending_inputs or task.claimedByCharacterId==game.bootstrap.character.id):return
		if claim_pending and not task.claimedByCharacterId:
			update_burners()
			return
		# Once a pan starts the server hides the step target and clock.
		# Keep this attended illustration alive until an explicit turn or exit.
		if task.claimedByCharacterId==game.bootstrap.character.id and task.context.get("panActive"):
			if is_instance_valid(workspace):
				workspace.pan_cue=task.context.get("panCue","")
				last_seen.context=task.context
			return
		if task.claimedByCharacterId==game.bootstrap.character.id and task.get("challenge"):
			if task.challenge.has("seating"):seating_version=version
			received=true
			last_seen=task
			if task.challenge.get("timeLimitMs",0)>0:
				deadline_ms=Time.get_ticks_msec()+int(task.challenge.timeLimitMs)-int(task.get("elapsedMs",0))
			if not waiting and phase!=int(task.phaseIndex):display_step()
			update_burners()
		elif received and not waiting:
			if _other_food():_browse_grill()
			else:close()
		return
	if not waiting and not claim_pending:
		game.show_status("This ticket is no longer available.")
		if _other_food():_browse_grill()
		else:close()

func _other_food() -> bool:
	if not is_instance_valid(grill_queue):return false
	if stove_id:return not grill_queue.tickets.is_empty() and not game.latest_snapshot.get("vitals",{}).get("exhausted",false)
	for ticket in game.latest_snapshot.get("tasks",[]):
		if ticket.id==task_id or ticket.get("challengeKind")!="sear":continue
		if not ticket.claimedByCharacterId or ticket.claimedByCharacterId==game.bootstrap.character.id:return true
	return false

# The last step can end while the cook has several other pans over heat.
# Stay at the station without choosing a new order on the cook's behalf.
func _browse_grill() -> void:
	between_orders=true
	task_id=""
	phase=-1
	received=false
	pan_active=false
	waiting=false
	claim_pending=""
	command=""
	focused_ticket={}
	countdown.text=""
	order_title.text="Shared burners"
	order_title.tooltip_text=""
	table_clock.hide()
	step_label.text="GRILL"
	help.text="Choose your next pan or claim another order."
	pan_tip.visible=true
	pan_tip.text="Other food keeps cooking. Select a pan to check it."
	release.disabled=false
	release.show()
	release.text="Leave grill"
	release.tooltip_text="Leave your pans cooking at full heat."
	risk.hide()
	if is_instance_valid(workspace):
		workspace.finish_pan()
		if stove_id:
			result.text=""
			effect.text=""
			sync_grill()
			return
		if not is_instance_valid(pick_panel):
			pick_panel=Panel.new()
			pick_panel.add_theme_stylebox_override("panel",UI.box(Color("e4f4ed"),Color.TRANSPARENT,24))
			UI.place(panel,pick_panel,Rect2(745,176,260,457))
			UI.mark(pick_panel,"cook",84,73,90,SEA)
			UI.text(pick_panel,Rect2(14,179,232,56),"Pick a pan",25,INK,840,CENTER)
			var body:=UI.text(pick_panel,Rect2(24,241,212,107),"Switch to food already cooking or choose an open grill order.",18,INK,620,CENTER)
			body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		pick_panel.show()
		pick_panel.move_to_front()
	sync_grill()

static func cleanup_summary(task: Dictionary, work: Dictionary) -> String:
	var queue: String=task.context.cleanup
	var kind: String=task.get("challengeKind","")
	var count:=int(work.get(queue,0))
	if queue=="maintenance":
		if task.context.get("damageReport"):return "Repair the damaged equipment."
		if task.context.get("reporter"):return "%s reported a clogged drain."%task.context.reporter
		return "Check the blocked drain."
	if queue=="spills":return str(task.context.get("event","Mop the wet floor."))
	if queue=="dishes" and work.get("pans",0):
		var n:=int(work.pans)
		if kind=="rack":return "%d for the rack   ·   %d for hand washing"%[count-n,n]
		return "%d dirty   ·   %d pan%s first"%[count,n,"s" if n!=1 else ""]
	var amount:="%d dirty dish%s"%[count,"" if count==1 else "es"] if queue=="dishes" else "%d waste item%s"%[count,"" if count==1 else "s"]
	var limit:=int(work.get("capacity",{}).get(kind,0))
	if limit and count>limit:amount+="   ·   Up to %d per load"%limit
	return amount

# Only fulfilled order details reach a kitchen or bar ticket. Never echo
# answers into the guest's conversation, even during a retry.
static func serving_details(trial: Dictionary) -> String:
	if trial.has("conversation"):return ""
	var recipe: Dictionary=trial.get("recipe",{})
	var wish: Dictionary=recipe.get("servingRequest",{})
	if wish.is_empty():return ""
	var parts:=PackedStringArray()
	if wish.get("temperature"):parts.append(str(wish.temperature))
	if wish.get("modifiers"):parts.append(", ".join(wish.modifiers))
	if wish.get("sideModifiers"):parts.append(str(recipe.get("side","Side"))+" with "+", ".join(wish.sideModifiers))
	return "   ·   ".join(parts)

func wash_status() -> void:
	countdown.text=""
	effect.text=""
	if phase==0:result.text=last_receipt

func _process(_delta: float) -> void:
	if workspace is HostEscort:return
	if stove_id:
		camera.update(_delta)
		if not camera.active:
			close()
			return
		if is_instance_valid(workspace):workspace.project_burners()
	if not received or waiting or finished or not is_instance_valid(countdown):return
	if table_clock.visible:
		table_clock.text=Target.live(last_seen.context,int(game.latest_snapshot.get("serverTime",0)))
	if last_seen.challenge.has("conversation") or last_seen.context.get("prebus"):
		countdown.text=""
		return
	if last_seen.challenge.kind in ["scrub","spill"]:
		wash_status()
		return
	# A timed input is separate from a ticket's due time or food readiness.
	var kitchen: bool=last_seen.context.has("kitchenSense")
	if kitchen and (not deadline_ms or last_seen.challenge.kind=="sear"):
		countdown.text=last_seen.context.kitchenSense
		countdown.add_theme_color_override("font_color",SEA)
		return
	var server_ms: int=Time.get_ticks_msec()+game.realtime.clock_offset if game.realtime.authenticated else int(game.latest_snapshot.get("serverTime",0))
	# The course already has a public table target. Show a second countdown
	# only for a timed input such as a pour, never the internal wait window.
	var seconds: float=INF if kitchen or table_clock.visible or not last_seen.has("dueAt") else (last_seen.dueAt-server_ms)/1000.
	var subtitle:="Ticket"
	if deadline_ms!=0 and (deadline_ms-Time.get_ticks_msec())/1000.<=seconds:
		seconds=(deadline_ms-Time.get_ticks_msec())/1000.
		subtitle="Step"
	if is_inf(seconds):
		countdown.text=""
		return
	countdown.text=("%s   %.1fs"%[subtitle,seconds]) if seconds>0. else ("Too late" if subtitle=="Step" else "%.1fs late"%-seconds)
	countdown.add_theme_color_override("font_color",Color("bb492e") if seconds<3 else SEA)

func show_local_step(index: int) -> void:
	# Advance through prepared steps immediately. The server still owns
	# assignment, scoring and payout, and may reject a conflicting claim.
	last_seen=last_seen.duplicate()
	last_seen.phaseIndex=index
	last_seen.phase=last_seen.steps[index]
	last_seen.challenge=last_seen.phase.challenge
	received=true
	waiting=false
	risk.disabled=false
	var limit:=int(last_seen.challenge.timeLimitMs)
	deadline_ms=Time.get_ticks_msec()+limit if limit>0 else 0
	display_step()

func display_step() -> void:
	if is_instance_valid(workspace):
		workspace.hide()
		workspace.queue_free()
	var challenge: Dictionary=last_seen.challenge
	phase=int(last_seen.phaseIndex)
	phase_actions=last_seen.phase.actions
	if last_seen.context.get("escortRequired"):
		panel.hide()
		workspace=HostEscort.new()
		add_child(workspace)
		workspace.setup(self,last_seen)
		return
	var serving:bool=challenge.kind=="tray" and challenge.get("recipe",{}).has("serving")
	if serving:
		workspace=preload("res://scripts/table_delivery.gd").new()
		activity_title.text="Serve the table"
	elif challenge.has("turnover"):workspace=preload("res://scripts/turnover.gd").new()
	elif challenge.has("service") or challenge.has("seating"):workspace=preload("res://scripts/table_service.gd").new()
	elif stove_id:workspace=StoveControls.new()
	else:workspace=make_station(challenge.kind)
	if stove_id:_mount_stove()
	else:UI.place(panel,workspace,Rect2(42,176,960,460))
	if last_seen.get("partyId"):workspace.set_meta("party_id",last_seen.partyId)
	if challenge.kind=="sear" and not stove_id:
		workspace.live_grill=true
		workspace.pan_pressed.connect(cook_pan)
		workspace.food_selected.connect(select_grill_food)
	elif challenge.kind!="sear":workspace.played.connect(submit)
	if challenge.has("conversation"):
		if is_instance_valid(reply):reply.hide()
		# A quick reopen can reuse the old claimed snapshot before the
		# server processes a release. Remember IDs only for this shift.
		var board: Node=game.current_task_panel
		var heard: Dictionary=board.get_meta("heard_orders",{})
		var key:=task_id+"/"+str(phase)
		if heard.has(key) and challenge.conversation.part!="tone":
			challenge=challenge.duplicate(true)
			challenge.conversation.seen=true
			challenge.conversation.line=""
			challenge.conversation.laughAtMs=0
		heard[key]=true
		board.set_meta("heard_orders",heard)
		var seat:=maxi(1,int(challenge.conversation.get("speaker",{}).get("seat",1)))
		workspace.guest_style=preload("res://scripts/guest_reaction.gd").guest_style(game,str(last_seen.get("partyId","")),seat)
	var pieces:Array=last_seen.context.get("washPieces",[])
	var pan_wash: bool=challenge.kind=="scrub" and not challenge.has("washLoad") and last_seen.context.get("cleanup")=="dishes" and (pieces[phase].residue=="pan" if phase<pieces.size() else game.latest_snapshot.get("cleanup",{}).get("pans",0)>phase)
	if challenge.has("balance") and last_seen.phaseCount>1 and last_seen.get("partyId"):
		workspace.load_action="Carry to table"
		workspace.load_seats=last_seen.context.get("loadSeats",[])
		if is_instance_valid(game.current_task_panel):
			workspace.load_table=game.current_task_panel.table_names.get(last_seen.partyId,"Table")
	workspace.setup(challenge.merged({"panWash":true}) if pan_wash else challenge,phase)
	if stove_id:workspace.bind_surface(game.current_floor,camera,stove_id)
	if workspace.has_method("set_orders"):workspace.set_orders(game.latest_snapshot.get("pass",[]),task_id,int(game.latest_snapshot.get("serverTime",0)))
	if challenge.kind=="sear":sync_grill()
	var unit: String={"scrub":"PLATE","spill":"AREA"}.get(challenge.kind,"STEP")
	if challenge.get("surface"):unit="AREA"
	if pan_wash:unit="PAN"
	step_label.text="%s  %d / %d"%[unit,phase+1,last_seen.phaseCount]
	if challenge.has("washLoad"):
		step_label.text="Sort" if challenge.kind=="rack" else "Dish %d / %d"%[phase+1,int(last_seen.context.get("rackPieces",int(last_seen.phaseCount)-1))]
	if challenge.has("conversation"):
		help.text={"tone":"Greeting","drink":"Drinks","main":"Main course","side":"Side dish",
			"starter":"Appetizer","dessert":"Dessert","refill":"Refill"}.get(challenge.conversation.part,"")
		effect.text=""
		risk.hide()
		risky=false
		return
	help.text=workspace.instruction
	help.size.y=35 if challenge.kind=="sear" else 69
	pan_tip.visible=challenge.kind=="sear"
	if pan_tip.visible:update_burners()
	effect.text=challenge.assist
	if challenge.has("turnover"):
		var covers:=int(challenge.turnover.covers)
		effect.text="Ready the table to seat another party."
		if covers:
			effect.text="Carry %d dishes to the pit after pickup."%(2*covers) if game.latest_snapshot.get("layout",{}).get("walkToWork") else "%d dishes will go to the pit."%(2*covers)
	if last_seen.rivalry:effect.text="Rival challenge   ·   "+effect.text
	var details:=serving_details(challenge)
	effect.tooltip_text=effect.text if details else ""
	effect.mouse_filter=Control.MOUSE_FILTER_PASS if details else Control.MOUSE_FILTER_IGNORE
	if details:effect.text=details
	if phase==0:result.text=last_receipt
	risk.visible=phase_actions.size()>1 and not serving and not challenge.has("turnover") and challenge.kind not in ["scrub","spill"]
	if challenge.kind in ["scrub","spill"]:wash_status()
	risky=false
	style_risk()

func submit(inputs: Array) -> void:
	if waiting or finished or phase<0:return
	last_receipt=""
	waiting=true
	risk.disabled=true
	command=game.realtime.send_command("task.action",game.current_shift_id,{
		"taskId":task_id,"phase":phase,"inputs":inputs,"action":phase_actions[int(risky)]})
	pending_inputs[command]=phase
	if last_seen.challenge.get("stains",{}).has("machine") or last_seen.context.get("canId") or last_seen.context.get("cleanLoad"):
		# Keep this plate on screen until we know which marks survived.
		release.disabled=true
		release.hide()
		help.text="Rinsing…" if last_seen.challenge.kind=="scrub" else "Sorting…"
		return
	if phase+1>=int(last_seen.phaseCount) or _leaving_pass():
		release.disabled=true
		release.hide()
		risk.hide()
	if is_conversation(last_seen):
		# Only the server knows the reaction and the next request.
		release.disabled=true
		workspace.hide()
		if is_instance_valid(reply):
			reply.text="Waiting for the guest…"
			reply.show()
		result.text=""
	elif _leaving_pass():
		release.disabled=true
	elif phase+1<int(last_seen.phaseCount) and last_seen.get("steps") and last_seen.steps[phase+1]:
		result.text=""
		show_local_step(phase+1)
	elif phase+1==int(last_seen.phaseCount):
		result.text=""

func reject_input(id: String) -> void:
	if workspace is HostEscort and workspace.keys.has(id):
		game.realtime.send_command("task.release",game.current_shift_id,{"taskId":task_id})
		close()
		return
	if not finished and id==command and id!=claim_pending and not focused_ticket and waiting and not pan_active and is_instance_valid(drawer) and is_instance_valid(workspace) and workspace._game.get("kind")=="sear":
		waiting=false
		release.disabled=false
		workspace.buttons[0].disabled=false
		help.text=workspace.grill_instruction()
		sync_grill()
		update_burners()
		return
	if not finished and focused_ticket and id==command and is_instance_valid(workspace):
		focused_ticket={}
		waiting=false
		release.disabled=false
		risk.disabled=false
		help.text="That pan is unavailable. Choose another."
		sync_grill()
		return
	if not finished and (id==command or id==claim_pending or pending_inputs.has(id)):close()

func acknowledge(id: String, data: Dictionary) -> void:
	if workspace is HostEscort and workspace.keys.has(id):
		workspace.receipt(id,data)
		return
	if id==claim_pending:
		claim_pending=""
		if not finished and data.get("claimed") and (data.get("challenge",{}).has("seating") or last_seen.context.get("cleanup")=="dishes"):
			seating_version=maxi(seating_version,int(data.get("claimVersion",0)))
			if not received:
				last_seen=last_seen.duplicate()
				last_seen.challenge=data.challenge
				last_seen.phaseIndex=data.phaseIndex
				received=true
				display_step()
		if is_instance_valid(grill_queue):sync_grill()
	var queued:=pending_inputs.has(id)
	pending_inputs.erase(id)
	if not finished and queued and id!=command and data.has("score"):
		show_assessment(data)
	if finished or id!=command:return
	if data.get("exhausted") and not data.get("completed"):
		close()
		return
	if data.get("rewash") or data.get("retrySort"):
		last_seen=last_seen.duplicate()
		last_seen.challenge=data.challenge
		waiting=false
		release.disabled=false
		release.show()
		display_step()
		result.text="Still stuck on. Scrub the remaining marks." if data.get("rewash") else str(data.outcome)
		result.add_theme_color_override("font_color",UI.GOLD)
		return
	if (data.get("washed") or last_seen.get("context",{}).get("canId")) and not data.get("completed"):
		release.show()
		release.disabled=false
	if data.get("panAway"):
		close()
		return
	if data.get("panActive"):
		if data.get("focused") and focused_ticket:
			_change_ticket(focused_ticket)
			focused_ticket={}
			last_seen.challenge=data.challenge
			received=true
			display_step()
		pan_active=true
		if stove_id:workspace.chosen=int(data.get("position",workspace.chosen))
		workspace.show_pan(float(data.panScale),int(data.get("heatedMs",0)))
		workspace.turn_degrees=float(data.get("rotation",0.))
		help.text=data.panLabel+"    /    "+workspace.grill_instruction()
		pan_tip.text="Tap food to check it or switch pans. Choose an open order to add it."
		if data.get("portion"):
			var portion: Dictionary=data.portion
			var pct:=int(portion.thicknessPct)
			var cut:="0% change" if pct==0 else "%d%% %s"%[absi(pct),"thicker" if pct>0 else "thinner"]
			pan_tip.text=cut+"   ·   Drag a quarter turn. Press F to check."
		release.text="Step away"
		release.tooltip_text="Leave the pan cooking at full heat. Visit Kitchen to check it and turn it."
		UI.skin(release,SEA,SEA,Color("118d94"),26)
		release.disabled=false
		risk.disabled=false
		waiting=false
		sync_grill()
		return
	if not data.has("score"):return
	if _leaving_pass() and not data.get("completed"):
		var table:String=game.current_task_panel.table_names.get(last_seen.partyId,"the table")
		game.show_status("Take the tray to "+table+".")
		close()
		return
	if pan_active:
		pan_active=false
		workspace.finish_pan()
		_release_style()
	show_assessment(data)
	var reading:bool=data.get("waitingForDrinks",false)
	if data.completed or reading:
		if is_instance_valid(reply):reply.text="Still reading the menu…" if reading else "Ticket complete"
		var correction:Dictionary=data.get("servingCorrection",{})
		if is_instance_valid(workspace) and workspace.has_method("serve_result"):
			workspace.serve_result(correction)
		var report:=Target.receipt(data)
		if correction or report:
			help.text="Wrong seat. Moving the order…" if correction else report
			help.size.y=69
			help.add_theme_color_override("font_color",Color("9b3e22"))
		cue.hide()
		pan_tip.hide()
		release.disabled=true
		release.hide()
		countdown.text=""
		risk.hide()
		effect.text=""
		if data.has("restored"):effect.text="Clean"
		if data.has("cleared"):
			var count:=int(data.cleared)
			effect.text={"dishes":"Dishes clean","trash":"Waste cleared","spills":"Spill cleared","maintenance":"Repair complete"}.get(last_seen.context.cleanup,"") if count else ""
		if data.get("handoff") and not is_conversation(last_seen):
			var table: String=game.current_task_panel.table_names.get(last_seen.partyId,"Table")
			effect.text+="    ·    "+table+"   /   "+data.handoff
		if data.get("guestResult",{}).get("cents") and not data.guestResult.served:effect.text="Order lost."
		finished=true
		if correction:
			for seconds in range(ceili(float(correction.seconds)),0,-1):
				countdown.text="Correcting   %ds"%seconds
				await get_tree().create_timer(minf(1.,float(correction.seconds)-seconds+1.)).timeout
				if not is_inside_tree():return
			countdown.text=""
			help.text="Order corrected"
			if report:help.text+="\n"+report
		if is_instance_valid(reaction):await reaction.tree_exited
		if not is_inside_tree():return
		if not reading and not correction and not data.get("exhausted") and not stove_id:
			await_queue=true
			if _continue_station(game.latest_snapshot.get("tasks",[])):return
		continue_button=UI.button(risk.get_parent(),Rect2(761,32,205,57),"Continue   E",dismiss_result,18)
		UI.skin(continue_button,SEA,SEA,Color("009693"),27)
		return
	# Keep accepting snapshots while the camera is away, but do not consume
	# a single word of the next request until the player can see the guest.
	if is_instance_valid(reaction):await reaction.tree_exited
	if finished or not is_inside_tree():return
	waiting=false
	if is_conversation(last_seen):release.disabled=false
	risk.disabled=false
	# A receipt can precede or follow the snapshot. Keep the predicted step
	# or display an already received new one. A pan may still need its next
	# challenge from the server. Never reapply a pre-claim snapshot here.
	if data.get("nextPhaseIndex")!=null and phase<int(data.nextPhaseIndex) and int(last_seen.phaseIndex)==int(data.nextPhaseIndex):
		display_step()

# Only chain work already waiting when the previous ticket leaves the queue.
# A later arrival should never interrupt someone reading a final result.
func _continue_station(tasks:Array) -> bool:
	if tasks.any(func(t):return t.id==task_id):return false
	await_queue=false
	if game.latest_snapshot.get("vitals",{}).get("exhausted"):return false
	var next:=next_at_station(last_seen,tasks)
	if not next:return false
	var hud=game.current_floor.get("floor_hud")
	if is_instance_valid(hud) and not hud.can_start(next):return false
	if is_instance_valid(continue_button):
		continue_button.hide()
		continue_button.queue_free()
		continue_button=null
	last_receipt=result.text.get_slice("\n",0)
	finished=false
	if is_instance_valid(workspace):workspace.hide()
	if is_instance_valid(reply):
		reply.text="Listening…"
		reply.show()
	_change_ticket(next)
	activity_title.text=station_title(next)
	help.add_theme_color_override("font_color",INK)
	help.text="Next order…" if is_conversation(next) else "Next up…"
	step_label.text=""
	_claim(next)
	result.text=last_receipt
	return true

static func next_at_station(previous:Dictionary,tasks:Array) -> Dictionary:
	var dishes:bool=previous.context.get("cleanup")=="dishes"
	var conversation:=is_conversation(previous)
	# Picking something up, carrying it, moving to another station or
	# lighting a burner always requires a separate action.
	if not dishes and not conversation and previous.get("challengeKind") not in ["prep","inspect","pour"]:return {}
	for t in tasks:
		if t.id==previous.id or t.get("claimedByCharacterId") or t.get("state","open")!="open":continue
		if t.context.get("practice") or t.context.get("guestChallenge"):continue
		if dishes:
			if t.context.get("cleanup")=="dishes":return t
		elif conversation:
			if previous.get("partyId") and t.get("partyId")==previous.partyId and is_conversation(t):return t
		elif t.get("activityId")==previous.get("activityId") and t.get("challengeKind")==previous.challengeKind:
			if previous.get("stop",{}).get("x")!=t.get("stop",{}).get("x"):continue
			if previous.get("stop",{}).get("y")!=t.get("stop",{}).get("y"):continue
			return t
	return {}

func _leaving_pass() -> bool:
	return phase==0 and last_seen.get("challengeKind")=="tray" and int(last_seen.phaseCount)>1 and game.latest_snapshot.layout.get("walkToWork",false)

func show_assessment(data: Dictionary) -> void:
	if is_conversation(last_seen):
		result.text="%s   ·   %d%%"%[str(data.get("outcome","Service")),int(data.score)]
		result.add_theme_color_override("font_color",MINT if data.get("success",false) else UI.GOLD)
		return
	result.text=Scores.receipt(data)
	if data.get("bussed"):
		result.text+=("   ·   Carry %d dishes to the pit" if game.latest_snapshot.get("layout",{}).get("walkToWork") else "   ·   %d dishes sent to the pit")%int(data.bussed)
	if data.get("assessment"):
		var detail:=Scores.plates(data.assessment)
		result.text+="\n"+(detail if detail else "%s   ·   Action score %d%%"%[data.outcome,data.score])
	result.add_theme_color_override("font_color",MINT if data.get("success",false) else UI.GOLD)

func dismiss_result() -> void:
	if not is_instance_valid(continue_button):return
	await_queue=false
	continue_button.hide()
	continue_button.queue_free()
	continue_button=null
	if _other_food():
		finished=false
		_browse_grill()
	else:close()

func return_ticket() -> void:
	if is_instance_valid(continue_button):
		dismiss_result()
		return
	if finished or stepping_away or release.disabled or not release.visible:return
	if between_orders:
		close()
		return
	if pan_active:
		send_pan("leave")
		return
	if not finished and not (waiting and pending_inputs.has(command) and phase+1==int(last_seen.phaseCount)):
		game.realtime.send_command("task.release",game.current_shift_id,{"taskId":task_id})
		game.show_status("Progress saved.")
	close()

func close() -> void:
	if workspace is HostEscort:workspace.restore()
	_leave_stove()
	finished=true
	if is_instance_valid(game.current_floor):
		game.current_floor.set_process(true)
		game.current_floor.visits_blocked=false
	if is_instance_valid(game.current_task_panel):
		game.current_task_panel.selected_task={}
		game.current_task_panel.show_empty_detail()
		game.current_task_panel.highlight_ticket()
	game.activity_window=null
	hide()
	queue_free()

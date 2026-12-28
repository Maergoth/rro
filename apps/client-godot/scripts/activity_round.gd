extends Control
const Clearance=preload("res://scripts/shift_clearance.gd")
const Bindings=preload("res://scripts/control_bindings.gd")
const Content=preload("res://scripts/content_bindings.gd")
const GrillQueue=preload("res://scripts/grill_queue.gd")
const SideBatches=preload("res://scripts/side_batches.gd")
const PassStatus=preload("res://scripts/pass_status.gd")
const TableDelivery=preload("res://scripts/table_delivery.gd")
const TablesideDelivery=preload("res://scripts/tableside_delivery.gd")
const TrayBalance=preload("res://scripts/tray_balance.gd")
const TablesideOrder=preload("res://scripts/tableside_order.gd")
const TablesidePayment=preload("res://scripts/tableside_payment.gd")
## Created exclusively by Start activity. A snapshot may update a round the
## player already opened, but can never create one or change the ticket ID.
const UI=preload("res://scripts/atlas_ui.gd")
const Scores=preload("res://scripts/work_scores.gd")
const Target=preload("res://scripts/recipe_target.gd")
const BarTickets=preload("res://scripts/bar_tickets.gd")
const HotBrew=preload("res://scripts/hot_brew.gd")
var private_clock:=false

static func hide_drink_time(task:Dictionary,skills:Dictionary) -> bool:
	var ctx:Dictionary=task.get("context",{})
	if task.get("activityId")!="server-beverage-discovery" and task.get("challengeKind")!="pour" and not ctx.get("drinkOnly") and ctx.get("part")!="refill" and not (task.get("activityId")=="server-contextual-greeting" and task.get("phaseIndex",0)>0):
		return false
	return not BarTickets.can_time(skills,task)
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
	"pour":"Pour Drinks","scrub":"Wash the dishes","rack":"Wash and sort","prep":"Prep the order",
	"sear":"Work the grill","inspect":"Plate the order","staff":"Lineup drill","dispatch":"Direct the rush",
	"spill":"Mop a spill","maintenance":"Maintenance","trash":"Sort the trash","restock":"Refill dispensers"
}
var game
var task_id: String
var panel: Panel
var shade: ColorRect
var step_label: Label
var help: Label
var effect: Label
var result: Label
var countdown: Label
var deadline_ms:=0
var release: Button
var turn_away: Button
var footer: Panel
var pan_tip: Label
var cue: Label
var pan_active:=false
var pan_operation:=""
var stepping_away:=false
var workspace
var reaction: Control
var waiting:=false
var phase:=-1
var phase_actions: Array=[]
var command:=""
var last_seen: Dictionary
var finished:=false
var continue_button:Button
var received:=false
var pending_inputs: Dictionary={}
var claim_pending:=""
var _check_reply:Dictionary={}
var seating_version:=-1
var focused_ticket: Dictionary={}
var order_title: Label
var table_clock: Label
var activity_title:Label
var reply: Label
var grill_queue
var grill_target
var side_rail:SideBatches
var side_tab:Button
const HostEscort=preload("res://scripts/host_escort.gd")
var stove_id:=""
var pouring:=false
var redo_pour:Button
var keep_pour:Button
var pours:Array=[]
var pour_feedback:=PackedStringArray()
var fountain:=preload("res://scripts/fountain_camera.gd").new()
var camera:=preload("res://scripts/grill_camera.gd").new()
const StoveControls=preload("res://scripts/stove_controls.gd")
var drawer
var between_orders:=false
var await_queue:=false
var last_receipt:=""
var pick_panel: Panel
var notebook: Control
var order_command:=""
const GuestId=preload("res://scripts/guest_id.gd")
var inspection:GuestId
var course_draft:Dictionary={}
var course_part:=""
var sending_course:=false
var via_tablet:=false
var table_info:Dictionary={}
var greeting_face:ShaderMaterial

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
			Content.ACTIVITY_SERVER_TWO_BITE_CHECK:return "Two-bite check"
			Content.ACTIVITY_SERVER_DESSERT_CHECK_READ:return "Clear or box the meal"
			Content.ACTIVITY_SERVER_SPLIT_PAYMENT:return "Settle the check"
	return TITLES.get(task.get("challengeKind",""),task.label)

func ticket_title(task: Dictionary) -> String:
	if task.get("drinkLoads") or task.context.get("drinkLoad"):return "Drinks"
	if task.context.get("freePour"):return task.context.drinkLabel
	var tray: String=" · Dinner %d/%d"%[task.context.dinnerTray,task.context.dinnerTrays] if task.context.has("dinnerTray") else ""
	if is_conversation(task):
		var splits:Array=task.context.get("splitAfter",[])
		if splits:
			var after:=PackedStringArray()
			for seat in splits:after.append(str(int(seat)))
			return Bindings.hint("N   Notes   ·   Please split after seat ")+", ".join(after)+"."
		return Bindings.hint("N   Notes")+tray
	if task.context.get("turnover"):
		var table: Dictionary=task.context.turnover
		if table.get("prebus"):return "%s    /    %d finished    ·    Guests still seated"%[table.table,table.covers]
		return "%s    /    Party of %d    ·    Prepare for the next guests"%[table.table,table.guests]
	var subtitle: String=task.ownerRoleId.capitalize()+"    /    "+str(task.label)
	if task.context.get("menuId") or task.context.get("extra") or task.context.get("drinkOnly") or (task.get("challengeKind")=="pour" and task.context.get("drinkId")):
		var table: String=task.context.get("ticketLabel",game.current_task_panel.table_names.get(task.partyId,"House"))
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
	private_clock=hide_drink_time(task,BarTickets.skills(game.bootstrap.character))
	table_clock.text="" if private_clock else Target.live(ctx,int(game.latest_snapshot.get("serverTime",0)))
	table_clock.visible=not table_clock.text.is_empty()
	table_clock.tooltip_text="" if private_clock else Target.hint(ctx)
	order_title.size.x=387 if table_clock.visible else 622
	order_title.add_theme_color_override("font_color",Color("a64423") if ctx.get("recook") else SEA)

func setup(host,task: Dictionary) -> void:
	game=host
	via_tablet=task.get("viaTablet",false)
	task_id=task.id
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if task.get("challengeKind")=="sear" and is_instance_valid(game.current_floor.get("floor_hud")):
		var requested:String=task.get("applianceId","")
		for pan in game.latest_snapshot.get("kitchen",{}).get("burners",[]):
			if pan.taskId==task_id:requested=pan.applianceId
		stove_id=game.current_floor.floor_hud.stove_in_reach(requested)
		if not stove_id or not camera.begin(game.current_floor,stove_id,_stove_frame()):
			close()
			return
		game.current_floor.set_meta("overhead_grill",true)
	if task.get("challengeKind")=="pour" and not task.context.get("practice") and is_instance_valid(game.current_floor.get("floor_hud")):
		var counter:String=game.current_floor.floor_hud.fountain_in_reach()
		pouring=counter!="" and fountain.begin(game.current_floor,counter,_stove_frame())
		if pouring:game.current_floor.set_meta("overhead_grill",true)
	if not pouring and not stove_id and not task.context.get("escortRequired"):shade=UI.block(self,Rect2(0,0,1600,900),Color("092639b4"))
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
	footer=Panel.new()
	UI.place(panel,footer,Rect2(26,648,992,123))
	footer.add_theme_stylebox_override("panel",UI.box(INK,Color.TRANSPARENT,26))
	result=UI.text(footer,Rect2(26,7,730,52),"",18,MINT,780)
	effect=UI.text(footer,Rect2(26,56,724,59),"",17,WHITE,600)
	effect.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if is_conversation(task):
		reply=UI.text(panel,Rect2(42,323,960,146),"Joining the table…",29,INK,780,CENTER)
		if _at_table(task):
			panel.hide()
			shade.hide()
	game.send_movement(Vector2.ZERO)
	game.current_floor.set_process(false)
	if task.get("challengeKind")=="sear":
		drawer=preload("res://scripts/protein_drawer.gd").new()
		UI.place(self,drawer,Rect2(16,51,248,600))
		grill_target=preload("res://scripts/grill_target.gd").new()
		UI.place(self,grill_target,Rect2(16,78,248,600))
		grill_target.pan_action.connect(send_pan)
		grill_target.side_ready.connect(_side_controls)
		drawer.changed.connect(func():
			sync_grill()
			update_burners())
		grill_queue=GrillQueue.new()
		UI.place(self,grill_queue,Rect2(1336,51,248,798))
		grill_queue.selected.connect(select_grill_food)
		if stove_id:
			_style_stove()
			if not task_id:
				workspace=StoveControls.new()
				_mount_stove()
				workspace.setup({"kind":"sear","seed":0,"variant":0},0)
				workspace.bind_surface(game.current_floor,camera,stove_id)
				_browse_grill()
				return
	if pouring:
		panel.hide()
		release.reparent(self,false)
		release.position=Vector2(1344,77)
		footer.reparent(self,false)
		footer.position=Vector2(304,756)
		footer.add_theme_stylebox_override("panel",UI.box(Color("102b39ed"),Color("467083"),20,1))
	if task.context.get("escortRequired"):panel.hide()
	if TrayBalance.available(host,task) or TablesideDelivery.can_open(host,task) or TablesidePayment.can_open(host,task):
		panel.hide()
		if is_instance_valid(shade):shade.hide()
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

func _style_stove() -> void:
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
	# Keep the short action receipt below the grill instructions.
	result.position.y=2
	result.size.y=44
	effect.position.y=46
	effect.size.y=38
	effect.add_theme_font_size_override("font_size",16)
	footer.add_theme_stylebox_override("panel",UI.box(Color("0e2d42f5"),Color("467083"),22,1))
	var rail:=Panel.new()
	rail.add_theme_stylebox_override("panel",UI.box(Color("102f43f4"),Color("467083"),22,1))
	UI.place(panel,rail,Rect2(0,612,1044,70))
	rail.mouse_filter=Control.MOUSE_FILTER_IGNORE
	help.move_to_front()
	help.position=Vector2(21,613)
	help.size=Vector2(529,35)
	help.add_theme_font_size_override("font_size",17)
	help.add_theme_color_override("font_color",WHITE)
	pan_tip.move_to_front()
	pan_tip.position=Vector2(21,644)
	pan_tip.size=Vector2(529,34)
	pan_tip.add_theme_font_size_override("font_size",15)
	pan_tip.add_theme_color_override("font_color",MINT)
	drawer.position.y=78
	grill_queue.position.y=78
	grill_queue.appliance_id=stove_id
	if game.latest_snapshot.get("kitchen",{}).has("sideOrders"):
		side_tab=UI.button(grill_queue,Rect2(151,15,82,41),"Sides",_show_sides.bind(true),16)
		UI.skin(side_tab,SEA,MINT,Color("21948e"),16)
		side_rail=SideBatches.new()
		side_rail.worker=game.bootstrap.character.id
		UI.place(self,side_rail,Rect2(grill_queue.position,grill_queue.size))
		side_rail.setup("start",stove_id)
		side_rail.hide()
		side_rail.dismissed.connect(_show_sides.bind(false))
		side_rail.requested.connect(_send_side)

func _show_sides(active:bool) -> void:
	grill_queue.visible=not active
	side_rail.visible=active
	if active:
		sync_grill()
		side_rail.close.grab_focus()
	else:side_tab.grab_focus()

func _send_side(payload:Dictionary) -> void:
	if finished or waiting or _grill_in_use() or not stove_id:return
	game.realtime.send_command("kitchen.side",game.current_shift_id,payload)

func _check_side(id:String) -> void:
	if not is_instance_valid(side_rail) or _grill_in_use():return
	for pan in game.latest_snapshot.kitchen.get("sidePans",[]):
		if pan.id!=id or pan.applianceId!=stove_id or pan.state!="cooking":continue
		if int(pan.readyAt)<=_server_time():_send_side({"action":"finish","id":id,"applianceId":stove_id})
		else:_show_sides(true)
		return

func _mount_stove() -> void:
	UI.place(panel,workspace,Rect2(0,96,1044,580))
	workspace.live_grill=true
	workspace.pan_pressed.connect(cook_pan)
	workspace.pan_action.connect(send_pan)
	workspace.food_selected.connect(select_grill_food)
	workspace.side_selected.connect(_check_side)

func _exit_tree() -> void:
	_leave_stove()

func _leave_stove() -> void:
	if is_instance_valid(workspace) and workspace is TrayBalance:workspace.finish()
	if pouring:
		fountain.finish()
		if is_instance_valid(game) and is_instance_valid(game.current_floor):
			game.current_floor.remove_meta("overhead_grill")
		pouring=false
	if not stove_id:return
	camera.finish()
	if is_instance_valid(workspace):workspace.clear_cut()
	if is_instance_valid(game) and is_instance_valid(game.current_floor):
		game.current_floor.remove_meta("overhead_grill")
	stove_id=""

func arrange_notes(pad:Control) -> void:
	notebook=pad
	# The overhead grill and its two side rails must stay aligned with the camera.
	if not is_instance_valid(drawer):
		panel.position.x=85
		notebook.position.x=1155
	notebook.tree_exiting.connect(func():
		if is_instance_valid(panel):panel.position.x=278)

func _at_table(task:Dictionary) -> bool:
	var layout:Dictionary=game.latest_snapshot.get("layout",{})
	if not is_conversation(task) or not layout.get("walkToWork"):return false
	if task.context.get("deferredOrder") and not (via_tablet and layout.get("pos",{}).get("tablets")):return false
	if task.context.get("guestChallenge") or task.context.get("practice"):return false
	if not is_instance_valid(game.current_floor.get("iso")) or not game.current_floor.first_person:return false
	if task.get("challenge") and task.challenge.get("conversation",{}).get("part")=="tone":
		var speaker:=preload("res://scripts/order_speaker.gd").new()
		speaker.setup(game.current_floor,task.get("partyId",""),int(task.challenge.conversation.get("speaker",{}).get("seat",1)))
		greeting_face=speaker.greeting_face()
		return greeting_face!=null
	return true

func toggle_order_notes() -> bool:
	if not (is_instance_valid(workspace) and workspace is TablesideOrder and workspace.visible):return false
	if workspace.conversation and workspace.conversation.greeting:return false
	workspace.toggle_notes()
	return true

func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(keep_pour) and keep_pour.is_visible_in_tree() and not is_instance_valid(notebook):
		if event is InputEventKey and event.pressed and not event.echo and Bindings.code(event)==KEY_E:
			get_viewport().set_input_as_handled()
			_keep_pour()
		return
	if is_instance_valid(continue_button) and not is_instance_valid(notebook) and is_visible_in_tree():
		if event is InputEventKey and event.pressed and not event.echo and Bindings.code(event) in [KEY_E,KEY_ENTER,KEY_KP_ENTER]:
			get_viewport().set_input_as_handled()
			dismiss_result()
		return
	if stove_id and event is InputEventKey and event.pressed and not event.echo:
		if Bindings.code(event) in [KEY_UP,KEY_DOWN,KEY_E]:
			var choices:Array=[]
			if not between_orders and is_instance_valid(workspace):
				choices.append(workspace.buttons[0])
				if workspace.flip_button.visible:choices.append(workspace.flip_button)
				if grill_target.visible and grill_target.side_button.visible:choices.append(grill_target.side_button)
				choices.append(workspace.buttons[1])
			choices.append_array(grill_queue.key_choices())
			if is_instance_valid(side_rail):
				choices.append(side_tab)
				choices.append(side_rail.close)
				choices.append_array(side_rail.choices)
			game.current_floor.floor_hud._menu_key(event,choices)
			return

func _claim(task: Dictionary) -> void:
	var request:={"taskId":task_id,"visual":true}
	if task.has("dishMethod"):request.dishMethod=task.dishMethod
	if task.has("drinkLoads"):request.drinkLoads=task.drinkLoads
	command=game.realtime.send_command("task.claim",game.current_shift_id,request)
	claim_pending=command
	last_seen=task
	# A staged ticket's preview only includes its own round. The server
	# assembles the combined board once all the drinks are reserved.
	if task.has("drinkLoads") or TrayBalance.available(game,task):
		help.text="Gathering drinks…"
		return
	# Seating options can change while this click is in flight. Don't play
	# the guest's line or accept menu placements before we own this party.
	if task.context.has("checkCents") and not task.context.get("practice"):
		help.text="Presenting the check…"
		return
	if task.context.get("seating") or task.context.get("cleanup")=="dishes":
		help.text="Checking available tables…" if task.context.get("seating") else "Taking the next dish…"
		return
	if not is_conversation(task) and task.get("steps") and task.steps[int(task.phaseIndex)]:
		show_local_step(int(task.phaseIndex))
		update_burners()

# Only a successful perception roll can interrupt another activity.
# Settled failures remain on the cook’s manually inspected cards.
static func pan_messages(snapshot: Dictionary,worker: String,except: String="",hide_tables:=false) -> Array[String]:
	var lines: Array[String]=[]
	for ticket in snapshot.get("tasks",[]):
		if ticket.id==except or ticket.claimedByCharacterId!=worker:continue
		if ticket.context.get("panCue"):
			var label:String=ticket.context.panLabel
			if hide_tables:label=label.get_slice("·",0).strip_edges()
			lines.append(label+"  ·  "+ticket.context.panCue)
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
	var taking_order:=not last_seen.is_empty() and is_conversation(last_seen)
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
		var table: String="" if taking_order else game.current_task_panel.table_names.get(ticket.partyId,"")
		message=source+("    ·    "+table if table else "")+"    ·    "+reading
	var pans:=pan_messages(game.latest_snapshot,game.bootstrap.character.id,task_id,taking_order)
	if pans:message=pan_summary(pans)
	cue.visible=not message.is_empty()
	cue.text=message
	if cue.visible:
		cue.add_theme_color_override("font_color",UI.GOLD if pans else MINT)
		var width:=clampf(cue.get_theme_font("font").get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+72.,280.,1536.)
		cue.size.x=width
		cue.position.x=roundf(800.-width*.5)

func send_pan(operation: String) -> void:
	if finished or waiting or phase!=int(last_seen.phaseIndex):return
	if operation=="start" and not drawer.available():return
	if operation in ["check","flip","side"] and (not pan_active or _grill_in_use()):return
	if operation=="side" and (not grill_target.side_seconds or grill_target.side_due>=0):return
	if operation=="turn" and _waiting_for_side():return
	pan_operation=operation
	waiting=true
	release.disabled=true
	workspace.buttons[0].disabled=true
	workspace.flip_button.disabled=true
	workspace.buttons[1].disabled=true
	grill_target.side_button.disabled=true
	workspace.queue_redraw()
	var payload:={"taskId":task_id,"phase":phase}
	if operation=="start" and stove_id:
		payload.applianceId=stove_id
		payload.position=workspace.chosen
	if pan_active:payload.rotation=roundi(absf(workspace.turn_degrees))
	if operation=="turn":
		payload.action=phase_actions[0]
		payload.finish=true
	stepping_away=operation=="leave"
	if operation=="start":
		if drawer.protein:
			payload.protein=drawer.protein
			payload.thicknessPct=drawer.chosen
			payload.handCut=drawer.hand_cut
		help.text="Starting your pan…"
		sync_grill()
	if operation=="turn":help.text="Finishing the food…"
	command=game.realtime.send_command("kitchen."+operation,game.current_shift_id,payload)
	if stepping_away:close()

func cook_pan() -> void:
	if between_orders:return
	if _grill_in_use():return
	if stove_id and (not camera.settled or workspace.grill_focus<0):return
	if not pan_active and (not game.latest_snapshot.get("kitchen",{}).get("available") or not drawer.available()):return
	send_pan("turn" if pan_active else "start")

func _server_time() -> int:
	if game.realtime.clock_offset:return Time.get_ticks_msec()+int(game.realtime.clock_offset)
	return int(game.latest_snapshot.get("serverTime",0))

func _check_wait(sample:Dictionary) -> int:
	return clampi(int(sample.get("checkReadyAt",0))-_server_time(),0,10000)

func _waiting_for_side() -> bool:
	return phase+1>=int(last_seen.phaseCount) and grill_target.needs_side()

func _side_controls() -> void:
	if not pan_active or not is_instance_valid(workspace):return
	var blocked:=_waiting_for_side()
	grill_target.side_button.disabled=waiting or grill_target.side_due>=0
	workspace.buttons[0].disabled=waiting or blocked
	workspace.buttons[0].tooltip_text="Finish when the side is ready." if blocked else ""

func _resume_pan() -> void:
	waiting=false
	pan_operation=""
	release.disabled=false
	workspace.buttons[0].disabled=false
	workspace.buttons[1].disabled=Time.get_ticks_msec()<workspace.check_ready
	workspace.flip_button.disabled=false
	_side_controls()
	sync_grill()

func _grill_in_use() -> bool:
	return GrillQueue.in_use(game.latest_snapshot.get("kitchen",{}),stove_id,game.bootstrap.character.id)

func sync_grill() -> void:
	if not is_instance_valid(grill_queue):return
	grill_queue.refresh(game,task_id,waiting or not claim_pending.is_empty())
	var meal: Dictionary=last_seen.get("challenge",{}).get("recipe",{}) if not between_orders else {}
	drawer.refresh(game.latest_snapshot.get("proteinDrawer",[]),task_id,meal,waiting or pan_active or between_orders,game.latest_snapshot.get("drawers",[]))
	drawer.visible=not between_orders and not pan_active and not drawer.protein.is_empty()
	if not pan_active:grill_target.hide()
	if not is_instance_valid(workspace):return
	# Keep the burner empty until a portion has actually been picked.
	var visible_ticket:String=task_id if pan_active or (meal and drawer.available()) else ""
	workspace.sync_grill(game.latest_snapshot.get("kitchen",{}),game.latest_snapshot.get("tasks",[]),
		game.bootstrap.character.id,visible_ticket,game.current_task_panel.table_names)
	if is_instance_valid(side_rail):
		var kitchen:Dictionary=game.latest_snapshot.kitchen
		var side_ready:bool=kitchen.get("sidePans",[]).any(func(p):return p.applianceId==stove_id and p.state=="cooking" and p.readyAt<=_server_time())
		side_tab.text="Ready" if side_ready else "Sides"
		side_tab.add_theme_color_override("font_color",UI.GOLD if side_ready else WHITE)
		if side_rail.visible:side_rail.refresh(game.latest_snapshot,waiting or _grill_in_use(),workspace.chosen if visible_ticket and not pan_active else 0)
	if stove_id and between_orders:
		help.text="Choose an order or take over an unattended pan." if grill_queue.tickets else "No grill orders yet."
		pan_tip.text="Step away to let another cook use the grill." if grill_queue.tickets else ""
		if _grill_in_use():
			help.text="Another cook is using this grill."
			pan_tip.text=""

func _focus_pan(ticket: Dictionary,from_current: bool) -> void:
	var payload:={"taskId":ticket.id,"phase":ticket.phaseIndex}
	if from_current:
		payload.merge({"from":task_id,"fromPhase":phase,"rotation":roundi(absf(workspace.turn_degrees))})
	waiting=true
	release.disabled=true
	focused_ticket=ticket.duplicate()
	help.text="Switching to "+game.current_task_panel.order_label(ticket.context)+"…"
	command=game.realtime.send_command("kitchen.focus",game.current_shift_id,payload)
	sync_grill()

func _change_ticket(ticket: Dictionary) -> void:
	_check_reply={}
	if is_instance_valid(pick_panel):pick_panel.hide()
	between_orders=false
	task_id=ticket.id
	pours.clear()
	pour_feedback.clear()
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
	if _grill_in_use():return
	if stove_id and not game.current_floor.floor_hud.can_start(ticket):return
	if ticket.context.get("panActive"):
		if not GrillQueue.can_take(game.latest_snapshot.kitchen,ticket.id,game.bootstrap.character.id):return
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
	if _grill_in_use():
		pan_tip.text="Another cook is using this grill."
		blocked="Grill in use"
	elif not capacity:
		pan_tip.text="The owner needs to install or repair a range before this can cook."
		blocked="No working burners"
	elif not available:
		pan_tip.text="Every burner here is in use."
		blocked="All burners in use"
	elif drawer.protein and not drawer.available():
		pan_tip.text="Choose a hand-cut or pre-sliced portion from the drawer."
		blocked="Pick a cut"
	elif drawer.protein:
		pan_tip.text=drawer.select_label()+"   ·   Click a free burner to move the cut."
	else:
		pan_tip.text="%d of %d shared burners free. Your pan keeps cooking if you step away."%[available,capacity]
	workspace.burner_status(blocked)

func _restroom_levels() -> void:
	if last_seen.get("context",{}).get("surface") not in ["restroom","restroom-supplies"]:return
	if is_instance_valid(workspace) and workspace.has_method("restroom_levels"):
		workspace.restroom_levels(game.latest_snapshot.get("sanitation",{}).get("restroom",{}))

func snapshot(tasks: Array) -> void:
	if await_queue and _continue_station(tasks):return
	if finished:return
	var version:=int(game.latest_snapshot.get("version",0))
	if version<seating_version:return
	_restroom_levels()
	if is_instance_valid(workspace) and workspace is HostEscort:workspace.refresh_floor()
	if is_instance_valid(workspace) and not workspace is TablesidePayment and workspace.has_method("set_orders"):workspace.set_orders(PassStatus.at_pass(game.latest_snapshot),task_id,int(game.latest_snapshot.get("serverTime",0)))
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
			var glass_removed:bool=last_seen.get("context",{}).get("includeDrink",false) and not task.context.get("includeDrink",false)
			received=true
			last_seen=task
			if task.challenge.get("timeLimitMs",0)>0:
				deadline_ms=Time.get_ticks_msec()+int(task.challenge.timeLimitMs)-int(task.get("elapsedMs",0))
			if not waiting and (phase!=int(task.phaseIndex) or glass_removed):display_step()
			update_burners()
		elif received and not waiting:
			if _other_food():_browse_grill()
			else:close()
		return
	if not waiting and not claim_pending:
		# A tray can expire while a guest is being served. The live snapshot
		# owns the tray, so close without saving a stale placement or releasing it.
		if workspace is TableDelivery:game.show_status("This tray is no longer available. Check the table.")
		elif is_conversation(last_seen):game.show_status("This visit has ended.")
		else:game.show_status("This ticket is no longer available.")
		if _other_food():_browse_grill()
		else:close()

func _other_food() -> bool:
	if not is_instance_valid(grill_queue):return false
	if stove_id:
		var pending:bool=game.latest_snapshot.get("kitchen",{}).get("sidePans",[]).any(func(p):return p.applianceId==stove_id and p.state=="cooking")
		return (pending or not grill_queue.tickets.is_empty()) and not game.latest_snapshot.get("vitals",{}).get("exhausted",false)
	for ticket in game.latest_snapshot.get("tasks",[]):
		if ticket.id==task_id or ticket.get("challengeKind")!="sear":continue
		if not ticket.claimedByCharacterId or ticket.claimedByCharacterId==game.bootstrap.character.id:return true
		if GrillQueue.can_take(game.latest_snapshot.kitchen,ticket.id,game.bootstrap.character.id):return true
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

func _fit_station() -> void:
	var limits:=Clearance.band(self,game)
	if is_instance_valid(grill_queue):
		var rail_y:=78. if stove_id else 51.
		Clearance.fit(grill_queue,limits,rail_y)
		Clearance.fit(side_rail,limits,rail_y)
		Clearance.fit(grill_target,limits,78.)
		Clearance.fit(drawer,limits,rail_y)
	if is_instance_valid(panel) and panel.visible:
		# Stove controls extend through a footer below their short heading.
		Clearance.fit(panel,limits,78. if stove_id else 51.,804. if stove_id else 798.)
	if is_instance_valid(release) and release.get_parent()==self:
		Clearance.fit(release,limits,77. if pouring else 72.)
	if is_instance_valid(countdown) and countdown.get_parent()==self:
		Clearance.fit(countdown,limits,72.)

func _process(_delta: float) -> void:
	if workspace is HostEscort:return
	_fit_station()
	if pouring:
		fountain.update(_delta)
		if not fountain.active:
			return_ticket()
			return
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
	var seconds: float=INF if private_clock or kitchen or table_clock.visible or not last_seen.has("dueAt") else (last_seen.dueAt-server_ms)/1000.
	var subtitle:="Table" if is_conversation(last_seen) else "Ticket"
	if deadline_ms!=0 and (deadline_ms-Time.get_ticks_msec())/1000.<=seconds:
		seconds=(deadline_ms-Time.get_ticks_msec())/1000.
		subtitle="Step"
	if workspace is TablesidePayment:countdown.visible=not is_inf(seconds)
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
	var limit:=int(last_seen.challenge.timeLimitMs)
	deadline_ms=Time.get_ticks_msec()+limit if limit>0 else 0
	display_step()

func display_step() -> void:
	var live_order:=_at_table(last_seen)
	var reuse:=live_order and is_instance_valid(workspace) and workspace is TablesideOrder
	if is_instance_valid(workspace) and not reuse:
		if workspace is TrayBalance:workspace.finish()
		if workspace is TablesideDelivery:workspace.restore()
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
	if live_order:
		if not reuse:
			workspace=TablesideOrder.new()
			add_child(workspace)
			workspace.attach(self)
	elif challenge.get("service",{}).get("stage")=="payment" and TablesidePayment.can_open(game,last_seen):
		workspace=TablesidePayment.new()
		workspace.activity=self
	elif challenge.has("balance") and TrayBalance.available(game,last_seen):
		workspace=TrayBalance.new()
		workspace.activity=self
	elif serving:
		if TablesideDelivery.can_open(game,last_seen):workspace=TablesideDelivery.new()
		else:
			workspace=TableDelivery.new()
			workspace.bind_table(game,str(last_seen.get("partyId","")))
		activity_title.text="Table service"
		workspace.handed_out.connect(_save_handoff)
		if _holding_tray():
			release.text="Keep tray"
			release.tooltip_text="Leave the table with the tray. You can return or discard its contents at a trash can."
		if last_seen.context.get("handedOut"):
			challenge=challenge.merged({"handedOut":last_seen.context.handedOut})
			# A cancelled glass can leave only zeroes on the tray.
			release.visible=not last_seen.context.handedOut.any(func(seat):return int(seat)>0)
	elif challenge.has("turnover"):workspace=preload("res://scripts/turnover.gd").new()
	elif challenge.has("service") or challenge.has("seating"):workspace=preload("res://scripts/table_service.gd").new()
	elif stove_id:workspace=StoveControls.new()
	elif challenge.has("brew"):workspace=HotBrew.new()
	elif pouring:workspace=preload("res://scripts/fountain_pour.gd").new()
	else:workspace=make_station(challenge.kind)
	if live_order:
		shade.hide()
		panel.hide()
	elif workspace is TrayBalance or workspace is TablesideDelivery or workspace is TablesidePayment:
		if is_instance_valid(shade):shade.hide()
		panel.hide()
		UI.place(self,workspace,Rect2(0,0,1600,900))
		if workspace is TablesidePayment:
			release.reparent(self,false)
			release.position=Vector2(1341,72)
			countdown.reparent(self,false)
			countdown.hide()
			countdown.position=Vector2(34,72)
			countdown.add_theme_stylebox_override("normal",UI.box(WHITE,Color.TRANSPARENT,26))
	elif stove_id:_mount_stove()
	elif pouring:
		UI.place(self,workspace,Rect2(0,0,1600,900))
		workspace.mouse_filter=Control.MOUSE_FILTER_IGNORE
		result.get_parent().move_to_front()
		release.move_to_front()
	else:
		if is_conversation(last_seen) or last_seen.context.has("checkCents"):
			if is_instance_valid(shade):shade.show()
			panel.show()
		var entering:bool=challenge.has("conversation") and challenge.conversation.part!="tone"
		UI.place(panel,workspace,Rect2(42,176,960,580 if entering else 460))
		result.visible=not entering
		effect.visible=not entering
	if last_seen.get("partyId"):workspace.set_meta("party_id",last_seen.partyId)
	if challenge.kind=="sear" and not stove_id:
		workspace.live_grill=true
		workspace.pan_pressed.connect(cook_pan)
		workspace.pan_action.connect(send_pan)
		workspace.food_selected.connect(select_grill_food)
	elif challenge.kind=="pour" and last_seen.get("steps"):
		workspace.played.connect(_stage_pour)
		_pour_buttons()
	elif challenge.kind!="sear" and not reuse:workspace.played.connect(submit)
	if challenge.has("conversation"):
		if is_instance_valid(reply):reply.hide()
		var layout:Dictionary=game.latest_snapshot.get("layout",{})
		var deferred:bool=last_seen.context.get("deferredOrder",false)
		var can_defer:bool=layout.get("walkToWork",false) and not deferred and not last_seen.context.get("practice",false) and not last_seen.context.get("guestChallenge")
		challenge=challenge.duplicate(true)
		challenge.conversation.deferredOrder=deferred
		challenge.conversation.canDefer=can_defer
		challenge.conversation.notesOnly=can_defer and not layout.get("pos",{}).get("tablets",false)
		# A quick reopen can reuse the old claimed snapshot before the
		# server processes a release. Remember IDs only for this shift.
		var board: Node=game.current_task_panel
		var heard: Dictionary=board.get_meta("heard_orders",{})
		var key:=task_id+"/"+str(phase)
		if heard.has(key) and challenge.conversation.part!="tone":
			challenge.conversation.seen=true
			challenge.conversation.line=""
			challenge.conversation.laughAtMs=0
		heard[key]=true
		board.set_meta("heard_orders",heard)
		var speaker_seat:=maxi(1,int(challenge.conversation.get("speaker",{}).get("seat",1)))
		if not live_order:workspace.guest_style=preload("res://scripts/guest_reaction.gd").guest_style(game,str(last_seen.get("partyId","")),speaker_seat)
	var pieces:Array=last_seen.context.get("washPieces",[])
	var pan_wash:bool=challenge.get("stains",{}).get("pan",false)
	if challenge.kind=="scrub" and not challenge.has("washLoad") and last_seen.context.get("cleanup")=="dishes" and not challenge.get("stains",{}).has("pan"):
		pan_wash=pieces[phase].residue=="pan" if phase<pieces.size() else game.latest_snapshot.get("cleanup",{}).get("pans",0)>phase
	if challenge.has("balance") and not workspace is TrayBalance and last_seen.context.get("freePour"):
		workspace.load_action="Carry to table"
	elif challenge.has("balance") and not workspace is TrayBalance and last_seen.phaseCount>1 and last_seen.get("partyId"):
		workspace.load_action="Carry to table"
		workspace.load_seats=last_seen.context.get("loadSeats",[])
		if is_instance_valid(game.current_task_panel):
			workspace.load_table=last_seen.context.get("ticketLabel",game.current_task_panel.table_names.get(last_seen.partyId,"Table"))
	workspace.setup(challenge.merged({"panWash":true}) if pan_wash else challenge,phase)
	_restroom_levels()
	if _check_reply and workspace.has_method("check_reply"):workspace.check_reply(_check_reply)
	if challenge.get("seating",{}).get("canDecline"):
		add_turn_away(workspace,Rect2(171,21,117,37))
	if stove_id:workspace.bind_surface(game.current_floor,camera,stove_id)
	if pouring:workspace.bind_fountain(fountain)
	if not workspace is TablesidePayment and workspace.has_method("set_orders"):workspace.set_orders(PassStatus.at_pass(game.latest_snapshot),task_id,int(game.latest_snapshot.get("serverTime",0)))
	if challenge.kind=="sear":sync_grill()
	var unit: String={"scrub":"PLATE","spill":"AREA"}.get(challenge.kind,"STEP")
	if challenge.get("surface"):unit="AREA"
	if pan_wash:unit="PAN"
	step_label.text="%s  %d / %d"%[unit,phase+1,last_seen.phaseCount]
	if challenge.has("washLoad"):
		step_label.text="Sort" if challenge.kind=="rack" else "Dish %d / %d"%[phase+1,int(last_seen.context.get("rackPieces",int(last_seen.phaseCount)-1))]
	if challenge.has("conversation"):
		activity_title.text=station_title(last_seen)
		if _interrupts_order():
			release.tooltip_text="Leaving mid-order costs this party 4 satisfaction."
		else:
			release.tooltip_text="Step away from the table."
		help.text={"tone":"Greeting","drink":"Drinks","main":"Main course","side":"Side dish",
			"starter":"Appetizer","dessert":"Dessert","refill":"Refill"}.get(challenge.conversation.part,"")
		effect.text=""
		if challenge.conversation.part=="tone":
			step_label.text="LINES  0 / 2"
			workspace.conversation.greeting.line_chosen.connect(func(count:int):step_label.text="LINES  %d / 2"%count)
			help.text=workspace.conversation.instruction
			result.text="Hover or use the arrows to see their reaction."
			effect.text=Bindings.hint("Click, press E or use 1–4.")
		else:
			var pad=workspace.conversation
			pad.repeat_requested.connect(_order_action.bind("repeatOrder"))
			pad.defer_requested.connect(_order_action.bind("deferOrder"))
			pad.ids_requested.connect(_order_action.bind("checkIds"))
			if pad.deferred:help.text+="   ·   POS"
			# Each terminal selection supplies its own destination. A handheld
			# starts on the same floor plan, without exposing the correct table.
			var prior:Dictionary=game.current_task_panel.get_meta("table_entries",{})
			table_info=prior.get(last_seen.partyId,{}) if pad.deferred or not pad.course else {}
			if not table_info and last_seen.context.has("tableNumber"):
				table_info={"tableNumber":int(last_seen.context.tableNumber)}
			if table_info and pad.table_number:pad.table_number.text=str(table_info.tableNumber)
			if course_part!=pad.order.part:
				course_draft=pad.course.resume(game,last_seen,pad.order) if pad.course else {}
				course_part=pad.order.part
			pad.send_course.connect(_send_course)
			pad.configure_course(game.latest_snapshot,course_draft)
			if live_order:
				workspace.finish_entry()
				if is_instance_valid(game.notebook) and not game.notebook.is_queued_for_deletion():
					game.notebook.close()
					workspace.toggle_notes()
			if result.text:help.text+="   /   "+result.text.get_slice("\n",0)
		return
	help.text=workspace.instruction
	help.size.y=35 if challenge.kind=="sear" else 69
	pan_tip.visible=challenge.kind=="sear"
	if pan_tip.visible:update_burners()
	effect.text=challenge.assist
	if pouring:
		result.text=last_seen.context.get("drinkLabel",last_seen.get("label","Pour Drinks"))
		effect.text=workspace.instruction
	if challenge.has("turnover"):
		var covers:=int(challenge.turnover.covers)
		effect.text="Ready the table to seat another party."
		if covers:
			effect.text="Carry %d dishes to the pit after pickup."%(2*covers) if game.latest_snapshot.get("layout",{}).get("walkToWork") else "%d dishes will go to the pit."%(2*covers)
	if last_seen.rivalry:effect.text="Rival challenge   ·   "+effect.text
	var details:=serving_details(challenge)
	effect.tooltip_text=effect.text if details else ""
	effect.mouse_filter=Control.MOUSE_FILTER_PASS if details else Control.MOUSE_FILTER_IGNORE
	if challenge.has("brew"):
		workspace.guide.connect(effect.set_text if pouring else help.set_text)
		if pouring:
			result.text="%s   ·   %d°C   ·   %d ml"%[challenge.recipe.drink,challenge.brew.temperatureC,challenge.recipe.ml]
			if details:result.text+="   ·   "+details
	elif details and pouring:result.text+="   ·   "+details
	elif details:effect.text=details
	if phase==0 and not pouring:result.text=last_receipt
	if challenge.kind=="pour" and pour_feedback:result.text="   ·   ".join(pour_feedback)
	if serving and last_seen.context.has("handoffAccuracy"):
		_show_handoff(workspace.placements.size()-workspace.placements.count(0),int(last_seen.context.handoffAccuracy))
	if challenge.kind in ["scrub","spill"]:wash_status()

func _pour_buttons() -> void:
	if not is_instance_valid(redo_pour):
		result.size.x=588
		effect.size.x=588
		redo_pour=UI.button(footer,Rect2(628,32,117,57),"Redo",_redo_pour,18)
		redo_pour.tooltip_text="Empty the glass and start this drink again."
		UI.skin(redo_pour,Color("24485a"),Color("9bbab7"),Color("366471"),26)
		keep_pour=UI.button(footer,Rect2(761,32,205,57),"Keep drink   E",_keep_pour,18)
		UI.skin(keep_pour,SEA,SEA,Color("009693"),26)
	release.tooltip_text="Give this ticket back. The unfinished drink will be discarded."
	redo_pour.show()
	keep_pour.hide()

# Keep each bottle local until the player accepts the glass. No task action
# from an abandoned attempt is sent, including earlier parts of a mixed drink.
func _stage_pour(inputs:Array) -> void:
	if finished or waiting or keep_pour.visible:return
	var ms:=int(inputs.back())
	var elapsed:=maxi(ms,Time.get_ticks_msec()-int(workspace._started))
	pours.append({"inputs":inputs,"elapsedMs":elapsed,"action":phase_actions[0]})
	var trial:Dictionary=last_seen.challenge
	var feedback:String=last_seen.context.get("drinkLabel",last_seen.get("label",""))
	if trial.get("mix"):
		var slot:=int(trial.mix.slots[int(inputs[0])])
		var part:Dictionary=trial.mix.parts[slot]
		feedback="%s %d ml"%[part.label,roundi(ms/float(part.msPerMl))]
		if trial.has("brew"):
			feedback="%s   ·   %d°C   ·   %d ml"%[trial.recipe.drink,inputs[1],roundi(ms/float(part.msPerMl))]
		if last_seen.context.get("practice") and slot!=phase:feedback+=" (wrong tap)"
	elif last_seen.context.get("practice"):
		feedback="On target" if absi(ms-int(trial.target))<=int(trial.tolerance) else "Too much" if ms>trial.target else "Too little"
	pour_feedback.append(feedback)
	if phase+1<int(last_seen.phaseCount):
		show_local_step(phase+1)
		return
	result.text="   ·   ".join(pour_feedback)
	effect.text="Ready to keep" if pours.size()==1 else "Drink mixed"
	countdown.text=""
	keep_pour.show()

func _redo_pour() -> void:
	if waiting or finished or not redo_pour.visible:return
	pours.clear()
	pour_feedback.clear()
	last_receipt=""
	result.text=""
	show_local_step(0)

func _keep_pour() -> void:
	if waiting or finished or not keep_pour.visible or not pours:return
	keep_pour.hide()
	redo_pour.hide()
	submit([])

func add_turn_away(parent:Control,rect:Rect2) -> Button:
	turn_away=UI.button(parent,rect,"Turn away",_turn_away,16)
	UI.skin(turn_away,Color("233f4f"),Color("597888"),Color("375b6c"),12)
	return turn_away

func _turn_away() -> void:
	if waiting or finished or phase<0 or last_seen.context.get("escort"):return
	if not last_seen.challenge.get("seating",{}).get("canDecline"):return
	waiting=true
	turn_away.disabled=true
	release.disabled=true
	if workspace is HostEscort:
		workspace.submitted=true
		workspace.exit_button.disabled=true
	command=game.realtime.send_command("task.action",game.current_shift_id,{
		"taskId":task_id,"phase":phase,"escort":"decline"})

func _send_course(lines:Array) -> void:
	if waiting or finished or phase<0:return
	var pad=workspace.conversation
	var entry:Dictionary=pad.table_info()
	if entry.is_empty():return
	waiting=true
	sending_course=true
	release.disabled=true
	pad.set_pending(true)
	command=game.realtime.send_command("task.action",game.current_shift_id,{
		"taskId":task_id,"phase":phase,"courseLines":lines,
		"tableNumber":entry.tableNumber,"eyeContactMs":pad.eye_contact_ms})
	pending_inputs[command]=phase

func inspect_seat(seat:int) -> void:
	if is_instance_valid(inspection) or finished or not workspace is TablesideDelivery:return
	inspection=GuestId.new()
	add_child(inspection)
	inspection.returned.connect(_return_id)
	inspection.at_seat(game,last_seen.partyId,seat)

func _return_id() -> void:
	if is_instance_valid(inspection):
		inspection.hide()
		inspection.queue_free()
		inspection=null
		if workspace is TablesideDelivery:return
		if workspace is TablesideOrder:workspace.set_process_input(true)
		workspace.conversation.set_pending(false)

func _order_action(operation:String,fields:Dictionary={}) -> void:
	if waiting or finished or phase<0:return
	waiting=true
	release.disabled=true
	var payload:={"taskId":task_id,"phase":phase}
	payload[operation]=true
	payload.merge(fields)
	if operation=="deferOrder" and workspace.conversation.eye_contact_ms>0:
		payload.eyeContactMs=workspace.conversation.eye_contact_ms
	if operation=="deferOrder" and workspace.conversation.laugh_ms>=0:
		payload.laughMs=workspace.conversation.laugh_ms
	order_command=game.realtime.send_command("task.action",game.current_shift_id,payload)

func _show_handoff(count:int,accuracy:int) -> void:
	result.text="%d served"%count
	if last_seen.context.get("practice"):result.text+="   ·   %d%% seat accuracy"%accuracy

func _save_handoff(inputs:Array) -> void:
	# A checkpoint keeps the same claim and phase. Keep the next item
	# draggable while the receipt for this one is in flight.
	if finished:return
	release.hide()
	var id:String=game.realtime.send_command("task.action",game.current_shift_id,{
		"taskId":task_id,"phase":phase,"inputs":inputs,"continueServing":true})
	pending_inputs[id]=phase

func submit(inputs: Array) -> void:
	if waiting or finished or phase<0:return
	if is_instance_valid(turn_away):turn_away.hide()
	last_receipt=""
	waiting=true
	var payload:={"taskId":task_id,"phase":phase,"inputs":inputs,"action":phase_actions[0]}
	if pours:
		payload={"taskId":task_id,"phase":phase+1-pours.size(),"pours":pours.duplicate(true)}
	if workspace is TableDelivery and 0 in inputs:payload.continueServing=true
	if is_conversation(last_seen):
		table_info=workspace.conversation.table_info()
		payload.merge(table_info)
		if workspace.conversation.eye_contact_ms>0:payload.eyeContactMs=workspace.conversation.eye_contact_ms
		if table_info:
			var entries:Dictionary=game.current_task_panel.get_meta("table_entries",{})
			entries[last_seen.partyId]=table_info
			game.current_task_panel.set_meta("table_entries",entries)
	command=game.realtime.send_command("task.action",game.current_shift_id,payload)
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
	if is_conversation(last_seen):
		release.disabled=true
		if workspace.conversation.greeting:
			# The completed greeting stays visible while the server decides
			# whether the guest is ready to place their drink order.
			result.text="Greeting complete"
			effect.text="Waiting for the guest…"
			return
		workspace.hide()
		result.show()
		effect.show()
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
	if sending_course and id==command:
		sending_course=false
		pending_inputs.erase(id)
		waiting=false
		release.disabled=false
		if is_instance_valid(workspace):workspace.conversation.set_pending(false)
		return
	if not finished and id==command and pan_operation in ["flip","check","side","turn"] and is_instance_valid(workspace):
		_resume_pan()
		return
	if order_command and id==order_command:
		order_command=""
		waiting=false
		release.disabled=false
		if is_instance_valid(inspection):_return_id()
		else:workspace.conversation.set_pending(false)
		return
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
		help.text="That pan is unavailable. Choose another."
		sync_grill()
		return
	if not finished and (id==command or id==claim_pending or pending_inputs.has(id)):close()

func acknowledge(id: String, data: Dictionary) -> void:
	if not finished and id==command and data.get("turnedAway"):
		game.show_status(data.get("message","Party turned away."))
		close()
		return
	if order_command and id==order_command:
		order_command=""
		if data.get("deferredOrder"):
			game.show_status("Order not sent. Enter it at the POS.")
			close()
		elif data.get("noted") and data.get("challenge"):
			# A command acknowledgement and the new task snapshot can arrive
			# in either order. Start the next spoken line exactly once.
			var next_id:String=data.get("nextTaskId",task_id)
			var next:=last_seen.duplicate(true)
			for t in game.latest_snapshot.get("tasks",[]):
				if t.id==next_id:next=t.duplicate(true)
			next.id=next_id
			next.phaseIndex=data.nextPhaseIndex
			next.challenge=data.challenge
			next.context.notingOrder=true
			next.context.erase("deferredOrder")
			_change_ticket(next)
			received=true
			display_step()
		else:
			waiting=false
			release.disabled=false
			if data.has("idCard"):
				if not is_instance_valid(inspection):
					if workspace is TablesideOrder:workspace.set_process_input(false)
					inspection=GuestId.new()
					add_child(inspection)
					inspection.returned.connect(_return_id)
					inspection.decision.connect(func(fields):_order_action("checkIds",fields))
				inspection.inspect(game,data.idCard,data.get("idResult",{}))
			elif data.get("idsChecked"):
				_return_id()
				workspace.conversation.ids_checked()
				help.text+="   ·   "+str(data.get("idResult",{}).get("message","IDs checked"))
			elif data.get("repeatedOrder") and int(data.phase)==phase:workspace.conversation.replay(data.conversation)
			else:workspace.conversation.set_pending(false)
		return
	if workspace is HostEscort and workspace.keys.has(id):
		workspace.receipt(id,data)
		return
	if id==claim_pending:
		claim_pending=""
		# The speaking guest is chosen by the server at the visit. The
		# activity snapshot and the claim receipt can arrive in either order.
		if not finished and data.has("guestReply") and data.guestReply.partyId==last_seen.get("partyId"):
			_check_reply=data.guestReply
			if is_instance_valid(workspace) and workspace.has_method("check_reply"):workspace.check_reply(_check_reply)
		if not finished and data.get("claimed") and (data.get("challenge",{}).has("seating") or data.get("challenge",{}).get("service",{}).get("stage")=="payment" or last_seen.context.get("cleanup")=="dishes" or last_seen.has("drinkLoads") or TrayBalance.available(game,last_seen)):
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
	if id==command and sending_course and data.get("courseSent"):
		sending_course=false
		course_draft={}
		workspace.hide()
		game.show_status("Course sent to T%d."%int(data.tableNumber))
	if not finished and queued and data.get("servingSaved"):
		if id==command:
			game.show_status("Progress saved. Return to the table to serve the rest.")
			close()
		elif not waiting:
			_show_handoff(int(data.served),int(data.accuracy))
		return
	if not finished and queued and id!=command and data.has("score"):
		show_assessment(data)
	if finished or id!=command:return
	if data.get("sideStarted"):
		grill_target.start_side(int(data.sideStartedAt),int(data.sideSeconds),_server_time())
		_resume_pan()
		return
	if data.has("temperatureF") or data.get("flipped"):
		if data.get("flipped"):
			workspace.record_flip(int(data.flipCount))
		else:
			workspace.show_reading(int(data.temperatureF),bool(data.readyToFlip),_check_wait(data))
		_resume_pan()
		return
	if data.get("returnToTable"):
		game.show_status("Return to the table for the guest’s next request.")
		close()
		return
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
		if data.get("rewash") and workspace.pan_wash:result.text="Burnt food left. Hold right to scour it again."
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
		grill_target.present(last_seen.challenge,_server_time())
		workspace.restore_check(_check_wait(last_seen.challenge))
		workspace.turn_degrees=float(data.get("rotation",0.))
		help.text=data.panLabel+"    /    "+workspace.grill_instruction()
		pan_tip.text="Flip once for an even crust. Extra flips cost 10% each." if workspace.flip_required else "Check Temp every 10 seconds. Finish at the target."
		if workspace.crosshatch:pan_tip.text="Drag to a green dot for a crosshatch. Flip once."
		if workspace.technique=="baste":pan_tip.text="Baste with three sweeps between the dots."
		elif workspace.technique=="onion":pan_tip.text="Stir the onions with a half turn."
		release.text="Step away"
		release.tooltip_text="Leave this pan cooking. Another cook can take over."
		UI.skin(release,SEA,SEA,Color("118d94"),26)
		_resume_pan()
		return
	if not data.has("score"):return
	if data.get("completed") and last_seen.get("challengeKind")=="pour" and last_seen.context.get("freePour") and not last_seen.context.get("practice"):
		# The glass stays on the physical counter until it is collected.
		var hud=game.current_floor.get("floor_hud") if is_instance_valid(game.current_floor) else null
		close()
		if is_instance_valid(hud) and not data.get("exhausted"):hud.open_drinks()
		return
	if workspace is TrayBalance and (data.get("traySpilled") or data.get("completed")):
		game.show_status("You spilled some of the order. Finish the delivery." if data.get("traySpilled") else data.get("message","Pickup complete."))
		close()
		return
	if _leaving_pass() and not data.get("completed"):
		if last_seen.context.get("freePour"):
			close()
			return
		var table:String=last_seen.context.get("ticketLabel",game.current_task_panel.table_names.get(last_seen.partyId,"the table"))
		game.show_status(("Take the order to " if workspace is TrayBalance and workspace.bare else "Take the tray to ")+table+".")
		close()
		return
	if pan_active:
		pan_active=false
		grill_target.hide()
		workspace.finish_pan()
		_release_style()
	show_assessment(data)
	var reading:bool=data.get("waitingForDrinks",false)
	if is_conversation(last_seen) and is_instance_valid(workspace) and workspace.conversation.greeting:
		var greeting=workspace.conversation.greeting
		var rapport:=int(data.get("rapport",greeting.rapport))
		if rapport!=greeting.rapport:greeting.show_result(rapport)
		help.text="Greeting complete"
		result.text=""
		if not reading and not data.completed:
			effect.text="They’re ready to order drinks."
			await get_tree().create_timer(1.65).timeout
			if not is_inside_tree() or finished:return
	if data.completed or reading:
		if is_instance_valid(reply):
			if reading:reply.text="Still reading the menu…"
			elif is_conversation(last_seen):reply.text="Greeting complete" if data.has("rapport") else "Order taken"
			else:reply.text="Ticket complete"
		var correction:Dictionary=data.get("servingCorrection",{})
		if not data.get("remake") and is_instance_valid(workspace) and workspace.has_method("serve_result"):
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
		effect.text="They need a minute. Come back for drinks." if reading else ""
		if data.get("remake"):effect.text=data.message
		elif data.has("pourScore"):
			if last_seen.context.get("practice"):
				effect.text=("Pour %d/100   ·   Load the tray" if last_seen.challengeKind=="pour" else "Pour credited   ·   %d/100")%int(data.pourScore)
			elif last_seen.challengeKind=="pour":effect.text="Drink ready"
		if data.has("restored"):effect.text="Clean"
		if data.get("producePrep"):
			effect.text=preload("res://scripts/produce_drawer.gd").receipt(data.producePrep)
		if data.has("cleared"):
			var count:=int(data.cleared)
			effect.text={"dishes":"Dishes clean","trash":"Waste cleared","spills":"Spill cleared","maintenance":"Repair complete"}.get(last_seen.context.cleanup,"") if count else ""
		if data.get("handoff") and not is_conversation(last_seen) and not last_seen.context.get("freePour"):
			var table: String=last_seen.context.get("ticketLabel",game.current_task_panel.table_names.get(last_seen.partyId,"Table"))
			if effect.text:effect.text+="    ·    "
			effect.text+=table+"   /   "+data.handoff
		if data.get("guestResult",{}).get("cents") and not data.guestResult.served:effect.text="Order lost."
		finished=true
		if workspace is TablesideDelivery:workspace.show_receipt(report,data)
		if correction:
			for seconds in range(ceili(float(correction.seconds)),0,-1):
				countdown.text="Correcting   %ds"%seconds
				await get_tree().create_timer(minf(1.,float(correction.seconds)-seconds+1.)).timeout
				if not is_inside_tree():return
			countdown.text=""
			help.text="Order corrected"
			if workspace is TablesideDelivery:result.text=help.text
			if report:help.text+="\n"+report
		if is_instance_valid(reaction):await reaction.tree_exited
		if not is_inside_tree():return
		if not reading and not correction and not data.get("exhausted") and not stove_id:
			await_queue=true
			if _continue_station(game.latest_snapshot.get("tasks",[])):return
		if workspace is TablesidePayment:
			game.show_status(str(data.get("outcome","Check settled")))
			close()
			return
		if workspace is TablesideOrder:
			if reading:game.show_status("They’re still reading. Check back for drinks.")
			close()
			return
		continue_button=UI.button(footer,Rect2(761,32,205,57),"Continue   E",dismiss_result,18)
		UI.skin(continue_button,SEA,SEA,Color("009693"),27)
		return
	# Keep accepting snapshots while the camera is away, but do not consume
	# a single word of the next request until the player can see the guest.
	if is_instance_valid(reaction):await reaction.tree_exited
	if finished or not is_inside_tree():return
	waiting=false
	if is_conversation(last_seen):release.disabled=false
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
	var next:=next_at_station(last_seen,tasks,game.latest_snapshot.get("kitchen",{}).get("sideOrders",[]))
	if last_seen.context.get("deferredOrder"):
		for task in tasks:
			if task.get("partyId")==last_seen.get("partyId") and task.context.get("deferredOrder") and task.get("claimedByCharacterId")==game.bootstrap.character.id:
				next=task
				break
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

static func next_at_station(previous:Dictionary,tasks:Array,sides:Array=[]) -> Dictionary:
	if previous.context.get("freePour"):return {}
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
			if t.get("activityId")=="chef-plate-inspection" and SideBatches.missing(t.context.get("sideOrders",[]),sides):continue
			if previous.get("stop",{}).get("x")!=t.get("stop",{}).get("x"):continue
			if previous.get("stop",{}).get("y")!=t.get("stop",{}).get("y"):continue
			return t
	return {}

func _leaving_pass() -> bool:
	return phase==0 and last_seen.get("challengeKind")=="tray" and int(last_seen.phaseCount)>1 and game.latest_snapshot.layout.get("walkToWork",false)

func _holding_tray() -> bool:
	if not workspace is TableDelivery or not game.latest_snapshot.layout.get("walkToWork"):return false
	var ctx:Dictionary=last_seen.context
	return not ctx.get("practice") and not ctx.get("guestChallenge") and (phase>0 or ctx.get("drinkCarried"))

func show_assessment(data: Dictionary) -> void:
	var practice:bool=last_seen.context.get("practice",false)
	result.text=Scores.practice_receipt(data) if practice else ""
	result.add_theme_color_override("font_color",UI.GOLD if practice and not data.get("success") else MINT)
	if data.get("bussed"):
		if result.text:result.text+="   ·   "
		result.text+=("Carry %d dishes to the pit" if game.latest_snapshot.get("layout",{}).get("walkToWork") else "%d dishes sent to the pit")%int(data.bussed)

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

func _interrupts_order() -> bool:
	var context:Dictionary=last_seen.get("context",{})
	var activity:String=last_seen.get("activityId","")
	return (activity=="server-seat-order" or (activity=="server-contextual-greeting" and phase>0)) and context.get("conversation",false) and not context.get("practice") and not context.get("guestChallenge") and not context.get("deferredOrder")

func go_back() -> void:
	if is_instance_valid(inspection):
		if not inspection.pending:_return_id()
		return
	if workspace is TablesideDelivery and workspace.source>=0:
		workspace.cancel_drag()
		return
	if is_instance_valid(side_rail) and side_rail.visible:
		_show_sides(false)
		return
	# An open seat editor belongs to this order. Leaving the task here
	# would release the entire order, including every other guest's draft.
	if is_instance_valid(workspace) and last_seen.has("context") and is_conversation(last_seen):
		var pad=workspace.get("conversation")
		if is_instance_valid(pad) and is_instance_valid(pad.course) and pad.course.step_back():
			if workspace is TablesideOrder and workspace.tablet:workspace.tablet.refresh()
			return
	return_ticket()

func return_ticket() -> void:
	if is_instance_valid(continue_button):
		dismiss_result()
		return
	if not finished and not waiting and workspace is TableDelivery and workspace.started_serving():
		workspace._deliver()
		return
	if finished or stepping_away or release.disabled or not release.visible:return
	if _holding_tray():
		# The tray remains in the carrier's hands until served or discarded.
		close()
		return
	if between_orders:
		close()
		return
	if pan_active:
		send_pan("leave")
		return
	if not finished and not (waiting and pending_inputs.has(command) and phase+1==int(last_seen.phaseCount)):
		if not waiting and is_conversation(last_seen) and is_instance_valid(workspace):
			var pad=workspace.get("conversation")
			if is_instance_valid(pad) and is_instance_valid(pad.course):
				pad.course.pause_entry(game,last_seen)
		game.realtime.send_command("task.release",game.current_shift_id,{"taskId":task_id})
		game.show_status("Order interrupted." if _interrupts_order() else "Drink discarded." if is_instance_valid(redo_pour) else "Progress saved.")
	close()

func close() -> void:
	if workspace is HostEscort or workspace is TablesideDelivery:workspace.restore()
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

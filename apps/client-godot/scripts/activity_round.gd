extends Control
## Created exclusively by Start activity. A snapshot may update a round the
## player already opened, but can never create one or change the ticket ID.
const UI=preload("res://scripts/atlas_ui.gd")
const Scores=preload("res://scripts/work_scores.gd")
const INK=Color("103e5d")
const MINT=Color("9af1d2")
const WHITE=Color("fbfeff")
const SEA=Color("007c84")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const URGENCY={
	"Glancing around":1,"Looking for service":2,"Waving":3,"Still waiting":4,
	"Coming up":1,"Due now":2,"Behind":3
}
const CLEANUP={
	"dishes":"Wash a load to clear the backlog.",
	"trash":"Better scores clear more waste.",
	"spills":"Clear a spill to ease kitchen pressure.",
	"maintenance":"Restore the washer to ease kitchen pressure."
}
const TITLES={
	"seat":"Find a table","reset":"Clear the table","order":"Take the order","tray":"Load the tray",
	"pour":"Bartender · Mix a drink","scrub":"Wash the dishes","rack":"Sort the rack","prep":"Prep the order",
	"sear":"Work the grill","inspect":"Plate the order","staff":"Call for help","dispatch":"Direct the rush",
	"invoice":"Check the delivery","budget":"Plan an upgrade",
	"spill":"Mop a spill","maintenance":"Fix the washer","trash":"Sort the trash"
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
var waiting:=false
var risky:=false
var phase:=-1
var phase_actions: Array=[]
var command:=""
var last_seen: Dictionary
var finished:=false
var received:=false
var pending_inputs: Dictionary={}
var claim_pending:=""
var focused_ticket: Dictionary={}
var order_title: Label

static func make_station(kind: String) -> Control:
	var file: String="floor_games"
	if kind in ["scrub","spill"]:file="wash_station"
	elif kind in ["inspect","tray"]:file="pass_station"
	elif kind=="pour":file="service_games"
	elif kind in ["prep","sear","rack"]:file="kitchen_games"
	elif kind in ["trash","maintenance"]:file="cleanup_games"
	return load("res://scripts/"+file+".gd").new()

func setup(host,task: Dictionary) -> void:
	game=host
	task_id=task.id
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.block(self,Rect2(0,0,1600,900),Color("092639b4"))
	cue=UI.text(self,Rect2(400,6,800,39),"",18,MINT,800,CENTER)
	cue.add_theme_stylebox_override("normal",UI.box(INK,SEA,19,2))
	cue.hide()
	panel=Panel.new()
	panel.add_theme_stylebox_override("panel",UI.box(WHITE,Color.TRANSPARENT,43))
	UI.place(self,panel,Rect2(278,51,1044,798))
	var role: String=task.ownerRoleId.capitalize()
	UI.mark(panel,task.ownerRoleId,39,36,51,SEA)
	var heading: String=TITLES.get(task.get("challengeKind",""),task.label)
	UI.text(panel,Rect2(111,20,620,53),heading,35,INK,850)
	var subtitle:=role+"    /    "+str(task.label)
	if task.context.get("menuId"):
		var table: String=game.current_task_panel.table_names.get(task.partyId,"House")
		var dish: String=game.current_task_panel.order_label(task.context)
		var drink: String=game.current_task_panel.drink_name(task.context) if task.context.get("drinkId") and task.context.get("course",1)==1 else ""
		subtitle=table+"    /    "+dish+("    +    "+drink if drink else "")
	if task.context.get("orderCents"):subtitle+="    ·    $%.2f order"%(task.context.orderCents/100.)
	order_title=UI.text(panel,Rect2(113,69,622,35),subtitle,18,SEA,720)
	countdown=UI.text(panel,Rect2(548,19,208,56),"",22,SEA,850,CENTER)
	release=UI.button(panel,Rect2(773,34,231,56),"Return ticket",return_ticket,18)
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
	game.send_movement(Vector2.ZERO)
	game.current_floor.set_process(false)
	if task.claimedByCharacterId==game.bootstrap.character.id and task.get("challenge"):
		snapshot([task])
	else:
		command=game.realtime.send_command("task.claim",game.current_shift_id,{"taskId":task_id,"visual":true})
		claim_pending=command
		if task.get("steps"):
			last_seen=task
			show_local_step(int(task.phaseIndex))
			update_burners()
	watch_other_tickets(game.latest_snapshot.get("tasks",[]))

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
	if pan_active:payload.rotation=roundi(absf(workspace.turn_degrees))
	if operation=="turn":payload.action=phase_actions[int(risky)]
	stepping_away=operation=="leave"
	if operation=="start":help.text="Starting your pan…"
	if operation=="turn":help.text="Turning the food…"
	command=game.realtime.send_command("kitchen."+operation,game.current_shift_id,payload)
	if stepping_away:close()

func cook_pan() -> void:
	if not pan_active and not game.latest_snapshot.get("kitchen",{}).get("available"):return
	send_pan("turn" if pan_active else "start")

func sync_grill() -> void:
	if not is_instance_valid(workspace) or not workspace.has_method("sync_grill"):return
	workspace.sync_grill(game.latest_snapshot.get("kitchen",{}),game.latest_snapshot.get("tasks",[]),
		game.bootstrap.character.id,task_id,game.current_task_panel.table_names)

func select_grill_food(ticket: Dictionary) -> void:
	if finished or waiting or claim_pending or ticket.id==task_id:return
	if ticket.context.get("panActive"):
		if ticket.claimedByCharacterId!=game.bootstrap.character.id:return
		waiting=true
		release.disabled=true
		focused_ticket=ticket.duplicate()
		command=game.realtime.send_command("kitchen.focus",game.current_shift_id,{
			"from":task_id,"fromPhase":phase,"taskId":ticket.id,"phase":ticket.phaseIndex,
			"rotation":roundi(absf(workspace.turn_degrees))})
		return
	if ticket.get("claimedByCharacterId"):return
	# Leave the burner occupied and its clock running, then open the next
	# recipe explicitly selected from the grill. It still needs a free slot.
	return_ticket()
	game.call_deferred("begin_activity",ticket)

func update_burners() -> void:
	if waiting or pan_active or not pan_tip.visible or not is_instance_valid(workspace):return
	var kitchen: Dictionary=game.latest_snapshot.get("kitchen",{})
	var capacity:=int(kitchen.get("capacity",0))
	var available:=int(kitchen.get("available",0))
	var blocked:=""
	if not capacity:
		pan_tip.text="The owner needs to install or repair a range before this can cook."
		blocked="No working burners"
	elif not available:
		pan_tip.text="The crew is using every burner. Wait here or return this ticket."
		blocked="All burners in use"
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
	if finished:return
	if is_instance_valid(workspace) and workspace.has_method("set_orders"):workspace.set_orders(game.latest_snapshot.get("pass",[]),task_id)
	watch_other_tickets(tasks)
	sync_grill()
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
			received=true
			last_seen=task
			if task.challenge.get("timeLimitMs",0)>0:
				deadline_ms=Time.get_ticks_msec()+int(task.challenge.timeLimitMs)-int(task.get("elapsedMs",0))
			if not waiting and phase!=int(task.phaseIndex):display_step()
			update_burners()
		elif received and not waiting:close()
		return
	if not waiting:
		game.show_status("This ticket is no longer available.")
		close()

func wash_status() -> void:
	var work: Dictionary=game.latest_snapshot.get("cleanup",{})
	countdown.text=""
	if work.is_empty() or not last_seen.context.get("cleanup"):return
	var dishes:=int(work.dishes)
	var spills:=int(work.spills)
	result.text="%d dirty dish%s   ·   %d spill%s"%[dishes,"" if dishes==1 else "es",spills,"" if spills==1 else "s"]
	if work.penalty>0:
		result.text+="   ·   Kitchen backed up"
	if work.perMinuteCents>0:
		effect.text="Overtime so far   $%.2f     ·     $%.2f per minute while %d on duty"%[work.overtimeCents/100.,work.perMinuteCents/100.,work.workers]
	else:
		effect.text="The kitchen slows down as dirty dishes and spills pile up." if not work.penalty else "The backlog is hurting the cooks’ work. Finish this load to help."

func _process(_delta: float) -> void:
	if not received or waiting or finished or not is_instance_valid(countdown):return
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
	var seconds: float=INF if kitchen or not last_seen.has("dueAt") else (last_seen.dueAt-server_ms)/1000.
	var subtitle:="Ticket"
	if deadline_ms!=0 and (deadline_ms-Time.get_ticks_msec())/1000.<=seconds:
		seconds=(deadline_ms-Time.get_ticks_msec())/1000.
		subtitle="Step"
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
	workspace=make_station(challenge.kind)
	UI.place(panel,workspace,Rect2(42,176,960,460))
	if challenge.kind=="sear":
		workspace.live_grill=true
		workspace.pan_pressed.connect(cook_pan)
		workspace.food_selected.connect(select_grill_food)
	else:workspace.played.connect(submit)
	workspace.setup(challenge,phase)
	if workspace.has_method("set_orders"):workspace.set_orders(game.latest_snapshot.get("pass",[]),task_id)
	if challenge.kind=="sear":sync_grill()
	var unit: String={"scrub":"PLATE","spill":"AREA"}.get(challenge.kind,"STEP")
	step_label.text="%s  %d / %d"%[unit,phase+1,last_seen.phaseCount]
	help.text=workspace.instruction
	help.size.y=35 if challenge.kind=="sear" else 69
	pan_tip.visible=challenge.kind=="sear"
	effect.text=challenge.assist
	if last_seen.rivalry:effect.text="Rival challenge   ·   "+effect.text
	if phase==0:result.text="Complete the ticket for +%d XP."%(20 if last_seen.partyId else 10)
	if phase==0 and last_seen.context.get("cleanup"):result.text=CLEANUP[last_seen.context.cleanup]+"    ·    +10 XP"
	if phase==0 and last_seen.context.get("orderCents"):
		result.text="Finish on time with no misses and average 70+ to earn the sale."
	risk.visible=phase_actions.size()>1 and challenge.kind not in ["scrub","spill"]
	if challenge.kind in ["scrub","spill"]:wash_status()
	risky=false
	style_risk()

func submit(inputs: Array) -> void:
	if waiting or finished or phase<0:return
	waiting=true
	risk.disabled=true
	command=game.realtime.send_command("task.action",game.current_shift_id,{
		"taskId":task_id,"phase":phase,"inputs":inputs,"action":phase_actions[int(risky)]})
	pending_inputs[command]=phase
	if phase+1<int(last_seen.phaseCount) and last_seen.get("steps") and last_seen.steps[phase+1]:
		result.text="Step %d entered"%[phase+1]
		show_local_step(phase+1)
	elif phase+1==int(last_seen.phaseCount):
		result.text="Last step entered"
		release.text="Back to floor"

func reject_input(id: String) -> void:
	if not finished and (id==command or id==claim_pending or pending_inputs.has(id)):close()

func acknowledge(id: String, data: Dictionary) -> void:
	if id==claim_pending:claim_pending=""
	var queued:=pending_inputs.has(id)
	pending_inputs.erase(id)
	if not finished and queued and id!=command and data.has("score"):
		show_assessment(data)
	if finished or id!=command:return
	if data.get("panAway"):
		close()
		return
	if data.get("panActive"):
		if data.get("focused") and focused_ticket:
			task_id=focused_ticket.id
			last_seen=focused_ticket
			focused_ticket={}
			last_seen.challenge=data.challenge
			deadline_ms=0
			var dish: String=game.current_task_panel.order_label(last_seen.context)
			var table: String=game.current_task_panel.table_names.get(last_seen.partyId,"House")
			order_title.text=table+"    /    "+dish
			result.text=""
			display_step()
		pan_active=true
		workspace.show_pan(float(data.panScale),int(data.get("heatedMs",0)))
		workspace.turn_degrees=float(data.get("rotation",0.))
		sync_grill()
		help.text=data.panLabel+"    /    "+workspace.grill_instruction()
		pan_tip.text="Tap a cut to switch or check it. Other food keeps cooking."
		release.text="Step away"
		release.tooltip_text="Leave the pan cooking at full heat. Visit Kitchen to check it and turn it."
		UI.skin(release,SEA,SEA,Color("118d94"),26)
		release.disabled=false
		risk.disabled=false
		waiting=false
		return
	if not data.has("score"):return
	if pan_active:
		pan_active=false
		workspace.finish_pan()
		release.disabled=false
		release.text="Return ticket"
		release.tooltip_text="Give the unfinished ticket back to the crew. Completed steps stay on the ticket."
		UI.skin(release,INK,INK,Color("225c79"),27)
	show_assessment(data)
	if data.completed:
		finished=true
		cue.hide()
		pan_tip.hide()
		release.text="Back to floor"
		countdown.text=""
		risk.hide()
		effect.text="Ticket complete" + ("    ·    +%d XP"%data.growth.amount if data.get("growth") else "")
		if data.get("handoff"):
			var table: String=game.current_task_panel.table_names.get(last_seen.partyId,"Table")
			effect.text+="    ·    "+table+"   /   "+data.handoff
		if data.get("guestResult"):
			var r: Dictionary=data.guestResult
			if r.delta:effect.text+="    ·    %s %+d"%[str(r.dimension).capitalize(),int(r.delta)]
			if r.cents:effect.text+="\n"+("$%.2f added at checkout."%(r.cents/100.) if r.served else "Order lost. Supplies cost $%.2f."%(r.cents*.008))
		await get_tree().create_timer(1.6 if data.get("guestResult") else 1.1).timeout
		if is_inside_tree():close()
		return
	waiting=false
	risk.disabled=false
	# A receipt can precede or follow the snapshot. Keep the predicted step
	# or display an already received new one. A pan may still need its next
	# challenge from the server. Never reapply a pre-claim snapshot here.
	if data.get("nextPhaseIndex")!=null and phase<int(data.nextPhaseIndex) and int(last_seen.phaseIndex)==int(data.nextPhaseIndex):
		display_step()

func show_assessment(data: Dictionary) -> void:
	result.text=Scores.receipt(data)
	if data.get("assessment"):
		var detail:=Scores.plates(data.assessment)
		result.text+="\n"+(detail if detail else "%s   ·   Action score %d%%"%[data.outcome,data.score])
	if data.get("pressure",0)>0:result.text+="    ·    Cleanup −%d"%data.pressure
	result.add_theme_color_override("font_color",MINT if data.get("success",false) else UI.GOLD)

func return_ticket() -> void:
	if stepping_away or release.disabled:return
	if pan_active:
		send_pan("leave")
		return
	if not finished and not (waiting and pending_inputs.has(command) and phase+1==int(last_seen.phaseCount)):
		game.realtime.send_command("task.release",game.current_shift_id,{"taskId":task_id})
		game.show_status("Returning ticket to the crew…")
	close()

func close() -> void:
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

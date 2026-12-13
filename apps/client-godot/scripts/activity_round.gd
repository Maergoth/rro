extends Control
## Created exclusively by Start activity. A snapshot may update a round the
## player already opened, but can never create one or change the ticket ID.
const UI=preload("res://scripts/atlas_ui.gd")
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
	"dishes":"Better scores wash more dishes.",
	"trash":"Better scores clear more waste.",
	"spills":"Clear a spill to ease kitchen pressure.",
	"maintenance":"Restore the washer to ease kitchen pressure."
}
const TITLES={
	"seat":"Find a table","reset":"Clear the table","order":"Take the order","tray":"Load the tray",
	"pour":"Pour drinks","scrub":"Wash the dishes","rack":"Sort the rack","prep":"Prep the order",
	"sear":"Work the grill","inspect":"Check the plates","staff":"Call for help","dispatch":"Direct the rush",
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
var slow: Button
var low_tip: Label
var cue: Label
var owns_pan:=false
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

static func make_station(kind: String) -> Control:
	var file: String="floor_games"
	if kind in ["pour","scrub","tray"]:file="service_games"
	elif kind in ["prep","sear","inspect","rack"]:file="kitchen_games"
	elif kind in ["trash","maintenance","spill"]:file="cleanup_games"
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
	var role: String="Business" if task.ownerRoleId=="owner" else task.ownerRoleId.capitalize()
	UI.mark(panel,task.ownerRoleId,39,36,51,SEA)
	var heading: String=TITLES.get(task.get("challengeKind",""),task.label)
	UI.text(panel,Rect2(111,20,620,53),heading,35,INK,850)
	var subtitle:=role+"    /    "+str(task.label)
	if task.context.get("orderCents"):subtitle+="    ·    $%.2f order"%(task.context.orderCents/100.)
	UI.text(panel,Rect2(113,69,622,35),subtitle,18,SEA,720)
	countdown=UI.text(panel,Rect2(548,19,208,56),"",22,SEA,850,CENTER)
	release=UI.button(panel,Rect2(773,34,231,56),"Return ticket",return_ticket,18)
	UI.skin(release,INK,INK,Color("225c79"),27)
	release.tooltip_text="Give the unfinished ticket back to the crew. Completed steps stay on the ticket."
	step_label=UI.text(panel,Rect2(42,112,136,52),"",18,SEA,850)
	help=UI.text(panel,Rect2(176,103,827,69),"Waiting for the ticket…",21,INK,730)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	low_tip=UI.text(panel,Rect2(176,137,580,34),"Keep cooking while you work. Turn the pan in Kitchen.",18,SEA,720)
	low_tip.hide()
	slow=UI.button(panel,Rect2(773,110,231,54),"Low heat  ·  Step away",step_away,17)
	UI.skin(slow,SEA,SEA,Color("118d94"),26)
	slow.tooltip_text="Your pan stays on the stove while you work on another ticket. Return to Kitchen to check it and turn it."
	slow.hide()
	var footer:=Panel.new()
	UI.place(panel,footer,Rect2(26,648,992,123))
	footer.add_theme_stylebox_override("panel",UI.box(INK,Color.TRANSPARENT,26))
	result=UI.text(footer,Rect2(26,9,714,50),"",20,MINT,780)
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
	watch_other_tickets(game.latest_snapshot.get("tasks",[]))
	update_slow()

# Only display information the server has already revealed to this worker.
func watch_other_tickets(tasks: Array) -> void:
	owns_pan=false
	var best:=0
	var message:=""
	for ticket in tasks:
		var context: Dictionary=ticket.context
		var mine: bool=ticket.claimedByCharacterId==game.bootstrap.character.id
		if mine and context.get("panActive"):owns_pan=true
		if ticket.id==task_id:continue
		var level:=0
		var source:=""
		var reading:=""
		if mine and context.get("panCue"):
			level=30
			source="Your pan"
			reading=context.panCue
		elif not ticket.claimedByCharacterId and context.get("sense"):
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
	cue.visible=not message.is_empty()
	cue.text=message
	if cue.visible:
		var width:=clampf(cue.get_theme_font("font").get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+72.,280.,900.)
		cue.size.x=width
		cue.position.x=roundf(800.-width*.5)

func update_slow() -> void:
	if not is_instance_valid(workspace) or stepping_away:return
	var show_low: bool=last_seen.challenge.kind=="sear" and last_seen.challenge.get("timeLimitMs",0)==0 \
		and not last_seen.rivalry and not last_seen.context.get("orderCents") and not owns_pan and not finished
	slow.visible=show_low
	low_tip.visible=show_low
	slow.disabled=not show_low or waiting or workspace._down_at>=0
	help.size=Vector2(580,35) if show_low else Vector2(827,69)
	help.text="Hold to sear. Release when the crust matches." if show_low else workspace.instruction

func step_away() -> void:
	if finished or waiting or not slow.is_visible_in_tree() or slow.disabled:return
	if workspace._down_at>=0 or phase!=int(last_seen.phaseIndex):return
	stepping_away=true
	waiting=true
	release.disabled=true
	risk.disabled=true
	slow.disabled=true
	slow.text="Setting low heat…"
	workspace.process_mode=Node.PROCESS_MODE_DISABLED
	command=game.realtime.send_command("kitchen.slow",game.current_shift_id,{"taskId":task_id,"phase":phase})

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
	watch_other_tickets(tasks)
	for task in tasks:
		if task.id!=task_id:continue
		if task.claimedByCharacterId==game.bootstrap.character.id and task.get("challenge"):
			received=true
			last_seen=task
			if task.challenge.get("timeLimitMs",0)>0:
				deadline_ms=Time.get_ticks_msec()+int(task.challenge.timeLimitMs)-int(task.get("elapsedMs",0))
			if not waiting and phase!=int(task.phaseIndex):display_step()
			update_slow()
		elif received and not waiting:close()
		return
	if not waiting:
		game.show_status("This ticket is no longer available.")
		close()

func _process(_delta: float) -> void:
	if not received or waiting or finished or not is_instance_valid(countdown):return
	if slow.visible:slow.disabled=workspace._down_at>=0
	# A timed input is separate from a ticket's due time or food readiness.
	var kitchen: bool=last_seen.context.has("kitchenSense")
	if kitchen and (not deadline_ms or last_seen.challenge.kind=="sear"):
		countdown.text=last_seen.context.kitchenSense
		countdown.add_theme_color_override("font_color",SEA)
		return
	var seconds: float=INF if kitchen else (last_seen.dueAt-Time.get_unix_time_from_system()*1000.-game.current_task_panel.stage.clock_offset)/1000.
	var subtitle:="Ticket"
	if deadline_ms!=0 and (deadline_ms-Time.get_ticks_msec())/1000.<=seconds:
		seconds=(deadline_ms-Time.get_ticks_msec())/1000.
		subtitle="Step"
	countdown.text=("%s   %.1fs"%[subtitle,seconds]) if seconds>0. else ("Too late" if subtitle=="Step" else "%.1fs late"%-seconds)
	countdown.add_theme_color_override("font_color",Color("bb492e") if seconds<3 else SEA)

func display_step() -> void:
	if is_instance_valid(workspace):
		workspace.hide()
		workspace.queue_free()
	var challenge: Dictionary=last_seen.challenge
	phase=int(last_seen.phaseIndex)
	phase_actions=last_seen.phase.actions
	workspace=make_station(challenge.kind)
	UI.place(panel,workspace,Rect2(42,176,960,460))
	workspace.played.connect(submit)
	workspace.setup(challenge,phase)
	step_label.text="STEP  %d / %d"%[phase+1,last_seen.phaseCount]
	help.text=workspace.instruction
	effect.text=challenge.assist
	if last_seen.rivalry:effect.text="Rival challenge   ·   "+effect.text
	if phase==0:result.text="Complete the ticket for +%d XP."%(20 if last_seen.partyId else 10)
	if phase==0 and last_seen.context.get("cleanup"):result.text=CLEANUP[last_seen.context.cleanup]+"    ·    +10 XP"
	if phase==0 and last_seen.context.get("orderCents"):
		result.text="Finish on time with no misses and average 70+ to earn the sale."
	risk.visible=phase_actions.size()>1
	risky=false
	style_risk()

func submit(inputs: Array) -> void:
	if waiting or finished or phase<0:return
	waiting=true
	risk.disabled=true
	slow.disabled=true
	command=game.realtime.send_command("task.action",game.current_shift_id,{
		"taskId":task_id,"phase":phase,"inputs":inputs,"action":phase_actions[int(risky)]})

func acknowledge(id: String, data: Dictionary) -> void:
	if finished or id!=command:return
	if stepping_away:
		if data.get("panActive"):
			game.show_status("On low heat. Return to Kitchen to check and turn the pan.")
			close()
		return
	if not data.has("score"):return
	result.text="%d / 100    ·    %s"%[data.score,str(data.outcome).capitalize()]
	if data.get("pressure",0)>0:result.text+="    ·    Cleanup −%d"%data.pressure
	result.add_theme_color_override("font_color",MINT if data.get("success",false) else UI.GOLD)
	if data.completed:
		finished=true
		cue.hide()
		update_slow()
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
		await get_tree().create_timer(1.85 if data.get("guestResult") else 1.1).timeout
		if is_inside_tree():close()
		return
	# Snapshot and acknowledgement may arrive in either order.
	await get_tree().create_timer(.32).timeout
	if finished or not is_inside_tree():return
	waiting=false
	risk.disabled=false
	snapshot(game.latest_snapshot.get("tasks",[]))

func return_ticket() -> void:
	if stepping_away:return
	if not finished:
		game.realtime.send_command("task.release",game.current_shift_id,{"taskId":task_id})
		game.show_status("Returning ticket to the crew…")
	close()

func close() -> void:
	finished=true
	if is_instance_valid(game.current_floor):game.current_floor.set_process(true)
	if is_instance_valid(game.current_task_panel):
		game.current_task_panel.selected_task={}
		game.current_task_panel.show_empty_detail()
		game.current_task_panel.highlight_ticket()
	game.activity_window=null
	hide()
	queue_free()

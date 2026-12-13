extends Control
## Created exclusively by Start activity. A snapshot may update a round the
## player already opened, but can never create one or change the ticket ID.
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("103e5d")
const MINT=Color("9af1d2")
const WHITE=Color("fbfeff")
const SEA=Color("007c84")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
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
var release: Button
var risk: Button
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
	panel=Panel.new()
	panel.add_theme_stylebox_override("panel",UI.box(WHITE,Color.TRANSPARENT,43))
	UI.place(self,panel,Rect2(278,51,1044,798))
	var role: String="Business" if task.ownerRoleId=="owner" else task.ownerRoleId.capitalize()
	UI.mark(panel,task.ownerRoleId,39,36,51,SEA)
	var heading: String=TITLES.get(task.get("challengeKind",""),task.label)
	UI.text(panel,Rect2(111,20,620,53),heading,35,INK,850)
	UI.text(panel,Rect2(113,69,627,35),role+"    /    "+str(task.label),18,SEA,720)
	release=UI.button(panel,Rect2(773,34,231,56),"Return ticket",return_ticket,18)
	UI.skin(release,INK,INK,Color("225c79"),27)
	release.tooltip_text="Give the unfinished ticket back to the crew. Completed steps stay on the ticket."
	step_label=UI.text(panel,Rect2(42,112,136,52),"",18,SEA,850)
	help=UI.text(panel,Rect2(176,103,827,69),"Waiting for the ticket…",21,INK,730)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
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
	for task in tasks:
		if task.id!=task_id:continue
		if task.claimedByCharacterId==game.bootstrap.character.id and task.get("challenge"):
			received=true
			last_seen=task
			if not waiting and phase!=int(task.phaseIndex):display_step()
		elif received and not waiting:close()
		return
	if not waiting:
		game.show_status("This ticket is no longer available.")
		close()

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
	risk.visible=phase_actions.size()>1
	risky=false
	style_risk()

func submit(inputs: Array) -> void:
	if waiting or finished or phase<0:return
	waiting=true
	risk.disabled=true
	command=game.realtime.send_command("task.action",game.current_shift_id,{
		"taskId":task_id,"phase":phase,"inputs":inputs,"action":phase_actions[int(risky)]})

func acknowledge(id: String, data: Dictionary) -> void:
	if finished or id!=command or not data.has("score"):return
	result.text="%d / 100    ·    %s"%[data.score,str(data.outcome).capitalize()]
	if data.get("pressure",0)>0:result.text+="    ·    Cleanup −%d"%data.pressure
	result.add_theme_color_override("font_color",MINT if data.get("success",false) else UI.GOLD)
	if data.completed:
		finished=true
		release.text="Back to floor"
		risk.hide()
		effect.text="Ticket complete" + ("    ·    +%d XP"%data.growth.amount if data.get("growth") else "")
		if last_seen.get("handoff"):
			var table: String=game.current_task_panel.table_names.get(last_seen.partyId,"Table")
			effect.text+="    ·    "+table+"   /   "+last_seen.handoff
		await get_tree().create_timer(1.1).timeout
		if is_inside_tree():close()
		return
	# Snapshot and acknowledgement may arrive in either order.
	await get_tree().create_timer(.32).timeout
	if finished or not is_inside_tree():return
	waiting=false
	risk.disabled=false
	snapshot(game.latest_snapshot.get("tasks",[]))

func return_ticket() -> void:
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

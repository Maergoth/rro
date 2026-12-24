class_name TaskPanel
extends VBoxContainer

const UI = preload("res://scripts/atlas_ui.gd")

signal task_claim_requested(task_id: String)
signal task_action_requested(task_id: String, action: String)

var character_id := ""
var current_role_id := ""
var cover_costs: Dictionary={}
var bar_skills:Dictionary={}
signal perk_requested(ticket: String,perk: String)
var primaries: Dictionary={}
var uses: Dictionary={}
var tasks: Array = []
var selected_task: Dictionary = {}
var queue_box: VBoxContainer
var queue_scroll: ScrollContainer
var detail_box: VBoxContainer
var title_label: Label
var workload_label: Label
var rested_xp:=-1
var role_label: Label
var prompt_label: Label
var table_target: Label
var consequence_label: Label
var stage: MinigameStage
var action_box: HBoxContainer
var rehearsal:=false
var visual:=false
var begin: Button
var care_button: Button
signal care_requested
signal cover_requested(ticket: String,cancel: bool)
var called_ticket:=""
var cleanup_button: Button
var cleanup_only := false
var cleanup: Dictionary={}
var show_cover: Button
var closing := false
var staff_only:=false
signal open_staff_tools(training: bool)
var kitchen_loss := 0
var all_tasks: Array = []
var support: Dictionary={}
var server_now:=0
signal activity_started(task: Dictionary)
const Round=preload("res://scripts/activity_round.gd")
const Menu=preload("res://scripts/menu_editor.gd")
const EXTRA_STEPS={"cook":"Cook","inspect":"Inspect","deliver":"Deliver"}
var table_names: Dictionary={}
var last_queue:=""
var last_detail:=""
const BurnerBoard=preload("res://scripts/burner_board.gd")
var burners: BurnerBoard
const PassStatus=preload("res://scripts/pass_status.gd")
var pass_status: PassStatus
var owns_pan:=false
const Scores=preload("res://scripts/work_scores.gd")
var scores: Scores
var score_toggle: Button
var scorecard: Dictionary={}

func _ready() -> void:
	add_theme_constant_override("separation", 10)
	title_label = Label.new()
	title_label.clip_text=true
	title_label.text = "ROLE WORKBOARD"
	title_label.add_theme_font_size_override("font_size", 20)
	title_label.add_theme_color_override("font_color", Color("7fd0b2"))
	var header:=HBoxContainer.new()
	add_child(header)
	title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	workload_label = Label.new()
	workload_label.add_theme_font_size_override("font_size", 12)
	workload_label.add_theme_color_override("font_color", Color("8fa1a1"))
	if visual:
		var load_row:=HBoxContainer.new()
		add_child(load_row)
		workload_label.clip_text=true
		workload_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		load_row.add_child(workload_label)
	else:add_child(workload_label)
	if visual:
		burners=BurnerBoard.new()
		add_child(burners)
		pass_status=PassStatus.new()
		add_child(pass_status)
		care_button=Button.new()
		care_button.custom_minimum_size=Vector2(315,46)
		UI.primary(care_button)
		care_button.pressed.connect(care_requested.emit)
		add_child(care_button)
		care_button.hide()
		cleanup_button = Button.new()
		cleanup_button.custom_minimum_size = Vector2(315,54)
		cleanup_button.add_theme_font_size_override("font_size",14)
		cleanup_button.pressed.connect(toggle_cleanup)
		cleanup_button.hide()
		add_child(cleanup_button)
	queue_scroll = ScrollContainer.new()
	queue_scroll.custom_minimum_size = Vector2(330, 215)
	queue_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	queue_box = VBoxContainer.new()
	queue_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_scroll.add_child(queue_box)
	add_child(queue_scroll)
	if visual:
		scores=Scores.new()
		add_child(scores)
		scores.hide()
		show_cover=Button.new()
		show_cover.toggle_mode=true
		show_cover.tooltip_text="Include open work from other roles. Preview a ticket before starting."
		show_cover.toggled.connect(func(_open: bool):
			score_toggle.button_pressed=false
			cleanup_only=false
			filter_tickets())
		header.add_child(show_cover)
		score_toggle=Button.new()
		score_toggle.text="Recent work"
		score_toggle.toggle_mode=true
		score_toggle.tooltip_text="See recent work and tip receipts."
		header.add_child(score_toggle)
		score_toggle.toggled.connect(func(open: bool):
			queue_scroll.visible=not open
			detail_box.visible=not open
			scores.visible=open
			scores.refresh(scorecard))
	add_child(HSeparator.new())
	detail_box = VBoxContainer.new()
	detail_box.add_theme_constant_override("separation", 7)
	role_label = Label.new()
	role_label.add_theme_font_size_override("font_size", 13)
	detail_box.add_child(role_label)
	prompt_label = Label.new()
	prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_label.custom_minimum_size = Vector2(300, 48)
	prompt_label.add_theme_font_size_override("font_size", 16)
	detail_box.add_child(prompt_label)
	if visual:
		table_target=Label.new()
		table_target.add_theme_font_size_override("font_size",14)
		table_target.mouse_filter=Control.MOUSE_FILTER_PASS
		table_target.clip_text=true
		detail_box.add_child(table_target)
		table_target.hide()
	stage = MinigameStage.new()
	stage.custom_minimum_size = Vector2(330, 142)
	detail_box.add_child(stage)
	consequence_label = Label.new()
	consequence_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	consequence_label.add_theme_color_override("font_color", Color("92a5a6"))
	consequence_label.add_theme_font_size_override("font_size", 12)
	detail_box.add_child(consequence_label)
	action_box = HBoxContainer.new()
	action_box.add_theme_constant_override("separation", 8)
	detail_box.add_child(action_box)
	add_child(detail_box)
	show_empty_detail()

func set_state(snapshot: Dictionary, own_character_id: String, role_id: String) -> void:
	if visual and snapshot.has("restedXp"):
		rested_xp=maxi(0,int(snapshot.restedXp))
	character_id = own_character_id
	current_role_id = role_id
	called_ticket=str(snapshot.get("managerCallId",""))
	tasks = snapshot.get("tasks", [])
	table_names={}
	for party in snapshot.get("parties",[]):
		table_names[party.id]=party.tableLabel
	if rehearsal or visual:
		stage.clock_offset=float(snapshot.serverTime)-Time.get_unix_time_from_system()*1000.
		tasks=tasks.duplicate()
		tasks.sort_custom(ticket_before)
	refresh_workload(snapshot)
	if visual:
		all_tasks = tasks
		support=snapshot.get("support",{})
		server_now=int(snapshot.serverTime)
		var before_service: bool=snapshot.shift.get("closedTraining",false) or snapshot.shift.get("prepUntil")!=null
		var show_pass: bool=not before_service and snapshot.shift.state=="open" and current_role_id in ["cook","chef","server"]
		pass_status.refresh(PassStatus.at_pass(snapshot) if show_pass else [],server_now)
		# Let the queue give up a row for Guest care and Call for help,
		# just as it does for the kitchen pass. It fills any unused space.
		queue_scroll.custom_minimum_size.y=159 if pass_status.visible or current_role_id=="manager" else 215
		care_button.visible=current_role_id=="manager" and not snapshot.shift.get("closedTraining",false)
		care_button.text="Manage floor"
		if current_role_id=="manager" and not show_cover.has_meta("floor"):
			show_cover.set_pressed_no_signal(true)
			show_cover.set_meta("floor",true)
		if before_service:
			staff_only=true
			show_prep_crew(snapshot)
			return
		if staff_only:
			staff_only=false
			score_toggle.show()
			show_empty_detail()
		scorecard=snapshot.get("scorecard",{})
		scores.refresh(scorecard)
		burners.refresh(snapshot.get("kitchen",{}),character_id)
		owns_pan=burners.by_ticket.values().any(func(pan):return pan.workerId==character_id)
		var issues:=0
		for p in snapshot.get("parties",[]):
			if p.get("recovery",{}).get("eligible"):issues+=1
		care_button.text="Manage floor    ·    %d waiting"%issues if issues>0 else "Manage floor"
		closing = snapshot.shift.state=="closing"
		show_burners()
		var work: Dictionary=snapshot.get("cleanup",{})
		cleanup=work
		kitchen_loss=int(work.get("penalty",0))
		var counts := []
		for pair in [["dishes","Dishes"],["trash","Trash"],["spills","Spills"],["maintenance","Repairs"]]:
			var amount:=int(work.get(pair[0],0))
			if amount>0:counts.append("%s %d"%[pair[1],amount])
		cleanup_button.visible = not counts.is_empty()
		if not cleanup_button.visible:cleanup_only=false
		cleanup_button.set_meta("counts"," · ".join(counts))
		if closing:
			workload_label.text="Closing" if counts else "Room clean"
			workload_label.add_theme_color_override("font_color",UI.GOLD)
		filter_tickets()
	else:refresh_tickets()

# Keep the roster stable while people move or the prep clock ticks.
func show_prep_crew(snapshot: Dictionary) -> void:
	var seats: Dictionary={}
	for seat in snapshot.get("trainingTables",[]):seats[seat.characterId]=seat.tableLabel
	var crew: Array=[]
	for person in snapshot.presences:
		if person.kind=="employee":
			crew.append([person.name,str(person.roleId).capitalize(),seats.get(person.characterId,"")])
	workload_label.text="1 table reserved" if seats.size()==1 else "%d tables reserved"%seats.size() if seats else "No drills in progress"
	var claimed: bool=snapshot.get("restedClaimed",false)
	var key:=str("prep",crew,claimed,rested_xp)
	if key==last_queue:return
	last_queue=key
	title_label.text="On duty   ·   %d"%crew.size()
	score_toggle.hide()
	show_cover.hide()
	burners.hide()
	for child in queue_box.get_children():
		child.hide()
		child.queue_free()
	for member in crew:
		var row:=HBoxContainer.new()
		queue_box.add_child(row)
		var who:=Label.new()
		who.text=member[0]
		who.clip_text=true
		who.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		row.add_child(who)
		var duty:=Label.new()
		duty.text=member[1] if not member[2] else "Training   ·   "+str(member[2])
		duty.add_theme_color_override("font_color",UI.GOLD if member[2] else Color("a0f1d4"))
		row.add_child(duty)
	role_label.text="RESTED XP" if claimed else "GET READY"
	table_target.hide()
	prompt_label.text="Pass a drill to double your next 1,000 character XP."
	if claimed:prompt_label.text="Earn double character XP on live tickets."
	consequence_label.text="Unused XP carries over. You can refill once per shift." if claimed else "Training reserves one table until you return to the shift."
	for child in action_box.get_children():
		child.hide()
		child.queue_free()
	for training in [false,true]:
		var tool:=Button.new()
		tool.text="Practice" if training else "Equip tools"
		tool.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tool.pressed.connect(open_staff_tools.emit.bind(training))
		action_box.add_child(tool)
		if training:UI.primary(tool)

func show_burners() -> void:
	if not visual:return
	burners.visible=not closing and (current_role_id in ["cook","chef"] or owns_pan or selected_task.get("challengeKind")=="sear")

func toggle_cleanup() -> void:
	score_toggle.button_pressed=false
	cleanup_only=not cleanup_only
	filter_tickets()

func _host_wipe(task:Dictionary) -> bool:
	if current_role_id!="host-busser":return false
	var surface:String=task.context.get("surface","")
	return surface.begins_with("table:") or surface.begins_with("chairs:")

func for_me(task: Dictionary) -> bool:
	if _host_wipe(task):return not task.claimedByCharacterId or task.claimedByCharacterId==character_id
	if task.context.get("surface"):return task.claimedByCharacterId==character_id
	return task.ownerRoleId==current_role_id or task.claimedByCharacterId==character_id or unanswered(task)

func preview_from_floor(ticket: Dictionary) -> void:
	score_toggle.button_pressed=false
	cleanup_only=false
	if not for_me(ticket):
		if ticket.context.get("cleanup"):cleanup_only=true
		else:show_cover.set_pressed_no_signal(true)
	filter_tickets()
	select_task(ticket)

func filter_tickets() -> void:
	var previous: String="All tickets" if show_cover.button_pressed else "My tickets"
	var action:=previous if cleanup_only else "Show cleanup"
	if closing:action="If everyone leaves now   +$%.2f"%(cleanup.get("relief",{}).get("extraCents",0)/100.)
	if cleanup_only and not closing:
		for task in all_tasks:
			if unanswered(task):
				action=previous+"    ·    %s calling"%table_names.get(task.partyId,"Table")
				break
	cleanup_button.text=action
	cleanup_button.disabled=closing
	cleanup_button.tooltip_text="The last exit hires relief for unfinished loads." if closing else "A backlog costs the Cook and Chef points. Teammates can share big loads."
	var tint: Color=UI.GOLD if kitchen_loss or closing else Color("8adac7")
	cleanup_button.add_theme_color_override("font_color",tint)
	cleanup_button.add_theme_color_override("font_disabled_color",tint)
	var available:=all_tasks.filter(func(t):return not for_me(t) and not t.claimedByCharacterId)
	show_cover.visible=not closing and not cleanup_only
	show_cover.text="My role only" if show_cover.button_pressed else "Cover · %d"%available.size()
	if closing or cleanup_only:tasks=all_tasks.filter(func(t):return t.context.get("cleanup")!=null or t.context.has("surface"))
	elif show_cover.button_pressed:tasks=all_tasks.filter(func(t):return for_me(t) or not t.claimedByCharacterId)
	else:tasks=all_tasks.filter(for_me)
	refresh_tickets()

func refresh_tickets() -> void:
	refresh_queue()
	if not selected_task.is_empty():
		for task in tasks:
			if str(task.get("id", "")) == str(selected_task.get("id", "")):
				select_task(task)
				return
		selected_task = {}
		show_empty_detail()
	# A refreshed queue is an invitation. Never select or claim the next ticket.

func priority(task: Dictionary) -> int:
	if task.claimedByCharacterId==character_id:return 10000
	if task.claimedByCharacterId!=null:return -10000
	if visual and task.context.get("reorderStage")=="call":
		if unanswered(task):return 8000 if task.context.get("assignedServerId")==character_id else 6000
		return 3600 if current_role_id=="server" else 3400
	return (2000 if task.ownerRoleId==current_role_id else 0)+(800 if task.rivalry else 0)+(400 if task.partyId else 0)+int(task.priority)

func unanswered(task: Dictionary) -> bool:
	return task.context.get("reorderStage")=="call" and not task.context.get("answeredAt")

func table_credit(ctx: Dictionary) -> String:
	if not ctx.get("assignedServerId") and ctx.get("suggestedServerId"):
		var name_hint:=str(ctx.suggestedName) if ctx.suggestedServerId!=character_id else "You"
		return "Section · "+(name_hint.left(11)+"…" if name_hint.length()>12 else name_hint)
	if not ctx.get("assignedServerId"):return "Tip unassigned"
	if ctx.assignedServerId==character_id:return "Tip · You"
	var who:=str(ctx.serverName)
	return "Tip · "+(who.left(11)+"…" if who.length()>12 else who)

func credit_hint(ctx: Dictionary) -> String:
	if not ctx.get("assignedServerId"):
		return "Anyone can greet guests in any section. The server who greets the table gets the tip."
	if ctx.assignedServerId==character_id:return "You greeted this table. You keep the tip even if a teammate takes the order."
	return str(ctx.serverName)+" greeted this table and keeps the tip even if you help."

func ticket_before(a: Dictionary,b: Dictionary) -> bool:
	var first:=priority(a)
	var second:=priority(b)
	if first==second and visual and unanswered(a) and unanswered(b):
		return a.context.get("respondBy",a.get("dueAt",0))<b.context.get("respondBy",b.get("dueAt",0))
	return first>second

func drink_name(context: Dictionary) -> String:
	if context.get("drinkLabel"):return str(context.drinkLabel)
	return Menu.DRINKS.get(context.get("drinkId"),"Drink")

func ticket_drink(context: Dictionary) -> String:
	if context.get("extra") or context.get("course",1)!=1 or not context.get("includeDrink",true):return ""
	if context.get("drinkLabel"):return str(context.drinkLabel)
	return Menu.DRINKS.get(context.get("drinkId"),"")

func order_label(context: Dictionary) -> String:
	if context.get("mealLabel"):
		return "%s ×%d"%[context.mealLabel,context.quantity] if context.get("quantity",1)>1 else str(context.mealLabel)
	if context.get("extra"):
		return {"garden":"Garden salad","cake":"Chocolate cake","sundae":"Berry sundae"}.get(context.extra,str(context.extra).capitalize())
	if not context.get("menuId") and context.get("drinkId"):return drink_name(context)
	var label: String=Menu.MAINS.get(context.get("menuId"),"House burger")
	if Round.Target.is_tomato(context):label="Grilled tomato"
	elif context.get("menuId")=="tasting" and (context.get("part")=="main" or context.get("course")==2 or context.get("reorderStage") or context.get("guestChallenge")):label="Onion steak"
	return "%s ×%d"%[label,context.quantity] if context.get("quantity",1)>1 else label

func refresh_workload(snapshot: Dictionary) -> void:
	var selected_slot: Dictionary = {}
	for slot_value in snapshot.get("dutySlots", []):
		var slot: Dictionary = slot_value
		if str(slot.get("occupantCharacterId", "")) == character_id:
			selected_slot = slot
			break
		if selected_slot.is_empty() and str(slot.get("roleId", "")) == current_role_id:
			selected_slot = slot
	if selected_slot.is_empty():
		workload_label.text = "LIVE WORKLOAD CALCULATING"
		return
	var workload := int(selected_slot.get("workload", 0))
	workload_label.text = "Steady" if workload < 45 else ("Busy" if workload < 70 else ("Peak" if workload < 90 else "Overloaded"))
	workload_label.add_theme_color_override("font_color", Color("80cdb1") if workload < 70 else (Color("efbc54") if workload < 90 else Color("e68b7e")))

# Give the assigned station first refusal. Only consider tasks in the
# observer's filtered view. A suggestion never claims or starts work.
func cover_suggestion() -> Dictionary:
	if not visual or not tasks.is_empty() or staff_only or closing or cleanup_only or show_cover.button_pressed:return {}
	for t in all_tasks:
		if t.id==support.get("id") and not t.claimedByCharacterId:return t
	return {}

func preview_support(id: String) -> void:
	for t in all_tasks:
		if t.id==id and t.state=="open" and not t.claimedByCharacterId:
			preview_from_floor(t)
			return

func _preview_ticket(id:String) -> void:
	# A row can outlive several snapshots. Read the current task on click.
	for task in tasks:
		if task.id==id:
			select_task(task)
			return

func _ticket_view(task:Dictionary) -> Array:
	# Include the display context, but exclude the potentially large steps,
	# challenge and route payloads. Nothing here retains the old snapshot.
	var pan:Dictionary=burners.by_ticket.get(task.id,{})
	return [character_id,current_role_id,cover_costs.get(task.ownerRoleId),called_ticket==task.id,
		kitchen_loss if task.ownerRoleId in ["cook","chef"] else 0,table_names.get(task.partyId),
		task.ownerRoleId,task.label,task.get("activityId"),task.get("challengeKind"),task.get("phaseIndex"),
		task.get("claimedByCharacterId"),task.get("dueAt"),not task.rivalry,Round.is_conversation(task),
		task.context.hash(),pan.get("label"),pan.get("workerName"),Round.hide_drink_time(task,bar_skills)]

func refresh_queue() -> void:
	var key:=str(closing,cleanup_only,kitchen_loss,called_ticket,show_cover.button_pressed if visual else false)
	if current_role_id=="dishwasher" and tasks.is_empty():key+=str("incoming",cleanup.get("incoming",0))
	var suggestion:=cover_suggestion()
	if tasks.is_empty() and visual:key+=str(support,show_cover.text)
	if not visual:
		for t in tasks:
			var ctx: Dictionary=t.get("context",{})
			key+=str(t.id,t.get("claimedByCharacterId"),t.get("phaseIndex"),t.get("dueAt"),ctx.get("orderCents"),
				ctx.get("checkedTime"),ctx.get("panLabel"),ctx.get("panCue"),ctx.get("reorderStage"),ctx.get("answeredAt"),ctx.get("assignedServerId"),ctx.get("suggestedServerId"),ctx.get("sense"),ctx.get("kitchenSense"),ctx.get("recook"),ctx.get("targetSeconds"))
	var incremental:=visual and not tasks.is_empty()
	if not incremental and key==last_queue:return
	last_queue="tickets" if incremental else key
	# Keep unchanged rows in the tree so focus, held clicks and scroll survive
	# a handoff elsewhere. Queued children can linger until the frame ends.
	var previous:={}
	for child in queue_box.get_children():
		if child.is_queued_for_deletion():continue
		if incremental and child.has_meta("ticket"):
			previous[child.get_meta("ticket")]=child
		else:
			child.hide()
			child.queue_free()
	var owned_count := 0
	for index in tasks.size():
		var task:Dictionary=tasks[index]
		var task_role := str(task.get("ownerRoleId", ""))
		var off_role := task_role != current_role_id and not _host_wipe(task)
		if not off_role: owned_count += 1
		var view:=_ticket_view(task) if visual else []
		var row:Button=previous.get(task.id)
		if row:
			if row.get_meta("view",[])==view:
				previous.erase(task.id)
				if row.get_index()!=index:queue_box.move_child(row,index)
				if row.has_meta("due"):set_time_left(row)
				continue
			# Move the replaced row aside once instead of shifting every
			# following ticket around it individually.
			queue_box.move_child(row,-1)
		var talking: bool=visual and Round.is_conversation(task)
		var claimed_by := str(task.get("claimedByCharacterId") if task.get("claimedByCharacterId")!=null else "")
		var unavailable := not claimed_by.is_empty() and claimed_by != character_id
		var button := Button.new()
		var hidden_time:=Round.hide_drink_time(task,bar_skills)
		var due_suffix:="" if visual or hidden_time else "  ·  %ds"%int((float(task.get("dueAt",0))-Time.get_unix_time_from_system()*1000.)/1000.)
		var marker := "YOUR ROLE" if not off_role else "COVER −%d"%cover_costs.get(task_role,18)
		button.text = "%s  ·  %s\n%s%s" % [str(task.get("label", "Work")), marker, str(task.get("lane", "now")).to_upper(), due_suffix]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if rehearsal or visual:
			var prefix: String=("RIVAL  " if task.rivalry else "")+str(table_names.get(task.partyId,"House"))
			button.set_meta("ticket",task.id)
			button.text="%s   /   %s\n%s%s"%[prefix,task.label,"YOURS" if claimed_by==character_id else marker,due_suffix]
			button.clip_text=true
			button.add_theme_font_size_override("font_size",14)
			if visual:
				if task.context.get("dinnerTray"):prefix+="  ·  Tray %d/%d"%[task.context.dinnerTray,task.context.dinnerTrays]
				if task.context.get("cleanup"):prefix=task.context.get("reporter","Kitchen")
				if task.context.get("prebus"):
					prefix=task.context.turnover.table
					button.set_meta("sense","Optional")
				if not talking:
					if task.context.get("orderCents"):prefix+="  $%d"%int(task.context.orderCents/100.)
					if task.context.get("plate") and task.context.quantity>1:prefix+="  %d/%d"%[task.context.plate,task.context.quantity]
					if task.context.get("requestNumber"):prefix+="  %d/%d"%[task.context.requestNumber,task.context.requestCount]
					if task.context.get("expectation") in ["time-sensitive","high-touch"]:prefix+="  Demanding"
				if kitchen_loss and task_role in ["cook","chef"]:marker+="  ·  Kitchen −%d"%kitchen_loss
				var title: String=Round.station_title(task)
				if not talking and task.context.get("event"):title=task.context.event
				if task.context.get("course",1)>1:prefix+="   ·   Course %d"%task.context.course
				var extra: String=task.context.get("reorderStage","")
				if not off_role and task.context.has("assignedServerId"):marker=table_credit(task.context)
				if extra=="call":
					prefix+=" calling" if unanswered(task) else " answered"
					if not talking:title=order_label(task.context)
					if unanswered(task):button.set_meta("sense",task.context.get("sense","Ready to order"))
					else:button.set_meta("answered",true)
				elif EXTRA_STEPS.has(extra):
					title="Extra order · "+EXTRA_STEPS[extra]
				if task_role in ["cook","chef"] and task.context.has("kitchenSense"):
					var reading: String=task.context.get("checkedTime","")
					button.set_meta("sense",task.context.kitchenSense if reading.is_empty() else "Checked · "+reading)
				if task.context.get("panActive"):
					var pan: Dictionary=burners.by_ticket.get(task.id,{})
					prefix=pan.get("label",task.context.get("panLabel",prefix))
					if unavailable:marker=pan.get("workerName","Crew")
					title="Cooking"
					button.set_meta("sense",task.context.get("panCue",""))
				if task.id==called_ticket:marker="Help requested   ·   "+marker
				if task.context.get("recook"):prefix="Remake · "+prefix
				button.set_meta("caption","%s   /   %s\n%s"%[prefix,title,"YOURS" if claimed_by==character_id else marker])
				if hidden_time or task.get("challengeKind") in ["scrub","spill"]:button.set_meta("sense","")
				elif task.context.get("targetSeconds") and not button.has_meta("sense"):
					button.set_meta("sense",Round.Target.duration(int(task.context.targetSeconds))+" target")
				elif not button.has_meta("sense"):button.set_meta("due",task.dueAt)
				set_time_left(button)
			if visual and task.context.get("recook"):button.add_theme_color_override("font_color",UI.GOLD)
			elif visual and task.context.get("panCue"):button.add_theme_color_override("font_color",UI.MINT)
			elif visual and unanswered(task):button.add_theme_color_override("font_color",UI.GOLD)
			elif task.rivalry:button.add_theme_color_override("font_color",Color("ffaf77"))
			elif visual and not off_role and character_id in [task.context.get("assignedServerId"),task.context.get("suggestedServerId")]:button.add_theme_color_override("font_color",UI.MINT)
			elif off_role:button.add_theme_color_override("font_color",Color("89a19e"))
		button.custom_minimum_size = Vector2(315, 52)
		button.disabled = unavailable
		button.tooltip_text = "This interaction belongs to %s." % task_role if off_role else "Owned responsibility."
		if visual:button.tooltip_text=task.label+"   ·   Preview ticket"
		if visual and task.context.has("assignedServerId"):button.tooltip_text=credit_hint(task.context)
		if talking:
			button.tooltip_text=Round.station_title(task)
			if task.context.get("targetSeconds"):button.tooltip_text+="   ·   "+Round.Target.hint(task.context)
		elif visual and task.context.get("targetSeconds"):
			var meal:=order_label(task.context)
			if task.context.get("recook"):meal="Remake · "+meal
			button.tooltip_text=meal+"   ·   "+Round.Target.hint(task.context)
		if visual:button.set_meta("view",view)
		button.pressed.connect(_preview_ticket.bind(task.id))
		queue_box.add_child(button)
		if button.get_index()!=index:queue_box.move_child(button,index)
	for row in previous.values():
		row.hide()
		row.queue_free()
	if tasks.is_empty():
		var empty := Label.new()
		empty.text = "All caught up. Watch the floor for the next arrival."
		if visual and not closing and not show_cover.button_pressed and all_tasks.any(func(t):return not t.claimedByCharacterId):
			empty.text="Your station is clear. Choose Cover to see other jobs."
		if not suggestion.is_empty():
			empty.text="Your station is clear. A teammate could use a hand."
		if current_role_id=="dishwasher" and not closing and cleanup.get("incoming",0):
			empty.text="Sink clear. %d pieces still at tables."%int(cleanup.incoming)
			if not suggestion.is_empty():empty.text+=" You can help while guests eat."
		if closing:empty.text="No tickets here"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		queue_box.add_child(empty)
		if not suggestion.is_empty():
			var offer:=Button.new()
			offer.set_meta("support_id",suggestion.id)
			offer.custom_minimum_size=Vector2(315,62)
			var task_name: String=Round.station_title(suggestion) if Round.is_conversation(suggestion) else suggestion.context.get("event",Round.station_title(suggestion))
			if table_names.has(suggestion.partyId):task_name=table_names[suggestion.partyId]+"   ·   "+task_name
			offer.text=task_name+"\n"+str(support.get("reason","Preview cover"))
			offer.clip_text=true
			offer.add_theme_font_size_override("font_size",15)
			offer.add_theme_color_override("font_color",UI.MINT)
			offer.tooltip_text="Preview this job. Choose Start cover to take it."
			offer.pressed.connect(preview_support.bind(suggestion.id))
			queue_box.add_child(offer)
	title_label.text = "ROLE WORKBOARD  ·  %d OWNED" % owned_count
	if rehearsal:
		title_label.text = ("Cleanup" if closing or cleanup_only else "Tickets · %d"%tasks.size()) if visual else "Tickets   ·   %d in your role"%owned_count
		highlight_ticket()

func set_time_left(b: Button) -> void:
	if b.has_meta("sense"):
		var hint: String=b.get_meta("sense")
		b.text=str(b.get_meta("caption"))+("   ·   "+hint if not hint.is_empty() else "")
		return
	var remaining:=ceili((float(b.get_meta("due"))-stage.clock_offset-Time.get_unix_time_from_system()*1000.)/1000.)
	var prefix:="Finish in " if b.has_meta("answered") else ""
	b.text=str(b.get_meta("caption"))+("   ·   %s%ds"%[prefix,remaining] if remaining>0 else "   ·   %ds late"%-remaining)

func highlight_ticket() -> void:
	for ticket in queue_box.get_children():
		if ticket.is_queued_for_deletion() or not ticket is Button or not ticket.has_meta("ticket"):continue
		var active: bool = ticket.get_meta("ticket")==selected_task.get("id")
		if ticket.has_meta("highlighted") and ticket.get_meta("highlighted")==active:continue
		ticket.set_meta("highlighted",active)
		var style := UI.box(Color("3c342b") if active else UI.TILE,UI.GOLD if active else UI.RULE)
		style.set_content_margin_all(9)
		ticket.add_theme_stylebox_override("normal",style)
		ticket.add_theme_stylebox_override("hover",style)

func _clear_call_button() -> void:
	var previous:=detail_box.get_node_or_null("CallForCover")
	if previous:
		detail_box.remove_child(previous)
		previous.queue_free()

func available_perks(task: Dictionary) -> Array:
	var current=task.get("claimedByCharacterId")
	var ctx:Dictionary=task.context
	if task.get("phaseIndex",0)!=0 or ctx.get("panActive") or task.get("rivalry") or ctx.get("guestChallenge") or ctx.get("ability") or (current and current!=character_id):return []
	var eligible:=[]
	for perk in primaries.get(task.get("primary",""),{}).get("perks",[]):
		if not perk.active or not uses.get(perk.id,0):continue
		if perk.id in ["drink-forgiveness","floater","warm-welcome","honest-wait","hot-pass","final-touch","signature"] and not ctx.has("chainIndex"):continue
		eligible.append(perk)
	return eligible

func select_task(task: Dictionary) -> void:
	selected_task = task
	var talking: bool=visual and Round.is_conversation(task)
	if visual:
		table_target.text=Round.Target.live(task.context,server_now)
		table_target.visible=not table_target.text.is_empty()
		if table_target.visible:
			var remake: bool=task.context.get("recook",false)
			if remake:table_target.text="Remake   ·   "+table_target.text
			table_target.add_theme_color_override("font_color",UI.GOLD if remake else UI.MINT)
			table_target.tooltip_text=("" if talking else order_label(task.context)+"\n")+Round.Target.hint(task.context)
	show_burners()
	var key:=str(task.id,called_ticket,task.context.get("panActive"),task.context.get("panCue"),task.get("phaseIndex"),task.get("claimedByCharacterId"),task.get("timing"),task.get("context",{}).get("ability"),task.get("rivalry"),kitchen_loss if task.ownerRoleId in ["cook","chef"] else 0)
	if visual and task.get("challengeKind")=="sear":key+=str(burners.kitchen.get("available"),burners.kitchen.get("capacity"),task.context.get("panAttended"))
	if visual:key+=str(task.context.get("assignedServerId"),task.context.get("serverName"),task.context.get("suggestedServerId"))
	if visual and task.context.get("cleanup"):key+=str(cleanup.get(task.context.cleanup,0))
	if visual and task.context.get("cleanup")=="dishes":key+=str(task.has("rackSteps"),cleanup.get("pans",0),cleanup.get("incoming",0))
	if visual and task.context.get("reorderStage"):
		key+=str(task.context.get("reorderStage"),task.context.get("answeredAt"),task.context.get("sense"))
	if last_detail==key:return
	_clear_call_button()
	last_detail=key
	if rehearsal:highlight_ticket()
	stage.band=task.get("timing",{})
	var owner_role := str(task.get("ownerRoleId", ""))
	var off_role := owner_role != current_role_id and not _host_wipe(task)
	var claimed_by := str(task.get("claimedByCharacterId") if task.get("claimedByCharacterId")!=null else "")
	role_label.text = "%s RESPONSIBILITY%s" % [owner_role.to_upper(), "  ·  COVER −%d"%cover_costs.get(owner_role,18) if off_role else ""]
	if _host_wipe(task):role_label.text="HOST / BUSSER   ·   TABLE CLEANING"
	role_label.add_theme_color_override("font_color", Color("d65b4c") if off_role else Color("7fd0b2"))
	var phase: Dictionary = task.get("phase", {})
	prompt_label.text = "%s\n%s" % [str(task.get("label", "Work")), str(phase.get("prompt", "Complete the next step."))]
	var phase_index := int(task.get("phaseIndex", 0))
	var phase_dots := ""
	for i in range(3):
		phase_dots += "\u25cf " if i <= phase_index else "\u25cb "
	prompt_label.text += "\nPhase %s" % phase_dots.strip_edges()
	stage.configure(str(task.get("grammar", "process")), phase_index)
	consequence_label.text = grammar_help(str(task.get("grammar", "process")))
	if rehearsal:
		role_label.text=str(table_names.get(task.partyId,"HOUSE"))+"   /   "+role_label.text
		consequence_label.text="Space to claim. Then hit the box three times. Tab changes tickets."
		if task.rivalry:consequence_label.text="Rival  ·  "+str(task.rivalry.challengeLabel)+"   /   "+str(task.rivalry.intensity)+"\n"+str(task.rivalry.counterplay.strategy)
		var node: Dictionary=primaries.get(task.get("primary",""),{})
		if not task.rivalry and not node.is_empty():
			consequence_label.text="%s  ·  Rank %d  ·  %d / 100 XP\nFinish for +%d XP. Every 100 XP earns 1 skill point.\nSpace to claim and play. Tab switches tickets."%[node.role.capitalize(),node.rank,int(node.xp)%100,20 if task.partyId else 10]
			if task.context.get("ability"):consequence_label.text+="   "+str(task.context.ability).capitalize()+" active."
	for child in action_box.get_children(): child.queue_free()
	if talking:
		var table: String=table_names.get(task.partyId,"Table")
		var credit: String=table_credit(task.context) if task.context.has("assignedServerId") else owner_role.capitalize()
		role_label.text=table+"    /    "+credit
		if off_role:role_label.text+="   ·   Cover −%d"%cover_costs.get(owner_role,18)
		role_label.tooltip_text=credit_hint(task.context) if task.context.has("assignedServerId") else ""
		prompt_label.text=Round.station_title(task)
		if task.context.get("reorderStage")=="call":
			prompt_label.text+="\n"+(task.context.get("sense","Ready to order") if unanswered(task) else "Call answered")
		consequence_label.text="The guest says each request once."
	elif visual:
		prompt_label.text=Round.station_title(task)+"\n"+task.label
		if task.context.get("menuId") or task.context.get("extra") or task.context.get("drinkOnly") or (task.get("challengeKind")=="pour" and task.context.get("drinkId")):
			var drink_only: bool=task.get("challengeKind")=="pour" or task.context.get("drinkOnly",false)
			var dish:=drink_name(task.context) if drink_only else order_label(task.context)
			var drink:="" if drink_only else ticket_drink(task.context)
			prompt_label.text=Round.station_title(task)+"\n"+dish+(" + "+drink if drink else "")
		if task.context.get("cleanup"):
			prompt_label.text=Round.TITLES[task.challengeKind]+"\n"+Round.cleanup_summary(task,cleanup)
		elif kitchen_loss and owner_role in ["cook","chef"]:
			prompt_label.text+="\nThe cleanup backlog is hurting kitchen work."
		if not task.rivalry:
			consequence_label.text=""
			if task.context.get("prebus"):
				prompt_label.text="Clear empty places   ·   "+task.context.turnover.table
				consequence_label.text="Guests are still seated. Take %d finished settings to the dish pit now or leave them for the next clear."%task.context.turnover.covers
			if task.context.get("ability"):consequence_label.text+="   "+str(task.context.ability).capitalize()+" active."
			if task.get("handoff"):consequence_label.text+="\nHandoff    ·    "+task.handoff
		if task.context.get("expectation"):
			role_label.text=str(table_names.get(task.partyId,"Table"))+"    /    "+str(task.context.expectation).capitalize()+"    /    "+owner_role.capitalize()
			if off_role:role_label.text+="   ·   Cover −%d"%cover_costs.get(owner_role,18)
		if task.context.get("orderCents"):
			var price:=int(task.context.orderCents)
			var special: String=task.rivalry.challengeLabel if task.rivalry else (drink_name(task.context) if task.challengeKind=="pour" else order_label(task.context))
			prompt_label.text="%s   ·   $%d\n%s"%[special,int(price/100.),Round.TITLES[task.challengeKind]]
			if task.context.get("requestNumber"):prompt_label.text+="   %d of %d"%[task.context.requestNumber,task.context.requestCount]
			if task.rivalry:consequence_label.text=str(task.rivalry.counterplay.strategy)
		if task.context.get("quantity",1)>1:
			var part:="Plate %d of 2"%task.context.plate if task.context.get("plate") else "Double order"
			consequence_label.text+="\n"+part+"    ·    Both plates must be ready."
		var extra: String=task.context.get("reorderStage","")
		if extra=="call":
			var table: String=table_names.get(task.partyId,"Table")
			role_label.text=table+"    /    "+(table_credit(task.context) if task.context.has("assignedServerId") else "ANYONE CAN HELP")
			if off_role:role_label.text+="    ·    Cover −%d"%cover_costs.get(owner_role,18)
			var cue: String=task.context.get("sense","Ready to order") if unanswered(task) else "Call answered"
			prompt_label.text=cue+"\n"+order_label(task.context)
			if unanswered(task):
				var start_action:="Start cover" if off_role else "Start activity"
				consequence_label.text=start_action+" answers the call.\nA long wait can lead to a complaint."
			else:
				consequence_label.text="Finish taking the order before it’s due.\nReturning this ticket keeps the call answered."
		elif EXTRA_STEPS.has(extra):
			var subtitle:=str(EXTRA_STEPS[extra])+" extra order"
			if task.context.get("orderCents"):subtitle+="    ·    $%d"%int(task.context.orderCents/100.)
			if task.context.get("requestNumber"):subtitle+="    ·    %d/%d"%[task.context.requestNumber,task.context.requestCount]
			prompt_label.text=subtitle+"\n"+order_label(task.context)
		role_label.tooltip_text=""
		if task.context.has("assignedServerId"):
			role_label.tooltip_text=credit_hint(task.context)
			if extra!="call":
				role_label.text=str(table_names.get(task.partyId,"Table"))+"   /   "+table_credit(task.context)
				if off_role:role_label.text+="   ·   Cover −%d"%cover_costs.get(owner_role,18)
				elif task.context.get("expectation") in ["time-sensitive","high-touch"]:role_label.text+="   ·   Demanding"
	for perk in available_perks(task):
		var activate:=Button.new()
		activate.text="%s  ×%d"%[perk.label,uses[perk.id]]
		activate.tooltip_text=perk.effect
		activate.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		activate.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		activate.add_theme_font_size_override("font_size",14)
		activate.pressed.connect(perk_requested.emit.bind(task.id,perk.id))
		action_box.add_child(activate)
	if visual:
		if not claimed_by.is_empty() and claimed_by!=character_id:
			consequence_label.text="A teammate has this ticket."
			return
		var choice: bool=task.has("rackSteps") and claimed_by.is_empty()
		if choice:
			var pans:=int(cleanup.get("pans",0))
			prompt_label.text="Wash %d pieces"%int(cleanup.dishes)
			if pans:prompt_label.text+="   ·   %d pan%s"%[pans,"s" if pans!=1 else ""]
			var incoming:=int(cleanup.get("incoming",0))
			if incoming:prompt_label.text+="\n%d more still at tables"%incoming
			consequence_label.text="Scrub pans or wash a rack of tableware."
			var rack:=Button.new()
			rack.name="QuickRack"
			rack.text="Quick rack"
			rack.tooltip_text="Sort dishes into the rack. Trains Rack Flow. Cooked-on pans stay in the pit."
			rack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			rack.custom_minimum_size=Vector2(110,54)
			rack.pressed.connect(start_rack.bind(task))
			action_box.add_child(rack)
		begin=Button.new()
		begin.text="Resume" if claimed_by==character_id else "Start activity" if not off_role else "Start cover"
		if choice:
			begin.text="Scrub"
			begin.tooltip_text="Hand wash the full load, including pans. Trains Chemistry."
		if task.context.get("panActive"):
			begin.text="Step away" if task.context.get("panAttended") else "Visit kitchen"
			prompt_label.text=task.context.panLabel+"\n"+str(task.context.get("panCue") if task.context.get("panCue") else "Cooking")
			consequence_label.text="This pan can burn. Check the kitchen to see the crust and turn it."
		elif task.get("challengeKind")=="sear" and not burners.kitchen.get("available"):
			var missing: bool=not burners.kitchen.get("capacity")
			if claimed_by.is_empty():
				begin.text="No working burners" if missing else "All burners in use"
				begin.disabled=true
			consequence_label.text="Ask the owner to repair or install a range." if missing else "The crew shares these burners. You can start when someone frees one."
		UI.primary(begin)
		begin.custom_minimum_size=Vector2(110 if choice else 146,54)
		begin.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		begin.pressed.connect(activity_started.emit.bind(task))
		action_box.add_child(begin)
		if current_role_id=="manager" and claimed_by.is_empty() and not closing:
			var requested: bool=called_ticket==task.id
			var ask:=Button.new()
			ask.name="CallForCover"
			ask.text="Cancel request" if requested else "Call for help"
			ask.tooltip_text="Clear this request." if requested else "Suggest this ticket to free teammates for 20 seconds. Replaces your previous request. They choose whether to help."
			ask.custom_minimum_size=Vector2(125,36)
			ask.add_theme_font_size_override("font_size",15)
			ask.pressed.connect(cover_requested.emit.bind(task.id,requested))
			detail_box.add_child(ask)
		return
	if claimed_by.is_empty():
		var claim := Button.new()
		claim.text = "CLAIM TASK" if not off_role else "COVER (−%d)"%cover_costs.get(owner_role,18)
		if rehearsal:
			claim.text = "Space   ·   Claim ticket" if not off_role else "Space   ·   Cover (−%d)"%cover_costs.get(owner_role,18)
			UI.primary(claim)
		claim.custom_minimum_size.y = 52
		claim.add_theme_font_size_override("font_size", 18)
		claim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		claim.pressed.connect(request_claim.bind(str(task.get("id", ""))))
		action_box.add_child(claim)
	elif claimed_by == character_id:
		var actions: Array = phase.get("actions", [])
		if not actions.is_empty():
			var action := str(actions[0])
			var button := Button.new()
			button.text = humanize(action)
			if rehearsal:
				button.text="Space  ·  "+button.text
				button.custom_minimum_size.y=44
				button.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
				button.add_theme_font_size_override("font_size",14)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.add_theme_color_override("font_color", Color("f3e8c8"))
			if rehearsal:UI.primary(button)
			button.pressed.connect(request_action.bind(str(task.get("id", "")), action))
			action_box.add_child(button)
	else:
		var coworker := Label.new()
		coworker.text = "Claimed by a coworker"
		action_box.add_child(coworker)

func start_rack(task: Dictionary) -> void:
	var chosen:=task.duplicate(true)
	chosen.dishMethod="rack"
	chosen.challengeKind="rack"
	chosen.label="Wash a rack"
	chosen.steps=chosen.rackSteps
	chosen.phase=chosen.steps[0]
	chosen.phaseCount=chosen.steps.size()
	activity_started.emit(chosen)

func request_claim(task_id: String) -> void:
	task_claim_requested.emit(task_id)

func request_action(task_id: String, action: String) -> void:
	task_action_requested.emit(task_id, action)

func show_empty_detail() -> void:
	_clear_call_button()
	last_detail=""
	role_label.tooltip_text=""
	stage.band={}
	role_label.text = "SELECT OWNED WORK"
	prompt_label.text = "Every interaction is multi-step and fallible. Choose a queue item to begin."
	consequence_label.text = "Late work drains patience."
	stage.configure("process", 0)
	if visual:
		stage.hide()
		table_target.hide()
		show_burners()
		role_label.text="READY WHEN YOU ARE"
		prompt_label.text="Select a ticket to preview it."
		consequence_label.text="Only Start activity or Start cover puts you to work. Return a ticket to let another worker take it."
		begin=null
	for child in action_box.get_children(): child.queue_free()

func play_key(key: int) -> void:
	if visual and is_instance_valid(scores) and scores.visible:return
	if tasks.is_empty():return
	if key==KEY_TAB:
		var index:=tasks.find_custom(func(t):return t.id==selected_task.get("id"))
		select_task(tasks[(index+1)%tasks.size()])
	elif not selected_task.is_empty() and not visual and key==KEY_SPACE:
		if selected_task.claimedByCharacterId==null:request_claim(selected_task.id)
		elif selected_task.claimedByCharacterId==character_id:request_action(selected_task.id,selected_task.phase.actions[0])

func humanize(value: String) -> String:
	return value.replace("-", " ").capitalize()

func grammar_help(grammar: String) -> String:
	var help := {
		"dialogue": "Observe the guest's stated need, answer it directly, then close the loop.",
		"orchestration": "Resolve dependency pressure—not simply the oldest card.",
		"allocation": "Protect reserves while committing enough resources to change the outcome.",
		"scheduling": "Fit hard constraints, buffers, and promised times without collision.",
		"evidence": "Reconcile paperwork against physical state before signing responsibility.",
		"diagnosis": "Inspect, test a cause, then verify the correction.",
		"memory": "Encode seats, modifiers, exceptions, and the high-risk confirmation.",
		"precision": "Set up safely, control the gesture, inspect before handoff.",
		"packing": "Optimize compatibility, balance, access, and downstream unloading.",
		"route": "Scan hazards and chain full-hands stops with explicit handoffs.",
		"process": "Calibrate, control concurrent state, verify release.",
		"construction": "Measure utilities and clearance, place for flow, simulate before commit.",
	}
	return str(help.get(grammar, help.process))

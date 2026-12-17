extends Panel
## A ticket ID is bound to each control until that ticket leaves the kitchen.
## Staff can browse the list without claiming work or starting any heat.
signal selected(ticket: Dictionary)
const UI:=preload("res://scripts/atlas_ui.gd")
const Target:=preload("res://scripts/recipe_target.gd")
const INK:=Color("103e5d")
const MINT:=Color("a0f1d4")
const GOLD:=Color("ffd484")
var buttons: Dictionary={}
var tickets: Dictionary={}
var slips: Dictionary={}
var pulled:=""
var appliance_id:=""
var list:=VBoxContainer.new()
var heading: Label
var footer: Label
var board_view:=preload("res://scripts/kitchen_tickets.gd").new()
var expand:Button
var wide:=false
var initialized:=false
var job:=""
var timestamp:=0
var slips_data:Array=[]
var allowed:={}
var rail:ScrollContainer

static func in_use(kitchen:Dictionary,appliance:String,worker:String) -> bool:
	if not appliance:return false
	for pan in kitchen.get("burners",[]):
		if pan.get("applianceId")==appliance and pan.workerId!=worker and pan.get("attended",false):return true
	return false

static func can_take(kitchen:Dictionary,task_id:String,worker:String) -> bool:
	for pan in kitchen.get("burners",[]):
		if pan.taskId!=task_id:continue
		if pan.workerId!=worker and pan.get("attended",true):return false
		return not in_use(kitchen,pan.get("applianceId",""),worker)
	return false

func _ready() -> void:
	add_theme_stylebox_override("panel",UI.box(Color("0d344bec"),Color("40778c"),27,2))
	heading=UI.text(self,Rect2(18,16,213,39),"Grill orders",23,UI.PAPER,820)
	rail=ScrollContainer.new()
	rail.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(self,rail,Rect2(12,66,226,610))
	rail.add_child(list)
	list.size_flags_horizontal=SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",8)
	footer=UI.text(self,Rect2(19,684,211,98),"",16,MINT,640)
	footer.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.place(self,board_view,Rect2(0,66,248,676))
	board_view.hide()
	board_view.picked.connect(_pull)
	expand=UI.button(self,Rect2(13,12,128,43),"Tickets",_spread,17)
	expand.hide()

func _pull(id:String) -> void:
	if not tickets.has(id) or not allowed.has(id):return
	wide=false
	_draw_board()
	selected.emit(tickets[id])

func _spread() -> void:
	wide=not wide
	_draw_board()

func _draw_board() -> void:
	# Expand over the grill only when browsing. Fold back against the right
	# edge the moment the cook selects a pan, leaving the surface clickable.
	board_view.position=Vector2(-625 if wide else 0,64)
	board_view.size=Vector2(873 if wide else 248,675)
	expand.text="Narrow" if wide else "Tickets  %d"%slips_data.size()
	expand.tooltip_text="One column" if wide else "Show three columns"
	board_view.update_queue(slips_data,allowed,job,timestamp,3 if wide else 1)

func key_choices() -> Array:
	if not board_view.visible:return list.get_children()
	return board_view.choices+[expand]

func _pick(id: String) -> void:
	if slips.has(id):
		var slip:Button=slips[id]
		if slip.disabled:return
		pulled=id
		var next:String=slip.get_meta("next")
		if next and tickets.has(next):selected.emit(tickets[next])
		return
	if tickets.has(id) and not buttons[id].disabled:selected.emit(tickets[id])

func _button(id: String) -> Button:
	var b:=Button.new()
	b.custom_minimum_size=Vector2(202,84)
	b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	b.pressed.connect(_pick.bind(id))
	list.add_child(b)
	UI.text(b,Rect2(12,6,182,23),"",15,MINT,730).name="Table"
	UI.text(b,Rect2(12,28,182,28),"",16,UI.PAPER,770).name="Meal"
	UI.text(b,Rect2(12,55,182,23),"",14,Color("cbebf7"),660).name="Action"
	return b

static func _key(task:Dictionary) -> String:
	# A joined table has one party id, even when dinner arrives on several trays.
	return "party/"+str(task.partyId) if task.get("partyId") else "order/"+str(task.id)

func _slip(key:String,group:Array,board,available:int,current:String,blocked:bool) -> void:
	if not slips.has(key):slips[key]=_button(key)
	var b:Button=slips[key]
	var first:Dictionary=group[0]
	var table:String=first.context.get("ticketLabel",board.table_names.get(first.partyId,"House"))
	var pending:=""
	var hot:=""
	var names:Dictionary={}
	var count:=0
	for task in group:
		var meal:String=board.order_label(task.context.merged({"quantity":1},true))
		names[meal]=names.get(meal,0)+1
		if task.context.get("panActive"):
			count+=1
			if not hot and task.id!=current:hot=task.id
		elif not pending and not task.get("claimedByCharacterId"):pending=task.id
	var next:=pending if available and pending else hot
	b.set_meta("next",next)
	b.disabled=blocked or not next
	var open:=pulled==key
	b.get_node("Table").text="%s    ·    %d plates"%[table,group.size()]
	var summary:=PackedStringArray()
	for meal in names:summary.append(str(meal)+(" ×%d"%names[meal] if names[meal]>1 else ""))
	b.get_node("Meal").text="  ·  ".join(summary)
	b.get_node("Meal").text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	b.get_node("Action").text="Next pan" if open and pending and available else "Pull ticket" if not open and pending and available else "%d on heat"%count if count else "No free burner"
	b.tooltip_text=table+"\n"+"\n".join(summary)
	if not b.has_meta("open") or b.get_meta("open")!=open:
		b.set_meta("open",open)
		UI.skin(b,Color("145859") if open else INK,GOLD if open else MINT,Color("217780"),16)

func refresh(game,current: String,blocked: bool) -> void:
	var snap: Dictionary=game.latest_snapshot
	var available:=int(snap.get("kitchen",{}).get("available",0))
	var elsewhere:={}
	if appliance_id:
		available=0
		for unit in snap.get("kitchen",{}).get("appliances",[]):
			if unit.id==appliance_id:available=int(unit.count)
		for pan in snap.get("kitchen",{}).get("burners",[]):
			if pan.applianceId==appliance_id:available-=1
			else:elsewhere[pan.taskId]=true
		available=maxi(0,available)
	var worker: String=game.bootstrap.character.id
	var occupied:=in_use(snap.get("kitchen",{}),appliance_id,worker)
	blocked=blocked or occupied
	var board=game.current_task_panel
	var active: Array=[]
	var fresh: Array=[]
	tickets.clear()
	for t in snap.get("tasks",[]):
		if t.get("challengeKind")!="sear":continue
		if elsewhere.has(t.id):continue
		if t.claimedByCharacterId and t.claimedByCharacterId!=worker:
			if not t.context.get("panActive") or not can_take(snap.kitchen,t.id,worker):continue
		tickets[t.id]=t
		if t.context.get("panActive"):active.append(t)
		else:fresh.append(t)
	# Rehearsal orders have no guest or course. Keep their individual
	# controls available even when a real kitchen is also in service.
	var rows:Array=snap.get("kitchen",{}).get("tickets",[])
	var order_ids:={}
	for row in rows:
		for meal in row.items:order_ids[meal.taskId]=true
	var display:bool=not rows.is_empty()
	if display:
		rows=rows.duplicate()
		for task in active+fresh:
			if order_ids.has(task.id):continue
			var started:=int(task.get("createdAt",snap.serverTime))
			var hot:bool=task.context.get("panActive",false)
			rows.append({"id":task.id,"server":"","table":"Practice" if task.context.get("practice") else str(task.context.get("ticketLabel","Grill")),
				"orderedAt":started,"dueAt":int(task.get("dueAt",started+600000)),"course":"Entree","started":hot,"ready":false,
				"items":[{"taskId":task.id,"seat":1,"name":board.order_label(task.context),"started":hot,"ready":false}]})
	board_view.visible=display
	expand.visible=display
	rail.visible=not display
	heading.visible=not display
	footer.position.y=738 if display else 684
	footer.size.y=54 if display else 98
	if display:
		if not initialized:wide=not current and not active and (rows.size()>1 or rows[0].items.size()>2)
		if job!=current and current:wide=false
		initialized=true
		job=current
		timestamp=int(snap.serverTime)
		allowed={}
		for t in active+fresh:
			if blocked or t.id==current:continue
			if t.context.get("panActive"):
				allowed[t.id]="Take over pan" if t.claimedByCharacterId!=worker else "Check pan"
			elif available and not t.claimedByCharacterId:allowed[t.id]="Start cooking"
		slips_data=rows
		_draw_board()
		footer.text="Another cook is using this grill." if occupied else "%d free burner%s"%[available,"" if available==1 else "s"] if available else "All burners in use"
		return
	initialized=false
	for id in buttons.keys():
		if tickets.has(id):continue
		buttons[id].hide()
		buttons[id].queue_free()
		buttons.erase(id)
	var groups:Dictionary={}
	for t in active+fresh:
		var key:=_key(t)
		if not groups.has(key):groups[key]=[]
		groups[key].append(t)
		if current==t.id:pulled=key
	for key in slips.keys():
		if groups.has(key) and groups[key].size()>1:continue
		slips[key].hide()
		slips[key].queue_free()
		slips.erase(key)
	if not groups.has(pulled):pulled=""
	heading.text=("Tickets · %d" if appliance_id and snap.get("kitchen",{}).has("sideOrders") else "Grill tickets  ·  %d")%groups.size()
	var n:=0
	var lines:Array=[]
	for key in groups:
		var group:Array=groups[key]
		if group.size()>1:
			_slip(key,group,board,available,current,blocked)
			lines.append(key)
		lines.append_array(group)
	for t in lines:
		if t is String:
			if slips[t].get_index()!=n:list.move_child(slips[t],n)
			n+=1
			continue
		var id: String=t.id
		if not buttons.has(id):buttons[id]=_button(id)
		var button: Button=buttons[id]
		var key:=_key(t)
		button.visible=not slips.has(key) or pulled==key
		if button.get_index()!=n:list.move_child(button,n)
		n+=1
		var hot: bool=t.context.get("panActive",false)
		var focus:=id==current
		var table: String=t.context.get("ticketLabel",board.table_names.get(t.partyId,"House"))
		var method:="Grill"
		if not Target.is_tomato(t.context) and t.context.get("menuId") in ["special","tasting"]:
			method=["Grill","Baste","Finish onions"][clampi(int(t.phaseIndex),0,2)]
		var portion: Dictionary=t.context.get("portion",{})
		if not hot and t.get("steps") and t.steps[int(t.phaseIndex)]:
			portion=t.steps[int(t.phaseIndex)].challenge.get("recipe",{}).get("portion",{})
		if portion:method=portion.doneness
		var assignment: String=t.context.get("panLabel",table) if hot else table
		if t.context.get("recook"):assignment="Remake · "+assignment
		var meal: String=board.order_label(t.context.merged({"quantity":1},true))
		var text: String=method+"   ·   "+("Selected" if focus else "Switch" if hot else "Start" if available else "No free burner")
		if slips.has(key):
			if not hot:assignment=str(t.context.get("orderSide",method))
			if t.context.get("recook") and not hot:assignment="Remake · "+assignment
		elif not hot and not focus and available:text="Pull ticket"
		if hot and not focus and t.claimedByCharacterId!=worker:text="Take over pan"
		if portion and not available and not hot:text=method+"   ·   Full"
		var cue: String=t.context.get("panCue","")
		if cue and not focus:text=cue+"   ›"
		button.disabled=blocked or focus or (not hot and not available)
		button.tooltip_text=assignment+"   /   "+meal+"\n"+text
		button.get_node("Table").text=assignment
		button.get_node("Table").add_theme_color_override("font_color",GOLD if focus or cue or t.context.get("recook") else MINT)
		button.get_node("Meal").text=meal
		button.get_node("Meal").text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		button.get_node("Action").text=text
		var style:=str(focus,hot,blocked,button.disabled)
		if button.get_meta("state","")!=style:
			button.set_meta("state",style)
			UI.skin(button,Color("64472d") if focus else Color("155862") if hot else INK,
				GOLD if focus else Color("529bad"),Color("217780"),16)
	footer.text="Choose a pan to switch. Claim an order, then start the heat." if available else "All burners in use. Choose a pan to switch."
	if not tickets:footer.text="Waiting for new grill orders."
	if appliance_id:
		footer.text="All burners in use" if not available else "%d free burner%s"%[available,"" if available==1 else "s"]
	if occupied:footer.text="Another cook is using this grill."

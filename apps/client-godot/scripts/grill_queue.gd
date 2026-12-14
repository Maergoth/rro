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
var appliance_id:=""
var list:=VBoxContainer.new()
var heading: Label
var footer: Label

func _ready() -> void:
	add_theme_stylebox_override("panel",UI.box(Color("0d344bec"),Color("40778c"),27,2))
	heading=UI.text(self,Rect2(18,16,213,39),"Grill orders",23,UI.PAPER,820)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(self,scroll,Rect2(12,66,226,610))
	scroll.add_child(list)
	list.size_flags_horizontal=SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",8)
	footer=UI.text(self,Rect2(19,684,211,98),"",16,MINT,640)
	footer.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _pick(id: String) -> void:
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
	var board=game.current_task_panel
	var active: Array=[]
	var fresh: Array=[]
	tickets.clear()
	for t in snap.get("tasks",[]):
		if t.get("challengeKind")!="sear":continue
		if elsewhere.has(t.id):continue
		if t.claimedByCharacterId and t.claimedByCharacterId!=worker:continue
		tickets[t.id]=t
		if t.context.get("panActive"):active.append(t)
		else:fresh.append(t)
	for id in buttons.keys():
		if tickets.has(id):continue
		buttons[id].hide()
		buttons[id].queue_free()
		buttons.erase(id)
	heading.text="Grill orders  ·  %d"%tickets.size()
	var n:=0
	for t in active+fresh:
		var id: String=t.id
		if not buttons.has(id):buttons[id]=_button(id)
		var button: Button=buttons[id]
		if button.get_index()!=n:list.move_child(button,n)
		n+=1
		var hot: bool=t.context.get("panActive",false)
		var focus:=id==current
		var table: String=board.table_names.get(t.partyId,"House")
		var method:="Grill"
		if not Target.is_tomato(t.context) and t.context.get("menuId") in ["special","tasting"]:
			method=["Grill","Baste","Finish onions"][clampi(int(t.phaseIndex),0,2)]
		var portion: Dictionary=t.context.get("portion",{})
		if not hot and t.get("steps") and t.steps[int(t.phaseIndex)]:
			portion=t.steps[int(t.phaseIndex)].challenge.get("recipe",{}).get("portion",{})
		if portion:method=portion.doneness
		var assignment: String=t.context.get("panLabel",table) if hot else table
		if t.context.get("recook"):assignment="Remake · "+assignment
		var meal: String=board.order_label(t.context)
		var text: String=method+"   ·   "+("Selected" if focus else "Switch" if hot else "Claim" if available else "No free burner")
		if portion and not available and not hot:text=method+"   ·   Full"
		var cue: String=t.context.get("panCue","")
		if cue and not focus:text=cue+"   ›"
		button.disabled=blocked or focus or (not hot and not available)
		button.tooltip_text=assignment+"   /   "+meal+"\n"+text
		button.get_node("Table").text=assignment
		button.get_node("Table").add_theme_color_override("font_color",GOLD if focus or cue or t.context.get("recook") else MINT)
		button.get_node("Meal").text=meal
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

extends Control
## Whole cuts stay in storage through the first three swipes. Only the
## server's batch receipt commits the stock change and labels each piece.
const UI=preload("res://scripts/atlas_ui.gd")
const Drawer=preload("res://scripts/protein_drawer.gd")
const INK:=Color("103e5d")
const SEA:=Color("007b77")
const MID:=Color("4c6c80")
const PAPER:=Color("fcfeff")
const RED:=Color("ac3e28")
const NAMES={"patty":"Ground beef roll","steak":"Strip loin","medallion":"Tenderloin"}
var game
var choices: Dictionary={}
var surface:=preload("res://scripts/portion_surface.gd").new()
var cuts: Array
var result: Dictionary={}
var close_button: Button
var again: Button
var progress: Label
var detail: Label
var status: Label
var pending:=""
var stock: Dictionary={}
var ready_counts: Dictionary={}
var problem:=""
var meat_tab: Button
var veg_tab: Button
var pantry:=preload("res://scripts/pantry_board.gd").new()
var dates: Array=[]
var second:=-1
var offset:=0

func setup(host) -> void:
	game=host
	name="PortionBoard"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	UI.block(self,Rect2(0,0,1600,900),Color("082940c4"))
	var card:=Panel.new()
	card.add_theme_stylebox_override("panel",UI.box(PAPER,Color.TRANSPARENT,40))
	UI.place(self,card,Rect2(252,63,1096,774))
	UI.text(card,Rect2(39,22,210,60),"Prep ahead",33,INK,850,HORIZONTAL_ALIGNMENT_LEFT,true)
	meat_tab=UI.button(card,Rect2(256,28,172,47),"Portion meat",_tab.bind(false),17)
	veg_tab=UI.button(card,Rect2(434,28,172,47),"Ingredients",_tab.bind(true),17)
	progress=UI.text(card,Rect2(612,30,258,44),"",20,SEA,810,HORIZONTAL_ALIGNMENT_RIGHT)
	close_button=UI.button(card,Rect2(901,26,155,50),"Back to shift",close,18)
	UI.skin(close_button,INK,INK,SEA,25)
	for kind in NAMES:
		var x:=40+NAMES.keys().find(kind)*344
		var choice:=UI.button(card,Rect2(x,100,328,88),"",choose.bind(kind),18)
		choices[kind]=choice
		var icon:=preload("res://scripts/protein_orders.gd").Cut.new()
		icon.protein=kind
		icon.whole=true
		icon.scale=Vector2(.77,.77)
		icon.mouse_filter=MOUSE_FILTER_IGNORE
		UI.place(choice,icon,Rect2(8,9,88,88))
		UI.text(choice,Rect2(82,4,233,30),NAMES[kind],20,INK,810).name="Cut"
		UI.text(choice,Rect2(82,32,238,25),"",16,MID,670).name="Count"
		UI.text(choice,Rect2(82,56,239,25),"",15,SEA,700).name="Expiry"
	UI.place(card,surface,Rect2(38,211,1020,400))
	cuts=surface.cuts
	surface.sliced.connect(_slice)
	status=UI.text(card,Rect2(45,629,1006,42),"",23,INK,810)
	detail=UI.text(card,Rect2(45,674,1006,60),"",18,MID,630)
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	again=UI.button(card,Rect2(835,653,216,58),"Next cut",_next,20)
	UI.skin(again,SEA,SEA,INK,29)
	UI.place(card,pantry,Rect2(39,100,1018,652))
	pantry.setup(game,progress)
	pantry.hide()
	game.realtime.command_acknowledged.connect(_accepted)
	game.realtime.command_rejected.connect(_rejected)
	game.realtime.realtime_error.connect(_disconnected)
	close_button.grab_focus()
	refresh(game.latest_snapshot)
	_tab(_available().is_empty())

func _tab(veg: bool) -> void:
	if pending or pantry.pending:return
	for button in [meat_tab,veg_tab]:
		var active: bool=button==veg_tab if veg else button==meat_tab
		UI.skin(button,SEA if active else Color("e8f3f7"),Color.TRANSPARENT,Color("007b77") if active else Color("dbf8ed"),24)
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			button.add_theme_color_override(state,PAPER if active else INK)
	for node in choices.values()+[surface,status,detail,again]:node.visible=not veg
	pantry.visible=veg
	if veg:pantry.render()
	else:_render()

func _process(_delta: float) -> void:
	if pantry.visible:return
	var now:=Time.get_ticks_msec()+offset
	if second==floori(now/1000.):return
	second=floori(now/1000.)
	for row in dates:
		var life: Label=choices[row.protein].get_node("Expiry")
		var minutes:=ceili((int(row.get("expiresAt",0))-now)/60000.)
		life.text="90 min after prep"
		if row.get("expiresAt"):
			life.text="%d expire in %d min"%[row.expiring,minutes] if minutes>0 else "Checking freshness…"
			if row.expiring==1 and minutes>0:life.text="1 expires in %d min"%minutes
		if row.wasted:life.text+="  ·  %d lost"%row.wasted
		life.add_theme_color_override("font_color",RED if minutes>0 and minutes<=5 else SEA)

func refresh(snapshot: Dictionary) -> void:
	if snapshot.shift.state!="open" or snapshot.shift.get("closedTraining",false):
		close()
		return
	offset=int(snapshot.serverTime)-Time.get_ticks_msec()
	dates=snapshot.get("meatDates",[])
	pantry.update_stock(snapshot)
	var fresh: Dictionary={}
	var supplies: Dictionary={}
	for kind in NAMES:
		fresh[kind]=0
		supplies[kind]=0
	for row in snapshot.get("wholeStock",[]):fresh[row.protein]=int(row.units)
	for row in snapshot.get("proteinDrawer",[]):supplies[row.protein]+=int(row.portions)
	if fresh==stock and supplies==ready_counts:return
	stock=fresh
	ready_counts=supplies
	if not pending and not result and not stock.get(surface.protein,0):
		if cuts:problem="Another cook finished the last one. Choose another cut."
		surface.load_cut(_available())
	if not pantry.visible:_render()

func _available() -> String:
	for kind in NAMES:
		if stock.get(kind,0):return kind
	return ""

func choose(kind: String) -> void:
	if pending or not stock.get(kind,0) or (cuts and not result):return
	problem=""
	result={}
	surface.load_cut(kind)
	_render()

func _next() -> void:
	choose(surface.protein if stock.get(surface.protein,0) else _available())

func _render() -> void:
	var kind: String=surface.protein
	for key in NAMES:
		var choice: Button=choices[key]
		var selected: bool=key==kind
		var active: bool=stock.get(key,0)>0
		var fill:=Color("d7f8ec") if selected else Color("e9f3f7")
		UI.skin(choice,fill,SEA if selected else fill,Color("d5f3eb"),22)
		choice.add_theme_stylebox_override("normal",UI.box(fill,SEA if selected else fill,22,3))
		choice.disabled=not active or (not cuts.is_empty() and not result) or not pending.is_empty()
		choice.add_theme_stylebox_override("disabled",UI.box(fill,SEA if selected else fill,22,3))
		choice.modulate.a=1. if selected or active else .60
		choice.get_node("Count").text="%d whole   ·   %d ready"%[stock.get(key,0),ready_counts.get(key,0)]
	again.visible=not result.is_empty() and not _available().is_empty()
	status.size.x=765 if again.visible else 1006
	detail.size.x=status.size.x
	status.add_theme_color_override("font_color",RED if problem or surface.hint else INK)
	if result:
		progress.text="%d%% accuracy"%result.accuracy
		status.text="5 %s added to the drawer"%Drawer.VESSELS[kind].to_lower()
		detail.text="Use within 90 min. Thinner pieces cook faster.\n"+preload("res://scripts/work_scores.gd").reward(result)
		if result.get("edition"):detail.text+="   ·   Gear +%d quality"%result.edition
		if result.growth.rankUp:detail.text+="   ·   +1 skill point"
		again.text="Next cut" if stock.get(kind,0)>0 else "Choose another"
	elif pending:
		progress.text="4 of 4 cuts"
		status.text="Stocking the drawer…"
		detail.text=""
	elif not kind:
		progress.text="Out of stock"
		status.text=problem if problem else "The walk-in is empty."
		detail.text="The owner or chef can order whole cuts in Kitchen stock."
	else:
		progress.text="Cut %d of 4"%[cuts.size()+1]
		status.text=problem if problem else surface.hint if surface.hint else "Drag along the highlighted line in either direction."
		detail.text="Four cuts make five %s. Use them within 90 min or lose the leftovers."%Drawer.VESSELS[kind].to_lower()

func _slice() -> void:
	problem=""
	if cuts.size()==4 and not pending:
		var run_id:=Crypto.new().generate_random_bytes(16).hex_encode()
		pending=game.realtime.send_command("kitchen.portion",game.current_shift_id,{
			"protein":surface.protein,"inputs":surface.inputs,"runId":run_id})
	_render()

func _accepted(id: String,answer: Dictionary) -> void:
	if id!=pending:return
	pending=""
	result=answer
	surface.widths=result.thicknesses
	surface.queue_redraw()
	game.sound.play_effect("rank" if result.growth.rankUp else "complete")
	_render()

func _rejected(id: String,message: String) -> void:
	if id!=pending:return
	pending=""
	problem=message
	surface.load_cut(_available())
	_render()

func _disconnected(_message: String) -> void:
	close()

func close() -> void:
	if is_instance_valid(game.current_floor):game.current_floor.visits_blocked=false
	game.portion_board=null
	queue_free()

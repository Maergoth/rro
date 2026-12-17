extends Control
## Whole cuts stay in storage through the first three swipes. Only the
## server's batch receipt commits the stock change and labels each piece.
const UI=preload("res://scripts/atlas_ui.gd")
const Goal=preload("res://scripts/prep_target.gd")
const Drawer=preload("res://scripts/protein_drawer.gd")
const INK:=Color("103e5d")
const SEA:=Color("007b77")
const MID:=Color("4c6c80")
const PAPER:=Color("fcfeff")
const RED:=Color("ac3e28")
const NAMES={"patty":"Ground beef roll","steak":"Strip loin","medallion":"Tenderloin"}
var game
var choices: Dictionary={}
var stock_strip:=ScrollContainer.new()
var portions:Dictionary=Drawer.VESSELS.duplicate()
var surface:=preload("res://scripts/portion_surface.gd").new()
var cuts: Array
var result: Dictionary={}
var close_button: Button
var again: Button
var progress: Label
var target:Label
var plans:Dictionary={}
var detail: Label
var status: Label
var pending:=""
var stock: Dictionary={}
var ready_counts: Dictionary={}
var produce_stock:Dictionary={}
var problem:=""
var meat_tab: Button
var veg_tab: Button
var drawer_tab: Button
var pantry:=preload("res://scripts/pantry_board.gd").new()
var produce:=preload("res://scripts/produce_drawer.gd").new()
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
	close_button=UI.back_button(card,Rect2(39,26,120,50),close)
	close_button.tooltip_text="Back to shift"
	UI.text(card,Rect2(177,22,191,60),"Prep ahead",31,INK,850,HORIZONTAL_ALIGNMENT_LEFT,true)
	meat_tab=UI.button(card,Rect2(380,28,153,47),"Portion protein",_tab.bind("meat"),17)
	veg_tab=UI.button(card,Rect2(539,28,136,47),"Ingredients",_tab.bind("prep"),17)
	drawer_tab=UI.button(card,Rect2(681,28,172,47),"Produce drawer",_tab.bind("drawer"),17)
	progress=UI.text(card,Rect2(858,30,198,44),"",18,SEA,810,HORIZONTAL_ALIGNMENT_RIGHT)
	stock_strip.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	stock_strip.follow_focus=true
	UI.place(card,stock_strip,Rect2(40,88,1016,126))
	var strip:=Control.new()
	stock_strip.add_child(strip)
	var names:Dictionary=NAMES.duplicate()
	for item in game.latest_snapshot.get("proteinCatalog",[]):
		names[item.protein]=item.wholeLabel
		if not portions.has(item.protein):portions[item.protein]=item.label+" portions"
	var in_stock:={}
	for lot in game.latest_snapshot.get("wholeStock",[]):
		if lot.units>0:in_stock[lot.protein]=true
		if not names.has(lot.protein):names[lot.protein]=lot.protein.capitalize()
	var kinds:Array=names.keys().filter(func(p):return in_stock.has(p))+names.keys().filter(func(p):return not in_stock.has(p))
	strip.custom_minimum_size=Vector2(kinds.size()*344-16,108)
	for kind in kinds:
		var x:=choices.size()*344
		var choice:=UI.button(strip,Rect2(x,0,328,108),"",choose.bind(kind),18)
		choices[kind]=choice
		var icon:=preload("res://scripts/protein_orders.gd").Cut.new()
		icon.protein=kind
		icon.whole=true
		icon.scale=Vector2(.77,.77)
		icon.mouse_filter=MOUSE_FILTER_IGNORE
		UI.place(choice,icon,Rect2(8,19,88,88))
		UI.text(choice,Rect2(82,2,233,30),names[kind],20,INK,810).name="Cut"
		UI.text(choice,Rect2(82,29,240,24),"",16,SEA,810).name="Target"
		UI.text(choice,Rect2(82,52,238,25),"",16,MID,670).name="Count"
		UI.text(choice,Rect2(82,76,239,25),"",15,SEA,700).name="Expiry"
	UI.place(card,surface,Rect2(38,218,1020,400))
	cuts=surface.cuts
	surface.sliced.connect(_slice)
	status=UI.text(card,Rect2(45,622,1006,42),"",23,INK,810)
	target=UI.text(card,Rect2(45,718,1006,34),"",18,SEA,770)
	detail=UI.text(card,Rect2(45,662,1006,55),"",18,MID,630)
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	again=UI.button(card,Rect2(835,653,216,58),"Next cut",_next,20)
	UI.skin(again,SEA,SEA,INK,29)
	UI.place(card,pantry,Rect2(39,100,1018,652))
	pantry.setup(game,progress)
	pantry.hide()
	UI.place(card,produce,Rect2(39,100,1018,652))
	produce.hide()
	game.realtime.command_acknowledged.connect(_accepted)
	game.realtime.command_rejected.connect(_rejected)
	game.realtime.realtime_error.connect(_disconnected)
	close_button.grab_focus()
	refresh(game.latest_snapshot)
	_tab("meat" if _available() else "prep" if pantry.first_pack() else "drawer")

func _tab(tab:String) -> void:
	if pending or pantry.pending:return
	var selected:Button={"meat":meat_tab,"prep":veg_tab,"drawer":drawer_tab}[tab]
	for button in [meat_tab,veg_tab,drawer_tab]:
		var active:bool=button==selected
		UI.skin(button,SEA if active else Color("e8f3f7"),Color.TRANSPARENT,Color("007b77") if active else Color("dbf8ed"),24)
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			button.add_theme_color_override(state,PAPER if active else INK)
	for node in [stock_strip,surface,status,detail,again,target]:node.visible=selected==meat_tab
	pantry.visible=selected==veg_tab
	produce.visible=selected==drawer_tab
	if produce.visible:_show_produce()
	elif pantry.visible:pantry.render()
	else:_render()

func _show_produce() -> void:
	var count:=0
	for lot in pantry.lots.values():count+=int(lot.portions)
	progress.text="%d ready"%count
	produce.render(pantry.lots,pantry.plans,offset,produce_stock)

func _process(_delta: float) -> void:
	if pantry.visible or produce.visible:return
	var now:=Time.get_ticks_msec()+offset
	if second==floori(now/1000.):return
	second=floori(now/1000.)
	for row in dates:
		if not choices.has(row.protein):continue
		var life: Label=choices[row.protein].get_node("Expiry")
		var minutes:=ceili((int(row.get("expiresAt",0))-now)/60000.)
		life.text="Best in 7 days"
		if row.get("expiresAt"):
			life.text=preload("res://scripts/freshness_clock.gd").expiry(row.expiring,minutes)
		if row.wasted:life.text+="  ·  %d lost"%row.wasted
		life.add_theme_color_override("font_color",RED if preload("res://scripts/freshness_clock.gd").fading(row,minutes) else SEA)

func refresh(snapshot: Dictionary) -> void:
	if snapshot.shift.state!="open" or snapshot.shift.get("closedTraining",false):
		close()
		return
	offset=int(snapshot.serverTime)-Time.get_ticks_msec()
	dates=snapshot.get("meatDates",[])
	var drawer:Dictionary={}
	for entry in snapshot.get("drawers",[]):
		if entry.kind=="produce":drawer=entry
	var changed:=pantry.update_stock(snapshot) or drawer!=produce_stock
	produce_stock=drawer
	if changed and produce.visible:_show_produce()
	var fresh: Dictionary={}
	var supplies: Dictionary={}
	for kind in choices:
		fresh[kind]=0
		supplies[kind]=0
	for row in snapshot.get("wholeStock",[]):fresh[row.protein]=int(row.units)
	for row in snapshot.get("proteinDrawer",[]):supplies[row.protein]=int(supplies.get(row.protein,0))+int(row.portions)
	var targets:Dictionary=snapshot.get("prepTargets",{}).get("proteins",{})
	if fresh==stock and supplies==ready_counts and plans==targets:return
	plans=targets
	stock=fresh
	ready_counts=supplies
	if not pending and not result and not stock.get(surface.protein,0):
		if cuts:problem="Another cook finished the last one. Choose another cut."
		surface.load_cut(_available())
	if not pantry.visible and not produce.visible:_render()

func _available() -> String:
	for kind in choices:
		if stock.get(kind,0):return kind
	return ""

func choose(kind: String) -> void:
	if pending or not stock.get(kind,0) or (cuts and not result):return
	problem=""
	result={}
	surface.load_cut(kind)
	stock_strip.ensure_control_visible(choices[kind])
	_render()

func _next() -> void:
	choose(surface.protein if stock.get(surface.protein,0) else _available())

func _render() -> void:
	var kind: String=surface.protein
	target.text=Goal.details(plans.get(kind,{}))
	var label:String=portions.get(kind,kind+" portions").to_lower()
	for key in choices:
		var choice: Button=choices[key]
		var selected: bool=key==kind
		var active: bool=stock.get(key,0)>0
		var fill:=Color("d7f8ec") if selected else Color("e9f3f7")
		UI.skin(choice,fill,SEA if selected else fill,Color("d5f3eb"),22)
		choice.add_theme_stylebox_override("normal",UI.box(fill,SEA if selected else fill,22,3))
		choice.disabled=not active or (not cuts.is_empty() and not result) or not pending.is_empty()
		choice.add_theme_stylebox_override("disabled",UI.box(fill,SEA if selected else fill,22,3))
		choice.modulate.a=1. if selected or active or plans.get(key,{}).get("target",0)>0 else .60
		Goal.update(choice.get_node("Target"),plans.get(key,{}))
		choice.tooltip_text=Goal.details(plans.get(key,{}))
		choice.get_node("Count").text="%d whole   ·   %d ready"%[stock.get(key,0),ready_counts.get(key,0)]
	again.visible=not result.is_empty() and not _available().is_empty()
	status.size.x=765 if again.visible else 1006
	detail.size.x=status.size.x
	status.add_theme_color_override("font_color",RED if problem or surface.hint else INK)
	if result:
		progress.text="4 of 4 cuts"
		var wasted:=int(result.get("discarded",0))
		status.text="%d %s added to the drawer"%[5-wasted,label]
		if wasted:
			status.text="%d added to the drawer   ·   %d discarded"%[5-wasted,wasted]
			status.add_theme_color_override("font_color",RED)
		if result.get("overflow"):
			status.text="%d to drawer   ·   %d to walk-in"%[5-wasted-result.overflow,result.overflow]
			if wasted:status.text+="   ·   %d discarded"%wasted
		detail.text="Thinner pieces cook faster.\n"+preload("res://scripts/work_scores.gd").reward(result)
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
		detail.text="Four cuts make five %s. Pieces 18%% or more off target are discarded."%label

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
